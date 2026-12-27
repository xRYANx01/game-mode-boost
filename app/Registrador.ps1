# ==========================================================================
#  MODO JUEGO (versión B) - Registrador.ps1
#  Corre escondido y con prioridad mínima mientras Modo Juego está activo.
#  Cada segundo anota FPS, temperaturas y uso en un CSV, y vigila el
#  freno de la gráfica. Se detiene cuando Restaurar PC lo pide.
# ==========================================================================
$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'Comun.ps1')
. (Join-Path $PSScriptRoot 'Nativo.ps1')
. (Join-Path $PSScriptRoot 'Telemetria.ps1')
. (Join-Path $PSScriptRoot 'Pantallas.ps1')

$alto = Get-RutaDatos 'registrador.detener'
Remove-Item $alto -Force -ErrorAction SilentlyContinue
$csv = Get-RutaDatos ('registros\partida-{0}.csv' -f (Get-Date -Format 'yyyyMMdd-HHmm'))
$cfgGPU = Leer-Json (Get-RutaDatos 'gpu-ajustes.json')
$freno = Nuevo-Freno $cfgGPU
$guardia = Nuevo-Guardian $cfgGPU
$smi = if ($cfgGPU) { $cfgGPU.Smi } else { '' }
$primera = $true
$inicio = Get-Date
$ajustes = Leer-Json (Get-RutaDatos 'registrador-ajustes.json')
$vigilante = Nuevo-Vigilante
$vigilanteTienda = Nuevo-Vigilante
$Script:FocoJuego = $null
$cambiosJuego = Get-RutaDatos 'juego-cambios.json'
$gpuPref = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
# 0.1.25: pantalla donde Game Mode Boost dejó la imagen (solo si quedó solo en la externa)
$pantJuego = Leer-Json (Get-RutaDatos 'pantalla-juego.json')
$vigPant = Nuevo-VigilaPantalla
$cuentaPant = 0

# Si la pantalla de juego se desconecta (apagón, TV apagada), la imagen pasa a la de la
# laptop a su máxima frecuencia; si vuelve, se deja otra vez solo en ella como estaba.
function Revisar-PantallaJuego {
    $act = @(Leer-Pantallas)
    $presente = (@($act | Where-Object { $_.Ruta -eq $pantJuego.Ruta }).Count -gt 0)
    $ev = Paso-VigilaPantalla $vigPant $presente
    if ($ev -eq 'perdida') {
        Escribir-Log "[pantalla] $($pantJuego.Nombre) se desconectó en plena partida: la imagen pasa a la pantalla de la laptop" 'aviso'
        if (@($act | Where-Object { $_.Interna }).Count -eq 0) { [void](Poner-Topologia 1); Esperar 3000 }
        $int = @(Leer-Pantallas | Where-Object { $_.Interna })
        if ($int.Count -gt 0) { $hz = Poner-HzMaximo $int[0]; Escribir-Log "[pantalla] pantalla de la laptop a $($int[0].Ancho)x$($int[0].Alto) y $hz Hz" }
        else { Escribir-Log '[pantalla] no encontré la pantalla de la laptop; Windows decide (Win+P)' 'aviso' }
    } elseif ($ev -eq 'vuelta') {
        Escribir-Log "[pantalla] $($pantJuego.Nombre) volvió: la imagen vuelve solo a ella como estaba"
        if ((Get-TopologiaActual) -ne 8) { [void](Poner-Topologia 8); Esperar 4000 }
        $obj = Buscar-PantallaActiva ([string]$pantJuego.Ruta)
        if ($obj) {
            $hz = Poner-ModoGuardado $obj $pantJuego
            Escribir-Log ("[pantalla] {0}: {1}x{2} a {3} Hz" -f $pantJuego.Nombre, $pantJuego.Ancho, $pantJuego.Alto, $hz) $(if ($hz -eq [int]$pantJuego.Hz) { 'info' } else { 'aviso' })
        } else { Escribir-Log "[pantalla] $($pantJuego.Nombre) no respondió al volver a dejarla sola" 'aviso' }
    }
}

