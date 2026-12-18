# ==========================================================================
#  MODO JUEGO (versión B) - Extras.ps1
#  - MSI Afterburner: detectarlo y, con permiso, abrir su página oficial.
#  - Versión nueva: consultar GitHub al abrir la app.
#  - Enviar registro: preparar un paquete sin datos personales.
#  - Ajustes gráficos de juegos que los guardan en archivo (Fortnite):
#    sugerir, respaldar y aplicar solo con permiso.
# ==========================================================================

$Script:PaginaAfterburner = 'https://www.msi.com/Landing/afterburner/graphics-cards'

# ---------- Versión nueva ----------
function Comparar-Version([string]$A, [string]$B) {
    # -1 si A < B, 0 si iguales, 1 si A > B. Acepta "v0.2.0" y "0.2.0-beta".
    $limpia = { param($v) $v = ($v -replace '^[vV]', '') -replace '[-+].*$', ''; $p = @($v -split '\.' | ForEach-Object { [int]($_ -replace '\D', '') }); while ($p.Count -lt 3) { $p += 0 }; return ,$p }
    $x = & $limpia $A; $y = & $limpia $B
    for ($i = 0; $i -lt 3; $i++) { if ($x[$i] -lt $y[$i]) { return -1 }; if ($x[$i] -gt $y[$i]) { return 1 } }
    return 0
}

function Buscar-VersionNueva([switch]$Forzar) {
    $info = Get-InfoVersion
    if (-not $info.Repositorio) { return $null }
    $cfg = Leer-Config
    if (-not $Forzar) {
        if (-not $cfg.BuscarActualizaciones) { return $null }
        if ($cfg.UltimaBusqueda -and ((Get-Date) - [datetime]$cfg.UltimaBusqueda).TotalHours -lt 20) { return $null }
    }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$($info.Repositorio)/releases/latest" -Headers @{ 'User-Agent' = 'GameModeBoost' } -TimeoutSec 5
        $cfg.UltimaBusqueda = (Get-Date).ToString('s'); Guardar-Config $cfg
        if ((Comparar-Version $info.Version $r.tag_name) -lt 0) {
            return [pscustomobject]@{ Version = ($r.tag_name -replace '^[vV]', ''); Pagina = "https://github.com/$($info.Repositorio)/releases/latest"; Notas = [string]$r.body }
        }
    } catch { Escribir-Log "No se pudo consultar si hay versión nueva: $($_.Exception.Message)" 'aviso' }
    return $null
}

