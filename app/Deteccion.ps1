# ==========================================================================
#  MODO JUEGO (versión B) - Deteccion.ps1
#  Analiza los componentes del equipo donde corre: procesador, gráficas,
#  memoria, pantallas, batería, discos y herramientas instaladas.
#  Solo lee: no cambia nada. Sin permisos de administrador.
# ==========================================================================

# ---------- Clasificación de la gráfica (función pura, se prueba en Linux) ----------
function Get-MarcaGPU([string]$Nombre) {
    if ($Nombre -match '(?i)nvidia|geforce|rtx|gtx|quadro') { return 'NVIDIA' }
    if ($Nombre -match '(?i)amd|radeon|ati ') { return 'AMD' }
    if ($Nombre -match '(?i)intel|iris|uhd|hd graphics|arc') { return 'Intel' }
    return 'Otra'
}

function Test-GPUIntegrada([string]$Nombre, [int]$VRAM_MB) {
    # Gráficas que comparten la memoria del sistema
    if ($Nombre -match '(?i)\b(UHD|Iris|HD Graphics)\b') { return $true }
    if ($Nombre -match '(?i)Intel\(R\) Graphics$|Intel Graphics$|Arc\(TM\) Graphics$|Arc Graphics$') { return $true }   # Core Ultra
    if ($Nombre -match '(?i)^AMD Radeon(\(TM\))?\s*Graphics$|Radeon(\(TM\))?\s*Vega|Radeon(\(TM\))?\s*\d{3,4}M\b') { return $true }
    if ($Nombre -match '(?i)Microsoft Basic Display') { return $true }
    # Modelo no reconocido: AMD o Intel con muy poca memoria propia es integrada
    if ($VRAM_MB -gt 0 -and $VRAM_MB -lt 1100 -and $Nombre -match '(?i)amd|radeon|intel') { return $true }
    return $false
}

function Get-ClaseGPU([string]$Nombre, [int]$VRAM_MB, [bool]$Integrada) {
    # integrada < entrada < media < alta. Por familia de modelo; la VRAM desempata.
    if ($Integrada) { return 'integrada' }
    $n = $Nombre
    if ($n -match '(?i)RTX\s*(40[89]0|50[789]0|3090|3080|4070\s*Ti)|RX\s*(79\d0|7800|69\d0|6800|9070)') { return 'alta' }
    if ($n -match '(?i)RTX\s*(4070|5060|4060\s*Ti|3070|2080|3060\s*Ti)|RX\s*(7700|7600\s*XT|6750|6700|9060)|Arc\s*A7[57]0|Arc\s*B5[78]0') { return 'media' }
    if ($n -match '(?i)RTX\s*(4060|3060|2070|2060)|RX\s*(7600|6650|6600|5700)|GTX\s*1080') { return 'media' }
    if ($n -match '(?i)RTX\s*(4050|3050|2050)|GTX\s*(16\d0|10[5-7]0)|RX\s*(6500|6400|5500|580|570)|Arc\s*A3\d0|MX\s*\d{3}') { return 'entrada' }
    # Modelo desconocido: decidir por memoria de video
    if ($VRAM_MB -ge 12000) { return 'alta' }
    if ($VRAM_MB -ge 8000) { return 'media' }
    if ($VRAM_MB -ge 2000) { return 'entrada' }
    return 'integrada'
}