# Ayuda al juego recién detectado. Lo que cambia queda en juego-cambios.json para que Restaurar PC lo deshaga.
function Ayudar-AlJuego($Juego) {
    $d = Leer-Json $cambiosJuego
    if (-not $d) { $d = [pscustomobject]@{ Gpu = @(); Tiendas = @() } }
    $nombre = [IO.Path]::GetFileName($Juego.Ruta)
    try { $p = Get-Process -Id $Juego.Pid -ErrorAction Stop; if ($p.PriorityClass -ne 'High') { $p.PriorityClass = 'High'; Escribir-Log "[juego] $nombre detectado: prioridad alta" } } catch { }
    if ($ajustes.Hibrida -and $Juego.Ruta -and (Test-Path $Juego.Ruta)) {
        $previo = Get-ItemProperty -Path $gpuPref -Name $Juego.Ruta -ErrorAction SilentlyContinue
        $antes = if ($previo) { [string]$previo.($Juego.Ruta) } else { $null }
        if ($antes -notmatch 'GpuPreference=2;') {
            $d.Gpu = @(Como-Arreglo $d.Gpu) + @([pscustomobject]@{ Ruta = $Juego.Ruta; Existia = [bool]$previo; Antes = $antes })
            Guardar-Json $cambiosJuego $d
            if (-not (Test-Path $gpuPref)) { New-Item -Path $gpuPref -Force | Out-Null }
            New-ItemProperty -Path $gpuPref -Name $Juego.Ruta -Value 'GpuPreference=2;' -PropertyType String -Force | Out-Null
            Escribir-Log "[juego] $nombre usará la gráfica dedicada desde la próxima vez que se abra"
        }
    }
    if ($ajustes.CerrarTienda) {
        $carpetasEpic = @(Como-Arreglo $ajustes.CarpetasEpic)
        $otras = @($Script:AppsConFPS | ForEach-Object { [string]$_.Ruta } | Where-Object { $_ -ne $Juego.Ruta })
        # La tienda del juego se queda abierta y sin tocar (0.1.29): sus avisos de logros dentro del
        # juego (Steam, Epic y otros) los dibuja ella, y con poca prioridad o memoria salían a medias.
        $propia = Get-TiendaDelJuego $Juego.Ruta $carpetasEpic
        if ($propia) {
            Escribir-Log "[juego] $nombre es de $propia`: se deja con su prioridad y memoria normales (avisos de logros)"
            if ($propia -eq 'steam') { Devolver-PrioridadAyudantes 'steamwebhelper' }
        }
    }
}

# Cierra la tienda que el juego no usa (0.1.23: 45 s después de detectarlo, ya pasado
# el arranque del juego y su cambio a pantalla completa). Si el juego estaba delante,
# se vigila 20 s que no pierda el foco por el cierre (Steam lo quitaba: Fortnite en ventana).
function Cerrar-TiendaSobrante($Juego) {
    if (-not $ajustes.CerrarTienda) { return }
    $d = Leer-Json $cambiosJuego
    if (-not $d) { $d = [pscustomobject]@{ Gpu = @(); Tiendas = @() } }
    $nombre = [IO.Path]::GetFileName($Juego.Ruta)
    $carpetasEpic = @(Como-Arreglo $ajustes.CarpetasEpic)
    $otras = @($Script:AppsConFPS | ForEach-Object { [string]$_.Ruta } | Where-Object { $_ -ne $Juego.Ruta })
    $tienda = Get-TiendaSobrante $Juego.Ruta $otras $carpetasEpic
    $procs = if ($tienda) { @(Get-Process -Name $tienda -ErrorAction SilentlyContinue) } else { @() }
    if ($procs.Count -gt 0) {
        $delante = Get-PrimerPlano
        if ($delante.Pid -eq [int]$Juego.Pid) { $Script:FocoJuego = Nuevo-Foco ([int]$Juego.Pid) (Get-Date) }
        $exe = [string]$procs[0].Path
        $d.Tiendas = @(Como-Arreglo $d.Tiendas) + @([pscustomobject]@{ Nombre = $tienda; Ruta = $exe })
        Guardar-Json $cambiosJuego $d
        if ($tienda -eq 'steam' -and $exe) { Start-Process -FilePath $exe -ArgumentList '-shutdown' -WindowStyle Hidden }
        else { $procs | Stop-Process -Force -ErrorAction SilentlyContinue }
        Escribir-Log "[juego] $nombre no usa $tienda`: se cerró y vuelve con Game Mode Recovery"
    }
}

