# ==========================================================================
#  MODO JUEGO (versión B) - Telemetria.ps1
#  Lee datos en vivo: FPS de RivaTuner y sensores de MSI Afterburner
#  (memoria compartida), o nvidia-smi si no hay Afterburner.
#  Solo lectura.
# ==========================================================================

$Script:CodigoMemoria = @'
using System;
using System.IO.MemoryMappedFiles;
using System.Text;
using System.Collections.Generic;
namespace ModoJuegoB {
  public class Muestra { public string Nombre; public float Valor; }
  public class AppFps { public uint Pid; public string Ruta; public double Fps; }
  public static class Memoria {
    static string Texto(MemoryMappedViewAccessor v, long pos, int largo) {
      byte[] b = new byte[largo]; v.ReadArray(pos, b, 0, largo);
      int fin = Array.IndexOf(b, (byte)0); if (fin < 0) fin = largo;
      return Encoding.Default.GetString(b, 0, fin);
    }
    // MSI Afterburner: "MAHMSharedMemory"
    public static List<Muestra> Afterburner() {
      var r = new List<Muestra>();
      try {
        using (var m = MemoryMappedFile.OpenExisting("MAHMSharedMemory", MemoryMappedFileRights.Read))
        using (var v = m.CreateViewAccessor(0, 0, MemoryMappedFileAccess.Read)) {
          if (v.ReadUInt32(0) != 0x4D41484D) return r;          // 'MAHM'
          uint cab = v.ReadUInt32(8), n = v.ReadUInt32(12), tam = v.ReadUInt32(16);
          for (uint i = 0; i < n && i < 256; i++) {
            long b = cab + (long)i * tam;
            r.Add(new Muestra { Nombre = Texto(v, b, 260), Valor = v.ReadSingle(b + 1300) });
          }
        }
      } catch { }
      return r;
    }
    // RivaTuner Statistics Server: "RTSSSharedMemoryV2"
    public static List<AppFps> RivaTuner() {
      var r = new List<AppFps>();
      try {
        using (var m = MemoryMappedFile.OpenExisting("RTSSSharedMemoryV2", MemoryMappedFileRights.Read))
        using (var v = m.CreateViewAccessor(0, 0, MemoryMappedFileAccess.Read)) {
          uint firma = v.ReadUInt32(0);
          if (firma != 0x52545353) return r;                    // 'RTSS'
          uint tam = v.ReadUInt32(8), off = v.ReadUInt32(12), n = v.ReadUInt32(16);
          for (uint i = 0; i < n && i < 256; i++) {
            long b = off + (long)i * tam;
            uint pid = v.ReadUInt32(b);
            if (pid == 0) continue;
            uint t0 = v.ReadUInt32(b + 268), t1 = v.ReadUInt32(b + 272), fr = v.ReadUInt32(b + 276);
            double fps = (t1 > t0) ? 1000.0 * fr / (t1 - t0) : 0;
            r.Add(new AppFps { Pid = pid, Ruta = Texto(v, b + 4, 260), Fps = fps });
          }
        }
      } catch { }
      return r;
    }
  }
}
'@

function Cargar-Memoria {
    if ('ModoJuegoB.Memoria' -as [type]) { return $true }
    [void](Cargar-Nativo); if ('ModoJuegoB.Memoria' -as [type]) { return $true }
    try {
        if ($PSVersionTable.PSVersion.Major -le 5) { Add-Type -TypeDefinition $Script:CodigoMemoria -ReferencedAssemblies 'System.Core' -ErrorAction Stop }
        else { Add-Type -TypeDefinition $Script:CodigoMemoria -ErrorAction Stop }
        return $true
    } catch { Escribir-Log "No se pudo preparar la lectura de sensores: $($_.Exception.Message)" 'aviso'; return $false }
}

# Valores imposibles se descartan (en la versión A apareció una CPU a 206,9 °C).
function Limpiar-Temperatura($t) {
    if ($null -eq $t) { return $null }
    $v = [double]$t
    if ($v -lt 5 -or $v -gt 110) { return $null }
    return [math]::Round($v, 1)
}

