# ==========================================================================
#  MODO JUEGO (versión B) - Desinstalacion.ps1
#  "Desinstalar todo de una vez" (0.1.19, recomendación 4 aprobada por el autor):
#    1. Si Game Mode Boost está activo, primero deja todo como estaba (Recovery).
#    2. Si el usuario lo pide, devuelve los ajustes que Game Mode Settings
#       cambió en sus juegos (pantalla sin bordes, gráficos de Fortnite).
#    3. Quita el permiso guardado (tareas y copia en Archivos de programa).
#    4. Quita los accesos del escritorio.
#    5. Al cerrarse la ventana, borra sus datos y SOLO sus propios archivos de
#       la carpeta de la app (nunca la carpeta entera si tiene otras cosas).
#  No toca MSI Afterburner, RivaTuner ni los juegos (salvo el punto 2).
# ==========================================================================

# Archivos que trae el zip (y los de versiones anteriores). Solo estos se borran.
$Script:ArchivosPaquete = @('app', 'Game Mode Boost.bat', 'Game Mode Recovery.bat', 'Game Mode Settings.bat',
    'Modo Juego.bat', 'Restaurar PC.bat', 'Ajustes tecnicos.bat', 'LEEME.txt', 'README.md', 'CAMBIOS.md', 'GUIA-WHATSAPP.txt')

# ---------- Ajustes de juegos que cambió Game Mode Settings ----------
# ajustes-juegos.json guarda, por archivo, el valor ORIGINAL de cada clave que la app cambió
# ("Sección|Clave", o "*|Clave" en cualquier sección). Si una clave se cambia dos veces,
# se queda el primer valor: el de antes de usar Game Mode Boost.
function Get-RutaAjustesJuegos { return (Get-RutaDatos 'ajustes-juegos.json') }

function Leer-AjustesJuegos { return @(Como-Arreglo (Leer-Json (Get-RutaAjustesJuegos))) }

function Registrar-AjusteJuego([string]$Juego, [string]$Archivo, [string]$Proceso, $Antes) {
    if (-not $Archivo -or -not $Antes) { return }
    $lista = @(Leer-AjustesJuegos)
    $e = @($lista | Where-Object { [string]$_.Archivo -eq $Archivo })
    if ($e.Count) { $e = $e[0] } else {
        $e = [pscustomobject]@{ Juego = $Juego; Archivo = $Archivo; Proceso = $Proceso; Valores = [pscustomobject]@{} }
        $lista = @($lista) + @($e)
    }
    if (-not $e.Valores) { $e | Add-Member -Force NoteProperty Valores ([pscustomobject]@{}) }
    foreach ($k in @($Antes.Keys)) {
        if (-not $e.Valores.PSObject.Properties[[string]$k]) { $e.Valores | Add-Member -Force NoteProperty ([string]$k) ([string]$Antes[$k]) }
    }
    Guardar-Json (Get-RutaAjustesJuegos) @($lista)
}

# Olvida lo registrado de un archivo (por ejemplo, si el usuario volvió solo a su copia).
function Olvidar-AjusteJuego([string]$Archivo) {
    $lista = @(Leer-AjustesJuegos | Where-Object { [string]$_.Archivo -ne $Archivo })
    if ($lista.Count) { Guardar-Json (Get-RutaAjustesJuegos) @($lista) } else { Remove-Item (Get-RutaAjustesJuegos) -Force -ErrorAction SilentlyContinue }
}

# Cambia en las líneas de un ini solo las claves que ya existen (función pura).
# $Valores: "Sección|Clave" -> valor, o "*|Clave" para cualquier sección.
function Set-ClavesIni([string[]]$Lineas, $Valores) {
    $sec = ''
    return @(foreach ($l in $Lineas) {
        if ($l -match '^\s*\[(.+)\]\s*$') { $sec = $Matches[1]; $l; continue }
        if ($l -match '^\s*([^=;#\[]+?)\s*=') {
            $k = $Matches[1]
            if ($Valores.Contains("$sec|$k")) { "$k=$($Valores["$sec|$k"])"; continue }
            if ($Valores.Contains("*|$k")) { "$k=$($Valores["*|$k"])"; continue }
        }
        $l
    })
}