# Proceso de la ventana que está delante (Pid 0 y nombre vacío si no se sabe).
function Get-PrimerPlano {
    $r = [pscustomobject]@{ Pid = 0; Nombre = '' }
    if (-not ('ModoJuegoB.Foco' -as [type])) { [void](Cargar-Nativo) }
    if (-not ('ModoJuegoB.Foco' -as [type])) { try { Add-Type -Namespace ModoJuegoB -Name Foco -MemberDefinition $Script:CodigoFoco -ErrorAction Stop } catch { return $r } }
    try {
        $h = [ModoJuegoB.Foco]::GetForegroundWindow()
        if ($h -eq [IntPtr]::Zero) { return $r }
        $id = [uint32]0; [void][ModoJuegoB.Foco]::GetWindowThreadProcessId($h, [ref]$id)
        $r.Pid = [int]$id
        try { $r.Nombre = (Get-Process -Id $id -ErrorAction Stop).ProcessName } catch { }
    } catch { }
    return $r
}

# Devuelve el primer plano al juego (como Alt+Tab): restaura su ventana si quedó minimizada.
function Devolver-Foco([int]$PidJuego) {
    try {
        $p = Get-Process -Id $PidJuego -ErrorAction Stop
        $h = $p.MainWindowHandle
        if ($h -eq [IntPtr]::Zero) { return $false }
        if ([ModoJuegoB.Foco]::IsIconic($h)) { [void][ModoJuegoB.Foco]::ShowWindow($h, 9) }
        # Windows solo deja traer una ventana al frente tras una tecla: se pulsa y suelta Alt.
        [ModoJuegoB.Foco]::keybd_event([byte]0x12, 0, 0, [UIntPtr]::Zero)
        [ModoJuegoB.Foco]::keybd_event([byte]0x12, 0, 2, [UIntPtr]::Zero)
        return [bool][ModoJuegoB.Foco]::SetForegroundWindow($h)
    } catch { return $false }
}

# Guardar solo las últimas 20 partidas
Get-ChildItem (Get-RutaDatos 'registros') -Filter 'partida-*.csv' | Sort-Object LastWriteTime -Descending | Select-Object -Skip 20 | Remove-Item -Force

