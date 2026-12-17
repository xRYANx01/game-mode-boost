# ==========================================================================
#  MODO JUEGO (versión B) - Nativo.ps1
#  Arranque más rápido (0.1.18): todo el código de Windows en C# (pantallas,
#  iconos, animaciones, energía, teclas, memoria de sensores...) se compila
#  UNA sola vez, junto, y se guarda ya compilado para las próximas veces.
#  Antes cada parte se compilaba por separado en cada arranque (cada vez
#  Windows abre el compilador de C#, lo que tarda casi un segundo).
#
#  Seguridad: la copia con permisos de administrador solo usa lo guardado en
#  su carpeta de Archivos de programa (solo un administrador puede cambiarla).
#  Si algo falla, cada parte se carga como antes (Cargar-Visual, etc.).
# ==========================================================================

# Tipos que define el código compilado junto (si ya hay uno, no se compila otra vez).
$Script:TiposNativos = @('PantallasMJB', 'ModoJuegoB.Iconos', 'ModoJuegoB.Memoria', 'ModoJuegoB.Visual', 'ModoJuegoB.Energia', 'ModoJuegoB.Recorte', 'ModoJuegoB.Dpi', 'ModoJuegoB.Tecla', 'ModoJuegoB.Foco')

# Código de las partes que antes estaban dentro de sus funciones.
$Script:CodigoEnergia = @'
[DllImport("powrprof.dll")] public static extern uint PowerSetActiveOverlayScheme(Guid OverlaySchemeGuid);
[DllImport("powrprof.dll")] public static extern uint PowerGetEffectiveOverlayScheme(out Guid EffectiveOverlayGuid);
[DllImport("powrprof.dll")] public static extern uint PowerGetActiveScheme(IntPtr UserRootPowerKey, out IntPtr ActivePolicyGuid);
[DllImport("powrprof.dll")] public static extern uint PowerReadACValueIndex(IntPtr RootPowerKey, ref Guid SchemeGuid, ref Guid SubGroupOfPowerSettingsGuid, ref Guid PowerSettingGuid, out uint AcValueIndex);
[DllImport("kernel32.dll")] public static extern IntPtr LocalFree(IntPtr hMem);
'@
$Script:CodigoRecorte = '[DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr h);'
$Script:CodigoDpi = '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
$Script:CodigoTecla = @'
[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
[DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint mapType);
'@
# Ventana en primer plano (0.1.23): devolver el foco al juego si al cerrar la tienda se lo quitan.
$Script:CodigoFoco = @'
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int cmd);
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
'@

# Separa las líneas "using ...;" del resto de un código C#.
function Separar-Usings([string]$Codigo) {
    $usings = New-Object System.Collections.ArrayList
    $cuerpo = New-Object System.Text.StringBuilder
    $arriba = $true
    foreach ($l in ($Codigo -split "`r?`n")) {
        if ($arriba -and $l -match '^\s*using\s+[\w\.]+\s*;\s*$') { [void]$usings.Add($l.Trim()); continue }
        if ($arriba -and $l.Trim() -eq '') { continue }
        $arriba = $false
        [void]$cuerpo.AppendLine($l)
    }
    return [pscustomobject]@{ Usings = @($usings); Cuerpo = $cuerpo.ToString() }
}

# Arma un solo código C# con todas las partes disponibles (puro: se prueba en Linux).
function Get-CodigoNativo {
    $partes = @()
    $ruta = Join-Path $PSScriptRoot 'PantallasMJB.cs'
    if (Test-Path -LiteralPath $ruta) { $partes += [IO.File]::ReadAllText($ruta) }
    foreach ($v in @('CodigoIconos', 'CodigoMemoria')) {
        $c = Get-Variable -Name $v -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        if ($c) { $partes += [string]$c }
    }
    $usings = New-Object System.Collections.ArrayList
    foreach ($u in @('using System;', 'using System.Runtime.InteropServices;')) { [void]$usings.Add($u) }
    $cuerpos = New-Object System.Text.StringBuilder
    foreach ($p in $partes) {
        $s = Separar-Usings $p
        foreach ($u in $s.Usings) { if (-not $usings.Contains($u)) { [void]$usings.Add($u) } }
        [void]$cuerpos.AppendLine($s.Cuerpo)
    }
    $clases = New-Object System.Text.StringBuilder
    foreach ($par in @(@('Visual', 'CodigoVisual'), @('Energia', 'CodigoEnergia'), @('Recorte', 'CodigoRecorte'), @('Dpi', 'CodigoDpi'), @('Tecla', 'CodigoTecla'), @('Foco', 'CodigoFoco'))) {
        $c = Get-Variable -Name $par[1] -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        if ($c) { [void]$clases.AppendLine("public class $($par[0]) {").AppendLine([string]$c).AppendLine('}') }
    }
    return (($usings -join "`r`n") + "`r`n" + $cuerpos.ToString() + "namespace ModoJuegoB {`r`n" + $clases.ToString() + "}`r`n")
}

