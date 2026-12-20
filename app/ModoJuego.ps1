# ==========================================================================
#  MODO JUEGO (versión B) - deja la PC lista para jugar con un clic.
#  Analiza el equipo, arma un plan a su medida, lo aplica mostrando cada
#  paso en vivo y explica qué hizo. Todo se deshace con "Restaurar PC".
#  Opciones para pruebas:  -Prueba (no cambia nada)  -Simulado <equipo.json>
# ==========================================================================
param([switch]$Prueba, [string]$Simulado, [int]$Nivel = 0, [switch]$Elevado, [switch]$SinVentana,
      [switch]$DesdeTarea, [switch]$GuardarPermiso, [string]$Usuario, [string]$Datos)
$ErrorActionPreference = 'Continue'
if ($Datos) { $env:MODOJUEGOB_DATOS = $Datos }   # la copia con permisos usa los datos del usuario
foreach ($m in 'Comun', 'Nativo', 'Deteccion', 'Pantallas', 'Plan', 'Acciones', 'Cierre', 'Monitor', 'Analisis', 'Extras', 'Interfaz', 'Telemetria', 'Permisos', 'Accesos', 'Desinstalacion') { . (Join-Path $PSScriptRoot "$m.ps1") }
if ($Prueba) { $Script:SoloPrueba = $true }   # el diario de prueba nunca toca el real

# Archivos bajados de internet: quitar la marca para que Windows no los bloquee.
# Una sola vez por versión y carpeta (la copia con permisos ya se instala desbloqueada).
if ((Es-Windows) -and -not $Prueba -and -not $Elevado -and -not $DesdeTarea) { Desbloquear-Archivos }

# Permiso de administrador: la primera vez se guarda para no volver a pedirlo (Permisos.ps1)
$permisoGuardado = $false
if ($GuardarPermiso -and (Es-Administrador) -and -not $Prueba) { $permisoGuardado = Instalar-Permiso $Usuario $Datos }
if ($DesdeTarea) { $arr = Leer-Arranque 'Activar'; if ($arr -and [int]$arr.Nivel -ge 1) { $Nivel = [int]$arr.Nivel } }

# ¿Ya estaba activo? No se aplica dos veces: primero hay que restaurar.
$activo = Leer-Diario
if ($activo -and @($activo.Cambios).Count -gt 0 -and -not $Prueba) {
    $hora = ([datetime]$activo.Inicio).ToString('HH:mm')
    $estadoAct = Get-EstadoActivacion $activo
    $lineasAct = switch ($estadoAct) {
        'EnCurso' { @("Game Mode Boost se está activando ahora mismo (empezó a las $hora).", '', 'Espera a que termine la ventana que ya está abierta.') }
        'Cortada' { @("La activación de las $hora no terminó: Game Mode Boost se cerró a mitad (por ejemplo, se apagó la PC o se cerró desde el Administrador de tareas).", '', 'Abre "Game Mode Recovery" para deshacer lo que alcanzó a cambiar y luego vuelve a activar Game Mode Boost.') }
        default   { @("Game Mode Boost ya está activo desde las $hora (nivel $($activo.Nivel)).", '', 'Si quieres cambiar de nivel o algo falló, abre primero "Game Mode Recovery" y luego vuelve a activar Game Mode Boost.') }
    }
    if ($estadoAct -eq 'Cortada') { Escribir-Log "La activación de las $hora no terminó (Boost se cerró a mitad); hay que usar Game Mode Recovery" 'aviso' }
    # 0.1.26: salida clara. Se ofrece deshacerlo ahí mismo en vez de solo pedir abrir Recovery.
    if ($estadoAct -ne 'EnCurso' -and -not $SinVentana) {
        $r = Preguntar ("$($lineasAct[0])`n`n¿Quieres deshacerlo ahora con Game Mode Recovery? Después podrás volver a activar Game Mode Boost.") 'Game Mode Boost'
        if ($r -eq 'Si') { Abrir-Recovery }
        exit
    }
    Mostrar-Ventana 'Game Mode Boost' $lineasAct 12 -SinVentana:$SinVentana
    exit
}

# Accesos del escritorio sin ventana negra (solo desde la copia sin permisos)
if ((Es-Windows) -and -not $Prueba -and -not $SinVentana -and -not $Elevado) {
    [void](Actualizar-Accesos)
    $cfgA = Leer-Config
    if ($cfgA.PSObject.Properties.Name -notcontains 'AccesosPreguntados' -and -not (Test-HayAccesos)) {
        $r = Preguntar ("¿Quieres accesos directos en el escritorio para Game Mode Boost, Game Mode Recovery y Game Mode Settings?`n`nAbren Game Mode Boost directamente, sin la ventana negra de los archivos .bat.") 'Game Mode Boost - accesos directos'
        if ($r -eq 'Si') { [void](Crear-Accesos) }
        $cfgA | Add-Member -Force NoteProperty AccesosPreguntados $true; Guardar-Config $cfgA
    }
}

# Con el permiso ya guardado, se pasa a la tarea enseguida: la copia con permisos analiza
# el equipo y muestra la ventana. Así no se ve nada antes de la lista de cambios.
$estadoPermiso = ''
if ((Es-Windows) -and -not $Prueba -and -not $Elevado -and -not (Es-Administrador)) { $estadoPermiso = Get-EstadoPermiso }
if ($estadoPermiso -eq 'Listo') {
    $extra = @(); if ($Nivel -ge 1) { $extra += @('-Nivel', "$Nivel") }
    if (Pasar-AConPermiso 'Activar' $PSCommandPath $extra $Nivel 'Listo') { exit }
    $estadoPermiso = ''
}

