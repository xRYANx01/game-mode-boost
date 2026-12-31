# ==========================================================================
#  MODO JUEGO (versión B) - Monitor.ps1
#  Monitor en juego (MSI Afterburner + RivaTuner) y ventiladores de Acer.
#  Afterburner no viene con Modo Juego: si está instalado, se abre al activar
#  (pide administrador, como el propio programa) y se cierra al restaurar
#  solo si lo abrió Modo Juego.
# ==========================================================================

# ---------- Funciones puras (se prueban en Linux) ----------
# Nombre legible de una tecla virtual de Windows (las que se usan como atajo del monitor)
function Get-NombreTecla([int]$Vk) {
    $tabla = @{ 0x6A = '* (teclado numérico)'; 0x6B = '+ (teclado numérico)'; 0x6D = '- (teclado numérico)'; 0x6F = '/ (teclado numérico)'; 0x6E = '. (teclado numérico)'
                0x24 = 'Inicio'; 0x23 = 'Fin'; 0x2D = 'Insert'; 0x2E = 'Supr'; 0x21 = 'Re Pág'; 0x22 = 'Av Pág'; 0x91 = 'Bloq Despl'; 0x13 = 'Pausa' }
    if ($tabla.ContainsKey($Vk)) { return $tabla[$Vk] }
    if ($Vk -ge 0x60 -and $Vk -le 0x69) { return ('{0} (teclado numérico)' -f ($Vk - 0x60)) }
    if ($Vk -ge 0x70 -and $Vk -le 0x87) { return ('F{0}' -f ($Vk - 0x6F)) }
    return ''
}

function Es-TeclaExtendida([int]$Vk) { return (@(0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x2D, 0x2E, 0x6F) -contains $Vk) }

# Atajo para mostrar/ocultar el monitor, leído de MSIAfterburner.cfg.
# Afterburner escribe el valor en hexadecimal con una h al final (0000006Ah).
# Solo se acepta una tecla sola (sin Ctrl/Alt/Mayús) de las que no escriben texto,
# para que pulsarla nunca haga otra cosa. Si no hay o no se entiende: $null.
function Get-TeclaMonitorDeCfg([string[]]$Lineas) {
    $cand = @()
    foreach ($l in $Lineas) {
        if ($l -match '^\s*([A-Za-z]*OSD[A-Za-z]*Hotkey[A-Za-z]*|[A-Za-z]*Hotkey[A-Za-z]*OSD[A-Za-z]*)\s*=\s*([0-9A-Fa-f]{1,8})[hH]?\s*$') {
            $cand += [pscustomobject]@{ Clave = $Matches[1]; Valor = [Convert]::ToUInt32($Matches[2], 16) }
        }
    }
    $orden = @($cand | Where-Object { $_.Clave -match '(?i)toggle' }) + @($cand | Where-Object { $_.Clave -notmatch '(?i)toggle' -and $_.Clave -notmatch '(?i)off|on\b|server|record|capture|screen' })
    foreach ($c in $orden) {
        $v = [uint32]$c.Valor
        if ($v -eq 0) { continue }
        $vk = [int]($v -band 0xFF)
        # Afterburner guarda la tecla como el control de atajos de Windows: tecla abajo y, arriba,
        # Mayús 1, Ctrl 2, Alt 4 y 8 = tecla extendida (Insert, Inicio, Fin... del bloque de edición).
        $mods = [int](($v -shr 16) -band 0xFF)
        if ((($v -shr 8) -band 0xFF) -ne 0 -or ($v -shr 24) -ne 0) { continue }
        if (($mods -band 0x07) -ne 0) { continue }       # lleva Ctrl/Alt/Mayús: no se pulsa
        $ext = (($mods -band 0x08) -ne 0)
        $nombre = Get-NombreTecla $vk
        if (-not $nombre) { continue }
        # Sin la marca de extendida, Insert, Inicio, Fin... son las del teclado numérico (con Bloq Num apagado)
        if ((Es-TeclaExtendida $vk) -and -not $ext -and $vk -ne 0x6F) { $nombre = "$nombre (teclado numérico)" }
        return [pscustomobject]@{ Vk = $vk; Nombre = $nombre; Clave = $c.Clave; Ext = $ext }
    }
    return $null
}

