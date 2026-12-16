# ==========================================================================
#  MODO JUEGO (versión B) - Permisos.ps1
#  Permiso de administrador UNA sola vez.
#  La primera vez que hace falta, Windows lo pide (aviso "Windows PowerShell").
#  Con ese permiso Modo Juego:
#    1. Copia sus archivos a "Archivos de programa\ModoJuegoB" (carpeta que solo
#       un administrador puede cambiar: así nadie puede colar otro programa).
#    2. Crea dos tareas programadas, "Activar" y "Restaurar", en la carpeta
#       \ModoJuegoB\ del Programador de tareas. NO tienen disparador: nunca se
#       ejecutan solas ni al encender la PC; solo cuando el usuario pulsa
#       Modo Juego o Restaurar PC.
#  Desde entonces Modo Juego arranca con permisos sin volver a preguntar.
#  Si se actualiza Modo Juego, se pide el permiso una vez más para copiar los
#  archivos nuevos. "Ajustes técnicos > Acerca de" permite quitarlo todo.
# ==========================================================================

$Script:CarpetaTareas = '\ModoJuegoB\'
$Script:TareasMJB = @{ Activar = 'ModoJuego.ps1'; Restaurar = 'RestaurarPC.ps1' }

function Get-CarpetaInstalada {
    $pf = $env:ProgramFiles
    if (-not $pf) { $pf = 'C:\Program Files' }
    return [IO.Path]::Combine($pf, 'ModoJuegoB')
}

# Huella de los archivos de la app (para saber si la copia instalada está al día)
function Get-HuellaApp([string]$CarpetaApp) {
    if (-not (Test-Path $CarpetaApp)) { return '' }
    $sb = New-Object Text.StringBuilder
    foreach ($f in @(Get-ChildItem $CarpetaApp -File | Sort-Object Name)) {
        $h = (Get-FileHash $f.FullName -Algorithm SHA256).Hash
        [void]$sb.Append($f.Name.ToLowerInvariant()).Append('=').Append($h).Append(';')
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes($sb.ToString())
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $sha.Dispose() }
}

# ¿El usuario de esta sesión es administrador del equipo (aunque ahora corra sin permisos)?
# Un usuario estándar no puede tener tareas con permisos: en ese caso se pide cada vez.
function Es-UsuarioAdministrador {
    if (Es-Administrador) { return $true }
    try { return [bool](@(& "$env:SystemRoot\System32\whoami.exe" /groups 2>$null) -match 'S-1-5-32-544') } catch { return $false }
}

function Get-UsuarioActual {
    try { return [Security.Principal.WindowsIdentity]::GetCurrent().Name } catch { return "$env:USERDOMAIN\$env:USERNAME" }
}

# Argumentos con los que la tarea abre el script instalado (puros: se prueban en Linux)
function Get-ArgumentosTarea([string]$Script, [string]$Datos) {
    $a = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Script`" -Elevado -DesdeTarea"
    if ($Datos) { $a += " -Datos `"$Datos`"" }
    return $a
}

# Quita la marca de "bajado de internet" de los archivos de la app, una vez por versión
# y carpeta (recorrer todos los archivos en cada arranque tomaba tiempo).
function Desbloquear-Archivos {
    $raiz = Split-Path $Script:RaizApp -Parent
    $marca = "$((Get-InfoVersion).Version)|$raiz"
    $cfg = Leer-Config
    if ([string]$cfg.Desbloqueado -eq $marca) { return }
    if (Es-Windows) { try { Get-ChildItem $raiz -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue } catch { } }
    $cfg = Leer-Config
    $cfg | Add-Member -Force NoteProperty Desbloqueado $marca; Guardar-Config $cfg
}