# Ajustes cambiados en versiones anteriores a la 0.1.19, que no tienen registro: se sacan de la
# copia más antigua que la app guardó (solo las claves que la app pudo haber cambiado).
function Get-AjustesJuegosAntiguos($Config) {
    $res = @()
    $carp = Get-RutaDatos 'respaldos'
    $ya = @(Leer-AjustesJuegos | ForEach-Object { [string]$_.Archivo })
    # Fortnite: grupos de calidad y límite de FPS
    $rutaFn = Get-RutaFortnite
    $copiaFn = @(Get-ChildItem $carp -Filter 'Fortnite-GameUserSettings-*.ini' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1)
    if ($rutaFn -and $copiaFn.Count -and ($ya -notcontains $rutaFn)) {
        $ini = Leer-Ini $copiaFn[0].FullName
        $v = [ordered]@{}
        foreach ($k in @($ini.Keys)) { if ($k -like 'ScalabilityGroups|sg.*Quality' -or $k -eq '/Script/FortniteGame.FortGameUserSettings|FrameRateLimit') { $v[$k] = $ini[$k] } }
        if ($v.Count) { $res += [pscustomobject]@{ Juego = 'Fortnite'; Archivo = $rutaFn; Proceso = 'FortniteClient-Win64-Shipping'; Valores = [pscustomobject]$v } }
    }
    # Pantalla sin bordes (0.1.11 a 0.1.18): el juego está en PantallaJuegos con su archivo y proceso
    foreach ($j in @(Como-Arreglo $Config.PantallaJuegos)) {
        if (-not $j -or -not $j.Archivo -or ($ya -contains [string]$j.Archivo) -or -not $j.Proceso) { continue }
        $copia = @(Get-ChildItem $carp -Filter ("{0}-GameUserSettings-*.ini" -f $j.Proceso) -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1)
        if (-not $copia.Count) { continue }
        $antes = Get-ValoresPantallaUE (Leer-TextoIni $copia[0].FullName).Lineas
        $v = [ordered]@{}
        foreach ($k in @('FullscreenMode', 'LastConfirmedFullscreenMode', 'PreferredFullscreenMode')) { if ($antes.Contains($k)) { $v["*|$k"] = $antes[$k] } }
        if ($v.Count) { $res += [pscustomobject]@{ Juego = [string]$j.Nombre; Archivo = [string]$j.Archivo; Proceso = [string]$j.Proceso; Valores = [pscustomobject]$v } }
    }
    return @($res)
}

# Todo lo que se puede devolver: lo registrado y lo de versiones anteriores.
function Get-AjustesJuegosParaDevolver($Config) {
    $l = @(Leer-AjustesJuegos) + @(Get-AjustesJuegosAntiguos $Config)
    return @($l | Where-Object { $_ -and $_.Archivo -and (Test-Path -LiteralPath ([string]$_.Archivo)) })
}

# Devuelve los ajustes. Un juego abierto no se toca (queda en Saltados).
function Restaurar-AjustesJuegos($Lista, [switch]$Prueba) {
    $hechos = @(); $saltados = @()
    foreach ($e in @($Lista)) {
        if (Juego-Abierto ([string]$e.Proceso)) { $saltados += [string]$e.Juego; continue }
        $v = [ordered]@{}
        foreach ($p in $e.Valores.PSObject.Properties) { $v[$p.Name] = [string]$p.Value }
        if (-not $Prueba) {
            $t = Leer-TextoIni ([string]$e.Archivo)
            Guardar-TextoIni ([string]$e.Archivo) (Set-ClavesIni $t.Lineas $v) $t.Codificacion
            Olvidar-AjusteJuego ([string]$e.Archivo)
        }
        $hechos += [string]$e.Juego
    }
    return [pscustomobject]@{ Hechos = @($hechos); Saltados = @($saltados) }
}

