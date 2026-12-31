# ==========================================================================
#  MODO JUEGO (versión B) - Acciones.ps1
#  Aplica el plan y lo deshace. Cada cambio se anota en el diario ANTES
#  de hacerse, con el valor anterior, para que Restaurar PC siempre pueda
#  volver atrás (también si la PC se apagó a mitad de camino).
#  Con -Prueba no cambia nada del sistema: solo anota lo que haría.
# ==========================================================================

$Script:GuidSubProcesador = '54533251-82be-4824-96c1-47b60b740d00'
$Script:GuidImpulso       = 'be337238-0d82-4146-a960-4f3749d470c7'   # PERFBOOSTMODE
$Script:GuidAltoRend      = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$Script:OverlayMejorRend  = 'ded574b5-45a0-4f42-8737-46345c09c238'
$Script:OverlayEquilibrado = '00000000-0000-0000-0000-000000000000'
$Script:GuidCPUMax        = 'bc5038f7-23e0-4960-96da-33abaf5935ec'   # PROCTHROTTLEMAX (estado máximo del procesador)
$Script:GuidSubUSB        = '2a737441-1930-4402-8d77-b2bebba308a3'
$Script:GuidSuspUSB       = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'   # suspensión selectiva de USB
# Telemetría y búsqueda de Windows; 0.1.25: McAfee WebAdvisor (viene instalado en muchas
# laptops nuevas y revisa cada página y descarga en segundo plano). Por nombre o por el
# nombre que muestra Windows.
$Script:ServiciosPausables = @('DiagTrack', 'WSearch', 'McAfee WebAdvisor')
$Script:GpuPreferencias   = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'