# Estado del permiso guardado: Listo (tareas + copia al día), Desactualizado o No
function Get-EstadoPermiso {
    if (-not (Es-Windows)) { return 'No' }
    $dest = Get-CarpetaInstalada
    $info = Leer-Json (Join-Path $dest 'instalado.json')
    if (-not $info) { return 'No' }
    if ((Get-CantidadTareas) -lt $Script:TareasMJB.Count) { return 'No' }
    if ($info.Huella -ne (Get-HuellaApp $Script:RaizApp)) { return 'Desactualizado' }
    return 'Listo'
}

# Cuántas tareas de la app existen. Primero por el Programador de tareas directamente
# (rápido); si eso falla, con los comandos de PowerShell (lentos al cargar).
function Get-CantidadTareas {
    try {
        $svc = New-Object -ComObject Schedule.Service; $svc.Connect()
        $carpeta = $svc.GetFolder($Script:CarpetaTareas.TrimEnd('\'))
        $n = 0; foreach ($t in $carpeta.GetTasks(0)) { if ($Script:TareasMJB.Contains([string]$t.Name)) { $n++ } }
        return $n
    } catch { }
    try { return @(Get-ScheduledTask -TaskPath $Script:CarpetaTareas -ErrorAction Stop).Count } catch { return 0 }
}

# Lanza una tarea de la app, igual: directo y, si falla, con el comando de PowerShell.
function Lanzar-Tarea([string]$Tarea) {
    try {
        $svc = New-Object -ComObject Schedule.Service; $svc.Connect()
        [void]$svc.GetFolder($Script:CarpetaTareas.TrimEnd('\')).GetTask($Tarea).Run($null)
        return
    } catch { }
    Start-ScheduledTask -TaskPath $Script:CarpetaTareas -TaskName $Tarea -ErrorAction Stop
}

# Solo con permisos de administrador. Copia la app y crea las tareas para $Usuario.
function Instalar-Permiso([string]$Usuario, [string]$Datos) {
    if (-not (Es-Administrador)) { return $false }
    $origen = Split-Path $Script:RaizApp -Parent
    $dest = Get-CarpetaInstalada
    try {
        # Se borra la copia anterior; la carpeta cache (código compilado) se vacía aparte, porque
        # si alguna copia con permisos sigue abierta su archivo está en uso (y no estorba: cada versión usa otro).
        if (Test-Path $dest) {
            Get-ChildItem -LiteralPath $dest -Force | Where-Object { $_.Name -ne 'cache' } | Remove-Item -Recurse -Force -ErrorAction Stop
            Get-ChildItem -LiteralPath (Join-Path $dest 'cache') -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        }
        New-Item -ItemType Directory -Path $dest -Force | Out-Null
        Copy-Item (Join-Path $origen 'app') (Join-Path $dest 'app') -Recurse -Force -ErrorAction Stop
        foreach ($f in @('LEEME.txt', 'README.md', 'CAMBIOS.md')) { $p = Join-Path $origen $f; if (Test-Path $p) { Copy-Item $p $dest -Force } }
        Get-ChildItem $dest -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
        Guardar-Json (Join-Path $dest 'instalado.json') ([pscustomobject]@{
            Version = (Get-InfoVersion).Version; Fecha = (Get-Date).ToString('s'); Origen = $origen; Huella = (Get-HuellaApp (Join-Path $dest 'app')) })

        $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $principal = New-ScheduledTaskPrincipal -UserId $Usuario -LogonType Interactive -RunLevel Highest
        # Prioridad 4 = normal (por defecto las tareas corren con prioridad baja, y los
        # programas que abren, como Afterburner, la heredarían).
        $ajustes = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable:$false `
            -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 2) -Priority 4
        foreach ($n in $Script:TareasMJB.Keys) {
            $script = Join-Path (Join-Path $dest 'app') $Script:TareasMJB[$n]
            $cmd = Get-ComandoOculto (Get-ArgumentosTarea $script $Datos) (Get-LanzadorOculto)
            $accion = New-ScheduledTaskAction -Execute $cmd.Programa -Argument $cmd.Argumentos -WorkingDirectory (Join-Path $dest 'app')
            $t = New-ScheduledTask -Action $accion -Principal $principal -Settings $ajustes -Description 'Game Mode Boost. Solo se ejecuta cuando el usuario abre Game Mode Boost o Game Mode Recovery; no tiene disparador.'
            Register-ScheduledTask -TaskPath $Script:CarpetaTareas -TaskName $n -InputObject $t -Force -ErrorAction Stop | Out-Null
        }
        Escribir-Log "Permiso guardado: app copiada a $dest y tareas creadas para $Usuario"
        return $true
    } catch {
        Escribir-Log "No se pudo guardar el permiso: $($_.Exception.Message)" 'error'
        return $false
    }
}

# Solo con permisos de administrador. Quita tareas y copia instalada.
function Quitar-Permiso {
    if (-not (Es-Administrador)) { return $false }
    $ok = $true
    foreach ($n in $Script:TareasMJB.Keys) {
        try { Unregister-ScheduledTask -TaskPath $Script:CarpetaTareas -TaskName $n -Confirm:$false -ErrorAction Stop } catch { }
    }
    try {
        $svc = New-Object -ComObject Schedule.Service; $svc.Connect()
        $svc.GetFolder('\').DeleteFolder($Script:CarpetaTareas.Trim('\'), 0)
    } catch { }
    $dest = Get-CarpetaInstalada
    if (Test-Path $dest) { try { Remove-Item $dest -Recurse -Force -ErrorAction Stop } catch { $ok = $false } }
    Escribir-Log $(if ($ok) { 'Permiso guardado quitado' } else { 'Permiso guardado quitado a medias (no se pudo borrar la carpeta)' })
    return $ok
}

# Pedido de arranque para la tarea (las tareas no reciben argumentos por cada uso)
function Guardar-Arranque([string]$Tarea, [int]$Nivel) {
    Guardar-Json (Get-RutaDatos 'arranque.json') ([pscustomobject]@{ Tarea = $Tarea; Nivel = $Nivel; Fecha = (Get-Date).ToString('s') })
}
function Leer-Arranque([string]$Tarea) {
    $r = Get-RutaDatos 'arranque.json'
    $a = Leer-Json $r
    Remove-Item $r -Force -ErrorAction SilentlyContinue
    if (-not $a -or $a.Tarea -ne $Tarea) { return $null }
    try { if (((Get-Date) - [datetime]$a.Fecha).TotalMinutes -gt 2) { return $null } } catch { return $null }
    return $a
}

# Desde la copia sin permisos: pasa el trabajo a la versión con permisos.
#   - Permiso guardado y al día: lanza la tarea, sin aviso de Windows.
#   - Si no: pide el permiso (aviso de Windows) y, si el usuario es administrador,
#     lo guarda para las próximas veces.
# Devuelve $true si otra copia con permisos se encarga (esta debe terminar).
function Pasar-AConPermiso([string]$Tarea, [string]$Script, [string[]]$Argumentos, [int]$Nivel, [string]$Estado) {
    if (-not $Estado) { $Estado = Get-EstadoPermiso }
    if ($Estado -eq 'Listo') {
        try {
            Guardar-Arranque $Tarea $Nivel
            Lanzar-Tarea $Tarea
            Escribir-Log "Abierto con el permiso guardado (tarea $Tarea)"
            return $true
        } catch {
            Remove-Item (Get-RutaDatos 'arranque.json') -Force -ErrorAction SilentlyContinue
            Escribir-Log "No se pudo usar el permiso guardado: $($_.Exception.Message)" 'aviso'
        }
    }
    $extra = @($Argumentos)
    if (Es-UsuarioAdministrador) { $extra += @('-GuardarPermiso', '-Usuario', "`"$(Get-UsuarioActual)`"", '-Datos', "`"$(Get-CarpetaDatos)`"") }
    return (Reabrir-ComoAdministrador $Script $extra)
}
