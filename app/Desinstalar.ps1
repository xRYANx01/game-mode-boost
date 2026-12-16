# ==========================================================================
#  MODO JUEGO (versión B) - Desinstalar
#  Se abre desde Game Mode Settings > Acerca de > "Desinstalar Game Mode Boost".
#  Pregunta primero. Si hace falta, pide permiso de administrador una vez
#  y sigue en esa copia (-Elevado -Confirmado). Ver Desinstalacion.ps1.
# ==========================================================================
param([switch]$Confirmado, [switch]$Juegos, [switch]$Elevado, [switch]$Prueba, [switch]$SinVentana,
      [string]$Datos, [string]$Escritorio, [string]$Esperar)
$ErrorActionPreference = 'Continue'
if ($Datos) { $env:MODOJUEGOB_DATOS = $Datos }   # la copia con permisos usa los datos del usuario
foreach ($m in 'Comun', 'Nativo', 'Deteccion', 'Pantallas', 'Plan', 'Acciones', 'Cierre', 'Monitor', 'Analisis', 'Extras', 'Interfaz', 'Telemetria', 'Permisos', 'Accesos', 'Desinstalacion') { . (Join-Path $PSScriptRoot "$m.ps1") }

$raiz = Split-Path $PSScriptRoot -Parent
$ids = @(@(([string]$Esperar) -split ',') | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ })
if (-not $Escritorio) { $Escritorio = [Environment]::GetFolderPath('Desktop') }

if (-not $Confirmado) {
    $config = Leer-Config
    $juegosCambiados = @(Get-AjustesJuegosParaDevolver $config | ForEach-Object { [string]$_.Juego } | Select-Object -Unique)
    $permiso = (Test-Path -LiteralPath (Get-CarpetaInstalada)) -or ((Es-Windows) -and (Get-CantidadTareas) -gt 0)
    $txt = Get-TextoConfirmarDesinstalar $raiz ([bool](Leer-Diario)) $permiso $juegosCambiados
    if ((Preguntar $txt "Desinstalar $(Get-NombreApp)") -ne 'Si') { return }
    $Juegos = $false
    if ($juegosCambiados.Count) {
        $q = "Game Mode Settings cambió ajustes en: $($juegosCambiados -join ', ').`n`n¿Devolverlos a como estaban antes de usar Game Mode Boost?`n`nSí: vuelven los valores de antes (pantalla completa o sin bordes, gráficos).`nNo: se quedan como están ahora."
        $Juegos = ((Preguntar $q "Desinstalar $(Get-NombreApp)") -eq 'Si')
    }
    if ((Test-DesinstalarNecesitaAdmin) -and -not (Es-Administrador) -and -not $Prueba) {
        $extra = @('-Confirmado', '-Datos', "`"$(Get-CarpetaDatos)`"", '-Escritorio', "`"$Escritorio`"", '-Esperar', (@($ids) + @($PID) -join ','))
        if ($Juegos) { $extra += '-Juegos' }
        if (Reabrir-ComoAdministrador $PSCommandPath $extra) { return }
        Mostrar-Ventana "Desinstalar $(Get-NombreApp)" @('No desinstalé nada: Windows necesita tu permiso para quitar las tareas de Game Mode Boost y su copia en Archivos de programa.', 'Vuelve a intentarlo y acepta el aviso de Windows.') 15
        return
    }
}

$v = New-VentanaProgreso "Desinstalar $(Get-NombreApp)" 'Quitando Game Mode Boost de esta PC' -SinVentana:$SinVentana
$Script:V = $v
Poner-Estado $v 'Desinstalando...'
$pasos = @(Ejecutar-Trabajo $v 'Desinstalar-Todo' @{ Prueba = [bool]$Prueba; Juegos = [bool]$Juegos; Escritorio = $Escritorio; Esperar = [int[]]$ids } @{
    AlTerminarPaso = { param($p) Agregar-Linea $Script:V $p.Texto $(if ($p.Ok) { 'ok' } else { 'error' }) }
})
$mal = @($pasos | Where-Object { -not $_.Ok })
if ($mal.Count -eq 0) {
    Agregar-Linea $v '' 'info'
    Agregar-Linea $v 'Game Mode Boost quedó desinstalado. Gracias por probarlo.' 'seccion'
    Agregar-Linea $v 'MSI Afterburner y RivaTuner siguen instalados; si no los usas, quítalos en Configuración > Aplicaciones.' 'info'
}
if ($v.Ajustes) { try { $v.Ajustes.Visible = $false } catch { } }   # Settings ya no existe
Terminar-Ventana $v 20 $(if ($mal.Count) { 'error' } else { 'ok' })