# Valor que Afterburner guarda para una tecla sola (con la marca de extendida si hace falta: Insert = 0008002Dh)
function Get-ValorAtajoAfterburner([int]$Vk) {
    $v = [uint32]$Vk
    if (Es-TeclaExtendida $Vk) { $v = $v -bor 0x00080000 }
    return $v
}

# Otros atajos de Afterburner que usan el mismo valor (por ejemplo Insert puesto en "bloquear servidor de OSD")
function Get-AtajosRepetidos([string[]]$Lineas, [uint32]$Valor, [string]$Menos = 'OSDToggleHotkey') {
    $res = @()
    foreach ($l in $Lineas) {
        if ($l -match '^\s*([A-Za-z0-9]*Hotkey[A-Za-z0-9]*)\s*=\s*([0-9A-Fa-f]{1,8})[hH]?\s*$') {
            if ($Matches[1] -ne $Menos -and [Convert]::ToUInt32($Matches[2], 16) -eq $Valor) { $res += $Matches[1] }
        }
    }
    return ,$res
}

# Teclas que se ofrecen en Ajustes técnicos para ver u ocultar el monitor (casi ningún juego las usa)
$Script:TeclasMonitor = @(0x2D, 0x24, 0x23, 0x21, 0x22, 0x13, 0x91, 0x6A, 0x6F, 0x6D, 0x6B)

# Tecla virtual a partir de lo guardado en la configuración ('' = la que tenga Afterburner)
function Get-VkDeTecla([string]$Nombre) {
    if (-not $Nombre) { return 0 }
    if ($Nombre -match '^\*$') { return 0x6A }
    if ($Nombre -match '^(?i)F(\d{1,2})$') { return 0x6F + [int]$Matches[1] }
    foreach ($vk in 1..255) { if ((Get-NombreTecla $vk) -eq $Nombre) { return $vk } }
    return 0
}

# Pone la tecla de mostrar/ocultar en las líneas de MSIAfterburner.cfg (Insert: OSDToggleHotkey=0008002Dh).
# Con -Crudo, $Vk es el valor tal cual (para devolver el que había). Devuelve las líneas nuevas,
# si la línea existía y su valor anterior (texto hexadecimal).
function Set-TeclaEnCfg([string[]]$Lineas, [int]$Vk, [switch]$Crudo) {
    $hay = $false; $antes = $null
    $valor = if ($Crudo) { [uint32]$Vk } else { Get-ValorAtajoAfterburner $Vk }
    $res = @(foreach ($l in $Lineas) {
        if ($l -match '^\s*OSDToggleHotkey\s*=\s*([0-9A-Fa-f]{1,8})[hH]?\s*$') { $hay = $true; $antes = $Matches[1]; ('OSDToggleHotkey={0:X8}h' -f $valor) } else { $l }
    })
    return [pscustomobject]@{ Lineas = $res; Habia = $hay; Antes = $antes }
}

# Cambia (o lee) EnableOSD= en el perfil global de RivaTuner
function Get-ValorEnableOSD([string[]]$Lineas) {
    foreach ($l in $Lineas) { if ($l -match '^\s*EnableOSD\s*=\s*(\d+)') { return [int]$Matches[1] } }
    return $null
}
function Set-ValorEnableOSD([string[]]$Lineas, [int]$Valor) {
    $hay = $false
    $res = @(foreach ($l in $Lineas) { if ($l -match '^\s*EnableOSD\s*=') { $hay = $true; "EnableOSD=$Valor" } else { $l } })
    return [pscustomobject]@{ Lineas = $res; Habia = $hay }
}

# ---------- Lado real (Windows) ----------
$Script:ProcesosMonitor = @('MSIAfterburner','RTSS','RTSSHooksLoader64','RTSSHooksLoader','EncoderServer','EncoderServer64')

