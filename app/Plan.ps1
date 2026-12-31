# ==========================================================================
#  MODO JUEGO (versión B) - Plan.ps1
#  Decide QUÉ hacer en este equipo a partir del análisis (Deteccion.ps1)
#  y de la primera prueba (calibración). No cambia nada: solo arma el plan.
#  Funciones puras: se prueban con equipos simulados.
# ==========================================================================

$Script:NombresNivel = @{
    1 = 'Ligero: cierra apps y activa el modo de juego de Windows'
    2 = 'Rendimiento: lo anterior + energía al máximo y sin apps en segundo plano'
    3 = 'Equilibrado: lo anterior + control de temperatura (recomendado en laptops)'
    4 = 'Fresco: prioriza temperatura y silencio sobre los cuadros por segundo'
}

function Get-NivelRecomendado($Perfil) {
    if ($Perfil.Tipo -eq 'Laptop') { return 3 }
    return 2
}

function Get-MetaFPS($Perfil, [string]$Modo = 'auto') {
    # Orientativo para resolución nativa o 1080p con calidad media.
    $tabla = @{
        integrada = @{ Competitivos = 60;  Exigentes = 30 }
        entrada   = @{ Competitivos = 100; Exigentes = 60 }
        media     = @{ Competitivos = 144; Exigentes = 80 }
        alta      = @{ Competitivos = 200; Exigentes = 110 }
    }
    $clase = if ($Perfil.GPUJuego) { $Perfil.GPUJuego.Clase } else { 'integrada' }
    $m = $tabla[$clase]
    $hz = Get-HzPrincipal $Perfil $Modo
    $comp = $m.Competitivos; $exi = $m.Exigentes
    if ($hz -ge 50) { $comp = [math]::Min($comp, $hz); $exi = [math]::Min($exi, $hz) }
    return [pscustomobject]@{ Competitivos = [int]$comp; Exigentes = [int]$exi; Clase = $clase; Hz = $hz }
}

# Hz que cuentan para la meta y el tope de FPS: los de la pantalla donde se juega,
# ya a su frecuencia máxima (ver Pantallas.ps1). Sin detalle de pantallas (equipos
# simulados antiguos): con varias activas manda la más lenta.
function Get-HzPrincipal($Perfil, [string]$Modo = 'auto') {
    $pp = Get-PlanPantalla $Perfil $Modo
    if ($pp -and [int]$pp.HzObjetivo -ge 50) { return [int]$pp.HzObjetivo }
    $hz = @(@(Como-Arreglo $Perfil.Pantallas) | ForEach-Object { [int]$_.Hz } | Where-Object { $_ -ge 50 })
    if ($hz.Count -eq 0) { return 60 }
    return [int](($hz | Measure-Object -Minimum).Minimum)
}

function Redondear-MHz([double]$MHz) { return [int]([math]::Floor($MHz / 10) * 10) }