function Get-HuellaTexto([string]$Texto) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ((($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Texto))) | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16) }
    finally { $sha.Dispose() }
}

# Carpeta donde se guarda lo compilado. Con permisos de administrador, solo la de
# Archivos de programa (si esta copia es la instalada); si no, ninguna (se compila en memoria).
function Get-CarpetaNativo {
    if ($env:MODOJUEGOB_CACHE_NATIVO) { return $env:MODOJUEGOB_CACHE_NATIVO }   # pruebas
    if ((Es-Windows) -and (Es-Administrador)) {
        if (-not (Get-Command Get-CarpetaInstalada -ErrorAction SilentlyContinue)) { return $null }
        $inst = Get-CarpetaInstalada
        if ($inst -and $Script:RaizApp -and $Script:RaizApp.StartsWith($inst, [StringComparison]::OrdinalIgnoreCase)) { return (Join-Path $inst 'cache') }
        return $null
    }
    return (Get-RutaDatos 'cache')
}

# Carga todo el código nativo de una vez. Devuelve 'guardado', 'compilado', 'memoria' o ''.
function Cargar-Nativo {
    foreach ($t in $Script:TiposNativos) { if ($t -as [type]) { return '' } }   # ya cargado (o a medias): no se repite
    if ($Script:NativoFallo) { return '' }
    $Script:NativoFallo = $true
    try { $codigo = Get-CodigoNativo } catch { return '' }
    $refs = @(); if ($PSVersionTable.PSVersion.Major -le 5) { $refs = @('System.Core') }
    $huella = Get-HuellaTexto ($codigo + '|' + $PSVersionTable.PSVersion.Major + '|' + [Environment]::Version)
    $carpeta = $null; try { $carpeta = Get-CarpetaNativo } catch { }
    if ($carpeta) {
        $dll = Join-Path $carpeta "nativo-$huella.dll"
        if (Test-Path -LiteralPath $dll) {
            try { Add-Type -Path $dll -ErrorAction Stop; $Script:NativoFallo = $false; return 'guardado' }
            catch { Remove-Item -LiteralPath $dll -Force -ErrorAction SilentlyContinue }
        }
        foreach ($t in $Script:TiposNativos) { if ($t -as [type]) { return '' } }
        try {
            New-Item -ItemType Directory -Force -Path $carpeta -ErrorAction Stop | Out-Null
            $tmp = Join-Path $carpeta ("nativo-$huella-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp')
            $p = @{ TypeDefinition = $codigo; OutputAssembly = $tmp; OutputType = 'Library'; ErrorAction = 'Stop' }
            if ($refs.Count) { $p.ReferencedAssemblies = $refs }
            Add-Type @p
            $cargado = $false; foreach ($t in $Script:TiposNativos) { if ($t -as [type]) { $cargado = $true } }
            if ($cargado) {
                # Esta versión de PowerShell ya lo cargó desde el temporal: se guarda una copia para la próxima.
                if (-not (Test-Path -LiteralPath $dll)) { Copy-Item -LiteralPath $tmp -Destination $dll -Force -ErrorAction SilentlyContinue }
                Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
            } else {
                if (Test-Path -LiteralPath $dll) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
                else { Move-Item -LiteralPath $tmp -Destination $dll -Force -ErrorAction Stop }
                Add-Type -Path $dll -ErrorAction Stop
            }
            # Las de versiones anteriores se borran pasado un tiempo (otra copia de la app puede estar usándolas).
            $limite = (Get-Date).AddDays(-14)
            Get-ChildItem -LiteralPath $carpeta -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'nativo-*' -and $_.Name -ne "nativo-$huella.dll" -and $_.LastWriteTime -lt $limite } |
                Remove-Item -Force -ErrorAction SilentlyContinue
            $Script:NativoFallo = $false
            return 'compilado'
        } catch {
            if (Get-Command Escribir-Log -ErrorAction SilentlyContinue) { Escribir-Log "No pude guardar el código compilado: $($_.Exception.Message)" 'aviso' }
            foreach ($t in $Script:TiposNativos) { if ($t -as [type]) { $Script:NativoFallo = $false; return 'compilado' } }
        }
    }
    try {
        $p = @{ TypeDefinition = $codigo; ErrorAction = 'Stop' }
        if ($refs.Count) { $p.ReferencedAssemblies = $refs }
        Add-Type @p
        $Script:NativoFallo = $false
        return 'memoria'
    } catch {
        if (Get-Command Escribir-Log -ErrorAction SilentlyContinue) { Escribir-Log "No pude compilar el código de Windows junto; cada parte se carga aparte: $($_.Exception.Message)" 'aviso' }
        return ''
    }
}
