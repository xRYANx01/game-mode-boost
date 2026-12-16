# ==========================================================================
#  MODO JUEGO (versión B) - Accesos.ps1
#  Accesos directos del escritorio que abren Modo Juego SIN ventana negra.
#  Un acceso a un .bat abre primero una consola (cmd) que se ve un momento;
#  estos accesos abren Windows PowerShell sin consola (conhost --headless), ni
#  siquiera la de Windows Terminal, que en Windows 11 aparecía y se minimizaba.
#  Los .bat se quedan en la carpeta por si un acceso se borra.
# ==========================================================================

$Script:AccesosMJB = @(
    [pscustomobject]@{ Clave = 'Activar';   Nombre = 'Game Mode Boost';    Antes = 'Modo Juego B';       Bat = 'Game Mode Boost.bat';    BatAntes = 'Modo Juego.bat';      Script = 'ModoJuego.ps1';       Icono = '%SystemRoot%\System32\joy.cpl,0' }
    [pscustomobject]@{ Clave = 'Restaurar'; Nombre = 'Game Mode Recovery'; Antes = 'Restaurar PC B';     Bat = 'Game Mode Recovery.bat'; BatAntes = 'Restaurar PC.bat';              Script = 'RestaurarPC.ps1';     Icono = '%SystemRoot%\System32\rstrui.exe,0' }
    [pscustomobject]@{ Clave = 'Ajustes';   Nombre = 'Game Mode Settings'; Antes = 'Ajustes técnicos B'; Bat = 'Game Mode Settings.bat'; BatAntes = 'Ajustes tecnicos.bat';          Script = 'AjustesTecnicos.ps1'; Icono = '%SystemRoot%\System32\perfmon.exe,0' }
)
# Antes / BatAntes: nombres hasta la 0.1.6 (Modo Juego B). Al actualizar, los accesos con esos
# nombres exactos se rehacen con el nombre nuevo; si el usuario los renombró, se respeta su nombre.

function Get-ArgumentosAcceso([string]$Script) {
    return "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Script`""
}

# Acceso de versiones anteriores que abre PowerShell directo con uno de nuestros scripts
# (en Windows 11 muestra la ventana de Windows Terminal): devuelve cuál, para rehacerlo.
function Get-AccesoAntiguo([string]$Destino, [string]$Argumentos, [string]$RaizPaquete) {
    if (-not $Destino -or $Destino -notmatch '(?i)\\powershell\.exe$' -or -not $RaizPaquete) { return $null }
    $app = $RaizPaquete.TrimEnd('\', '/') + '\app\'
    foreach ($a in $Script:AccesosMJB) { if ($Argumentos.IndexOf($app + $a.Script, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $a } }
    return $null
}

# Si un acceso apunta a uno de nuestros .bat (de esta misma carpeta), devuelve cuál.
function Get-AccesoNuestro([string]$Destino, [string]$RaizPaquete) {
    if (-not $Destino -or -not $RaizPaquete) { return $null }
    $i = $Destino.LastIndexOfAny([char[]]@('\', '/'))
    if ($i -lt 0) { return $null }
    $dir = $Destino.Substring(0, $i); $nom = $Destino.Substring($i + 1)
    if ($dir.TrimEnd('\', '/') -ine $RaizPaquete.TrimEnd('\', '/')) { return $null }
    foreach ($a in $Script:AccesosMJB) { if ($a.Bat -ieq $nom -or ($a.BatAntes -and $a.BatAntes -ieq $nom)) { return $a } }
    return $null
}

function Guardar-Acceso([string]$Archivo, $A, [string]$RaizPaquete, [string]$IconoPrevio) {
    $ws = New-Object -ComObject WScript.Shell
    $l = $ws.CreateShortcut($Archivo)
    $cmd = Get-ComandoOculto (Get-ArgumentosAcceso (Join-Path (Join-Path $RaizPaquete 'app') $A.Script)) (Get-LanzadorOculto)
    $l.TargetPath = $cmd.Programa
    $l.Arguments = $cmd.Argumentos
    $l.WorkingDirectory = Join-Path $RaizPaquete 'app'
    $l.WindowStyle = 7   # minimizado: la consola no aparece en pantalla
    $l.IconLocation = $(if ($IconoPrevio -and $IconoPrevio -notmatch '^,?0?$') { $IconoPrevio } else { [Environment]::ExpandEnvironmentVariables($A.Icono) })
    $l.Description = "$(Get-NombreApp): $($A.Nombre)"
    $l.Save()
}

# Cambia los accesos del escritorio que abren nuestros .bat por accesos sin ventana negra.
# Devuelve cuántos cambió. No crea accesos nuevos.
function Actualizar-Accesos {
    if (-not (Es-Windows)) { return 0 }
    $raiz = Split-Path $Script:RaizApp -Parent
    $n = 0
    try {
        $ws = New-Object -ComObject WScript.Shell
        foreach ($f in @(Get-ChildItem ([Environment]::GetFolderPath('Desktop')) -Filter *.lnk -ErrorAction SilentlyContinue)) {
            $l = $ws.CreateShortcut($f.FullName)
            $a = Get-AccesoNuestro $l.TargetPath $raiz
            if (-not $a -and (Get-LanzadorOculto)) { $a = Get-AccesoAntiguo $l.TargetPath ([string]$l.Arguments) $raiz }
            if (-not $a) { continue }
            $archivo = $f.FullName
            if ($a.Antes -and $f.BaseName -ieq $a.Antes) {
                $nuevo = Join-Path $f.DirectoryName "$($a.Nombre).lnk"
                if (-not (Test-Path $nuevo)) { $archivo = $nuevo }
            }
            Guardar-Acceso $archivo $a $raiz ([string]$l.IconLocation)
            if ($archivo -ne $f.FullName) { Remove-Item $f.FullName -Force -ErrorAction SilentlyContinue }
            $n++
        }
        if ($n -gt 0) { Escribir-Log "Accesos del escritorio actualizados para abrir sin ventana negra: $n" }
    } catch { }
    return $n
}

# ¿Hay ya en el escritorio algún acceso a esta copia de Modo Juego (de cualquier tipo)?
function Test-HayAccesos {
    if (-not (Es-Windows)) { return $true }
    $raiz = Split-Path $Script:RaizApp -Parent
    try {
        $ws = New-Object -ComObject WScript.Shell
        foreach ($f in @(Get-ChildItem ([Environment]::GetFolderPath('Desktop')) -Filter *.lnk -ErrorAction SilentlyContinue)) {
            $l = $ws.CreateShortcut($f.FullName)
            if (Get-AccesoNuestro $l.TargetPath $raiz) { return $true }
            if ([string]$l.Arguments -like "*$raiz*") { return $true }
        }
    } catch { return $true }
    return $false
}

# Crea (o rehace) los tres accesos en el escritorio. Devuelve los nombres creados.
function Crear-Accesos {
    $raiz = Split-Path $Script:RaizApp -Parent
    $escritorio = [Environment]::GetFolderPath('Desktop')
    $hechos = @()
    foreach ($a in $Script:AccesosMJB) {
        Guardar-Acceso (Join-Path $escritorio "$($a.Nombre).lnk") $a $raiz ''
        $hechos += $a.Nombre
    }
    Escribir-Log "Accesos creados en el escritorio: $($hechos -join ', ')"
    return $hechos
}