# ---------- Temperaturas en proporción a los límites de cada equipo ----------
# Cada procesador y cada gráfica tienen su propio límite; los grados fijos de la laptop
# de pruebas (80 °C en la gráfica, 90 °C en el procesador) salen de aquí como porcentaje.
# Procesador: temperatura máxima de fábrica (Intel 100 °C; AMD Ryzen 95 °C, el más común).
function Get-TempMaxCPU($Perfil) {
    if ($Perfil.CPU -and [int]$Perfil.CPU.TempMax -gt 0) { return [int]$Perfil.CPU.TempMax }
    $n = if ($Perfil.CPU) { [string]$Perfil.CPU.Nombre } else { '' }
    if ($n -match '(?i)\bAMD\b|Ryzen|Athlon') { return 95 }
    return 100
}
# Procesador "caliente": 90 % de su máximo (90 °C en Intel, 86 °C en AMD); "fresco": 80 %.
function Get-UmbralCalorCPU($Perfil) { return [int][math]::Round((Get-TempMaxCPU $Perfil) * 0.90) }
function Get-UmbralFrescoCPU($Perfil) { return [int][math]::Round((Get-TempMaxCPU $Perfil) * 0.80) }
# Límites de ESTE equipo tal como se usan (para Game Mode Settings; función pura)
function Get-LineasLimitesEquipo($Perfil, $CalVentiladores) {
    $l = @()
    $tmax = Get-TempMaxCPU $Perfil
    $l += ('Procesador: se considera caliente desde {0} °C (90 % de su máximo de {1} °C)' -f (Get-UmbralCalorCPU $Perfil), $tmax)
    $g = $Perfil.GPUJuego
    if ($g -and $g.Marca -eq 'NVIDIA' -and -not $g.Integrada) {
        $fr = Get-FrenoTempGPU $g ([bool]($Perfil.Tipo -eq 'Laptop'))
        $l += $(if ($fr.Fuente -eq 'limite') { 'Freno por calor de la gráfica: {0} °C ({1} % de los {2} °C a los que se frena sola)' -f $fr.Grados, [int][math]::Round(100.0 * $fr.Grados / $fr.Limite), $fr.Limite } else { 'Freno por calor de la gráfica: {0} °C (valor típico; el controlador no da su límite)' -f $fr.Grados })
    }
    if ($Perfil.ControlVentiladores -eq 'Acer') {
        if ($CalVentiladores -and [int]$CalVentiladores.MaxCPU -gt 0 -and [int]$CalVentiladores.MaxGPU -gt 0) {
            $l += ('Ventiladores: máximo medido CPU {0} RPM y GPU {1} RPM; Boost los deja en un {2} % de eso (en el nivel Equilibrado, al máximo si un juego lleva la gráfica al tope y caliente)' -f [int]$CalVentiladores.MaxCPU, [int]$CalVentiladores.MaxGPU, [int][math]::Round(100 * $Script:FraccionObjetivoVent))
        } else { $l += ('Ventiladores: su máximo se mide la primera vez que Boost los controla; luego los deja en un {0} % de eso (en el nivel Equilibrado, al máximo si un juego lleva la gráfica al tope y caliente)' -f [int][math]::Round(100 * $Script:FraccionObjetivoVent)) }
    }
    return $l
}
$Script:FraccionObjetivoVent = 0.86   # el mismo valor que $Script:FraccionObjetivo de Monitor.ps1

# Gráfica: freno al 92 % (laptop) o 90 % (sobremesa) de la temperatura a la que se frena sola.
# Con 87 °C (lo común en una RTX de laptop) da 80 °C, lo validado en la versión A.
function Get-FrenoTempGPU($Gpu, [bool]$Laptop) {
    $lim = if ($Gpu) { [int]$Gpu.TempLimite } else { 0 }
    if ($lim -ge 70 -and $lim -le 110) {
        $f = if ($Laptop) { 0.92 } else { 0.90 }
        return [pscustomobject]@{ Grados = [int][math]::Max(65, [math]::Min(88, [math]::Round($lim * $f))); Fuente = 'limite'; Limite = $lim }
    }
    return [pscustomobject]@{ Grados = $(if ($Laptop) { 80 } else { 83 }); Fuente = 'tipico'; Limite = 0 }
}