function Get-TeclaMonitor($Perfil, [string]$Forzada) {
    if ($Forzada) {
        $vk = Get-VkDeTecla $Forzada
        if ($vk -gt 0) { return [pscustomobject]@{ Vk = $vk; Nombre = (Get-NombreTecla $vk); Clave = 'config'; Ext = (Es-TeclaExtendida $vk) } }
    }
    $cfg = Join-Path (Split-Path $Perfil.Herramientas.Afterburner -Parent) 'Profiles\MSIAfterburner.cfg'
    if (-not (Test-Path $cfg)) { return $null }
    return (Get-TeclaMonitorDeCfg @(Get-Content $cfg -Encoding Default -ErrorAction SilentlyContinue))
}


function Pulsar-Tecla([int]$Vk, $Ext = $null) {
    if (-not ('ModoJuegoB.Tecla' -as [type])) { [void](Cargar-Nativo) }
    if (-not ('ModoJuegoB.Tecla' -as [type])) { Add-Type -Namespace ModoJuegoB -Name Tecla -MemberDefinition $Script:CodigoTecla }
    $scan = [byte][ModoJuegoB.Tecla]::MapVirtualKey([uint32]$Vk, 0)
    # Insert, Inicio, Fin, Re Pág, Av Pág, Supr y / del teclado numérico son teclas "extendidas":
    # sin esa marca Windows las toma por las del teclado numérico (Insert sería el 0).
    if ($null -eq $Ext) { $Ext = (Es-TeclaExtendida $Vk) }
    $ext = [uint32]$(if ($Ext) { 1 } else { 0 })
    [ModoJuegoB.Tecla]::keybd_event([byte]$Vk, $scan, $ext, [UIntPtr]::Zero); Start-Sleep -Milliseconds 100
    [ModoJuegoB.Tecla]::keybd_event([byte]$Vk, $scan, ($ext -bor 2), [UIntPtr]::Zero)
}