function Buscar-Sensor($Lista, [string[]]$Nombres) {
    foreach ($n in $Nombres) {
        foreach ($s in $Lista) { if ($s.Nombre -eq $n) { return [double]$s.Valor } }
    }
    return $null
}

# FPS creíbles: Afterburner da 3,4e38 (el máximo de un número) cuando no hay juego.
function Limpiar-FPS($f) {
    if ($null -eq $f) { return $null }
    $v = [double]$f
    if ([double]::IsNaN($v) -or [double]::IsInfinity($v) -or $v -le 0 -or $v -ge 1000) { return $null }
    return [math]::Round($v, 1)
}

# Afterburner nombra los sensores de cada gráfica "GPU temperature" (si hay una)
# o "GPU1 temperature", "GPU2 temperature"... (si hay varias, como en una laptop
# con integrada + dedicada). Devuelve los sensores de la gráfica que más trabaja.
function Elegir-GPUAfterburner($Lista) {
    $grupos = @{}
    foreach ($s in $Lista) {
        if ($s.Nombre -match '^GPU(\d*) (temperature|usage|core clock|power|memory usage)$') {
            $i = if ($Matches[1]) { [int]$Matches[1] } else { 1 }
            $campo = $Matches[2]
        } elseif (@('Core clock', 'Power', 'Memory usage') -contains $s.Nombre) {
            $i = 1; $campo = $s.Nombre.ToLower()
        } else { continue }
        if (-not $grupos.ContainsKey($i)) { $grupos[$i] = @{ Indice = $i } }
        $grupos[$i][$campo] = [double]$s.Valor
    }
    if ($grupos.Count -eq 0) { return $null }
    $mejor = $null
    foreach ($g in $grupos.Values) {
        if (-not $g.ContainsKey('temperature')) { continue }
        if (-not $mejor) { $mejor = $g; continue }
        $pg = if ($g.ContainsKey('power')) { $g['power'] } else { -1 }
        $pm = if ($mejor.ContainsKey('power')) { $mejor['power'] } else { -1 }
        $ug = if ($g.ContainsKey('usage')) { $g['usage'] } else { -1 }
        $um = if ($mejor.ContainsKey('usage')) { $mejor['usage'] } else { -1 }
        if ($pg -gt $pm -or ($pg -eq $pm -and ($ug -gt $um -or ($ug -eq $um -and $g.Indice -gt $mejor.Indice)))) { $mejor = $g }
    }
    return $mejor
}