# Tope de reloj de la gráfica NVIDIA como fracción de su velocidad máxima real.
# Referencia validada en la versión A: RTX 4050 laptop, boost 2370 MHz -> 2000 MHz (~85 %).
# La velocidad máxima sale de la tabla de modelos conocidos o, si no está, de lo
# medido en una partida sin tope. Mientras no se sepa, solo actúa el freno por calor,
# que baja un 10 % la velocidad que lleve la gráfica en ese momento.
function Get-LimiteGPU($Perfil, [int]$Nivel, $Calibracion) {
    $g = $Perfil.GPUJuego
    if (-not $g -or $g.Marca -ne 'NVIDIA' -or $g.Integrada) { return $null }
    if (-not $Perfil.Herramientas.NvidiaSmi) { return $null }
    $laptop = ($Perfil.Tipo -eq 'Laptop')
    if ($Nivel -lt 3) { return $null }
    if ($Nivel -ge 4) { $f = if ($laptop) { 0.75 } else { 0.85 } }
    else              { $f = if ($laptop) { 0.85 } else { 0.92 } }
    $frenoC = (Get-FrenoTempGPU $g $laptop).Grados
    $motivo = 'valor de partida para este tipo de equipo'

    $ref = [int]$g.MaxReferencia; $fuente = 'modelo'
    if ($ref -le 0 -and $Calibracion -and [int]$Calibracion.GPU_MHzMax -gt 0) { $ref = [int]$Calibracion.GPU_MHzMax; $fuente = 'medida' }
    if ($ref -le 0) {
        return [pscustomobject]@{
            MHz = 0; Factor = [math]::Round($f, 3); MaxFabrica = 0; Fuente = 'sin dato'
            FrenoC = $frenoC; FrenoSeg = 30; FrenoMHz = 0; FrenoPct = 0.90
            Motivo = 'todavía no sé la velocidad real de esta gráfica; esta partida la mide'
        }
    }

    if ($Calibracion -and $null -ne $Calibracion.FactorGPU -and [double]$Calibracion.FactorGPU -gt 0 -and $Nivel -eq 3) {
        $f = [double]$Calibracion.FactorGPU
        $motivo = 'aprendido en tus partidas anteriores'
    } elseif ($Calibracion -and [double]$Calibracion.GPU_p95 -gt 0) {
        if ([double]$Calibracion.GPU_p95 -ge $frenoC) { $f -= 0.05; $motivo = 'la primera prueba mostró la gráfica caliente' }
        elseif ([double]$Calibracion.GPU_p95 -le ($frenoC - 8) -and $Nivel -eq 3) { $f += 0.03; $motivo = 'la primera prueba mostró margen de temperatura' }
    }
    $techo = if ($laptop) { 0.92 } else { 0.97 }
    $f = [math]::Max(0.60, [math]::Min($techo, $f))
    $mhz = Redondear-MHz ([double]$ref * $f)
    $paso = [math]::Max(50, (Redondear-MHz ([double]$ref * 0.05)))
    return [pscustomobject]@{
        MHz = $mhz; Factor = [math]::Round($f, 3); MaxFabrica = $ref; Fuente = $fuente
        FrenoC = $frenoC; FrenoSeg = 30; FrenoMHz = ($mhz - $paso); FrenoPct = 0; Motivo = $motivo
    }
}

# Modo de impulso (turbo) del procesador: 0 = apagado, 3 = eficiente, $null = no tocar.
function Get-ImpulsoCPU($Perfil, [int]$Nivel, $Calibracion) {
    $laptop = ($Perfil.Tipo -eq 'Laptop')
    if ($Nivel -ge 4) { return [pscustomobject]@{ Modo = 0; Motivo = 'nivel Fresco' } }
    if ($Nivel -lt 3) { return $null }
    $caliente = $false; $fresco = $false
    if ($Calibracion -and [double]$Calibracion.CPU_p95 -gt 0) {
        $caliente = ([double]$Calibracion.CPU_p95 -ge (Get-UmbralCalorCPU $Perfil) -or [int]$Calibracion.CPU_seg90 -ge 60)
        $fresco   = ([double]$Calibracion.CPU_p95 -lt (Get-UmbralFrescoCPU $Perfil))
    }
    if ($laptop) {
        # En laptops el turbo da mucho calor y casi ningún FPS en juegos que dependen de la gráfica.
        return [pscustomobject]@{ Modo = 0; Motivo = 'en laptops el turbo calienta mucho y apenas sube los FPS' }
    }
    if ($caliente) { return [pscustomobject]@{ Modo = 3; Motivo = ('la primera prueba mostró el procesador a {0} °C o más (90 % de su máximo)' -f (Get-UmbralCalorCPU $Perfil)) } }
    return $null
}