# ---------- Accesos del escritorio ----------
# ¿Este acceso abre esta copia de Game Mode Boost? (función pura)
function Es-AccesoDeLaApp([string]$Destino, [string]$Argumentos, [string]$Raiz) {
    if (Get-AccesoNuestro $Destino $Raiz) { return $true }
    if (-not $Raiz -or -not $Argumentos) { return $false }
    $app = $Raiz.TrimEnd('\', '/') + '\app\'
    foreach ($a in $Script:AccesosMJB) { if ($Argumentos.IndexOf($app + $a.Script, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true } }
    return $false
}

function Quitar-Accesos([string]$Escritorio, [string]$Raiz, [switch]$Prueba) {
    $quitados = @()
    if (-not (Es-Windows) -or -not $Escritorio -or -not (Test-Path -LiteralPath $Escritorio)) { return @() }
    try {
        $ws = New-Object -ComObject WScript.Shell
        foreach ($f in @(Get-ChildItem -LiteralPath $Escritorio -Filter *.lnk -ErrorAction SilentlyContinue)) {
            $l = $ws.CreateShortcut($f.FullName)
            if (-not (Es-AccesoDeLaApp ([string]$l.TargetPath) ([string]$l.Arguments) $Raiz)) { continue }
            if (-not $Prueba) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
            $quitados += $f.BaseName
        }
    } catch { Escribir-Log "Accesos: $($_.Exception.Message)" 'aviso' }
    return @($quitados)
}

# ---------- Archivos y datos ----------
# ¿Es esta carpeta una copia de Game Mode Boost? (tiene app\version.json de la app y ModoJuego.ps1)
function Test-EsCarpetaApp([string]$Raiz) {
    if (-not $Raiz) { return $false }
    $v = Leer-Json (Join-Path (Join-Path $Raiz 'app') 'version.json')
    return [bool]($v -and ([string]$v.Nombre -match '(?i)game mode boost|modo juego') -and (Test-Path -LiteralPath (Join-Path (Join-Path $Raiz 'app') 'ModoJuego.ps1')))
}

# La carpeta misma se borra solo si quedó vacía y su nombre es el de la app (función pura):
# así nunca se borra Descargas o el Escritorio si alguien extrajo el zip ahí.
function Puede-BorrarCarpetaApp([string]$Raiz) {
    if (-not $Raiz) { return $false }
    $r = $Raiz.TrimEnd('\', '/')
    if ($r -match '^[A-Za-z]:$' -or $r -eq '') { return $false }
    $hoja = Split-Path $r -Leaf
    return [bool]($hoja -match '(?i)^(game\s*mode\s*boost|modo\s*juego\s*b)([\s._-].*)?$')
}

# La carpeta de datos se borra solo si es la de la app (se llama ModoJuegoB).
function Puede-BorrarDatos([string]$Datos) {
    if (-not $Datos) { return $false }
    return [bool]((Split-Path $Datos.TrimEnd('\', '/') -Leaf) -match '(?i)^ModoJuegoB$')
}

# Qué se borra al final (función pura salvo Test-Path): rutas a borrar y carpetas que se
# quitan solo si quedan vacías.
function Get-PlanBorrado([string]$Raiz, [string]$Datos, [string]$Instalada) {
    $borrar = @(); $siVacia = @()
    if ($Datos -and (Puede-BorrarDatos $Datos)) { $borrar += $Datos }
    $esInstalada = $Instalada -and $Raiz -and ($Raiz.TrimEnd('\', '/') -ieq $Instalada.TrimEnd('\', '/'))
    if ($Raiz -and -not $esInstalada -and (Test-EsCarpetaApp $Raiz)) {
        foreach ($a in $Script:ArchivosPaquete) { $p = Join-Path $Raiz $a; if (Test-Path -LiteralPath $p) { $borrar += $p } }
        if (Puede-BorrarCarpetaApp $Raiz) { $siVacia += $Raiz }
    }
    return [pscustomobject]@{ Borrar = @($borrar); SiVacia = @($siVacia) }
}

function Get-TextoComillas([string]$t) { return "'" + ($t -replace "'", "''") + "'" }

# Script que borra al cerrarse la app: espera a que terminen sus procesos (que tienen
# archivos abiertos) y reintenta unos segundos. Texto puro, para poder probarlo.
function Get-ScriptBorrado([int[]]$Esperar, [string[]]$Borrar, [string[]]$SiVacia) {
    $ids = if (@($Esperar).Count) { (@($Esperar) -join ',') } else { '' }
    $b = (@($Borrar) | ForEach-Object { Get-TextoComillas $_ }) -join ','
    $v = (@($SiVacia) | ForEach-Object { Get-TextoComillas $_ }) -join ','
    return @"
`$ErrorActionPreference = 'SilentlyContinue'
foreach (`$i in @($ids)) { Wait-Process -Id `$i -Timeout 120 -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 2
foreach (`$r in @($b)) { for (`$k = 0; `$k -lt 10; `$k++) { if (-not (Test-Path -LiteralPath `$r)) { break }; Remove-Item -LiteralPath `$r -Recurse -Force -ErrorAction SilentlyContinue; if (Test-Path -LiteralPath `$r) { Start-Sleep -Seconds 1 } } }
foreach (`$c in @($v)) { if ((Test-Path -LiteralPath `$c) -and -not (Get-ChildItem -LiteralPath `$c -Force)) { Remove-Item -LiteralPath `$c -Force -ErrorAction SilentlyContinue } }
"@
}

# Lanza el borrado en un PowerShell oculto que sobrevive a esta ventana.
function Programar-Borrado([int[]]$Esperar, $Plan) {
    $txt = Get-ScriptBorrado $Esperar $Plan.Borrar $Plan.SiVacia
    $cod = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($txt))
    $cmd = Get-ComandoOculto "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand $cod" (Get-LanzadorOculto)
    $dir = if ($env:SystemRoot) { $env:SystemRoot } else { [IO.Path]::GetTempPath() }
    Start-Process -FilePath $cmd.Programa -ArgumentList $cmd.Argumentos -WorkingDirectory $dir -WindowStyle Hidden -ErrorAction Stop
}

# ¿Hace falta permiso de administrador para desinstalar?
function Test-DesinstalarNecesitaAdmin {
    if (-not (Es-Windows)) { return $false }
    if (Test-Path -LiteralPath (Get-CarpetaInstalada)) { return $true }
    if ((Get-CantidadTareas) -gt 0) { return $true }
    $d = Leer-Diario
    if ($d -and @($d.Cambios | Where-Object { @('LimiteGPU', 'TopeFPS', 'Monitor', 'VentiladoresAcer', 'Servicios', 'PerfilEOS', 'TareasPausadas') -contains $_.Tipo }).Count -gt 0) { return $true }
    return $false
}

# ---------- Todo junto ----------
# Devuelve los pasos ({Tipo, Ok, Texto}). Si algo de lo primero falla, se detiene y NO
# borra nada: así no se pierde el diario ni el registro de ajustes de juegos.
function Desinstalar-Todo {
    param([switch]$Prueba, [switch]$Juegos, [string]$Escritorio, [int[]]$Esperar, [scriptblock]$AlTerminarPaso)
    $res = New-Object System.Collections.ArrayList
    $avisar = { param($Tipo, $Ok, $Texto)
        $p = [pscustomobject]@{ Tipo = $Tipo; Ok = [bool]$Ok; Texto = $Texto }
        [void]$res.Add($p)
        if ($AlTerminarPaso) { try { $null = & $AlTerminarPaso $p } catch { } }
        Escribir-Log ("Desinstalar {0}: {1}" -f $Texto, $(if ($Ok) { 'ok' } else { 'FALLÓ' }))
    }
    $raiz = Split-Path $Script:RaizApp -Parent
    Escribir-Log "---- Desinstalar $(Get-NombreApp) $((Get-InfoVersion).Version) $(if ($Prueba) { '(prueba)' }) ----"

    # 1. Si Boost está activo, deshacer primero
    if ($Prueba) { $Script:SoloPrueba = $true }
    if (Leer-Diario) {
        $r = @(Restaurar-Todo -Prueba:$Prueba)
        $mal = @($r | Where-Object { -not $_.Ok })
        if ($mal.Count) {
            & $avisar 'Restaurar' $false ("No pude dejar todo como estaba ({0}). No desinstalé nada: cierra el juego y vuelve a intentarlo." -f (($mal | ForEach-Object { $_.Texto }) -join '; '))
            return @($res)
        }
        & $avisar 'Restaurar' $true 'Game Mode Boost estaba activo: dejé todo como estaba'
    }

    # 2. Ajustes de los juegos
    if ($Juegos) {
        $lista = @(Get-AjustesJuegosParaDevolver (Leer-Config))
        if ($lista.Count) {
            $r = Restaurar-AjustesJuegos $lista -Prueba:$Prueba
            if ($r.Saltados.Count) {
                & $avisar 'Juegos' $false ("Está abierto: {0}. Ciérralo y vuelve a desinstalar; no borré nada." -f ($r.Saltados -join ', '))
                return @($res)
            }
            & $avisar 'Juegos' $true ("Ajustes devueltos a como estaban en: {0}" -f ($r.Hechos -join ', '))
        }
    }

    # 3. Permiso guardado
    if ((Test-Path -LiteralPath (Get-CarpetaInstalada)) -or ((Es-Windows) -and (Get-CantidadTareas) -gt 0)) {
        if ($Prueba) { & $avisar 'Permiso' $true 'Permiso guardado: se quitaría (prueba)' }
        elseif (-not (Es-Administrador)) { & $avisar 'Permiso' $false 'Hace falta permiso de administrador para quitar las tareas y la copia en Archivos de programa. No borré nada más.'; return @($res) }
        else {
            $ok = Quitar-Permiso
            & $avisar 'Permiso' $ok $(if ($ok) { 'Tareas de Windows y copia en Archivos de programa quitadas' } else { 'Quité las tareas, pero no pude borrar la copia en Archivos de programa (bórrala a mano)' })
        }
    }

    # 4. Accesos del escritorio
    if (-not $Escritorio) { $Escritorio = [Environment]::GetFolderPath('Desktop') }
    $acc = @(Quitar-Accesos $Escritorio $raiz -Prueba:$Prueba)
    if ($acc.Count) { & $avisar 'Accesos' $true ("Accesos del escritorio quitados: {0}" -f ($acc -join ', ')) }

    # 5. Datos y archivos de la app, cuando se cierre la ventana
    $plan = Get-PlanBorrado $raiz (Get-CarpetaDatos) (Get-CarpetaInstalada)
    $ids = @(@($Esperar) + @($PID) | Where-Object { $_ -gt 0 } | Select-Object -Unique)
    if ($Prueba) { & $avisar 'Borrar' $true ("Se borrarían {0} elemento(s) al cerrar (prueba)" -f $plan.Borrar.Count); return @($res) }
    try {
        Programar-Borrado $ids $plan
        & $avisar 'Borrar' $true 'Tus datos y la carpeta de Game Mode Boost se borran unos segundos después de cerrar esta ventana'
    } catch {
        & $avisar 'Borrar' $false "No pude programar el borrado de la carpeta: bórrala a mano ($raiz)"
    }
    return @($res)
}

# Lo que se le muestra al usuario antes de confirmar (función pura con lo que se encontró).
function Get-TextoConfirmarDesinstalar([string]$Raiz, [bool]$Activo, [bool]$Permiso, [string[]]$JuegosCambiados) {
    $l = @('Esto quita Game Mode Boost de esta PC:')
    if ($Activo) { $l += '- Game Mode Boost está activo: primero deja todo como estaba (como Game Mode Recovery).' }
    if ($Permiso) { $l += '- Quita el permiso guardado: sus 2 tareas de Windows y su copia en Archivos de programa.' }
    $l += '- Quita sus accesos del escritorio.'
    $l += '- Borra tus datos: ajustes, partidas registradas y lo que aprendió del calor de tu equipo.'
    $l += "- Borra sus archivos de la carpeta $Raiz (si tiene otras cosas tuyas, esas se quedan)."
    $l += ''
    $l += 'No toca MSI Afterburner, RivaTuner ni tus juegos' + $(if (@($JuegosCambiados).Count) { ' (en la siguiente pregunta eliges si sus ajustes vuelven a como estaban).' } else { '.' })
    $l += 'Si quieres reportar un error, primero envía el registro (sección Registro).'
    $l += ''
    $l += '¿Desinstalar Game Mode Boost?'
    return ($l -join "`n")
}
