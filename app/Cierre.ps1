# ==========================================================================
#  MODO JUEGO (versión B) - Cierre.ps1
#  Cierra lo que no hace falta para jugar (con las mismas listas y la misma
#  forma que la versión A) y lo vuelve a abrir al restaurar, sin permisos de
#  administrador aunque Modo Juego los tenga.
#   - Programas de fondo: se piden cerrar y, si siguen, se cierran a la fuerza.
#   - Navegadores y documentos: solo se piden cerrar (como pulsar la X); si
#     tienen algo sin guardar se quedan abiertos.
#   - Claude (app de escritorio y Claude Code): se cierra entero, con las
#     consolas que abrió, sin tocar la cadena de procesos de Modo Juego.
#   - Copilot y otras IA en segundo plano (0.1.21): se cierran como los
#     programas de fondo; se reconocen por el nombre o por la carpeta de la app.
#   - Si algo cerrado se vuelve a abrir solo en unos segundos, se cierra otra vez.
#   - Ventanas del Explorador: se cierran y se reabren en las mismas carpetas.
#   - Discord, Spotify...: no se cierran, se les baja la prioridad.
# ==========================================================================

$Script:ProgramasACerrar = @(
    'OneDrive','ms-teams','Teams','Skype','Zoom','PhoneExperienceHost','Widgets','WidgetService',
    'Copilot','Cortana','AdobeCollabSync','CCXProcess','Creative Cloud','AdobeOP',
    'utweb','qbittorrent','AMDNoiseSuppression',
    'CalculatorApp','SystemSettings','Photos','PhotosApp','Taskmgr',
    'WidgetBoard','MicrosoftStartFeedProvider','CrossDeviceResume','AppActions','XboxPcAppFT','OneDrive.Sync.Service',
    'NitroSense','QuickPanel','QuickPanelOSD','ReflectUI','ReflectMonitor','nearby_share','NearbyShare',
    'Dropbox','GoogleDriveFS','iCloudDrive','iCloudServices','ArmouryCrate','LenovoVantage',
    # 0.1.21: actualizadores y fondos de pantalla animados (no hacen falta para jugar)
    'GoogleUpdate','MicrosoftEdgeUpdate','AdobeARM','jusched','CCleaner64','CCleanerBrowser',
    'wallpaper32','wallpaper64','Lively','Rainmeter',
    # 0.1.25: programa de mejora de experiencia de Acer y actualizador de apps de fabricante
    'AppMonitorPlugIn','HostAppServiceUpdater',
    # 0.1.34: Reproductor multimedia nuevo (app de la Tienda sin ventana propia: se cierra y
    # Recovery lo vuelve a abrir, vacío)
    'Microsoft.Media.Player'
)
# 0.1.25: procesos que se cierran solo si están en una carpeta concreta (el mismo nombre
# lo usan otros programas: CefSharp lo llevan muchas apps, aquí solo el panel de Acer).
$Script:CerrarPorRuta = @(
    @{ Nombre = 'CefSharp.BrowserSubprocess'; Ruta = '(?i)\\Acer\\' }
)
# Inteligencias artificiales en segundo plano (0.1.21). Claude va aparte (opción "Cerrar Claude").
$Script:IAsACerrar = @(
    'Copilot','M365Copilot','Microsoft.Copilot','CopilotNative','ChatGPT','Perplexity','Gemini','Grok','DeepSeek',
    'ollama','ollama app','ollama_llama_server','LM Studio','Msty','GPT4All','Poe','Character.AI'
)
# Apps de IA reconocidas por su carpeta (apps de la Tienda con otro nombre de proceso)
$Script:PatronRutaIA = '(?i)\\WindowsApps\\(Microsoft\.Copilot|Microsoft\.MicrosoftOfficeHub|OpenAI\.ChatGPT|[^\\]*Perplexity|[^\\]*Gemini)[^\\]*\\|\\Programs\\(Ollama|LM Studio|Jan|Msty|Perplexity|ChatGPT)\\|\\Ollama\\'
# Software de la gráfica AMD: solo si la AMD es la integrada y se juega con otra
$Script:ProgramasRadeon = @('RadeonSoftware','AMDRSServ','AMDRSSrcExt','cncmd','AUEPMaster')
# Se piden cerrar como al pulsar la X; nunca se fuerzan (no se pierde trabajo)
$Script:NavegadoresACerrar = @(
    'brave','chrome','firefox','opera','opera_gx','vivaldi','msedge',
    # 0.1.34: otros navegadores y el Reproductor de Windows clásico (no hacen falta para jugar)
    'floorp','librewolf','waterfox','thorium','wmplayer',
    'Notepad','mspaint','SnippingTool','WINWORD','EXCEL','POWERPNT','olk','OUTLOOK','Acrobat','AcroRd32'
)
# EpicWebHelper no se toca desde la 0.1.8: lo usa la superposición de Epic (logros).
$Script:PrioridadBaja = @('Discord','Spotify','steamwebhelper','msedgewebview2')
# Procesos de Windows que no se pueden cerrar: prioridad mínima y memoria vaciada (vuelve sola)
$Script:ProgramasRecortar = @('SearchHost','StartMenuExperienceHost','TextInputHost','ShellExperienceHost','LockApp','nvcontainer')
# Los abre Windows o su programa principal cuando hacen falta: se cierran pero no se reabren
$Script:NoReabrir = @(
    'Widgets','WidgetService','Copilot','Cortana','PhoneExperienceHost','CCXProcess','AdobeCollabSync',
    'SearchHost','CalculatorApp','SystemSettings','Photos','PhotosApp','Taskmgr','mspaint','SnippingTool',
    'WINWORD','EXCEL','POWERPNT','olk','OUTLOOK','Acrobat','AcroRd32',
    'WidgetBoard','MicrosoftStartFeedProvider','CrossDeviceResume','AppActions','XboxPcAppFT',
    'AMDRSServ','AMDRSSrcExt','cncmd','ReflectMonitor','QuickPanelOSD',
    'AppMonitorPlugIn','HostAppServiceUpdater','CefSharp.BrowserSubprocess'
)
# Se reabren con su tarea de inicio de Windows (vuelven minimizados, como al encender)
$Script:TareasDeInicio = @{ 'NitroSense' = 'NitroSenseLauncher'; 'QuickPanel' = 'QuickPanelLauncher'; 'RadeonSoftware' = 'StartCN' }

