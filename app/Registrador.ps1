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
$cambiosJuego = Get-RutaDatos 'juego-cambios.json'
$gpuPref = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'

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
        # La tienda del juego se queda abierta (el juego puede necesitarla), pero con menos consumo.
        $propia = Get-TiendaDelJuego $Juego.Ruta $carpetasEpic
        if ($propia) {
            $suyos = @(Get-Process -Name $propia -ErrorAction SilentlyContinue)
            if ($suyos.Count -gt 0) {
                if (-not ('ModoJuegoB.Recorte' -as [type])) { [void](Cargar-Nativo) }
                if (-not ('ModoJuegoB.Recorte' -as [type])) { try { Add-Type -Namespace ModoJuegoB -Name Recorte -MemberDefinition $Script:CodigoRecorte -ErrorAction Stop } catch { } }
                $bajados = @()
                foreach ($p in $suyos) {
                    try {
                        $antes = [string]$p.PriorityClass
                        if ($antes -eq 'Normal' -or $antes -eq 'AboveNormal' -or $antes -eq 'High') { $p.PriorityClass = 'BelowNormal'; $bajados += [pscustomobject]@{ Id = $p.Id; Nombre = $propia; Antes = $antes } }
                    } catch { }
                    try { [void][ModoJuegoB.Recorte]::EmptyWorkingSet($p.Handle) } catch { }
                }
                if ($bajados.Count -gt 0) { $d | Add-Member -Force NoteProperty Prioridades (@(Como-Arreglo $d.Prioridades) + $bajados); Guardar-Json $cambiosJuego $d }
                Escribir-Log "[juego] $nombre es de $propia`: se queda abierto con prioridad baja y menos memoria"
            }
        }
        $tienda = Get-TiendaSobrante $Juego.Ruta $otras $carpetasEpic
        $procs = if ($tienda) { @(Get-Process -Name $tienda -ErrorAction SilentlyContinue) } else { @() }
        if ($procs.Count -gt 0) {
            $exe = [string]$procs[0].Path
            $d.Tiendas = @(Como-Arreglo $d.Tiendas) + @([pscustomobject]@{ Nombre = $tienda; Ruta = $exe })
            Guardar-Json $cambiosJuego $d
            if ($tienda -eq 'steam' -and $exe) { Start-Process -FilePath $exe -ArgumentList '-shutdown' -WindowStyle Hidden }
            else { $procs | Stop-Process -Force -ErrorAction SilentlyContinue }
            Escribir-Log "[juego] $nombre no usa $tienda`: se cerró y vuelve con Game Mode Recovery"
        }
    }
}

# Guardar solo las últimas 20 partidas
Get-ChildItem (Get-RutaDatos 'registros') -Filter 'partida-*.csv' | Sort-Object LastWriteTime -Descending | Select-Object -Skip 20 | Remove-Item -Force

while (-not (Test-Path $alto)) {
    $m = Leer-Muestra $smi
    $m | Add-Member -Force NoteProperty Freno $(if ($freno.Disparado) { 'si' } else { '' })
    $limAhora = if ($freno.Disparado) { [int]$freno.MHz } elseif ($cfgGPU) { [int]$cfgGPU.LimiteMHz } else { 0 }
    $reponer = Paso-Guardian $guardia $m.GPU_MHz $limAhora
    $m | Add-Member -Force NoteProperty LimiteRepuesto $(if ($reponer) { 'si' } else { '' })
    $m | Add-Member -Force NoteProperty GPU_tope_MHz $(if ($limAhora -gt 0) { $limAhora } else { '' })
    if ($ajustes -and $ajustes.Vigilar) {
        $j = $Script:UltimoJuego
        if (Paso-Vigilante $vigilante $(if ($j) { $j.Ruta } else { '' })) { try { Ayudar-AlJuego $j } catch { Escribir-Log "[juego] no se pudo ayudar al juego: $($_.Exception.Message)" 'aviso' } }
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
Remove-Item $alto -Force -ErrorAction SilentlyContinue
Escribir-Log ("Registrador detenido; archivo {0}; límite de la gráfica repuesto {1} vez/veces" -f [IO.Path]::GetFileName($csv), $guardia.Repuestos)