# Una lectura completa. $Smi es la ruta de nvidia-smi o ''.
# Con nvidia-smi (gráfica NVIDIA), los datos de la gráfica salen de ahí: es la
# fuente exacta de esa gráfica aunque haya otra integrada. Afterburner da los
# FPS, la temperatura del procesador y, sin NVIDIA, los datos de la gráfica.
function Leer-Muestra([string]$Smi) {
    $m = [ordered]@{ Hora = (Get-Date).ToString('HH:mm:ss'); Juego = ''; FPS = $null; CPU_C = $null; CPU_Uso = $null; CPU_MHz = $null; GPU_C = $null; GPU_W = $null; GPU_MHz = $null; GPU_Uso = $null; VRAM_MB = $null; RAM_GB = $null; Fuente = '' }
    $fuentes = New-Object System.Collections.ArrayList
    # Proceso del juego (para el vigilante del registrador). No va al CSV: la ruta tiene el nombre del usuario.
    # 0.1.32: las superposiciones de las tiendas nunca cuentan como juego aunque RivaTuner las mida.
    $Script:UltimoJuego = $null
    $Script:AppsConFPS = @()
    if (Cargar-Memoria) {
        $apps = @([ModoJuegoB.Memoria]::RivaTuner() | Where-Object { $null -ne (Limpiar-FPS $_.Fps) -and $_.Ruta -notmatch '(?i)\\(explorer|dwm|steamwebhelper|EpicWebHelper|GameBar|GameBarFTServer|GameOverlayUI|IGOProxy64|IGOProxy|EOSOverlayRenderer(-Win64-Shipping)?)\.exe$' } | Sort-Object Fps -Descending)
        $Script:AppsConFPS = $apps
        if ($apps.Count -gt 0) {
            $m.Juego = [IO.Path]::GetFileNameWithoutExtension($apps[0].Ruta); $m.FPS = Limpiar-FPS $apps[0].Fps; [void]$fuentes.Add('RivaTuner')
            $Script:UltimoJuego = [pscustomobject]@{ Pid = [int]$apps[0].Pid; Ruta = [string]$apps[0].Ruta }
        }
        $s = @([ModoJuegoB.Memoria]::Afterburner())
        if ($s.Count -gt 0) {
            [void]$fuentes.Add('Afterburner')
            $m.CPU_C = Limpiar-Temperatura (Buscar-Sensor $s @('CPU temperature', 'CPU1 temperature'))
            $u = Buscar-Sensor $s @('CPU usage'); if ($null -ne $u -and $u -ge 0 -and $u -le 100) { $m.CPU_Uso = [math]::Round($u, 0) }
            $c = Buscar-Sensor $s @('CPU clock', 'CPU1 clock'); if ($null -ne $c -and $c -gt 0 -and $c -lt 10000) { $m.CPU_MHz = [math]::Round($c, 0) }
            if (-not $Smi) {
                $g = Elegir-GPUAfterburner $s
                if ($g) {
                    $m.GPU_C = Limpiar-Temperatura $g['temperature']
                    if ($g.ContainsKey('power'))      { $m.GPU_W = $g['power'] }
                    if ($g.ContainsKey('core clock')) { $m.GPU_MHz = $g['core clock'] }
                    if ($g.ContainsKey('usage'))      { $m.GPU_Uso = $g['usage'] }
                    if ($g.ContainsKey('memory usage')) { $m.VRAM_MB = [math]::Round($g['memory usage'], 0) }
                }
            }
            if ($null -eq $m.FPS) { $m.FPS = Limpiar-FPS (Buscar-Sensor $s @('Framerate')) }
        }
    }
    if ($Smi) {
        try {
            $l = & $Smi --query-gpu=temperature.gpu,power.draw,clocks.gr,utilization.gpu,memory.used --format=csv,noheader,nounits 2>$null | Select-Object -First 1
            $c = "$l" -split ',\s*'
            if ($c.Count -ge 4) {
                $m.GPU_C = Limpiar-Temperatura $c[0]
                $d = 0.0
                if ([double]::TryParse($c[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $m.GPU_W = $d }
                if ([double]::TryParse($c[2], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $m.GPU_MHz = $d }
                if ([double]::TryParse($c[3], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $m.GPU_Uso = $d }
                if ($c.Count -ge 5 -and [double]::TryParse($c[4], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { $m.VRAM_MB = [math]::Round($d, 0) }
                [void]$fuentes.Add('nvidia-smi')
            }
        } catch { }
    }
    $m.Fuente = ($fuentes -join '+')
    try { $os = Get-CimInstance Win32_OperatingSystem; $m.RAM_GB = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB, 1) } catch { }
    if ($null -eq $m.CPU_Uso) {
        try { $u = (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'").PercentProcessorTime; if ($null -ne $u) { $m.CPU_Uso = [int]$u } } catch { }
    }
    return [pscustomobject]$m
}

# ---------- Freno de la gráfica por calor sostenido (lógica pura) ----------
function Nuevo-Freno($Cfg) {
    $mhz = [int]$Cfg.FrenoMHz; $pct = [double]$Cfg.FrenoPct
    $activo = [bool]($Cfg -and [int]$Cfg.FrenoC -gt 0 -and [int]$Cfg.FrenoSeg -gt 0 -and ($mhz -gt 0 -or $pct -gt 0) -and -not $Cfg.FrenoAplicado)
    return [pscustomobject]@{ Activo = $activo; Racha = 0; Disparado = $false
        TempC = [int]$Cfg.FrenoC; Segundos = [int]$Cfg.FrenoSeg; MHz = $mhz; Pct = $pct; MaxVisto = 0; MHzRacha = 0 }
}

# Devuelve $true el segundo en que hay que frenar. Un pico suelto no cuenta;
# una lectura vacía no corta la racha; la temperatura exacta del límite no cuenta.
# $MHzActual (opcional) guarda la velocidad más alta vista durante la racha,
# para el freno relativo (cuando no hay tope fijo).
function Paso-Freno($Freno, $TempGPU, $MHzActual = $null) {
    if (-not $Freno.Activo -or $Freno.Disparado) { return $false }
    if ($null -eq $TempGPU) { return $false }
    $t = [double]$TempGPU
    if ($t -gt $Freno.MaxVisto) { $Freno.MaxVisto = $t }
    if ($t -gt $Freno.TempC) {
        $Freno.Racha++
        if ($null -ne $MHzActual -and [double]$MHzActual -gt $Freno.MHzRacha) { $Freno.MHzRacha = [double]$MHzActual }
    } else { $Freno.Racha = 0; $Freno.MHzRacha = 0 }
    if ($Freno.Racha -ge $Freno.Segundos) {
        if ($Freno.MHz -le 0) {
            # Freno relativo: un 10 % por debajo de la velocidad que llevaba
            if ($Freno.MHzRacha -le 0) { $Freno.Racha = 0; return $false }
            $Freno.MHz = [int]([math]::Floor($Freno.MHzRacha * $Freno.Pct / 10) * 10)
        }
        $Freno.Disparado = $true; return $true
    }
    return $false
}

# ---------- Guardián del límite de la gráfica ----------
# Otro programa (por ejemplo MSI Afterburner al aplicar su perfil) puede borrar el límite
# puesto con nvidia-smi. Si la gráfica pasa del límite (con un margen) 3 segundos seguidos,
# hay que volver a ponerlo. Después de reponerlo espera 10 s antes de volver a mirar.
function Nuevo-Guardian($Cfg) {
    $lim = 0; if ($Cfg) { $lim = [int]$Cfg.LimiteMHz }
    return [pscustomobject]@{ Activo = ($lim -gt 0); Margen = 60; Racha = 0; Pausa = 0; Repuestos = 0; MaxVisto = 0 }
}

# $LimiteActual: el tope que debería regir ahora (el del freno si ya saltó). Devuelve $true
# el segundo en que hay que volver a poner el límite.
function Paso-Guardian($G, $MHz, [int]$LimiteActual) {
    if (-not $G.Activo -or $LimiteActual -le 0) { return $false }
    if ($G.Pausa -gt 0) { $G.Pausa--; return $false }
    if ($null -eq $MHz -or "$MHz" -eq '') { return $false }
    $m = [double]$MHz
    if ($m -gt ($LimiteActual + $G.Margen)) {
        $G.Racha++
        if ($m -gt $G.MaxVisto) { $G.MaxVisto = $m }
    } else { $G.Racha = 0 }
    if ($G.Racha -ge 3) { $G.Racha = 0; $G.Pausa = 10; $G.Repuestos++; return $true }
    return $false
}

# ---------- Vigilante del juego (lógica pura) ----------
# Con el juego ya detectado (RivaTuner le mide FPS varios segundos seguidos), el
# registrador le pide a Windows la gráfica dedicada en las
# laptops con dos gráficas y cierra la tienda que no se está usando.

# Tienda de la que viene el juego, según dónde está instalado. Steam siempre guarda sus
# juegos en una carpeta "steamapps"; Epic, en "Epic Games" o en la carpeta que el usuario
# eligió, que se lee de los manifiestos de Epic al activar Boost ($CarpetasEpic).
function Get-TiendaDelJuego([string]$Ruta, [string[]]$CarpetasEpic) {
    if (-not $Ruta) { return $null }
    if ($Ruta -match '(?i)\\steamapps\\') { return 'steam' }
    if ($Ruta -match '(?i)\\Epic Games\\') { return 'EpicGamesLauncher' }
    foreach ($c in @($CarpetasEpic | Where-Object { $_ })) {
        $base = ([string]$c).TrimEnd('\') + '\'
        if ($Ruta.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { return 'EpicGamesLauncher' }
    }
    return $null
}

# Superposiciones de las tiendas: procesos aparte que dibujan los avisos de logros encima del
# juego. Nunca se cierran ni cuentan como juego. Desde la 0.1.33 tampoco se les cambia la
# prioridad (el juego ya no va en alta); Bajar-Superposiciones solo deshace lo que hubiera
# dejado anotado una versión anterior (0.1.30 a 0.1.32).
$Script:Superposiciones = @(
    'EOSOverlayRenderer-Win64-Shipping', 'EOSOverlayRenderer',   # Epic
    'GameOverlayUI',                                             # Steam
    'IGOProxy64', 'IGOProxy',                                    # EA app
    'GameBar', 'GameBarFTServer'                                 # Xbox (Game Pass y Microsoft Store)
)

# Devuelve las superposiciones anotadas a la prioridad que tenían y las quita de la lista.
function Bajar-Superposiciones([string]$Archivo) {
    $d = Leer-Json $Archivo
    if (-not $d -or $d.PSObject.Properties.Name -notcontains 'Prioridades') { return }
    $quedan = @(); $n = 0
    foreach ($q in @(Como-Arreglo $d.Prioridades)) {
        if ($Script:Superposiciones -notcontains [string]$q.Nombre) { $quedan += $q; continue }
        $p = $null; try { $p = Get-Process -Id ([int]$q.Id) -ErrorAction Stop } catch { }
        if (-not $p -or $p.ProcessName -ne $q.Nombre) { continue }   # ya se cerró: no queda nada que devolver
        try { $p.PriorityClass = [string]$q.Antes; $n++ } catch { $quedan += $q }   # si falla, se queda anotada para Recovery
    }
    $d | Add-Member -Force NoteProperty Prioridades @($quedan)
    Guardar-Json $Archivo $d
    if ($n -gt 0) { Escribir-Log "[juego] superposiciones de vuelta a su prioridad de antes ($n proceso(s))" }
}

# 0.1.29: el ayudante web de Steam dibuja sus avisos dentro del juego. Boost lo baja de prioridad al
# activarse (todavía no sabe qué juego vendrá); si el juego es de Steam, se le devuelve la normal.
function Devolver-PrioridadAyudantes([string]$Nombre) {
    $n = 0
    foreach ($p in @(Get-Process -Name $Nombre -ErrorAction SilentlyContinue)) {
        try { if ([string]$p.PriorityClass -in 'BelowNormal', 'Idle') { $p.PriorityClass = 'Normal'; $n++ } } catch { }
    }
    if ($n -gt 0) { Escribir-Log "[juego] $Nombre vuelve a prioridad normal ($n proceso(s)) para los avisos de logros" }
}

# Tienda que sobra: la otra de las dos (Steam o Epic). Nunca la del propio juego, que se
# queda abierta sin tocar, ni la de otro juego que también esté abierto.
function Get-TiendaSobrante([string]$RutaJuego, [string[]]$OtrasRutas, [string[]]$CarpetasEpic) {
    $propia = Get-TiendaDelJuego $RutaJuego $CarpetasEpic
    if (-not $propia) { return $null }
    $enUso = @(@($OtrasRutas | Where-Object { $_ }) | ForEach-Object { Get-TiendaDelJuego $_ $CarpetasEpic })
    $otra = if ($propia -eq 'steam') { 'EpicGamesLauncher' } else { 'steam' }
    if ($enUso -contains $otra) { return $null }
    return $otra
}

# Foco del juego (0.1.23). Al cerrar la tienda que el juego no usa, Steam puede
# quitarle el primer plano al juego: un juego en pantalla completa exclusiva
# pasa entonces a ventana (se arreglaba con Alt+Tab). Se vigila 20 s y, solo si
# el juego estaba delante y el foco se lo quitó la tienda o el escritorio, se
# le devuelve (como mucho 2 veces). Si el jugador cambia a otra app, no se toca.
$Script:QuitanFoco = @('steam','steamwebhelper','steamerrorreporter','steamservice','EpicGamesLauncher','EpicWebHelper','explorer','')
function Nuevo-Foco([int]$PidJuego, [datetime]$Ahora, [int]$Segundos = 20) {
    return [pscustomobject]@{ Pid = $PidJuego; Hasta = $Ahora.AddSeconds($Segundos); Intentos = 0 }
}
# Devuelve $true cuando hay que devolverle el foco al juego.
function Paso-Foco($F, [int]$PidDelante, [string]$NombreDelante, [datetime]$Ahora) {
    if (-not $F -or $F.Pid -le 0) { return $false }
    if ($Ahora -gt $F.Hasta -or $F.Intentos -ge 2) { return $false }
    if ($PidDelante -eq $F.Pid) { return $false }
    if ($Script:QuitanFoco -notcontains [string]$NombreDelante) { $F.Intentos = 2; return $false }   # el jugador eligió otra app
    $F.Intentos++
    return $true
}

function Nuevo-Vigilante { return [pscustomobject]@{ Ruta = ''; Racha = 0; Hechos = @() } }

# Devuelve $true el segundo en que un juego nuevo lleva $Segundos con FPS seguidos.
function Paso-Vigilante($V, [string]$Ruta, [int]$Segundos = 5) {
    if (-not $Ruta) { $V.Ruta = ''; $V.Racha = 0; return $false }
    if ($Ruta -ne $V.Ruta) { $V.Ruta = $Ruta; $V.Racha = 0 }
    $V.Racha++
    if ($V.Racha -eq $Segundos -and @($V.Hechos) -notcontains $Ruta) { $V.Hechos = @($V.Hechos) + @($Ruta); return $true }
    return $false
}

# 0.1.35: juego exigente para los ventiladores. Cuenta como exigente el juego que lleva la gráfica
# al 95 % o más y caliente (desde $UmbralC) en $Necesarios de los últimos $Ventana segundos (30 de 45:
# antes de que el freno de calor, que pide 30 s seguidos por encima de su límite, llegue a actuar).
# Un segundo sin juego o con otra app delante cuenta como segundo que no cumple; el juego solo se da
# por cerrado tras 30 s sin juego y por cambiado tras 10 s seguidos con otro. Devuelve 'subir' esa
# vez, 'bajar' al cerrarse o cambiarse el juego con los ventiladores arriba, y $null el resto.
# También sube si, con el juego en marcha, la racha del freno de calor llega a $RachaParaSubir segundos
# (normalmente sube antes; esto es por si la gráfica ya venía caliente). Con los ventiladores arriba,
# si la gráfica pasa 60 s seguidos por debajo del 50 % (el juego ya no la exige), también bajan.
function Nuevo-Exigencia { return [pscustomobject]@{ Ruta = ''; Muestras = @(); Subidos = $false; SinJuego = 0; Otra = ''; RachaOtra = 0; Baja = 0 } }
function Agregar-MuestraExigencia($E, [bool]$Si, [int]$Ventana) {
    $E.Muestras = @(@(@($E.Muestras) + @($Si)) | Select-Object -Last $Ventana)
}
function Paso-Exigencia($E, [string]$Ruta, $GpuUso, $GpuC, [int]$UmbralC = 75, [int]$Necesarios = 30, [int]$Ventana = 45, [int]$RachaFreno = 0, [int]$RachaParaSubir = 20) {
    if (-not $Ruta) {
        $E.SinJuego++; $E.Otra = ''; $E.RachaOtra = 0
        if ($E.SinJuego -ge 30) {
            $sub = [bool]$E.Subidos
            $E.Ruta = ''; $E.Muestras = @(); $E.Subidos = $false; $E.SinJuego = 0; $E.Baja = 0
            if ($sub) { return 'bajar' }
            return $null
        }
        if ($E.Ruta -and -not $E.Subidos) { Agregar-MuestraExigencia $E $false $Ventana }
        return $null
    }
    $E.SinJuego = 0
    if ($E.Ruta -and $Ruta -ne $E.Ruta) {
        if ($Ruta -ne $E.Otra) { $E.Otra = $Ruta; $E.RachaOtra = 0 }
        $E.RachaOtra++
        if ($E.RachaOtra -lt 10) {
            if (-not $E.Subidos) { Agregar-MuestraExigencia $E $false $Ventana }
            return $null
        }
        $sub = [bool]$E.Subidos
        $E.Ruta = $Ruta; $E.Muestras = @(); $E.Subidos = $false; $E.Otra = ''; $E.RachaOtra = 0; $E.Baja = 0
        if ($sub) { return 'bajar' }
    } else {
        if (-not $E.Ruta) { $E.Ruta = $Ruta }
        $E.Otra = ''; $E.RachaOtra = 0
    }
    if ($E.Subidos) {
        $usoBajo = ($null -ne $GpuUso -and "$GpuUso" -ne '' -and [double]$GpuUso -lt 50)
        if ($usoBajo) { $E.Baja++ } else { $E.Baja = 0 }
        if ($E.Baja -ge 60) { $E.Subidos = $false; $E.Baja = 0; $E.Muestras = @(); return 'bajar' }
        return $null
    }
    $si = ($null -ne $GpuUso -and $null -ne $GpuC -and "$GpuUso" -ne '' -and "$GpuC" -ne '' -and [double]$GpuUso -ge 95 -and [double]$GpuC -ge $UmbralC)
    Agregar-MuestraExigencia $E $si $Ventana
    if (@($E.Muestras | Where-Object { $_ }).Count -ge $Necesarios -or $RachaFreno -ge $RachaParaSubir) { $E.Subidos = $true; return 'subir' }
    return $null
}

# 0.1.37: cuándo para el registrador por tiempo. Antes paraba siempre a las 6 horas, aunque se
# siguiera jugando (Cyberpunk 31 dic: 5 h sin datos). Ahora, pasadas las 6 horas, sigue mientras
# haya un juego abierto y para cuando lleva 30 minutos sin ninguno. Tope fijo de 24 horas.
# Devuelve '' (seguir), 'sin-juego', 'nunca-juego' (RivaTuner no midió ninguno) o 'tope'.
function Paso-DuracionRegistro([datetime]$Inicio, $UltimoJuegoVisto, [datetime]$Ahora, [double]$Horas = 6, [double]$SinJuegoMin = 30, [double]$MaxHoras = 24) {
    $t = ($Ahora - $Inicio).TotalHours
    if ($t -gt $MaxHoras) { return 'tope' }
    if ($t -le $Horas) { return '' }
    if ($null -eq $UltimoJuegoVisto) { return 'nunca-juego' }
    if (($Ahora - [datetime]$UltimoJuegoVisto).TotalMinutes -ge $SinJuegoMin) { return 'sin-juego' }
    return ''
}

# 0.1.37: programas que RivaTuner puede medir pero no son juegos: no mantienen vivo el registro.
$Script:NoSonJuegoRegistro = '(?i)\\(chrome|msedge|msedgewebview2|firefox|brave|opera|opera_gx|vivaldi|floorp|librewolf|waterfox|thorium|Discord|Spotify|Teams|ms-teams|Zoom|Claude|EpicGamesLauncher|steam|EADesktop|upc|UbisoftConnect|GalaxyClient|RiotClientServices|Battle\.net)\.exe$'
function Hay-JuegoParaRegistro($Apps) {
    return (@(@($Apps) | Where-Object { $_ -and [string]$_.Ruta -and [string]$_.Ruta -notmatch $Script:NoSonJuegoRegistro }).Count -gt 0)
}
