# ==========================================================================
#  MODO JUEGO (versión B) - Restaurar PC
#  Deshace TODO lo que hizo Modo Juego, en orden inverso, y resume la
#  partida. Si algo no se pudo deshacer, el diario se conserva para
#  reintentarlo la próxima vez.
# ==========================================================================
param([switch]$Prueba, [string]$Simulado, [switch]$Elevado, [switch]$SinVentana,
      [switch]$DesdeTarea, [switch]$GuardarPermiso, [string]$Usuario, [string]$Datos)
$ErrorActionPreference = 'Continue'
if ($Datos) { $env:MODOJUEGOB_DATOS = $Datos }   # la copia con permisos usa los datos del usuario
foreach ($m in 'Comun', 'Nativo', 'Deteccion', 'Pantallas', 'Plan', 'Acciones', 'Cierre', 'Monitor', 'Analisis', 'Extras', 'Interfaz', 'Telemetria', 'Permisos', 'Accesos', 'Desinstalacion') { . (Join-Path $PSScriptRoot "$m.ps1") }
if ($Prueba) { $Script:SoloPrueba = $true }   # la prueba usa su propio diario: nunca cierra el real

if ($GuardarPermiso -and (Es-Administrador) -and -not $Prueba) { [void](Instalar-Permiso $Usuario $Datos) }
if ($DesdeTarea) { [void](Leer-Arranque 'Restaurar') }
Escribir-Log "---- Game Mode Recovery $(if ($Prueba) { '(prueba)' }) $(if ($DesdeTarea) { '(con el permiso guardado)' }) ----"
$diario = Leer-Diario
$pendientes = @(Leer-Pendientes)   # 0.1.26: lo que no se pudo deshacer la vez anterior
# 0.1.23: si Boost todavía está aplicando pasos, deshacer a la vez los mezclaría: se espera.
if ($diario -and -not $Prueba -and (Get-EstadoActivacion $diario) -eq 'EnCurso') {
    Mostrar-Ventana 'Game Mode Recovery' @('Game Mode Boost se está activando ahora mismo.', '', 'Espera a que termine su ventana y luego abre Game Mode Recovery otra vez.') 12 -SinVentana:$SinVentana
    exit
}
$necesitaAdmin = $false
if ($diario -or $pendientes.Count -gt 0) { $necesitaAdmin = @(@(Como-Arreglo $diario.Cambios) + $pendientes | Where-Object { @('LimiteGPU', 'TopeFPS', 'Monitor', 'VentiladoresAcer', 'Servicios', 'PerfilEOS', 'TareasPausadas') -contains $_.Tipo }).Count -gt 0 }
if ($necesitaAdmin -and -not (Es-Administrador) -and -not $Prueba -and -not $Elevado) {
    if (Pasar-AConPermiso 'Restaurar' $PSCommandPath @() 0) { exit }
}

$gpuCfg = Leer-Json (Get-RutaDatos 'gpu-ajustes.json')
$inicio = if ($diario) { [datetime]$diario.Inicio } else { $null }
# 0.1.24: sin Boost activo, la ventana lo dice desde el principio (antes mostraba
# "Deshaciendo..." y al final que no había nada que deshacer).
$subtitulo = if ($diario) { "Deshaciendo lo que hizo Game Mode Boost (activo desde las $(([datetime]$diario.Inicio).ToString('HH:mm')))" } elseif ($pendientes.Count -gt 0) { 'Terminando lo que quedó pendiente la última vez' } else { $Script:TextoNadaQueRecuperar }
$v = New-VentanaProgreso 'Game Mode Recovery' $subtitulo -SinVentana:$SinVentana
$Script:V = $v
if ($diario -or $pendientes.Count -gt 0) {
    Poner-Estado $v 'Deshaciendo los cambios...'
    $resultados = @(Ejecutar-Trabajo $v 'Restaurar-Todo' @{ Prueba = [bool]$Prueba } @{
        AlTerminarPaso = { param($p) $x = Get-LineaRestauracion $p; Agregar-Linea $Script:V $x.Texto $x.Tipo }
    })
} else {
    $resultados = @([pscustomobject]@{ Tipo = 'Nada'; Ok = $true; Texto = $Script:TextoNadaQueRecuperar })
}
Poner-Estado $v 'Resumiendo la partida...'

# Resumen y aprendizaje de la partida (solo la de esta sesión)
$resumen = $null; $aprendizaje = $null
$csv = Ultima-Partida
if ($csv -and $inicio -and $csv.LastWriteTime -gt $inicio) {
    $filas = @(Import-Csv $csv.FullName)
    if ($filas.Count -gt 0) {
        $perfil = Get-PerfilEquipo -Simulado $Simulado
        $config = Leer-Config
        $limite = $null
        $usoLimite = @($diario.Cambios | Where-Object { $_.Tipo -eq 'LimiteGPU' }).Count -gt 0
        if ($usoLimite -and $gpuCfg) {
            $calibPrev = Leer-Calibracion
            $limite = Get-LimiteGPU $perfil ([int]$diario.Nivel) $calibPrev
        }
        $resumen = Resumir-Partida $filas (Get-UmbralCalorCPU $perfil)
        # 0.1.26: cada partida se aprende una sola vez (antes, cada reintento de Recovery la volvía a sumar)
        $calPrev = Leer-Calibracion
        if (-not (Partida-YaAprendida $calPrev $csv.Name)) {
            $aprendizaje = Aprender-DePartida -Resumen $resumen -Calibracion $calPrev -Perfil $perfil -AutoajustePermitido ([bool]$config.AutoajustePermitido) -LimiteUsado $limite
            if ($aprendizaje.Cambio -and -not $Prueba) { $aprendizaje.Calibracion | Add-Member -Force NoteProperty UltimaPartida $csv.Name; Guardar-Calibracion $aprendizaje.Calibracion }
        }
        Escribir-Log ("Partida: {0} s, FPS {1}, CPU máx {2}, GPU máx {3}" -f $resumen.Segundos, $resumen.FPS_media, $resumen.CPU_max, $resumen.GPU_max)
    }
}
if ($gpuCfg -and -not $Prueba) { Remove-Item (Get-RutaDatos 'gpu-ajustes.json') -Force -ErrorAction SilentlyContinue }

$config = Leer-Config
foreach ($x in (Get-LineasFinalRestauracion $resultados $resumen $aprendizaje)) { Agregar-Linea $v $x.Texto $x.Tipo }
$color = if (@($resultados | Where-Object { -not $_.Ok }).Count -gt 0) { 'error' } else { 'ok' }
Terminar-Ventana $v ([int]$config.PantallaSegundos) $color
