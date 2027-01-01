# ==========================================================================
#  MODO JUEGO (versión B) - Analisis.ps1
#  Resume una partida (CSV del registrador) y aprende de ella:
#  la primera partida es la "prueba inicial" del equipo; con permiso del
#  usuario, las siguientes afinan el límite de la gráfica (autoajuste).
#  Funciones puras: se prueban con partidas simuladas.
# ==========================================================================

function Percentil([double[]]$Valores, [double]$P) {
    if (-not $Valores -or $Valores.Count -eq 0) { return $null }
    # 0.1.37: orden nativo (mismo resultado que Sort-Object, mucho más rápido en partidas largas)
    $o = [double[]]$Valores.Clone(); [Array]::Sort($o)
    $i = [math]::Ceiling(($P / 100) * $o.Count) - 1
    if ($i -lt 0) { $i = 0 }
    return [double]$o[[int]$i]
}

function Numeros($Filas, [string]$Campo) {
    $r = New-Object System.Collections.Generic.List[double]
    foreach ($f in $Filas) {
        $v = $f.$Campo
        if ($null -ne $v -and "$v" -ne '') { $d = 0.0; if ([double]::TryParse(("$v" -replace ',', '.'), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $r.Add($d) } }
    }
    return ,$r.ToArray()
}

function Media([double[]]$v) { if (-not $v -or $v.Count -eq 0) { return $null }; return [math]::Round((($v | Measure-Object -Average).Average), 1) }
# "1 % bajos": el promedio del peor 1 % de los segundos (como la versión A), no un solo valor.
function Media-PeorPorCiento([double[]]$v, [double]$P) {
    if (-not $v -or $v.Count -eq 0) { return $null }
    $n = [int][math]::Max(1, [math]::Floor($v.Count * $P / 100))
    $o = [double[]]$v.Clone(); [Array]::Sort($o)
    $peores = [double[]]$o[0..($n - 1)]
    return [math]::Round((($peores | Measure-Object -Average).Average), 1)
}
function Maximo([double[]]$v) { if (-not $v -or $v.Count -eq 0) { return $null }; return [math]::Round((($v | Measure-Object -Maximum).Maximum), 1) }

function Resumir-Partida($Filas, [int]$UmbralCPU = 90) {
    $Filas = @($Filas)
    # El primer minuto (cargas, menús, shaders) no cuenta si la partida es larga.
    if ($Filas.Count -ge 180) { $Filas = @($Filas[60..($Filas.Count - 1)]) }
    # Si hubo juego detectado, solo cuentan los segundos con juego.
    # 0.1.37: .Where() en lugar de Where-Object (mismo resultado, más rápido con partidas de muchas horas)
    $conJuego = @($Filas.Where({ $_.Juego }))
    $base = if ($conJuego.Count -ge 60) { $conJuego } else { $Filas }
    $juego = ''
    if ($conJuego.Count -gt 0) { $juego = ($conJuego | Group-Object Juego | Sort-Object Count -Descending | Select-Object -First 1).Name }
    $fps = Numeros $base 'FPS'; $cpu = Numeros $base 'CPU_C'; $gpu = Numeros $base 'GPU_C'; $w = Numeros $base 'GPU_W'
    # 0.1.35: con los ventiladores al máximo la gráfica va más fresca de lo normal. Para no subir su
    # límite por eso, el percentil caliente es el mayor entre el de toda la partida y el de los
    # segundos con los ventiladores como siempre, y Aprender-DePartida no sube nada en esa partida.
    $normales = @($base.Where({ $_.VentMax -ne 'si' }))
    $ventMaxSeg = $base.Count - $normales.Count
    $cpuN = if ($ventMaxSeg -gt 0 -and $normales.Count -ge 60) { Numeros $normales 'CPU_C' } else { @() }
    $gpuN = if ($ventMaxSeg -gt 0 -and $normales.Count -ge 60) { Numeros $normales 'GPU_C' } else { @() }
    $cpuP95 = if ($cpu.Count) { Percentil $cpu 95 } else { $null }
    $gpuP95 = if ($gpu.Count) { Percentil $gpu 95 } else { $null }
    if ($cpuN.Count -and $null -ne $cpuP95) { $cpuP95 = [math]::Max([double]$cpuP95, [double](Percentil $cpuN 95)) }
    if ($gpuN.Count -and $null -ne $gpuP95) { $gpuP95 = [math]::Max([double]$gpuP95, [double](Percentil $gpuN 95)) }
    # Velocidad real de la gráfica con carga (uso >= 80 %), antes de cualquier freno
    $carga = @($base | Where-Object { $_.Freno -ne 'si' -and $_.VentMax -ne 'si' -and "$($_.GPU_Uso)" -ne '' -and [double]("$($_.GPU_Uso)" -replace ',', '.') -ge 80 })
    $mhzCarga = Numeros $carga 'GPU_MHz'
    return [pscustomobject]@{
        Segundos = $base.Count; Juego = $juego
        FPS_media = Media $fps; FPS_max = Maximo $fps; FPS_1bajo = (Media-PeorPorCiento $fps 1)
        CPU_media = Media $cpu; CPU_max = Maximo $cpu; CPU_p95 = $cpuP95
        CPU_seg90 = @($cpu.Where({ $_ -ge $UmbralCPU })).Count   # segundos al 90 % o más de su máximo
        GPU_media = Media $gpu; GPU_max = Maximo $gpu; GPU_p95 = $gpuP95
        GPU_W_media = Media $w
        CPU_uso_media = Media (Numeros $base 'CPU_Uso'); VRAM_max = Maximo (Numeros $base 'VRAM_MB')
        GPU_MHzCarga = $(if ($mhzCarga.Count -ge 60) { [int](Percentil $mhzCarga 95) } else { $null })
        Freno = (@($base.Where({ $_.Freno -eq 'si' })).Count -gt 0)
        HayTemperaturas = ($cpu.Count -gt 0 -or $gpu.Count -gt 0)
        VentMaxSeg = $ventMaxSeg
    }
}

# Aprende de una partida. Devuelve la nueva calibración y frases para el usuario.
function Aprender-DePartida {
    param($Resumen, $Calibracion, $Perfil, [bool]$AutoajustePermitido, $LimiteUsado)
    $notas = New-Object System.Collections.ArrayList
    $minimo = 300   # 5 minutos
    if ($Resumen.Segundos -lt $minimo) {
        [void]$notas.Add('La partida duró menos de 5 minutos: no la uso para ajustar nada.')
        return [pscustomobject]@{ Calibracion = $Calibracion; Notas = @($notas); Cambio = $false }
    }
    if (-not $Resumen.HayTemperaturas) {
        [void]$notas.Add('No pude leer temperaturas (falta MSI Afterburner o nvidia-smi). Uso valores prudentes.')
        return [pscustomobject]@{ Calibracion = $Calibracion; Notas = @($notas); Cambio = $false }
    }
    # Si el límite de la gráfica no se mantuvo (otro programa lo borró), las temperaturas
    # no corresponden a los ajustes de Modo Juego: esa partida no sirve para calibrar.
    if ($LimiteUsado -and [int]$LimiteUsado.MHz -gt 0 -and $null -ne $Resumen.GPU_MHzCarga -and [int]$Resumen.GPU_MHzCarga -gt ([int]$LimiteUsado.MHz + 100)) {
        [void]$notas.Add(('La gráfica funcionó por encima de su límite ({0} MHz en vez de {1}), así que no uso esta partida para ajustar las temperaturas.' -f $Resumen.GPU_MHzCarga, $LimiteUsado.MHz))
        return [pscustomobject]@{ Calibracion = $Calibracion; Notas = @($notas); Cambio = $false }
    }
    $nueva = [ordered]@{ Sesiones = 0; Fecha = ''; CPU_p95 = 0; CPU_seg90 = 0; GPU_p95 = 0; FactorGPU = $null; GPU_MHzMax = 0; Historial = @() }
    if ($Calibracion) { foreach ($p in $Calibracion.PSObject.Properties) { $nueva[$p.Name] = $p.Value } }
    $nueva.Formato = $Script:FormatoCalibracion
    $primera = ([int]$nueva.Sesiones -lt 1)
    $nueva.Sesiones = [int]$nueva.Sesiones + 1
    $nueva.Fecha = (Get-Date).ToString('s')
    # 0.1.35: partida con los ventiladores al máximo un rato: las temperaturas solo pueden subir lo
    # aprendido (nunca bajarlo) y el límite de la gráfica no se sube.
    $ventSes = ($Resumen.PSObject.Properties.Name -contains 'VentMaxSeg' -and [int]$Resumen.VentMaxSeg -gt 0)
    if ($ventSes) { [void]$notas.Add(('Los ventiladores estuvieron al máximo {0} min: esta partida solo puede bajar el límite de la gráfica, nunca subirlo.' -f [math]::Max(1, [int][math]::Round([int]$Resumen.VentMaxSeg / 60)))) }
    $cpuP = if ($null -ne $Resumen.CPU_p95) { [double]$Resumen.CPU_p95 } else { 0 }
    $gpuP = if ($null -ne $Resumen.GPU_p95) { [double]$Resumen.GPU_p95 } else { 0 }
    if ($primera) {
        $nueva.CPU_p95 = $cpuP; $nueva.CPU_seg90 = [int]$Resumen.CPU_seg90; $nueva.GPU_p95 = $gpuP
        [void]$notas.Add(('Prueba inicial guardada: procesador {0} y gráfica {1} en la parte más caliente de la partida.' -f $(if ($cpuP -gt 0) { "$cpuP °C" } else { 'sin dato' }), $(if ($gpuP -gt 0) { "$gpuP °C" } else { 'sin dato' })))
    } else {
        # Media móvil: las condiciones cambian (estación, polvo, aire acondicionado).
        if ($cpuP -gt 0 -and (-not $ventSes -or $cpuP -gt [double]$nueva.CPU_p95)) { $nueva.CPU_p95 = [math]::Round(0.7 * [double]$nueva.CPU_p95 + 0.3 * $cpuP, 1) }
        if ($gpuP -gt 0 -and (-not $ventSes -or $gpuP -gt [double]$nueva.GPU_p95)) { $nueva.GPU_p95 = [math]::Round(0.7 * [double]$nueva.GPU_p95 + 0.3 * $gpuP, 1) }
        $nueva.CPU_seg90 = [int]$Resumen.CPU_seg90
    }
    $umbralCPU = if ($Perfil) { Get-UmbralCalorCPU $Perfil } else { 90 }
    if ($cpuP -ge $umbralCPU -and $Perfil.Tipo -eq 'Laptop') {
        [void]$notas.Add(('El procesador llegó a {0} °C o más (90 % de su máximo): la próxima vez Game Mode Boost apagará el turbo en el nivel Equilibrado.' -f $umbralCPU))
    }

    # Partida sin tope fijo: aprender la velocidad real de la gráfica
    if ($LimiteUsado -and [int]$LimiteUsado.MHz -le 0 -and -not $ventSes) {
        if ($null -ne $Resumen.GPU_MHzCarga -and [int]$Resumen.GPU_MHzCarga -gt 0) {
            $nueva.GPU_MHzMax = [math]::Max([int]$nueva.GPU_MHzMax, [int]$Resumen.GPU_MHzCarga)
            [void]$notas.Add(('Medí la velocidad real de tu gráfica: {0} MHz con carga. Desde la próxima partida la limito a una parte de esa velocidad.' -f $nueva.GPU_MHzMax))
        } else {
            [void]$notas.Add('No pude medir la velocidad de la gráfica (no trabajó a fondo el tiempo suficiente). La mido en la próxima partida.')
        }
    }

    # Autoajuste del límite de la gráfica (solo NVIDIA y solo con permiso)
    if ($LimiteUsado -and [int]$LimiteUsado.MHz -gt 0 -and $AutoajustePermitido) {
        $f = [double]$LimiteUsado.Factor
        $techo = if ($Perfil.Tipo -eq 'Laptop') { 0.92 } else { 0.97 }
        if ($Resumen.Freno -or $gpuP -ge [double]$LimiteUsado.FrenoC) {
            $f = [math]::Max(0.60, $f - 0.03)
            [void]$notas.Add(('La gráfica se calentó; bajo su límite a {0} % de su máximo.' -f [int]($f * 100)))
        } elseif (-not $ventSes -and $gpuP -gt 0 -and $gpuP -le ([double]$LimiteUsado.FrenoC - 8) -and $f -lt $techo) {
            $f = [math]::Min($techo, $f + 0.02)
            [void]$notas.Add(('La gráfica tuvo margen; subo su límite a {0} % de su máximo.' -f [int]($f * 100)))
        } else {
            [void]$notas.Add('El límite de la gráfica quedó bien; no lo cambio.')
        }
        $nueva.FactorGPU = [math]::Round($f, 3)
    } elseif (-not $ventSes -and $LimiteUsado -and [int]$LimiteUsado.MHz -gt 0 -and -not $AutoajustePermitido -and $gpuP -gt 0 -and $gpuP -le ([double]$LimiteUsado.FrenoC - 8)) {
        [void]$notas.Add('La gráfica tuvo margen de temperatura. Si marcas "Permitir autoajuste" en Game Mode Settings, subiré su límite poco a poco.')
    }
    $hist = @(Como-Arreglo $nueva.Historial) + @([pscustomobject]@{ Fecha = $nueva.Fecha; Juego = $Resumen.Juego; Segundos = $Resumen.Segundos; FPS = $Resumen.FPS_media; CPU_p95 = $cpuP; GPU_p95 = $gpuP; Freno = $Resumen.Freno; VentMaxSeg = $(if ($ventSes) { [int]$Resumen.VentMaxSeg } else { 0 }) })
    $nueva.Historial = @($hist | Select-Object -Last 15)
    return [pscustomobject]@{ Calibracion = [pscustomobject]$nueva; Notas = @($notas); Cambio = $true }
}

# Formato 3 (desde 0.1.4): partidas con ventiladores, turbo y límite de la gráfica como los
# deja Modo Juego ahora. En las anteriores el límite de la gráfica podía no mantenerse
# (Afterburner lo borraba al abrirse), así que no sirven de referencia.
$Script:FormatoCalibracion = 3
function Leer-Calibracion {
    $c = Leer-Json (Get-RutaDatos 'calibracion.json')
    if ($c -and [int]$c.Formato -lt $Script:FormatoCalibracion) { return $null }
    return $c
}
function Guardar-Calibracion($C) { Guardar-Json (Get-RutaDatos 'calibracion.json') $C }

function Partida-YaAprendida($Calibracion, [string]$Nombre) {
    return ([bool]$Nombre -and $Calibracion -and $Calibracion.PSObject.Properties.Name -contains 'UltimaPartida' -and [string]$Calibracion.UltimaPartida -eq $Nombre)
}

function Ultima-Partida {
    $f = Get-ChildItem (Get-RutaDatos 'registros') -Filter 'partida-*.csv' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    return $f
}