# 0.1.36: tareas programadas que vuelven a abrir un programa que Boost cierra. Quick Share de Google
# se reabre cada 15 minutos con su tarea "Quick Share Relaunch" y, al abrirse en plena partida, le
# quitaba el foco al juego (Fortnite pasaba a ventana y se quedaba sin sonido hasta Alt+Tab). Mientras
# Boost está activo la tarea queda pausada (deshabilitada) y Game Mode Recovery la vuelve a encender,
# solo si estaba encendida antes de Boost.
$Script:TareasQueReabren = @(
    [pscustomobject]@{ Ruta = '\Google\'; Nombre = 'Quick Share Relaunch'; Programa = 'Quick Share' }
)

# De las tareas encontradas, las que hay que pausar: las de la lista que no estén ya deshabilitadas (función pura).
function Get-TareasAPausar($Encontradas) {
    @(@($Encontradas) | Where-Object {
        $t = $_
        $t -and [string]$t.State -ne 'Disabled' -and @($Script:TareasQueReabren | Where-Object { $_.Ruta -eq [string]$t.TaskPath -and $_.Nombre -eq [string]$t.TaskName }).Count -gt 0
    })
}

# Pausa las tareas que reabren programas. Cada tarea se anota en el diario ANTES de pausarla (como el
# resto de cambios), para que Recovery la vuelva a encender aunque Boost se corte a mitad de este paso;
# si no se pudo pausar se quita de la nota, y si al final no se pausó ninguna, la nota se borra (así
# Recovery no pide permiso de administrador por nada).
function Pausar-TareasQueReabren($Diario) {
    $encontradas = @()
    foreach ($t in $Script:TareasQueReabren) { try { $encontradas += @(Get-ScheduledTask -TaskPath $t.Ruta -TaskName $t.Nombre -ErrorAction Stop) } catch { } }
    $pausar = @(Get-TareasAPausar $encontradas)
    $res = [pscustomobject]@{ Pausadas = @(); Fallidas = @() }
    if ($pausar.Count -eq 0) { return $res }
    $registro = [pscustomobject]@{ Tareas = @() }
    Anotar-Cambio $Diario 'TareasPausadas' $registro
    foreach ($t in $pausar) {
        $item = [pscustomobject]@{ Ruta = [string]$t.TaskPath; Nombre = [string]$t.TaskName }
        $registro.Tareas = @($res.Pausadas) + @($item)
        try { Guardar-Diario $Diario } catch { }
        try {
            Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction Stop | Out-Null
            $res.Pausadas = @($res.Pausadas) + @($item)
        } catch {
            $res.Fallidas = @($res.Fallidas) + @([string]$t.TaskName)
            $registro.Tareas = @($res.Pausadas)
            try { Guardar-Diario $Diario } catch { }
        }
    }
    if (@($res.Pausadas).Count -eq 0) {
        $Diario.Cambios = @(@(Como-Arreglo $Diario.Cambios) | Where-Object { -not [object]::ReferenceEquals($_.Datos, $registro) })
        try { Guardar-Diario $Diario } catch { }
    }
    return $res
}

# Vuelve a encender las tareas que pausó Boost. Una tarea que ya no existe (programa desinstalado)
# cuenta como hecha. Devuelve $true si todas quedaron encendidas.
function Restaurar-TareasPausadas($Datos) {
    $ok = $true
    foreach ($t in @(Como-Arreglo $Datos.Tareas)) {
        if (-not $t -or -not $t.Nombre) { continue }
        # Solo "no existe" cuenta como hecha; cualquier otro error (servicio sin responder, acceso denegado)
        # deja la tarea pendiente para el próximo Recovery.
        $existe = $null
        try { $existe = Get-ScheduledTask -TaskPath $t.Ruta -TaskName $t.Nombre -ErrorAction Stop }
        catch { if ([string]$_.CategoryInfo.Category -eq 'ObjectNotFound') { continue } else { $ok = $false; continue } }
        if (-not $existe) { continue }
        try { Enable-ScheduledTask -TaskPath $t.Ruta -TaskName $t.Nombre -ErrorAction Stop | Out-Null } catch { $ok = $false }
    }
    return $ok
}


# Nunca se tocan: lanzadores de juegos, herramientas de juego, consolas y Windows.
$Script:NoCerrar = @(
    'steam','steamwebhelper','EpicGamesLauncher','EpicWebHelper','EOSOverlayRenderer-Win64-Shipping','EOSOverlayRenderer','EpicOnlineServicesUserHelper','EADesktop','EABackgroundService','EALauncher',
    'Battle.net','Agent','RiotClientServices','RiotClientUx','LeagueClient','LeagueClientUx',
    'upc','UbisoftConnect','GalaxyClient','MinecraftLauncher','XboxPcApp','RockstarService',
    'Discord','obs64','MSIAfterburner','RTSS','RTSSHooksLoader64','RTSSHooksLoader','EncoderServer','EncoderServer64',
    'NVIDIA app','NVIDIA Overlay','NVIDIA Share',
    # 0.1.30: superposiciones que dibujan los avisos de logros: nunca se cierran (Ubisoft solo se
    # protege; desde la 0.1.32 no se le sube la prioridad)
    'GameBar','GameBarFTServer','GameOverlayUI','IGOProxy64','IGOProxy','UplayWebCore',
    'powershell','pwsh','cmd','conhost','WindowsTerminal','OpenConsole','explorer'
)
# Lanzadores y gestores de mods: Game Mode Boost nunca los cierra (pueden estar
# lanzando el juego, como KYBER con Star Wars Battlefront II, que usa Maxima en vez del
# lanzador de EA). Se reconocen por el nombre, aunque no estén en ninguna lista.
$Script:PatronMods = '(?i)kyber|maxima|vortex|mod ?organizer|r2modman|thunderstore|curseforge|overwolf|frosty|mod ?manager|nexus ?mods|reloaded-?ii|skse|f4se|sksevr|prism ?launcher|multimc|lunar ?client|badlion'

function Es-ProcesoDeMods([string]$Nombre) { return ([bool]$Nombre -and $Nombre -match $Script:PatronMods) }

# ¿Es una IA en segundo plano? Por el nombre del proceso o por la carpeta de su app.
# Claude no entra aquí (tiene su propia opción) ni nada de Windows o de los juegos.
function Es-ProcesoIA([string]$Nombre, [string]$Ruta) {
    if (-not $Nombre) { return $false }
    if ($Nombre -match '(?i)^claude' -or $Script:NoCerrar -contains $Nombre) { return $false }
    if ($Ruta -and $Ruta -match $Script:CarpetasDeJuegos) { return $false }
    if ($Ruta -and $env:windir -and $Ruta -like "$env:windir\*") { return $false }
    if ($Script:IAsACerrar -contains $Nombre) { return $true }
    return ([bool]$Ruta -and $Ruta -match $Script:PatronRutaIA -and $Nombre -notmatch '(?i)^msedgewebview2$')
}

# Windows los reabre en cuanto se cierran: no cuentan como aviso.
$Script:RelanzaWindows = @('Widgets', 'WidgetService', 'WidgetBoard')
$Script:CarpetasDeJuegos = '\\steamapps\\|\\Epic Games\\|\\Riot Games\\|\\EA Games\\|\\Ubisoft\\|\\XboxGames\\|\\GOG Galaxy\\Games\\|\\Games\\'

# ---------- Funciones puras (se prueban en Linux) ----------
function Es-Protegido($Proc, [string[]]$Extra) {
    if ($Proc.Id -eq $PID) { return $true }
    if ($Script:NoCerrar -contains $Proc.ProcessName -or $Extra -contains $Proc.ProcessName) { return $true }
    if (Es-ProcesoDeMods $Proc.ProcessName) { return $true }
    $ruta = $null; try { $ruta = $Proc.Path } catch { }
    if (-not $ruta) { return $true }
    if ($ruta -like "$env:windir\*") { return $true }
    if ($ruta -match $Script:CarpetasDeJuegos) { return $true }
    return $false
}

# Lista de lo que se cierra según el plan (sin los que el usuario protegió).
function Get-ListaACerrar($Parametros, [string[]]$Extra) {
    $l = @($Script:ProgramasACerrar)
    if ($Parametros -and $Parametros.CerrarRadeon) { $l += $Script:ProgramasRadeon }
    return @($l | Where-Object { $Extra -notcontains $_ -and $Script:NoCerrar -notcontains $_ -and -not (Es-ProcesoDeMods $_) })
}

# Cerrados que pueden volver a abrirse solos y conviene revisar (sin los widgets, que Windows reabre siempre)
function Get-Relanzados([string[]]$Cerrados, [string[]]$Ignorar) {
    return @($Cerrados | Where-Object { $_ -and $Ignorar -notcontains $_ } | Select-Object -Unique)
}

# ¿Se cierra este proceso por su carpeta? (0.1.25) Sin ruta no se cierra nada.
function Debe-CerrarPorRuta([string]$Nombre, [string]$Ruta) {
    if (-not $Nombre -or -not $Ruta) { return $false }
    if ($Ruta -match $Script:CarpetasDeJuegos) { return $false }
    foreach ($r in $Script:CerrarPorRuta) { if ($r.Nombre -eq $Nombre -and $Ruta -match $r.Ruta) { return $true } }
    return $false
}

# 0.1.34: quita los procesos instalados en una carpeta de juegos conocida ($Script:CarpetasDeJuegos). Los
# que no dejan ver su ruta se mantienen en la lista (se cierran como antes de la 0.1.34). La ruta de
# cada proceso se lee una sola vez y se guarda por su Id y nombre (se vacía en cada cierre y en cada
# Recovery): leerla es lento y esto se usa en esperas.
$Script:RutaPorProceso = @{}
function Quitar-DeCarpetasJuegos($Procesos) {
    @(@($Procesos) | Where-Object {
        if (-not $_) { return $false }
        $id = 0; try { if ($null -ne $_.Id) { $id = [int]$_.Id } } catch { }
        $clave = "$id|$($_.ProcessName)"
        $r = $null
        if ($id -gt 0 -and $Script:RutaPorProceso.ContainsKey($clave)) { $r = $Script:RutaPorProceso[$clave] }
        else { try { $r = [string]$_.Path } catch { }; if ($id -gt 0 -and $r) { $Script:RutaPorProceso[$clave] = $r } }   # una ruta vacía se vuelve a leer
        -not ($r -and $r -match $Script:CarpetasDeJuegos)
    })
}

# Título de una ventana con cambios sin guardar ("*Documento" o "Documento*")
function Test-SinGuardar([string]$Titulo) { return ($Titulo -match '^\*|\*\s|\*$') }

# Identificador de una app de la Tienda/MSIX a partir de su carpeta en WindowsApps
#   ...\WindowsApps\Claude_1.0.0_x64__pzs8sxrjxfjjc\app\claude.exe -> Claude_pzs8sxrjxfjjc
function Get-FamiliaPaquete([string]$Ruta) {
    if ($Ruta -notlike '*\WindowsApps\*') { return '' }
    $carpeta = ($Ruta -split '\\WindowsApps\\')[1].Split('\')[0]
    return ($carpeta -replace '_[^_]+_[^_]+__', '_')
}

# Procesos de Modo Juego y sus "padres" (por si se abrió desde una consola de Claude):
# nunca se cierran.
function Get-CadenaPropia($Todos, [int]$Desde) {
    $res = @(); $x = $Desde
    while ($x) {
        $res += $x
        $padre = @($Todos | Where-Object { [int]$_.ProcessId -eq $x })
        if ($padre.Count -eq 0) { break }
        $x = [int]$padre[0].ParentProcessId
        if ($res -contains $x) { break }
    }
    return $res
}

# Hijos (hasta 6 niveles) de unos procesos, sin la cadena propia ni los propios procesos raíz.
function Get-Descendientes($Todos, [int[]]$Raices, [int[]]$Protegidos, [string]$NombreRaiz) {
    $hijos = @(); $nivel = $Raices
    for ($k = 0; $k -lt 6 -and $nivel.Count -gt 0; $k++) {
        $nivel = @($Todos | Where-Object { $nivel -contains [int]$_.ParentProcessId -and $_.Name -ne $NombreRaiz -and $Protegidos -notcontains [int]$_.ProcessId } | ForEach-Object { [int]$_.ProcessId })
        $hijos += $nivel
    }
    return $hijos
}

# ---------- Lado real (Windows) ----------
function Get-AppIdTienda([string]$Ruta) {
    $fam = Get-FamiliaPaquete $Ruta
    if (-not $fam) { return '' }
    try { $app = @(Get-StartApps | Where-Object { $_.AppID -like "$fam!*" })[0]; if ($app) { return [string]$app.AppID } } catch { }
    return ''
}

function Get-LineaComandos([int]$IdProceso) {
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$IdProceso" -ErrorAction SilentlyContinue
    if ($p) { return [string]$p.CommandLine }
    return ''
}

# Datos para volver a abrir un programa (ruta, argumentos del proceso principal, app de la Tienda)
function Get-InfoReabrir([string]$Nombre, $Procs, $Todos) {
    if ($Script:NoReabrir -contains $Nombre) { return $null }
    $conRuta = @($Procs | Where-Object { $_.Path })
    if ($conRuta.Count -eq 0) { return $null }
    $ruta = @($conRuta | Where-Object { $_.Path -like '*\WindowsApps\*' } | ForEach-Object { $_.Path })[0]
    if (-not $ruta) { $ruta = $conRuta[0].Path }
    $ids = @($Procs | ForEach-Object { $_.Id })
    $args0 = ''
    foreach ($p in @($Procs | Where-Object { $_.Path -eq $ruta })) {
        $w = @($Todos | Where-Object { [int]$_.ProcessId -eq $p.Id })[0]
        if ($w -and $ids -notcontains [int]$w.ParentProcessId) {
            $cl = [string]$w.CommandLine
            if ($cl -match '^\s*"[^"]+"\s*(.*)$') { $args0 = $Matches[1] } elseif ($cl -match '^\s*\S+\s+(.*)$') { $args0 = $Matches[1] }
            break
        }
    }
    if ($args0 -match '--type=') { $args0 = '' }
    return [pscustomobject]@{ Nombre = $Nombre; Ruta = $ruta; Argumentos = $args0.Trim(); AppId = (Get-AppIdTienda $ruta); Tarea = $Script:TareasDeInicio[$Nombre] }
}

function Aplicar-CerrarApps {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $Script:RutaPorProceso = @{}
    $par = $Accion.Parametros
    $config = Leer-Config
    $extra = @(Como-Arreglo $config.NoCerrarExtra)
    $sesion = (Get-Process -Id $PID).SessionId
    $todos = @()
    if (-not $Prueba) { $todos = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue) }
    $propios = @(Get-CadenaPropia $todos $PID)
    $reabrir = New-Object System.Collections.ArrayList
    $detalles = New-Object System.Collections.ArrayList
    $avisos = New-Object System.Collections.ArrayList
    # 0.1.23: se anota en el diario desde el principio y se guarda tras cada programa cerrado,
    # para que Game Mode Recovery los vuelva a abrir aunque Boost se corte a mitad de este paso.
    $registroApps = [pscustomobject]@{ Reabrir = @(); Carpetas = @(); Prioridades = @() }
    Anotar-Cambio $Diario 'AppsCerradas' $registroApps
    # 0.1.36: antes de cerrar nada, se pausan las tareas que volverían a abrir lo cerrado en plena partida.
    if (-not $Prueba) {
        try {
            $tp = Pausar-TareasQueReabren $Diario
            foreach ($x in @($tp.Pausadas)) { [void]$detalles.Add("Pausada la tarea que vuelve a abrir $(@($Script:TareasQueReabren | Where-Object { $_.Nombre -eq $x.Nombre })[0].Programa) (Recovery la vuelve a encender)") }
            foreach ($x in @($tp.Fallidas)) { [void]$avisos.Add("No pude pausar la tarea $x`: el programa puede volver a abrirse a mitad de partida") }
        } catch { }
    }
    $guardarParcial = { $registroApps.Reabrir = @($reabrir); try { Guardar-Diario $Diario } catch { } }
    $agregar = { param($i) if ($i -and @($reabrir | Where-Object { $_.Nombre -eq $i.Nombre }).Count -eq 0) { [void]$reabrir.Add($i); & $guardarParcial } }
    $deEsteUsuario = { param($n) @(Get-Process -Name $n -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sesion -and $propios -notcontains $_.Id }) }
    # 0.1.34: los procesos que se pueden cerrar con ese nombre: nunca los instalados en una carpeta de juegos
    $vivos = { param($n) @(Quitar-DeCarpetasJuegos (& $deEsteUsuario $n)) }
    # Un proceso cerrado a la fuerza tarda unos instantes en desaparecer: esperar hasta $ms antes de decidir.
    $esperarSalida = { param($n, $ms) $lim = (Get-Date).AddMilliseconds($ms); while ((Get-Date) -lt $lim -and (& $vivos $n).Count -gt 0) { Esperar 250 }; return ((& $vivos $n).Count -eq 0) }

    $cerradosFondo = New-Object System.Collections.ArrayList
    # 1) Programas de fondo: X y, si siguen, a la fuerza
    foreach ($n in (Get-ListaACerrar $par $extra)) {
        $procs = @(& $vivos $n)
        if ($procs.Count -eq 0) { continue }
        if ($Prueba) { [void]$detalles.Add("Se cerraría: $n"); continue }
        $info = Get-InfoReabrir $n $procs $todos
        foreach ($p in $procs) { if ($p.MainWindowHandle -ne [IntPtr]::Zero) { [void]$p.CloseMainWindow() } }
        Esperar 1500
        & $vivos $n | Stop-Process -Force -ErrorAction SilentlyContinue
        if (-not (& $esperarSalida $n 3000)) {
            # Windows vuelve a abrir los widgets al instante (0.1.13): no es un error, solo se anota.
            if ($Script:RelanzaWindows -contains $n) { [void]$detalles.Add("${n}: Windows lo vuelve a abrir solo") } else { [void]$avisos.Add("$n no se pudo cerrar (Windows lo mantiene)") }
            continue
        }
        & $agregar $info
        [void]$cerradosFondo.Add($n)
        [void]$detalles.Add("Cerrado: $n")
    }

    # 1b) Copilot y otras IA en segundo plano (0.1.21), igual que los programas de fondo
    $nombresIA = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sesion -and $propios -notcontains $_.Id } | Where-Object {
        $r = $null; try { $r = $_.Path } catch { }
        Es-ProcesoIA $_.ProcessName $r } | ForEach-Object { $_.ProcessName } | Select-Object -Unique)
    foreach ($n in $nombresIA) {
        if ($extra -contains $n -or $cerradosFondo -contains $n) { continue }
        $procs = & $vivos $n
        if ($procs.Count -eq 0) { continue }
        if ($Prueba) { [void]$detalles.Add("Se cerraría (IA): $n"); continue }
        $info = Get-InfoReabrir $n $procs $todos
        foreach ($p in $procs) { if ($p.MainWindowHandle -ne [IntPtr]::Zero) { [void]$p.CloseMainWindow() } }
        Esperar 1500
        & $vivos $n | Stop-Process -Force -ErrorAction SilentlyContinue
        if (-not (& $esperarSalida $n 3000)) { [void]$avisos.Add("$n no se pudo cerrar"); continue }
        & $agregar $info
        [void]$cerradosFondo.Add($n)
        [void]$detalles.Add("Cerrado: $n (IA)")
    }

    # 1c) Procesos que solo se cierran desde una carpeta concreta (0.1.25: navegador interno del panel de Acer)
    if (-not $Prueba) {
        $porRuta = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sesion -and $propios -notcontains $_.Id -and $extra -notcontains $_.ProcessName } | Where-Object {
            $r = $null; try { $r = $_.Path } catch { }
            Debe-CerrarPorRuta $_.ProcessName $r })
        if ($porRuta.Count -gt 0) {
            $nombresRuta = @($porRuta | ForEach-Object { $_.ProcessName } | Select-Object -Unique)
            $porRuta | Stop-Process -Force -ErrorAction SilentlyContinue
            Esperar 1000
            [void]$detalles.Add("Cerrado: $($nombresRuta -join ', ') ($($porRuta.Count) proceso(s) del panel de Acer)")
        }
    }

    # 2) Navegadores y documentos: solo como al pulsar la X
    foreach ($n in $Script:NavegadoresACerrar) {
        if ($extra -contains $n) { continue }
        # 0.1.34: nunca un programa instalado en una carpeta de juegos (un juego o su lanzador con el mismo nombre):
        # se filtra en cada paso (esperar, comprobar y cerrar), no solo al principio
        $procs = @(& $vivos $n)
        if ($procs.Count -eq 0) { continue }
        $sinGuardar = @($procs | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero -and (Test-SinGuardar $_.MainWindowTitle) })
        if ($sinGuardar.Count -gt 0) { [void]$avisos.Add("$n tiene cambios sin guardar: se deja abierto"); continue }
        if ($Prueba) { [void]$detalles.Add("Se cerraría: $n"); continue }
        $info = Get-InfoReabrir $n $procs $todos
        foreach ($p in $procs) { if ($p.MainWindowHandle -ne [IntPtr]::Zero) { [void]$p.CloseMainWindow() } }
        $lim = (Get-Date).AddSeconds(6)
        while ((Get-Date) -lt $lim -and @(& $vivos $n | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }).Count -gt 0) { Esperar 400 }
        if (@(& $vivos $n | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }).Count -gt 0) {
            [void]$avisos.Add("$n sigue abierto (¿algo sin guardar?). Ciérralo tú si no lo necesitas")
        } else {
            Esperar 1500
            & $vivos $n | Stop-Process -Force -ErrorAction SilentlyContinue   # procesos sueltos sin ventana
            & $agregar $info
            [void]$detalles.Add("Cerrado: $n")
        }
    }

    # 3) Ventanas del Explorador de archivos (la barra de tareas sigue)
    $carpetas = @()
    if ($par.Explorador -and -not $Prueba) {
        try {
            $shell = New-Object -ComObject Shell.Application
            $ventanas = @($shell.Windows() | Where-Object { $_.FullName -like '*\explorer.exe' })
            foreach ($v in $ventanas) {
                $ruta = $null; try { $ruta = $v.Document.Folder.Self.Path } catch { }
                if ($ruta -and $carpetas -notcontains $ruta -and $ruta -notmatch '^::') { $carpetas += $ruta }
                try { $v.Quit() } catch { }
            }
            $registroApps.Carpetas = @($carpetas | Select-Object -First 15); & $guardarParcial
            if ($ventanas.Count -gt 0) { [void]$detalles.Add("Cerradas $($ventanas.Count) ventana(s) del Explorador de archivos") }
        } catch { }
    }

    # 4) Claude, al final (app de escritorio y Claude Code con sus consolas)
    if ($par.CerrarClaude -and $extra -notcontains 'claude') {
        $procs = & $deEsteUsuario 'claude'
        if ($procs.Count -gt 0) {
            if ($Prueba) { [void]$detalles.Add('Se cerraría: Claude') }
            else {
                $info = Get-InfoReabrir 'claude' $procs $todos
                $hijos = @(Get-Descendientes $todos ([int[]]@($procs | ForEach-Object { $_.Id })) $propios 'claude.exe')
                foreach ($p in $procs) { if ($p.MainWindowHandle -ne [IntPtr]::Zero) { [void]$p.CloseMainWindow() } }
                $lim = (Get-Date).AddSeconds(8)
                while ((Get-Date) -lt $lim -and (& $deEsteUsuario 'claude').Count -gt 0) { Esperar 500 }
                & $deEsteUsuario 'claude' | Stop-Process -Force -ErrorAction SilentlyContinue
                foreach ($h in $hijos) { if ($propios -notcontains $h) { Stop-Process -Id $h -Force -ErrorAction SilentlyContinue } }
                # Se anota para reabrirlo aunque tarde en salir: Restaurar no lo abre si ya está abierto.
                & $agregar $info
                # La espera usa el filtro de carpetas de juegos: Claude nunca está instalado en una.
                if (-not (& $esperarSalida 'claude' 5000)) { [void]$avisos.Add('Claude no se pudo cerrar del todo') }
                else {
                    [void]$detalles.Add(('Cerrado: Claude{0}' -f $(if ($hijos.Count -gt 0) { " (y $($hijos.Count) consola(s) que había abierto)" } else { '' })))
                }
            }
        }
    }

    # 4b) Lo que se vuelve a abrir solo (lo relanza otro programa): se cierra una vez más
    $vueltos = @(Get-Relanzados @($cerradosFondo) $Script:RelanzaWindows)
    if (-not $Prueba -and $vueltos.Count -gt 0) {
        Esperar 2500
        foreach ($n in $vueltos) {
            if ((& $vivos $n).Count -eq 0) { continue }
            & $vivos $n | Stop-Process -Force -ErrorAction SilentlyContinue
            if (& $esperarSalida $n 3000) { [void]$detalles.Add("${n}: se volvió a abrir solo y se cerró otra vez") }
            else { [void]$avisos.Add("$n se vuelve a abrir solo (lo abre otro programa)") }
        }
    }

    # 5) Prioridad baja (no se cierran) y recorte de memoria de procesos de Windows
    $prioridades = @()
    if (-not $Prueba) {
        Cargar-Recorte
        foreach ($n in $Script:PrioridadBaja) {
            foreach ($p in (& $deEsteUsuario $n)) {
                try { $antes = [string]$p.PriorityClass; $p.PriorityClass = 'BelowNormal'; $prioridades += [pscustomobject]@{ Id = $p.Id; Nombre = $n; Antes = $antes } } catch { }
            }
        }
        foreach ($n in $Script:ProgramasRecortar) {
            foreach ($p in (& $deEsteUsuario $n)) {
                try { $antes = [string]$p.PriorityClass; $p.PriorityClass = 'Idle'; $prioridades += [pscustomobject]@{ Id = $p.Id; Nombre = $n; Antes = $antes } } catch { }
                try { [void][ModoJuegoB.Recorte]::EmptyWorkingSet($p.Handle) } catch { }
            }
        }
        $bajos = @($prioridades | Where-Object { $Script:PrioridadBaja -contains $_.Nombre } | ForEach-Object { $_.Nombre } | Select-Object -Unique)
        if ($bajos.Count -gt 0) { [void]$detalles.Add("Prioridad baja (siguen abiertos): $($bajos -join ', ')") }
    }

    $registroApps.Reabrir = @($reabrir); $registroApps.Carpetas = @($carpetas | Select-Object -First 15); $registroApps.Prioridades = @($prioridades)
    Guardar-Diario $Diario
    $txt = if ($detalles.Count -eq 0 -and $avisos.Count -eq 0) { 'No había programas que cerrar' } else { $Accion.Texto }
    return [pscustomobject]@{ Ok = $true; Texto = $txt; Detalles = @($detalles); Avisos = @($avisos) }
}

