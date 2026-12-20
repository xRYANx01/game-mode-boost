# ==========================================================================
#  MODO JUEGO (versión B) - Comun.ps1
#  Rutas, registro de texto, archivos JSON y el "diario" que permite
#  que Restaurar PC deshaga siempre todo lo que Modo Juego cambió.
#  Compatible con Windows PowerShell 5.1.
# ==========================================================================

$Script:RaizApp = Split-Path -Parent $PSCommandPath
if (-not $Script:RaizApp) { $Script:RaizApp = $PSScriptRoot }

# Texto de Game Mode Recovery cuando Boost no está activo (0.1.24, pedido del autor).
$Script:TextoNadaQueRecuperar = 'No hay nada que recuperar'

function Get-CarpetaDatos {
    # Carpeta de datos del usuario. En pruebas se puede cambiar con $env:MODOJUEGOB_DATOS.
    if ($env:MODOJUEGOB_DATOS) { $c = $env:MODOJUEGOB_DATOS }
    elseif ($env:LOCALAPPDATA) { $c = Join-Path $env:LOCALAPPDATA 'ModoJuegoB' }
    else { $c = Join-Path ([IO.Path]::GetTempPath()) 'ModoJuegoB' }
    foreach ($sub in @('', 'registros', 'respaldos', 'paquetes')) {
        $p = if ($sub) { Join-Path $c $sub } else { $c }
        if (-not (Test-Path $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
    }
    return $c
}

function Get-RutaDatos([string]$Nombre) { return (Join-Path (Get-CarpetaDatos) $Nombre) }

function Get-InfoVersion {
    $p = Join-Path $Script:RaizApp 'version.json'
    $v = Leer-Json $p
    if (-not $v) { $v = [pscustomobject]@{ Nombre = 'Game Mode Boost'; Version = '0.0.0'; Repositorio = '' } }
    return $v
}

# Nombre público de la app (GitHub y títulos de las ventanas). Internamente sigue siendo la versión B.
function Get-NombreApp { $n = [string](Get-InfoVersion).Nombre; if ($n) { return $n }; return 'Game Mode Boost' }

function Es-Windows {
    if ($PSVersionTable.PSVersion.Major -le 5) { return $true }
    return [bool]$IsWindows
}

function Es-Administrador {
    if (-not (Es-Windows)) { return $false }
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

# ---------- Archivos JSON (UTF-8 sin BOM, legibles por 5.1 y 7) ----------
function Leer-JsonDe([string]$Ruta) {
    try {
        $t = [IO.File]::ReadAllText($Ruta, [Text.Encoding]::UTF8)
        if (-not $t.Trim()) { return $null }
        return ($t | ConvertFrom-Json)
    } catch { return $null }
}

# 0.1.23: si el archivo existe pero quedó a medias (la PC se apagó o Boost se cerró de golpe
# mientras se guardaba), se lee la copia anterior (.bak) que deja Guardar-Json.
function Leer-Json([string]$Ruta) {
    if (-not $Ruta -or -not (Test-Path $Ruta)) { return $null }
    $r = Leer-JsonDe $Ruta
    if ($null -ne $r) { return $r }
    $bak = "$Ruta.bak"
    if (Test-Path $bak) { $r = Leer-JsonDe $bak; if ($null -ne $r) { try { Escribir-Log "$([IO.Path]::GetFileName($Ruta)) estaba dañado; se usó su copia anterior" 'aviso' } catch { } }; return $r }
    return $null
}

function Guardar-Json([string]$Ruta, $Objeto, [int]$Profundidad = 8) {
    $t = $Objeto | ConvertTo-Json -Depth $Profundidad
    $tmp = "$Ruta.tmp"
    [IO.File]::WriteAllText($tmp, $t, (New-Object Text.UTF8Encoding($false)))
    # 0.1.23: reemplazo de una sola vez (nunca queda un archivo a medias); el anterior queda en .bak.
    if (Test-Path $Ruta) {
        try { [IO.File]::Replace($tmp, $Ruta, "$Ruta.bak"); return } catch { }
        [IO.File]::Copy($tmp, $Ruta, $true); [IO.File]::Delete($tmp)
    } else { [IO.File]::Move($tmp, $Ruta) }
}

# En PowerShell 5.1 un arreglo de un solo elemento dentro de un JSON puede leerse
# como objeto suelto, y un arreglo vacío como $null. Esto siempre devuelve arreglo.
# Úsese siempre así:  @(Como-Arreglo $valor)
function Como-Arreglo($x) {
    if ($null -eq $x) { return }
    foreach ($e in @($x)) { if ($null -ne $e) { $e } }
}

# ---------- Registro de texto (registro.log) ----------
function Escribir-Log([string]$Texto, [string]$Tipo = 'info') {
    try {
        $linea = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Tipo, $Texto
        $ruta = Get-RutaDatos 'registro.log'
        Add-Content -Path $ruta -Value $linea -Encoding UTF8
        # Mantener el archivo pequeño: últimas 3000 líneas
        $info = Get-Item $ruta
        if ($info.Length -gt 600KB) {
            $todo = Get-Content $ruta -Encoding UTF8
            $todo | Select-Object -Last 3000 | Set-Content $ruta -Encoding UTF8
        }
    } catch { }
}

# ---------- Diario de cambios (para deshacer siempre) ----------
# Cada cambio se anota ANTES de aplicarse, con el valor anterior. Si la PC se apaga
# a mitad de camino, Restaurar PC encuentra el diario y deshace lo que haya.
# En modo prueba (-Prueba) el diario va aparte: nunca debe pisar ni simular el real, porque
# Game Mode Recovery lo usaría para "devolver" valores inventados (0.1.8, laptop de pruebas).
$Script:SoloPrueba = $false
function Get-RutaDiario { if ($Script:SoloPrueba) { return (Get-RutaDatos 'diario-prueba.json') }; return (Get-RutaDatos 'diario.json') }

function Leer-Diario {
    $d = Leer-Json (Get-RutaDiario)
    if (-not $d) { return $null }
    $d.Cambios = @(Como-Arreglo $d.Cambios)
    return $d
}

function Iniciar-Diario($Nivel, $Plan) {
    $previo = if ($Script:SoloPrueba) { $null } else { Leer-Diario }
    if ($previo -and @(Como-Arreglo $previo.Cambios).Count -gt 0) {
        # Modo Juego ya estaba activo: se conserva el diario original (los valores
        # "de antes" verdaderos son los de la primera activación).
        Escribir-Log 'Game Mode Boost ya estaba activo; se conserva el diario original.' 'aviso'
        return $previo
    }
    $d = [pscustomobject]@{
        Version  = (Get-InfoVersion).Version
        Inicio   = (Get-Date).ToString('s')
        Nivel    = $Nivel
        Equipo   = $Plan.ResumenEquipo
        Completo = $false      # 0.1.23: pasa a $true cuando termina de aplicar todos los pasos
        Proceso  = $PID
        Cambios  = @()
    }
    Guardar-Json (Get-RutaDiario) $d
    return $d
}

function Anotar-Cambio($Diario, [string]$Tipo, $Datos) {
    $c = [pscustomobject]@{ Tipo = $Tipo; Hora = (Get-Date).ToString('s'); Datos = $Datos }
    $lista = @(Como-Arreglo $Diario.Cambios) + @($c)
    $Diario.Cambios = $lista
    Guardar-Json (Get-RutaDiario) $Diario
}

# 0.1.26: lo que Game Mode Recovery no pudo deshacer pasa a pendientes.json y el diario se
# cierra igual, así Game Mode Boost no se queda trabado diciendo que sigue activo. El
# próximo Recovery (con o sin Boost activo) vuelve a intentarlo, después de lo más nuevo.
function Get-RutaPendientes { if ($Script:SoloPrueba) { return (Get-RutaDatos 'pendientes-prueba.json') }; return (Get-RutaDatos 'pendientes.json') }
function Leer-Pendientes {
    $p = Leer-Json (Get-RutaPendientes)
    if (-not $p) { return @() }
    return @(Como-Arreglo $p.Cambios)
}
function Guardar-Pendientes($Cambios) {
    $l = @(Como-Arreglo $Cambios)
    if ($l.Count -eq 0) { Remove-Item (Get-RutaPendientes) -Force -ErrorAction SilentlyContinue; return }
    Guardar-Json (Get-RutaPendientes) ([pscustomobject]@{ Desde = (Get-Date).ToString('s'); Cambios = $l })
}

# ¿La activación anotada en el diario se cortó a mitad? (0.1.23; diarios anteriores no lo dicen)
function Get-EstadoActivacion($Diario) {
    if (-not $Diario -or $Diario.PSObject.Properties.Name -notcontains 'Completo') { return 'Completa' }
    if ($Diario.Completo) { return 'Completa' }
    $p = $null; if ($Diario.Proceso) { $p = Get-Process -Id ([int]$Diario.Proceso) -ErrorAction SilentlyContinue }
    if ($p -and $p.ProcessName -match '^(powershell|pwsh)$') {
        # Que sea el mismo proceso y no otro que reusó el número después de un reinicio
        $inicio = $null; try { $inicio = [datetime]$Diario.Inicio } catch { }
        $arranque = $null; try { $arranque = $p.StartTime } catch { }
        if ($arranque -and $inicio) { if ($arranque -le $inicio.AddSeconds(5)) { return 'EnCurso' } }
        elseif ($inicio -and ((Get-Date) - $inicio).TotalMinutes -lt 10) { return 'EnCurso' }
    }
    return 'Cortada'
}

# Vuelve a guardar el diario después de completar los datos de un cambio ya anotado.
function Guardar-Diario($Diario) { Guardar-Json (Get-RutaDiario) $Diario }

# Espera sin congelar la ventana de progreso (que pone $Script:AlEsperar).
$Script:AlEsperar = $null
function Esperar([int]$Milisegundos) {
    $fin = (Get-Date).AddMilliseconds($Milisegundos)
    while ((Get-Date) -lt $fin) {
        if ($Script:AlEsperar) { try { & $Script:AlEsperar } catch { } }
        Start-Sleep -Milliseconds 100
    }
}

function Cerrar-Diario {
    $r = Get-RutaDiario
    if (Test-Path $r) {
        $copia = Get-RutaDatos ('registros\diario-{0}.json' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
        Move-Item $r $copia -Force
    }
    Remove-Item "$r.bak" -Force -ErrorAction SilentlyContinue
}

# ---------- Configuración del usuario ----------
function Leer-Config {
    $c = Leer-Json (Get-RutaDatos 'config.json')
    $base = [ordered]@{
        Nivel                = 0        # 0 = el recomendado para este equipo
        AutoajustePermitido  = $false   # el usuario debe marcarlo
        CerrarOtrasVentanas  = $true
        NoCerrarExtra        = @()
        BuscarActualizaciones = $true
        UltimaBusqueda       = ''
        PantallaSegundos     = 12
        PantallaExterna      = 'auto'   # auto | siempre | nunca (imagen solo en la externa)
        CerrarClaude         = $true    # la app de Claude usa mucha memoria
        Ventiladores         = $true    # solo laptops Acer con control de ventiladores
        TeclaMonitor         = ''       # vacío = la que tenga configurada MSI Afterburner
        RTSSFueraEpic        = $false   # RivaTuner apagado en los juegos de Epic (sin monitor ni tope en ellos)
        PantallaJuegos       = @()      # juegos de Unreal: pantalla completa con Boost (Nombre, Proceso, Archivo, X, Y)
    }
    if ($c) { foreach ($p in $c.PSObject.Properties) { $base[$p.Name] = $p.Value } }
    return [pscustomobject]$base
}

function Guardar-Config($Config) { Guardar-Json (Get-RutaDatos 'config.json') $Config }

# Texto sin datos personales: quita el nombre de usuario y el nombre del equipo.
function Quitar-DatosPersonales([string]$Texto) {
    if (-not $Texto) { return $Texto }
    $t = $Texto
    foreach ($v in @($env:USERNAME, $env:COMPUTERNAME, $env:USERDOMAIN)) {
        if ($v -and $v.Length -ge 2) { $t = $t -replace [regex]::Escape($v), '<oculto>' }
    }
    $t = $t -replace '(?i)C:\\Users\\[^\\"]+', 'C:\Users\<oculto>'
    return $t
}

# ---------- Abrir PowerShell sin ninguna ventana de consola ----------
# En Windows 11 la consola por defecto es Windows Terminal, que no respeta
# -WindowStyle Hidden: se abre y se minimiza (tercera prueba, 0.1.4). Con
# "conhost.exe --headless" la consola no se crea nunca. Windows 10 1809 o más nuevo.
function Get-LanzadorOculto {
    if (-not (Es-Windows)) { return $null }
    $c = Join-Path $env:SystemRoot 'System32\conhost.exe'
    if (-not (Test-Path $c)) { return $null }
    try { if ([Environment]::OSVersion.Version.Build -lt 17763) { return $null } } catch { return $null }
    return $c
}
function Get-RutaPowerShell { return (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') }
# Programa y argumentos para abrir PowerShell oculto: con conhost si se puede.
function Get-ComandoOculto([string]$ArgumentosPS, [string]$Lanzador) {
    $ps = if (Es-Windows) { Get-RutaPowerShell } else { 'powershell.exe' }
    if ($Lanzador) { return [pscustomobject]@{ Programa = $Lanzador; Argumentos = "--headless `"$ps`" $ArgumentosPS" } }
    return [pscustomobject]@{ Programa = $ps; Argumentos = $ArgumentosPS }
}