# Abre un programa fuera de la tarea programada (por WMI, como la versión A). Con el permiso
# guardado, Game Mode Boost corre dentro de una tarea de Windows; si Afterburner nace ahí
# (0.1.8), su tecla de mostrar u ocultar el monitor no responde. Si WMI falla, se abre normal.
function Abrir-Desligado([string]$Programa) {
    $dir = Split-Path $Programa -Parent
    try {
        $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = "`"$Programa`""; CurrentDirectory = $dir } -ErrorAction Stop
        if ($r.ReturnValue -eq 0) { Escribir-Log "Abierto fuera de la tarea: $(Split-Path $Programa -Leaf) (pid $($r.ProcessId))"; return $true }
        Escribir-Log "WMI no abrió $(Split-Path $Programa -Leaf) (código $($r.ReturnValue)); se abre de la forma normal" 'aviso'
    } catch { Escribir-Log "WMI no disponible para abrir $(Split-Path $Programa -Leaf): $($_.Exception.Message)" 'aviso' }
    Start-Process -FilePath $Programa -WorkingDirectory $dir -WindowStyle Minimized -ErrorAction SilentlyContinue
    return $false
}

function Aplicar-Monitor {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $ab = $Perfil.Herramientas.Afterburner
    if (-not $ab) { return [pscustomobject]@{ Ok = $false; Texto = 'MSI Afterburner no está instalado: sin monitor en juego' } }
    $tecla = $null
    if (-not $Prueba) { $tecla = Get-TeclaMonitor $Perfil ([string]$Accion.Parametros.Tecla) }
    $txtTecla = if ($tecla) { "pulsa $($tecla.Nombre) en el juego para verlo u ocultarlo" } else { 'se ve en el juego desde el inicio' }
    $vkElegida = Get-VkDeTecla ([string]$Accion.Parametros.Tecla)
    if (-not $Prueba -and (Get-Process MSIAfterburner -ErrorAction SilentlyContinue)) {
        $extra = if ($vkElegida) { ' (la tecla elegida en Game Mode Settings se aplica cuando Game Mode Boost abre Afterburner; ciérralo antes de activar)' } else { '' }
        return [pscustomobject]@{ Ok = $true; Texto = "Monitor en juego listo (MSI Afterburner ya estaba abierto): $(if ($tecla -and -not $vkElegida) { $txtTecla } else { 'usa tu tecla de Afterburner para verlo' })$extra" }
    }
    $glob = Get-ArchivoPerfilRTSS $Perfil
    $antesOSD = $null
    if (-not $Prueba -and $glob -and (Test-Path $glob)) { $antesOSD = Get-ValorEnableOSD @(Get-Content $glob -Encoding Default) }
    # Tecla elegida en Ajustes técnicos: se escribe en Afterburner (cerrado) y se devuelve al restaurar.
    $cfgAB = Join-Path (Split-Path $ab -Parent) 'Profiles\MSIAfterburner.cfg'
    $teclaAntes = $null
    if (-not $Prueba -and $vkElegida -gt 0 -and (Test-Path $cfgAB)) {
        $r = Set-TeclaEnCfg @(Get-Content $cfgAB -Encoding Default) $vkElegida
        if ($r.Habia -and [Convert]::ToUInt32([string]$r.Antes, 16) -ne (Get-ValorAtajoAfterburner $vkElegida)) {
            Set-Content -Path $cfgAB -Value $r.Lineas -Encoding Default
            $teclaAntes = [string]$r.Antes
            Escribir-Log "Tecla del monitor en Afterburner: $(Get-NombreTecla $vkElegida) (antes $teclaAntes)"
        }
    }
    $aviso = ''
    if (-not $Prueba -and $tecla -and (Test-Path $cfgAB)) {
        $valorT = if ($vkElegida -gt 0) { Get-ValorAtajoAfterburner $vkElegida } else { [uint32]($tecla.Vk -bor $(if ($tecla.Ext) { 0x00080000 } else { 0 })) }
        $rep = Get-AtajosRepetidos @(Get-Content $cfgAB -Encoding Default) $valorT
        if ($rep.Count -gt 0) {
            Escribir-Log "La tecla del monitor también está en otro atajo de Afterburner: $($rep -join ', ')" 'aviso'
            $aviso = " Ojo: $($tecla.Nombre) también está puesta en otro atajo de Afterburner ($($rep -join ', ')); quítala de ahí en Afterburner > Ajustes > Visualización en pantalla."
        }
    }
    Anotar-Cambio $Diario 'Monitor' ([pscustomobject]@{ Archivo = $glob; OSDAntes = $antesOSD; Abierto = $true; CfgAfterburner = $cfgAB; TeclaAntes = $teclaAntes })
    if ($Prueba) { return $true }
    # El interruptor general de RivaTuner encendido: Afterburner arranca creyendo que el monitor
    # se ve, y su tecla lo alterna. Para empezar oculto se pulsa la tecla una vez.
    if ($glob -and (Test-Path $glob) -and $antesOSD -ne 1) {
        $r = Set-ValorEnableOSD @(Get-Content $glob -Encoding Default) 1
        if ($r.Habia) { Set-Content -Path $glob -Value $r.Lineas -Encoding Default }
    }
    Abrir-Desligado $ab
    $lim = (Get-Date).AddSeconds(10)
    while ((Get-Date) -lt $lim -and -not (Get-Process MSIAfterburner -ErrorAction SilentlyContinue)) { Esperar 500 }
    if (-not (Get-Process MSIAfterburner -ErrorAction SilentlyContinue)) { return [pscustomobject]@{ Ok = $false; Texto = 'No se pudo abrir el monitor (MSI Afterburner)' } }
    Esperar 6000    # Afterburner abre RivaTuner y carga sus sensores
    if ($tecla) {
        Pulsar-Tecla $tecla.Vk $tecla.Ext
        Escribir-Log "Monitor oculto al inicio con la tecla $($tecla.Nombre) ($($tecla.Clave))"
    } else { Escribir-Log 'Monitor sin tecla simple configurada: queda visible' }
    return [pscustomobject]@{ Ok = $true; Texto = "Monitor en juego listo (MSI Afterburner): $txtTecla$aviso" }
}

function Restaurar-Monitor($Datos) {
    if (-not $Datos.Abierto) { return $true }
    foreach ($n in $Script:ProcesosMonitor) { Get-Process -Name $n -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 800
    if ($null -ne $Datos.OSDAntes -and $Datos.Archivo -and (Test-Path $Datos.Archivo)) {
        $r = Set-ValorEnableOSD @(Get-Content $Datos.Archivo -Encoding Default) ([int]$Datos.OSDAntes)
        if ($r.Habia) { Set-Content -Path $Datos.Archivo -Value $r.Lineas -Encoding Default }
    }
    if ($Datos.TeclaAntes -and $Datos.CfgAfterburner -and (Test-Path $Datos.CfgAfterburner)) {
        $r = Set-TeclaEnCfg @(Get-Content $Datos.CfgAfterburner -Encoding Default) ([int][Convert]::ToUInt32([string]$Datos.TeclaAntes, 16)) -Crudo
        if ($r.Habia) { Set-Content -Path $Datos.CfgAfterburner -Value $r.Lineas -Encoding Default }
    }
    return (-not (Get-Process MSIAfterburner -ErrorAction SilentlyContinue))
}

# ---------- Ventiladores de Acer (firmware, lo mismo que usa NitroSense) ----------
# Ventilador CPU = id 1, GPU = id 4; modo 1 = automático, 3 = personalizado;
# perfil 1 = Equilibrado, 4 = Rendimiento.
# Todo va en PORCENTAJE del máximo de cada ventilador, no en RPM fijas: en la laptop
# de pruebas 6000 de unas 7000 RPM es un 86 %, pero otra laptop puede llegar solo a
# 5000 RPM. El máximo se calcula con dos lecturas (60 % y 85 %) sin llevarlos nunca al 100 %.
$Script:FraccionObjetivo = $(if ($Script:FraccionObjetivoVent) { $Script:FraccionObjetivoVent } else { 0.86 }); $Script:FraccionMargen = 0.035; $Script:PctMin = 50; $Script:PctMax = 92
$Script:PctMedida = @(60, 85)

# Máximo de RPM de un ventilador a partir de dos lecturas (función pura).
# Con una sola lectura válida se supone que las RPM crecen en proporción al porcentaje.
function Get-RpmMaximo([int]$Pct1, [int]$Rpm1, [int]$Pct2, [int]$Rpm2) {
    $max = 0
    if ($Pct2 -gt $Pct1 -and $Rpm1 -gt 300 -and $Rpm2 -gt $Rpm1) {
        $pendiente = ($Rpm2 - $Rpm1) / [double]($Pct2 - $Pct1)
        $max = $Rpm2 + $pendiente * (100 - $Pct2)
    } elseif ($Pct2 -gt 0 -and $Rpm2 -gt 300) { $max = $Rpm2 * 100.0 / $Pct2 }
    elseif ($Pct1 -gt 0 -and $Rpm1 -gt 300) { $max = $Rpm1 * 100.0 / $Pct1 }
    if ($max -le 0) { return 0 }
    $max = [math]::Max($max, [math]::Max($Rpm1, $Rpm2))
    return [int]([math]::Round($max / 50) * 50)
}

# RPM objetivo y margen para un ventilador de este equipo (función pura)
function Get-ObjetivoVentilador([int]$RpmMaximo) {
    if ($RpmMaximo -le 0) { return $null }
    $obj = [int][math]::Round($RpmMaximo * $Script:FraccionObjetivo)
    $m = [int][math]::Round($RpmMaximo * $Script:FraccionMargen)
    return [pscustomobject]@{ Objetivo = $obj; Min = $obj - $m; Max = $obj + $m }
}

# Siguiente porcentaje para acercarse al objetivo de ESTE ventilador (función pura)
function Get-PctVentilador([int]$Pct, [int]$Rpm, [int]$RpmMaximo) {
    $o = Get-ObjetivoVentilador $RpmMaximo
    if (-not $o) { return [int][math]::Max($Script:PctMin, [math]::Min($Script:PctMax, [math]::Round($Script:FraccionObjetivo * 100))) }
    if ($Rpm -ge $o.Min -and $Rpm -le $o.Max) { return $Pct }
    $nuevo = if ($Rpm -gt 300) { [math]::Round($Pct * $o.Objetivo / $Rpm) } else { $Pct + 10 }
    return [int][math]::Max($Script:PctMin, [math]::Min($Script:PctMax, $nuevo))
}

# La calibración guardada sirve si trae el máximo de cada ventilador (desde la 0.1.20)
function Test-CalibracionVentiladores($Cal) {
    return [bool]($Cal -and [int]$Cal.MaxCPU -gt 0 -and [int]$Cal.MaxGPU -gt 0 -and [int]$Cal.CPU -gt 0 -and [int]$Cal.GPU -gt 0)
}

function Acer([string]$Metodo, [uint64]$Entrada) {
    try {
        $i = Get-CimInstance -Namespace root\WMI -ClassName AcerGamingFunction -OperationTimeoutSec 8 -ErrorAction Stop | Select-Object -First 1
        $r = Invoke-CimMethod -InputObject $i -MethodName $Metodo -Arguments @{ gmInput = $Entrada } -OperationTimeoutSec 8 -ErrorAction Stop
        return [uint64]$r.gmOutput
    } catch { Escribir-Log "Acer $Metodo falló: $($_.Exception.Message)" 'aviso'; return $null }
}
function Leer-VentiladoresAcer {
    $b = Acer 'GetGamingFanBehavior' 9; $p = Acer 'GetGamingMiscSetting' 0x0B
    $c = Acer 'GetGamingFanSpeed' 1;    $g = Acer 'GetGamingFanSpeed' 4
    if ($null -eq $b -or $null -eq $p) { return $null }
    return [pscustomobject]@{ ModoCPU = [int](($b -shr 8) -band 3); ModoGPU = [int](($b -shr 14) -band 3)
                              Perfil = [int](($p -shr 8) -band 0xFF); VelCPU = [int](($c -shr 8) -band 0xFF); VelGPU = [int](($g -shr 8) -band 0xFF) }
}
function Leer-RPMAcer {
    $c = Acer 'GetGamingSysInfo' 0x0201; $g = Acer 'GetGamingSysInfo' 0x0601
    return @([int](($c -shr 8) -band 0xFFFF), [int](($g -shr 8) -band 0xFFFF))
}
function Poner-ModosAcer([int]$Cpu, [int]$Gpu) { return Acer 'SetGamingFanBehavior' (0x9 -bor ($Cpu -shl 16) -bor ($Gpu -shl 22)) }
function Poner-VelocidadAcer([int]$Id, [int]$Pct) { return Acer 'SetGamingFanSpeed' ($Id -bor ($Pct -shl 8)) }
function Poner-PerfilAcer([int]$Perfil) { return Acer 'SetGamingMiscSetting' (0x0B -bor ($Perfil -shl 8)) }

function Aplicar-VentiladoresAcer {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    if ($Prueba) { Anotar-Cambio $Diario 'VentiladoresAcer' ([pscustomobject]@{ Antes = $null }); return $true }
    $antes = Leer-VentiladoresAcer
    if (-not $antes) { return [pscustomobject]@{ Ok = $false; Texto = 'No se pudo leer el control de ventiladores de Acer; se dejan como estaban' } }
    Anotar-Cambio $Diario 'VentiladoresAcer' ([pscustomobject]@{ Antes = $antes })
    $det = @()
    [void](Poner-PerfilAcer 4); Esperar 800
    if ((Leer-VentiladoresAcer).Perfil -eq 4) { $det += 'Modo Rendimiento de Acer' } else { [void](Poner-PerfilAcer $antes.Perfil); $det += 'El modo Rendimiento de Acer no respondió (se deja como estaba)' }
    $cal = Leer-Json (Get-RutaDatos 'ventiladores.json')
    [void](Poner-ModosAcer 3 3)
    if (Test-CalibracionVentiladores $cal) {
        $maxRpm = @([int]$cal.MaxCPU, [int]$cal.MaxGPU); $pct = @([int]$cal.CPU, [int]$cal.GPU)
    } else {
        # Primera vez en este equipo (o calibración de antes de la 0.1.20, que usaba RPM fijas):
        # dos lecturas para saber hasta dónde llega cada ventilador, sin pasar del 85 %.
        $lect = @()
        foreach ($pm in $Script:PctMedida) {
            [void](Poner-VelocidadAcer 1 $pm); [void](Poner-VelocidadAcer 4 $pm)
            Esperar 12000
            $lect += , (Leer-RPMAcer)
            Escribir-Log ("Medida de ventiladores al {0}%: CPU {1} RPM, GPU {2} RPM" -f $pm, $lect[-1][0], $lect[-1][1])
        }
        $maxRpm = @((Get-RpmMaximo $Script:PctMedida[0] $lect[0][0] $Script:PctMedida[1] $lect[1][0]),
                    (Get-RpmMaximo $Script:PctMedida[0] $lect[0][1] $Script:PctMedida[1] $lect[1][1]))
        Escribir-Log ("Máximo calculado de los ventiladores: CPU {0} RPM, GPU {1} RPM" -f $maxRpm[0], $maxRpm[1])
        if ($maxRpm[0] -lt 1000 -or $maxRpm[1] -lt 1000) {
            [void](Poner-ModosAcer 1 1)
            return [pscustomobject]@{ Ok = $false; Texto = 'No se pudo medir hasta dónde llegan los ventiladores: se dejan en automático' }
        }
        $pct = @((Get-PctVentilador $Script:PctMedida[1] $lect[1][0] $maxRpm[0]), (Get-PctVentilador $Script:PctMedida[1] $lect[1][1] $maxRpm[1]))
    }
    $rpm = @(0, 0); $ok = $false
    for ($n = 0; $n -lt 5; $n++) {
        [void](Poner-VelocidadAcer 1 $pct[0]); [void](Poner-VelocidadAcer 4 $pct[1])
        Esperar 12000   # los ventiladores tardan en estabilizarse
        $rpm = Leer-RPMAcer
        Escribir-Log ("Ventiladores {0}%/{1}% -> CPU {2} RPM, GPU {3} RPM" -f $pct[0], $pct[1], $rpm[0], $rpm[1])
        $nuevo = @((Get-PctVentilador $pct[0] $rpm[0] $maxRpm[0]), (Get-PctVentilador $pct[1] $rpm[1] $maxRpm[1]))
        $ok = ($nuevo[0] -eq $pct[0] -and $nuevo[1] -eq $pct[1])
        if ($ok) { break }
        if ($nuevo[0] -eq $pct[0] -and $nuevo[1] -eq $pct[1]) { break }
        $pct = $nuevo
    }
    $m = Leer-VentiladoresAcer
    $minimo = @([int]($maxRpm[0] * 0.5), [int]($maxRpm[1] * 0.5))
    if ($m -and $m.ModoCPU -eq 3 -and $m.ModoGPU -eq 3 -and $rpm[0] -ge $minimo[0] -and $rpm[1] -ge $minimo[1]) {
        Guardar-Json (Get-RutaDatos 'ventiladores.json') ([pscustomobject]@{ CPU = $pct[0]; GPU = $pct[1]; MaxCPU = $maxRpm[0]; MaxGPU = $maxRpm[1]; Fraccion = $Script:FraccionObjetivo })
        $t = 'Ventiladores personalizados: CPU {0} RPM ({1} % de su máximo), GPU {2} RPM ({3} % de su máximo) ({4})' -f $rpm[0], [int][math]::Round(100.0 * $rpm[0] / $maxRpm[0]), $rpm[1], [int][math]::Round(100.0 * $rpm[1] / $maxRpm[1]), ($det -join '; ')
        return [pscustomobject]@{ Ok = $true; Texto = $t }
    }
    [void](Poner-ModosAcer 1 1)
    return [pscustomobject]@{ Ok = $false; Texto = 'Los ventiladores no respondieron como se esperaba: se dejan en automático' }
}

function Restaurar-VentiladoresAcer($Datos) {
    $a = $Datos.Antes
    if (-not $a) { return $true }
    $cpu = if (@(1, 2, 3) -contains [int]$a.ModoCPU) { [int]$a.ModoCPU } else { 1 }
    $gpu = if (@(1, 2, 3) -contains [int]$a.ModoGPU) { [int]$a.ModoGPU } else { 1 }
    [void](Poner-ModosAcer $cpu $gpu)
    if ($cpu -eq 3) { [void](Poner-VelocidadAcer 1 ([int]$a.VelCPU)) }
    if ($gpu -eq 3) { [void](Poner-VelocidadAcer 4 ([int]$a.VelGPU)) }
    [void](Poner-PerfilAcer ([int]$a.Perfil))
    Start-Sleep -Milliseconds 800
    $d = Leer-VentiladoresAcer
    return [bool]($d -and $d.ModoCPU -eq $cpu -and $d.ModoGPU -eq $gpu -and $d.Perfil -eq [int]$a.Perfil)
}

# 0.1.35: ventiladores al máximo mientras un juego exigente lleva la gráfica al tope ('subir'), o de
# vuelta a lo que puso Boost ('bajar'). Solo si siguen en personalizado (los puso Boost en esta
# sesión). La subida se confirma leyendo la velocidad pedida o las RPM; si no se confirma, se
# vuelve a lo de Boost. Devuelve Arriba (quedaron al máximo) y Seguir ($false: no tocarlos más).
function Cambiar-VentiladoresJuego([string]$Que, [string]$Ruta, $Cal, [string]$Alto = '') {
    $estado = Leer-VentiladoresAcer
    if (-not $estado) { Esperar 500; $estado = Leer-VentiladoresAcer }
    if (-not $estado -or $estado.ModoCPU -ne 3 -or $estado.ModoGPU -ne 3) {
        Escribir-Log '[ventiladores] no están en personalizado o no responden: Boost no los cambia más en esta partida' 'aviso'
        return [pscustomobject]@{ Arriba = $false; Seguir = $false }
    }
    $nombre = if ($Ruta) { [IO.Path]::GetFileName($Ruta) } else { 'el juego' }
    if ($Que -eq 'subir') {
        [void](Poner-VelocidadAcer 1 100); [void](Poner-VelocidadAcer 4 100)
        $ok = $false
        for ($n = 0; $n -lt 4 -and -not $ok; $n++) {
            Esperar 1500
            if ($Alto -and (Test-Path $Alto)) { break }   # Recovery pidió parar: se bajan abajo y Recovery termina
            $d = Leer-VentiladoresAcer
            if ($d -and [int]$d.VelCPU -ge 100 -and [int]$d.VelGPU -ge 100) { $ok = $true; break }
            $rpm = @(Leer-RPMAcer)
            if ($rpm.Count -ge 2 -and [int]$Cal.MaxCPU -gt 0 -and [int]$Cal.MaxGPU -gt 0 -and [int]$rpm[0] -ge [int]$Cal.MaxCPU * 0.9 -and [int]$rpm[1] -ge [int]$Cal.MaxGPU * 0.9) { $ok = $true }
        }
        if ($ok) {
            Escribir-Log "[ventiladores] $nombre lleva la gráfica al tope y caliente: ventiladores al máximo (Recovery los devuelve)"
            return [pscustomobject]@{ Arriba = $true; Seguir = $true }
        }
        [void](Poner-VelocidadAcer 1 ([int]$Cal.CPU)); [void](Poner-VelocidadAcer 4 ([int]$Cal.GPU))
        Escribir-Log '[ventiladores] no confirmaron el máximo: se dejan como los puso Boost y no se cambian más en esta partida' 'aviso'
        return [pscustomobject]@{ Arriba = $false; Seguir = $false }
    }
    $a = Poner-VelocidadAcer 1 ([int]$Cal.CPU); $b = Poner-VelocidadAcer 4 ([int]$Cal.GPU)
    $bien = ($null -ne $a -and $null -ne $b)
    Escribir-Log ("[ventiladores] {0}: ventiladores otra vez al {1} %/{2} %{3}" -f $nombre, [int]$Cal.CPU, [int]$Cal.GPU, $(if ($bien) { '' } else { ' (no respondieron; Recovery los devuelve)' })) $(if ($bien) { 'info' } else { 'aviso' })
    return [pscustomobject]@{ Arriba = (-not $bien); Seguir = $bien }
}