Escribir-Log "---- Game Mode Boost $((Get-InfoVersion).Version) $(if ($Prueba) { '(prueba)' }) $(if ($DesdeTarea) { '(con el permiso guardado)' }) ----"
$cargando = $null; if (-not $SinVentana) { $cargando = New-Cargando 'Game Mode Boost' 'Analizando tu equipo...' }
$perfil = Get-PerfilEquipo -Simulado $Simulado
Poner-Cargando $cargando 'Armando el plan para este equipo...'
Set-Content (Get-RutaDatos 'equipo.json') (Get-PerfilAnonimo $perfil) -Encoding UTF8
$config = Leer-Config
if ($Nivel -lt 1) { $Nivel = [int]$config.Nivel }
$calib = Leer-Calibracion
$plan = New-PlanOptimizacion -Perfil $perfil -Nivel $Nivel -Calibracion $calib -Config $config
Escribir-Log "Equipo: $($plan.ResumenEquipo) | nivel $($plan.Nivel)"

Cerrar-Cargando $cargando

# Permiso de administrador: solo si el plan lo necesita (gráfica, tope de FPS, Afterburner, ventiladores)
if ($plan.RequiereAdmin -and -not (Es-Administrador) -and -not $Prueba -and -not $Elevado) {
    $extra = @(); if ($Nivel -ge 1) { $extra += @('-Nivel', "$Nivel") }
    if (Pasar-AConPermiso 'Activar' $PSCommandPath $extra $Nivel $estadoPermiso) { exit }
    Escribir-Log 'El usuario no dio permiso de administrador; sigo con los pasos que no lo necesitan.' 'aviso'
}

# MSI Afterburner (no se incluye en la app: se ofrece su página oficial)
if (-not $perfil.Herramientas.Afterburner -and -not $Prueba -and -not $SinVentana -and $config.PSObject.Properties.Name -notcontains 'NoPreguntarAfterburner') {
    $r = Preguntar ("No encontré MSI Afterburner en este equipo. Con él Game Mode Boost puede mostrar FPS y temperaturas en el juego y cuidar mejor tu equipo.`n`n¿Quieres abrir su página oficial para descargarlo? (Sí = abrir, No = ahora no, Cancelar = no volver a preguntar)") 'Game Mode Boost - MSI Afterburner' -ConCancelar
    if ($r -eq 'Si') { Abrir-ComoUsuario -Ruta $Script:PaginaAfterburner }
    elseif ($r -eq 'Cancelar') { $config | Add-Member -Force NoteProperty NoPreguntarAfterburner $true; Guardar-Config $config }
}

# Ventana con los pasos en vivo
$v = New-VentanaProgreso 'Game Mode Boost' ("Nivel {0}: {1}   ·   versión {2}{3}" -f $plan.Nivel, $plan.NombreNivel, (Get-InfoVersion).Version, $(if ($Prueba) { '   ·   PRUEBA: no cambia nada' } else { '' })) -SinVentana:$SinVentana
Agregar-Linea $v "Equipo: $($plan.ResumenEquipo)" 'titulo'
if ($plan.PlanPantalla) { Agregar-Linea $v ("Pantalla de juego: {0}" -f (Get-NombrePantalla $plan.PlanPantalla.Pantalla)) 'titulo' }
if ($permisoGuardado) { Agregar-Linea $v 'Permiso de administrador guardado: Windows no volverá a pedirlo al usar Game Mode Boost.' 'info' }
Agregar-Linea $v '' 'vacio'
Agregar-Linea $v 'PREPARANDO LA PC:' 'seccion'
$Script:V = $v
$Script:PasoActual = 0; $Script:PasosTotal = @($plan.Acciones).Count
# Los pasos corren aparte para que la ventana siga respondiendo mientras se aplican.
$hechos = @(Ejecutar-Trabajo $v 'Aplicar-Plan' @{ Plan = $plan; Perfil = $perfil; Prueba = [bool]$Prueba } @{
    AlEmpezarAccion  = { param($a) $Script:PasoActual++; Poner-Estado $Script:V (Get-TextoPaso $Script:PasoActual $Script:PasosTotal $a.Texto) }
    AlTerminarAccion = { param($h) foreach ($x in (Get-LineasPaso $h)) { Agregar-Linea $Script:V $x.Texto $x.Tipo }; Poner-Progreso $Script:V $Script:PasoActual $Script:PasosTotal }
})
foreach ($x in (Get-LineasFinalActivacion $plan $hechos)) { Agregar-Linea $v $x.Texto $x.Tipo }
Escribir-Log 'Modo juego activado'
$color = if (@($hechos | Where-Object { -not $_.Ok }).Count -gt 0) { 'aviso' } else { 'ok' }
Terminar-Ventana $v ([int]$config.PantallaSegundos) $color

# Versión nueva: se consulta al final, para que la PC quede lista sin esperar a internet.
if (-not $Prueba -and -not $SinVentana) {
    $nueva = Buscar-VersionNueva
    if ($nueva) {
        $r = Preguntar ("Hay una versión nueva de $(Get-NombreApp): $($nueva.Version) (tienes $((Get-InfoVersion).Version)).`n`n¿Abrir la página de descargas en GitHub?") "$(Get-NombreApp) - versión nueva"
        if ($r -eq 'Si') { Abrir-ComoUsuario -Ruta $nueva.Pagina }
    }
}
