# ==========================================================================
#  Pruebas de Modo Juego (versión B) con equipos y partidas simulados.
#  No cambia nada del sistema. Uso:  powershell -File pruebas\Probar.ps1
# ==========================================================================
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
$app = Join-Path $raiz 'app'
$datos = Join-Path ([IO.Path]::GetTempPath()) ('mjb-pruebas-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$env:MODOJUEGOB_DATOS = $datos
foreach ($m in 'Comun', 'Nativo', 'Deteccion', 'Pantallas', 'Plan', 'Acciones', 'Cierre', 'Monitor', 'Analisis', 'Extras', 'Interfaz', 'Telemetria', 'Permisos', 'Accesos', 'Desinstalacion') { . (Join-Path $app "$m.ps1") }

$Script:ok = 0; $Script:mal = 0
function Comprobar([string]$Que, [bool]$Cond, $Detalle = '') {
    if ($Cond) { $Script:ok++ } else { $Script:mal++; Write-Host "  FALLA: $Que $Detalle" -ForegroundColor Red }
}
function Equipo([string]$n) { return (Get-PerfilEquipo -Simulado (Join-Path $PSScriptRoot "equipos\$n.json")) }
function Accion($Plan, $Id) { return @($Plan.Acciones | Where-Object { $_.Id -eq $Id })[0] }

Write-Host '1) Sintaxis y compatibilidad con PowerShell 5.1'
foreach ($f in Get-ChildItem $app -Filter *.ps1) {
    $tok = $null; $err = $null
    [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tok, [ref]$err)
    Comprobar "sintaxis de $($f.Name)" ($err.Count -eq 0) ($err | Select-Object -First 1)
    $t = (Get-Content $f.FullName -Raw) -replace "(?s)@'.*?'@", ''
    Comprobar "$($f.Name) sin operadores de PowerShell 7" (-not ($t -match '\?\?|\?\.\w|\s&&\s|\s\|\|\s|-AsHashtable|ForEach-Object\s+-Parallel'))
    $bytes = [IO.File]::ReadAllBytes($f.FullName)
    $sinArreglo = [regex]::Matches($t, '(?<!@)\((\$\w+(\.\w+)*\s*\|[^()]*(\{[^{}]*\})?[^()]*)\)\.Count')
    Comprobar "$($f.Name) sin .Count sobre una tubería sin @() (falla en 5.1 con un solo objeto)" ($sinArreglo.Count -eq 0) ($sinArreglo | Select-Object -First 1 | ForEach-Object { $_.Value })
    Comprobar "$($f.Name) en UTF-8 con BOM (acentos en 5.1)" ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

Write-Host '2) Análisis de los 9 equipos simulados'
$clases = @{ '01-acer-nitro-v15-rtx4050' = 'entrada'; '02-sobremesa-rx7800xt' = 'alta'; '03-laptop-iris-xe-un-modulo' = 'integrada'; '04-laptop-rtx4070' = 'media'
             '05-sobremesa-gtx1650-8gb' = 'entrada'; '06-sobremesa-rtx3060' = 'media'; '07-laptop-vieja-uhd620-4gb' = 'integrada'; '08-sobremesa-rtx4090' = 'alta'; '09-laptop-solo-pantalla-60a144' = 'entrada' }
foreach ($n in $clases.Keys) {
    $p = Equipo $n
    Comprobar "$n gama" ($p.GPUJuego.Clase -eq $clases[$n]) "($($p.GPUJuego.Clase))"
    foreach ($niv in 1..4) {
        $plan = New-PlanOptimizacion -Perfil $p -Nivel $niv
        $g = Accion $plan 'LimiteGPU'
        if ($g) {
            if ([int]$g.Parametros.MHz -gt 0) {
                Comprobar "$n nivel $niv límite <= 97 % del máximo real" ($g.Parametros.MHz -le [int]($g.Parametros.MaxFabrica * 0.97))
                Comprobar "$n nivel $niv límite nunca por el máximo teórico de nvidia-smi" ($g.Parametros.MaxFabrica -lt [int]$p.GPUJuego.MaxMHz -or [int]$p.GPUJuego.MaxMHz -lt 2500)
                Comprobar "$n nivel $niv freno por debajo del límite" ($g.Parametros.FrenoMHz -lt $g.Parametros.MHz)
            } else {
                Comprobar "$n nivel $niv sin dato del máximo: freno relativo del 10 %" ($g.Parametros.FrenoPct -eq 0.9 -and $g.Parametros.FrenoMHz -eq 0)
            }
            Comprobar "$n nivel $niv límite solo en NVIDIA con nvidia-smi" ($p.GPUJuego.Marca -eq 'NVIDIA' -and $p.Herramientas.NvidiaSmi)
        }
        if ($niv -lt 3) { Comprobar "$n nivel $niv sin límite de gráfica" (-not $g) }
        if (-not $p.Herramientas.RTSS) { Comprobar "$n sin RivaTuner no pone tope de FPS" (-not (Accion $plan 'TopeFPS')) }
        Comprobar "$n nivel $niv siempre deja registro" ([bool](Accion $plan 'Registrador'))
        if ($p.Tipo -eq 'Sobremesa' -and $niv -le 3) { Comprobar "$n sobremesa no apaga el turbo sin prueba" (-not (Accion $plan 'ImpulsoCPU')) }
    }
}
$acer = Equipo '01-acer-nitro-v15-rtx4050'
$planAcer = New-PlanOptimizacion -Perfil $acer
Comprobar 'laptop -> nivel 3 recomendado' ($planAcer.Nivel -eq 3)
$gA = (Accion $planAcer 'LimiteGPU').Parametros
Comprobar 'Acer RTX 4050: límite cerca de los 2000 MHz validados en la versión A' ($gA.MHz -ge 1950 -and $gA.MHz -le 2050) "($($gA.MHz))"
Comprobar 'Acer: freno a 80 °C como en la versión A' ($gA.FrenoC -eq 80)
Comprobar 'Acer: primera vez pide prueba inicial' ($planAcer.PruebaInicial -and @($planAcer.Avisos | Where-Object { $_ -match 'Primera vez' }).Count -eq 1)
$iris = Equipo '03-laptop-iris-xe-un-modulo'
$planIris = New-PlanOptimizacion -Perfil $iris
Comprobar 'Iris Xe en batería: avisa del cargador' (@($planIris.Avisos | Where-Object { $_ -match 'cargador' }).Count -eq 1)
Comprobar 'Iris Xe: sugiere segundo módulo de RAM' (@($planIris.Sugerencias | Where-Object { $_ -match 'doble canal' }).Count -eq 1)
Comprobar 'Iris Xe: avisa que falta Afterburner' (@($planIris.Avisos | Where-Object { $_ -match 'Afterburner' }).Count -eq 1)
Comprobar 'Iris Xe: no pide permiso de administrador' (-not $planIris.RequiereAdmin)
Comprobar 'Acer: laptop híbrida detectada' ($acer.Hibrida)
Comprobar 'RTX 4090: meta limitada a 200 FPS' ((New-PlanOptimizacion -Perfil (Equipo '08-sobremesa-rtx4090')).MetaFPS.Competitivos -eq 200)
Comprobar 'GTX 1650 a 60 Hz: meta no pasa de 60' ((New-PlanOptimizacion -Perfil (Equipo '05-sobremesa-gtx1650-8gb')).MetaFPS.Competitivos -eq 60)
Comprobar 'Escritorio con plan Alto rendimiento lo usa' ((Accion (New-PlanOptimizacion -Perfil (Equipo '05-sobremesa-gtx1650-8gb')) 'Energia').Parametros.Modo -eq 'PlanAltoRendimiento')
Comprobar 'Tipo por chasis: 10 = laptop' ((Get-TipoEquipo -TiposChasis @(10) -HayBateria $false) -eq 'Laptop')
Comprobar 'Tipo por chasis: 3 sin batería = sobremesa' ((Get-TipoEquipo -TiposChasis @(3) -HayBateria $false) -eq 'Sobremesa')
Comprobar 'Radeon 780M es integrada' (Test-GPUIntegrada 'AMD Radeon 780M Graphics' 512)
Comprobar 'RX 7600 no es integrada' (-not (Test-GPUIntegrada 'AMD Radeon RX 7600' 8192))
Comprobar 'Gráfica desconocida de 8 GB = gama media' ((Get-ClaseGPU 'Gráfica Rara X1' 8192 $false) -eq 'media')
Comprobar 'Radeon(TM) 660M (Ryzen 7535HS) es integrada' (Test-GPUIntegrada 'AMD Radeon(TM) 660M' 512)
Comprobar 'Radeon(TM) Graphics es integrada' (Test-GPUIntegrada 'AMD Radeon(TM) Graphics' 0)
Comprobar 'RX 6600M no es integrada' (-not (Test-GPUIntegrada 'AMD Radeon RX 6600M' 8176))
Comprobar 'AMD desconocida con 512 MB es integrada' (Test-GPUIntegrada 'AMD Radeon Algo Nuevo' 512)
Comprobar 'híbrida con un solo objeto por grupo (PowerShell 5.1)' ((Completar-Perfil ([pscustomobject]@{ Tipo = 'Laptop'; GPUs = @([pscustomobject]@{ Nombre = 'AMD Radeon(TM) 660M'; VRAM_MB = 512 }, [pscustomobject]@{ Nombre = 'NVIDIA GeForce RTX 4050 Laptop GPU'; VRAM_MB = 6141; MaxMHz = 3105 }); RAM = [pscustomobject]@{ TotalGB = 15.3; Modulos = 2 }; Pantallas = @(); Discos = @() })).Hibrida)
Comprobar 'RTX 4050 Laptop: boost de fábrica 2370 (no los 3105 de nvidia-smi)' ($acer.GPUJuego.MaxReferencia -eq 2370 -and $acer.GPUJuego.MaxMHz -eq 3105)
Comprobar 'RTX 3070 Ti Laptop no se confunde con la 3070' ((Get-MaxBoostConocido 'NVIDIA GeForce RTX 3070 Ti Laptop GPU' $true) -eq 1485)
Comprobar 'tabla de boost solo para laptops' ((Get-MaxBoostConocido 'NVIDIA GeForce RTX 4090' $false) -eq 0)
$dosPant = [pscustomobject]@{ Pantallas = @([pscustomobject]@{ Hz = 144 }, [pscustomobject]@{ Hz = 120 }) }
Comprobar 'laptop 144 Hz duplicada en TV 120 Hz: manda 120' ((Get-HzPrincipal $dosPant) -eq 120)
Comprobar 'Acer con el televisor: tope de 120 FPS' ((Accion (New-PlanOptimizacion -Perfil $acer) 'TopeFPS').Parametros.FPS -eq 120)
Comprobar 'tope de FPS pide administrador (perfil de RivaTuner en Archivos de programa)' ((Accion (New-PlanOptimizacion -Perfil $acer) 'TopeFPS').Admin)
$r3060 = Equipo '06-sobremesa-rtx3060'
$l3060 = Get-LimiteGPU $r3060 3 $null
Comprobar 'RTX 3060 de escritorio sin dato: no pone tope fijo' ($l3060.MHz -eq 0 -and $l3060.Fuente -eq 'sin dato')
$l3060b = Get-LimiteGPU $r3060 3 ([pscustomobject]@{ Sesiones = 1; GPU_MHzMax = 1950; GPU_p95 = 78 })
Comprobar 'RTX 3060 con velocidad medida: 92 % de lo medido' ($l3060b.MHz -eq (Redondear-MHz (1950 * 0.92)) -and $l3060b.Fuente -eq 'medida') "($($l3060b.MHz))"
Comprobar 'texto del plan sin tope fijo' ((Accion (New-PlanOptimizacion -Perfil $r3060 -Nivel 3) 'LimiteGPU').Texto -match 'un 10 %')
Comprobar 'Claude ya no está protegido: se cierra al activar' (-not (Es-Protegido ([pscustomobject]@{ Id = -5; ProcessName = 'claude'; Path = 'C:\Users\x\AppData\Local\AnthropicClaude\claude.exe' }) @()))

Write-Host '3) La primera prueba cambia el plan (sin asumir aire acondicionado)'
$caliente = [pscustomobject]@{ Sesiones = 1; CPU_p95 = 96; CPU_seg90 = 300; GPU_p95 = 84 }
$fresca   = [pscustomobject]@{ Sesiones = 1; CPU_p95 = 72; CPU_seg90 = 0;   GPU_p95 = 70 }
$pc = New-PlanOptimizacion -Perfil $acer -Calibracion $caliente
Comprobar 'laptop caliente: apaga el turbo' ((Accion $pc 'ImpulsoCPU').Parametros.Modo -eq 0)
Comprobar 'laptop caliente: baja el límite de la gráfica' ((Accion $pc 'LimiteGPU').Parametros.MHz -lt $gA.MHz -and (Accion $pc 'LimiteGPU').Parametros.Factor -eq 0.8)
Comprobar 'laptop caliente: ya no pide prueba inicial' (-not $pc.PruebaInicial)
$pf = New-PlanOptimizacion -Perfil $acer -Calibracion $fresca
Comprobar 'laptop fresca: turbo apagado igual (en laptops calienta y apenas sube los FPS)' ((Accion $pf 'ImpulsoCPU').Parametros.Modo -eq 0)
Comprobar 'laptop fresca: sube un poco el límite' ((Accion $pf 'LimiteGPU').Parametros.MHz -gt $gA.MHz)
Comprobar 'nivel 4: turbo apagado siempre' ((Accion (New-PlanOptimizacion -Perfil $acer -Nivel 4 -Calibracion $fresca) 'ImpulsoCPU').Parametros.Modo -eq 0)
Comprobar 'nivel 4: tope de 60 FPS' ((Accion (New-PlanOptimizacion -Perfil $acer -Nivel 4) 'TopeFPS').Parametros.FPS -eq 60)
$aprendido = [pscustomobject]@{ Sesiones = 4; CPU_p95 = 70; GPU_p95 = 74; FactorGPU = 0.88 }
Comprobar 'factor aprendido se usa en nivel 3' ((Accion (New-PlanOptimizacion -Perfil $acer -Calibracion $aprendido) 'LimiteGPU').Parametros.MHz -eq (Redondear-MHz (2370 * 0.88)))

Write-Host '4) Freno de la gráfica'
$cfg = [pscustomobject]@{ FrenoC = 80; FrenoSeg = 30; FrenoMHz = 1900; FrenoAplicado = $false }
$fr = Nuevo-Freno $cfg; $disp = $false
foreach ($t in (@(81) * 29 + @(79) + @(81) * 29)) { if (Paso-Freno $fr $t) { $disp = $true } }
Comprobar 'freno: 29 s seguidos no frenan' (-not $disp)
$fr = Nuevo-Freno $cfg; $seg = 0
foreach ($t in (@(81) * 15 + @($null) + @(82) * 15 + @(83) * 10)) { $seg++; if (Paso-Freno $fr $t) { break } }
Comprobar 'freno: 30 s seguidos frenan (lectura vacía no corta)' ($fr.Disparado -and $seg -eq 31) "(seg $seg)"
$fr = Nuevo-Freno $cfg
foreach ($t in (@(80) * 100)) { [void](Paso-Freno $fr $t) }
Comprobar 'freno: 80 °C exactos no cuentan' (-not $fr.Disparado)
Comprobar 'freno ya aplicado no se arma' (-not (Nuevo-Freno ([pscustomobject]@{ FrenoC = 80; FrenoSeg = 30; FrenoMHz = 1900; FrenoAplicado = $true })).Activo)
Comprobar 'temperatura imposible (206,9) se descarta' ($null -eq (Limpiar-Temperatura 206.9))
$frR = Nuevo-Freno ([pscustomobject]@{ FrenoC = 80; FrenoSeg = 30; FrenoMHz = 0; FrenoPct = 0.9; FrenoAplicado = $false })
Comprobar 'freno relativo se arma sin MHz fijos' ($frR.Activo)
$disp = $false; foreach ($i in 1..30) { if (Paso-Freno $frR 82 $(if ($i -eq 10) { 2105 } else { 2040 })) { $disp = $true } }
Comprobar 'freno relativo: baja al 90 % de la velocidad más alta de la racha' ($disp -and $frR.MHz -eq 1890) "($($frR.MHz))"
$frR = Nuevo-Freno ([pscustomobject]@{ FrenoC = 80; FrenoSeg = 30; FrenoMHz = 0; FrenoPct = 0.9; FrenoAplicado = $false })
$disp = $false; foreach ($i in 1..40) { if (Paso-Freno $frR 82 $null) { $disp = $true } }
Comprobar 'freno relativo sin velocidad leída no manda un valor inventado' (-not $disp)
Comprobar 'FPS imposibles de Afterburner (3,4e38) se descartan' ($null -eq (Limpiar-FPS 3.40282346638529E+38))
Comprobar 'FPS normales se conservan' ((Limpiar-FPS 75.84) -eq 75.8)
$sens = @(
    [pscustomobject]@{ Nombre = 'GPU1 temperature'; Valor = 61 }, [pscustomobject]@{ Nombre = 'GPU1 usage'; Valor = 3 },
    [pscustomobject]@{ Nombre = 'GPU2 temperature'; Valor = 50.3 }, [pscustomobject]@{ Nombre = 'GPU2 power'; Valor = 11.03 },
    [pscustomobject]@{ Nombre = 'GPU2 core clock'; Valor = 555 }, [pscustomobject]@{ Nombre = 'GPU2 usage'; Valor = 17 },
    [pscustomobject]@{ Nombre = 'CPU temperature'; Valor = 62 }, [pscustomobject]@{ Nombre = 'Framerate'; Valor = 3.40282346638529E+38 })
$eg = Elegir-GPUAfterburner $sens
Comprobar 'Afterburner con dos gráficas: elige la dedicada (GPU2)' ($eg.Indice -eq 2 -and $eg['core clock'] -eq 555)
$eg1 = Elegir-GPUAfterburner @([pscustomobject]@{ Nombre = 'GPU temperature'; Valor = 70 }, [pscustomobject]@{ Nombre = 'Core clock'; Valor = 1800 })
Comprobar 'Afterburner con una gráfica: nombres sin número' ($eg1['temperature'] -eq 70 -and $eg1['core clock'] -eq 1800)
Comprobar 'temperatura normal se conserva' ((Limpiar-Temperatura 65.25) -eq 65.2 -or (Limpiar-Temperatura 65.25) -eq 65.3)

Write-Host '5) Partidas simuladas y aprendizaje'
function Partida([int]$Seg, [double]$Cpu, [double]$Gpu, [double]$Fps, [string]$Freno = '', [switch]$SinTemp) {
    $r = New-Object System.Random 7
    $filas = for ($i = 0; $i -lt $Seg; $i++) {
        [pscustomobject]@{ Hora = ''; Juego = 'PhantomBladeZero'; FPS = [math]::Round($Fps + $r.Next(-6, 7), 1)
            CPU_C = $(if ($SinTemp) { '' } else { [math]::Round($Cpu + $r.Next(-3, 4), 1) }); GPU_C = $(if ($SinTemp) { '' } else { [math]::Round($Gpu + $r.Next(-2, 3), 1) })
            GPU_W = 48; GPU_MHz = 1990; GPU_Uso = 92; RAM_GB = 11; Fuente = 'Afterburner'; Freno = $Freno }
    }
    return @($filas)
}
$conAire = Resumir-Partida (Partida 2520 65 77 75.8)
Comprobar 'resumen: duración sin el primer minuto' ($conAire.Segundos -eq 2460)
Comprobar 'resumen: FPS medio cerca de 75,8' ([math]::Abs($conAire.FPS_media - 75.8) -lt 1.5) "($($conAire.FPS_media))"
$limA = Get-LimiteGPU $acer 3 $null
$a1 = Aprender-DePartida -Resumen $conAire -Calibracion $null -Perfil $acer -AutoajustePermitido $false -LimiteUsado $limA
Comprobar 'primera partida guarda la prueba inicial' ($a1.Cambio -and $a1.Calibracion.Sesiones -eq 1 -and $a1.Calibracion.GPU_p95 -ge 77)
$sinAire = Resumir-Partida (Partida 1800 92 85 72 'si')
$a2 = Aprender-DePartida -Resumen $sinAire -Calibracion $a1.Calibracion -Perfil $acer -AutoajustePermitido $true -LimiteUsado $limA
Comprobar 'sin aire acondicionado y con freno: baja el límite' ([double]$a2.Calibracion.FactorGPU -lt $limA.Factor)
Comprobar 'sin aire: avisa que apagará el turbo' (@($a2.Notas | Where-Object { $_ -match 'turbo' }).Count -eq 1)
Comprobar 'sin aire: el plan siguiente apaga el turbo' ((Accion (New-PlanOptimizacion -Perfil $acer -Calibracion ([pscustomobject]@{ Sesiones = 2; CPU_p95 = 92; CPU_seg90 = 500; GPU_p95 = 85 })) 'ImpulsoCPU').Parametros.Modo -eq 0)
$fresca2 = Resumir-Partida (Partida 900 60 66 101)
$a3 = Aprender-DePartida -Resumen $fresca2 -Calibracion $a1.Calibracion -Perfil $acer -AutoajustePermitido $true -LimiteUsado $limA
Comprobar 'con margen y permiso: sube el límite' ([double]$a3.Calibracion.FactorGPU -gt $limA.Factor)
$a4 = Aprender-DePartida -Resumen $fresca2 -Calibracion $a1.Calibracion -Perfil $acer -AutoajustePermitido $false -LimiteUsado $limA
Comprobar 'sin permiso: no cambia el límite, solo lo sugiere' ($null -eq $a4.Calibracion.FactorGPU -and @($a4.Notas | Where-Object { $_ -match 'Permitir autoajuste' }).Count -eq 1)
$corta = Aprender-DePartida -Resumen (Resumir-Partida (Partida 120 70 70 90)) -Calibracion $null -Perfil $acer -AutoajustePermitido $true -LimiteUsado $limA
Comprobar 'partida de 2 min no se usa' (-not $corta.Cambio)
$nada = Aprender-DePartida -Resumen (Resumir-Partida (Partida 900 0 0 60 -SinTemp)) -Calibracion $null -Perfil $iris -AutoajustePermitido $true -LimiteUsado $null
Comprobar 'sin sensores no se ajusta' (-not $nada.Cambio)
$tope = $a1.Calibracion
for ($i = 0; $i -lt 30; $i++) { $tope = (Aprender-DePartida -Resumen $fresca2 -Calibracion $tope -Perfil $acer -AutoajustePermitido $true -LimiteUsado ([pscustomobject]@{ MHz = 2000; Factor = $(if ($tope.FactorGPU) { $tope.FactorGPU } else { 0.85 }); FrenoC = 80 })).Calibracion }
Comprobar 'autoajuste nunca pasa del 92 % en laptop' ([double]$tope.FactorGPU -le 0.92)
Comprobar 'historial limitado a 15 partidas' (@($tope.Historial).Count -eq 15)
$limSin = Get-LimiteGPU $r3060 3 $null
$medida = Resumir-Partida (Partida 900 65 74 90)
Comprobar 'resumen: velocidad de la gráfica con carga' ($medida.GPU_MHzCarga -eq 1990)
$a5 = Aprender-DePartida -Resumen $medida -Calibracion $null -Perfil $r3060 -AutoajustePermitido $true -LimiteUsado $limSin
Comprobar 'partida sin tope: aprende la velocidad real' ($a5.Calibracion.GPU_MHzMax -eq 1990 -and @($a5.Notas | Where-Object { $_ -match 'Medí la velocidad' }).Count -eq 1)
Comprobar 'partida sin tope: el autoajuste no inventa un factor' ($null -eq $a5.Calibracion.FactorGPU)
Comprobar 'después de medir: el plan pone tope fijo' ((Get-LimiteGPU $r3060 3 $a5.Calibracion).MHz -eq (Redondear-MHz (1990 * 0.92)))

Write-Host '6) Actualizaciones, privacidad y paquete de registro'
Comprobar 'versión 0.1.0 < v0.2.0' ((Comparar-Version '0.1.0' 'v0.2.0') -eq -1)
Comprobar 'versión 1.0.0 = v1.0' ((Comparar-Version '1.0.0' 'v1.0') -eq 0)
Comprobar 'versión 0.10.0 > 0.9.5' ((Comparar-Version '0.10.0' '0.9.5') -eq 1)
Comprobar 'sin repositorio no consulta GitHub' ($null -eq (Buscar-VersionNueva -Forzar))
$env:USERNAME = 'UsuarioPrueba'; $env:COMPUTERNAME = 'LAPTOP-XYZ123'
$limpio = Quitar-DatosPersonales 'C:\Users\UsuarioPrueba\AppData en LAPTOP-XYZ123'
Comprobar 'quita usuario y nombre del equipo' ($limpio -notmatch 'UsuarioPrueba|LAPTOP-XYZ123') $limpio
Escribir-Log 'prueba de registro de UsuarioPrueba en LAPTOP-XYZ123'
$zip = Crear-PaqueteRegistro $acer (Join-Path $datos 'paquete.zip')
Comprobar 'paquete creado' (Test-Path $zip)
$ex = Join-Path $datos 'ex'; Expand-Archive $zip $ex
$todo = (Get-ChildItem $ex -Recurse -File | ForEach-Object { Get-Content $_.FullName -Raw }) -join ' '
Comprobar 'paquete sin datos personales' ($todo -notmatch 'UsuarioPrueba|LAPTOP-XYZ123')
Comprobar 'paquete incluye equipo y versión' ((Test-Path (Join-Path $ex 'equipo.json')) -and (Test-Path (Join-Path $ex 'version.txt')))

Write-Host '7) Fortnite: sugerir, respaldar, aplicar y volver'
$ini = Join-Path $datos 'GameUserSettings.ini'
@('[ScalabilityGroups]', 'sg.ResolutionQuality=100.000000', 'sg.ViewDistanceQuality=3', 'sg.AntiAliasingQuality=3', 'sg.ShadowQuality=3', 'sg.GlobalIlluminationQuality=3',
  'sg.ReflectionQuality=3', 'sg.PostProcessQuality=3', 'sg.TextureQuality=3', 'sg.EffectsQuality=3', 'sg.FoliageQuality=0', 'sg.ShadingQuality=3', '',
  '[/Script/FortniteGame.FortGameUserSettings]', 'FrameRateLimit=0.000000', 'bUseVSync=False') | Set-Content $ini -Encoding UTF8
$sug = Sugerir-Fortnite $acer 3 (Leer-Ini $ini)
Comprobar 'Fortnite: sombras a Medio en gama de entrada' (@($sug | Where-Object { $_.Clave -eq 'sg.ShadowQuality' -and $_.Nuevo -eq 1 }).Count -eq 1)
Comprobar 'Fortnite: nunca sube lo que está más bajo (vegetación)' (@($sug | Where-Object { $_.Clave -eq 'sg.FoliageQuality' }).Count -eq 0)
Comprobar 'Fortnite: límite de FPS a la pantalla más lenta (120, la TV)' (@($sug | Where-Object { $_.Clave -eq 'FrameRateLimit' -and $_.Nuevo -like '120*' }).Count -eq 1)
$resp = Aplicar-AjustesJuego $ini $sug
$despues = Leer-Ini $ini
Comprobar 'Fortnite: respaldo creado antes' ((Get-Content $resp -Raw) -match 'sg.ShadowQuality=3')
Comprobar 'Fortnite: cambio aplicado' ($despues['ScalabilityGroups|sg.ShadowQuality'] -eq '1' -and $despues['ScalabilityGroups|sg.FoliageQuality'] -eq '0')
Comprobar 'Fortnite: el resto del archivo intacto' ($despues['/Script/FortniteGame.FortGameUserSettings|bUseVSync'] -eq 'False')
Comprobar 'Fortnite: gama alta no sugiere bajar nada' (@(Sugerir-Fortnite (Equipo '08-sobremesa-rtx4090') 2 (Leer-Ini $resp)).Count -eq 0)

Write-Host '8) RivaTuner: tope de FPS y vuelta atrás'
$rt = Join-Path $datos 'Global'
@('[OSD]', 'EnableOSD=1', '[Framerate]', 'Limit=0', 'LimitDenominator=1', '[Hooking]', 'EnableHooking=1') | Set-Content $rt
Set-LimiteRTSS $rt 144
Comprobar 'RTSS: tope escrito' ((Get-LimiteRTSS $rt) -eq 144)
Set-LimiteRTSS $rt 0
Comprobar 'RTSS: tope quitado y resto intacto' ((Get-LimiteRTSS $rt) -eq 0 -and (Get-Content $rt -Raw) -match 'EnableHooking=1' -and (Get-Content $rt -Raw) -match 'LimitDenominator=1')
$rt2 = Join-Path $datos 'Global2'; @('[OSD]', 'EnableOSD=1') | Set-Content $rt2
Set-LimiteRTSS $rt2 60
Comprobar 'RTSS: agrega la sección si no existe' ((Get-LimiteRTSS $rt2) -eq 60)

Write-Host '9) Recorrido completo en modo prueba (activar y restaurar)'
# Un diario real (Game Mode Boost activo de verdad) que las pruebas no deben tocar (0.1.10).
$diarioReal = Join-Path $datos 'diario.json'
'{"Version":"real","Inicio":"2026-12-15T19:57:00","Nivel":3,"Cambios":[{"Tipo":"Marca","Hora":"x","Datos":null}]}' | Set-Content $diarioReal -Encoding UTF8
$Script:SoloPrueba = $true
foreach ($n in $clases.Keys) {
    Remove-Item (Join-Path $datos 'diario-prueba.json') -ErrorAction SilentlyContinue
    $salida = & (Join-Path $app 'ModoJuego.ps1') -Prueba -SinVentana -Simulado (Join-Path $PSScriptRoot "equipos\$n.json") 6>&1
    $d = Leer-Diario
    Comprobar "$n activar: diario con cambios" ($d -and @($d.Cambios).Count -ge 3)
    Comprobar "$n activar: pantalla menciona Game Mode Recovery" ((@($salida) -join ' ') -match 'Game Mode Recovery')
    # partida simulada de 10 minutos dentro de la sesión
    Start-Sleep -Milliseconds 1100
    Partida 600 70 74 90 | Export-Csv (Join-Path $datos ('registros\partida-{0}.csv' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))) -NoTypeInformation -Encoding UTF8
    $rest = & (Join-Path $app 'RestaurarPC.ps1') -Prueba -SinVentana -Simulado (Join-Path $PSScriptRoot "equipos\$n.json") 6>&1
    Comprobar "$n restaurar: diario de prueba cerrado" (-not (Test-Path (Join-Path $datos 'diario-prueba.json')))
    Comprobar "$n restaurar: todo deshecho" ((@($rest) -join ' ') -match 'todo quedó como estaba')
    Comprobar "$n restaurar: resume la partida" ((@($rest) -join ' ') -match 'Tu partida de PhantomBladeZero: 9 min')
}
Comprobar 'modo prueba: el diario real de una activación de verdad queda intacto' ((Get-Content $diarioReal -Raw) -match '"Version":"real"' -and (Get-Content $diarioReal -Raw) -match 'Marca')
Remove-Item $diarioReal -ErrorAction SilentlyContinue
 # Orden del diario en la laptop tipo Acer (nivel 3)
Remove-Item (Join-Path $datos 'diario-prueba.json') -ErrorAction SilentlyContinue
[void](& (Join-Path $app 'ModoJuego.ps1') -Prueba -SinVentana -Simulado (Join-Path $PSScriptRoot 'equipos\01-acer-nitro-v15-rtx4050.json') 6>&1)
$tipos = @((Leer-Diario).Cambios | ForEach-Object { $_.Tipo })
Comprobar 'diario Acer: todos los cambios anotados en orden' ((($tipos | Select-Object -Unique) -join ',') -eq 'AppsCerradas,Registro,Animaciones,IconosEscritorio,Pantalla,Servicios,ModoEnergia,SuspensionUSB,VentiladoresAcer,ImpulsoCPU,PerfilEOS,TopeFPS,Monitor,LimiteGPU,Registrador') ($tipos -join ',')
Comprobar 'diario Acer: 9 valores (con Reanudar, 0.1.25) de registro con su valor anterior' (@((Leer-Diario).Cambios | Where-Object { $_.Tipo -eq 'Registro' -and $_.Datos.PSObject.Properties.Name -contains 'Existia' }).Count -eq 9)
[void](& (Join-Path $app 'RestaurarPC.ps1') -Prueba -SinVentana -Simulado (Join-Path $PSScriptRoot 'equipos\01-acer-nitro-v15-rtx4050.json') 6>&1)
$salNada = (@(& (Join-Path $app 'RestaurarPC.ps1') -Prueba -SinVentana 6>&1) -join ' ')
Comprobar 'restaurar sin diario: avisa que no hay nada que recuperar' ($salNada -match 'no está activo' -and $salNada -notmatch 'Deshaciendo')
$salidaAj = & (Join-Path $app 'AjustesTecnicos.ps1') -SoloTexto -Simulado (Join-Path $PSScriptRoot 'equipos\01-acer-nitro-v15-rtx4050.json')
Comprobar 'Ajustes técnicos: texto del equipo' ((@($salidaAj) -join ' ') -match 'RTX 4050 Laptop GPU .*<- para jugar')


Write-Host '10) Salida de video, cierre de apps, monitor y ventiladores (0.1.2)'
$acerP = Equipo '01-acer-nitro-v15-rtx4050'
$pp = Get-PlanPantalla $acerP 'auto'
Comprobar 'laptop duplicada en la TV: juega en la TV (HDMI)' ($pp.Caso -eq 'Externa' -and $pp.Pantalla.Conexion -eq 'HDMI')
Comprobar 'laptop duplicada en la TV: imagen solo en la TV' ($pp.SoloExterna)
Comprobar 'laptop duplicada en la TV: sube la TV a 120 Hz' ($pp.HzObjetivo -eq 120 -and $pp.SubirHz -and $pp.Cambia)
Comprobar 'en Duplicar no adivina la gráfica de cada salida ni sugiere cambiar de salida' (-not $pp.Pantalla.Gpu -and $pp.Pantalla.Duplicada -and @($pp.Sugerencias | Where-Object { $_ -match 'integrada' }).Count -eq 0)
$soloTv = Get-Content (Join-Path $PSScriptRoot 'equipos\01-acer-nitro-v15-rtx4050.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$soloTv.Topologia = 8; $soloTv.Pantallas = @($soloTv.Pantallas | Where-Object { $_.Conexion -eq 'HDMI' })
$tmpTv = Join-Path $datos 'equipo-solo-tv.json'; $soloTv | ConvertTo-Json -Depth 6 | Set-Content $tmpTv -Encoding UTF8
$ptv = Get-PlanPantalla (Get-PerfilEquipo -Simulado $tmpTv)
Comprobar 'solo la TV: sale de la NVIDIA y sube a 120 Hz' ($ptv.Pantalla.Gpu -match 'RTX 4050' -and -not $ptv.Pantalla.EnIntegrada -and $ptv.HzObjetivo -eq 120)
Comprobar 'opción nunca: no cambia las pantallas y manda la más lenta' ((Get-PlanPantalla $acerP 'nunca').SoloExterna -eq $false -and (Get-PlanPantalla $acerP 'nunca').HzObjetivo -eq 120)
$ext = Equipo '01-acer-nitro-v15-rtx4050'; $ext.Topologia = 4
Comprobar 'extendida en auto: no la cambia y lo sugiere' (-not (Get-PlanPantalla $ext 'auto').SoloExterna -and @((Get-PlanPantalla $ext 'auto').Sugerencias).Count -eq 1)
Comprobar 'extendida con siempre: imagen solo en la TV' ((Get-PlanPantalla $ext 'siempre').SoloExterna)
Comprobar 'el plan de la Acer incluye la acción de pantalla' ((Accion (New-PlanOptimizacion -Perfil $acerP) 'Pantalla') -ne $null)
$solo = Equipo '09-laptop-solo-pantalla-60a144'
$ps = Get-PlanPantalla $solo
Comprobar 'laptop sola a 60 Hz: juega en su pantalla y la sube a 144' ($ps.Caso -eq 'Interna' -and $ps.HzObjetivo -eq 144 -and -not $ps.SoloExterna)
Comprobar 'laptop sola: tope de FPS según 144 Hz' ((Accion (New-PlanOptimizacion -Perfil $solo) 'TopeFPS').Parametros.FPS -ge 138)
$mesa = Equipo '06-sobremesa-rtx3060'
$mesa.Topologia = 8
$mesa.Pantallas = @([pscustomobject]@{ Nombre = 'Monitor'; Conexion = 'HDMI'; Interna = $false; Ancho = 1920; Alto = 1080; Hz = 60; HzMax = 165; Principal = $true; Gpu = 'Intel UHD 730'; EnIntegrada = $true })
$pm = Get-PlanPantalla $mesa
Comprobar 'PC de escritorio: juega en su monitor a 165 Hz' ($pm.Caso -eq 'Monitor' -and $pm.HzObjetivo -eq 165)
Comprobar 'PC de escritorio con el monitor en la placa base: avisa' (@($pm.Avisos | Where-Object { $_ -match 'placa base' }).Count -eq 1)
$mesa.Pantallas[0].Gpu = 'NVIDIA GeForce RTX 3060'; $mesa.Pantallas[0].EnIntegrada = $false
Comprobar 'PC de escritorio con el monitor en la tarjeta: sin aviso' (@((Get-PlanPantalla $mesa).Avisos).Count -eq 0)
Comprobar 'equipo sin detalle de pantallas: sin plan de pantalla' ($null -eq (Get-PlanPantalla (Equipo '05-sobremesa-gtx1650-8gb')))
Comprobar 'tipo de conexión HDMI' ((Get-TipoConexion 5) -eq 'HDMI')
Comprobar 'tipo de conexión DisplayPort' ((Get-TipoConexion 10) -eq 'DisplayPort')

Comprobar 'Afterburner: atajo * sin modificadores' ((Get-TeclaMonitorDeCfg @('[Settings]', 'OSDToggleHotkey=0000006A')).Vk -eq 0x6A)
Comprobar 'Afterburner: atajo como lo escribe Afterburner (con h al final)' ((Get-TeclaMonitorDeCfg @('[Settings]', 'Profile1Hotkey = 00000000h', 'OSDToggleHotkey = 0000006Ah', 'OSDOnHotkey = 00000000h')).Vk -eq 0x6A)
Comprobar 'Afterburner: atajo con Ctrl no se pulsa' ($null -eq (Get-TeclaMonitorDeCfg @('OSDToggleHotkey=0002006A')))
Comprobar 'Afterburner: sin atajo' ($null -eq (Get-TeclaMonitorDeCfg @('[Settings]', 'Skin=default')))
Comprobar 'nombre de la tecla F11' ((Get-NombreTecla 0x7A) -eq 'F11')
$osd = Set-ValorEnableOSD @('[OSD]', 'EnableOSD=0', 'Otra=1') 1
Comprobar 'RivaTuner: enciende el monitor sin tocar lo demás' ((Get-ValorEnableOSD $osd.Lineas) -eq 1 -and $osd.Habia -and ($osd.Lineas -join ',') -match 'Otra=1')
Comprobar 'ventiladores: dentro del objetivo no cambia' ((Get-PctVentilador 80 6000 7000) -eq 80)
Comprobar 'ventiladores: nunca pasa del 92 %' ((Get-PctVentilador 90 3000 7000) -eq 92)
Comprobar 'ventiladores: baja si van muy rápido' ((Get-PctVentilador 90 7000 7000) -lt 90)

$procs = @([pscustomobject]@{ ProcessId = 10; ParentProcessId = 1; Name = 'claude.exe' }, [pscustomobject]@{ ProcessId = 20; ParentProcessId = 10; Name = 'cmd.exe' },
           [pscustomobject]@{ ProcessId = 30; ParentProcessId = 20; Name = 'powershell.exe' }, [pscustomobject]@{ ProcessId = 40; ParentProcessId = 10; Name = 'node.exe' })
Comprobar 'cadena propia: Modo Juego y sus padres' ((@(Get-CadenaPropia $procs 30) -join ',') -eq '30,20,10,1')
Comprobar 'consolas de Claude: sin la cadena propia' ((@(Get-Descendientes $procs @(10) @(30, 20) 'claude.exe') -join ',') -eq '40')
Comprobar 'app de la Tienda: familia del paquete' ((Get-FamiliaPaquete 'C:\Program Files\WindowsApps\Claude_1.0.0_x64__pzs8sxrjxfjjc\app\claude.exe') -eq 'Claude_pzs8sxrjxfjjc')
Comprobar 'documento sin guardar (asterisco en el título)' ((Test-SinGuardar '*Sin título - Bloc de notas') -and -not (Test-SinGuardar 'Informe - Word'))
Guardar-Calibracion ([pscustomobject]@{ Sesiones = 1; CPU_p95 = 0; GPU_p95 = 83 })
Comprobar 'calibración de antes de la 0.1.2 se ignora' ($null -eq (Leer-Calibracion))
Guardar-Calibracion ([pscustomobject]@{ Formato = 3; Sesiones = 1; CPU_p95 = 70; GPU_p95 = 78 })
Comprobar 'calibración nueva se usa' ((Leer-Calibracion).GPU_p95 -eq 78)
Remove-Item (Get-RutaDatos 'calibracion.json') -ErrorAction SilentlyContinue
Comprobar 'línea correcta en la ventana' ((Format-Linea 'Hecho' 'ok') -eq '  [OK] Hecho')
Comprobar 'línea con aviso en la ventana' ((Format-Linea 'Ojo' 'aviso') -eq '  [!]  Ojo')

Write-Host '11) Límite de la gráfica, permiso guardado, accesos y ventana fluida (0.1.4)'
$planAcer = New-PlanOptimizacion -Perfil $acer -Nivel 3
$ids = @($planAcer.Acciones | ForEach-Object { $_.Id })
Comprobar 'Afterburner se abre antes de poner el límite de la gráfica' ([array]::IndexOf($ids, 'Monitor') -lt [array]::IndexOf($ids, 'LimiteGPU'))
$gd = Nuevo-Guardian ([pscustomobject]@{ LimiteMHz = 2010 })
$r1 = @(1..5 | ForEach-Object { Paso-Guardian $gd 2000 2010 })
Comprobar 'guardián: dentro del límite no hace nada' (@($r1 | Where-Object { $_ }).Count -eq 0)
$r2 = @(Paso-Guardian $gd 2600 2010; Paso-Guardian $gd 2650 2010; Paso-Guardian $gd 2700 2010)
Comprobar 'guardián: 3 s por encima del límite lo vuelve a poner' ((-not $r2[0]) -and (-not $r2[1]) -and $r2[2] -and $gd.Repuestos -eq 1)
$r3 = @(1..10 | ForEach-Object { Paso-Guardian $gd 2700 2010 })
Comprobar 'guardián: espera 10 s antes de volver a mirar' (@($r3 | Where-Object { $_ }).Count -eq 0)
Comprobar 'guardián: un pico suelto no cuenta' (-not (Paso-Guardian $gd 2700 2010) -and -not (Paso-Guardian $gd 2000 2010) -and -not (Paso-Guardian $gd 2700 2010))
Comprobar 'guardián: margen de 60 MHz' (-not (Paso-Guardian (Nuevo-Guardian ([pscustomobject]@{ LimiteMHz = 2010 })) 2060 2010))
Comprobar 'guardián: sin límite no vigila' (-not (Nuevo-Guardian ([pscustomobject]@{ LimiteMHz = 0 })).Activo)
Comprobar 'guardián: lectura vacía no cuenta' (-not (Paso-Guardian (Nuevo-Guardian ([pscustomobject]@{ LimiteMHz = 2010 })) '' 2010))
$rota = @(Partida 1000 66 81 70.8 | ForEach-Object { $_.GPU_MHz = 2505; $_ })
$aRota = Aprender-DePartida -Resumen (Resumir-Partida $rota) -Calibracion $null -Perfil $acer -AutoajustePermitido $true -LimiteUsado $limA
Comprobar 'partida con el límite roto no se usa para calibrar' ((-not $aRota.Cambio) -and @($aRota.Notas | Where-Object { $_ -match 'por encima de su límite' }).Count -eq 1)
Guardar-Calibracion ([pscustomobject]@{ Formato = 2; Sesiones = 1; CPU_p95 = 69; GPU_p95 = 81.6 })
Comprobar 'calibración de la 0.1.3 (límite roto) se ignora' ($null -eq (Leer-Calibracion))
Remove-Item (Get-RutaDatos 'calibracion.json') -ErrorAction SilentlyContinue
Comprobar 'límite vuelve a 2010 MHz sin calibración' ((Get-LimiteGPU $acer 3 $null).MHz -eq 2010)
$argT = Get-ArgumentosTarea 'C:\Program Files\ModoJuegoB\app\ModoJuego.ps1' 'C:\Users\x\AppData\Local\ModoJuegoB'
Comprobar 'tarea: abre el script instalado con permisos y oculto' ($argT -match '-WindowStyle Hidden' -and $argT -match '-File "C:\\Program Files\\ModoJuegoB\\app\\ModoJuego\.ps1"' -and $argT -match '-Elevado -DesdeTarea')
Comprobar 'tarea: usa la carpeta de datos del usuario' ($argT -match '-Datos "C:\\Users\\x\\AppData\\Local\\ModoJuegoB"')
Comprobar 'tareas: solo Activar y Restaurar' ((@($Script:TareasMJB.Keys | Sort-Object) -join ',') -eq 'Activar,Restaurar')
$h1 = Get-HuellaApp $app
Comprobar 'huella de la app estable' ($h1.Length -eq 64 -and $h1 -eq (Get-HuellaApp $app))
$tmpApp = Join-Path $datos 'copia-app'; Copy-Item $app $tmpApp -Recurse
Add-Content (Join-Path $tmpApp 'version.json') ' '
Comprobar 'huella cambia si cambia un archivo' ((Get-HuellaApp $tmpApp) -ne $h1)
Remove-Item $tmpApp -Recurse -Force
Comprobar 'sin Windows: permiso no guardado' ((Get-EstadoPermiso) -eq 'No')
Guardar-Arranque 'Activar' 4
Comprobar 'arranque: la tarea recibe el nivel' ((Leer-Arranque 'Activar').Nivel -eq 4)
Comprobar 'arranque: se usa una sola vez' ($null -eq (Leer-Arranque 'Activar'))
Guardar-Arranque 'Activar' 4
Comprobar 'arranque: de otra tarea no se usa' ($null -eq (Leer-Arranque 'Restaurar'))
Comprobar 'acceso: reconoce el .bat de esta carpeta' ((Get-AccesoNuestro 'C:\Claude Dev\ModoJuegoB\Modo Juego.bat' 'C:\Claude Dev\ModoJuegoB').Clave -eq 'Activar')
Comprobar 'acceso: mayúsculas no importan' ((Get-AccesoNuestro 'C:\Claude Dev\ModoJuegoB\RESTAURAR PC.BAT' 'C:\Claude Dev\ModoJuegoB\').Clave -eq 'Restaurar')
Comprobar 'acceso: el .bat de la versión A no se toca' ($null -eq (Get-AccesoNuestro 'C:\Claude Dev\ModoJuego\Restaurar PC.bat' 'C:\Claude Dev\ModoJuegoB'))
Comprobar 'acceso: abre PowerShell oculto' ((Get-ArgumentosAcceso 'C:\x\app\ModoJuego.ps1') -eq '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\x\app\ModoJuego.ps1"')
$vSin = New-VentanaProgreso 'Prueba' '' -SinVentana
$Script:pasosVistos = @()
$resT = @(Ejecutar-Trabajo $vSin 'Restaurar-Todo' @{ Prueba = $true } @{ AlTerminarPaso = { param($p) $Script:pasosVistos += $p.Tipo } })
Comprobar 'trabajo sin ventana: corre igual que antes' ($resT.Count -ge 1 -and $resT[0].Tipo -eq 'Nada')
Comprobar 'módulos del trabajo en segundo plano existen' (@($Script:ModulosMJB | Where-Object { -not (Test-Path (Join-Path $app "$_.ps1")) }).Count -eq 0)

Write-Host '12) Lo que pasa de la versión A a la B (0.1.4)'
$eAcer = @($planAcer.Acciones | Where-Object { $_.Id -eq 'Energia' })[0]
$iAcer = @($planAcer.Acciones | Where-Object { $_.Id -eq 'ImpulsoCPU' })[0]
Comprobar 'turbo apagado: modo Equilibrado, no Mejor rendimiento' ($eAcer.Parametros.Modo -eq 'Equilibrado')
Comprobar 'turbo apagado: tope del 99 % en el texto' ($iAcer.Parametros.Modo -eq 0 -and $iAcer.Texto -match '99 %')
$rtx4090 = Leer-Json (Join-Path $PSScriptRoot 'equipos\08-sobremesa-rtx4090.json')
$e4090 = @((New-PlanOptimizacion -Perfil $rtx4090 -Nivel 3).Acciones | Where-Object { $_.Id -eq 'Energia' })[0]
Comprobar 'sobremesa sin turbo apagado: no usa Equilibrado' ($e4090 -and $e4090.Parametros.Modo -ne 'Equilibrado')
[void](& (Join-Path $app 'ModoJuego.ps1') -Prueba -SinVentana -Simulado (Join-Path $PSScriptRoot 'equipos\01-acer-nitro-v15-rtx4050.json') 6>&1)
$imp = @((Leer-Diario).Cambios | Where-Object { $_.Tipo -eq 'ImpulsoCPU' })[0]
Comprobar 'turbo: anota el tope anterior del procesador para devolverlo' ($imp -and $null -ne $imp.Datos.AntesMax)
Comprobar 'servicios y USB quedan anotados' (@((Leer-Diario).Cambios | Where-Object { $_.Tipo -in 'Servicios', 'SuspensionUSB', 'Animaciones' }).Count -eq 3)
$restAcer = @(Restaurar-Todo -Prueba)
Comprobar 'restaurar: deshace animaciones, USB y servicios' (@($restAcer | Where-Object { $_.Tipo -in 'Servicios', 'SuspensionUSB', 'Animaciones' -and $_.Ok }).Count -eq 3)
$plan1 = New-PlanOptimizacion -Perfil $acer -Nivel 1
Comprobar 'nivel 1: sin cambios visuales ni servicios' (-not (Accion $plan1 'Visual') -and -not (Accion $plan1 'Servicios'))
Comprobar 'nivel 1: registrador sin vigilante' (-not (Accion $plan1 'Registrador').Parametros.Vigilar)
Comprobar 'nivel 3 Acer: vigilante con gráfica dedicada' ((Accion $planAcer 'Registrador').Parametros.Vigilar -and (Accion $planAcer 'Registrador').Parametros.Hibrida)
$pIris3 = New-PlanOptimizacion -Perfil $iris -Nivel 3
Comprobar 'pausar servicios no obliga a pedir administrador' ((Accion $pIris3 'Servicios') -and -not $pIris3.RequiereAdmin)
Comprobar 'tienda: juego de Steam cierra Epic' ((Get-TiendaSobrante 'C:\Steam\steamapps\common\PBZ\pbz.exe' @()) -eq 'EpicGamesLauncher')
Comprobar 'tienda: juego de Epic cierra Steam' ((Get-TiendaSobrante 'D:\Epic Games\Fortnite\FortniteClient.exe' @()) -eq 'steam')
Comprobar 'tienda: no cierra la de otro juego abierto' ($null -eq (Get-TiendaSobrante 'C:\Steam\steamapps\common\PBZ\pbz.exe' @('D:\Epic Games\Fortnite\FortniteClient.exe')))
Comprobar 'tienda: juego de otro sitio no cierra nada' ($null -eq (Get-TiendaSobrante 'C:\Juegos\x.exe' @()))
$vg = Nuevo-Vigilante
$disp = @(1..8 | ForEach-Object { Paso-Vigilante $vg 'C:\j.exe' })
Comprobar 'vigilante: actúa una vez a los 5 s de juego' (@($disp | Where-Object { $_ }).Count -eq 1 -and $disp[4])
[void](Paso-Vigilante $vg '')
$disp2 = @(1..6 | ForEach-Object { Paso-Vigilante $vg 'C:\j.exe' })
Comprobar 'vigilante: el mismo juego no se toca dos veces' (@($disp2 | Where-Object { $_ }).Count -eq 0)
$disp3 = @(1..4 | ForEach-Object { Paso-Vigilante $vg 'C:\launcher.exe' }) + @(Paso-Vigilante $vg '')
Comprobar 'vigilante: un programa de pocos segundos no cuenta' (@($disp3 | Where-Object { $_ }).Count -eq 0)
Comprobar '1 % bajos: promedio del peor 1 %' ((Media-PeorPorCiento ([double[]]((1..200) | ForEach-Object { $_ })) 1) -eq 1.5)
$filasMin = @(1..300 | ForEach-Object { [pscustomobject]@{ Juego = 'x'; FPS = $(if ($_ -le 60) { 5 } else { 80 }); CPU_C = 70; GPU_C = 70; GPU_W = 80; GPU_MHz = 1900; GPU_Uso = 95; Freno = ''; CPU_Uso = 40; VRAM_MB = 5000 } })
$rMin = Resumir-Partida $filasMin
Comprobar 'resumen: el primer minuto de cargas no cuenta' ($rMin.Segundos -eq 240 -and $rMin.FPS_1bajo -eq 80)
Comprobar 'resumen: uso del procesador y memoria de la gráfica' ($rMin.CPU_uso_media -eq 40 -and $rMin.VRAM_max -eq 5000)
Comprobar 'temperaturas imposibles (más de 110 °C) se descartan' ($null -eq (Limpiar-Temperatura 111) -and (Limpiar-Temperatura 95) -eq 95)
$gAB = Elegir-GPUAfterburner @([pscustomobject]@{ Nombre = 'GPU2 temperature'; Valor = 70 }, [pscustomobject]@{ Nombre = 'GPU2 memory usage'; Valor = 4321 })
Comprobar 'Afterburner: lee la memoria usada de la gráfica' ($gAB['memory usage'] -eq 4321)
Comprobar 'restaurar del juego sin cambios: nada que hacer' ((Restaurar-CambiosJuego) -eq '')
Comprobar 'recorte de memoria con su propio nombre (ya no choca con Telemetria)' ((Get-Command Cargar-Recorte -ErrorAction SilentlyContinue) -and ((Get-Command Cargar-Memoria).ScriptBlock.File -match 'Telemetria'))

Write-Host '13) Sin ventana al abrir y logros de Epic (0.1.5)'
$cmdC = Get-ComandoOculto '-NoProfile -File "C:\x\app\ModoJuego.ps1"' 'C:\Windows\System32\conhost.exe'
Comprobar 'lanzador oculto: conhost --headless con PowerShell' ($cmdC.Programa -match 'conhost\.exe$' -and $cmdC.Argumentos -match '^--headless "?[^ ]*powershell\.exe"? -NoProfile -File')
$cmdP = Get-ComandoOculto '-NoProfile' $null
Comprobar 'lanzador oculto: sin conhost, PowerShell directo' ($cmdP.Programa -match 'powershell\.exe$' -and $cmdP.Argumentos -eq '-NoProfile')
Comprobar 'acceso antiguo con PowerShell directo se reconoce' ((Get-AccesoAntiguo 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Claude Dev\ModoJuegoB\app\ModoJuego.ps1"' 'C:\Claude Dev\ModoJuegoB').Clave -eq 'Activar')
Comprobar 'acceso de la versión A no se toca' ($null -eq (Get-AccesoAntiguo 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' '-File "C:\Claude Dev\ModoJuego\ModoJuego.ps1"' 'C:\Claude Dev\ModoJuegoB'))
Comprobar 'acceso ya con conhost no se rehace' ($null -eq (Get-AccesoAntiguo 'C:\Windows\System32\conhost.exe' '--headless powershell.exe -File "C:\Claude Dev\ModoJuegoB\app\ModoJuego.ps1"' 'C:\Claude Dev\ModoJuegoB'))
$pEOS = Accion $planAcer 'PerfilEOS'
Comprobar 'Epic: perfil de RivaTuner antes del tope de FPS' ($pEOS -and [array]::IndexOf($ids, 'PerfilEOS') -lt [array]::IndexOf($ids, 'TopeFPS') -and $pEOS.Opcional)
$planIds = @((New-PlanOptimizacion -Perfil $acer -Nivel 3).Acciones | ForEach-Object { $_.Id })
Comprobar 'Epic: perfil antes del tope en el plan nuevo' ([array]::IndexOf($planIds, 'PerfilEOS') -lt [array]::IndexOf($planIds, 'TopeFPS') -and [array]::IndexOf($planIds, 'PerfilEOS') -ge 0)
Comprobar 'Epic: con tope de FPS no reinicia RivaTuner dos veces' (-not (Accion (New-PlanOptimizacion -Perfil $acer -Nivel 3) 'PerfilEOS').Parametros.Reiniciar)
Comprobar 'Epic: sin RivaTuner no hay perfil' (-not (Accion (New-PlanOptimizacion -Perfil $iris -Nivel 3) 'PerfilEOS'))
Comprobar 'perfil nuevo: solo apaga la detección' ((Get-TextoPerfilSinGancho '') -eq "[Hooking]`r`nEnableHooking=0`r`n")
$conOtro = Get-TextoPerfilSinGancho "[Hooking]`r`nEnableHooking=2`r`n[OSD]`r`nEnableOSD=1"
Comprobar 'perfil existente: cambia solo EnableHooking' ($conOtro -match 'EnableHooking=0' -and $conOtro -notmatch 'EnableHooking=2' -and $conOtro -match 'EnableOSD=1')
$sinSec = Get-TextoPerfilSinGancho "[OSD]`r`nEnableOSD=1"
Comprobar 'perfil existente sin sección Hooking: la agrega' ($sinSec -match '\[Hooking\]\r\nEnableHooking=0' -and $sinSec -match 'EnableOSD=1')

Write-Host '14) Tecla del monitor, RivaTuner antes de Afterburner e iconos del escritorio (0.1.6)'
$ids6 = @((New-PlanOptimizacion -Perfil $acer -Nivel 3).Acciones | ForEach-Object { $_.Id })
Comprobar 'RivaTuner listo antes de abrir Afterburner (tope y perfil de Epic antes del monitor)' ([array]::IndexOf($ids6, 'TopeFPS') -lt [array]::IndexOf($ids6, 'Monitor') -and [array]::IndexOf($ids6, 'PerfilEOS') -lt [array]::IndexOf($ids6, 'Monitor'))
Comprobar 'Afterburner sigue antes del límite de la gráfica' ([array]::IndexOf($ids6, 'Monitor') -lt [array]::IndexOf($ids6, 'LimiteGPU'))
Comprobar 'tecla: Insert por su nombre' ((Get-VkDeTecla 'Insert') -eq 0x2D)
Comprobar 'tecla: * de configuraciones antiguas' ((Get-VkDeTecla '*') -eq 0x6A)
Comprobar 'tecla: vacía = la de Afterburner' ((Get-VkDeTecla '') -eq 0)
Comprobar 'tecla: todas las ofrecidas tienen nombre y vuelven a su código' (@($Script:TeclasMonitor | Where-Object { (Get-VkDeTecla (Get-NombreTecla $_)) -ne $_ }).Count -eq 0)
$cfgT = Set-TeclaEnCfg @('[Settings]', 'OSDToggleHotkey=0000006Ah', 'OSDOnHotkey=00000000h') 0x2D
Comprobar 'cfg de Afterburner: cambia solo la tecla de mostrar/ocultar (Insert como la guarda Afterburner)' ($cfgT.Habia -and $cfgT.Antes -eq '0000006A' -and $cfgT.Lineas[1] -eq 'OSDToggleHotkey=0008002Dh' -and $cfgT.Lineas[2] -eq 'OSDOnHotkey=00000000h')
Comprobar 'cfg de Afterburner: * sin marca de extendida' ((Set-TeclaEnCfg @('OSDToggleHotkey=00000000h') 0x6A).Lineas[0] -eq 'OSDToggleHotkey=0000006Ah')
Comprobar 'cfg de Afterburner: al restaurar devuelve el valor tal cual' ((Set-TeclaEnCfg @('OSDToggleHotkey=0008002Dh') 0x2D -Crudo).Lineas[0] -eq 'OSDToggleHotkey=0000002Dh')
$tIns = Get-TeclaMonitorDeCfg @('OSDToggleHotkey=0008002Dh')
Comprobar 'Afterburner: Insert guardado desde su ventana (0008002D) se lee como Insert extendido' ($tIns.Vk -eq 0x2D -and $tIns.Ext -and $tIns.Nombre -eq 'Insert')
$tNum = Get-TeclaMonitorDeCfg @('OSDToggleHotkey=0000002Dh')
Comprobar 'Afterburner: 0000002D es el Ins del teclado numérico' ($tNum.Vk -eq 0x2D -and -not $tNum.Ext -and $tNum.Nombre -match 'numérico')
Comprobar 'Afterburner: atajo con Mayús y extendida no se pulsa' ($null -eq (Get-TeclaMonitorDeCfg @('OSDToggleHotkey=0009002Dh')))
$rep = Get-AtajosRepetidos @('OSDToggleHotkey=0008002Dh', 'OSDServerBlockHotkey=0008002Dh', 'OSDOnHotkey=00000000h') ([uint32]0x0008002D)
Comprobar 'Afterburner: avisa si Insert también está en otro atajo' ($rep.Count -eq 1 -and $rep[0] -eq 'OSDServerBlockHotkey')
Comprobar 'Afterburner: valor de Insert = 0008002D' ((Get-ValorAtajoAfterburner 0x2D) -eq [uint32]0x0008002D)
Comprobar 'cfg sin la línea: no inventa nada' (-not (Set-TeclaEnCfg @('[Settings]') 0x2D).Habia)
Comprobar 'Insert se pulsa como tecla extendida (no como el 0 del teclado numérico)' ((Es-TeclaExtendida 0x2D) -and -not (Es-TeclaExtendida 0x6A))
$cfgElegida = [pscustomobject]@{ PantallaExterna = 'auto'; CerrarClaude = $true; Ventiladores = $true; TeclaMonitor = 'Insert' }
Comprobar 'plan: la tecla elegida aparece en el paso del monitor' ((Accion (New-PlanOptimizacion -Perfil $acer -Nivel 3 -Config $cfgElegida) 'Monitor').Texto -match 'tecla Insert')
Comprobar 'iconos: se guardan antes de pasar a solo TV' ([array]::IndexOf($ids6, 'IconosEscritorio') -ge 0 -and [array]::IndexOf($ids6, 'IconosEscritorio') -lt [array]::IndexOf($ids6, 'Pantalla'))
$cfgNunca = [pscustomobject]@{ PantallaExterna = 'nunca'; CerrarClaude = $true; Ventiladores = $true; TeclaMonitor = '' }
Comprobar 'iconos: si no cambian las pantallas no hace falta' (-not (Accion (New-PlanOptimizacion -Perfil $acer -Nivel 3 -Config $cfgNunca) 'IconosEscritorio'))
$guard = @([pscustomobject]@{ Nombre = 'Fortnite'; X = 10; Y = 20 }, [pscustomobject]@{ Nombre = 'Nota'; X = 10; Y = 120 }, [pscustomobject]@{ Nombre = 'Nota'; X = 10; Y = 220 }, [pscustomobject]@{ Nombre = 'Borrado'; X = 5; Y = 5 })
$act = @([pscustomobject]@{ Nombre = 'Nota'; Indice = 0; X = 300; Y = 20 }, [pscustomobject]@{ Nombre = 'Fortnite'; Indice = 1; X = 10; Y = 20 }, [pscustomobject]@{ Nombre = 'Nota'; Indice = 2; X = 300; Y = 120 }, [pscustomobject]@{ Nombre = 'Nuevo'; Indice = 3; X = 1; Y = 1 })
$movs = @(Get-MovimientosIconos $guard $act)
Comprobar 'iconos: mueve solo los que cambiaron, en orden si el nombre se repite' ($movs.Count -eq 2 -and $movs[0].Indice -eq 0 -and $movs[0].Y -eq 120 -and $movs[1].Indice -eq 2 -and $movs[1].Y -eq 220)
Comprobar 'iconos: sin datos guardados no mueve nada' (@(Get-MovimientosIconos @() $act).Count -eq 0)

Write-Host '15) Nombre público Game Mode Boost (0.1.7)'
Comprobar 'nombre de la app: Game Mode Boost' ((Get-NombreApp) -eq 'Game Mode Boost')
Comprobar 'acceso: reconoce el .bat nuevo' ((Get-AccesoNuestro 'C:\Claude Dev\ModoJuegoB\Game Mode Boost.bat' 'C:\Claude Dev\ModoJuegoB').Clave -eq 'Activar')
Comprobar 'accesos: los tres llevan el nombre nuevo' ((@($Script:AccesosMJB | ForEach-Object { $_.Nombre }) -join ',') -eq 'Game Mode Boost,Game Mode Recovery,Game Mode Settings')
Comprobar 'accesos: recuerdan su nombre anterior para renombrarse' (@($Script:AccesosMJB | Where-Object { $_.Antes -like '* B' }).Count -eq 3)
Comprobar 'los tres .bat existen con el nombre nuevo' (@($Script:AccesosMJB | Where-Object { Test-Path (Join-Path (Split-Path $PSScriptRoot -Parent) $_.Bat) }).Count -eq 3)
Comprobar 'acceso: reconoce los .bat de la 0.1.6' ((Get-AccesoNuestro 'C:\Claude Dev\ModoJuegoB\Ajustes tecnicos.bat' 'C:\Claude Dev\ModoJuegoB').Clave -eq 'Ajustes')


Write-Host '16) Epic en paz y RivaTuner fuera de sus juegos (0.1.8)'
Comprobar 'EpicWebHelper ya no baja de prioridad' ($Script:PrioridadBaja -notcontains 'EpicWebHelper')
Comprobar 'la superposición de Epic nunca se cierra' ($Script:NoCerrar -contains 'EOSOverlayRenderer-Win64-Shipping' -and $Script:NoCerrar -contains 'EpicWebHelper')
Comprobar 'juego de Epic: el ejecutable -Shipping cuenta' (Es-ExeDeJuegoEpic 'FortniteClient-Win64-Shipping.exe')
Comprobar 'juego de Epic: deja fuera lanzador, errores e instaladores' (-not (Es-ExeDeJuegoEpic 'FortniteLauncher.exe') -and -not (Es-ExeDeJuegoEpic 'CrashReportClient.exe') -and -not (Es-ExeDeJuegoEpic 'UE4PrereqSetup_x64.exe') -and -not (Es-ExeDeJuegoEpic 'EOSOverlayRenderer-Win64-Shipping.exe') -and -not (Es-ExeDeJuegoEpic 'leeme.txt'))
$manis = @([pscustomobject]@{ InstallLocation = 'C:\Juegos\Fortnite'; LaunchExecutable = 'FortniteGame/Binaries/Win64/FortniteLauncher.exe'; ExtraExes = @('FortniteClient-Win64-Shipping.exe') },
           [pscustomobject]@{ InstallLocation = 'C:\Juegos\Otro'; LaunchExecutable = 'Otro.exe'; ExtraExes = @() },
           [pscustomobject]@{ InstallLocation = 'C:\Juegos\Otro2'; LaunchExecutable = 'Otro.exe'; ExtraExes = @() })
$exes = @(Get-ExesJuegosEpic $manis)
Comprobar 'manifiestos de Epic: juegos sin repetir y sin el lanzador' (($exes -join ',') -eq 'FortniteClient-Win64-Shipping.exe,Otro.exe') ($exes -join ',')
Comprobar 'opción apagada: el plan solo cuida la superposición' (-not (Accion (New-PlanOptimizacion -Perfil $acer -Nivel 3) 'PerfilEOS').Parametros.FueraEpic)
$cfgEpic = [pscustomobject]@{ PantallaExterna = 'auto'; CerrarClaude = $true; Ventiladores = $true; TeclaMonitor = ''; RTSSFueraEpic = $true }
$aEpic = Accion (New-PlanOptimizacion -Perfil $acer -Nivel 3 -Config $cfgEpic) 'PerfilEOS'
Comprobar 'opción encendida: el plan lo dice y avisa que no hay monitor' ($aEpic.Parametros.FueraEpic -and $aEpic.Texto -match 'juegos de Epic' -and $aEpic.Texto -match 'monitor')
Comprobar 'opción encendida: se anota cada perfil para que Recovery lo deshaga' (@(Get-ProgramasSinRTSS $aEpic -Prueba).Count -eq 2)
Comprobar 'opción apagada por defecto en la configuración' ((Leer-Config).RTSSFueraEpic -eq $false)


Write-Host '17) Juegos de Epic sin manifiestos (0.1.9)'
$pfAntes = $env:ProgramFiles
$pfPrueba = Join-Path ([IO.Path]::GetTempPath()) ('mjb-pf-' + [guid]::NewGuid().ToString('N'))
$win64 = Join-Path $pfPrueba (Join-Path 'Epic Games' (Join-Path 'PBZ' (Join-Path 'ProjectPBZ' (Join-Path 'Binaries' 'Win64'))))
New-Item -ItemType Directory -Force $win64 | Out-Null
New-Item -ItemType Directory -Force (Join-Path $pfPrueba (Join-Path 'Epic Games' (Join-Path 'PBZ' '.egstore'))) | Out-Null
New-Item -ItemType Directory -Force (Join-Path $pfPrueba (Join-Path 'Epic Games' 'Launcher')) | Out-Null
Set-Content (Join-Path $win64 'ProjectPBZ-Win64-Shipping.exe') 'x'
Set-Content (Join-Path $win64 'CrashReportClient.exe') 'x'
$env:ProgramFiles = $pfPrueba
try { $exesCarpeta = @(Get-ExesJuegosEpic @(Get-ManifiestosEpic)) } finally { $env:ProgramFiles = $pfAntes; Remove-Item $pfPrueba -Recurse -Force -ErrorAction SilentlyContinue }
Comprobar 'sin manifiestos: encuentra el juego por su carpeta de Epic Games' ($exesCarpeta -contains 'ProjectPBZ-Win64-Shipping.exe' -and $exesCarpeta -notcontains 'CrashReportClient.exe') ($exesCarpeta -join ',')

Write-Host '18) Afterburner fuera de la tarea programada (0.1.10)'
$codMonitor = Get-Content (Join-Path $app 'Monitor.ps1') -Raw
$codAcciones = Get-Content (Join-Path $app 'Acciones.ps1') -Raw
Comprobar 'Afterburner se abre por WMI, como la versión A' ($codMonitor -match 'Abrir-Desligado \$ab' -and $codMonitor -match 'Win32_Process')
Comprobar 'RivaTuner también se reinicia fuera de la tarea' ($codAcciones -match 'Abrir-Desligado \$Perfil\.Herramientas\.RTSS')
Comprobar 'si WMI falla, se abre de la forma normal' ($codMonitor -match 'Start-Process -FilePath \$Programa')

Write-Host '19) Pantalla de juegos de Unreal según Boost (0.1.11)'
$laAntes = $env:LOCALAPPDATA; $pfAntes2 = $env:ProgramFiles
$tmpUE = Join-Path ([IO.Path]::GetTempPath()) ('mjb-ue-' + [guid]::NewGuid().ToString('N'))
$env:LOCALAPPDATA = Join-Path $tmpUE 'local'; $env:ProgramFiles = Join-Path $tmpUE 'pf'
try {
    $w64 = Join-Path $env:ProgramFiles (Join-Path 'Epic Games' (Join-Path 'PBZ' (Join-Path 'ProjectPBZ' (Join-Path 'Binaries' 'Win64'))))
    New-Item -ItemType Directory -Force $w64 | Out-Null
    New-Item -ItemType Directory -Force (Join-Path $env:ProgramFiles (Join-Path 'Epic Games' (Join-Path 'PBZ' '.egstore'))) | Out-Null
    Set-Content (Join-Path $w64 'ProjectPBZ-Win64-Shipping.exe') 'x'
    $iniDir = Join-Path $env:LOCALAPPDATA (Join-Path 'ProjectPBZ' (Join-Path 'Saved' (Join-Path 'Config' 'Windows')))
    New-Item -ItemType Directory -Force $iniDir | Out-Null
    $ini = Join-Path $iniDir 'GameUserSettings.ini'
    $orig = "[/Script/Engine.GameUserSettings]`r`nResolutionSizeX=2560`r`nResolutionSizeY=1440`r`nLastUserConfirmedResolutionSizeX=2560`r`nLastUserConfirmedResolutionSizeY=1440`r`nFullscreenMode=0`r`nLastConfirmedFullscreenMode=0`r`nPreferredFullscreenMode=0`r`nFrameRateLimit=0.000000`r`n`r`n[ScalabilityGroups]`r`nsg.ShadowQuality=3"
    [IO.File]::WriteAllText($ini, $orig, (New-Object Text.UnicodeEncoding($false, $true)))
    $ju = @(Get-JuegosUnreal)
    Comprobar 'encuentra PBZ y su archivo de ajustes' ($ju.Count -eq 1 -and $ju[0].Proceso -eq 'ProjectPBZ-Win64-Shipping' -and $ju[0].Archivo -eq $ini) (($ju | ForEach-Object { $_.Archivo }) -join ',')
    [void](Poner-SinBordes $ini 'ProjectPBZ-Win64-Shipping')
    $v1 = Get-ValoresPantallaUE (Leer-TextoIni $ini).Lineas
    Comprobar 'sin Boost: ventana sin bordes, resolución sin tocar' ($v1.FullscreenMode -eq '1' -and $v1.PreferredFullscreenMode -eq '1' -and $v1.ResolutionSizeX -eq '2560')
    $b = [IO.File]::ReadAllBytes($ini)
    Comprobar 'conserva la codificación UTF-16 del juego' ($b[0] -eq 0xFF -and $b[1] -eq 0xFE)
    Comprobar 'no toca otras claves' ((Leer-TextoIni $ini).Lineas -contains 'sg.ShadowQuality=3' -and (Leer-TextoIni $ini).Lineas -contains 'FrameRateLimit=0.000000')
    $cfgPJ = [pscustomobject]@{ PantallaExterna = 'auto'; CerrarClaude = $true; Ventiladores = $true; TeclaMonitor = ''; RTSSFueraEpic = $false
        PantallaJuegos = @([pscustomobject]@{ Nombre = 'PBZ'; Proceso = 'ProjectPBZ-Win64-Shipping'; Archivo = $ini; X = 2560; Y = 1440 }) }
    $aPJ = Accion (New-PlanOptimizacion -Perfil $acer -Nivel 3 -Config $cfgPJ) 'PantallaJuego'
    Comprobar 'el plan lo incluye cuando hay un juego elegido' ($aPJ -and $aPJ.Texto -match 'PBZ a 2560x1440')
    Comprobar 'sin juegos elegidos no hay paso' (-not (Accion (New-PlanOptimizacion -Perfil $acer -Nivel 3) 'PantallaJuego'))
    $dPJ = [pscustomobject]@{ Version = 'x'; Cambios = @() }
    $rPJ = Aplicar-PantallaJuego -Accion $aPJ -Diario $dPJ -Perfil $acer
    $v2 = Get-ValoresPantallaUE (Leer-TextoIni $ini).Lineas
    Comprobar 'con Boost: pantalla completa a 2560x1440' ($rPJ.Ok -and $v2.FullscreenMode -eq '0' -and $v2.LastConfirmedFullscreenMode -eq '0' -and $v2.ResolutionSizeY -eq '1440')
    Comprobar 'anota en el diario lo que había' (@($dPJ.Cambios).Count -eq 1 -and $dPJ.Cambios[0].Tipo -eq 'PantallaJuego' -and $dPJ.Cambios[0].Datos.Antes.FullscreenMode -eq '1')
    $okR = Restaurar-PantallaJuego $dPJ.Cambios[0].Datos
    $v3 = Get-ValoresPantallaUE (Leer-TextoIni $ini).Lineas
    Comprobar 'Recovery la devuelve a ventana sin bordes' ($okR -and $v3.FullscreenMode -eq '1' -and $v3.PreferredFullscreenMode -eq '1')
    Comprobar 'opción vacía por defecto en la configuración' (@(Como-Arreglo (Leer-Config).PantallaJuegos).Count -eq 0)
} finally { $env:LOCALAPPDATA = $laAntes; $env:ProgramFiles = $pfAntes2; Remove-Item $tmpUE -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host '20) Juegos instalados después y otras rutas de ajustes (0.1.13)'
$laAntes3 = $env:LOCALAPPDATA; $pfAntes3 = $env:ProgramFiles; $upAntes3 = $env:USERPROFILE
$tmpJ = Join-Path ([IO.Path]::GetTempPath()) ('mjb-ju-' + [guid]::NewGuid().ToString('N'))
$env:LOCALAPPDATA = Join-Path $tmpJ 'local'; $env:ProgramFiles = Join-Path $tmpJ 'pf'; $env:USERPROFILE = Join-Path $tmpJ 'user'
try {
    New-Item -ItemType Directory -Force $env:LOCALAPPDATA | Out-Null
    function Nuevo-JuegoUE([string]$Raiz, [string]$Carpeta, [string]$Proy, [switch]$Egstore) {
        $w = Join-Path $Raiz (Join-Path $Carpeta (Join-Path $Proy (Join-Path 'Binaries' 'Win64')))
        New-Item -ItemType Directory -Force $w | Out-Null
        Set-Content (Join-Path $w "$Proy-Win64-Shipping.exe") 'x'
        if ($Egstore) { New-Item -ItemType Directory -Force (Join-Path $Raiz (Join-Path $Carpeta '.egstore')) | Out-Null }
    }
    function Nuevo-IniUE([string]$Base, [string]$Plataforma) {
        $d = Join-Path $Base (Join-Path 'Saved' (Join-Path 'Config' $Plataforma)); New-Item -ItemType Directory -Force $d | Out-Null
        $f = Join-Path $d 'GameUserSettings.ini'; Set-Content $f "[/Script/Engine.GameUserSettings]`r`nFullscreenMode=0"; return $f
    }
    $epic = Join-Path $env:ProgramFiles 'Epic Games'
    Nuevo-JuegoUE $epic 'PBZ' 'ProjectPBZ' -Egstore
    $j0 = @(Get-JuegosUnreal)
    Comprobar 'un juego sin ajustes guardados aparece igual, sin archivo' ($j0.Count -eq 1 -and $j0[0].Nombre -eq 'PBZ' -and -not $j0[0].Archivo) (($j0 | ForEach-Object { "$($_.Nombre)=$($_.Archivo)" }) -join ';')
    $iniPbz = Nuevo-IniUE (Join-Path $env:LOCALAPPDATA 'PhantomBladeZero') 'Windows'
    $j1 = @(Get-JuegosUnreal)
    Comprobar 'no adivina un ajuste de otra carpeta sin relación' ($j1.Count -eq 1 -and $j1[0].Archivo -eq $null) $j1[0].Archivo
    Remove-Item (Join-Path $env:LOCALAPPDATA 'PhantomBladeZero') -Recurse -Force
    $iniPbz = Nuevo-IniUE (Join-Path $env:LOCALAPPDATA 'PBZ') 'Windows'
    $j2 = @(Get-JuegosUnreal)
    Comprobar 'usa la carpeta del juego cuando el ajuste no lleva el nombre del ejecutable' ($j2.Count -eq 1 -and $j2[0].Archivo -eq $iniPbz) (($j2 | ForEach-Object { $_.Archivo }) -join ',')
    $iniGdk = Nuevo-IniUE (Join-Path $env:LOCALAPPDATA 'ProjectPBZ') 'WinGDK'
    $j3 = @(Get-JuegosUnreal)
    Comprobar 'prefiere la carpeta con el nombre del ejecutable, también en WinGDK' ($j3[0].Archivo -eq $iniGdk) $j3[0].Archivo
    $steam = Join-Path $env:ProgramFiles (Join-Path 'Steam' (Join-Path 'steamapps' 'common'))
    Nuevo-JuegoUE $steam 'Sifu' 'Sifu'
    $iniSifu = Nuevo-IniUE (Join-Path $env:LOCALAPPDATA 'Sifu') 'Windows'
    $j4 = @(Get-JuegosUnreal)
    $sifu = @($j4 | Where-Object { $_.Nombre -eq 'Sifu' })
    Comprobar 'un juego de Steam instalado después aparece en la lista' ($j4.Count -eq 2 -and $sifu.Count -eq 1 -and $sifu[0].Tienda -eq 'Steam' -and $sifu[0].Archivo -eq $iniSifu) (($j4 | ForEach-Object { "$($_.Nombre)/$($_.Tienda)" }) -join ',')
    Comprobar 'la lista sale en orden alfabético' ($j4[0].Nombre -eq 'PBZ' -and $j4[1].Nombre -eq 'Sifu')
    # PBZ real: sin ejecutable -Shipping; el juego es platform\epicgamestore\PBZ.exe (Dec 15, laptop de pruebas)
    $pbz2 = Join-Path $epic 'PBZReal'
    $w2 = Join-Path $pbz2 (Join-Path 'ProjectPBZ2' (Join-Path 'Binaries' 'Win64')); New-Item -ItemType Directory -Force $w2 | Out-Null
    New-Item -ItemType Directory -Force (Join-Path $pbz2 '.egstore') | Out-Null
    foreach ($x in @('8za_v2.exe', 'CheckEnv.exe', 'crashpad_handler.exe')) { Set-Content (Join-Path $w2 $x) ('x' * 50000) }
    $plat = Join-Path $pbz2 (Join-Path 'platform' 'epicgamestore'); New-Item -ItemType Directory -Force $plat | Out-Null
    Set-Content (Join-Path $plat 'PBZ.exe') ('x' * 200000)
    $lanz = Join-Path $pbz2 'epicgamestore'; New-Item -ItemType Directory -Force $lanz | Out-Null
    Set-Content (Join-Path $lanz 'PBZ.exe') 'x'
    $iniPbz2 = Nuevo-IniUE (Join-Path $env:LOCALAPPDATA 'ProjectPBZ2') 'Windows'
    $j5 = @(Get-JuegosUnreal | Where-Object { $_.Nombre -eq 'PBZReal' })
    Comprobar 'reconoce un juego de Unreal sin ejecutable -Shipping (como PBZ)' ($j5.Count -eq 1 -and $j5[0].Proceso -eq 'PBZ' -and $j5[0].Archivo -eq $iniPbz2) (($j5 | ForEach-Object { "$($_.Proceso)=$($_.Archivo)" }) -join ';')
    Comprobar 'no toma 8za, CheckEnv ni crashpad como el juego' ((Get-ProyectoUEPorCarpeta $pbz2).Proceso -eq 'PBZ')
    $noUE = Join-Path $epic 'NoUnreal'; New-Item -ItemType Directory -Force (Join-Path $noUE 'bin') | Out-Null; Set-Content (Join-Path $noUE (Join-Path 'bin' 'juego.exe')) 'x'
    Comprobar 'un juego que no es de Unreal no aparece' (@(Get-JuegosUnreal | Where-Object { $_.Nombre -eq 'NoUnreal' }).Count -eq 0)
    # Fortnite real: FortniteClient-Win64-Shipping en FortniteGame\Binaries\Win64, más UninstallHelper; ajustes en FortniteGame (Dec 15)
    $fn = Join-Path $epic 'Fortnite'
    $wf = Join-Path $fn (Join-Path 'FortniteGame' (Join-Path 'Binaries' 'Win64')); New-Item -ItemType Directory -Force $wf | Out-Null
    New-Item -ItemType Directory -Force (Join-Path $fn '.egstore') | Out-Null
    foreach ($x in @('FortniteClient-Win64-Shipping.exe', 'FortniteClient-Win64-Shipping_EAC.exe', 'UninstallHelper-Win64-Shipping.exe')) { Set-Content (Join-Path $wf $x) 'x' }
    $iniFn = Nuevo-IniUE (Join-Path $env:LOCALAPPDATA 'FortniteGame') 'WindowsClient'
    $j6 = @(Get-JuegosUnreal | Where-Object { $_.Nombre -eq 'Fortnite' })
    Comprobar 'Fortnite sale una sola vez' ($j6.Count -eq 1) (($j6 | ForEach-Object { $_.Proceso }) -join ',')
    Comprobar 'Fortnite usa FortniteClient y no UninstallHelper' ($j6.Count -ge 1 -and $j6[0].Proceso -eq 'FortniteClient-Win64-Shipping') ($j6 | ForEach-Object { $_.Proceso })
    Comprobar 'Fortnite encuentra sus ajustes en la carpeta FortniteGame' ($j6.Count -ge 1 -and $j6[0].Archivo -eq $iniFn) $(if ($j6.Count) { $j6[0].Archivo })
    Comprobar 'encuentra la carpeta del proyecto por el exe' ((Get-CarpetaProyectoDeExe $fn 'FortniteClient-Win64-Shipping.exe') -eq 'FortniteGame')
    $codCi = Get-Content (Join-Path $app 'Cierre.ps1') -Raw
    Comprobar 'WidgetService ya no cuenta como aviso (Windows lo reabre)' ($codCi -match "RelanzaWindows = @\('Widgets', 'WidgetService'")
    $codAj = Get-Content (Join-Path $app 'AjustesTecnicos.ps1') -Raw
    Comprobar 'Game Mode Settings tiene el botón Buscar juegos' ($codAj -match "Boton 'Buscar juegos'")
    Comprobar 'el texto de abajo dice que es solo de Fortnite' ($codAj -match 'Gráficos de Fortnite')
} finally { $env:LOCALAPPDATA = $laAntes3; $env:ProgramFiles = $pfAntes3; $env:USERPROFILE = $upAntes3; Remove-Item $tmpJ -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host '21) Todos los juegos, nombres completos y lanzadores de mods (0.1.15)'
$laAntes4 = $env:LOCALAPPDATA; $pfAntes4 = $env:ProgramFiles; $pf86Antes4 = ${env:ProgramFiles(x86)}; $upAntes4 = $env:USERPROFILE
$accOrig = ${function:Get-AccesosDirectos}
$tmpK = Join-Path ([IO.Path]::GetTempPath()) ('mjb-jt-' + [guid]::NewGuid().ToString('N'))
$env:LOCALAPPDATA = Join-Path $tmpK 'local'; $env:ProgramFiles = Join-Path $tmpK 'pf'; ${env:ProgramFiles(x86)} = Join-Path $tmpK 'pf86'; $env:USERPROFILE = Join-Path $tmpK 'user'
try {
    New-Item -ItemType Directory -Force $env:LOCALAPPDATA | Out-Null
    $Script:AccesosFalsos = @()
    ${function:Get-AccesosDirectos} = { return @($Script:AccesosFalsos) }
    function Nuevo-Exe([string]$Ruta, [int]$Tam = 10) { New-Item -ItemType Directory -Force (Split-Path $Ruta -Parent) | Out-Null; Set-Content $Ruta ('x' * $Tam) }
    $epic = Join-Path $env:ProgramFiles 'Epic Games'
    $steamA = Join-Path ${env:ProgramFiles(x86)} (Join-Path 'Steam' 'steamapps')
    $steamB = Join-Path $env:ProgramFiles (Join-Path 'Steam' 'steamapps')
    # Steam: nombre del appmanifest; juego que no es de Unreal; carpeta vacía de un juego desinstalado
    $bf = Join-Path $steamA (Join-Path 'common' 'STAR WARS Battlefront II')
    Nuevo-Exe (Join-Path $bf 'starwarsbattlefrontii.exe') 5000
    Nuevo-Exe (Join-Path $bf 'starwarsbattlefrontii_trial.exe') 6000
    Set-Content (Join-Path $steamA 'appmanifest_1237950.acf') "`"AppState`"`r`n{`r`n`t`"appid`"`t`t`"1237950`"`r`n`t`"name`"`t`t`"STAR WARS™ Battlefront™ II`"`r`n`t`"installdir`"`t`t`"STAR WARS Battlefront II`"`r`n}"
    New-Item -ItemType Directory -Force (Join-Path $steamA (Join-Path 'common' (Join-Path 'Battlefield 1' 'vacio'))) | Out-Null
    # Steam sin nombre real en el .acf (Alien Swarm: "appid_563560")
    Nuevo-Exe (Join-Path $steamA (Join-Path 'common' (Join-Path 'Alien Swarm Reactive Drop' 'reactivedrop.exe'))) 2000
    Nuevo-Exe (Join-Path $steamA (Join-Path 'common' (Join-Path 'Alien Swarm Reactive Drop' 'srcds_console.exe'))) 2500
    # Juego de Unity: su informe de errores pesa más que el juego
    $pq = Join-Path $steamA (Join-Path 'common' 'Patch Quest')
    Nuevo-Exe (Join-Path $pq 'Patch Quest.exe') 650; Nuevo-Exe (Join-Path $pq 'UnityCrashHandler64.exe') 1100; Set-Content (Join-Path $pq 'UnityPlayer.dll') 'x'
    Set-Content (Join-Path $steamA 'appmanifest_1347970.acf') "`"AppState`"`r`n{`r`n`t`"name`"`t`t`"Patch Quest`"`r`n`t`"installdir`"`t`t`"Patch Quest`"`r`n}"
    Set-Content (Join-Path $steamA 'appmanifest_563560.acf') "`"AppState`"`r`n{`r`n`t`"appid`"`t`t`"563560`"`r`n`t`"name`"`t`t`"appid_563560`"`r`n`t`"installdir`"`t`t`"Alien Swarm Reactive Drop`"`r`n}"
    # La app de EA no es un juego
    Nuevo-Exe (Join-Path $env:ProgramFiles (Join-Path 'Electronic Arts' (Join-Path 'EA Desktop' (Join-Path 'EA Desktop' 'EADesktop.exe')))) 4000
    # ELDEN RING en dos bibliotecas
    foreach ($st in @($steamA, $steamB)) {
        Nuevo-Exe (Join-Path $st (Join-Path 'common' (Join-Path 'ELDEN RING' (Join-Path 'Game' 'eldenring.exe')))) 3000
        Set-Content (Join-Path $st 'appmanifest_1245620.acf') "`"AppState`"`r`n{`r`n`t`"name`"`t`t`"ELDEN RING`"`r`n`t`"installdir`"`t`t`"ELDEN RING`"`r`n}"
    }
    # Epic sin manifiestos: nombre por el AppName del acceso .url, o por parecido con la carpeta
    $e33 = Join-Path $epic 'Expedition33'
    Nuevo-Exe (Join-Path $e33 (Join-Path 'Sandfall' (Join-Path 'Binaries' (Join-Path 'Win64' 'SandFallEos-Win64-Shipping.exe'))))
    New-Item -ItemType Directory -Force (Join-Path $e33 '.egstore') | Out-Null
    Set-Content (Join-Path $e33 (Join-Path '.egstore' 'abc.mancpn')) '{"FormatVersion":0,"AppName":"b5a3e0d1c8f84f5e9a","CatalogNamespace":"ns1"}'
    $iniE33 = Join-Path $env:LOCALAPPDATA (Join-Path 'Sandfall' (Join-Path 'Saved' (Join-Path 'Config' (Join-Path 'Windows' 'GameUserSettings.ini'))))
    New-Item -ItemType Directory -Force (Split-Path $iniE33 -Parent) | Out-Null; Set-Content $iniE33 'FullscreenMode=0'
    $pbz = Join-Path $epic 'PBZ'
    Nuevo-Exe (Join-Path $pbz (Join-Path 'ProjectPBZ' (Join-Path 'Binaries' (Join-Path 'Win64' 'CheckEnv.exe')))) 100
    Nuevo-Exe (Join-Path $pbz (Join-Path 'platform' (Join-Path 'epicgamestore' 'PBZ.exe'))) 9000
    New-Item -ItemType Directory -Force (Join-Path $pbz '.egstore') | Out-Null
    $rta = Join-Path $epic 'ReturnToAsh'; Nuevo-Exe (Join-Path $rta 'ReturnToAsh.exe') 800; New-Item -ItemType Directory -Force (Join-Path $rta '.egstore') | Out-Null
    $cy = Join-Path $epic 'CYGNIAllGunsBlazingkhtzt'
    Nuevo-Exe (Join-Path $cy (Join-Path 'Cygni' (Join-Path 'Cygni' (Join-Path 'Binaries' (Join-Path 'Win64' 'Cygni-Win64-Shipping.exe')))))
    New-Item -ItemType Directory -Force (Join-Path $cy '.egstore') | Out-Null
    $Script:AccesosFalsos = @(
        [pscustomobject]@{ Nombre = 'Clair Obscur Expedition 33'; Destino = ''; Argumentos = ''; Url = 'com.epicgames.launcher://apps/ns1%3Aitem1%3Ab5a3e0d1c8f84f5e9a?action=launch&silent=true' },
        [pscustomobject]@{ Nombre = 'Phantom Blade Zero'; Destino = ''; Argumentos = ''; Url = 'com.epicgames.launcher://apps/x%3Ay%3Azzz?action=launch' },
        [pscustomobject]@{ Nombre = 'Return to Ash'; Destino = ''; Argumentos = ''; Url = 'com.epicgames.launcher://apps/q%3Aw%3Ae?action=launch' },
        [pscustomobject]@{ Nombre = 'CYGNI All Guns Blazing'; Destino = ''; Argumentos = ''; Url = 'com.epicgames.launcher://apps/r%3At%3Ay?action=launch' },
        [pscustomobject]@{ Nombre = 'KYBER Launcher'; Destino = 'C:\Program Files (x86)\KYBER Launcher\kyber_launcher.exe'; Argumentos = ''; Url = '' },
        [pscustomobject]@{ Nombre = 'Vortex'; Destino = 'C:\Program Files\Black Tree Gaming Ltd\Vortex\Vortex.exe'; Argumentos = ''; Url = '' },
        [pscustomobject]@{ Nombre = 'Steam'; Destino = 'C:\Program Files (x86)\Steam\steam.exe'; Argumentos = ''; Url = '' }
    )
    $todos = @(Get-JuegosInstalados)
    $porNombre = @{}; foreach ($j in $todos) { $porNombre[$j.Nombre] = $j }
    $lista = ($todos | ForEach-Object { "$($_.Nombre)/$($_.Tienda)" }) -join '; '
    Comprobar 'lista juegos que no son de Unreal (Battlefront II)' ($porNombre.ContainsKey('STAR WARS™ Battlefront™ II') -and -not $porNombre['STAR WARS™ Battlefront™ II'].Unreal) $lista
    Comprobar 'usa el nombre completo del manifiesto de Steam' ($porNombre.ContainsKey('STAR WARS™ Battlefront™ II') -and $porNombre['STAR WARS™ Battlefront™ II'].Tienda -eq 'Steam')
    Comprobar 'Battlefront II tiene su proceso aunque no es de Unreal' ($porNombre.ContainsKey('STAR WARS™ Battlefront™ II') -and $porNombre['STAR WARS™ Battlefront™ II'].Proceso -eq 'starwarsbattlefrontii') $lista
    Comprobar 'Steam sin nombre en el .acf no sale como appid_' (-not ($todos | Where-Object { $_.Nombre -match '^appid_' }) -and $porNombre.ContainsKey('Alien Swarm Reactive Drop')) $lista
    Comprobar 'Alien Swarm usa el juego, no el servidor dedicado' ($porNombre.ContainsKey('Alien Swarm Reactive Drop') -and $porNombre['Alien Swarm Reactive Drop'].Proceso -eq 'reactivedrop') $lista
    Comprobar 'juego de Unity: su proceso no es UnityCrashHandler' ($porNombre.ContainsKey('Patch Quest') -and $porNombre['Patch Quest'].Proceso -eq 'Patch Quest') $(if ($porNombre['Patch Quest']) { $porNombre['Patch Quest'].Proceso })
    Comprobar 'la app de EA no sale como juego' (-not ($todos | Where-Object { $_.Nombre -match '^EA( app| Desktop)?$' })) $lista
    Comprobar 'lee los .acf de Steam como UTF-8 (™ sin letras raras)' ((Get-Content (Join-Path $app 'Extras.ps1') -Raw) -match 'Get-Content -LiteralPath \$Ruta -Encoding UTF8')
    Comprobar 'no muestra carpetas vacías de juegos desinstalados' (-not ($todos | Where-Object { $_.Nombre -eq 'Battlefield 1' })) $lista
    Comprobar 'un juego en dos discos sale una vez' (@($todos | Where-Object { $_.Nombre -eq 'ELDEN RING' }).Count -eq 1) $lista
    Comprobar 'Epic: nombre completo por el acceso directo del Escritorio' ($porNombre.ContainsKey('Clair Obscur Expedition 33')) $lista
    Comprobar 'Epic: encuentra los ajustes en la carpeta que tiene Binaries (Sandfall)' ($porNombre.ContainsKey('Clair Obscur Expedition 33') -and $porNombre['Clair Obscur Expedition 33'].Archivo -eq $iniE33)
    Comprobar 'PBZ se llama Phantom Blade Zero (iniciales de la carpeta)' ($porNombre.ContainsKey('Phantom Blade Zero') -and $porNombre['Phantom Blade Zero'].Proceso -eq 'PBZ') $lista
    Comprobar 'ReturnToAsh se llama Return to Ash' ($porNombre.ContainsKey('Return to Ash')) $lista
    Comprobar 'CYGNI aparece aunque su proyecto está una carpeta más adentro' ($porNombre.ContainsKey('CYGNI All Guns Blazing') -and $porNombre['CYGNI All Guns Blazing'].Unreal -and $porNombre['CYGNI All Guns Blazing'].Proceso -eq 'Cygni-Win64-Shipping') $lista
    Comprobar 'Get-JuegosUnreal deja fuera los que no son de Unreal' (-not (@(Get-JuegosUnreal) | Where-Object { -not $_.Unreal }))
    Comprobar 'texto de la lista para un juego que no es de Unreal' ((Get-TextoJuego $porNombre['ELDEN RING']) -eq 'ELDEN RING (Steam) - pantalla: dentro del juego')
    Comprobar 'texto de la lista para un juego de Unreal con ajustes' ((Get-TextoJuego $porNombre['Clair Obscur Expedition 33']) -eq 'Clair Obscur Expedition 33 (Epic)')
    Comprobar 'los nombres se comparan sin espacios ni signos' ((Normalizar-Nombre 'STAR WARS™ Battlefront™ II') -eq 'starwarsbattlefrontii')
    $mods = @(Get-LanzadoresMods $Script:AccesosFalsos)
    Comprobar 'encuentra KYBER y Vortex como lanzadores de mods, y no Steam' (($mods | ForEach-Object { $_.Nombre }) -join ',' -eq 'KYBER Launcher,Vortex') (($mods | ForEach-Object { $_.Nombre }) -join ',')
    $cerrar = @(Get-ListaACerrar ([pscustomobject]@{ CerrarRadeon = $true }) @())
    Comprobar 'Boost ya no cierra KYBER ni Vortex' ($cerrar -notcontains 'kyber_launcher' -and $cerrar -notcontains 'Vortex')
    Comprobar 'los procesos de KYBER y Maxima cuentan como mods' ((Es-ProcesoDeMods 'kyber_launcher') -and (Es-ProcesoDeMods 'maxima-service') -and (Es-ProcesoDeMods 'Vortex') -and -not (Es-ProcesoDeMods 'OneDrive'))
    Comprobar 'un lanzador de mods está protegido' (Es-Protegido ([pscustomobject]@{ Id = -7; ProcessName = 'kyber_launcher'; Path = 'C:\Program Files (x86)\KYBER Launcher\kyber_launcher.exe' }) @())
    $codAj2 = Get-Content (Join-Path $app 'AjustesTecnicos.ps1') -Raw
    Comprobar 'Game Mode Settings lista todos los juegos' ($codAj2 -match 'Get-JuegosInstalados' -and $codAj2 -match 'Lanzadores de mods')
} finally {
    ${function:Get-AccesosDirectos} = $accOrig
    $env:LOCALAPPDATA = $laAntes4; $env:ProgramFiles = $pfAntes4; ${env:ProgramFiles(x86)} = $pf86Antes4; $env:USERPROFILE = $upAntes4
    Remove-Item $tmpK -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host '0.1.18) Arranque más rápido, tema oscuro y resoluciones por equipo y juego'
# Código de Windows compilado una vez y guardado: la primera vez compila, la segunda lo reusa
$cacheN = Join-Path ([IO.Path]::GetTempPath()) ('mjb-nativo-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$scrN = Join-Path ([IO.Path]::GetTempPath()) ('mjb-nativo-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
Set-Content $scrN -Encoding UTF8 -Value @"
`$env:MODOJUEGOB_DATOS = '$datos'
foreach (`$m in 'Comun', 'Nativo', 'Deteccion', 'Pantallas', 'Plan', 'Acciones', 'Cierre', 'Monitor', 'Analisis', 'Extras', 'Interfaz', 'Telemetria', 'Permisos', 'Accesos', 'Desinstalacion') { . (Join-Path '$app' "`$m.ps1") }
`$r = Cargar-Nativo
`$n = @(`$Script:TiposNativos | Where-Object { `$_ -as [type] }).Count
"RESULTADO `$r `$n/`$(`$Script:TiposNativos.Count)"
"@
$envAntes = $env:MODOJUEGOB_CACHE_NATIVO
try {
    $env:MODOJUEGOB_CACHE_NATIVO = $cacheN
    $pwshN = if ($PSVersionTable.PSEdition -eq 'Core') { $c = Get-Command pwsh -ErrorAction SilentlyContinue; if ($c) { $c.Source } else { Join-Path $PSHOME 'pwsh' } } else { Join-Path $PSHOME 'powershell.exe' }
    $r1 = @(& $pwshN -NoProfile -File $scrN 2>$null | Where-Object { "$_" -like 'RESULTADO*' }) -join ''
    $r2 = @(& $pwshN -NoProfile -File $scrN 2>$null | Where-Object { "$_" -like 'RESULTADO*' }) -join ''
    Comprobar 'el código de Windows se compila junto la primera vez' ($r1 -eq 'RESULTADO compilado 9/9') $r1
    Comprobar 'las veces siguientes se reusa lo compilado' ($r2 -eq 'RESULTADO guardado 9/9') $r2
    Comprobar 'queda un solo archivo compilado' (@(Get-ChildItem $cacheN -Filter 'nativo-*.dll').Count -eq 1)
} finally {
    $env:MODOJUEGOB_CACHE_NATIVO = $envAntes
    Remove-Item $cacheN -Recurse -Force -ErrorAction SilentlyContinue; Remove-Item $scrN -Force -ErrorAction SilentlyContinue
}
$codN = Get-Content (Join-Path $app 'Nativo.ps1') -Raw
Comprobar 'con permisos de administrador solo se usa lo compilado en Archivos de programa' ($codN -match 'Es-Administrador' -and $codN -match 'Get-CarpetaInstalada')
foreach ($fN in 'Acciones', 'Cierre', 'Interfaz', 'Monitor', 'Pantallas', 'Telemetria') {
    Comprobar "$fN.ps1 carga el código de Windows junto y, si falla, aparte" ((Get-Content (Join-Path $app "$fN.ps1") -Raw) -match 'Cargar-Nativo')
}

foreach ($fN in @(Get-ChildItem $app -Filter *.ps1 | Where-Object { (Get-Content $_.FullName -Raw) -match "'Comun'|Comun\.ps1'" -and $_.Name -ne 'Comun.ps1' -and $_.Name -ne 'Interfaz.ps1' })) {
    Comprobar "$($fN.Name) carga Nativo.ps1 (lo usan los módulos que compilan código de Windows)" ((Get-Content $fN.FullName -Raw) -match "Nativo")
}
# Discos por CIM
Comprobar 'tipo de disco 3 = HDD' ((Get-TipoDisco 3) -eq 'HDD')
Comprobar 'tipo de disco 4 = SSD' ((Get-TipoDisco 4) -eq 'SSD')
Comprobar 'tipo de disco desconocido' ((Get-TipoDisco 0) -eq 'Unspecified')
$codD = Get-Content (Join-Path $app 'Deteccion.ps1') -Raw
Comprobar 'los discos se leen por CIM y Get-PhysicalDisk queda de respaldo' ($codD -match 'MSFT_PhysicalDisk' -and $codD.IndexOf('MSFT_PhysicalDisk') -lt $codD.IndexOf('Get-PhysicalDisk -ErrorAction'))
$codP = Get-Content (Join-Path $app 'Permisos.ps1') -Raw
Comprobar 'las tareas se consultan y lanzan directo, con los comandos de respaldo' ($codP -match 'Schedule\.Service' -and $codP -match 'function Get-CantidadTareas' -and $codP -match 'function Lanzar-Tarea' -and $codP -match 'Start-ScheduledTask')
$codM = Get-Content (Join-Path $app 'ModoJuego.ps1') -Raw
Comprobar 'la versión nueva se consulta después de dejar la PC lista' ($codM.IndexOf('Buscar-VersionNueva') -gt $codM.IndexOf('Terminar-Ventana'))
Comprobar 'Boost ya no desbloquea todos los archivos en cada arranque' ($codM -notmatch 'Unblock-File' -and $codM -match 'Desbloquear-Archivos')
Comprobar 'Boost muestra qué hace mientras analiza el equipo' ($codM.IndexOf('New-Cargando') -lt $codM.IndexOf('Get-PerfilEquipo') -and $codM -match 'Cerrar-Cargando')
Comprobar 'el permiso guardado se revisa una sola vez' (([regex]::Matches($codM, 'Get-EstadoPermiso')).Count -eq 1)
$cfgD0 = Leer-Config; $cfgD0 | Add-Member -Force NoteProperty Desbloqueado 'otra'; Guardar-Config $cfgD0
Desbloquear-Archivos
Comprobar 'el desbloqueo queda anotado con la versión y la carpeta' ([string](Leer-Config).Desbloqueado -eq "$((Get-InfoVersion).Version)|$(Split-Path $Script:RaizApp -Parent)")

# Paso X de N y barra de avance
Comprobar 'estado con número de paso' ((Get-TextoPaso 3 12 'Subir la frecuencia') -eq 'Paso 3 de 12: Subir la frecuencia...')
Comprobar 'estado sin total' ((Get-TextoPaso 1 0 'Algo') -eq 'Aplicando: Algo...')
$codI = Get-Content (Join-Path $app 'Interfaz.ps1') -Raw
Comprobar 'la ventana de Boost tiene barra de avance' ($codI -match 'function Poner-Progreso' -and $codM -match 'Poner-Progreso')
$codAj3 = Get-Content (Join-Path $app 'AjustesTecnicos.ps1') -Raw
Comprobar 'Game Mode Settings usa el tema oscuro y el menú de secciones' ($codAj3 -match 'Aplicar-Tema' -and $codAj3 -match 'GAME MODE SETTINGS' -and $codAj3 -notmatch 'TabControl' -and $codAj3 -notmatch 'Color\]::White')
Comprobar 'Game Mode Settings busca los juegos al abrir la sección Juegos' ($codAj3 -match 'AlAbrirSeccion\[2\] = \$llenarJuegos' -and ([regex]::Matches($codAj3, '& \$llenarJuegos')).Count -eq 1)
Comprobar 'Game Mode Settings muestra qué hace mientras analiza el equipo' ($codAj3.IndexOf('New-Cargando') -lt $codAj3.IndexOf('Get-PerfilEquipo -Simulado') -and $codAj3 -match 'Cerrar-Cargando')
Comprobar 'ya no hay una lista fija de resoluciones' ($codAj3 -notmatch "'1920x1080', '2560x1440', '3840x2160'" -and $codAj3 -match 'Get-OpcionesResolucion')

# Resoluciones según pantalla, gráfica y juego
$gpuE = [pscustomobject]@{ Nombre = 'NVIDIA GeForce RTX 4050 Laptop GPU'; VRAM_MB = 6141; Clase = 'entrada'; Integrada = $false }
$pLap = [pscustomobject]@{ GPUJuego = $gpuE; Pantallas = @(
    [pscustomobject]@{ Nombre = 'Pantalla de la laptop'; Interna = $true; Principal = $false; Ancho = 1920; Alto = 1080; Hz = 165; HzMax = 165 },
    [pscustomobject]@{ Nombre = 'Monitor externo'; Interna = $false; Principal = $true; Ancho = 2560; Alto = 1440; Hz = 165; HzMax = 165 }) }
Comprobar 'se juega en la externa principal' ((Get-PantallaDeJuego $pLap).Nombre -eq 'Monitor externo')
$modosE = @('2560x1440@165', '2560x1440@60', '1920x1080@144', '1920x1080@60', '1600x900@60', '1280x720@60', '1024x768@60', '1280x1024@60')
$oR = Get-OpcionesResolucion $pLap $modosE $null
Comprobar 'resoluciones de la pantalla, sin las de otra forma ni las muy chicas' ((@($oR.Opciones | ForEach-Object { $_.Texto }) -join ',') -eq '1280x720,1600x900,1920x1080,2560x1440') (@($oR.Opciones | ForEach-Object { $_.Texto }) -join ',')
Comprobar 'la nativa es la más grande' ($oR.Nativa -eq '2560x1440')
Comprobar 'gráfica de entrada: recomienda 1080p' ($oR.Recomendada.Texto -eq '1920x1080' -and $oR.Razon -match 'RTX 4050')
Comprobar 'cada opción dice su frecuencia y si es nativa o recomendada' ((@($oR.Opciones | Where-Object { $_.Texto -eq '2560x1440' })[0].Etiqueta -eq '2560x1440 · 165 Hz (nativa)') -and $oR.Recomendada.Etiqueta -eq '1920x1080 · 144 Hz (recomendada)')
$oJ = Get-OpcionesResolucion $pLap $modosE ([pscustomobject]@{ Recomendada = '1600x900' })
Comprobar 'si el juego midió menos, se recomienda lo del juego' ($oJ.Recomendada.Texto -eq '1600x900' -and $oJ.Razon -match 'propio juego')
$oJ2 = Get-OpcionesResolucion $pLap $modosE ([pscustomobject]@{ Recomendada = '3840x2160' })
Comprobar 'lo que el juego midió no sube por encima de lo que conviene a la gráfica' ($oJ2.Recomendada.Texto -eq '1920x1080')
$pAlta = [pscustomobject]@{ GPUJuego = [pscustomobject]@{ Nombre = 'NVIDIA GeForce RTX 4090'; VRAM_MB = 24000; Clase = 'alta' }; Pantallas = @([pscustomobject]@{ Nombre = 'Monitor'; Interna = $false; Principal = $true; Ancho = 1920; Alto = 1080; Hz = 240; HzMax = 240 }) }
$oA = Get-OpcionesResolucion $pAlta @() $null
Comprobar 'sin lista de modos: resoluciones comunes hasta la actual' ((@($oA.Opciones | ForEach-Object { $_.Texto }) -join ',') -eq '1280x720,1600x900,1920x1080' -and $oA.Recomendada.Texto -eq '1920x1080' -and $oA.Recomendada.Hz -eq 240)
$p1610 = [pscustomobject]@{ GPUJuego = [pscustomobject]@{ Nombre = 'NVIDIA GeForce RTX 4070 Laptop GPU'; VRAM_MB = 8000; Clase = 'media' }; Pantallas = @([pscustomobject]@{ Nombre = 'Pantalla'; Interna = $true; Principal = $true; Ancho = 2560; Alto = 1600; Hz = 240; HzMax = 240 }) }
$oM = Get-OpcionesResolucion $p1610 @('2560x1600@240', '1920x1200@240', '1680x1050@60', '1440x900@60', '1280x800@60', '1920x1080@60') $null
Comprobar 'pantalla 16:10 con gráfica media: 1920x1200' ($oM.Recomendada.Texto -eq '1920x1200' -and (@($oM.Opciones | Where-Object { $_.Texto -eq '1920x1080' }).Count -eq 0))
$pInt = [pscustomobject]@{ GPUJuego = [pscustomobject]@{ Nombre = 'AMD Radeon(TM) Graphics'; VRAM_MB = 512; Integrada = $true }; Pantallas = @([pscustomobject]@{ Nombre = 'Pantalla'; Interna = $true; Principal = $true; Ancho = 1920; Alto = 1080; Hz = 60; HzMax = 60 }) }
Comprobar 'gráfica integrada: 900p' ((Get-OpcionesResolucion $pInt @() $null).Recomendada.Texto -eq '1600x900')
Comprobar 'sin pantallas no falla' ((Get-OpcionesResolucion ([pscustomobject]@{ Pantallas = @() }) @() $null).Nativa -eq '1920x1080')
$iniR = Join-Path $datos 'GameUserSettings-prueba.ini'
Set-Content $iniR -Encoding UTF8 -Value @('[/Script/Engine.GameUserSettings]', 'ResolutionSizeX=2560', 'LastRecommendedScreenWidth=1920.000000', 'LastRecommendedScreenHeight=1080.000000')
Comprobar 'lee la resolución que el juego midió' ((Get-ResolucionMedidaJuego $iniR) -eq '1920x1080')
Set-Content $iniR -Encoding UTF8 -Value @('[/Script/Engine.GameUserSettings]', 'LastRecommendedScreenWidth=-1.000000', 'LastRecommendedScreenHeight=-1.000000')
Comprobar 'si el juego no midió nada, no inventa' ((Get-ResolucionMedidaJuego $iniR) -eq '')
Comprobar 'sin archivo, vacío' ((Get-ResolucionMedidaJuego (Join-Path $datos 'no-existe.ini')) -eq '')

Write-Host '0.1.19) Desinstalar todo de una vez y avisos de Windows en el LEEME'
# Cambiar claves de un ini sin tocar las demás
$lin = @('[ScalabilityGroups]', 'sg.ShadowQuality=1', '[/Script/FortniteGame.FortGameUserSettings]', 'FrameRateLimit=60.000000', 'FullscreenMode=1', '[Otra]', 'sg.ShadowQuality=9')
$sal = @(Set-ClavesIni $lin ([ordered]@{ 'ScalabilityGroups|sg.ShadowQuality' = '3'; '*|FullscreenMode' = '0'; '/Script/FortniteGame.FortGameUserSettings|FrameRateLimit' = '0.000000'; '*|NoExiste' = '1' }))
Comprobar 'cambia la clave solo en su sección' ($sal[1] -eq 'sg.ShadowQuality=3' -and $sal[6] -eq 'sg.ShadowQuality=9') ($sal -join '|')
Comprobar 'cambia la clave en cualquier sección con *' ($sal[4] -eq 'FullscreenMode=0' -and $sal[3] -eq 'FrameRateLimit=0.000000')
Comprobar 'no agrega claves que no estaban' ($sal.Count -eq $lin.Count)

# Registro de los valores originales: el primero se queda
Remove-Item (Get-RutaAjustesJuegos) -Force -ErrorAction SilentlyContinue
$iniJ = Join-Path $datos 'Juego-GameUserSettings.ini'
[IO.File]::WriteAllText($iniJ, "[/Script/Engine.GameUserSettings]`r`nFullscreenMode=0`r`nLastConfirmedFullscreenMode=0`r`nPreferredFullscreenMode=0`r`nResolutionSizeX=2560`r`n`r`n[ScalabilityGroups]`r`nsg.ShadowQuality=3", (New-Object Text.UnicodeEncoding($false, $true)))
[void](Poner-SinBordes $iniJ 'JuegoPrueba-Win64-Shipping' 'Juego de prueba')
[void](Poner-SinBordes $iniJ 'JuegoPrueba-Win64-Shipping' 'Juego de prueba')
$regJ = @(Leer-AjustesJuegos)
Comprobar 'sin bordes anota el valor original de cada clave' ($regJ.Count -eq 1 -and $regJ[0].Juego -eq 'Juego de prueba' -and $regJ[0].Valores.'*|FullscreenMode' -eq '0' -and $regJ[0].Valores.'*|PreferredFullscreenMode' -eq '0') (($regJ | ConvertTo-Json -Compress -Depth 4))
Registrar-AjusteJuego 'Juego de prueba' $iniJ 'JuegoPrueba-Win64-Shipping' ([ordered]@{ '*|FullscreenMode' = '1'; 'ScalabilityGroups|sg.ShadowQuality' = '3' })
$regJ = @(Leer-AjustesJuegos)
Comprobar 'si se cambia otra vez, se queda el valor de antes de usar la app' ($regJ[0].Valores.'*|FullscreenMode' -eq '0' -and $regJ[0].Valores.'ScalabilityGroups|sg.ShadowQuality' -eq '3')
$lJ = @(Get-AjustesJuegosParaDevolver ([pscustomobject]@{ PantallaJuegos = @() }))
Comprobar 'lo registrado sale para devolver' ($lJ.Count -eq 1 -and $lJ[0].Archivo -eq $iniJ)
$rJ = Restaurar-AjustesJuegos $lJ
$vJ = Get-ValoresPantallaUE (Leer-TextoIni $iniJ).Lineas
Comprobar 'al desinstalar vuelve a pantalla completa como estaba' ($rJ.Hechos -contains 'Juego de prueba' -and $vJ.FullscreenMode -eq '0' -and $vJ.PreferredFullscreenMode -eq '0' -and $vJ.ResolutionSizeX -eq '2560')
$bJ = [IO.File]::ReadAllBytes($iniJ)
Comprobar 'conserva la codificación del juego al devolver' ($bJ[0] -eq 0xFF -and $bJ[1] -eq 0xFE)
Comprobar 'lo devuelto se olvida' (@(Leer-AjustesJuegos).Count -eq 0)
Comprobar 'Fortnite anota los valores originales al aplicar sugerencias' ((Get-Content (Join-Path $app 'Extras.ps1') -Raw) -match "Registrar-AjusteJuego 'Fortnite'")

# Versiones anteriores sin registro: de la copia más antigua y del juego elegido en Settings
[IO.File]::WriteAllText($iniJ, "[/Script/Engine.GameUserSettings]`r`nFullscreenMode=1`r`nLastConfirmedFullscreenMode=1`r`nPreferredFullscreenMode=1`r`nResolutionSizeX=1920", (New-Object Text.UnicodeEncoding($false, $true)))
$resp = Get-RutaDatos 'respaldos'
Get-ChildItem $resp -Filter 'JuegoPrueba-Win64-Shipping-*' -ErrorAction SilentlyContinue | Remove-Item -Force
[IO.File]::WriteAllText((Join-Path $resp 'JuegoPrueba-Win64-Shipping-GameUserSettings-20261215-100000.ini'), "[/Script/Engine.GameUserSettings]`r`nFullscreenMode=0`r`nLastConfirmedFullscreenMode=0`r`nPreferredFullscreenMode=2`r`nResolutionSizeX=2560", (New-Object Text.UnicodeEncoding($false, $true)))
[IO.File]::WriteAllText((Join-Path $resp 'JuegoPrueba-Win64-Shipping-GameUserSettings-20261216-100000.ini'), "[/Script/Engine.GameUserSettings]`r`nFullscreenMode=1", (New-Object Text.UnicodeEncoding($false, $true)))
$cfgAnt = [pscustomobject]@{ PantallaJuegos = @([pscustomobject]@{ Nombre = 'Juego de prueba'; Proceso = 'JuegoPrueba-Win64-Shipping'; Archivo = $iniJ; X = 2560; Y = 1440 }) }
$ant = @(Get-AjustesJuegosAntiguos $cfgAnt | Where-Object { $_.Archivo -eq $iniJ })
Comprobar 'lo cambiado con versiones anteriores sale de la copia más antigua' ($ant.Count -eq 1 -and $ant[0].Valores.'*|FullscreenMode' -eq '0' -and $ant[0].Valores.'*|PreferredFullscreenMode' -eq '2') (($ant | ConvertTo-Json -Compress -Depth 4))
Comprobar 'de las copias antiguas solo se devuelve la pantalla (no la resolución que eligió el usuario)' (-not $ant[0].Valores.PSObject.Properties['*|ResolutionSizeX'])
[void](Restaurar-AjustesJuegos $ant)
Comprobar 'devuelve lo de versiones anteriores' ((Get-ValoresPantallaUE (Leer-TextoIni $iniJ).Lineas).PreferredFullscreenMode -eq '2' -and (Get-ValoresPantallaUE (Leer-TextoIni $iniJ).Lineas).ResolutionSizeX -eq '1920')
Comprobar 'con un registro nuevo no repite lo antiguo' ($(Registrar-AjusteJuego 'Juego de prueba' $iniJ 'JuegoPrueba-Win64-Shipping' ([ordered]@{ '*|FullscreenMode' = '1' }); @(Get-AjustesJuegosParaDevolver $cfgAnt).Count -eq 1))
Remove-Item (Get-RutaAjustesJuegos) -Force -ErrorAction SilentlyContinue

# Accesos del escritorio que abren esta copia
$rz = 'C:\Juegos\GameModeBoost'
Comprobar 'reconoce el acceso a un .bat de la app' (Es-AccesoDeLaApp 'C:\Juegos\GameModeBoost\Game Mode Boost.bat' '' $rz)
Comprobar 'reconoce el acceso sin ventana negra' (Es-AccesoDeLaApp 'C:\Windows\System32\conhost.exe' '--headless "powershell.exe" -File "C:\Juegos\GameModeBoost\app\AjustesTecnicos.ps1"' $rz)
Comprobar 'no toca los accesos de otra copia (la versión A)' (-not (Es-AccesoDeLaApp 'C:\Windows\System32\conhost.exe' '--headless "powershell.exe" -File "C:\Claude Dev\ModoJuego\app\ModoJuego.ps1"' $rz))
Comprobar 'no toca otros accesos' (-not (Es-AccesoDeLaApp 'C:\Program Files\MSI Afterburner\MSIAfterburner.exe' '' $rz))

# Qué carpetas se pueden borrar
Comprobar 'la carpeta de la app se borra si queda vacía' ((Puede-BorrarCarpetaApp 'C:\Claude Dev\ModoJuegoB') -and (Puede-BorrarCarpetaApp 'C:\Users\x\Documents\GameModeBoost') -and (Puede-BorrarCarpetaApp 'D:\Game Mode Boost 0.1.19'))
Comprobar 'nunca Descargas, el Escritorio, un disco ni la versión A' (-not ((Puede-BorrarCarpetaApp 'C:\Users\x\Downloads') -or (Puede-BorrarCarpetaApp 'C:\Users\x\Desktop') -or (Puede-BorrarCarpetaApp 'C:\') -or (Puede-BorrarCarpetaApp 'C:\Claude Dev\ModoJuego') -or (Puede-BorrarCarpetaApp 'C:\Juegos\GameModeBoostExtra')))
Comprobar 'datos: solo la carpeta ModoJuegoB' ((Puede-BorrarDatos 'C:\Users\x\AppData\Local\ModoJuegoB') -and -not (Puede-BorrarDatos 'C:\Users\x\AppData\Local') -and -not (Puede-BorrarDatos 'C:\Users\x\AppData\Local\ModoJuego'))

$tmpD = Join-Path ([IO.Path]::GetTempPath()) ('mjb-desinst-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $pq = Join-Path $tmpD 'GameModeBoost'
    New-Item -ItemType Directory -Force (Join-Path $pq 'app') | Out-Null
    Copy-Item (Join-Path $app 'version.json') (Join-Path $pq 'app'); Set-Content (Join-Path (Join-Path $pq 'app') 'ModoJuego.ps1') 'x'
    foreach ($fz in 'Game Mode Boost.bat', 'Game Mode Recovery.bat', 'Game Mode Settings.bat', 'LEEME.txt') { Set-Content (Join-Path $pq $fz) 'x' }
    $dD = Join-Path $tmpD 'ModoJuegoB'; New-Item -ItemType Directory -Force (Join-Path $dD 'registros') | Out-Null; Set-Content (Join-Path $dD 'config.json') '{}'
    $pl = Get-PlanBorrado $pq $dD (Join-Path $tmpD 'pf\ModoJuegoB')
    Comprobar 'plan de borrado: datos, carpeta app, los 3 .bat y el LEEME' ($pl.Borrar.Count -eq 6 -and $pl.Borrar -contains $dD -and $pl.Borrar -contains (Join-Path $pq 'app') -and $pl.SiVacia -contains $pq) ($pl.Borrar -join ' | ')
    Comprobar 'no borra la copia de Archivos de programa como si fuera la carpeta del usuario' ((Get-PlanBorrado $pq '' $pq).Borrar.Count -eq 0)
    Comprobar 'una carpeta que no es de la app no se toca' ((Get-PlanBorrado $tmpD '' '').Borrar.Count -eq 0)
    # Borrado real con el script que se lanza al cerrar (otro archivo tuyo en la carpeta se queda)
    $otra = Join-Path $tmpD "Descargas de O'Brien"; New-Item -ItemType Directory -Force $otra | Out-Null
    Copy-Item (Join-Path $pq '*') $otra -Recurse; Set-Content (Join-Path $otra 'mi-foto.jpg') 'x'
    $pl2 = Get-PlanBorrado $otra '' ''
    Comprobar 'carpeta con otro nombre: borra lo de la app pero no la carpeta' ($pl2.Borrar.Count -eq 5 -and $pl2.SiVacia.Count -eq 0)
    $txtB = Get-ScriptBorrado @(999999) @($pl.Borrar + $pl2.Borrar) @($pl.SiVacia + $pl2.SiVacia)
    $pwshB = if ($PSVersionTable.PSEdition -eq 'Core') { $c = Get-Command pwsh -ErrorAction SilentlyContinue; if ($c) { $c.Source } else { Join-Path $PSHOME 'pwsh' } } else { Join-Path $PSHOME 'powershell.exe' }
    $codB = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($txtB))
    & $pwshB -NoProfile -NonInteractive -EncodedCommand $codB 2>$null | Out-Null
    Comprobar 'el borrado quita la carpeta de la app y los datos' (-not (Test-Path $pq) -and -not (Test-Path $dD))
    Comprobar 'el borrado deja tus otros archivos y la carpeta que los tiene' ((Test-Path (Join-Path $otra 'mi-foto.jpg')) -and -not (Test-Path (Join-Path $otra 'app')) -and -not (Test-Path (Join-Path $otra 'LEEME.txt')))
} finally { Remove-Item $tmpD -Recurse -Force -ErrorAction SilentlyContinue }

# Desinstalar en modo prueba: no borra nada
$pD = @(Desinstalar-Todo -Prueba -Juegos -Escritorio $datos)
Comprobar 'desinstalar en prueba no borra los datos' ((Test-Path $datos) -and ($pD | Where-Object { $_.Tipo -eq 'Borrar' -and $_.Texto -match 'prueba' }))
Comprobar 'desinstalar en prueba no falla' (@($pD | Where-Object { -not $_.Ok }).Count -eq 0) (($pD | ForEach-Object { $_.Texto }) -join ' | ')
$codDs = Get-Content (Join-Path $app 'Desinstalacion.ps1') -Raw
$iRest = $codDs.IndexOf('Restaurar-Todo -Prueba'); $iBorr = $codDs.IndexOf('Programar-Borrado $ids')
Comprobar 'primero deja todo como estaba y, si falla, se detiene antes de borrar' ($iRest -gt 0 -and $iBorr -gt $iRest -and $codDs -match 'No desinstalé nada')
Comprobar 'un juego abierto detiene la desinstalación' ($codDs -match '(?s)Saltados\.Count\)\s*\{.{0,250}?return @\(\$res\)')
Comprobar 'el borrado espera a que se cierren las ventanas de la app' ($codDs -match 'Wait-Process' -and $codDs -match '\$PID')
$codSet = Get-Content (Join-Path $app 'AjustesTecnicos.ps1') -Raw
Comprobar 'botón Desinstalar en Settings > Acerca de, que abre el desinstalador y cierra Settings' ($codSet -match "Boton 'Desinstalar Game Mode Boost'" -and $codSet -match "Desinstalar\.ps1" -and $codSet -match '\$f\.Close\(\)')
Comprobar 'el desinstalador pregunta antes' ((Get-Content (Join-Path $app 'Desinstalar.ps1') -Raw) -match 'Preguntar \$txt')
Comprobar 'el desinstalador pide permiso solo si hace falta' ((Get-Content (Join-Path $app 'Desinstalar.ps1') -Raw) -match 'Test-DesinstalarNecesitaAdmin')
$txtC = Get-TextoConfirmarDesinstalar 'C:\Juegos\GameModeBoost' $true $true @('Phantom Blade Zero')
Comprobar 'la pregunta dice qué borra y qué no toca' ($txtC -match 'Game Mode Recovery' -and $txtC -match 'Archivos de programa' -and $txtC -match 'MSI Afterburner' -and $txtC -match 'siguiente pregunta' -and $txtC -match 'C:\\Juegos\\GameModeBoost')
Comprobar 'la pregunta no menciona la pregunta de juegos si no hay juegos cambiados' ((Get-TextoConfirmarDesinstalar 'C:\x' $false $false @()) -notmatch 'siguiente pregunta')
Comprobar 'el zip trae todo lo que el desinstalador sabe borrar' (@('app', 'Game Mode Boost.bat', 'Game Mode Recovery.bat', 'Game Mode Settings.bat', 'LEEME.txt' | Where-Object { $Script:ArchivosPaquete -notcontains $_ }).Count -eq 0)
# LEEME: avisos de Windows
$lee = Get-Content (Join-Path $raiz 'LEEME.txt') -Raw
Comprobar 'el LEEME explica desbloquear el zip, SmartScreen, la advertencia de seguridad y el permiso' ($lee -match 'Desbloquear' -and $lee -match 'Windows protegió su PC' -and $lee -match 'Ejecutar de todas formas' -and $lee -match 'Advertencia de seguridad' -and $lee -match 'Windows PowerShell')
Comprobar 'el LEEME dice cómo desinstalar' ($lee -match 'PARA DESINSTALAR' -and $lee -match 'Desinstalar Game Mode Boost')
Comprobar 'el LEEME no pide desactivar el antivirus' ($lee -match 'no lo desactives')
# Fallo de la 0.1.18 visto en la laptop: Game Mode Settings se cerraba solo
$codAj4 = Get-Content (Join-Path $app 'AjustesTecnicos.ps1') -Raw
$iCierra = $codAj4.IndexOf('Cerrar-Cargando $Script:Cargando; $Script:Cargando = $null')
$iDialogo = $codAj4.IndexOf('[void]$f.ShowDialog()')
Comprobar 'Settings cierra la ventanita de carga antes de mostrar la suya' ($iCierra -gt 0 -and $iDialogo -gt $iCierra)
Comprobar 'Settings no cierra la ventanita de carga dentro de Shown' ($codAj4 -notmatch 'Add_Shown\(\{[^}]*Cerrar-Cargando')
Comprobar 'Boost también cierra la ventanita antes de su ventana' ((Get-Content (Join-Path $app 'ModoJuego.ps1') -Raw) -match 'Cerrar-Cargando \$cargando')
Comprobar 'los cuadros de texto de Settings usan la fuente fija (sin choque $mono/$Mono)' ($codAj4 -notmatch 'function Texto\([^)]*\$mono\b' -and $codAj4 -match 'if \(\$ConMono\) \{ \$Mono \}')
Comprobar 'la ventanita de carga se ensancha si el título no cabe' ((Get-Content (Join-Path $app 'Interfaz.ps1') -Raw) -match 'MeasureText\(\$t1\.Text')

Write-Host '0.1.20) Ventiladores y temperaturas en porcentaje de cada equipo'
# Ejemplo: 6000 de 7000 RPM sirve en la laptop de pruebas, pero otra puede llegar solo a 5000.
$o7 = Get-ObjetivoVentilador 7000; $o5 = Get-ObjetivoVentilador 5000
Comprobar 'ventiladores: objetivo = 86 % del máximo de cada equipo (7000 -> ~6020, 5000 -> 4300)' ($o7.Objetivo -eq 6020 -and $o5.Objetivo -eq 4300)
Comprobar 'ventiladores: con 5000 RPM de máximo nunca busca 6000' ($o5.Max -lt 5000 -and $o5.Objetivo -lt 6000)
Comprobar 'ventiladores: 6000 RPM en una laptop de 5000 de máximo es imposible y baja el %' ((Get-PctVentilador 85 4900 5000) -lt 85)
Comprobar 'ventiladores: 4300 de 5000 ya está en el objetivo' ((Get-PctVentilador 80 4300 5000) -eq 80)
Comprobar 'ventiladores: la misma lectura sube el % en la laptop de 7000' ((Get-PctVentilador 80 4300 7000) -gt 80)
Comprobar 'ventiladores: máximo con dos lecturas (60 % 4400, 85 % 6000 -> unas 6950)' ((Get-RpmMaximo 60 4400 85 6000) -eq 6950)
Comprobar 'ventiladores: máximo con una sola lectura' ((Get-RpmMaximo 0 0 85 4250) -eq 5000)
Comprobar 'ventiladores: sin lecturas no inventa un máximo' ((Get-RpmMaximo 60 0 85 0) -eq 0)
Comprobar 'ventiladores: la medida nunca pasa del 85 %' (($Script:PctMedida | Measure-Object -Maximum).Maximum -le 85)
Comprobar 'ventiladores: calibración vieja (RPM fijas) se vuelve a medir' (-not (Test-CalibracionVentiladores ([pscustomobject]@{ CPU = 80; GPU = 82; Objetivo = 6000 })))
Comprobar 'ventiladores: calibración nueva se usa' (Test-CalibracionVentiladores ([pscustomobject]@{ CPU = 80; GPU = 82; MaxCPU = 7000; MaxGPU = 6900 }))
$codMon = Get-Content (Join-Path $app 'Monitor.ps1') -Raw
Comprobar 'ventiladores: sin RPM fijas en el código' ($codMon -notmatch 'RpmObjetivo|-ge 3000' -and $codMon -notmatch '\$Script:Rpm(Min|Max)\s*=')
Comprobar 'el plan no promete 6000 RPM' (((Get-Content (Join-Path $app 'Plan.ps1') -Raw) -notmatch '6000 RPM'))
# Temperaturas
$intel = [pscustomobject]@{ Tipo = 'Laptop'; CPU = [pscustomobject]@{ Nombre = '13th Gen Intel(R) Core(TM) i5-13420H' } }
$amd = [pscustomobject]@{ Tipo = 'Laptop'; CPU = [pscustomobject]@{ Nombre = 'AMD Ryzen 7 7735HS with Radeon Graphics' } }
Comprobar 'procesador Intel: caliente desde 90 °C (90 % de 100)' ((Get-UmbralCalorCPU $intel) -eq 90)
Comprobar 'procesador AMD: caliente desde 86 °C (90 % de 95)' ((Get-UmbralCalorCPU $amd) -eq 86)
Comprobar 'procesador AMD: fresco por debajo de 76 °C' ((Get-UmbralFrescoCPU $amd) -eq 76)
Comprobar 'gráfica laptop que se frena a 87 °C: freno a 80 °C (como la A)' ((Get-FrenoTempGPU ([pscustomobject]@{ TempLimite = 87 }) $true).Grados -eq 80)
Comprobar 'gráfica laptop que se frena a 80 °C: freno más bajo, a 74 °C' ((Get-FrenoTempGPU ([pscustomobject]@{ TempLimite = 80 }) $true).Grados -eq 74)
Comprobar 'gráfica de sobremesa que se frena a 93 °C: freno a 84 °C' ((Get-FrenoTempGPU ([pscustomobject]@{ TempLimite = 93 }) $false).Grados -eq 84)
Comprobar 'gráfica sin dato: valor típico 80/83 °C' ((Get-FrenoTempGPU ([pscustomobject]@{ TempLimite = 0 }) $true).Grados -eq 80 -and (Get-FrenoTempGPU $null $false).Grados -eq 83)
$txtT = @('==============NVSMI LOG==============', 'GPU 00000000:01:00.0', '    Temperature', '        GPU Current Temp            : 45 C', '        GPU Slowdown Temp           : 87 C', '        GPU Max Operating Temp      : 105 C',
          'GPU 00000000:02:00.0', '        GPU Max Operating Temp      : 90 C', 'GPU 00000000:03:00.0', '        GPU Slowdown Temp           : N/A')
$tl = @(Get-TempsLimiteDeTexto $txtT)
Comprobar 'nvidia-smi: lee la temperatura de freno de cada gráfica' ($tl.Count -eq 3 -and $tl[0] -eq 87 -and $tl[1] -eq 90 -and $tl[2] -eq 0)
$acerT = Get-PerfilEquipo -Simulado (Join-Path $raiz 'pruebas\equipos\01-acer-nitro-v15-rtx4050.json')
$acerT.GPUJuego.TempLimite = 80
Comprobar 'el límite de la gráfica usa el freno de ESE equipo' ((Get-LimiteGPU $acerT 3 $null).FrenoC -eq 74)
$part = @(1..200 | ForEach-Object { [pscustomobject]@{ FPS = 60; CPU_C = 87; GPU_C = 70; Juego = 'X' } })
Comprobar 'partida: segundos calientes según el umbral de ese procesador' ((Resumir-Partida $part 86).CPU_seg90 -gt 0 -and (Resumir-Partida $part 90).CPU_seg90 -eq 0)
$lin = @(Get-LineasLimitesEquipo $acerT ([pscustomobject]@{ MaxCPU = 7000; MaxGPU = 6900 }))
Comprobar 'Settings muestra los límites de este equipo en %' (($lin -join ' ') -match '90 % de su máximo' -and ($lin -join ' ') -match '7000 RPM' -and ($lin -join ' ') -match '86 %')
# Claude: si se dejó abierto, el plan lo dice
$planSinClaude = New-PlanOptimizacion -Perfil $acerT -Config ([pscustomobject]@{ PantallaExterna = 'auto'; CerrarClaude = $false; Ventiladores = $true; TeclaMonitor = ''; RTSSFueraEpic = $false; PantallaJuegos = @() })
Comprobar 'plan: avisa que Claude se queda abierto y dónde cambiarlo' ((@($planSinClaude.Acciones | ForEach-Object { $_.Texto }) -join ' ') -match 'Claude se queda abierto')
Comprobar 'Claude se cierra por defecto' ((Leer-Config).CerrarClaude -eq $true)

Write-Host '0.1.21) Copilot y otras IA en segundo plano'
Comprobar 'Copilot cuenta como IA' (Es-ProcesoIA 'Copilot' 'C:\Program Files\WindowsApps\Microsoft.Copilot_1.25.0_x64__8wekyb3d8bbwe\Copilot.exe')
Comprobar 'Copilot de la Tienda con otro nombre de proceso también' (Es-ProcesoIA 'CopilotApp' 'C:\Program Files\WindowsApps\Microsoft.Copilot_1.25.0_x64__8wekyb3d8bbwe\CopilotApp.exe')
Comprobar 'ChatGPT, Perplexity y Ollama cuentan como IA' ((Es-ProcesoIA 'ChatGPT' 'C:\Program Files\WindowsApps\OpenAI.ChatGPT-Desktop_1.0_x64__2p2nqsd0c76g0\app\ChatGPT.exe') -and (Es-ProcesoIA 'Perplexity' 'C:\Users\X\AppData\Local\Programs\Perplexity\Perplexity.exe') -and (Es-ProcesoIA 'ollama app' 'C:\Users\X\AppData\Local\Programs\Ollama\ollama app.exe') -and (Es-ProcesoIA 'ollama_llama_server' ''))
Comprobar 'Claude no entra en la lista de IA (tiene su propia opción)' (-not (Es-ProcesoIA 'claude' 'C:\Program Files\WindowsApps\Claude_1.0.0_x64__pzs8sxrjxfjjc\app\claude.exe'))
Comprobar 'las ventanas web de una IA no se tocan por la carpeta (msedgewebview2)' (-not (Es-ProcesoIA 'msedgewebview2' 'C:\Program Files\WindowsApps\Microsoft.Copilot_1.25.0_x64__8wekyb3d8bbwe\msedgewebview2.exe'))
Comprobar 'nada de los juegos, de Windows ni lanzadores cuenta como IA' (-not (Es-ProcesoIA 'Gemini' 'D:\Games\Gemini\Gemini.exe') -and -not (Es-ProcesoIA 'steam' '') -and -not (Es-ProcesoIA 'SearchHost' 'C:\Windows\SystemApps\SearchHost.exe') -and -not (Es-ProcesoIA 'OneDrive' 'C:\Program Files\Microsoft OneDrive\OneDrive.exe') -and -not (Es-ProcesoIA '' ''))
$cerrar21 = @(Get-ListaACerrar ([pscustomobject]@{ CerrarRadeon = $true }) @())
Comprobar 'se cierran actualizadores y fondos animados' ((@('GoogleUpdate','MicrosoftEdgeUpdate','AdobeARM','wallpaper64','Lively','Rainmeter') | Where-Object { $cerrar21 -notcontains $_ }).Count -eq 0)
Comprobar 'Epic, Steam, Defender, NVIDIA y las consolas nunca se cierran' ((@('EpicGamesLauncher','steam','MsMpEng','nvcontainer','cmd','powershell') | Where-Object { $cerrar21 -contains $_ }).Count -eq 0)
Comprobar 'lo que se vuelve a abrir solo se revisa, sin los widgets' (((Get-Relanzados @('Copilot','Widgets','RadeonSoftware','Copilot') $Script:RelanzaWindows) -join ',') -eq 'Copilot,RadeonSoftware')
$codC = Get-Content (Join-Path $app 'Cierre.ps1') -Raw
Comprobar 'Boost cierra las IA y revisa lo que se reabre solo' ($codC -match 'Es-ProcesoIA \$_\.ProcessName' -and $codC -match 'se volvió a abrir solo')
Comprobar 'el plan dice que cierra Copilot y otras IA' (((Accion (New-PlanOptimizacion -Perfil $acerT) 'CerrarApps').Texto) -match 'Copilot y otras IA')


# ---------- 0.1.22) Epic y Steam: se cierra el lanzador que el juego no usa ----------
Comprobar 'tienda del juego: Steam' ((Get-TiendaDelJuego 'D:\SteamLibrary\steamapps\common\PBZ\pbz.exe' @()) -eq 'steam')
Comprobar 'tienda del juego: Epic en su carpeta de siempre' ((Get-TiendaDelJuego 'C:\Program Files\Epic Games\Fortnite\FortniteClient-Win64-Shipping.exe' @()) -eq 'EpicGamesLauncher')
Comprobar 'tienda del juego: Epic en una carpeta elegida' ((Get-TiendaDelJuego 'E:\Juegos\Fortnite\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe' @('E:\Juegos\Fortnite')) -eq 'EpicGamesLauncher')
Comprobar 'tienda del juego: carpeta parecida no cuenta' ($null -eq (Get-TiendaDelJuego 'E:\Juegos\FortniteMods\x.exe' @('E:\Juegos\Fortnite')))
Comprobar 'Epic en carpeta elegida cierra Steam' ((Get-TiendaSobrante 'E:\Juegos\Fortnite\f.exe' @() @('E:\Juegos\Fortnite')) -eq 'steam')
Comprobar 'dos juegos, uno de cada tienda: no se cierra ninguna' ($null -eq (Get-TiendaSobrante 'E:\Juegos\Fortnite\f.exe' @('C:\Steam\steamapps\common\PBZ\pbz.exe') @('E:\Juegos\Fortnite')))
$codReg = Get-Content (Join-Path $raiz 'app\Registrador.ps1') -Raw
Comprobar 'el registrador reconoce la tienda del juego' ($codReg -match 'Get-TiendaDelJuego')
$codAcc = Get-Content (Join-Path $raiz 'app\Acciones.ps1') -Raw
Comprobar 'Game Mode Recovery devuelve la prioridad del lanzador' ($codAcc -match '\$d\.Prioridades')
Comprobar 'el registrador recibe las carpetas de Epic' ($codAcc -match 'CarpetasEpic')
Comprobar 'el plan explica lo de Epic y Steam' ((Accion (New-PlanOptimizacion -Perfil $acerT) 'Registrador').Texto -match 'lanzador que el juego no usa')


# ---------- 0.1.23) Si Boost se cierra de golpe ----------
$jx = Join-Path $datos 'corte-prueba.json'
Guardar-Json $jx ([pscustomobject]@{ N = 1 })
Comprobar 'guardar json la primera vez: sin copia .bak ni .tmp' ((Test-Path $jx) -and -not (Test-Path "$jx.tmp"))
Guardar-Json $jx ([pscustomobject]@{ N = 2 })
Comprobar 'guardar json otra vez: deja la versión anterior en .bak' ((Leer-Json $jx).N -eq 2 -and (Leer-JsonDe "$jx.bak").N -eq 1 -and -not (Test-Path "$jx.tmp"))
[IO.File]::WriteAllText($jx, '{"N": 3, "Cambios": [')
Comprobar 'json a medias: se lee la copia anterior' ((Leer-Json $jx).N -eq 1)
Remove-Item $jx -Force
Comprobar 'json borrado: no revive desde la copia' ($null -eq (Leer-Json $jx))
Remove-Item "$jx.bak" -Force -ErrorAction SilentlyContinue
Comprobar 'activación sin marca (diario viejo): completa' ((Get-EstadoActivacion ([pscustomobject]@{ Inicio = (Get-Date).ToString('s') })) -eq 'Completa')
Comprobar 'activación terminada: completa' ((Get-EstadoActivacion ([pscustomobject]@{ Completo = $true; Proceso = $PID; Inicio = (Get-Date).ToString('s') })) -eq 'Completa')
Comprobar 'activación sin terminar y su proceso ya no existe: cortada' ((Get-EstadoActivacion ([pscustomobject]@{ Completo = $false; Proceso = 999999; Inicio = (Get-Date).ToString('s') })) -eq 'Cortada')
# (aquí PowerShell corre como 'dotnet' en Linux: se espera EnCurso solo si el proceso se llama powershell o pwsh)
$esperado = if ((Get-Process -Id $PID).ProcessName -match '^(powershell|pwsh)$') { 'EnCurso' } else { 'Cortada' }
Comprobar 'activación sin terminar y su proceso sigue: en curso' ((Get-EstadoActivacion ([pscustomobject]@{ Completo = $false; Proceso = $PID; Inicio = (Get-Date).AddSeconds(30).ToString('s') })) -eq $esperado)
Comprobar 'proceso con el mismo número pero empezado después: cortada' ((Get-EstadoActivacion ([pscustomobject]@{ Completo = $false; Proceso = $PID; Inicio = (Get-Date).AddHours(-3).ToString('s') })) -eq 'Cortada')
$ix = Join-Path $datos 'corte-prueba.ini'
[IO.File]::WriteAllText($ix, "a=1`r`nFullscreenMode=1")
Guardar-TextoIni $ix @('a=1', 'FullscreenMode=0') (New-Object Text.UTF8Encoding($false))
Comprobar 'ini del juego: se reemplaza entero y sin archivo temporal' (([IO.File]::ReadAllText($ix)) -eq "a=1`r`nFullscreenMode=0" -and -not (Test-Path "$ix.mjb-tmp"))
Remove-Item $ix -Force
$codCie = Get-Content (Join-Path $raiz 'app\Cierre.ps1') -Raw
Comprobar 'programas cerrados: se anotan desde el principio y tras cada cierre' ($codCie -match "Anotar-Cambio \`$Diario 'AppsCerradas' \`$registroApps" -and $codCie -match 'guardarParcial')
$codMJ = Get-Content (Join-Path $raiz 'app\ModoJuego.ps1') -Raw
$codRP = Get-Content (Join-Path $raiz 'app\RestaurarPC.ps1') -Raw
Comprobar 'Boost avisa si la activación anterior se cortó' ($codMJ -match "'Cortada'" -and $codMJ -match 'no terminó')
Comprobar 'Recovery espera si Boost se está activando' ($codRP -match "'EnCurso'")
$Script:SoloPrueba = $true
$dP = Iniciar-Diario 1 ([pscustomobject]@{ ResumenEquipo = 'prueba' })
Comprobar 'diario nuevo empieza sin terminar y con su proceso' (($dP.Completo -eq $false) -and ($dP.Proceso -eq $PID))
Cerrar-Diario
$Script:SoloPrueba = $false

# ---------- 0.1.23) Fortnite en ventana: el foco del juego ----------
$ahora = Get-Date
$fo = Nuevo-Foco 4321 $ahora
Comprobar 'foco: el juego sigue delante, no se toca' (-not (Paso-Foco $fo 4321 'FortniteClient-Win64-Shipping' $ahora.AddSeconds(2)))
Comprobar 'foco: Steam se lo quitó, se le devuelve' (Paso-Foco $fo 900 'steamwebhelper' $ahora.AddSeconds(3))
Comprobar 'foco: nadie delante (ventana cerrada), se le devuelve' (Paso-Foco $fo 0 '' $ahora.AddSeconds(4))
Comprobar 'foco: como mucho 2 veces' (-not (Paso-Foco $fo 900 'steam' $ahora.AddSeconds(5)))
$fo = Nuevo-Foco 4321 $ahora
Comprobar 'foco: el jugador cambió a otra app, no se toca' (-not (Paso-Foco $fo 77 'Discord' $ahora.AddSeconds(3)))
Comprobar 'foco: y después tampoco, aunque salga el escritorio' (-not (Paso-Foco $fo 0 'explorer' $ahora.AddSeconds(6)))
$fo = Nuevo-Foco 4321 $ahora
Comprobar 'foco: pasados 20 s ya no se vigila' (-not (Paso-Foco $fo 900 'steam' $ahora.AddSeconds(25)))
Comprobar 'foco: sin vigilancia no hace nada' (-not (Paso-Foco $null 900 'steam' $ahora))
Comprobar 'código nativo: incluye el foco de ventanas' ((Get-CodigoNativo) -match 'class Foco' -and (Get-CodigoNativo) -match 'SetForegroundWindow')
$codReg2 = Get-Content (Join-Path $raiz 'app\Registrador.ps1') -Raw
Comprobar 'la tienda sobrante se cierra 45 s después de detectar el juego' ($codReg2 -match 'Paso-Vigilante \$vigilanteTienda \$rutaJ 45' -and $codReg2 -match 'function Cerrar-TiendaSobrante')
Comprobar 'al detectar el juego ya no se cierra la tienda (solo prioridad, gráfica y bajar la suya)' (($codReg2 -split 'function Cerrar-TiendaSobrante')[0] -notmatch "'-shutdown'")
Comprobar 'solo se vigila el foco si el juego estaba delante' ($codReg2 -match 'if \(\$delante\.Pid -eq \[int\]\$Juego\.Pid\) \{ \$Script:FocoJuego = Nuevo-Foco')
Comprobar 'Adrenalin: también se cierra cncmd y no se reabre a mano' ($Script:ProgramasRadeon -contains 'cncmd' -and $Script:NoReabrir -contains 'cncmd')

# ---------- 0.1.24) Recovery sin Boost activo ----------
$codRP2 = Get-Content (Join-Path $raiz 'app\RestaurarPC.ps1') -Raw
Comprobar 'Recovery sin Boost activo: dice "No hay nada que recuperar" desde el principio' ($Script:TextoNadaQueRecuperar -eq 'No hay nada que recuperar' -and $codRP2 -match 'else \{ \$Script:TextoNadaQueRecuperar \}')
Comprobar 'Recovery sin Boost activo: no muestra "Deshaciendo los cambios"' ($codRP2 -match "if \(\`$diario -or \`$pendientes\.Count -gt 0\) \{\s*Poner-Estado \`$v 'Deshaciendo los cambios\.\.\.'")
Comprobar 'Recovery sin Boost activo: mantiene Cerrar y el cierre automático' ($codRP2 -match 'Terminar-Ventana \$v')
$linNada = @(Get-LineasFinalRestauracion @([pscustomobject]@{ Tipo = 'Nada'; Ok = $true; Texto = $Script:TextoNadaQueRecuperar }) $null $null)
Comprobar 'Recovery sin Boost activo: una sola línea clara, sin "deshacer"' (@($linNada | Where-Object { $_.Texto }).Count -eq 1 -and ($linNada.Texto -join ' ') -notmatch 'deshacer')
$Script:SoloPrueba = $true
$rNada = @(Restaurar-Todo -Prueba)
$Script:SoloPrueba = $false
Comprobar 'Restaurar-Todo sin diario: "No hay nada que recuperar"' ($rNada.Count -eq 1 -and $rNada[0].Tipo -eq 'Nada' -and $rNada[0].Texto -eq 'No hay nada que recuperar')

# ---------- 0.1.25) Apps nuevas, Enlace Móvil, WebAdvisor, pantalla desconectada, logros ----------
$funcs = @{}; $dupl = @()
foreach ($f in Get-ChildItem $app -Filter *.ps1) {
    foreach ($mm in [regex]::Matches((Get-Content $f.FullName -Raw), '(?m)^function ([A-Za-z0-9_-]+)')) {
        $fn = $mm.Groups[1].Value
        if ($funcs.ContainsKey($fn)) { $dupl += "$fn ($($funcs[$fn]) y $($f.Name))" } else { $funcs[$fn] = $f.Name }
    }
}
Comprobar 'ninguna función repetida entre módulos (la última cargada pisaría a la otra)' ($dupl.Count -eq 0) ($dupl -join '; ')
$lv = Leer-ValorRegistro 'HKCU:\Software\NoExiste-MJB' 'Nada'
Comprobar 'Leer-ValorRegistro de Acciones dice si el valor existía (Restaurar lo devuelve, no lo borra)' ($null -ne $lv -and $lv.PSObject.Properties.Name -contains 'Existia' -and -not $lv.Existia)
$cerrar25 = @(Get-ListaACerrar ([pscustomobject]@{ CerrarRadeon = $false }) @())
Comprobar 'se cierran el monitor de experiencia de Acer y el actualizador de apps' ($cerrar25 -contains 'AppMonitorPlugIn' -and $cerrar25 -contains 'HostAppServiceUpdater')
Comprobar 'esos dos no se reabren al restaurar' ($Script:NoReabrir -contains 'AppMonitorPlugIn' -and $Script:NoReabrir -contains 'HostAppServiceUpdater')
Comprobar 'el navegador interno del panel de Acer se cierra' (Debe-CerrarPorRuta 'CefSharp.BrowserSubprocess' 'C:\Program Files\Acer\QuickPanel\OSD\CefSharp.BrowserSubprocess.exe')
Comprobar 'CefSharp de otros programas o juegos no se toca' (-not (Debe-CerrarPorRuta 'CefSharp.BrowserSubprocess' 'C:\Program Files\OtraApp\CefSharp.BrowserSubprocess.exe') -and -not (Debe-CerrarPorRuta 'CefSharp.BrowserSubprocess' 'D:\Epic Games\Acer\CefSharp.BrowserSubprocess.exe') -and -not (Debe-CerrarPorRuta 'CefSharp.BrowserSubprocess' '') -and -not (Debe-CerrarPorRuta 'NitroSense' 'C:\Program Files\Acer\NitroSense\NitroSense.exe'))
$rean = @($Script:Registro.Reanudar)
Comprobar 'Enlace Móvil: se apaga "Reanudar en este PC" solo si la clave existe' ($rean.Count -eq 1 -and $rean[0].Nombre -eq 'IsResumeAllowed' -and $rean[0].Valor -eq 0 -and $rean[0].SoloSiExiste -and $rean[0].Ruta -match 'CrossDeviceResume\\Configuration$')
$dR = [pscustomobject]@{ Cambios = @() }
[void](Aplicar-AjustesWindows -Accion $null -Diario $dR -Perfil $null -Prueba)
Comprobar 'Ajustes de Windows anota también "Reanudar" en el diario' (@($dR.Cambios | Where-Object { $_.Tipo -eq 'Registro' -and $_.Datos.Grupo -eq 'Reanudar' }).Count -eq 1)
$codAcc = Get-Content (Join-Path $raiz 'app\Acciones.ps1') -Raw
Comprobar 'Recovery nombra "Reanudar en este PC" al devolverlo' ($codAcc -match "'Reanudar' \{ 'Reanudar en este PC \(Enlace Móvil\)' \}")
Comprobar 'McAfee WebAdvisor se pausa mientras juegas (si está)' ($Script:ServiciosPausables -contains 'McAfee WebAdvisor' -and $codAcc -match 'Get-Service -DisplayName \$n')
Comprobar 'texto de servicios: WebAdvisor y telemetría' ((Get-TextoServicios @('DiagTrack','McAfee WebAdvisor')) -eq 'Servicios: telemetría y búsqueda de Windows, McAfee WebAdvisor')
Comprobar 'texto de servicios: ninguno' ((Get-TextoServicios @()) -eq 'Servicios: no se había pausado ninguno')
$guard = @([pscustomobject]@{ Ruta = 'A'; Nombre = 'Laptop'; Ancho = 1920; Alto = 1080; Hz = 144 }, [pscustomobject]@{ Ruta = 'B'; Nombre = 'TV Samsung'; Ancho = 1920; Alto = 1080; Hz = 60 })
Comprobar 'pantalla faltante al restaurar: se nombra' (((Get-PantallasFaltantes $guard @($guard[0])) -join ',') -eq 'TV Samsung')
Comprobar 'sin pantallas faltantes: lista vacía' (@(Get-PantallasFaltantes $guard $guard).Count -eq 0)
$datP = [pscustomobject]@{ TopologiaAntes = 4; Modos = $guard }
Comprobar 'pantallas como antes: misma disposición, resolución y Hz' (Test-PantallasComoAntes $datP 4 $guard)
Comprobar 'pantallas no como antes: otra disposición' (-not (Test-PantallasComoAntes $datP 8 $guard))
Comprobar 'pantallas no como antes: otra frecuencia' (-not (Test-PantallasComoAntes $datP 4 @($guard[0], [pscustomobject]@{ Ruta = 'B'; Ancho = 1920; Alto = 1080; Hz = 30 })))
Comprobar 'Recovery no mueve los iconos si falta una pantalla y guarda el diario' ($codAcc -match 'if \(\$pantallaFaltante\) \{ \$ok = \$false' -and $codAcc -match 'Get-PantallasFaltantes')
Comprobar 'los pasos que fallan al restaurar quedan como error en el registro' ($codAcc -match "\`$\(if \(\`$ok\) \{ 'info' \} else \{ 'error' \}\)")
$vp = Nuevo-VigilaPantalla
$evs = @(foreach ($pr in @($true, $false, $false, $false, $true, $true, $true)) { Paso-VigilaPantalla $vp $pr })
Comprobar 'pantalla de juego: perdida tras 2 revisiones sin ella y vuelta tras 2 con ella' (($evs -join ',') -eq ',,perdida,,,vuelta,')
$vp = Nuevo-VigilaPantalla
Comprobar 'pantalla de juego: un parpadeo de una revisión no cuenta' ((@(foreach ($pr in @($false, $true, $false, $true)) { Paso-VigilaPantalla $vp $pr }) -join '') -eq '')
$vp = Nuevo-VigilaPantalla
$evs = @(foreach ($i in 1..20) { Paso-VigilaPantalla $vp $false; Paso-VigilaPantalla $vp $false; Paso-VigilaPantalla $vp $true; Paso-VigilaPantalla $vp $true })
Comprobar 'pantalla de juego: si va y viene, como mucho 6 cambios' (@($evs | Where-Object { $_ }).Count -eq 6)
$codReg3 = Get-Content (Join-Path $raiz 'app\Registrador.ps1') -Raw
$codPan = Get-Content (Join-Path $raiz 'app\Pantallas.ps1') -Raw
Comprobar 'el registrador vigila la pantalla de juego y carga Pantallas.ps1' ($codReg3 -match "Pantallas\.ps1" -and $codReg3 -match 'Revisar-PantallaJuego' -and $codReg3 -match 'Poner-Topologia 8' -and $codReg3 -match 'Poner-Topologia 1')
Comprobar 'Boost guarda la pantalla de juego y Recovery la borra' ($codPan -match "Guardar-Json \(Get-RutaDatos 'pantalla-juego\.json'\)" -and $codPan -match "Remove-Item \(Get-RutaDatos 'pantalla-juego\.json'\)")
Comprobar 'logros (0.1.29): a la tienda del juego no se le baja prioridad ni memoria, sea cual sea' ($codReg3 -notmatch "PriorityClass = 'BelowNormal'" -and $codReg3 -notmatch 'EmptyWorkingSet' -and $codReg3 -match 'se deja con su prioridad y memoria normales')
Comprobar 'logros (0.1.29): con un juego de Steam, su ayudante web vuelve a prioridad normal' ($codReg3 -match "Devolver-PrioridadAyudantes 'steamwebhelper'" -and (Get-Command Devolver-PrioridadAyudantes -ErrorAction SilentlyContinue))
$codCie30 = Get-Content (Join-Path $raiz 'app\Cierre.ps1') -Raw
$codAcc30 = Get-Content (Join-Path $raiz 'app\Acciones.ps1') -Raw
Comprobar 'logros (0.1.30): las superposiciones de Epic, Steam, EA y Xbox están en la lista' (@('EOSOverlayRenderer-Win64-Shipping','GameOverlayUI','IGOProxy64','GameBar' | Where-Object { $Script:Superposiciones -notcontains $_ }).Count -eq 0)
Comprobar 'logros (0.1.32): UplayWebCore ya no sube (tiene procesos de gráfica que compiten con el juego)' ($Script:Superposiciones -notcontains 'UplayWebCore')
Comprobar 'logros (0.1.30): ninguna superposición se cierra ni baja de prioridad' (@($Script:Superposiciones | Where-Object { ($Script:ProgramasACerrar -contains $_) -or ($Script:PrioridadBaja -contains $_) -or (($Script:NoCerrar -notcontains $_) -and ($_ -notmatch '^EOS')) }).Count -eq 0)
Comprobar 'logros (0.1.32): Recovery ya no pone a normal superposiciones que no subió Boost' ($codAcc30 -notmatch 'Devolver-Superposiciones')
Comprobar 'logros (0.1.33): el juego ya no se pone en prioridad alta' ($codReg3 -notmatch "PriorityClass = 'High'" -and $codReg3 -match 'Boost no le cambia la prioridad')
Comprobar 'logros (0.1.33): ya no se cambia la prioridad de ninguna superposición' (-not (Get-Command Subir-Superposiciones -ErrorAction SilentlyContinue) -and $codReg3 -notmatch 'Subir-Superposiciones')
Comprobar 'logros (0.1.33): lo que dejó anotado una versión anterior se sigue devolviendo al parar y con Recovery' ($codReg3 -match 'Bajar-Superposiciones \$cambiosJuego' -and $codAcc30 -match 'Como-Arreglo \$d\.Prioridades')
Comprobar 'logros (0.1.33): el plan ya no promete prioridad alta' ((Get-Content (Join-Path $raiz 'app\Plan.ps1') -Raw) -notmatch 'prioridad alta, gráfica dedicada')
Comprobar 'cierre (0.1.34): más navegadores y el Reproductor clásico se cierran como al pulsar la X y vuelven con Recovery' ((@('floorp','librewolf','waterfox','thorium','wmplayer','msedge' | Where-Object { $Script:NavegadoresACerrar -notcontains $_ }).Count -eq 0) -and $Script:NoReabrir -notcontains 'wmplayer')
Comprobar 'cierre (0.1.34): el Reproductor multimedia nuevo se cierra y Recovery lo reabre' ((Get-ListaACerrar $null @()) -contains 'Microsoft.Media.Player' -and $Script:NoReabrir -notcontains 'Microsoft.Media.Player')
Comprobar 'cierre (0.1.34): no se cierra nada que dibuje logros ni el WebView de los lanzadores' (@('msedgewebview2','EpicWebHelper','steamwebhelper','EOSOverlayRenderer-Win64-Shipping','GameOverlayUI','GameBar' | Where-Object { ($Script:ProgramasACerrar -contains $_) -or ($Script:NavegadoresACerrar -contains $_) -or ($Script:IAsACerrar -contains $_) }).Count -eq 0)
Comprobar 'cierre (0.1.34): nombres cortos que puede usar un juego o su lanzador no están en la lista (arc, zen)' ($Script:NavegadoresACerrar -notcontains 'arc' -and $Script:NavegadoresACerrar -notcontains 'zen')
$pNav = [pscustomobject]@{ Path = 'C:\Program Files\Thorium\thorium.exe'; MainWindowHandle = [IntPtr]1 }
$pJuego = [pscustomobject]@{ Path = 'D:\Games\Algo\thorium.exe'; MainWindowHandle = [IntPtr]::Zero }
$pSteam = [pscustomobject]@{ Path = 'C:\Program Files (x86)\Steam\steamapps\common\X\waterfox.exe'; MainWindowHandle = [IntPtr]1 }
$pSinRuta = [pscustomobject]@{ Path = $null; MainWindowHandle = [IntPtr]1 }
$qf = @(Quitar-DeCarpetasJuegos @($pNav, $pJuego, $pSteam, $pSinRuta))
Comprobar 'cierre (0.1.34): un programa en una carpeta de juegos con el mismo nombre que un navegador nunca se toca' ($qf.Count -eq 2 -and $qf -contains $pNav -and $qf -contains $pSinRuta -and @(Quitar-DeCarpetasJuegos $null).Count -eq 0)
$Script:RutaPorProceso = @{}
$pA = [pscustomobject]@{ Id = 70001; Path = 'D:\Games\Algo\floorp.exe'; MainWindowHandle = [IntPtr]::Zero }
$pB = [pscustomobject]@{ Id = 70002; Path = 'C:\Program Files\Floorp\floorp.exe'; MainWindowHandle = [IntPtr]1 }
$q1 = @(Quitar-DeCarpetasJuegos @($pA, $pB)); $pA.Path = 'C:\otra\floorp.exe'; $q2 = @(Quitar-DeCarpetasJuegos @($pA, $pB))
Comprobar 'cierre (0.1.34): la ruta de cada proceso se lee una vez y se recuerda por su Id' ($q1.Count -eq 1 -and $q2.Count -eq 1 -and $q2[0] -eq $pB -and $Script:RutaPorProceso['70001|'] -match 'Games')
$Script:RutaPorProceso = @{}
$codCie34 = Get-Content (Join-Path $raiz 'app\Cierre.ps1') -Raw
$bucle34 = [regex]::Match($codCie34, '(?s)# 2\) Navegadores y documentos.*?# 3\)').Value
$seccion34 = [regex]::Match($codCie34, '(?s)# 1\) Programas de fondo.*?# 3\)').Value + [regex]::Match($codCie34, '(?s)# 4b\).*?# 5\)').Value
Comprobar 'cierre (0.1.34): al cerrar (programas de fondo, IA, navegadores y lo que vuelve solo) nunca se toca un proceso de una carpeta de juegos, y Recovery no lo confunde con el programa' ($codCie34 -match '\$vivos = \{ param\(\$n\) @\(Quitar-DeCarpetasJuegos \(& \$deEsteUsuario \$n\)\) \}' -and ([regex]::Matches($seccion34, '& \$deEsteUsuario \$n')).Count -eq 0 -and ([regex]::Matches($seccion34, '& \$vivos \$n')).Count -ge 8 -and $codCie34 -match '\$esperarSalida = \{[^\r\n]*& \$vivos \$n' -and $codCie34 -match 'Quitar-DeCarpetasJuegos \(Get-Process -Name \$a\.Nombre')
Comprobar 'cierre (0.1.34): la coautoría de OneDrive no se cierra (Office podría tener documentos abiertos)' ($Script:ProgramasACerrar -notcontains 'FileCoAuth')
$jcReal = Get-RutaDatos 'juego-cambios.json'
$jcCopia = $null; if (Test-Path $jcReal) { $jcCopia = Get-Content $jcReal -Raw }
Guardar-Json $jcReal ([pscustomobject]@{ Gpu = @(); Tiendas = @(); Prioridades = @([pscustomobject]@{ Id = 999997; Nombre = 'GameBar'; Antes = 'Normal' }) })
$Script:FalloCambiosJuego = $false
[void](Restaurar-CambiosJuego)
Comprobar 'logros (0.1.33): Recovery con una prioridad anotada de un proceso que ya no existe la da por hecha y borra el archivo' (-not $Script:FalloCambiosJuego -and -not (Test-Path $jcReal))
if ($jcCopia) { Set-Content -Path $jcReal -Value $jcCopia -NoNewline }
Comprobar 'logros (0.1.33): al activar, lo que quedó de una partida anterior se deshace con Restaurar-CambiosJuego' ($codAcc30 -match "Test-Path \(Get-RutaDatos 'juego-cambios\.json'\)\)\) \{ try \{ \[void\]\(Restaurar-CambiosJuego\)")
$archJC = Join-Path ([IO.Path]::GetTempPath()) ('jc-' + [guid]::NewGuid().ToString('N') + '.json')
Guardar-Json $archJC ([pscustomobject]@{ Gpu = @(); Tiendas = @(); Prioridades = @([pscustomobject]@{ Id = 999999; Nombre = 'GameBar'; Antes = 'Normal' }, [pscustomobject]@{ Id = 999998; Nombre = 'steam'; Antes = 'Normal' }) })
Bajar-Superposiciones $archJC
$djc = Leer-Json $archJC
Comprobar 'logros (0.1.32): al bajar las superposiciones se quitan solo las suyas de la lista' (@(Como-Arreglo $djc.Prioridades).Count -eq 1 -and @(Como-Arreglo $djc.Prioridades)[0].Nombre -eq 'steam')
Remove-Item $archJC -ErrorAction SilentlyContinue
Comprobar 'ventana (0.1.32): Quick Share se cierra al activar y Recovery lo vuelve a abrir' ($Script:ProgramasACerrar -contains 'NearbyShare' -and $Script:NoReabrir -notcontains 'NearbyShare' -and $Script:NoReabrir -notcontains 'nearby_share')
Comprobar 'ventana (0.1.32): ya no se cierra nada a mitad de partida (Recovery no podría reabrirlo con seguridad)' (-not (Get-Command Cerrar-Emergentes -ErrorAction SilentlyContinue) -and $codReg3 -notmatch 'Emergentes')
Comprobar 'registrador (0.1.32): si Recovery pidió parar, no cambia nada más en esa vuelta' ($codReg3 -match '(?s)Leer-Muestra \$smi\s+if \(Test-Path \$alto\) \{ break \}')
Comprobar 'logros (0.1.32): Game Bar sigue fuera de la lista de cierre' ((Get-ListaACerrar $null @()) -notcontains 'GameBar' -and $Script:ProgramasACerrar -notcontains 'GameBar')
$codTel32 = Get-Content (Join-Path $raiz 'app\Telemetria.ps1') -Raw
Comprobar 'logros (0.1.32): las superposiciones nunca cuentan como juego medido' ($codTel32 -match 'GameBar\|GameBarFTServer\|GameOverlayUI\|IGOProxy64\|IGOProxy\|EOSOverlayRenderer')
Comprobar 'registrador (0.1.32): con la orden de parar no ayuda al juego ni cierra la tienda' ($codReg3 -match 'Paso-Vigilante \$vigilante \$rutaJ\) -and -not \(Test-Path \$alto\)' -and $codReg3 -match 'Paso-Vigilante \$vigilanteTienda \$rutaJ 45\) -and -not \(Test-Path \$alto\)')
Comprobar 'Recovery (0.1.32): una prioridad que no se pudo devolver deja el paso en pendientes' ($codAcc30 -match 'FalloCambiosJuego\) \{ \$ok = \$false' -and $codAcc30 -match 'Prioridades = @\(\$fallidas\)')

# ---------- 0.1.26) Recovery nunca deja Boost trabado; pantallas en "solo segunda pantalla" ----------
$Script:SoloPrueba = $true
Remove-Item (Get-RutaPendientes) -ErrorAction SilentlyContinue
Guardar-Json (Get-RutaDiario) ([pscustomobject]@{ Inicio = (Get-Date).ToString('s'); Nivel = 2; Completo = $true; Cambios = @([pscustomobject]@{ Tipo = 'PruebaVacia'; Datos = $null }, [pscustomobject]@{ Tipo = 'Monitor'; Datos = [pscustomobject]@{ Abierto = $false } }) })
$r126 = @(Restaurar-Todo)
Comprobar 'Recovery con un paso fallido cierra el diario igual' (-not (Test-Path (Get-RutaDiario)))
Comprobar 'el paso fallido queda en pendientes' ((@(Leer-Pendientes) | ForEach-Object { $_.Tipo }) -join ',' -eq 'Monitor')
Comprobar 'el paso fallido se muestra en rojo' (@($r126 | Where-Object { -not $_.Ok }).Count -eq 1)
$r126b = @(Restaurar-Todo)
Comprobar 'sin Boost activo, Recovery reintenta lo pendiente' ($r126b.Count -eq 1 -and $r126b[0].Tipo -eq 'Monitor')
Guardar-Json (Get-RutaDiario) ([pscustomobject]@{ Inicio = (Get-Date).ToString('s'); Nivel = 2; Completo = $true; Cambios = @([pscustomobject]@{ Tipo = 'PruebaNueva'; Datos = $null }) })
$r126c = @(Restaurar-Todo)
Comprobar 'primero lo de esta sesión y después lo pendiente de antes' ((($r126c | ForEach-Object { $_.Tipo }) -join ',') -eq 'PruebaNueva,Monitor')
Guardar-Pendientes @([pscustomobject]@{ Tipo = 'PruebaVacia'; Datos = $null })
$r126d = @(Restaurar-Todo)
Comprobar 'cuando lo pendiente sale bien, se borra pendientes' (-not (Test-Path (Get-RutaPendientes)) -and $r126d[0].Ok)
$rN = @(Restaurar-Todo)
Comprobar 'sin diario ni pendientes: "No hay nada que recuperar"' ($rN.Count -eq 1 -and $rN[0].Tipo -eq 'Nada')
$Script:SoloPrueba = $false
$codAcc6 = Get-Content (Join-Path $raiz 'app\Acciones.ps1') -Raw
$codRP6 = Get-Content (Join-Path $raiz 'app\RestaurarPC.ps1') -Raw
$codMJ6 = Get-Content (Join-Path $raiz 'app\ModoJuego.ps1') -Raw
Comprobar 'Recovery vuelve a la disposición de antes antes de buscar pantallas faltantes' ($codAcc6 -match 'Poner-Topologia \$antesT\); Esperar 4000' -and $codAcc6.IndexOf('Poner-Topologia $antesT') -lt $codAcc6.IndexOf('Dejar-ImagenVisible'))
Comprobar 'si una pantalla falta de verdad, la imagen queda en la laptop' ($codAcc6 -match 'Dejar-ImagenVisible' -and (Get-Command Dejar-ImagenVisible -ErrorAction SilentlyContinue))
Comprobar 'Recovery abre también solo con pendientes y pide permiso si hace falta' ($codRP6 -match 'Leer-Pendientes' -and $codRP6 -match '\$pendientes \| Where-Object' -and $codRP6 -match 'quedó pendiente')
Comprobar 'cada partida se aprende una sola vez' ($codRP6 -match 'Partida-YaAprendida' -and (Partida-YaAprendida ([pscustomobject]@{ UltimaPartida = 'partida-1.csv' }) 'partida-1.csv') -and -not (Partida-YaAprendida ([pscustomobject]@{ UltimaPartida = 'partida-1.csv' }) 'partida-2.csv') -and -not (Partida-YaAprendida $null 'partida-1.csv'))
Comprobar 'Boost activo ofrece deshacerlo ahí mismo' ($codMJ6 -match 'Abrir-Recovery' -and $codMJ6 -match 'Quieres deshacerlo ahora' -and (Get-Command Abrir-Recovery -ErrorAction SilentlyContinue))
$linPend = @(Get-LineasFinalRestauracion @([pscustomobject]@{ Tipo = 'Monitor'; Ok = $false; Texto = 'x' }) $null $null)
Comprobar 'con pendientes, Recovery dice que Boost ya se puede usar' (($linPend.Texto -join ' ') -match 'Ya puedes volver a usar Game Mode Boost')

# ---------- 0.1.27) Iconos por casilla cuando cambia la separación ----------
$tv = @([pscustomobject]@{ Nombre = 'Papelera'; X = 47; Y = 2 }, [pscustomobject]@{ Nombre = 'Steam'; X = 47; Y = 1114 }, [pscustomobject]@{ Nombre = 'EA'; X = 271; Y = 280 }, [pscustomobject]@{ Nombre = 'Brave'; X = 943; Y = 558 })
$rejTv = Get-RejillaIconos $tv
Comprobar 'rejilla medida en las posiciones (con columnas salteadas)' ($rejTv.X -eq 224 -and $rejTv.Y -eq 278) "$($rejTv.X)x$($rejTv.Y)"
Comprobar 'iconos sueltos, sin rejilla: no se mide' ($null -eq (Get-RejillaIconos @([pscustomobject]@{ Nombre = 'a'; X = 10; Y = 10 }, [pscustomobject]@{ Nombre = 'b'; X = 23; Y = 41 })))
Comprobar 'un solo icono: no se mide' ($null -eq (Get-RejillaIconos @($tv[0])))
$actDup = @([pscustomobject]@{ Nombre = 'Papelera'; X = 35; Y = 2 }, [pscustomobject]@{ Nombre = 'Steam'; X = 35; Y = 1227 })
$conv = @(Convertir-IconosPorCasilla $tv $rejTv ([pscustomobject]@{ X = 190; Y = 245 }) $actDup)
Comprobar 'por casilla: misma columna y fila en la otra rejilla' ((($conv | ForEach-Object { "$($_.Nombre)=$($_.X),$($_.Y)" }) -join ';') -eq 'Papelera=35,2;Steam=35,982;EA=225,247;Brave=795,492') (($conv | ForEach-Object { "$($_.Nombre)=$($_.X),$($_.Y)" }) -join ';')
Comprobar 'misma separación: posiciones tal cual' ((@(Convertir-IconosPorCasilla $tv $rejTv $rejTv $tv) | ForEach-Object { $_.X }) -join ',' -eq '47,47,271,943')
Comprobar 'sin separación guardada (diarios viejos): tal cual' ((@(Convertir-IconosPorCasilla $tv $null ([pscustomobject]@{ X = 190; Y = 245 }) $actDup) | ForEach-Object { $_.Y }) -join ',' -eq '2,1114,280,558')
$choque = @([pscustomobject]@{ Nombre = 'a'; X = 0; Y = 0 }, [pscustomobject]@{ Nombre = 'b'; X = 40; Y = 0 })
Comprobar 'si dos caerían en la misma casilla: tal cual' ((@(Convertir-IconosPorCasilla $choque ([pscustomobject]@{ X = 200; Y = 200 }) ([pscustomobject]@{ X = 100; Y = 100 }) @()) | ForEach-Object { $_.X }) -join ',' -eq '0,40')
$codPan7 = Get-Content (Join-Path $raiz 'app\Pantallas.ps1') -Raw
Comprobar 'Boost guarda la separación y Recovery convierte por casilla' ($codPan7 -match 'Espaciado = \(Get-RejillaIconos \$lista\)' -and $codPan7 -match 'Convertir-IconosPorCasilla \$guardados \$Datos\.Espaciado')

# ---------- 0.1.28) "Mostrar animaciones" queda encendida (avisos de logros de Epic) ----------
$codAcc8 = Get-Content (Join-Path $raiz 'app\Acciones.ps1') -Raw
$fnVis = [regex]::Match($codAcc8, '(?s)function Aplicar-Visual \{.*?\n\}').Value
Comprobar 'Boost ya no apaga "Mostrar animaciones" (área de cliente)' ($fnVis -and $fnVis -notmatch 'PonerAreaCliente' -and $fnVis -match 'PonerAnimacion\(0\)')
Comprobar 'Recovery la devuelve solo si un diario viejo la había apagado' ($codAcc8 -match "-contains 'AreaAntes'\) \{ \`$ok = \(\[ModoJuegoB\.Visual\]::PonerAreaCliente")

# ---------- 0.1.35) Ventiladores al máximo en juegos exigentes ----------
$cy = 'D:\Games\Cyberpunk 2077\bin\x64\Cyberpunk2077.exe'; $fn = 'C:\Epic Games\Fortnite\FortniteClient-Win64-Shipping.exe'
$ex = Nuevo-Exigencia; $evs = @()
for ($i = 0; $i -lt 29; $i++) { $evs += , (Paso-Exigencia $ex $cy 99 79 75) }
Comprobar 'exigencia (0.1.35): menos de 30 segundos al tope no sube los ventiladores' (@($evs | Where-Object { $_ }).Count -eq 0 -and -not $ex.Subidos)
Comprobar 'exigencia (0.1.35): al segundo 30 al tope y caliente, sube una sola vez (antes de los 30 s seguidos del freno)' ((Paso-Exigencia $ex $cy 99 79 75) -eq 'subir' -and $ex.Subidos -and $null -eq (Paso-Exigencia $ex $cy 99 79 75) -and $null -eq (Paso-Exigencia $ex $cy 40 60 75))
$baj = @(); for ($i = 0; $i -lt 30; $i++) { $baj += , (Paso-Exigencia $ex '' $null $null 75) }
Comprobar 'exigencia (0.1.35): con el juego cerrado 30 s, vuelven a lo de Boost' (@($baj | Where-Object { $_ }).Count -eq 1 -and $baj[29] -eq 'bajar' -and -not $ex.Subidos)
$ex2 = Nuevo-Exigencia; for ($i = 0; $i -lt 30; $i++) { [void](Paso-Exigencia $ex2 $cy 99 79 75) }
$r2 = @(); for ($i = 0; $i -lt 10; $i++) { $r2 += , (Paso-Exigencia $ex2 $fn 70 70 75) }
Comprobar 'exigencia (0.1.35): con otro juego 10 s seguidos, bajan y se vuelve a medir el nuevo' ($r2[9] -eq 'bajar' -and @($r2 | Where-Object { $_ }).Count -eq 1 -and -not $ex2.Subidos -and $ex2.Ruta -eq $fn)
$ex2b = Nuevo-Exigencia; for ($i = 0; $i -lt 30; $i++) { [void](Paso-Exigencia $ex2b $cy 99 79 75) }
$r2b = @(); for ($i = 0; $i -lt 600; $i++) { $r = if ($i % 120 -eq 0) { $fn } else { $cy }; $r2b += , (Paso-Exigencia $ex2b $r 99 79 75) }
Comprobar 'exigencia (0.1.35): otra app delante un segundo no baja ni sube los ventiladores' (@($r2b | Where-Object { $_ }).Count -eq 0 -and $ex2b.Subidos)
$ex2c = Nuevo-Exigencia; $r2c = @(); for ($i = 0; $i -lt 300; $i++) { $r = if ($i % 45 -eq 44) { '' } else { $cy }; $r2c += , (Paso-Exigencia $ex2c $r 99 80 75) }
Comprobar 'exigencia (0.1.35): un segundo sin lectura del juego no borra lo medido' (@($r2c | Where-Object { $_ -eq 'subir' }).Count -eq 1 -and $r2c[29] -eq 'subir')
$ex3 = Nuevo-Exigencia; $r3 = @(); for ($i = 0; $i -lt 300; $i++) { $u = if ($i % 25 -eq 0) { 97 } else { 78 }; $r3 += , (Paso-Exigencia $ex3 $fn $u 76 75) }
Comprobar 'exigencia (0.1.35): un juego como Fortnite (gráfica al 78 %) nunca sube los ventiladores' (@($r3 | Where-Object { $_ }).Count -eq 0)
$ex4 = Nuevo-Exigencia; $r4 = @(); for ($i = 0; $i -lt 120; $i++) { $r4 += , (Paso-Exigencia $ex4 $cy 99 70 75) }
Comprobar 'exigencia (0.1.35): gráfica al tope pero fresca no sube los ventiladores' (@($r4 | Where-Object { $_ }).Count -eq 0)
$ex5 = Nuevo-Exigencia; $r5 = @(); for ($i = 0; $i -lt 120; $i++) { $r5 += , (Paso-Exigencia $ex5 $cy $null 85 75) }
$ex5b = Nuevo-Exigencia; $r5b = @(); for ($i = 0; $i -lt 120; $i++) { $r5b += , (Paso-Exigencia $ex5b $cy '' '' 75) }
Comprobar 'exigencia (0.1.35): sin lectura de la gráfica no se sube nada' (@($r5 | Where-Object { $_ }).Count -eq 0 -and @($r5b | Where-Object { $_ }).Count -eq 0)
$ex6 = Nuevo-Exigencia; $r6 = @(); for ($i = 0; $i -lt 45; $i++) { $u = if ($i % 3 -eq 2) { 50 } else { 99 }; $r6 += , (Paso-Exigencia $ex6 $cy $u 80 75) }
Comprobar 'exigencia (0.1.35): 30 de 45 segundos al tope cuenta aunque no sean seguidos' (@($r6 | Where-Object { $_ -eq 'subir' }).Count -eq 1 -and $r6[43] -eq 'subir')
$ex7 = Nuevo-Exigencia; $r7 = @(); for ($i = 0; $i -lt 300; $i++) { $u = if ($i % 2 -eq 0) { 99 } else { 60 }; $r7 += , (Paso-Exigencia $ex7 $cy $u 80 75) }
Comprobar 'exigencia (0.1.35): la mitad del tiempo al tope no basta' (@($r7 | Where-Object { $_ }).Count -eq 0)
$acer35 = Equipo '01-acer-nitro-v15-rtx4050'
$cal35 = [pscustomobject]@{ Sesiones = 31; CPU_p95 = 68.4; CPU_seg90 = 0; GPU_p95 = 75.8 }
$pl35 = New-PlanOptimizacion -Perfil $acer35 -Nivel 3 -Calibracion $cal35
Comprobar 'plan (0.1.35): con ventiladores de Acer el registrador puede subirlos al máximo' ((Accion $pl35 'Registrador').Parametros.VentiladoresMax -eq $true -and (Accion $pl35 'VentiladoresAcer').Texto -match 'al máximo mientras un juego lleve la gráfica al tope')
$ids35 = @($pl35.Acciones | ForEach-Object { $_.Id })
Comprobar 'plan (0.1.35): los ventiladores se ponen antes que el registrador (Recovery para el registrador antes de devolverlos)' ([array]::IndexOf($ids35, 'VentiladoresAcer') -ge 0 -and [array]::IndexOf($ids35, 'VentiladoresAcer') -lt [array]::IndexOf($ids35, 'Registrador'))
$pl35b = New-PlanOptimizacion -Perfil $acer35 -Nivel 3 -Calibracion $cal35 -Config ([pscustomobject]@{ PantallaExterna = 'auto'; CerrarClaude = $true; Ventiladores = $false; TeclaMonitor = ''; RTSSFueraEpic = $false; PantallaJuegos = @() })
Comprobar 'plan (0.1.35): con "Controlar ventiladores" apagado no se tocan' ((Accion $pl35b 'Registrador').Parametros.VentiladoresMax -eq $false -and -not (Accion $pl35b 'VentiladoresAcer'))
$pl354 = New-PlanOptimizacion -Perfil $acer35 -Nivel 4 -Calibracion $cal35
Comprobar 'plan (0.1.35): nivel Fresco (silencio), nivel 2 y equipos sin control de Acer no los suben' ((Accion $pl354 'Registrador').Parametros.VentiladoresMax -eq $false -and (Accion $pl354 'VentiladoresAcer').Texto -notmatch 'al máximo' -and (Accion (New-PlanOptimizacion -Perfil $acer35 -Nivel 2 -Calibracion $cal35) 'Registrador').Parametros.VentiladoresMax -eq $false -and (Accion (New-PlanOptimizacion -Perfil (Equipo '04-laptop-rtx4070') -Nivel 3 -Calibracion $cal35) 'Registrador').Parametros.VentiladoresMax -eq $false)
Comprobar 'plan (0.1.35): en la primera partida de prueba no se suben (mide el equipo como es)' ((Accion (New-PlanOptimizacion -Perfil $acer35 -Nivel 3) 'Registrador').Parametros.VentiladoresMax -eq $false)
# Aplicar-Registrador: sin cambio de ventiladores anotado en ESTA sesión, el registrador no los toca
function Start-Process { return [pscustomobject]@{ Id = 4242; PriorityClass = 'Normal' } }
$diaSin = [pscustomobject]@{ Cambios = @([pscustomobject]@{ Tipo = 'AppsCerradas'; Datos = $null }) }
[void](Aplicar-Registrador -Accion (Accion $pl35 'Registrador') -Diario $diaSin -Perfil $acer35)
$ajSin = Leer-Json (Get-RutaDatos 'registrador-ajustes.json')
$diaCon = [pscustomobject]@{ Cambios = @([pscustomobject]@{ Tipo = 'VentiladoresAcer'; Datos = [pscustomobject]@{ Antes = [pscustomobject]@{ ModoCPU = 1; ModoGPU = 1; Perfil = 1; VelCPU = 0; VelGPU = 0 } } }) }
[void](Aplicar-Registrador -Accion (Accion $pl35 'Registrador') -Diario $diaCon -Perfil $acer35)
$ajCon = Leer-Json (Get-RutaDatos 'registrador-ajustes.json')
$diaNulo = [pscustomobject]@{ Cambios = @([pscustomobject]@{ Tipo = 'VentiladoresAcer'; Datos = [pscustomobject]@{ Antes = $null } }) }
[void](Aplicar-Registrador -Accion (Accion $pl35 'Registrador') -Diario $diaNulo -Perfil $acer35)
$ajNulo = Leer-Json (Get-RutaDatos 'registrador-ajustes.json')
Remove-Item Function:\Start-Process
Comprobar 'registrador (0.1.35): solo sube los ventiladores si Boost los anotó en esta sesión (Recovery los devuelve)' ($ajSin.VentiladoresMax -eq $false -and $ajCon.VentiladoresMax -eq $true -and $ajNulo.VentiladoresMax -eq $false -and (Accion $pl35 'Registrador').Parametros.VentiladoresMax -eq $true)
$codReg35 = Get-Content (Join-Path $raiz 'app\Registrador.ps1') -Raw
Comprobar 'registrador (0.1.35): solo con la calibración de ventiladores y nunca si Recovery pidió parar' ($codReg35 -match 'VentiladoresMax -and \(Test-CalibracionVentiladores \$ventCal\)' -and $codReg35 -match 'if \(\$Script:VentMax -and -not \(Test-Path \$alto\)\)' -and $codReg35 -match 'if \(\$ev -and -not \(Test-Path \$alto\)\)')
Comprobar 'registrador (0.1.35): la columna VentMax va en todas las filas y dice lo que de verdad se puso' ($codReg35 -match 'NoteProperty VentMax \$\(if \(\$Script:VentArriba\)' -and $codReg35.IndexOf('NoteProperty VentMax') -lt $codReg35.IndexOf('Export-Csv'))
Comprobar 'registrador (0.1.35): si actúa el freno, el registro dice si fue antes o después de subir los ventiladores' ($codReg35 -match 'antes de subir los ventiladores' -and $codReg35 -match 'con los ventiladores al máximo')
Comprobar 'registrador (0.1.35): carga las funciones de los ventiladores de Acer' ($codReg35 -match "\. \(Join-Path \`$PSScriptRoot 'Monitor\.ps1'\)")
$ex8 = Nuevo-Exigencia; $r8 = @(); for ($i = 0; $i -lt 40; $i++) { $racha = [math]::Max(0, $i - 5); $r8 += , (Paso-Exigencia $ex8 $cy 93 85 75 30 45 $racha 20) }
Comprobar 'exigencia (0.1.35): con la gráfica ya caliente sube a los 20 s de racha del freno, antes de que actúe a los 30' ($r8[25] -eq 'subir' -and @($r8 | Where-Object { $_ }).Count -eq 1)
$ex9 = Nuevo-Exigencia; $r9 = @(); for ($i = 0; $i -lt 40; $i++) { $r9 += , (Paso-Exigencia $ex9 '' 99 85 75 30 45 25 20) }
Comprobar 'exigencia (0.1.35): la racha del freno sin juego no sube nada' (@($r9 | Where-Object { $_ }).Count -eq 0)
# Cambiar-VentiladoresJuego con el firmware de Acer simulado
$origLeer = ${function:Leer-VentiladoresAcer}; $origPoner = ${function:Poner-VelocidadAcer}; $origRpm = ${function:Leer-RPMAcer}; $origEsperar = ${function:Esperar}
$Script:FanSim = [pscustomobject]@{ Modo = 3; Cpu = 86; Gpu = 86; Acepta = $true; Lee = $true; Rpm = @(5900, 5800); Llamadas = 0 }
${function:Esperar} = { param($ms) }
${function:Leer-VentiladoresAcer} = { if (-not $Script:FanSim.Lee) { return $null }; [pscustomobject]@{ ModoCPU = $Script:FanSim.Modo; ModoGPU = $Script:FanSim.Modo; Perfil = 4; VelCPU = $Script:FanSim.Cpu; VelGPU = $Script:FanSim.Gpu } }
${function:Poner-VelocidadAcer} = { param($Id, $Pct) $Script:FanSim.Llamadas++; if (-not $Script:FanSim.Acepta) { return $null }; if ($Id -eq 1) { $Script:FanSim.Cpu = $Pct } else { $Script:FanSim.Gpu = $Pct }; return [uint64]0 }
${function:Leer-RPMAcer} = { return $Script:FanSim.Rpm }
$calV = [pscustomobject]@{ CPU = 86; GPU = 88; MaxCPU = 6900; MaxGPU = 6700 }
$c1 = Cambiar-VentiladoresJuego 'subir' $cy $calV
Comprobar 'ventiladores (0.1.35): suben al máximo y lo confirman leyendo' ($c1.Arriba -and $c1.Seguir -and $Script:FanSim.Cpu -eq 100 -and $Script:FanSim.Gpu -eq 100)
$c2 = Cambiar-VentiladoresJuego 'bajar' $cy $calV
Comprobar 'ventiladores (0.1.35): al bajar vuelven a lo que puso Boost' (-not $c2.Arriba -and $c2.Seguir -and $Script:FanSim.Cpu -eq 86 -and $Script:FanSim.Gpu -eq 88)
$Script:FanSim.Modo = 1; $Script:FanSim.Llamadas = 0
$c3 = Cambiar-VentiladoresJuego 'subir' $cy $calV
Comprobar 'ventiladores (0.1.35): si ya no están en personalizado (NitroSense), no se tocan más' (-not $c3.Arriba -and -not $c3.Seguir -and $Script:FanSim.Llamadas -eq 0)
$Script:FanSim.Modo = 3; $Script:FanSim.Acepta = $false; $Script:FanSim.Rpm = @(5900, 5800)
$c4 = Cambiar-VentiladoresJuego 'subir' $cy $calV
Comprobar 'ventiladores (0.1.35): si el máximo no se confirma, no se da por puesto y no se insiste' (-not $c4.Arriba -and -not $c4.Seguir)
$Script:FanSim.Acepta = $true; $Script:FanSim.Cpu = 86; $Script:FanSim.Gpu = 88
${function:Poner-VelocidadAcer} = { param($Id, $Pct) return [uint64]0 }   # el firmware acepta pero no devuelve la velocidad pedida
$Script:FanSim.Rpm = @(6800, 6600)
$c5 = Cambiar-VentiladoresJuego 'subir' $cy $calV
Comprobar 'ventiladores (0.1.35): también se confirma por las RPM (90 % de su máximo o más)' ($c5.Arriba -and $c5.Seguir)
$Script:FanSim.Lee = $false
$c6 = Cambiar-VentiladoresJuego 'subir' $cy $calV
Comprobar 'ventiladores (0.1.35): si no se pueden leer, no se tocan' (-not $c6.Arriba -and -not $c6.Seguir)
${function:Leer-VentiladoresAcer} = $origLeer; ${function:Poner-VelocidadAcer} = $origPoner; ${function:Leer-RPMAcer} = $origRpm; ${function:Esperar} = $origEsperar
Comprobar 'registrador (0.1.35): al parar (también por Recovery) los devuelve a lo de Boost antes de salir' ($codReg35 -match "if \(\`$Script:VentArriba\) \{ try \{ \[void\]\(Cambiar-VentiladoresJuego 'bajar' '' \`$ventCal\)")
# Lo aprendido de las temperaturas nunca se suaviza por los ventiladores al máximo
$limU = [pscustomobject]@{ MHz = 2080; Factor = 0.88; FrenoC = 80 }
$calL = [pscustomobject]@{ Sesiones = 31; CPU_p95 = 68.4; CPU_seg90 = 0; GPU_p95 = 78.3; FactorGPU = $null }
$filasL = @(); for ($i = 0; $i -lt 1500; $i++) { $caliente = ($i -ge 760); $filasL += [pscustomobject]@{ Juego = 'Cyberpunk2077'; FPS = 60; CPU_C = 66; GPU_C = $(if ($caliente) { 76 } else { 60 }); GPU_W = 50; GPU_Uso = $(if ($caliente) { 99 } else { 40 }); GPU_MHz = 1900; CPU_Uso = 30; VRAM_MB = 5500; Freno = ''; VentMax = $(if ($i -ge 800) { 'si' } else { '' }) } }
$resL = Resumir-Partida $filasL 86
$aprL = Aprender-DePartida -Resumen $resL -Calibracion $calL -Perfil $acer35 -AutoajustePermitido $true -LimiteUsado $limU
Comprobar 'aprender (0.1.35): con ventiladores al máximo tras un rato de menús, el límite de la gráfica no sube' ($resL.VentMaxSeg -eq 700 -and $aprL.Calibracion.FactorGPU -le 0.88 -and ($aprL.Notas -join ' ') -notmatch 'tuvo margen' -and ($aprL.Notas -join ' ') -match 'nunca subirlo')
Comprobar 'aprender (0.1.35): con ventiladores al máximo, las temperaturas recordadas no bajan' ([double]$aprL.Calibracion.GPU_p95 -ge 78.3 -and [double]$aprL.Calibracion.CPU_p95 -ge 68.4)
$aprL2 = Aprender-DePartida -Resumen $resL -Calibracion $calL -Perfil $acer35 -AutoajustePermitido $false -LimiteUsado $limU
Comprobar 'aprender (0.1.35): ni siquiera sugiere el autoajuste por esa partida' (($aprL2.Notas -join ' ') -notmatch 'Permitir autoajuste')
$filasH = @($filasL | ForEach-Object { $x = $_ | Select-Object *; if ($x.VentMax -eq 'si') { $x.GPU_C = 84; $x.Freno = '' }; $x })
$aprH = Aprender-DePartida -Resumen (Resumir-Partida $filasH 86) -Calibracion $calL -Perfil $acer35 -AutoajustePermitido $true -LimiteUsado $limU
Comprobar 'aprender (0.1.35): si aun así se calentó, sí puede bajar el límite y subir la temperatura recordada' ($aprH.Calibracion.FactorGPU -lt 0.88 -and [double]$aprH.Calibracion.GPU_p95 -gt 78.3)
$filasN = @(); for ($i = 0; $i -lt 400; $i++) { $filasN += [pscustomobject]@{ Juego = 'Cyberpunk2077'; FPS = 60; CPU_C = 70; GPU_C = $(if ($i -ge 160) { 70 } else { 80 }); GPU_W = 50; GPU_Uso = 99; GPU_MHz = $(if ($i -ge 160) { 2050 } else { 1900 }); CPU_Uso = 30; VRAM_MB = 5500; Freno = ''; VentMax = $(if ($i -ge 160) { 'si' } else { '' }) } }
$resN = Resumir-Partida $filasN 86
Comprobar 'aprender (0.1.35): el percentil caliente es el mayor entre toda la partida y los segundos normales' ($resN.GPU_p95 -eq 80 -and $resN.VentMaxSeg -eq 240)
Comprobar 'aprender (0.1.35): la velocidad real de la gráfica no se mide con los ventiladores al máximo' ($resN.GPU_MHzCarga -eq 1900)
$filasV = @($filasN | ForEach-Object { $x = $_ | Select-Object * -ExcludeProperty VentMax; $x })
$resV = Resumir-Partida $filasV 86
$aprV = Aprender-DePartida -Resumen $resV -Calibracion $calL -Perfil $acer35 -AutoajustePermitido $true -LimiteUsado $limU
Comprobar 'aprender (0.1.35): partidas viejas sin la columna VentMax se aprenden igual que antes' ($resV.VentMaxSeg -eq 0 -and $resV.GPU_p95 -ge 79 -and ($aprV.Notas -join ' ') -notmatch 'nunca subirlo')
$linV = @(Get-LineasFinalRestauracion @() $resN $null)
Comprobar 'recovery (0.1.35): el resumen dice cuántos minutos estuvieron los ventiladores al máximo' (($linV.Texto -join ' ') -match 'Ventiladores al máximo: 4 min')
# Quién es el juego: la app con más FPS; un lanzador medido primero no se queda con el juego
$lz = 'C:\Program Files\Lanzador\Lanzador.exe'
$ex10 = Nuevo-Exigencia; $r10 = @()
for ($i = 0; $i -lt 700; $i++) {
    if ($i -lt 20) { $r10 += , (Paso-Exigencia $ex10 $lz 30 50 75) }
    elseif ($i -lt 400) { $r10 += , (Paso-Exigencia $ex10 $cy 99 80 75) }
    else { $r10 += , (Paso-Exigencia $ex10 $lz 10 55 75) }
}
$sub10 = @(0..699 | Where-Object { $r10[$_] -eq 'subir' }); $baj10 = @(0..699 | Where-Object { $r10[$_] -eq 'bajar' })
Comprobar 'exigencia (0.1.35): si el lanzador se mide primero, el juego lo reemplaza y al cerrarlo bajan' ($sub10.Count -eq 1 -and $sub10[0] -gt 29 -and $sub10[0] -lt 400 -and $baj10.Count -eq 1 -and $baj10[0] -ge 400 -and $baj10[0] -lt 470)
$ex11 = Nuevo-Exigencia; for ($i = 0; $i -lt 30; $i++) { [void](Paso-Exigencia $ex11 $cy 99 80 75) }
$r11 = @(); for ($i = 0; $i -lt 60; $i++) { $r11 += , (Paso-Exigencia $ex11 $cy 30 60 75) }
Comprobar 'exigencia (0.1.35): con la gráfica un minuto por debajo del 50 %, bajan aunque el juego siga' ($ex11.Subidos -eq $false -and $r11[59] -eq 'bajar' -and @($r11 | Where-Object { $_ }).Count -eq 1)
$codReg35d = Get-Content (Join-Path $raiz 'app\Registrador.ps1') -Raw
Comprobar 'registrador (0.1.35): la racha para subir es 10 s menos que la del freno y respeta el aviso de parar' ($codReg35d -match '\[int\]\$freno\.Segundos - 10' -and $codReg35d -match 'Cambiar-VentiladoresJuego \$ev .* \$ventCal \$alto')
$pl35p = New-PlanOptimizacion -Perfil $acer35 -Nivel 3
Comprobar 'plan (0.1.35): el texto solo promete el máximo cuando de verdad se puede' ((Accion $pl35p 'VentiladoresAcer').Texto -notmatch 'al máximo' -and (Get-LineasLimitesEquipo $acer35 $null) -match 'en el nivel Equilibrado')
Comprobar 'equipo de pruebas 01 (0.1.35): Acer Nitro ANV15-41 con discos de 2 TB y 512 GB' ($acer35.Modelo -eq 'Nitro ANV15-41' -and @($acer35.Discos).Count -eq 2)

# ---------- 0.1.36) La tarea que reabre Quick Share se pausa mientras juegas ----------
$tQS = [pscustomobject]@{ TaskPath = '\Google\'; TaskName = 'Quick Share Relaunch'; State = 'Ready' }
$tOtra = [pscustomobject]@{ TaskPath = '\Google\'; TaskName = 'GoogleUpdateTaskMachineUA'; State = 'Ready' }
$tQSoff = [pscustomobject]@{ TaskPath = '\Google\'; TaskName = 'Quick Share Relaunch'; State = 'Disabled' }
Comprobar 'tareas (0.1.36): se pausa la de Quick Share si está encendida' (@(Get-TareasAPausar @($tQS, $tOtra)).Count -eq 1 -and @(Get-TareasAPausar @($tQS))[0].TaskName -eq 'Quick Share Relaunch')
Comprobar 'tareas (0.1.36): si ya estaba apagada (por ti), no se toca ni se enciende después' (@(Get-TareasAPausar @($tQSoff)).Count -eq 0 -and @(Get-TareasAPausar @()).Count -eq 0 -and @(Get-TareasAPausar $null).Count -eq 0)
Comprobar 'tareas (0.1.36): ninguna otra tarea de Google ni de Windows se toca' (@(Get-TareasAPausar @($tOtra, [pscustomobject]@{ TaskPath = '\'; TaskName = 'Quick Share Relaunch'; State = 'Ready' })).Count -eq 0)
# Con el Programador de tareas simulado
$Script:TSim = [pscustomobject]@{ Estado = 'Ready'; Falla = $false; Desh = 0; Hab = 0; Diario = $null; AnotadaAntes = $false }
function Get-ScheduledTask { param($TaskPath, $TaskName) if ($Script:TSim.Estado -eq 'NoExiste') { Write-Error -Message 'no existe' -Category ObjectNotFound -ErrorAction Stop }; if ($Script:TSim.Estado -eq 'SinServicio') { Write-Error -Message 'servicio sin responder' -Category ConnectionError -ErrorAction Stop }; [pscustomobject]@{ TaskPath = $TaskPath; TaskName = $TaskName; State = $Script:TSim.Estado } }
function Disable-ScheduledTask { param($TaskPath, $TaskName) $Script:TSim.AnotadaAntes = (@(@($Script:TSim.Diario.Cambios | Where-Object { $_.Tipo -eq 'TareasPausadas' })[0].Datos.Tareas | Where-Object { $_.Nombre -eq $TaskName }).Count -eq 1); if ($Script:TSim.Falla) { throw 'acceso denegado' }; $Script:TSim.Desh++; $Script:TSim.Estado = 'Disabled' }
function Enable-ScheduledTask { param($TaskPath, $TaskName) if ($Script:TSim.Falla) { throw 'acceso denegado' }; $Script:TSim.Hab++; $Script:TSim.Estado = 'Ready' }
$dia36 = [pscustomobject]@{ Cambios = @() }; $Script:TSim.Diario = $dia36
$r36 = Pausar-TareasQueReabren $dia36
$ent36 = @($dia36.Cambios | Where-Object { $_.Tipo -eq 'TareasPausadas' })
Comprobar 'tareas (0.1.36): al activar se pausa y queda anotada para Recovery' ($Script:TSim.Estado -eq 'Disabled' -and @($r36.Pausadas).Count -eq 1 -and $ent36.Count -eq 1 -and @($ent36[0].Datos.Tareas)[0].Nombre -eq 'Quick Share Relaunch' -and @($ent36[0].Datos.Tareas)[0].Ruta -eq '\Google\')
Comprobar 'tareas (0.1.36): se anota en el diario antes de pausarla (si Boost se corta, Recovery la enciende igual)' ($Script:TSim.AnotadaAntes)
Comprobar 'tareas (0.1.36): Recovery la vuelve a encender' ((Restaurar-TareasPausadas $ent36[0].Datos) -and $Script:TSim.Estado -eq 'Ready' -and $Script:TSim.Hab -eq 1)
$Script:TSim.Estado = 'Disabled'; $Script:TSim.Desh = 0; $dia36b = [pscustomobject]@{ Cambios = @() }
$r36b = Pausar-TareasQueReabren $dia36b
Comprobar 'tareas (0.1.36): si ya estaba apagada, no se anota nada (Recovery no la enciende)' ($Script:TSim.Desh -eq 0 -and @($dia36b.Cambios).Count -eq 0 -and @($r36b.Pausadas).Count -eq 0)
$Script:TSim.Estado = 'NoExiste'; $dia36c = [pscustomobject]@{ Cambios = @() }
$r36c = Pausar-TareasQueReabren $dia36c
Comprobar 'tareas (0.1.36): en un equipo sin Quick Share no pasa nada' (@($dia36c.Cambios).Count -eq 0 -and @($r36c.Fallidas).Count -eq 0)
$Script:TSim.Estado = 'Ready'; $Script:TSim.Falla = $true; $dia36d = [pscustomobject]@{ Cambios = @([pscustomobject]@{ Tipo = 'AppsCerradas'; Datos = $null }) }; $Script:TSim.Diario = $dia36d
$r36d = Pausar-TareasQueReabren $dia36d
Comprobar 'tareas (0.1.36): si no se puede pausar, se avisa y la nota se borra (Recovery no pide administrador por nada)' (@($r36d.Fallidas).Count -eq 1 -and @($r36d.Pausadas).Count -eq 0 -and @($dia36d.Cambios | Where-Object { $_.Tipo -eq 'TareasPausadas' }).Count -eq 0 -and @($dia36d.Cambios).Count -eq 1)
$Script:TSim.Falla = $false; $Script:TSim.Estado = 'NoExiste'; $Script:TSim.Hab = 0
Comprobar 'tareas (0.1.36): si la tarea ya no existe (Quick Share desinstalado), Recovery la da por hecha' ((Restaurar-TareasPausadas ([pscustomobject]@{ Tareas = @([pscustomobject]@{ Ruta = '\Google\'; Nombre = 'Quick Share Relaunch' }) })) -and $Script:TSim.Hab -eq 0)
$Script:TSim.Estado = 'SinServicio'
Comprobar 'tareas (0.1.36): si el Programador de tareas no responde, no se da por hecha (queda pendiente)' (-not (Restaurar-TareasPausadas ([pscustomobject]@{ Tareas = @([pscustomobject]@{ Ruta = '\Google\'; Nombre = 'Quick Share Relaunch' }) })) -and $Script:TSim.Hab -eq 0)
$Script:TSim.Falla = $true; $Script:TSim.Estado = 'Disabled'
Comprobar 'tareas (0.1.36): si Recovery no puede encenderla, lo dice (queda pendiente)' (-not (Restaurar-TareasPausadas ([pscustomobject]@{ Tareas = @([pscustomobject]@{ Ruta = '\Google\'; Nombre = 'Quick Share Relaunch' }) })))
Remove-Item Function:\Get-ScheduledTask, Function:\Disable-ScheduledTask, Function:\Enable-ScheduledTask
$codCie36 = Get-Content (Join-Path $raiz 'app\Cierre.ps1') -Raw
$iPausa = $codCie36.IndexOf('$tp = Pausar-TareasQueReabren $Diario'); $iCierre = $codCie36.IndexOf('foreach ($n in (Get-ListaACerrar $par $extra))')
Comprobar 'tareas (0.1.36): se pausa antes de cerrar ningún programa y nunca en una prueba' ($iPausa -gt 0 -and $iPausa -lt $iCierre -and $codCie36 -match 'if \(-not \$Prueba\) \{\s*try \{\s*\$tp = Pausar-TareasQueReabren')
$codAcc36 = Get-Content (Join-Path $raiz 'app\Acciones.ps1') -Raw; $codRes36 = Get-Content (Join-Path $raiz 'app\RestaurarPC.ps1') -Raw
Comprobar 'tareas (0.1.36): Recovery la devuelve y pide administrador si hace falta' ($codAcc36 -match "'TareasPausadas' \{" -and $codAcc36 -match 'Restaurar-TareasPausadas \$c\.Datos' -and $codRes36 -match "'PerfilEOS', 'TareasPausadas'")
Comprobar 'tareas (0.1.36): Quick Share se sigue cerrando al activar y Recovery lo vuelve a abrir' ($Script:ProgramasACerrar -contains 'nearby_share' -and $Script:NoReabrir -notcontains 'nearby_share')

# ---------- 0.1.37) El registro sigue pasadas las 6 horas mientras haya un juego abierto ----------
$i37 = Get-Date '2026-12-31 16:39'
Comprobar 'registro (0.1.37): antes de las 6 horas siempre sigue, haya juego o no' ((Paso-DuracionRegistro $i37 $null $i37.AddHours(5.9)) -eq '' -and (Paso-DuracionRegistro $i37 $null $i37.AddHours(6)) -eq '')
Comprobar 'registro (0.1.37): pasadas las 6 horas sigue si hubo un juego hace menos de 30 min (Cyberpunk 31 dic)' ((Paso-DuracionRegistro $i37 $i37.AddHours(6.5).AddMinutes(-1) $i37.AddHours(6.5)) -eq '' -and (Paso-DuracionRegistro $i37 $i37.AddHours(11).AddMinutes(-29) $i37.AddHours(11)) -eq '')
Comprobar 'registro (0.1.37): pasadas las 6 horas para tras 30 min sin juego (pausa muy larga o juego cerrado)' ((Paso-DuracionRegistro $i37 $i37.AddHours(6).AddMinutes(-1) $i37.AddHours(6.5)) -eq 'sin-juego' -and (Paso-DuracionRegistro $i37 $i37.AddHours(7) $i37.AddHours(7.5)) -eq 'sin-juego')
Comprobar 'registro (0.1.37): sin RivaTuner (nunca ve un juego) para a las 6 horas como antes' ((Paso-DuracionRegistro $i37 $null $i37.AddHours(6).AddSeconds(1)) -eq 'nunca-juego')
Comprobar 'registro (0.1.37): nunca pasa de 24 horas aunque haya un juego' ((Paso-DuracionRegistro $i37 $i37.AddHours(24.1) $i37.AddHours(24.1)) -eq 'tope' -and (Paso-DuracionRegistro $i37 $i37.AddHours(23.9) $i37.AddHours(23.9)) -eq '')
$codReg37 = Get-Content (Join-Path $raiz 'app\Registrador.ps1') -Raw
$iDur = $codReg37.IndexOf('$parar = Paso-DuracionRegistro $inicio $ultimoJuegoVisto (Get-Date)'); $iDorm = $codReg37.IndexOf('Start-Sleep -Milliseconds 1000'); $iBajar = $codReg37.IndexOf("if (`$Script:VentArriba) { try { [void](Cambiar-VentiladoresJuego 'bajar'")
Comprobar 'registro (0.1.37): el registrador usa la regla nueva dentro del bucle y ya no corta siempre a las 6 horas' ($iDur -gt 0 -and $iDur -lt $iDorm -and $codReg37 -notmatch 'TotalHours -gt 6\) \{ break \}' -and $codReg37 -match 'if \(Hay-JuegoParaRegistro \$Script:AppsConFPS\) \{ \$ultimoJuegoVisto = Get-Date \}' -and $codReg37 -match '\$ultimoJuegoVisto = \$null')
Comprobar 'registro (0.1.37): al parar por tiempo dice el motivo real y los ventiladores siguen bajando al salir' ($codReg37 -match "'tope' \{ '24 horas grabando' \}" -and $codReg37 -match "'nunca-juego' \{ '6 horas sin que RivaTuner midiera ningún juego' \}" -and $codReg37 -match 'sin ningún juego en los últimos 30 minutos' -and $iBajar -gt $iDorm)
$sw37 = [Diagnostics.Stopwatch]::StartNew(); $r37 = Resumir-Partida (Partida 43200 68 78 89.5); $sw37.Stop()
Comprobar 'registro (0.1.37): Recovery resume una partida de 12 horas' ($r37.Segundos -eq 43140 -and [math]::Abs($r37.FPS_media - 89.5) -lt 1.5) "($($r37.Segundos) s en $([math]::Round($sw37.Elapsed.TotalSeconds,1)) s)"
Write-Host ("  (resumen de 12 h de partida: {0:N1} s)" -f $sw37.Elapsed.TotalSeconds)
$cp37 = [pscustomobject]@{ Pid = 1; Ruta = 'D:\Epic Games\Cyberpunk2077\bin\x64\Cyberpunk2077.exe'; Fps = 60 }
$ch37 = [pscustomobject]@{ Pid = 2; Ruta = 'C:\Program Files\Google\Chrome\Application\chrome.exe'; Fps = 120 }
$dc37 = [pscustomobject]@{ Pid = 3; Ruta = 'C:\Users\x\AppData\Local\Discord\app-1.0\Discord.exe'; Fps = 60 }
Comprobar 'registro (0.1.37): un navegador, Discord o una tienda medidos por RivaTuner no mantienen vivo el registro' (-not (Hay-JuegoParaRegistro @($ch37, $dc37)) -and -not (Hay-JuegoParaRegistro @()) -and -not (Hay-JuegoParaRegistro $null) -and -not (Hay-JuegoParaRegistro @([pscustomobject]@{ Ruta = 'C:\Program Files (x86)\Epic Games\Launcher\Portal\Binaries\Win64\EpicGamesLauncher.exe' })))
Comprobar 'registro (0.1.37): el juego sí, aunque un navegador tenga más FPS' ((Hay-JuegoParaRegistro @($cp37)) -and (Hay-JuegoParaRegistro @($ch37, $cp37)))
# Las funciones aceleradas dan lo mismo que antes (Sort-Object y Where-Object)
$rnd37 = New-Object System.Random 37; $v37 = [double[]](1..5000 | ForEach-Object { [math]::Round($rnd37.NextDouble() * 100, 1) })
$o37 = @($v37 | Sort-Object); $n37 = [int][math]::Floor(5000 / 100)
$esp1 = [math]::Round((($o37 | Select-Object -First $n37 | Measure-Object -Average).Average), 1)
Comprobar 'análisis (0.1.37): percentiles y 1 % bajo iguales que con el orden anterior' ((Percentil $v37 95) -eq [double]$o37[[int][math]::Ceiling(0.95 * 5000) - 1] -and (Percentil $v37 50) -eq [double]$o37[2499] -and (Media-PeorPorCiento $v37 1) -eq $esp1 -and (Percentil ([double[]]@(7)) 95) -eq 7 -and $null -eq (Percentil ([double[]]@()) 95) -and (Media-PeorPorCiento ([double[]]@(3, 9)) 1) -eq 3)
# Partida de 24 horas leída del disco como hace Recovery
$csv37 = Join-Path $datos 'partida-24h.csv'
Partida 86400 68 78 89.5 | Export-Csv $csv37 -NoTypeInformation -Encoding UTF8
$sw37b = [Diagnostics.Stopwatch]::StartNew(); $f37 = @(Import-Csv $csv37); $r37b = Resumir-Partida $f37; $sw37b.Stop()
Comprobar 'registro (0.1.37): Recovery lee y resume una partida de 24 horas' ($r37b.Segundos -eq 86340 -and [math]::Abs($r37b.FPS_media - 89.5) -lt 1.5 -and $null -ne $r37b.FPS_1bajo) "($([math]::Round($sw37b.Elapsed.TotalSeconds,1)) s, $([math]::Round((Get-Item $csv37).Length / 1MB, 1)) MB)"
Write-Host ("  (leer y resumir 24 h de partida: {0:N1} s, {1:N1} MB)" -f $sw37b.Elapsed.TotalSeconds, ((Get-Item $csv37).Length / 1MB))
Remove-Item $csv37 -Force -ErrorAction SilentlyContinue

Remove-Item $datos -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ''
Write-Host ("Resultado: {0} comprobaciones bien, {1} fallas" -f $Script:ok, $Script:mal) -ForegroundColor $(if ($Script:mal) { 'Red' } else { 'Green' })
if ($Script:mal) { exit 1 }