# Antes se llamaba Cargar-Memoria, igual que la de Telemetria.ps1: al cargarse las dos,
# ganaba la otra y el recorte de memoria de los programas en segundo plano no funcionaba.
function Cargar-Recorte {
    if ('ModoJuegoB.Recorte' -as [type]) { return }
    [void](Cargar-Nativo); if ('ModoJuegoB.Recorte' -as [type]) { return }
    try { Add-Type -Namespace ModoJuegoB -Name Recorte -MemberDefinition $Script:CodigoRecorte -ErrorAction Stop } catch { }
}

# Abre un programa SIN permisos de administrador, aunque Modo Juego los tenga:
# lo abre el Explorador de Windows (que corre como el usuario normal).
function Abrir-ComoUsuario([string]$Ruta, [string]$Argumentos, [string]$AppId, [switch]$Minimizado) {
    if ($AppId) { Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList "shell:AppsFolder\$AppId"; return }
    if (-not $Ruta) { return }
    if (-not (Es-Administrador)) {
        $estilo = if ($Minimizado) { 'Minimized' } else { 'Normal' }
        if ($Argumentos) { Start-Process -FilePath $Ruta -ArgumentList $Argumentos -WindowStyle $estilo } else { Start-Process -FilePath $Ruta -WindowStyle $estilo }
        return
    }
    if (-not $Argumentos -and -not $Minimizado) { Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList "`"$Ruta`""; return }
    # Con argumentos o minimizado: un acceso directo temporal que abre el Explorador
    $dir = Get-RutaDatos 'reabrir'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $lnk = Join-Path $dir (([IO.Path]::GetFileNameWithoutExtension($Ruta)) + '.lnk')
    $ws = New-Object -ComObject WScript.Shell
    $a = $ws.CreateShortcut($lnk)
    $a.TargetPath = $Ruta; $a.Arguments = $Argumentos; $a.WorkingDirectory = (Split-Path $Ruta -Parent)
    if ($Minimizado) { $a.WindowStyle = 7 }
    $a.Save()
    Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList "`"$lnk`""
}

function Restaurar-AppsCerradas($Datos) {
    $Script:RutaPorProceso = @{}
    # Prioridades como estaban (solo los procesos que siguen vivos)
    foreach ($p in @(Como-Arreglo $Datos.Prioridades)) {
        try { $pr = Get-Process -Id $p.Id -ErrorAction Stop; if ($pr.ProcessName -eq $p.Nombre) { $pr.PriorityClass = $(if ($p.Antes) { $p.Antes } else { 'Normal' }) } } catch { }
    }
    $dir = Get-RutaDatos 'reabrir'
    if (Test-Path $dir) { Get-ChildItem $dir -Filter *.lnk -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue }
    $abiertos = @()
    foreach ($a in @(Como-Arreglo $Datos.Reabrir)) {
        if (-not $a.Nombre -or @(Quitar-DeCarpetasJuegos (Get-Process -Name $a.Nombre -ErrorAction SilentlyContinue)).Count -gt 0) { continue }
        if ($a.Tarea -and (Es-Administrador) -and (Get-ScheduledTask -TaskName $a.Tarea -ErrorAction SilentlyContinue)) {
            Start-ScheduledTask -TaskName $a.Tarea -ErrorAction SilentlyContinue; $abiertos += $a.Nombre; continue
        }
        if ($a.AppId) { Abrir-ComoUsuario -AppId $a.AppId; $abiertos += $a.Nombre; continue }
        if ($a.Ruta -and (Test-Path $a.Ruta)) {
            Abrir-ComoUsuario -Ruta $a.Ruta -Argumentos ([string]$a.Argumentos) -Minimizado:($Script:NavegadoresACerrar -notcontains $a.Nombre)
            $abiertos += $a.Nombre
        }
        Start-Sleep -Milliseconds 300
    }
    foreach ($c in @(Como-Arreglo $Datos.Carpetas)) {
        if ($c -and (Test-Path $c)) { Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList "`"$c`""; Start-Sleep -Milliseconds 300 }
    }
    return $abiertos
}