function Get-TopeFPS($Perfil, [int]$Nivel, [string]$Modo = 'auto') {
    if (-not $Perfil.Herramientas.RTSS) { return $null }
    if ($Nivel -ge 4) { return 60 }
    if ($Nivel -eq 3) {
        $hz = Get-HzPrincipal $Perfil $Modo
        # Más cuadros que la pantalla no se ven y solo calientan.
        return [int][math]::Max(60, $hz)
    }
    return $null
}

function New-PlanOptimizacion {
    param($Perfil, [int]$Nivel = 0, $Calibracion = $null, $Config = $null)
    if (-not $Config) { $Config = [pscustomobject]@{ PantallaExterna = 'auto'; CerrarClaude = $true; Ventiladores = $true; TeclaMonitor = ''; RTSSFueraEpic = $false; PantallaJuegos = @() } }
    $modoPant = if ($Config.PantallaExterna) { [string]$Config.PantallaExterna } else { 'auto' }
    $rec = Get-NivelRecomendado $Perfil
    if ($Nivel -lt 1 -or $Nivel -gt 4) { $Nivel = $rec }
    $laptop = ($Perfil.Tipo -eq 'Laptop')
    $acciones = New-Object System.Collections.ArrayList
    $avisos = New-Object System.Collections.ArrayList
    $sugerencias = New-Object System.Collections.ArrayList

    $pocaRam = ([double]$Perfil.RAM.TotalGB -lt 12)
    $cerrarClaude = ($Config.CerrarClaude -ne $false)
    [void]$acciones.Add([pscustomobject]@{ Id = 'CerrarApps'; Admin = $false
        Texto = $(if ($cerrarClaude) { 'Cerrar navegadores, Claude, Copilot y otras IA, y programas que trabajan en segundo plano' } else { 'Cerrar navegadores, Copilot y otras IA, y programas que trabajan en segundo plano (Claude se queda abierto porque así está en Game Mode Settings > Plan y opciones)' })
        Parametros = [pscustomobject]@{ CerrarClaude = $cerrarClaude; Explorador = ($Nivel -ge 2 -or $pocaRam)
                                        CerrarRadeon = ([bool]($Perfil.Hibrida -and $Perfil.GPUJuego -and $Perfil.GPUJuego.Marca -ne 'AMD')) } })
    [void]$acciones.Add([pscustomobject]@{ Id = 'AjustesWindows'; Admin = $false
        Texto = 'Activar el modo de juego de Windows, pausar las notificaciones y apagar la grabación en segundo plano'; Parametros = $null })
    if ($Nivel -ge 2) {
        [void]$acciones.Add([pscustomobject]@{ Id = 'Visual'; Admin = $false
            Texto = 'Apagar transparencias y la animación de minimizar y maximizar mientras juegas'; Parametros = $null })
    }

    # Pantalla donde se juega (salida de video)
    $pp = Get-PlanPantalla $Perfil $modoPant
    if ($pp -and $pp.Cambia -and $pp.SoloExterna) {
        # Al pasar a una sola pantalla cambia el tamaño del escritorio y Windows recoloca los
        # iconos (cuarta prueba). Se guarda dónde estaban y se devuelven al restaurar.
        [void]$acciones.Add([pscustomobject]@{ Id = 'IconosEscritorio'; Admin = $false
            Texto = 'Guardar dónde están los iconos del escritorio y devolverlos a su sitio al restaurar'; Parametros = $null })
    }
    if ($pp -and $pp.Cambia) {
        [void]$acciones.Add([pscustomobject]@{ Id = 'Pantalla'; Admin = $false; Texto = (Get-TextoPlanPantalla $pp)
            Parametros = [pscustomobject]@{ SoloExterna = [bool]$pp.SoloExterna; Ruta = $pp.Pantalla.Ruta; HzObjetivo = $pp.HzObjetivo } })
    }

    if ($Nivel -ge 2) {
        [void]$acciones.Add([pscustomobject]@{ Id = 'AppsSegundoPlano'; Admin = $false
            Texto = 'Quitar el permiso de segundo plano a las apps de la Tienda'; Parametros = $null })
        # Opcional: si el resto del plan no necesita administrador, no se pide solo por esto.
        [void]$acciones.Add([pscustomobject]@{ Id = 'Servicios'; Admin = $true; Opcional = $true
            Texto = 'Pausar la telemetría y la búsqueda de Windows (y McAfee WebAdvisor, si está) mientras juegas'; Parametros = $null })
        # Con el turbo apagado se usa "Equilibrado", como la versión A: "Mejor rendimiento"
        # ignora el tope del 99 % del procesador y el turbo vuelve a encenderse.
        $impPrevio = Get-ImpulsoCPU $Perfil $Nivel $Calibracion
        $modo = if (-not $laptop -and $Perfil.Energia.PlanAltoRendimiento) { 'PlanAltoRendimiento' } elseif ($impPrevio -and $impPrevio.Modo -eq 0) { 'Equilibrado' } else { 'MejorRendimiento' }
        [void]$acciones.Add([pscustomobject]@{ Id = 'Energia'; Admin = $false
            Texto = $(switch ($modo) { 'PlanAltoRendimiento' { 'Plan de energía Alto rendimiento' } 'Equilibrado' { 'Modo de energía "Equilibrado" (con el turbo apagado rinde igual y no lo vuelve a encender)' } default { 'Modo de energía "Mejor rendimiento"' } })
            Parametros = [pscustomobject]@{ Modo = $modo } })
        [void]$acciones.Add([pscustomobject]@{ Id = 'SuspensionUSB'; Admin = $false
            Texto = 'Que Windows no apague los puertos USB para ahorrar energía (sin cortes en mando, ratón o auriculares)'; Parametros = $null })
    }

    $ventAcer = [bool]($laptop -and $Nivel -ge 3 -and $Perfil.ControlVentiladores -eq 'Acer' -and $Config.Ventiladores -ne $false)
    $ventMax = [bool]($ventAcer -and $Nivel -eq 3 -and $Calibracion -and [int]$Calibracion.Sesiones -ge 1)
    if ($ventAcer) {
        [void]$acciones.Add([pscustomobject]@{ Id = 'VentiladoresAcer'; Admin = $true
            Texto = "Ventiladores en personalizado (un 86 % de lo que da cada uno en este equipo) y modo Rendimiento de Acer$(if ($ventMax) { '; al máximo mientras un juego lleve la gráfica al tope y caliente' })"; Parametros = $null })
    }

    $imp = Get-ImpulsoCPU $Perfil $Nivel $Calibracion
    if ($imp) {
        [void]$acciones.Add([pscustomobject]@{ Id = 'ImpulsoCPU'; Admin = $false
            Texto = $(if ($imp.Modo -eq 0) { 'Apagar el turbo del procesador: tope del 99 % y sin impulso (mucho menos calor, pocos FPS menos)' } else { 'Turbo del procesador en modo eficiente' })
            Parametros = $imp })
    }

    # Pantalla de juegos de Unreal elegidos en Game Mode Settings (pantalla completa con Boost).
    $juegosPant = @(Como-Arreglo $Config.PantallaJuegos | Where-Object { $_ -and $_.Archivo })
    if ($juegosPant.Count) {
        $lista = ($juegosPant | ForEach-Object { if ([int]$_.X -gt 0) { '{0} a {1}x{2}' -f $_.Nombre, $_.X, $_.Y } else { [string]$_.Nombre } }) -join ', '
        [void]$acciones.Add([pscustomobject]@{ Id = 'PantallaJuego'; Admin = $false
            Texto = "Pantalla completa en $lista (Game Mode Recovery devuelve la que tenía)"
            Parametros = [pscustomobject]@{ Juegos = $juegosPant } })
    }

    # RivaTuner se prepara ANTES de abrir Afterburner: si se reinicia con Afterburner abierto,
    # la tecla del monitor deja de funcionar (cuarta prueba, 0.1.5). Antes del tope de FPS:
    # el tope reinicia RivaTuner (si está abierto), que así ya lee este perfil.
    $tope = Get-TopeFPS $Perfil $Nivel $modoPant
    if ($Perfil.Herramientas.RTSS) {
        $fueraEpic = ($Config.RTSSFueraEpic -eq $true)
        [void]$acciones.Add([pscustomobject]@{ Id = 'PerfilEOS'; Admin = $true; Opcional = $true
            Texto = $(if ($fueraEpic) { 'RivaTuner fuera de los juegos de Epic y de su superposición (en ellos no hay monitor ni tope de FPS)' } else { 'Que RivaTuner no se meta en la superposición de Epic (logros y avisos del juego)' })
            Parametros = [pscustomobject]@{ Reiniciar = (-not $tope); FueraEpic = $fueraEpic } })
    }

    if ($tope) {
        # El perfil de RivaTuner está en Archivos de programa: escribirlo pide administrador.
        [void]$acciones.Add([pscustomobject]@{ Id = 'TopeFPS'; Admin = $true
            Texto = ('Tope de {0} FPS con RivaTuner' -f $tope); Parametros = [pscustomobject]@{ FPS = $tope } })
    }

    # Monitor en juego: MSI Afterburner (lo abre con permiso de administrador, como lo pide el programa).
    # Va ANTES del límite de la gráfica: al arrancar, Afterburner aplica su propio perfil de relojes
    # y borraba el límite que se ponía antes (segunda prueba, 0.1.3).
    if ($Perfil.Herramientas.Afterburner) {
        [void]$acciones.Add([pscustomobject]@{ Id = 'Monitor'; Admin = $true
            Texto = $(if (Get-VkDeTecla ([string]$Config.TeclaMonitor)) { "Abrir el monitor en juego (MSI Afterburner) para ver FPS y temperaturas, con la tecla $(Get-NombreTecla (Get-VkDeTecla ([string]$Config.TeclaMonitor)))" } else { 'Abrir el monitor en juego (MSI Afterburner) para ver FPS y temperaturas' })
            Parametros = [pscustomobject]@{ Tecla = [string]$Config.TeclaMonitor } })
    }

    $gpu = Get-LimiteGPU $Perfil $Nivel $Calibracion
    if ($gpu) {
        if ([int]$gpu.MHz -gt 0) {
            $txt = 'Limitar la gráfica a {0} MHz ({1} % de su máximo); si pasa de {2} °C durante {3} s baja a {4} MHz' -f $gpu.MHz, [int]($gpu.Factor * 100), $gpu.FrenoC, $gpu.FrenoSeg, $gpu.FrenoMHz
        } else {
            $txt = 'Vigilar la gráfica: si pasa de {0} °C durante {1} s, bajar su velocidad un 10 %. Esta partida también mide su velocidad real.' -f $gpu.FrenoC, $gpu.FrenoSeg
        }
        [void]$acciones.Add([pscustomobject]@{ Id = 'LimiteGPU'; Admin = $true; Texto = $txt; Parametros = $gpu })
    }

    [void]$acciones.Add([pscustomobject]@{ Id = 'Registrador'; Admin = $false
        Texto = $(if ($Nivel -ge 2) { 'Registro automático de la partida y ayuda al juego al detectarlo (gráfica dedicada; de Epic y Steam cierra el lanzador que el juego no usa)' } else { 'Registro automático de la partida (FPS, temperaturas, uso)' })
        Parametros = [pscustomobject]@{ Vigilar = ($Nivel -ge 2); Hibrida = [bool]$Perfil.Hibrida; CerrarTienda = ($Nivel -ge 2); VentiladoresMax = $ventMax } })

    # ---------- Avisos (cosas que el usuario debe saber antes de jugar) ----------
    $pruebaInicial = (-not $Calibracion -or [int]$Calibracion.Sesiones -lt 1)
    if ($pruebaInicial) {
        [void]$avisos.Add('Primera vez en este equipo: juega 10 a 15 minutos como juegas siempre, en tu lugar de siempre (sin aire acondicionado extra ni base refrigerante nueva). Con esa partida Game Mode Boost ajusta las temperaturas a tu equipo.')
    }
    if ($laptop -and $Perfil.Bateria.Presente -and -not $Perfil.Bateria.Cargador) {
        [void]$avisos.Add('La laptop está usando la batería. Conecta el cargador: sin él la gráfica rinde mucho menos.')
    }
    if (-not $Perfil.Herramientas.Afterburner) {
        [void]$avisos.Add('No encontré MSI Afterburner. Sin él no puedo leer FPS ni la temperatura del procesador; Game Mode Boost funciona, pero con menos datos.')
    }


    if ($pp) { foreach ($x in $pp.Avisos) { [void]$avisos.Add($x) } }

    # ---------- Sugerencias (no se aplican solas) ----------
    if ($pp) { foreach ($x in $pp.Sugerencias) { [void]$sugerencias.Add($x) } }
    if ($Perfil.RAM.CanalUnico) {
        [void]$sugerencias.Add('Tienes un solo módulo de memoria RAM. Un segundo módulo igual activa el doble canal y suele dar bastantes FPS, sobre todo con gráfica integrada.')
    }
    if ([double]$Perfil.RAM.TotalGB -lt 8) {
        [void]$sugerencias.Add('Con menos de 8 GB de RAM los juegos actuales van justos. Cierra todo antes de jugar; Game Mode Boost ya lo hace.')
    }
    if (@($Perfil.Discos | Where-Object { $_.Tipo -eq 'HDD' }).Count -gt 0 -and @($Perfil.Discos | Where-Object { $_.Tipo -eq 'SSD' }).Count -eq 0) {
        [void]$sugerencias.Add('El equipo solo tiene disco mecánico (HDD). Un SSD acorta mucho las cargas y los tirones.')
    }
    if ($Perfil.GPUJuego -and $Perfil.GPUJuego.Clase -eq 'integrada') {
        [void]$sugerencias.Add('Gráfica integrada: juega a 1080p o menos, con calidad baja y escalado (FSR o XeSS) si el juego lo trae.')
    }
    if ($Perfil.Hibrida -and $laptop) {
        [void]$sugerencias.Add('Laptop con dos gráficas: asegúrate de que el juego use la dedicada (Configuración > Pantalla > Gráficos). Si conectas una pantalla externa, úsala como principal.')
    }
    if ($Perfil.GPUJuego -and $Perfil.GPUJuego.Clase -eq 'entrada' -and [int]$Perfil.GPUJuego.VRAM_MB -le 6200) {
        [void]$sugerencias.Add('La gráfica tiene 6 GB de memoria o menos: en juegos exigentes baja las texturas un punto para evitar tirones.')
    }
    if ($laptop) {
        [void]$sugerencias.Add('Deja libres las rejillas de ventilación y no juegues sobre la cama o un cojín.')
    }

    $admin = @($acciones | Where-Object { $_.Admin -and -not $_.Opcional }).Count -gt 0
    return [pscustomobject]@{
        Nivel = $Nivel; NivelRecomendado = $rec; NombreNivel = $Script:NombresNivel[$Nivel]
        PruebaInicial = $pruebaInicial
        Acciones = @($acciones); Avisos = @($avisos); Sugerencias = @($sugerencias)
        MetaFPS = (Get-MetaFPS $Perfil $modoPant); RequiereAdmin = $admin; PlanPantalla = $pp
        ResumenEquipo = (Get-ResumenEquipo $Perfil)
    }
}