# Velocidad máxima (boost) de fábrica según NVIDIA, para gráficas de laptop.
# nvidia-smi no sirve para esto: su "máximo" es el límite teórico del chip
# (3105 MHz en una RTX 4050 Laptop cuyo boost real es 2370 MHz).
# Si el modelo no está aquí, Modo Juego mide la velocidad real en la primera partida.
function Get-MaxBoostConocido([string]$Nombre, [bool]$Laptop) {
    if (-not $Laptop) { return 0 }
    $tabla = @(
        @('RTX\s*4090', 2040), @('RTX\s*4080', 2280), @('RTX\s*4070', 2175), @('RTX\s*4060', 2370), @('RTX\s*4050', 2370),
        @('RTX\s*3080\s*Ti', 1590), @('RTX\s*3080', 1710), @('RTX\s*3070\s*Ti', 1485), @('RTX\s*3070', 1620),
        @('RTX\s*3060', 1702), @('RTX\s*3050\s*Ti', 1695), @('RTX\s*3050', 1740)
    )
    foreach ($t in $tabla) { if ($Nombre -match "(?i)$($t[0])") { return [int]$t[1] } }
    return 0
}

function Get-TipoEquipo([int[]]$TiposChasis, [bool]$HayBateria) {
    # Tipos de chasis SMBIOS de portátil: 8,9,10,11,12,14,18,21,30,31,32
    $portatil = @(8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
    foreach ($t in $TiposChasis) { if ($portatil -contains $t) { return 'Laptop' } }
    if ($HayBateria) { return 'Laptop' }
    return 'Sobremesa'
}

# Completa un perfil (real o simulado) con la clase de cada gráfica y la gráfica para jugar.
function Completar-Perfil($P) {
    $gpus = @()
    foreach ($g in @(Como-Arreglo $P.GPUs)) {
        if (-not $g.Marca) { $g | Add-Member -Force NoteProperty Marca (Get-MarcaGPU $g.Nombre) }
        if ($null -eq $g.VRAM_MB) { $g | Add-Member -Force NoteProperty VRAM_MB 0 }
        if ($null -eq $g.Integrada) { $g | Add-Member -Force NoteProperty Integrada (Test-GPUIntegrada $g.Nombre ([int]$g.VRAM_MB)) }
        if ($null -eq $g.MaxMHz) { $g | Add-Member -Force NoteProperty MaxMHz 0 }
        if ($null -eq $g.TempLimite) { $g | Add-Member -Force NoteProperty TempLimite 0 }
        $g | Add-Member -Force NoteProperty Clase (Get-ClaseGPU $g.Nombre ([int]$g.VRAM_MB) ([bool]$g.Integrada))
        $ref = 0
        if ($g.Marca -eq 'NVIDIA' -and -not $g.Integrada) { $ref = Get-MaxBoostConocido $g.Nombre ([bool]($P.Tipo -eq 'Laptop' -or $g.Nombre -match '(?i)laptop')) }
        $g | Add-Member -Force NoteProperty MaxReferencia $ref
        $gpus += $g
    }
    $P.GPUs = $gpus
    $orden = @{ integrada = 0; entrada = 1; media = 2; alta = 3 }
    $mejor = $null
    foreach ($g in $gpus) {
        if (-not $mejor -or $orden[$g.Clase] -gt $orden[$mejor.Clase] -or
            ($orden[$g.Clase] -eq $orden[$mejor.Clase] -and [int]$g.VRAM_MB -gt [int]$mejor.VRAM_MB)) { $mejor = $g }
    }
    $P | Add-Member -Force NoteProperty GPUJuego $mejor
    # @(...) siempre: en PowerShell 5.1 un solo objeto no tiene .Count
    $P | Add-Member -Force NoteProperty Hibrida ([bool](@($gpus | Where-Object { $_.Integrada }).Count -gt 0 -and @($gpus | Where-Object { -not $_.Integrada }).Count -gt 0))
    if ($P.RAM -and $null -eq $P.RAM.CanalUnico) {
        $P.RAM | Add-Member -Force NoteProperty CanalUnico ([bool]([int]$P.RAM.Modulos -eq 1))
    }
    $P.Pantallas = @(Como-Arreglo $P.Pantallas)
    if ($null -eq $P.Topologia) { $P | Add-Member -Force NoteProperty Topologia 0 }
    if ($null -eq $P.ControlVentiladores) { $P | Add-Member -Force NoteProperty ControlVentiladores '' }
    $P.Pantallas = @(Completar-Pantallas $P)
    $P.Discos = @(Como-Arreglo $P.Discos)
    return $P
}

function Get-ResumenEquipo($P) {
    $g = $P.GPUJuego
    if (-not $g) { $gtxt = 'gráfica no detectada' }
    elseif ($g.Integrada) { $gtxt = '{0} (integrada, usa la RAM)' -f $g.Nombre }
    else { $gtxt = '{0} ({1} GB)' -f $g.Nombre, [math]::Round([int]$g.VRAM_MB / 1024, 1) }
    return '{0} {1} | {2} | {3} | {4} GB RAM{5}' -f $P.Tipo, $P.Modelo, $P.CPU.Nombre, $gtxt, $P.RAM.TotalGB, $(if ($P.RAM.CanalUnico) { ' (un solo módulo)' } else { '' })
}

# ---------- Lectura real (solo en Windows) ----------
function Leer-VRAMRegistro {
    # Win32_VideoController.AdapterRAM se queda en 4 GB; el registro tiene el valor real.
    $res = @{}
    $base = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    foreach ($k in (Get-ChildItem $base -ErrorAction SilentlyContinue)) {
        $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
        if (-not $p -or -not $p.DriverDesc) { continue }
        $bytes = 0
        $q = $p.'HardwareInformation.qwMemorySize'
        if ($q) { $bytes = [double]$q }
        elseif ($p.'HardwareInformation.MemorySize') {
            $m = $p.'HardwareInformation.MemorySize'
            if ($m -is [byte[]]) { $bytes = [double][BitConverter]::ToUInt32($m, 0) } else { $bytes = [double]$m }
        }
        if ($bytes -gt 0) { $res[$p.DriverDesc] = [int]($bytes / 1MB) }
    }
    return $res
}

function Buscar-NvidiaSmi {
    $c = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    foreach ($r in @("$env:windir\System32\nvidia-smi.exe", "$env:ProgramFiles\NVIDIA Corporation\NVSMI\nvidia-smi.exe")) {
        if ($r -and (Test-Path $r)) { return $r }
    }
    return ''
}

function Buscar-Programa([string[]]$Rutas) {
    foreach ($r in $Rutas) { if ($r -and (Test-Path $r)) { return $r } }
    return ''
}

# Temperatura a la que cada gráfica NVIDIA empieza a frenarse sola, en el orden de
# nvidia-smi -q (función pura sobre su texto). 0 si el controlador no la da.
function Get-TempsLimiteDeTexto([string[]]$Lineas) {
    $res = New-Object System.Collections.ArrayList
    $actual = -1; $obj = 0
    foreach ($l in @($Lineas)) {
        if ($l -match '^GPU [0-9A-Fa-f]{4,}:') { if ($actual -ge 0) { [void]$res.Add($actual) }; $actual = 0; $obj = 0; continue }
        if ($actual -lt 0) { continue }
        if ($l -match 'GPU Slowdown Temp\s*:\s*(\d+)') { $actual = [int]$Matches[1] }
        elseif ($actual -eq 0 -and $l -match 'GPU Max Operating Temp\s*:\s*(\d+)') { $actual = [int]$Matches[1] }
    }
    if ($actual -ge 0) { [void]$res.Add($actual) }
    return @($res)
}

function Leer-NvidiaSmi([string]$Smi) {
    # Devuelve nombre -> @{ MaxMHz; VRAM_MB; Driver; TempLimite }
    $res = @{}
    if (-not $Smi) { return $res }
    try {
        $lineas = @(& $Smi --query-gpu=name,clocks.max.graphics,memory.total,driver_version --format=csv,noheader,nounits 2>$null)
        $temps = @()
        try { $temps = @(Get-TempsLimiteDeTexto @(& $Smi -q -d TEMPERATURE 2>$null)) } catch { }
        $i = 0
        foreach ($l in $lineas) {
            $c = $l -split ',\s*'
            $t = if ($i -lt $temps.Count) { [int]$temps[$i] } else { 0 }
            if ($c.Count -ge 4) { $res[$c[0].Trim()] = @{ MaxMHz = [int]$c[1]; VRAM_MB = [int]$c[2]; Driver = $c[3].Trim(); TempLimite = $t } }
            $i++
        }
    } catch { }
    return $res
}

# MediaType de MSFT_PhysicalDisk: 3 = HDD, 4 = SSD, 5 = SCM; lo demás, sin especificar.
function Get-TipoDisco($Valor) {
    switch ([string]$Valor) { '3' { return 'HDD' } '4' { return 'SSD' } '5' { return 'SCM' } 'HDD' { return 'HDD' } 'SSD' { return 'SSD' } 'SCM' { return 'SCM' } default { return 'Unspecified' } }
}

function Get-PerfilEquipo {
    param([string]$Simulado)
    if ($Simulado) {
        $p = Leer-Json $Simulado
        if (-not $p) { throw "No se pudo leer el equipo simulado: $Simulado" }
        $p | Add-Member -Force NoteProperty Simulado $true
        return (Completar-Perfil $p)
    }
    if (-not (Es-Windows)) { throw 'La detección real solo funciona en Windows. Usa -Simulado.' }

    $cs   = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $os   = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $cpu  = @(Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue)[0]
    $enc  = @(Get-CimInstance Win32_SystemEnclosure -ErrorAction SilentlyContinue)[0]
    $bat  = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
    $mem  = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
    $vids = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)

    $smi  = Buscar-NvidiaSmi
    $nv   = Leer-NvidiaSmi $smi
    $vram = Leer-VRAMRegistro

    $gpus = @()
    foreach ($v in $vids) {
        if (-not $v.Name) { continue }
        $mb = 0
        if ($vram.ContainsKey($v.Name)) { $mb = $vram[$v.Name] }
        elseif ($v.AdapterRAM) { $mb = [int]([double]$v.AdapterRAM / 1MB) }
        $max = 0; $drv = $v.DriverVersion; $tlim = 0
        foreach ($k in $nv.Keys) { if ($v.Name -like "*$k*" -or $k -like "*$($v.Name)*") { $max = $nv[$k].MaxMHz; $mb = [math]::Max($mb, $nv[$k].VRAM_MB); $drv = $nv[$k].Driver; $tlim = [int]$nv[$k].TempLimite } }
        $gpus += [pscustomobject]@{
            Nombre = $v.Name.Trim(); VRAM_MB = $mb; MaxMHz = $max; Driver = $drv; TempLimite = $tlim
            HzActual = [int]$v.CurrentRefreshRate; PCI = (Get-ClavePCI ([string]$v.PNPDeviceID))
        }
    }

    # Salidas de video con detalle (tipo de conexión, gráfica, Hz máximo); si no se puede, lo básico.
    $pantallas = @()
    $topologia = 0
    try { $pantallas = @(Leer-Pantallas); $topologia = Get-TopologiaActual } catch { $pantallas = @() }
    if ($pantallas.Count -eq 0) { foreach ($v in $vids) {
        if ($v.CurrentHorizontalResolution) {
            $pantallas += [pscustomobject]@{ Ancho = [int]$v.CurrentHorizontalResolution; Alto = [int]$v.CurrentVerticalResolution; Hz = [int]$v.CurrentRefreshRate; Gpu = $v.Name }
        }
    } }
    # Control de ventiladores del fabricante (por ahora: Acer, el mismo que usa NitroSense)
    $ventiladores = ''
    if ([string]$cs.Manufacturer -match '(?i)acer') {
        if (Get-CimClass -Namespace root\WMI -ClassName AcerGamingFunction -ErrorAction SilentlyContinue) { $ventiladores = 'Acer' }
    }
    $monitores = @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBasicDisplayParams -ErrorAction SilentlyContinue | Where-Object { $_.Active }).Count

    # Discos: directo por CIM (rápido); el comando Get-PhysicalDisk solo si eso falla.
    $discos = @()
    try {
        foreach ($d in @(Get-CimInstance -Namespace 'root\Microsoft\Windows\Storage' -ClassName MSFT_PhysicalDisk -ErrorAction Stop)) {
            $discos += [pscustomobject]@{ Tipo = (Get-TipoDisco $d.MediaType); TamanoGB = [int]([double]$d.Size / 1GB) }
        }
    } catch { }
    if ($discos.Count -eq 0) {
        try {
            foreach ($d in (Get-PhysicalDisk -ErrorAction Stop)) { $discos += [pscustomobject]@{ Tipo = [string]$d.MediaType; TamanoGB = [int]($d.Size / 1GB) } }
        } catch { }
    }

    $velocidad = 0
    foreach ($m in $mem) { $s = [int]$m.ConfiguredClockSpeed; if (-not $s) { $s = [int]$m.Speed }; if ($s -gt $velocidad) { $velocidad = $s } }

    $hayBat = ($bat.Count -gt 0)
    $cargador = $true
    if ($hayBat) { $cargador = @(2, 6, 7, 8, 9) -contains [int]$bat[0].BatteryStatus }   # 2 = conectado a corriente

    $ab = Buscar-Programa @("${env:ProgramFiles(x86)}\MSI Afterburner\MSIAfterburner.exe", "$env:ProgramFiles\MSI Afterburner\MSIAfterburner.exe")
    $rt = Buscar-Programa @("${env:ProgramFiles(x86)}\RivaTuner Statistics Server\RTSS.exe", "$env:ProgramFiles\RivaTuner Statistics Server\RTSS.exe")

    $planes = (powercfg /list 2>$null) -join ' '
    $p = [pscustomobject]@{
        Simulado   = $false
        Fabricante = if ($cs) { [string]$cs.Manufacturer } else { '' }
        Modelo     = if ($cs) { [string]$cs.Model } else { '' }
        Tipo       = Get-TipoEquipo -TiposChasis ([int[]]@($enc.ChassisTypes)) -HayBateria $hayBat
        CPU = [pscustomobject]@{
            Nombre  = ([string]$cpu.Name).Trim() -replace '\s+', ' '
            Marca   = if ($cpu.Manufacturer -match 'Intel') { 'Intel' } elseif ($cpu.Manufacturer -match 'AMD') { 'AMD' } else { 'Otra' }
            Nucleos = [int]$cpu.NumberOfCores; Hilos = [int]$cpu.NumberOfLogicalProcessors; MaxMHz = [int]$cpu.MaxClockSpeed
        }
        GPUs = $gpus
        RAM = [pscustomobject]@{ TotalGB = [math]::Round([double]$cs.TotalPhysicalMemory / 1GB, 1); Modulos = $mem.Count; MHz = $velocidad }
        Pantallas = $pantallas
        Topologia = $topologia
        MonitoresActivos = $monitores
        ControlVentiladores = $ventiladores
        Bateria = [pscustomobject]@{ Presente = $hayBat; Cargador = $cargador }
        Discos = $discos
        Windows = [pscustomobject]@{ Nombre = [string]$os.Caption; Build = [int]$os.BuildNumber }
        Herramientas = [pscustomobject]@{ Afterburner = $ab; RTSS = $rt; NvidiaSmi = $smi }
        Energia = [pscustomobject]@{ PlanAltoRendimiento = ($planes -match '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') }
    }
    return (Completar-Perfil $p)
}

# Copia sin datos personales, para guardar o enviar con un registro.
function Get-PerfilAnonimo($P) {
    $t = $P | ConvertTo-Json -Depth 6
    return (Quitar-DatosPersonales $t)
}