$supVistas = @{}; $cuentaSup = 4; $pidSubido = 0; $confirma = [pscustomobject]@{ Pid = 0; Racha = 0 }
while (-not (Test-Path $alto)) {
    $m = Leer-Muestra $smi
    if (Test-Path $alto) { break }   # 0.1.32: si Recovery pidió parar, no se cambia nada más
    $m | Add-Member -Force NoteProperty Freno $(if ($freno.Disparado) { 'si' } else { '' })
    $limAhora = if ($freno.Disparado) { [int]$freno.MHz } elseif ($cfgGPU) { [int]$cfgGPU.LimiteMHz } else { 0 }
    $reponer = Paso-Guardian $guardia $m.GPU_MHz $limAhora
    $m | Add-Member -Force NoteProperty LimiteRepuesto $(if ($reponer) { 'si' } else { '' })
    $m | Add-Member -Force NoteProperty GPU_tope_MHz $(if ($limAhora -gt 0) { $limAhora } else { '' })
    if ($ajustes -and $ajustes.Vigilar) {
        $j = $Script:UltimoJuego
        $rutaJ = if ($j) { $j.Ruta } else { '' }
        if ((Paso-Vigilante $vigilante $rutaJ) -and -not (Test-Path $alto)) { try { Ayudar-AlJuego $j } catch { Escribir-Log "[juego] no se pudo ayudar al juego: $($_.Exception.Message)" 'aviso' } }
        # 0.1.32: superposiciones solo para un juego confirmado (el mismo proceso medido 5 s seguidos,
        # también si se vuelve a abrir) y solo si va en alta. Si el juego se cierra o pasa a medirse
        # otro programa, vuelven a la prioridad que tenían.
        $pidAhora = if ($j) { [int]$j.Pid } else { 0 }
        $pidConfirmado = Paso-JuegoConfirmado $confirma $pidAhora
        if ($pidSubido -gt 0 -and $pidConfirmado -ne $pidSubido) {
            if ($supVistas.Count -gt 0) { try { Bajar-Superposiciones $cambiosJuego } catch { } }
            $supVistas = @{}; $pidSubido = 0; $cuentaSup = 4
        }
        if ($pidConfirmado -gt 0 -and -not (Test-Path $alto)) {
            $cuentaSup++
            if ($cuentaSup -ge 5) {
                $cuentaSup = 0; $pidSubido = $pidConfirmado
                $prioJ = ''; try { $prioJ = [string](Get-Process -Id $pidConfirmado -ErrorAction Stop).PriorityClass } catch { }
                if (Debe-SubirSuperposiciones $prioJ) { try { Subir-Superposiciones $supVistas $cambiosJuego $prioJ } catch { } }
                elseif ($supVistas.Count -gt 0) {
                    # El juego ya no va en alta: las superposiciones vuelven a su prioridad de antes
                    try { Bajar-Superposiciones $cambiosJuego } catch { }
                    $supVistas = @{}
                }
            }
        }
        if ((Paso-Vigilante $vigilanteTienda $rutaJ 45) -and -not (Test-Path $alto)) { try { Cerrar-TiendaSobrante $j } catch { Escribir-Log "[juego] no se pudo cerrar la tienda: $($_.Exception.Message)" 'aviso' } }
    }
    if ($pantJuego -and $pantJuego.SoloExterna -and $pantJuego.Ruta) {
        $cuentaPant++
        if ($cuentaPant -ge 3) { $cuentaPant = 0; try { Revisar-PantallaJuego } catch { Escribir-Log "[pantalla] no se pudo revisar la pantalla: $($_.Exception.Message)" 'aviso' } }
    }
    if ($Script:FocoJuego) {
        $delante = Get-PrimerPlano
        if (Paso-Foco $Script:FocoJuego $delante.Pid $delante.Nombre (Get-Date)) {
            $ok = Devolver-Foco $Script:FocoJuego.Pid
            Escribir-Log ("[juego] el juego perdió el primer plano al cerrar la tienda (lo tenía {0}); se le devolvió: {1}" -f $(if ($delante.Nombre) { $delante.Nombre } else { 'nadie' }), $(if ($ok) { 'ok' } else { 'no se pudo, pulsa Alt+Tab' })) $(if ($ok) { 'info' } else { 'aviso' })
        }
        if ((Get-Date) -gt $Script:FocoJuego.Hasta) { $Script:FocoJuego = $null }
    }
    if ($primera) { $m | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8; $primera = $false }
    else { $m | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8 -Append }

    if (Paso-Freno $freno $m.GPU_C $m.GPU_MHz) {
        & $smi -lgc "0,$($freno.MHz)" 2>&1 | Out-Null
        $cfgGPU.FrenoAplicado = $true
        $cfgGPU.FrenoMHz = $freno.MHz
        Guardar-Json (Get-RutaDatos 'gpu-ajustes.json') $cfgGPU
        Escribir-Log ('[freno] la gráfica pasó de {0} °C durante {1} s seguidos (máx. {2} °C); baja a {3} MHz desde las {4}' -f $freno.TempC, $freno.Segundos, $freno.MaxVisto, $freno.MHz, (Get-Date -Format 'HH:mm:ss')) 'aviso'
    }
    if ($reponer) {
        & $smi -lgc "0,$limAhora" 2>&1 | Out-Null
        if ($guardia.Repuestos -le 3) { Escribir-Log ('[límite] la gráfica iba a {0} MHz, por encima del límite de {1}: se volvió a poner ({2}.ª vez, código {3})' -f $m.GPU_MHz, $limAhora, $guardia.Repuestos, $LASTEXITCODE) 'aviso' }
    }
    # Seguridad: nunca más de 6 horas
    if (((Get-Date) - $inicio).TotalHours -gt 6) { break }
    Start-Sleep -Milliseconds 1000
}
try { Bajar-Superposiciones $cambiosJuego } catch { }
Remove-Item $alto -Force -ErrorAction SilentlyContinue
Escribir-Log ("Registrador detenido; archivo {0}; límite de la gráfica repuesto {1} vez/veces" -f [IO.Path]::GetFileName($csv), $guardia.Repuestos)