$Script:CodigoVisual = @'
[StructLayout(LayoutKind.Sequential)] public struct ANIMATIONINFO { public uint cbSize; public int iMinAnimate; }
[DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfo(uint a, uint b, ref ANIMATIONINFO c, uint d);
[DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfo(uint a, uint b, ref bool c, uint d);
[DllImport("user32.dll", SetLastError = true)] static extern bool SystemParametersInfo(uint a, uint b, IntPtr c, uint d);
public static int LeerAnimacion() { var ai = new ANIMATIONINFO(); ai.cbSize = (uint)Marshal.SizeOf(ai); SystemParametersInfo(0x0048, ai.cbSize, ref ai, 0); return ai.iMinAnimate; }
public static bool PonerAnimacion(int v) { var ai = new ANIMATIONINFO(); ai.cbSize = (uint)Marshal.SizeOf(ai); ai.iMinAnimate = v; return SystemParametersInfo(0x0049, ai.cbSize, ref ai, 3); }
public static bool LeerAreaCliente() { bool v = true; SystemParametersInfo(0x1042, 0, ref v, 0); return v; }
public static bool PonerAreaCliente(bool v) { return SystemParametersInfo(0x1043, 0, new IntPtr(v ? 1 : 0), 3); }
'@
function Cargar-Visual {
    if ('ModoJuegoB.Visual' -as [type]) { return $true }
    [void](Cargar-Nativo); if ('ModoJuegoB.Visual' -as [type]) { return $true }
    try { Add-Type -Namespace ModoJuegoB -Name Visual -MemberDefinition $Script:CodigoVisual -ErrorAction Stop; return $true }
    catch { Escribir-Log "No se pudieron preparar las animaciones: $($_.Exception.Message)" 'aviso'; return $false }
}

$Script:Registro = @{
    AjustesWindows = @(
        @{ Ruta = 'HKCU:\Software\Microsoft\GameBar'; Nombre = 'AutoGameModeEnabled'; Valor = 1 }
        @{ Ruta = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Nombre = 'AppCaptureEnabled'; Valor = 0 }
        @{ Ruta = 'HKCU:\System\GameConfigStore'; Nombre = 'GameDVR_Enabled'; Valor = 0 }
        @{ Ruta = 'HKCU:\Software\Microsoft\GameBar'; Nombre = 'AllowAutoGameMode'; Valor = 1 }
        @{ Ruta = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications'; Nombre = 'ToastEnabled'; Valor = 0 }
    )
    Visual = @(
        @{ Ruta = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Nombre = 'EnableTransparency'; Valor = 0 }
    )
    # 0.1.25: "Reanudar en este PC" (lo de Enlace Móvil que sigue abierto aunque se cierre:
    # CrossDeviceResume). Solo si la clave existe, para no crearla en equipos que no la usan.
    Reanudar = @(
        @{ Ruta = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration'; Nombre = 'IsResumeAllowed'; Valor = 0; SoloSiExiste = $true }
    )
    AppsSegundoPlano = @(
        @{ Ruta = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'; Nombre = 'GlobalUserDisabled'; Valor = 1 }
        @{ Ruta = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Nombre = 'BackgroundAppGlobalToggle'; Valor = 0 }
    )
}

function Cargar-Energia {
    if (-not (Es-Windows)) { return }
    if ('ModoJuegoB.Energia' -as [type]) { return }
    [void](Cargar-Nativo); if ('ModoJuegoB.Energia' -as [type]) { return }
    try {
        Add-Type -Namespace ModoJuegoB -Name Energia -MemberDefinition $Script:CodigoEnergia -ErrorAction Stop
    } catch { Escribir-Log "No se pudo cargar powrprof: $($_.Exception.Message)" 'aviso' }
}

function Get-PlanActivo {
    Cargar-Energia
    try {
        $ptr = [IntPtr]::Zero
        if ([ModoJuegoB.Energia]::PowerGetActiveScheme([IntPtr]::Zero, [ref]$ptr) -eq 0) {
            $g = [Runtime.InteropServices.Marshal]::PtrToStructure($ptr, [type][Guid])
            [void][ModoJuegoB.Energia]::LocalFree($ptr)
            return $g.ToString()
        }
    } catch { }
    $t = (powercfg /getactivescheme) -join ' '
    if ($t -match '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}') { return $Matches[0] }
    return $null
}

function Get-ValorAC([string]$Plan, [string]$Sub, [string]$Ajuste) {
    Cargar-Energia
    try {
        $p = [Guid]$Plan; $s = [Guid]$Sub; $a = [Guid]$Ajuste; [uint32]$v = 0
        if ([ModoJuegoB.Energia]::PowerReadACValueIndex([IntPtr]::Zero, [ref]$p, [ref]$s, [ref]$a, [ref]$v) -eq 0) { return [int]$v }
    } catch { }
    return $null
}

function Set-ValorAC([string]$Plan, [string]$Sub, [string]$Ajuste, [int]$Valor) {
    powercfg /setacvalueindex $Plan $Sub $Ajuste $Valor 2>$null | Out-Null
    if ($Plan -eq (Get-PlanActivo)) { powercfg /setactive $Plan 2>$null | Out-Null }
    return ((Get-ValorAC $Plan $Sub $Ajuste) -eq $Valor)
}

function Leer-ValorRegistro($Ruta, $Nombre) {
    $p = Get-ItemProperty -Path $Ruta -Name $Nombre -ErrorAction SilentlyContinue
    if ($null -ne $p) { return [pscustomobject]@{ Existia = $true; Valor = $p.$Nombre } }
    return [pscustomobject]@{ Existia = $false; Valor = $null }
}

function Poner-ValorRegistro($Ruta, $Nombre, $Valor) {
    if (-not (Test-Path $Ruta)) { New-Item -Path $Ruta -Force | Out-Null }
    New-ItemProperty -Path $Ruta -Name $Nombre -Value $Valor -PropertyType DWord -Force | Out-Null
}

# ---------- Aplicar ----------
function Aplicar-Plan {
    param($Plan, $Perfil, [switch]$Prueba, [scriptblock]$AlEmpezarAccion, [scriptblock]$AlTerminarAccion)
    # Aquí también: con ventana, esto corre en otro espacio de PowerShell que no ve la marca de ModoJuego.ps1.
    if ($Prueba) { $Script:SoloPrueba = $true }
    $diario = Iniciar-Diario $Plan.Nivel $Plan
    $hechos = New-Object System.Collections.ArrayList
    $esAdmin = Es-Administrador
    foreach ($a in $Plan.Acciones) {
        $h = $null
        if ($AlEmpezarAccion) { try { $null = & $AlEmpezarAccion $a } catch { } }
        if ($a.Admin -and -not $esAdmin -and -not $Prueba) {
            # Un paso opcional que se salta no es una falla: Restaurar PC no tiene nada que deshacer.
            $h = [pscustomobject]@{ Id = $a.Id; Ok = [bool]$a.Opcional; Texto = "$($a.Texto): omitido, hace falta permiso de administrador"; Detalles = @(); Avisos = @() }
            Escribir-Log "$($a.Id) omitido: sin permiso de administrador" 'aviso'
        } else {
            try {
                $r = & "Aplicar-$($a.Id)" -Accion $a -Diario $diario -Perfil $Perfil -Prueba:$Prueba
                if ($null -eq $r) { $r = $true }
                if ($r -is [bool]) { $h = [pscustomobject]@{ Id = $a.Id; Ok = [bool]$r; Texto = $a.Texto; Detalles = @(); Avisos = @() } }
                else {
                    $r = @($r)[-1]
                    $h = [pscustomobject]@{ Id = $a.Id; Ok = [bool]$r.Ok; Texto = $(if ($r.Texto) { [string]$r.Texto } else { $a.Texto })
                                            Detalles = @(Como-Arreglo $r.Detalles); Avisos = @(Como-Arreglo $r.Avisos) }
                }
                Escribir-Log ("{0}: {1} - {2}" -f $a.Id, $(if ($h.Ok) { 'aplicado' } else { 'no se pudo' }), $h.Texto)
                foreach ($d in $h.Detalles) { Escribir-Log "  $d" }
                foreach ($d in $h.Avisos) { Escribir-Log "  $d" 'aviso' }
            } catch {
                $h = [pscustomobject]@{ Id = $a.Id; Ok = $false; Texto = "$($a.Texto): error"; Detalles = @(); Avisos = @() }
                Escribir-Log ("{0}: error {1}" -f $a.Id, $_.Exception.Message) 'error'
            }
        }
        [void]$hechos.Add($h)
        if ($AlTerminarAccion) { try { $null = & $AlTerminarAccion $h } catch { } }
    }
    if ($diario.PSObject.Properties.Name -contains 'Completo') { $diario.Completo = $true; Guardar-Diario $diario }
    return @($hechos)
}

function Aplicar-Registro($Lista, $Diario, $Grupo, [switch]$Prueba) {
    foreach ($r in $Lista) {
        if ($r.SoloSiExiste -and -not $Prueba -and -not (Test-Path $r.Ruta)) { continue }
        $antes = if ($Prueba) { [pscustomobject]@{ Existia = $false; Valor = $null } } else { Leer-ValorRegistro $r.Ruta $r.Nombre }
        Anotar-Cambio $Diario 'Registro' ([pscustomobject]@{ Grupo = $Grupo; Ruta = $r.Ruta; Nombre = $r.Nombre; Existia = $antes.Existia; Antes = $antes.Valor })
        if (-not $Prueba) { Poner-ValorRegistro $r.Ruta $r.Nombre $r.Valor }
    }
    return $true
}
function Aplicar-AjustesWindows {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    [void](Aplicar-Registro $Script:Registro.AjustesWindows $Diario 'AjustesWindows' -Prueba:$Prueba)
    return (Aplicar-Registro $Script:Registro.Reanudar $Diario 'Reanudar' -Prueba:$Prueba)
}
function Aplicar-AppsSegundoPlano { param($Accion, $Diario, $Perfil, [switch]$Prueba) Aplicar-Registro $Script:Registro.AppsSegundoPlano $Diario 'AppsSegundoPlano' -Prueba:$Prueba }

# Transparencias y animación de minimizar/maximizar apagadas (menos trabajo para el escritorio).
# 0.1.28: "Mostrar animaciones" (área de cliente) ya no se apaga: los avisos de logros de Epic
# (una página web dentro del juego) la toman como "reducir movimiento" y se quedaban translúcidos.
function Aplicar-Visual {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    [void](Aplicar-Registro $Script:Registro.Visual $Diario 'Visual' -Prueba:$Prueba)
    if ($Prueba) { Anotar-Cambio $Diario 'Animaciones' ([pscustomobject]@{ Antes = 1 }); return $true }
    if (-not (Cargar-Visual)) { return $false }
    $antes = [ModoJuegoB.Visual]::LeerAnimacion()
    Anotar-Cambio $Diario 'Animaciones' ([pscustomobject]@{ Antes = $antes })
    return [ModoJuegoB.Visual]::PonerAnimacion(0)
}

# Que Windows no "duerma" los puertos USB para ahorrar energía (cortes del mando o los auriculares).
function Aplicar-SuspensionUSB {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $plan = if ($Prueba) { $Script:GuidAltoRend } else { Get-PlanActivo }
    $antes = if ($Prueba) { 1 } else { Get-ValorAC $plan $Script:GuidSubUSB $Script:GuidSuspUSB }
    if ($null -eq $antes) { return [pscustomobject]@{ Ok = $true; Texto = 'Este equipo no tiene el ajuste de suspensión de USB: no hacía falta cambiarlo' } }
    Anotar-Cambio $Diario 'SuspensionUSB' ([pscustomobject]@{ Plan = $plan; Antes = $antes })
    if ($Prueba -or [int]$antes -eq 0) { return $true }
    return (Set-ValorAC $plan $Script:GuidSubUSB $Script:GuidSuspUSB 0)
}

# Pausa la telemetría y la búsqueda de Windows mientras se juega (vuelven con Restaurar PC).
# Texto del paso de servicios al restaurar, según lo que se había pausado (0.1.25).
function Get-TextoServicios([string[]]$Lista) {
    $l = @($Lista | Where-Object { $_ })
    if ($l.Count -eq 0) { return 'Servicios: no se había pausado ninguno' }
    $partes = @()
    if (@($l | Where-Object { $_ -eq 'DiagTrack' -or $_ -eq 'WSearch' }).Count -gt 0) { $partes += 'telemetría y búsqueda de Windows' }
    if (@($l | Where-Object { $_ -match '(?i)mcafee|webadvisor' }).Count -gt 0) { $partes += 'McAfee WebAdvisor' }
    $otros = @($l | Where-Object { $_ -ne 'DiagTrack' -and $_ -ne 'WSearch' -and $_ -notmatch '(?i)mcafee|webadvisor' })
    $partes += $otros
    return "Servicios: $($partes -join ', ')"
}

function Aplicar-Servicios {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $activos = @()
    if (-not $Prueba) {
        foreach ($n in $Script:ServiciosPausables) {
            $s = Get-Service -Name $n -ErrorAction SilentlyContinue
            if (-not $s) { $s = Get-Service -DisplayName $n -ErrorAction SilentlyContinue | Select-Object -First 1 }
            if ($s -and $s.Status -eq 'Running' -and $activos -notcontains $s.Name) { $activos += $s.Name }
        }
    }
    Anotar-Cambio $Diario 'Servicios' ([pscustomobject]@{ Detenidos = @($activos) })
    if ($Prueba) { return $true }
    if ($activos.Count -eq 0) { return [pscustomobject]@{ Ok = $true; Texto = 'Los servicios que se pausan ya estaban detenidos' } }
    $fallos = @()
    foreach ($n in $activos) { try { Stop-Service -Name $n -NoWait -ErrorAction Stop } catch { $fallos += $n } }
    return [pscustomobject]@{ Ok = ($fallos.Count -eq 0); Texto = $Accion.Texto; Detalles = @("Pausados: $($activos -join ', ')"); Avisos = @($fallos | ForEach-Object { "No se pudo pausar $_" }) }
}

function Aplicar-Energia {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    if ($Accion.Parametros.Modo -eq 'PlanAltoRendimiento') {
        $antes = if ($Prueba) { 'prueba' } else { Get-PlanActivo }
        Anotar-Cambio $Diario 'PlanEnergia' ([pscustomobject]@{ Antes = $antes })
        if ($Prueba) { return $true }
        powercfg /setactive $Script:GuidAltoRend 2>$null | Out-Null
        return ((Get-PlanActivo) -eq $Script:GuidAltoRend)
    }
    Cargar-Energia
    $antes = $null
    if (-not $Prueba) { try { $g = [Guid]::Empty; if ([ModoJuegoB.Energia]::PowerGetEffectiveOverlayScheme([ref]$g) -eq 0) { $antes = $g.ToString() } } catch { } }
    Anotar-Cambio $Diario 'ModoEnergia' ([pscustomobject]@{ Antes = $antes })
    if ($Prueba) { return $true }
    $destino = if ($Accion.Parametros.Modo -eq 'Equilibrado') { $Script:OverlayEquilibrado } else { $Script:OverlayMejorRend }
    try { return ([ModoJuegoB.Energia]::PowerSetActiveOverlayScheme([Guid]$destino) -eq 0) } catch { return $false }
}

function Aplicar-ImpulsoCPU {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $plan = if ($Prueba) { '00000000-0000-0000-0000-000000000000' } else { Get-PlanActivo }
    $antes = if ($Prueba) { 2 } else { Get-ValorAC $plan $Script:GuidSubProcesador $Script:GuidImpulso }
    if ($null -eq $antes) { $antes = 2 }   # valor de fábrica de Windows: Agresivo
    # Turbo apagado de verdad (como la versión A): sin impulso y procesador al 99 %.
    # Algunos juegos y modos de energía se saltan uno de los dos, pero no ambos.
    $conTope = ([int]$Accion.Parametros.Modo -eq 0)
    $antesMax = $null
    if ($conTope) { $antesMax = if ($Prueba) { 100 } else { Get-ValorAC $plan $Script:GuidSubProcesador $Script:GuidCPUMax }; if ($null -eq $antesMax) { $antesMax = 100 } }
    Anotar-Cambio $Diario 'ImpulsoCPU' ([pscustomobject]@{ Plan = $plan; Antes = $antes; AntesMax = $antesMax })
    if ($Prueba) { return $true }
    $ok = Set-ValorAC $plan $Script:GuidSubProcesador $Script:GuidImpulso ([int]$Accion.Parametros.Modo)
    if ($conTope -and [int]$antesMax -gt 99) { $ok = (Set-ValorAC $plan $Script:GuidSubProcesador $Script:GuidCPUMax 99) -and $ok }
    return $ok
}

function Aplicar-LimiteGPU {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $smi = $Perfil.Herramientas.NvidiaSmi
    $g = $Accion.Parametros
    Anotar-Cambio $Diario 'LimiteGPU' ([pscustomobject]@{ Smi = $smi })
    Guardar-Json (Get-RutaDatos 'gpu-ajustes.json') ([pscustomobject]@{
        Smi = $smi; LimiteMHz = [int]$g.MHz; FrenoC = $g.FrenoC; FrenoSeg = $g.FrenoSeg; FrenoMHz = [int]$g.FrenoMHz; FrenoPct = [double]$g.FrenoPct; FrenoAplicado = $false })
    if ($Prueba) { return $true }
    if ([int]$g.MHz -le 0) { return $true }   # sin tope fijo: solo freno por calor (lo vigila el registrador)
    # Si MSI Afterburner acaba de abrirse, darle tiempo a aplicar su perfil de relojes:
    # el límite se pone después, porque si no Afterburner lo borra (segunda prueba, 0.1.3).
    $ab = @(Get-Process MSIAfterburner -ErrorAction SilentlyContinue)[0]
    if ($ab) { try { $falta = 8000 - ((Get-Date) - $ab.StartTime).TotalMilliseconds; if ($falta -gt 0) { Esperar ([int]$falta) } } catch { } }
    $salida = (& $smi -lgc "0,$($g.MHz)" 2>&1 | Out-String).Trim()
    $ok = ($LASTEXITCODE -eq 0)
    Escribir-Log ("nvidia-smi -lgc 0,{0}: código {1}. {2}" -f $g.MHz, $LASTEXITCODE, ($salida -replace '\s+', ' ')) $(if ($ok) { 'info' } else { 'aviso' })
    # El registrador vigila cada segundo que la gráfica no pase del límite y lo vuelve a poner si hace falta.
    return $ok
}

function Get-ArchivoPerfilRTSS($Perfil) {
    if (-not $Perfil.Herramientas.RTSS) { return $null }
    return [IO.Path]::Combine((Split-Path $Perfil.Herramientas.RTSS -Parent), 'Profiles', 'Global')
}

function Set-LimiteRTSS([string]$Archivo, [int]$FPS) {
    # Cambia (o agrega) Limit= en la sección [Framerate] del perfil global de RivaTuner.
    $lineas = @(Get-Content $Archivo -Encoding Default)
    $salida = New-Object System.Collections.ArrayList
    $enSeccion = $false; $puesto = $false
    foreach ($l in $lineas) {
        if ($l -match '^\s*\[(.+)\]\s*$') {
            if ($enSeccion -and -not $puesto) { [void]$salida.Add("Limit=$FPS"); $puesto = $true }
            $enSeccion = ($Matches[1] -eq 'Framerate')
        } elseif ($enSeccion -and $l -match '^\s*Limit\s*=') { [void]$salida.Add("Limit=$FPS"); $puesto = $true; continue }
        [void]$salida.Add($l)
    }
    if (-not $puesto) {
        if (-not $enSeccion) { [void]$salida.Add('[Framerate]') }
        [void]$salida.Add("Limit=$FPS")
    }
    Set-Content -Path $Archivo -Value $salida -Encoding Default
}

function Get-LimiteRTSS([string]$Archivo) {
    $enSeccion = $false
    foreach ($l in (Get-Content $Archivo -Encoding Default)) {
        if ($l -match '^\s*\[(.+)\]\s*$') { $enSeccion = ($Matches[1] -eq 'Framerate'); continue }
        if ($enSeccion -and $l -match '^\s*Limit\s*=\s*(\d+)') { return [int]$Matches[1] }
    }
    return 0
}

function Reiniciar-RTSS($Perfil) {
    $p = Get-Process RTSS -ErrorAction SilentlyContinue
    if (-not $p) { return }
    $p | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 800
    [void](Abrir-Desligado $Perfil.Herramientas.RTSS)
}

# Superposición de Epic (logros, amigos): RivaTuner se le engancha con el perfil global
# y puede dejarla sin dibujar (tercera prueba: los logros no aparecían). Un perfil propio
# con la detección apagada la deja en paz. Se borra (o se devuelve) al restaurar.
$Script:ProgramasSinRTSS = @('EOSOverlayRenderer-Win64-Shipping.exe')

function Get-TextoPerfilSinGancho([string]$Antes) {
    $salida = New-Object System.Collections.ArrayList
    $enSeccion = $false; $puesto = $false; $haySeccion = $false
    foreach ($l in @($Antes -split "`r?`n")) {
        if ($l -match '^\s*\[(.+)\]\s*$') {
            if ($enSeccion -and -not $puesto) { [void]$salida.Add('EnableHooking=0'); $puesto = $true }
            $enSeccion = ($Matches[1] -eq 'Hooking'); if ($enSeccion) { $haySeccion = $true }
        } elseif ($enSeccion -and $l -match '^\s*EnableHooking\s*=') { [void]$salida.Add('EnableHooking=0'); $puesto = $true; continue }
        if ($l -ne '' -or $salida.Count -gt 0) { [void]$salida.Add($l) }
    }
    if (-not $puesto) {
        if (-not $haySeccion -or -not $enSeccion) { [void]$salida.Add('[Hooking]') }
        [void]$salida.Add('EnableHooking=0')
    }
    return (($salida | Where-Object { $null -ne $_ }) -join "`r`n").Trim() + "`r`n"
}

# Opción "RivaTuner fuera de los juegos de Epic": los juegos instalados se leen de los
# manifiestos del lanzador de Epic. Se queda con los ejecutables del juego y deja fuera
# los de errores, instaladores y ayudantes.
function Es-ExeDeJuegoEpic([string]$Nombre) {
    if (-not $Nombre -or $Nombre -notmatch '\.exe$') { return $false }
    $n = [IO.Path]::GetFileName($Nombre)
    if ($n -match '(?i)crash|report|unrealcef|epicwebhelper|eosoverlay|easyanticheat|battleye|prereq|redist|vcredist|directx|dxsetup|setup|install|uninst|unins\d*|launcher|helper|updater|bootstrap') { return $false }
    return $true
}

function Get-ExesJuegosEpic([object[]]$Manifiestos) {
    $lista = New-Object System.Collections.ArrayList
    foreach ($m in $Manifiestos) {
        if (-not $m) { continue }
        $base = [string]$m.InstallLocation; $lanzar = [string]$m.LaunchExecutable
        $candidatos = @()
        if ($lanzar) { $candidatos += [IO.Path]::GetFileName(($lanzar -replace '/', '\')) }
        if ($m.PSObject.Properties['ExtraExes']) { $candidatos += @($m.ExtraExes) }
        foreach ($c in $candidatos) {
            if ((Es-ExeDeJuegoEpic $c) -and -not ($lista -contains $c)) { [void]$lista.Add($c) }
        }
    }
    return @($lista)
}

function Get-ExesShippingEn([string]$Base) {
    if (-not $Base -or -not (Test-Path $Base)) { return @() }
    # Unreal pone el ejecutable real en Binaries\Win64 con -Shipping al final.
    $dirs = @((Join-Path $Base (Join-Path 'Binaries' 'Win64')))
    foreach ($s in @(Get-ChildItem -LiteralPath $Base -Directory -ErrorAction SilentlyContinue)) {
        $dirs += (Join-Path $s.FullName (Join-Path 'Binaries' 'Win64'))
        # Un nivel más (0.1.15): algunos juegos ponen el proyecto dentro de otra carpeta.
        if (@('Engine', 'Content', 'Binaries', '.egstore') -notcontains $s.Name) {
            foreach ($s2 in @(Get-ChildItem -LiteralPath $s.FullName -Directory -ErrorAction SilentlyContinue)) {
                if (@('Engine', 'Content', 'Binaries', 'Saved') -notcontains $s2.Name) { $dirs += (Join-Path $s2.FullName (Join-Path 'Binaries' 'Win64')) }
            }
        }
    }
    $nombres = @()
    foreach ($d in $dirs) {
        if (-not (Test-Path -LiteralPath $d)) { continue }
        $nombres += @(Get-ChildItem -LiteralPath $d -Filter '*-Shipping*.exe' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    }
    return @($nombres | Select-Object -Unique | Select-Object -First 8)
}

# Solo las carpetas de instalación que dicen los manifiestos de Epic (rápido: no busca ejecutables).
function Get-CarpetasEpic {
    $carpeta = if ($env:ProgramData) { Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests' } else { $null }
    if (-not $carpeta -or -not (Test-Path $carpeta)) { return @() }
    $l = @()
    foreach ($f in @(Get-ChildItem $carpeta -Filter *.item -ErrorAction SilentlyContinue)) {
        try { $m = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json; if ($m.InstallLocation) { $l += [string]$m.InstallLocation } } catch { }
    }
    return @($l | Select-Object -Unique)
}

function Get-ManifiestosEpic {
    $carpeta = if ($env:ProgramData) { Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests' } else { $null }
    $salida = New-Object System.Collections.ArrayList
    $vistas = @{}
    if ($carpeta) { foreach ($f in @(Get-ChildItem $carpeta -Filter *.item -ErrorAction SilentlyContinue)) {
        try {
            $m = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $base = [string]$m.InstallLocation
            if ($base) { $vistas[$base.TrimEnd('\').ToLower()] = $true }
            [void]$salida.Add([pscustomobject]@{ InstallLocation = $base; LaunchExecutable = [string]$m.LaunchExecutable; ExtraExes = @(Get-ExesShippingEn $base) })
        } catch { }
    } }
    # El lanzador nuevo de Epic no siempre deja manifiestos (laptop de pruebas, 0.1.8): también se
    # miran las carpetas "Epic Games" de cada disco; cada subcarpeta con .egstore es un juego.
    $raices = @()
    foreach ($r in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) { if ($r) { $raices += (Join-Path $r 'Epic Games') } }
    foreach ($d in @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) { if ($d.Root) { $raices += (Join-Path $d.Root 'Epic Games') } }
    foreach ($r in @($raices | Select-Object -Unique)) {
        if (-not (Test-Path $r)) { continue }
        foreach ($j in @(Get-ChildItem $r -Directory -ErrorAction SilentlyContinue)) {
            if ($j.Name -eq 'Launcher' -or -not (Test-Path (Join-Path $j.FullName '.egstore'))) { continue }
            $clave = $j.FullName.TrimEnd('\').ToLower()
            if ($vistas.ContainsKey($clave)) { continue }
            $vistas[$clave] = $true
            $exes = @(Get-ExesShippingEn $j.FullName) + @(Get-ChildItem $j.FullName -Filter *.exe -File -ErrorAction SilentlyContinue | Select-Object -First 4 | ForEach-Object { $_.Name })
            [void]$salida.Add([pscustomobject]@{ InstallLocation = $j.FullName; LaunchExecutable = ''; ExtraExes = $exes })
        }
    }
    return @($salida)
}

function Get-ProgramasSinRTSS($Accion, [switch]$Prueba) {
    $lista = @($Script:ProgramasSinRTSS)
    if ($Accion -and $Accion.Parametros -and $Accion.Parametros.FueraEpic) {
        if ($Prueba) { $lista += 'JuegoDeEpic-Win64-Shipping.exe' }
        else { foreach ($e in @(Get-ExesJuegosEpic @(Get-ManifiestosEpic))) { if ($lista -notcontains $e) { $lista += $e } } }
    }
    return @($lista)
}

function Aplicar-PerfilEOS {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $cambio = $false
    $carpeta = if ($Perfil.Herramientas.RTSS) { [IO.Path]::Combine((Split-Path $Perfil.Herramientas.RTSS -Parent), 'Profiles') } else { $null }
    foreach ($exe in @(Get-ProgramasSinRTSS $Accion -Prueba:$Prueba)) {
        $archivo = if ($carpeta) { Join-Path $carpeta "$exe.cfg" } else { "$exe.cfg" }
        if ($Prueba) { Anotar-Cambio $Diario 'PerfilEOS' ([pscustomobject]@{ Archivo = $archivo; Existia = $false; Antes = '' }); continue }
        if (-not $carpeta -or -not (Test-Path $carpeta)) { return $false }
        $existia = Test-Path $archivo
        $antes = if ($existia) { [IO.File]::ReadAllText($archivo, [Text.Encoding]::Default) } else { '' }
        $nuevo = Get-TextoPerfilSinGancho $antes
        if ($existia -and $antes -eq $nuevo) { continue }
        Anotar-Cambio $Diario 'PerfilEOS' ([pscustomobject]@{ Archivo = $archivo; Existia = $existia; Antes = $antes })
        [IO.File]::WriteAllText($archivo, $nuevo, [Text.Encoding]::Default)
        $cambio = $true
    }
    # RivaTuner lee los perfiles al arrancar. Si no hay tope de FPS (que ya lo reinicia), se reinicia aquí.
    if ($cambio -and $Accion.Parametros -and $Accion.Parametros.Reiniciar) { Reiniciar-RTSS $Perfil }
    return $true
}

function Aplicar-TopeFPS {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $archivo = Get-ArchivoPerfilRTSS $Perfil
    if ($Prueba) { Anotar-Cambio $Diario 'TopeFPS' ([pscustomobject]@{ Archivo = $archivo; Antes = 0 }); return $true }
    if (-not $archivo -or -not (Test-Path $archivo)) { return $false }
    $antes = Get-LimiteRTSS $archivo
    if ($antes -eq [int]$Accion.Parametros.FPS) { return $true }
    Anotar-Cambio $Diario 'TopeFPS' ([pscustomobject]@{ Archivo = $archivo; Antes = $antes })
    Set-LimiteRTSS $archivo ([int]$Accion.Parametros.FPS)
    Reiniciar-RTSS $Perfil
    return $true
}

function Aplicar-Registrador {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $script = Join-Path $Script:RaizApp 'Registrador.ps1'
    if ($Prueba) { Anotar-Cambio $Diario 'Registrador' ([pscustomobject]@{ PID = 0 }); return $true }
    if ($Accion.Parametros) {
        $par = $Accion.Parametros
        # Carpetas de los juegos de Epic (también las elegidas por el usuario), para saber al
        # detectar el juego si es de Epic o de Steam y cerrar el lanzador que no usa.
        if ($par.CerrarTienda) {
            $carpetas = @()
            try { $carpetas = @(Get-CarpetasEpic) } catch { }
            $par = $par | Select-Object *
            $par | Add-Member -Force NoteProperty CarpetasEpic @($carpetas)
        }
        # 0.1.35: los ventiladores solo se suben si en ESTA sesión Boost los puso en personalizado y lo
        # anotó en el diario (así Recovery los devuelve). Si no, el registrador no los toca.
        if ($par.VentiladoresMax) {
            $ventSesion = @(@(Como-Arreglo $Diario.Cambios) | Where-Object { $_.Tipo -eq 'VentiladoresAcer' -and $_.Datos -and $null -ne $_.Datos.Antes })
            if ($ventSesion.Count -eq 0) { $par = $par | Select-Object *; $par.VentiladoresMax = $false }
        }
        Guardar-Json (Get-RutaDatos 'registrador-ajustes.json') $par
    }
    # 0.1.33: si quedó algo sin deshacer de una partida anterior (un Recovery que falló), se deshace
    # antes de empezar con el mismo Restaurar-CambiosJuego; lo que aún no se pueda queda anotado.
    if (-not $Prueba -and (Test-Path (Get-RutaDatos 'juego-cambios.json'))) { try { [void](Restaurar-CambiosJuego) } catch { } }
    $exe = (Get-Process -Id $PID).Path
    $p = Start-Process -FilePath $exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$script`"") -WindowStyle Hidden -PassThru
    try { $p.PriorityClass = 'Idle' } catch { }
    Anotar-Cambio $Diario 'Registrador' ([pscustomobject]@{ PID = $p.Id })
    return $true
}

# ---------- Deshacer ----------
function Restaurar-Todo {
    param([switch]$Prueba, [scriptblock]$AlTerminarPaso)
    if ($Prueba) { $Script:SoloPrueba = $true }
    $diario = Leer-Diario
    $pendientes = @(Leer-Pendientes)
    $res = New-Object System.Collections.ArrayList
    if (-not $diario -and $pendientes.Count -eq 0) {
        [void]$res.Add([pscustomobject]@{ Tipo = 'Nada'; Ok = $true; Texto = $Script:TextoNadaQueRecuperar })
        return @($res)
    }
    # Primero lo de esta sesión (en orden inverso) y después lo pendiente de antes (0.1.26)
    $cambios = @(); if ($diario) { $cambios = @(Como-Arreglo $diario.Cambios); [array]::Reverse($cambios) }
    $viejos = @($pendientes); [array]::Reverse($viejos)
    $cambios = @($cambios) + @($viejos)
    $fallidos = New-Object System.Collections.ArrayList
    $pantallaFaltante = $false
    foreach ($c in $cambios) {
        $ok = $true; $texto = $c.Tipo
        try {
            switch ($c.Tipo) {
                'Registro' {
                    $texto = $(switch ($c.Datos.Grupo) { 'AppsSegundoPlano' { 'Apps de la Tienda en segundo plano' } 'Visual' { 'Transparencias de Windows' } 'Reanudar' { 'Reanudar en este PC (Enlace Móvil)' } default { 'Modo de juego, notificaciones y grabación de Windows' } })
                    if (-not $Prueba) {
                        if ($c.Datos.Existia) { Poner-ValorRegistro $c.Datos.Ruta $c.Datos.Nombre $c.Datos.Antes }
                        else { Remove-ItemProperty -Path $c.Datos.Ruta -Name $c.Datos.Nombre -ErrorAction SilentlyContinue }
                    }
                }
                'PlanEnergia' {
                    $texto = 'Plan de energía'
                    if (-not $Prueba -and $c.Datos.Antes) { powercfg /setactive $c.Datos.Antes 2>$null | Out-Null; $ok = ((Get-PlanActivo) -eq $c.Datos.Antes) }
                }
                'ModoEnergia' {
                    $texto = 'Modo de energía'
                    $previo = if ($c.Datos.Antes) { $c.Datos.Antes } else { '00000000-0000-0000-0000-000000000000' }
                    if (-not $Prueba) { Cargar-Energia; $ok = ([ModoJuegoB.Energia]::PowerSetActiveOverlayScheme([Guid]$previo) -eq 0) }
                }
                'ImpulsoCPU' {
                    $texto = 'Turbo del procesador'
                    if (-not $Prueba) {
                        $ok = Set-ValorAC $c.Datos.Plan $Script:GuidSubProcesador $Script:GuidImpulso ([int]$c.Datos.Antes)
                        if ($null -ne $c.Datos.AntesMax) { $ok = (Set-ValorAC $c.Datos.Plan $Script:GuidSubProcesador $Script:GuidCPUMax ([int]$c.Datos.AntesMax)) -and $ok }
                    }
                }
                'Animaciones' {
                    $texto = 'Animaciones de Windows'
                    if (-not $Prueba -and (Cargar-Visual)) {
                        $ok = [ModoJuegoB.Visual]::PonerAnimacion([int]$c.Datos.Antes)
                        # Diarios anteriores a la 0.1.28 también apagaban "Mostrar animaciones"
                        if ($c.Datos.PSObject.Properties.Name -contains 'AreaAntes') { $ok = ([ModoJuegoB.Visual]::PonerAreaCliente([bool]$c.Datos.AreaAntes)) -and $ok }
                    }
                }
                'SuspensionUSB' {
                    $texto = 'Ahorro de energía de los puertos USB'
                    if (-not $Prueba) { $ok = Set-ValorAC $c.Datos.Plan $Script:GuidSubUSB $Script:GuidSuspUSB ([int]$c.Datos.Antes) }
                }
                'Servicios' {
                    $lista = @(Como-Arreglo $c.Datos.Detenidos)
                    $texto = Get-TextoServicios $lista
                    if ($lista.Count -eq 0) { $texto = 'Servicios: no se había pausado ninguno' }
                    elseif (-not $Prueba) {
                        if (Es-Administrador) { foreach ($n in $lista) { try { Start-Service -Name $n -ErrorAction Stop } catch { $ok = $false } } }
                        else { $ok = $false; $texto = 'Servicios: hace falta permiso de administrador para volver a encenderlos' }
                    }
                }
                'LimiteGPU' {
                    $texto = 'Límite de la gráfica'
                    if (-not $Prueba -and $c.Datos.Smi) {
                        if (Es-Administrador) { & $c.Datos.Smi -rgc 2>&1 | Out-Null; $ok = ($LASTEXITCODE -eq 0) }
                        else { $ok = $false; $texto = 'Límite de la gráfica: hace falta permiso de administrador para quitarlo' }
                    }
                }
                'TopeFPS' {
                    $texto = 'Tope de FPS'
                    if (-not $Prueba -and $c.Datos.Archivo -and (Test-Path $c.Datos.Archivo)) {
                        Set-LimiteRTSS $c.Datos.Archivo ([int]$c.Datos.Antes)
                        $perf = [pscustomobject]@{ Herramientas = [pscustomobject]@{ RTSS = (Join-Path (Split-Path (Split-Path $c.Datos.Archivo -Parent) -Parent) 'RTSS.exe') } }
                        Reiniciar-RTSS $perf
                    }
                }
                'PantallaJuego' {
                    $texto = "Pantalla de $($c.Datos.Nombre)"
                    $ok = Restaurar-PantallaJuego $c.Datos -Prueba:$Prueba
                    if (-not $ok) { $texto = "Pantalla de $($c.Datos.Nombre): cierra el juego y vuelve a abrir Game Mode Recovery" }
                }
                'PerfilEOS' {
                    $texto = 'RivaTuner y la superposición de Epic'
                    if (-not $Prueba -and $c.Datos.Archivo) {
                        if (-not (Es-Administrador)) { $ok = $false; $texto = 'RivaTuner: hace falta permiso de administrador para devolver el perfil de Epic' }
                        elseif ($c.Datos.Existia) { [IO.File]::WriteAllText($c.Datos.Archivo, [string]$c.Datos.Antes, [Text.Encoding]::Default) }
                        else { Remove-Item $c.Datos.Archivo -Force -ErrorAction SilentlyContinue; $ok = -not (Test-Path $c.Datos.Archivo) }
                    }
                }
                'Registrador' {
                    $texto = 'Registro de la partida'
                    if (-not $Prueba) {
                        Detener-Registrador $c.Datos.PID
                        # Lo que el vigilante cambió al detectar el juego
                        $Script:FalloCambiosJuego = $false
                        $extra = Restaurar-CambiosJuego
                        if ($extra) { $texto = "Registro de la partida; $extra" }
                        if ($Script:FalloCambiosJuego) { $ok = $false; $texto = 'Registro de la partida: no se pudo devolver la prioridad de alguna superposición' }
                    }
                }
                'TareasPausadas' {
                    $lista = @(@(Como-Arreglo $c.Datos.Tareas) | Where-Object { $_ -and $_.Nombre })
                    $texto = $(if ($lista.Count -eq 0) { 'Tareas programadas: no se había pausado ninguna' } else { "Tarea que vuelve a abrir $((@($lista | ForEach-Object { $n = $_.Nombre; $p = @($Script:TareasQueReabren | Where-Object { $_.Nombre -eq $n }); if ($p.Count) { $p[0].Programa } else { $n } }) -join ', '))" })
                    if (-not $Prueba -and $lista.Count -gt 0) {
                        $ok = Restaurar-TareasPausadas $c.Datos
                        if (-not $ok) { $texto = "${texto}: no se pudo volver a encender (abre Game Mode Recovery y acepta el permiso de administrador)" }
                    }
                }
                'AppsCerradas' {
                    $texto = 'Programas cerrados'
                    if (-not $Prueba) {
                        $ab = @(Restaurar-AppsCerradas $c.Datos)
                        if ($ab.Count -gt 0) { $texto = "Abiertos de nuevo: $(($ab | Select-Object -Unique) -join ', ')" }
                        elseif (@(Como-Arreglo $c.Datos.Reabrir).Count -eq 0) { $texto = 'Programas: no había nada que volver a abrir' }
                    }
                }
                'Pantalla' {
                    $texto = 'Pantallas y frecuencias'
                    if (-not $Prueba) {
                        # 0.1.26: en "solo segunda pantalla" la de la laptop está apagada y no sale entre
                        # las activas; antes se tomaba como que faltaba y Recovery nunca terminaba.
                        # Primero se vuelve a la disposición de antes y luego se mira qué falta.
                        $antesT = [int]$c.Datos.TopologiaAntes
                        $faltan = @(Get-PantallasFaltantes @(Como-Arreglo $c.Datos.Modos) @(Leer-Pantallas))
                        if ($faltan.Count -gt 0 -and @(1, 2, 4, 8) -contains $antesT -and (Get-TopologiaActual) -ne $antesT) {
                            [void](Poner-Topologia $antesT); Esperar 4000
                            $faltan = @(Get-PantallasFaltantes @(Como-Arreglo $c.Datos.Modos) @(Leer-Pantallas))
                        }
                        if ($faltan.Count -gt 0) {
                            # De verdad falta (TV apagada): la imagen queda donde se vea y se termina luego.
                            $ok = $false; $pantallaFaltante = $true
                            $enLaptop = Dejar-ImagenVisible
                            $texto = "Pantallas: no encuentro $($faltan -join ', ').$(if ($enLaptop) { ' La imagen queda en la laptop.' }) Cuando la enciendas, abre Game Mode Recovery y quedan como antes"
                        } else {
                            $ok = Restaurar-Pantalla $c.Datos
                            if (-not $ok) { $pantallaFaltante = $true; $texto = 'Pantallas: no se pudieron dejar como estaban (usa Win+P y vuelve a abrir Game Mode Recovery)' }
                        }
                    }
                }
                'IconosEscritorio' {
                    $texto = 'Posición de los iconos del escritorio'
                    if (-not $Prueba) {
                        # Con las pantallas distintas a como estaban, Windows los volvería a mover: se espera.
                        if ($pantallaFaltante) { $ok = $false; $texto = 'Iconos del escritorio: se acomodan cuando las pantallas estén como antes (abre Game Mode Recovery entonces)' }
                        else { $ok = Restaurar-IconosEscritorio $c.Datos }
                    }
                }
                'Monitor' {
                    $texto = 'Monitor en juego (MSI Afterburner)'
                    if (-not $Prueba) {
                        if (Es-Administrador) { $ok = Restaurar-Monitor $c.Datos }
                        else { $ok = $false; $texto = 'MSI Afterburner: hace falta permiso de administrador para cerrarlo' }
                    }
                }
                'VentiladoresAcer' {
                    $texto = 'Ventiladores y modo de Acer'
                    if (-not $Prueba) {
                        if (Es-Administrador) { $ok = Restaurar-VentiladoresAcer $c.Datos }
                        else { $ok = $false; $texto = 'Ventiladores: hace falta permiso de administrador para devolverlos' }
                    }
                }
            }
        } catch { $ok = $false; Escribir-Log "Restaurar $($c.Tipo): $($_.Exception.Message)" 'error' }
        if (-not $ok) { [void]$fallidos.Add($c) }
        $paso = [pscustomobject]@{ Tipo = $c.Tipo; Ok = [bool]$ok; Texto = $texto }
        [void]$res.Add($paso)
        if ($AlTerminarPaso) { try { $null = & $AlTerminarPaso $paso } catch { } }
        Escribir-Log ("Restaurar {0}: {1}" -f $texto, $(if ($ok) { 'ok' } else { 'FALLÓ' })) $(if ($ok) { 'info' } else { 'error' })
    }
    # 0.1.26: el diario se cierra siempre; lo que falló queda en pendientes.json para el próximo
    # Recovery. Antes el diario se conservaba y Boost se quedaba "activo" sin salida.
    $f = @($fallidos); [array]::Reverse($f)
    Guardar-Pendientes $f
    if ($diario) { Cerrar-Diario }
    return @($res)
}

function Detener-Registrador($IdProceso) {
    $alto = Get-RutaDatos 'registrador.detener'
    Set-Content -Path $alto -Value (Get-Date).ToString('s')
    if (-not $IdProceso) { return }
    for ($i = 0; $i -lt 10; $i++) {
        if (-not (Get-Process -Id $IdProceso -ErrorAction SilentlyContinue)) { break }
        Start-Sleep -Milliseconds 500
    }
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$IdProceso" -ErrorAction SilentlyContinue
    if ($p -and $p.CommandLine -match 'Registrador\.ps1') { Stop-Process -Id $IdProceso -Force -ErrorAction SilentlyContinue }
}

# Deshace lo que el registrador cambió al detectar el juego (archivo juego-cambios.json):
# la preferencia de gráfica del juego, la tienda que se cerró y la prioridad de las
# superposiciones (solo si la dejó anotada una versión anterior, de la 0.1.30 a la 0.1.32).
# La prioridad del juego no se toca desde la 0.1.33.
function Restaurar-CambiosJuego {
    $ruta = Get-RutaDatos 'juego-cambios.json'
    $d = Leer-Json $ruta
    if (-not $d) { return '' }
    $partes = @()
    foreach ($g in @(Como-Arreglo $d.Gpu)) {
        try {
            if ($g.Existia) { Set-ItemProperty -Path $Script:GpuPreferencias -Name $g.Ruta -Value ([string]$g.Antes) -ErrorAction Stop }
            else { Remove-ItemProperty -Path $Script:GpuPreferencias -Name $g.Ruta -ErrorAction SilentlyContinue }
        } catch { Escribir-Log "No se pudo devolver la preferencia de gráfica: $($_.Exception.Message)" 'aviso' }
    }
    if (@(Como-Arreglo $d.Gpu).Count -gt 0) { $partes += 'preferencia de gráfica del juego como estaba' }
    foreach ($t in @(Como-Arreglo $d.Tiendas)) {
        if ($t.Ruta -and (Test-Path $t.Ruta) -and -not (Get-Process -Name $t.Nombre -ErrorAction SilentlyContinue)) {
            Abrir-ComoUsuario -Ruta $t.Ruta -Argumentos '-silent' -Minimizado
            $partes += "$($t.Nombre) abierto de nuevo"
        }
    }
    # Prioridades anotadas por versiones anteriores, como estaban (solo si siguen abiertos)
    $prios = @(Como-Arreglo $d.Prioridades)
    $fallidas = @()
    foreach ($q in $prios) {
        $p = $null; try { $p = Get-Process -Id ([int]$q.Id) -ErrorAction Stop } catch { }
        if (-not $p -or $p.ProcessName -ne $q.Nombre) { continue }   # ya se cerró: no queda nada que devolver
        try { $p.PriorityClass = [string]$q.Antes } catch { $fallidas += $q }
    }
    if ($prios.Count -gt 0) { $partes += "prioridad de $((@($prios | ForEach-Object { $_.Nombre } | Select-Object -Unique)) -join ', ') como estaba" }
    # 0.1.32: si alguna prioridad no se pudo devolver, se queda anotada y el paso cuenta como fallido
    # (Recovery lo deja en pendientes y lo reintenta la próxima vez).
    $Script:FalloCambiosJuego = ($fallidas.Count -gt 0)
    if ($fallidas.Count -gt 0) { Guardar-Json $ruta ([pscustomobject]@{ Gpu = @(); Tiendas = @(); Prioridades = @($fallidas) }) }
    else { Remove-Item $ruta -Force -ErrorAction SilentlyContinue }
    return ($partes -join '; ')
}