# ---------- Paquete de registro para reportar un error ----------
function Crear-PaqueteRegistro($Perfil, [string]$Destino) {
    $tmp = Join-Path (Get-RutaDatos 'paquetes') ('paquete-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    $info = Get-InfoVersion
    Set-Content (Join-Path $tmp 'version.txt') "$($info.Nombre) $($info.Version)" -Encoding UTF8
    if ($Perfil) { Set-Content (Join-Path $tmp 'equipo.json') (Get-PerfilAnonimo $Perfil) -Encoding UTF8 }
    foreach ($n in @('registro.log', 'calibracion.json', 'config.json', 'diario.json')) {
        $r = Get-RutaDatos $n
        if (Test-Path $r) { Set-Content (Join-Path $tmp $n) (Quitar-DatosPersonales ([IO.File]::ReadAllText($r))) -Encoding UTF8 }
    }
    Get-ChildItem (Get-RutaDatos 'registros') -Filter 'partida-*.csv' | Sort-Object LastWriteTime -Descending | Select-Object -First 3 | Copy-Item -Destination $tmp
    if (-not $Destino) {
        $escritorio = [Environment]::GetFolderPath('Desktop')
        if (-not $escritorio) { $escritorio = Get-CarpetaDatos }
        $Destino = Join-Path $escritorio ('GameModeBoost-registro-{0}.zip' -f (Get-Date -Format 'yyyyMMdd-HHmm'))
    }
    if (Test-Path $Destino) { Remove-Item $Destino -Force }
    Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $Destino -Force
    Remove-Item $tmp -Recurse -Force
    return $Destino
}

function Get-PaginaReporte {
    $info = Get-InfoVersion
    if (-not $info.Repositorio) { return $null }
    return "https://github.com/$($info.Repositorio)/issues/new?template=reportar-error.yml"
}

# ---------- Ajustes gráficos de juegos (Fortnite) ----------
function Get-RutaFortnite {
    if (-not $env:LOCALAPPDATA) { return $null }
    return (Join-Path $env:LOCALAPPDATA 'FortniteGame\Saved\Config\WindowsClient\GameUserSettings.ini')
}

function Leer-Ini([string]$Ruta) {
    $r = [ordered]@{}; $sec = ''
    foreach ($l in (Get-Content $Ruta -Encoding UTF8)) {
        if ($l -match '^\s*\[(.+)\]\s*$') { $sec = $Matches[1]; continue }
        if ($l -match '^\s*([^=;#]+?)\s*=\s*(.*)$') { $r["$sec|$($Matches[1])"] = $Matches[2] }
    }
    return $r
}

# Resolución que un juego de Unreal midió para este equipo (LastRecommendedScreen*), "AnchoxAlto" o ''.
function Get-ResolucionMedidaJuego([string]$Archivo) {
    if (-not $Archivo -or -not (Test-Path -LiteralPath $Archivo)) { return '' }
    try {
        $ini = Leer-Ini $Archivo
        $x = 0; $y = 0
        foreach ($k in $ini.Keys) {
            if ($k -like '*|LastRecommendedScreenWidth') { $x = [int][math]::Round([double]::Parse(($ini[$k] -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture)) }
            if ($k -like '*|LastRecommendedScreenHeight') { $y = [int][math]::Round([double]::Parse(($ini[$k] -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture)) }
        }
        if ($x -gt 0 -and $y -gt 0) { return "${x}x${y}" }
    } catch { }
    return ''
}

function Sugerir-Fortnite($Perfil, [int]$Nivel, $Ini) {
    # 0 = bajo, 1 = medio, 2 = alto, 3 = épico. Nunca sube lo que el usuario tiene más bajo.
    $clase = if ($Perfil.GPUJuego) { $Perfil.GPUJuego.Clase } else { 'integrada' }
    $vram = if ($Perfil.GPUJuego) { [int]$Perfil.GPUJuego.VRAM_MB } else { 0 }
    $obj = switch ($clase) {
        'integrada' { @{ ShadowQuality = 0; TextureQuality = 0; ViewDistanceQuality = 1; EffectsQuality = 0; PostProcessQuality = 0; GlobalIlluminationQuality = 0; ReflectionQuality = 0; FoliageQuality = 0; AntiAliasingQuality = 0 } }
        'entrada'   { @{ ShadowQuality = 1; TextureQuality = $(if ($vram -ge 6000) { 2 } else { 1 }); ViewDistanceQuality = 2; EffectsQuality = 1; PostProcessQuality = 1; GlobalIlluminationQuality = 1; ReflectionQuality = 1; FoliageQuality = 1; AntiAliasingQuality = 1 } }
        'media'     { @{ ShadowQuality = 2; TextureQuality = 3; ViewDistanceQuality = 3; EffectsQuality = 2; PostProcessQuality = 2; GlobalIlluminationQuality = 2; ReflectionQuality = 2; FoliageQuality = 2; AntiAliasingQuality = 2 } }
        default     { @{ ShadowQuality = 3; TextureQuality = 3; ViewDistanceQuality = 3; EffectsQuality = 3; PostProcessQuality = 3; GlobalIlluminationQuality = 3; ReflectionQuality = 3; FoliageQuality = 3; AntiAliasingQuality = 3 } }
    }
    $nombres = @{ ShadowQuality = 'Sombras'; TextureQuality = 'Texturas'; ViewDistanceQuality = 'Distancia de visión'; EffectsQuality = 'Efectos'; PostProcessQuality = 'Posprocesado'; GlobalIlluminationQuality = 'Iluminación global'; ReflectionQuality = 'Reflejos'; FoliageQuality = 'Vegetación'; AntiAliasingQuality = 'Suavizado' }
    $niveles = @('Bajo', 'Medio', 'Alto', 'Épico', 'Cinemático')
    $cambios = @()
    foreach ($k in ($obj.Keys | Sort-Object)) {
        $clave = "ScalabilityGroups|sg.$k"
        $actual = if ($Ini.Contains($clave)) { [int]$Ini[$clave] } else { $null }
        if ($null -ne $actual -and $actual -gt $obj[$k]) {
            $cambios += [pscustomobject]@{ Seccion = 'ScalabilityGroups'; Clave = "sg.$k"; Nombre = $nombres[$k]; Actual = $actual; Nuevo = $obj[$k]
                Texto = '{0}: {1} -> {2}' -f $nombres[$k], $niveles[[math]::Min(4, $actual)], $niveles[$obj[$k]] }
        }
    }
    $hz = Get-HzPrincipal $Perfil
    $claveFps = '/Script/FortniteGame.FortGameUserSettings|FrameRateLimit'
    if ($Nivel -ge 3 -and $Ini.Contains($claveFps)) {
        $actualFps = [double]($Ini[$claveFps] -replace ',', '.')
        if ($actualFps -eq 0 -or $actualFps -gt $hz) {
            $cambios += [pscustomobject]@{ Seccion = '/Script/FortniteGame.FortGameUserSettings'; Clave = 'FrameRateLimit'; Nombre = 'Límite de FPS'; Actual = $actualFps; Nuevo = ('{0}.000000' -f $hz)
                Texto = 'Límite de FPS: {0} -> {1} (lo que muestra tu pantalla)' -f $(if ($actualFps -eq 0) { 'sin límite' } else { [int]$actualFps }), $hz }
        }
    }
    return @($cambios)
}

function Aplicar-AjustesJuego([string]$Ruta, $Cambios) {
    if (Get-Process -Name 'FortniteClient-Win64-Shipping' -ErrorAction SilentlyContinue) { throw 'Cierra Fortnite antes de aplicar los ajustes.' }
    $resp = Get-RutaDatos ('respaldos\Fortnite-GameUserSettings-{0}.ini' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    Copy-Item $Ruta $resp -Force
    # 0.1.19: se anota el valor original de cada clave, para devolverlo al desinstalar
    $iniAntes = Leer-Ini $Ruta; $antes = [ordered]@{}
    foreach ($c in $Cambios) { $k = "$($c.Seccion)|$($c.Clave)"; if ($iniAntes.Contains($k)) { $antes[$k] = [string]$iniAntes[$k] } }
    if (Get-Command Registrar-AjusteJuego -ErrorAction SilentlyContinue) { Registrar-AjusteJuego 'Fortnite' $Ruta 'FortniteClient-Win64-Shipping' $antes }
    $lineas = @(Get-Content $Ruta -Encoding UTF8); $sec = ''
    for ($i = 0; $i -lt $lineas.Count; $i++) {
        if ($lineas[$i] -match '^\s*\[(.+)\]\s*$') { $sec = $Matches[1]; continue }
        foreach ($c in $Cambios) {
            if ($sec -eq $c.Seccion -and $lineas[$i] -match ('^\s*' + [regex]::Escape($c.Clave) + '\s*=')) { $lineas[$i] = "$($c.Clave)=$($c.Nuevo)" }
        }
    }
    [IO.File]::WriteAllLines($Ruta, [string[]]$lineas, (New-Object Text.UTF8Encoding($false)))
    Escribir-Log "Ajustes de Fortnite aplicados con permiso; respaldo en $([IO.Path]::GetFileName($resp))"
    return $resp
}

function Ultimo-RespaldoFortnite {
    return (Get-ChildItem (Get-RutaDatos 'respaldos') -Filter 'Fortnite-GameUserSettings-*.ini' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
}

# ---------- Pantalla de juegos de Unreal según Boost (0.1.11) ----------
# Pedido del autor (PBZ): sin Boost, el juego en ventana sin bordes (se ve completo en Duplicar);
# con Boost, pantalla completa a la resolución elegida. Boost guarda los valores de antes en el
# diario y Game Mode Recovery los devuelve. Solo toca las claves de pantalla de GameUserSettings.ini.
$Script:ClavesPantallaUE = @('FullscreenMode', 'LastConfirmedFullscreenMode', 'PreferredFullscreenMode',
    'ResolutionSizeX', 'ResolutionSizeY', 'LastUserConfirmedResolutionSizeX', 'LastUserConfirmedResolutionSizeY')

function Get-ProyectoDeExeUE([string]$Exe) {
    $n = [IO.Path]::GetFileNameWithoutExtension($Exe)
    if ($n -notmatch '-Win64-Shipping') { return $null }
    return ($n -replace '-Win64-Shipping.*$', '')
}

# Plataformas donde Unreal guarda GameUserSettings.ini (WinGDK: juegos de la tienda de Microsoft).
$Script:PlataformasIniUE = @('Windows', 'WindowsClient', 'WindowsNoEditor', 'WinGDK')

function Get-RutasIniUE([string]$Proyecto) {
    if (-not $Proyecto) { return @() }
    $bases = @()
    if ($env:LOCALAPPDATA) { $bases += (Join-Path $env:LOCALAPPDATA $Proyecto) }
    $docs = $null; try { $docs = [Environment]::GetFolderPath('MyDocuments') } catch { }
    if ($docs) { $bases += (Join-Path $docs (Join-Path 'My Games' $Proyecto)) }
    if ($env:USERPROFILE) { $bases += (Join-Path $env:USERPROFILE (Join-Path 'Saved Games' $Proyecto)) }
    return @(foreach ($b in $bases) { foreach ($p in $Script:PlataformasIniUE) { Join-Path $b (Join-Path 'Saved' (Join-Path 'Config' (Join-Path $p 'GameUserSettings.ini'))) } })
}

# Índice de los GameUserSettings.ini que ya existen en LOCALAPPDATA y Mis juegos, por nombre de
# carpeta: sirve cuando el juego guarda sus ajustes con otro nombre que su ejecutable.
function Get-IndiceIniUE {
    $indice = @{}
    $raices = @()
    if ($env:LOCALAPPDATA) { $raices += $env:LOCALAPPDATA }
    $docs = $null; try { $docs = [Environment]::GetFolderPath('MyDocuments') } catch { }
    if ($docs) { $raices += (Join-Path $docs 'My Games') }
    if ($env:USERPROFILE) { $raices += (Join-Path $env:USERPROFILE 'Saved Games') }
    foreach ($r in $raices) {
        if (-not (Test-Path -LiteralPath $r)) { continue }
        foreach ($d in @(Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue)) {
            foreach ($p in $Script:PlataformasIniUE) {
                $ini = Join-Path $d.FullName (Join-Path 'Saved' (Join-Path 'Config' (Join-Path $p 'GameUserSettings.ini')))
                if (Test-Path -LiteralPath $ini) { if (-not $indice.ContainsKey($d.Name.ToLower())) { $indice[$d.Name.ToLower()] = $ini }; break }
            }
        }
    }
    return $indice
}

# Carpetas de juegos instalados: Epic (con o sin manifiestos) y bibliotecas de Steam de cada disco.
# Se buscan cada vez, así un juego instalado después de Game Mode Boost aparece solo.
function Get-BibliotecasSteam {
    $raices = @()
    foreach ($r in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) { if ($r) { $raices += (Join-Path $r 'Steam') } }
    foreach ($d in @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) { if ($d.Root) { $raices += (Join-Path $d.Root 'SteamLibrary'); $raices += (Join-Path $d.Root 'Steam') } }
    $extra = @()
    foreach ($r in $raices) {
        $vdf = Join-Path $r (Join-Path 'steamapps' 'libraryfolders.vdf')
        if (-not (Test-Path -LiteralPath $vdf)) { continue }
        foreach ($l in @(Get-Content -LiteralPath $vdf -ErrorAction SilentlyContinue)) {
            if ($l -match '^\s*"path"\s*"(.+)"\s*$') { $extra += ($Matches[1] -replace '\\\\', '\') }
        }
    }
    $salida = @(); $vistas = @{}
    foreach ($r in @($raices + $extra)) {
        if (-not $r) { continue }
        $c = Join-Path $r (Join-Path 'steamapps' 'common')
        $k = $c.TrimEnd('\').ToLower()
        if ($vistas.ContainsKey($k) -or -not (Test-Path -LiteralPath $c)) { continue }
        $vistas[$k] = $true; $salida += $c
    }
    return @($salida)
}

# ---------- Juegos instalados de todas las tiendas (0.1.15) ----------
# Se buscan cada vez que se abre Game Mode Settings. Nombre completo, en este orden: el
# manifiesto de la tienda (Epic, Steam, GOG), el acceso directo del Escritorio o del menú
# Inicio, la lista de programas instalados de Windows, la descripción del ejecutable y,
# por último, el nombre de la carpeta.

# Carpetas "<Sub>" en Archivos de programa y en la raíz de cada disco (C:\Epic Games, D:\Program Files\EA Games...).
function Get-RaicesJuegos([string]$Sub) {
    $r = @()
    foreach ($b in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) { if ($b) { $r += (Join-Path $b $Sub) } }
    foreach ($d in @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        if (-not $d.Root) { continue }
        $r += (Join-Path $d.Root $Sub)
        $r += (Join-Path $d.Root (Join-Path 'Program Files' $Sub))
        $r += (Join-Path $d.Root (Join-Path 'Program Files (x86)' $Sub))
    }
    $vistas = @{}
    return @(foreach ($x in $r) { $k = $x.TrimEnd('\', '/').ToLower(); if (-not $vistas.ContainsKey($k) -and (Test-Path -LiteralPath $x)) { $vistas[$k] = $true; $x } })
}

function Get-ClaveCarpeta([string]$Ruta) { if (-not $Ruta) { return '' }; return ($Ruta -replace '/', '\').TrimEnd('\').ToLower() }

# Programas instalados según Windows (para el nombre visible y las tiendas sin manifiesto).
function Get-EntradasRegistro {
    $salida = @()
    foreach ($c in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
        try {
            foreach ($e in @(Get-ItemProperty -Path $c -ErrorAction SilentlyContinue)) {
                $n = [string]$e.DisplayName; $l = [string]$e.InstallLocation
                if ($n -and $l) { $salida += [pscustomobject]@{ Nombre = $n.Trim(); Carpeta = $l.Trim('"', ' '); Editor = [string]$e.Publisher } }
            }
        } catch { }
    }
    return @($salida)
}

function Leer-TextoRegistro([string]$Clave, [string]$Valor) {
    try { $p = Get-ItemProperty -Path $Clave -ErrorAction Stop; return [string]$p.$Valor } catch { return '' }
}
function Get-SubclavesRegistro([string]$Clave) {
    try { return @(Get-ChildItem -Path $Clave -ErrorAction Stop | ForEach-Object { $_.PSPath }) } catch { return @() }
}

# Accesos directos del Escritorio y del menú Inicio: nombre, destino (.lnk) o dirección (.url).
function Get-AccesosDirectos {
    $carpetas = @()
    foreach ($e in @('Desktop', 'CommonDesktopDirectory', 'Programs', 'CommonPrograms')) {
        try { $p = [Environment]::GetFolderPath($e); if ($p) { $carpetas += $p } } catch { }
    }
    $shell = $null
    $salida = @()
    foreach ($c in @($carpetas | Select-Object -Unique)) {
        if (-not (Test-Path -LiteralPath $c)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $c -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(lnk|url)$' })) {
            $destino = ''; $args0 = ''; $url = ''
            if ($f.Extension -eq '.url') {
                foreach ($l in @(Get-Content -LiteralPath $f.FullName -ErrorAction SilentlyContinue)) { if ($l -match '^URL=(.+)$') { $url = $Matches[1].Trim(); break } }
            } else {
                try {
                    if (-not $shell) { $shell = New-Object -ComObject WScript.Shell }
                    $s = $shell.CreateShortcut($f.FullName); $destino = [string]$s.TargetPath; $args0 = [string]$s.Arguments
                } catch { }
            }
            $salida += [pscustomobject]@{ Nombre = $f.BaseName; Destino = $destino; Argumentos = $args0; Url = $url }
        }
    }
    return @($salida)
}

# Ejecutables que acompañan a un juego pero no son el juego.
$Script:ExesAuxiliares = '(?i)^(crashpad_handler|CrashReportClient|UnrealCEFSubProcess|EpicWebHelper|8za.*|CheckEnv|.*Prereq.*|vc_?redist.*|dxsetup|.*setup.*|.*install.*|.*uninst.*|.*launcher.*|EasyAntiCheat.*|start_protected_game|BEService.*|CefSharp.*|.*updater.*|.*helper.*|unins\d*|dotNetFx.*|oalinst|.*touchup.*|activation.*|cleanup|QtWebEngineProcess|UnityCrashHandler.*|srcds.*|hlds.*|EOSBootstrapper|.*_trial|.*Benchmark.*)$'

function Get-LanzadoresMods($Accesos) {
    $salida = @(); $vistos = @{}
    foreach ($a in @($Accesos)) {
        if (-not $a) { continue }
        $exe = if ($a.Destino) { [IO.Path]::GetFileNameWithoutExtension([string]$a.Destino) } else { '' }
        if (-not ((Es-ProcesoDeMods $a.Nombre) -or (Es-ProcesoDeMods $exe))) { continue }
        if ($a.Nombre -match '(?i)uninst|desinst|readme|léeme|leeme|help|ayuda|website|web site') { continue }
        $k = $a.Nombre.ToLower(); if ($vistos.ContainsKey($k)) { continue }; $vistos[$k] = $true
        $salida += [pscustomobject]@{ Nombre = $a.Nombre; Proceso = $exe }
    }
    return @($salida | Sort-Object Nombre)
}

# Nombre visible que pone el ejecutable (Descripción o Nombre del producto), si no es genérico.
function Get-NombreDeExe([string]$Ruta) {
    if (-not $Ruta -or -not (Test-Path -LiteralPath $Ruta)) { return '' }
    try { $v = (Get-Item -LiteralPath $Ruta).VersionInfo } catch { return '' }
    foreach ($n in @([string]$v.ProductName, [string]$v.FileDescription)) {
        $n = $n.Trim()
        if ($n -and $n -notmatch '(?i)^(unreal engine|ue4|ue5|bootstrappackagedgame|.*-win64-shipping|.*\.exe|game|launcher|epic games.*|unity|unityplayer)$' -and $n.Length -le 80) { return $n }
    }
    return ''
}

function Leer-Acf([string]$Ruta) {
    $h = @{}
    # Steam guarda los .acf en UTF-8 sin BOM; PowerShell 5.1 los leería como ANSI ("â„¢" en vez de "™").
    foreach ($l in @(Get-Content -LiteralPath $Ruta -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        if ($l -match '^\s*"(appid|name|installdir)"\s*"(.*)"\s*$' -and -not $h.ContainsKey($Matches[1])) { $h[$Matches[1]] = $Matches[2] }
    }
    return $h
}

$Script:NoSonJuegos = '(?i)^(Steamworks Common Redistributables|Steamworks Shared|Proton.*|Steam Linux Runtime.*|SteamVR|Steam Audio.*|Launcher|DirectXRedist|Unreal Engine.*|UE_\d.*|Epic Online Services|Riot Client|Battle\.net|Rockstar Games Launcher|Social Club|EA|EA app|EA Desktop|Origin|Ubisoft Connect|Ubisoft Game Launcher|GOG Galaxy|GameSave|.*Redistributable.*)$'

# AppName de Epic guardado en la carpeta .egstore del juego (sirve para unirlo con su acceso directo).
function Get-AppNameEpic([string]$Carpeta) {
    $eg = Join-Path $Carpeta '.egstore'
    foreach ($f in @(Get-ChildItem -LiteralPath $eg -Filter '*.mancpn' -File -ErrorAction SilentlyContinue)) {
        try { $j = Get-Content -LiteralPath $f.FullName -Raw | ConvertFrom-Json; if ($j.AppName) { return [string]$j.AppName } } catch { }
    }
    return ''
}

# Todas las carpetas de juegos, con la tienda y el nombre que dé la propia tienda (si lo da).
function Get-CarpetasDeJuegos {
    $salida = New-Object System.Collections.ArrayList
    $vistas = @{}
    $agregar = {
        param([string]$Carpeta, [string]$Tienda, [string]$Nombre, [string]$Exe, [bool]$RequiereExe)
        if (-not $Carpeta) { return }
        $k = Get-ClaveCarpeta $Carpeta
        if ($vistas.ContainsKey($k)) { if ($Nombre -and -not $vistas[$k].Nombre) { $vistas[$k].Nombre = $Nombre }; return }
        if (-not (Test-Path -LiteralPath $Carpeta)) { return }
        $hoja = Split-Path $Carpeta -Leaf
        if ($hoja -match $Script:NoSonJuegos -or ($Nombre -and $Nombre -match $Script:NoSonJuegos)) { return }
        $exes = @(Get-ExesShippingEn $Carpeta)
        # Carpeta sin manifiesto: solo cuenta si tiene un ejecutable (Steam deja carpetas casi vacías al desinstalar).
        if ($RequiereExe -and -not $exes.Count) { $Exe = Get-ExePrincipal $Carpeta; if (-not $Exe) { return } }
        $o = [pscustomobject]@{ Carpeta = $Carpeta; Tienda = $Tienda; Nombre = $Nombre; ExePrincipal = $Exe; Exes = $exes; AppName = '' }
        $vistas[$k] = $o; [void]$salida.Add($o)
    }
    # Epic: manifiestos y, si el lanzador nuevo no los deja, carpetas con .egstore
    $dirMan = if ($env:ProgramData) { Join-Path $env:ProgramData (Join-Path 'Epic' (Join-Path 'EpicGamesLauncher' (Join-Path 'Data' 'Manifests'))) } else { $null }
    if ($dirMan -and (Test-Path -LiteralPath $dirMan)) {
        foreach ($f in @(Get-ChildItem -LiteralPath $dirMan -Filter '*.item' -File -ErrorAction SilentlyContinue)) {
            try {
                $m = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $exe = if ($m.LaunchExecutable) { Join-Path ([string]$m.InstallLocation) ([string]$m.LaunchExecutable -replace '/', '\') } else { '' }
                & $agregar ([string]$m.InstallLocation) 'Epic' ([string]$m.DisplayName) $exe $false
            } catch { }
        }
    }
    foreach ($r in @(Get-RaicesJuegos 'Epic Games')) {
        foreach ($j in @(Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue)) { & $agregar $j.FullName 'Epic' '' '' (-not (Test-Path -LiteralPath (Join-Path $j.FullName '.egstore'))) }
    }
    # Steam: el nombre completo está en appmanifest_*.acf
    foreach ($common in @(Get-BibliotecasSteam)) {
        $apps = Split-Path $common -Parent
        foreach ($acf in @(Get-ChildItem -LiteralPath $apps -Filter 'appmanifest_*.acf' -File -ErrorAction SilentlyContinue)) {
            $h = Leer-Acf $acf.FullName
            # Sin nombre real en el .acf ("appid_563560"): se busca por acceso directo, registro o exe.
            $nAcf = [string]$h.name; if ($nAcf -match '^appid_\d+$') { $nAcf = '' }
            if ($h.installdir) { & $agregar (Join-Path $common $h.installdir) 'Steam' $nAcf '' $false }
        }
        foreach ($j in @(Get-ChildItem -LiteralPath $common -Directory -ErrorAction SilentlyContinue)) { & $agregar $j.FullName 'Steam' '' '' $true }
    }
    # GOG
    foreach ($k in @(Get-SubclavesRegistro 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games')) {
        & $agregar (Leer-TextoRegistro $k 'path') 'GOG' (Leer-TextoRegistro $k 'gameName') (Leer-TextoRegistro $k 'exe') $false
    }
    foreach ($r in @(Get-RaicesJuegos (Join-Path 'GOG Galaxy' 'Games'))) { foreach ($j in @(Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue)) { & $agregar $j.FullName 'GOG' '' '' $true } }
    # Ubisoft
    foreach ($k in @(Get-SubclavesRegistro 'HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs')) { & $agregar (Leer-TextoRegistro $k 'InstallDir') 'Ubisoft' '' '' $true }
    foreach ($r in @(Get-RaicesJuegos (Join-Path 'Ubisoft' (Join-Path 'Ubisoft Game Launcher' 'games')))) { foreach ($j in @(Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue)) { & $agregar $j.FullName 'Ubisoft' '' '' $true } }
    # EA app, Xbox, Riot, Rockstar y la carpeta Games de cada disco
    foreach ($par in @(@('EA Games', 'EA'), @('Electronic Arts', 'EA'), @('XboxGames', 'Xbox'), @('ModifiableWindowsApps', 'Xbox'), @('Riot Games', 'Riot'), @('Rockstar Games', 'Rockstar'), @('Games', 'Otra'))) {
        foreach ($r in @(Get-RaicesJuegos $par[0])) {
            foreach ($j in @(Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue)) { & $agregar $j.FullName $par[1] '' '' $true }
        }
    }
    foreach ($o in $salida) { if ($o.Tienda -eq 'Epic') { $o.AppName = Get-AppNameEpic $o.Carpeta } }
    return @($salida)
}

# Juego de Unreal cuyo ejecutable no termina en -Shipping (PBZ usa PBZ.exe): se reconoce por una
# subcarpeta del proyecto con Binaries\Win64 o Content\Paks; el proceso es el .exe más grande.
function Get-ProyectoUEPorCarpeta([string]$Carpeta) {
    if (-not $Carpeta -or -not (Test-Path -LiteralPath $Carpeta)) { return $null }
    foreach ($s in @(Get-ChildItem -LiteralPath $Carpeta -Directory -ErrorAction SilentlyContinue)) {
        if (@('Engine', '.egstore') -contains $s.Name) { continue }
        $bin = Join-Path $s.FullName (Join-Path 'Binaries' 'Win64'); $paks = Join-Path $s.FullName (Join-Path 'Content' 'Paks')
        if (-not ((Test-Path -LiteralPath $bin) -or (Test-Path -LiteralPath $paks))) { continue }
        $exe = @(Get-ExePrincipal $Carpeta)
        return [pscustomobject]@{ Proyecto = $s.Name; Proceso = $(if ($exe.Count -and $exe[0]) { [IO.Path]::GetFileNameWithoutExtension($exe[0]) } else { '' }) }
    }
    return $null
}

# El .exe más grande que no es un ayudante (hasta 3 carpetas de profundidad).
function Get-ExePrincipal([string]$Carpeta) {
    $e = @(Get-ChildItem -LiteralPath $Carpeta -Filter '*.exe' -File -Recurse -Depth 3 -ErrorAction SilentlyContinue |
        Where-Object { [IO.Path]::GetFileNameWithoutExtension($_.Name) -notmatch $Script:ExesAuxiliares } |
        Sort-Object Length -Descending | Select-Object -First 1)
    if ($e.Count) { return $e[0].FullName }
    return ''
}

# Carpeta del proyecto que tiene el exe en Binaries\Win64 (Fortnite: FortniteGame, con FortniteClient-Win64-Shipping.exe).
function Get-CarpetaProyectoDeExe([string]$Carpeta, [string]$Exe) {
    if (-not $Carpeta -or -not $Exe -or -not (Test-Path -LiteralPath $Carpeta)) { return $null }
    $rel = Join-Path 'Binaries' (Join-Path 'Win64' $Exe)
    foreach ($s in @(Get-ChildItem -LiteralPath $Carpeta -Directory -ErrorAction SilentlyContinue)) {
        if (Test-Path -LiteralPath (Join-Path $s.FullName $rel)) { return $s.Name }
    }
    foreach ($s in @(Get-ChildItem -LiteralPath $Carpeta -Directory -ErrorAction SilentlyContinue)) {
        foreach ($s2 in @(Get-ChildItem -LiteralPath $s.FullName -Directory -ErrorAction SilentlyContinue)) {
            if (Test-Path -LiteralPath (Join-Path $s2.FullName $rel)) { return $s2.Name }
        }
    }
    return $null
}

# Datos de Unreal de una carpeta: proceso y GameUserSettings.ini (o $null si no es de Unreal).
function Get-InfoUnreal($C, [ref]$Indice) {
    $candidatos = @()
    foreach ($exe in @(Como-Arreglo $C.Exes)) {
        $proy = Get-ProyectoDeExeUE ([string]$exe)
        if (-not $proy -or $proy -match $Script:ExesAuxiliares) { continue }
        $nombres = @($proy)
        $sub = Get-CarpetaProyectoDeExe $C.Carpeta ([IO.Path]::GetFileName([string]$exe))
        if ($sub -and $nombres -notcontains $sub) { $nombres += $sub }
        $candidatos += [pscustomobject]@{ Nombres = $nombres; Proceso = [IO.Path]::GetFileNameWithoutExtension([string]$exe) }
    }
    # El proceso del juego termina justo en -Shipping; las variantes _EAC o _BE solo lo lanzan.
    $candidatos = @(@($candidatos | Where-Object { $_.Proceso -match '-Shipping$' }) + @($candidatos | Where-Object { $_.Proceso -notmatch '-Shipping$' }))
    if (-not $candidatos.Count) {
        $pc = Get-ProyectoUEPorCarpeta $C.Carpeta
        if ($pc) { $candidatos += [pscustomobject]@{ Nombres = @($pc.Proyecto); Proceso = $pc.Proceso } }
    }
    if (-not $candidatos.Count) { return $null }
    $hoja = Split-Path $C.Carpeta -Leaf
    $elegido = $null; $archivo = $null
    foreach ($cand in $candidatos) {
        foreach ($n in @($cand.Nombres)) {
            foreach ($ini in @(Get-RutasIniUE $n)) { if (Test-Path -LiteralPath $ini) { $archivo = $ini; break } }
            if ($archivo) { break }
        }
        if ($archivo) { $elegido = $cand; break }
    }
    if (-not $archivo) {
        if ($null -eq $Indice.Value) { $Indice.Value = Get-IndiceIniUE }
        foreach ($cand in $candidatos) {
            foreach ($n in @(@($cand.Nombres) + @($hoja))) { if ($n -and $Indice.Value.ContainsKey($n.ToLower())) { $archivo = $Indice.Value[$n.ToLower()]; break } }
            if ($archivo) { $elegido = $cand; break }
        }
    }
    if (-not $elegido) { $elegido = $candidatos[0] }
    return [pscustomobject]@{ Proceso = $elegido.Proceso; Archivo = $archivo }
}

# "Return to Ash" y "ReturnToAsh" se escriben igual sin espacios ni signos.
function Normalizar-Nombre([string]$Texto) {
    if (-not $Texto) { return '' }
    $t = $Texto.Normalize([Text.NormalizationForm]::FormD)
    $t = -join @($t.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne [Globalization.UnicodeCategory]::NonSpacingMark })
    return (($t.ToLower()) -replace '[^a-z0-9]', '')
}
function Get-Iniciales([string]$Texto) {
    return -join @(($Texto -split '[^A-Za-z0-9]+') | Where-Object { $_ } | ForEach-Object { $_.Substring(0, 1).ToLower() })
}
# Carpeta normalizada contra el nombre de un acceso directo: igual, empieza igual (Epic añade
# letras al final: CYGNIAllGunsBlazingkhtzt) o son sus iniciales (PBZ = Phantom Blade Zero).
function Se-ParecenNombres([string]$CarpetaNorm, [string]$Nombre) {
    $n = Normalizar-Nombre $Nombre
    if (-not $CarpetaNorm -or -not $n) { return $false }
    if ($CarpetaNorm -eq $n) { return $true }
    if ($n.Length -ge 6 -and $CarpetaNorm.StartsWith($n)) { return $true }
    $i = Get-Iniciales $Nombre
    if ($CarpetaNorm.Length -ge 3 -and $i -eq $CarpetaNorm) { return $true }
    return $false
}

# Todos los juegos instalados, con su nombre completo. Unreal = se le puede elegir la pantalla.
function Get-JuegosInstalados {
    $carpetas = @(Get-CarpetasDeJuegos)
    if (-not $carpetas.Count) { return @() }
    $accesos = @(); try { $accesos = @(Get-AccesosDirectos) } catch { }
    $registro = @(); try { $registro = @(Get-EntradasRegistro) } catch { }
    $porCarpeta = @{}
    foreach ($e in $registro) { $k = Get-ClaveCarpeta $e.Carpeta; if ($k -and -not $porCarpeta.ContainsKey($k)) { $porCarpeta[$k] = $e.Nombre } }
    $indice = $null
    $salida = @(); $procesosVistos = @{}
    foreach ($c in $carpetas) {
        $k = Get-ClaveCarpeta $c.Carpeta
        $hoja = Split-Path $c.Carpeta -Leaf
        $ue = Get-InfoUnreal $c ([ref]$indice)
        $nombre = [string]$c.Nombre
        if (-not $nombre) {
            foreach ($a in $accesos) {
                $okUrl = $c.AppName -and $a.Url -match '^com\.epicgames\.launcher://apps/' -and ([uri]::UnescapeDataString([string]$a.Url) -split '[:/?]') -contains $c.AppName
                $okLnk = $a.Destino -and (Get-ClaveCarpeta $a.Destino).StartsWith($k + '\')
                if (($okUrl -or $okLnk) -and -not (Es-ProcesoDeMods $a.Nombre) -and $a.Nombre -notmatch '(?i)uninst|desinst|readme|manual|support|soporte') { $nombre = $a.Nombre; break }
            }
        }
        if (-not $nombre) {
            # Sin manifiesto ni AppName (PBZ, Sifu...): acceso directo cuyo nombre se parece a la carpeta.
            $nh = Normalizar-Nombre $hoja
            foreach ($a in $accesos) {
                if ((Es-ProcesoDeMods $a.Nombre) -or $a.Nombre -match '(?i)uninst|desinst|readme|manual|support|soporte') { continue }
                if ($a.Url -and $a.Url -notmatch '^(com\.epicgames\.launcher|steam|uplay|origin2?|eadm|link2ea|goggalaxy)://') { continue }
                if (-not $a.Url -and -not $a.Destino) { continue }
                if (Se-ParecenNombres $nh $a.Nombre) { $nombre = $a.Nombre; break }
            }
        }
        if (-not $nombre -and $porCarpeta.ContainsKey($k)) { $nombre = $porCarpeta[$k] }
        if (-not $nombre) {
            $exe = if ($c.ExePrincipal) { $c.ExePrincipal } else { Get-ExePrincipal $c.Carpeta }
            $nombre = Get-NombreDeExe $exe
        }
        if (-not $nombre) { $nombre = $hoja }
        # Lanzadores y apps de tienda (la app de EA se llama "EA" en el registro) no son juegos.
        if ($nombre -match $Script:NoSonJuegos) { continue }
        if ($ue) {
            $proceso = $ue.Proceso
            $kp = $proceso.ToLower(); if ($procesosVistos.ContainsKey($kp)) { continue }; $procesosVistos[$kp] = $true
        } else {
            # Juegos que no son de Unreal: su exe principal (Battlefront II: starwarsbattlefrontii).
            $exeP = if ($c.ExePrincipal) { $c.ExePrincipal } else { Get-ExePrincipal $c.Carpeta }
            $proceso = if ($exeP) { [IO.Path]::GetFileNameWithoutExtension($exeP) } else { '' }
        }
        $salida += [pscustomobject]@{ Nombre = $nombre; Carpeta = $c.Carpeta; Tienda = $c.Tienda; Unreal = [bool]$ue; Proceso = $proceso; Archivo = $(if ($ue) { $ue.Archivo } else { $null }) }
    }
    # El mismo juego en dos discos (ELDEN RING en C: y D:): se muestra una vez.
    $unicos = @(); $porNombre = @{}
    foreach ($j in $salida) {
        $kn = ($j.Tienda + '|' + (Normalizar-Nombre $j.Nombre))
        if ($porNombre.ContainsKey($kn)) {
            $prev = $porNombre[$kn]
            if ((-not $prev.Archivo) -and $j.Archivo) { $unicos = @($unicos | Where-Object { $_ -ne $prev }) + @($j); $porNombre[$kn] = $j }
            continue
        }
        $porNombre[$kn] = $j; $unicos += $j
    }
    return @($unicos | Sort-Object Nombre)
}

# Solo los de Unreal (los que admiten pantalla según Boost).
function Get-JuegosUnreal { return @(Get-JuegosInstalados | Where-Object { $_.Unreal }) }

# Texto que muestra la lista de Game Mode Settings para cada juego.
function Get-TextoJuego($J) {
    $t = "$($J.Nombre) ($($J.Tienda))"
    if (-not $J.Unreal) { return "$t - pantalla: dentro del juego" }
    if (-not $J.Archivo) { return "$t - ábrelo una vez" }
    return $t
}


# Lee un archivo conservando su codificación (Unreal usa UTF-16 o UTF-8 según el juego).
function Leer-TextoIni([string]$Ruta) {
    $b = [IO.File]::ReadAllBytes($Ruta)
    if ($b.Length -ge 2 -and $b[0] -eq 0xFF -and $b[1] -eq 0xFE) { $cod = New-Object Text.UnicodeEncoding($false, $true); $txt = $cod.GetString($b, 2, $b.Length - 2) }
    elseif ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) { $cod = New-Object Text.UTF8Encoding($true); $txt = $cod.GetString($b, 3, $b.Length - 3) }
    else { $cod = New-Object Text.UTF8Encoding($false); $txt = $cod.GetString($b) }
    return [pscustomobject]@{ Lineas = @($txt -split "`r?`n"); Codificacion = $cod }
}
# 0.1.23: se escribe en un archivo aparte y se reemplaza de una sola vez, para que un corte
# (PC apagada, Boost cerrado de golpe) nunca deje el archivo del juego a medias.
function Guardar-TextoIni([string]$Ruta, [string[]]$Lineas, $Codificacion) {
    $tmp = "$Ruta.mjb-tmp"
    [IO.File]::WriteAllText($tmp, ($Lineas -join "`r`n"), $Codificacion)
    try { [IO.File]::Replace($tmp, $Ruta, $null); return } catch { }
    [IO.File]::Copy($tmp, $Ruta, $true); [IO.File]::Delete($tmp)
}

# Valores actuales de las claves de pantalla (sin sección: Unreal las pone en la de su juego).
function Get-ValoresPantallaUE([string[]]$Lineas) {
    $r = [ordered]@{}
    foreach ($l in $Lineas) {
        if ($l -match '^\s*([A-Za-z]+)\s*=\s*(.*?)\s*$' -and $Script:ClavesPantallaUE -contains $Matches[1] -and -not $r.Contains($Matches[1])) { $r[$Matches[1]] = $Matches[2] }
    }
    return $r
}

# Cambia solo las claves que ya están en el archivo; nunca agrega claves nuevas.
function Set-ValoresPantallaUE([string[]]$Lineas, $Valores) {
    return @(foreach ($l in $Lineas) {
        if ($l -match '^\s*([A-Za-z]+)\s*=' -and $Valores.Contains($Matches[1])) { "$($Matches[1])=$($Valores[$Matches[1]])" } else { $l }
    })
}

function Get-ValoresConBoost([int]$X, [int]$Y) {
    $v = [ordered]@{ FullscreenMode = '0'; LastConfirmedFullscreenMode = '0'; PreferredFullscreenMode = '0' }
    if ($X -gt 0 -and $Y -gt 0) { $v.ResolutionSizeX = "$X"; $v.ResolutionSizeY = "$Y"; $v.LastUserConfirmedResolutionSizeX = "$X"; $v.LastUserConfirmedResolutionSizeY = "$Y" }
    return $v
}

function Juego-Abierto([string]$Proceso) { return [bool]($Proceso -and (Get-Process -Name $Proceso -ErrorAction SilentlyContinue)) }

# Sin Boost: ventana sin bordes (se pide desde Game Mode Settings, con copia de respaldo).
function Poner-SinBordes([string]$Archivo, [string]$Proceso, [string]$Juego) {
    if (Juego-Abierto $Proceso) { throw 'Cierra el juego antes de cambiar su pantalla.' }
    $resp = Get-RutaDatos ('respaldos\{0}-GameUserSettings-{1}.ini' -f $(if ($Proceso) { $Proceso } else { 'juego' }), (Get-Date -Format 'yyyyMMdd-HHmmss'))
    Copy-Item -LiteralPath $Archivo $resp -Force
    $t = Leer-TextoIni $Archivo
    $v = [ordered]@{ FullscreenMode = '1'; LastConfirmedFullscreenMode = '1'; PreferredFullscreenMode = '1' }
    # 0.1.19: valor original de cada clave, para devolverlo al desinstalar
    $orig = Get-ValoresPantallaUE $t.Lineas; $antes = [ordered]@{}
    foreach ($k in $v.Keys) { if ($orig.Contains($k)) { $antes["*|$k"] = $orig[$k] } }
    if ($Juego -and (Get-Command Registrar-AjusteJuego -ErrorAction SilentlyContinue)) { Registrar-AjusteJuego $Juego $Archivo $Proceso $antes }
    Guardar-TextoIni $Archivo (Set-ValoresPantallaUE $t.Lineas $v) $t.Codificacion
    Escribir-Log "Pantalla del juego sin Boost: ventana sin bordes en $Archivo (respaldo $([IO.Path]::GetFileName($resp)))"
    return $resp
}

function Aplicar-PantallaJuego {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $hechos = @(); $saltados = @()
    foreach ($j in @(Como-Arreglo $Accion.Parametros.Juegos)) {
        $arch = [string]$j.Archivo
        if (-not $arch -or -not (Test-Path -LiteralPath $arch)) { $saltados += "$($j.Nombre) (no encontré su archivo de ajustes)"; continue }
        if (Juego-Abierto ([string]$j.Proceso)) { $saltados += "$($j.Nombre) (está abierto; ciérralo y vuelve a activar)"; continue }
        $t = Leer-TextoIni $arch
        $antes = Get-ValoresPantallaUE $t.Lineas
        if ($antes.Count -eq 0) { $saltados += "$($j.Nombre) (su archivo no tiene ajustes de pantalla)"; continue }
        $nuevos = Get-ValoresConBoost ([int]$j.X) ([int]$j.Y)
        Anotar-Cambio $Diario 'PantallaJuego' ([pscustomobject]@{ Nombre = [string]$j.Nombre; Archivo = $arch; Proceso = [string]$j.Proceso; Antes = [pscustomobject]$antes })
        if (-not $Prueba) { Guardar-TextoIni $arch (Set-ValoresPantallaUE $t.Lineas $nuevos) $t.Codificacion }
        $hechos += $(if ([int]$j.X -gt 0) { '{0} a {1}x{2}' -f $j.Nombre, $j.X, $j.Y } else { [string]$j.Nombre })
    }
    $texto = if ($hechos.Count) { 'Pantalla completa en ' + ($hechos -join ', ') } else { 'Pantalla de los juegos: sin cambios' }
    if ($saltados.Count) { $texto += '. Sin cambiar: ' + ($saltados -join ', ') }
    return [pscustomobject]@{ Ok = ($saltados.Count -eq 0); Texto = $texto }
}

function Restaurar-PantallaJuego($Datos, [switch]$Prueba) {
    if ($Prueba) { return $true }
    if (-not $Datos.Archivo -or -not (Test-Path -LiteralPath $Datos.Archivo)) { return $true }
    if (Juego-Abierto ([string]$Datos.Proceso)) { return $false }
    $v = [ordered]@{}
    foreach ($p in $Datos.Antes.PSObject.Properties) { $v[$p.Name] = [string]$p.Value }
    $t = Leer-TextoIni $Datos.Archivo
    Guardar-TextoIni $Datos.Archivo (Set-ValoresPantallaUE $t.Lineas $v) $t.Codificacion
    return $true
}
