# ==========================================================================
#  MODO JUEGO (versión B) - Pantallas.ps1
#  Detecta cada salida de video (pantalla de la laptop, HDMI, DisplayPort,
#  USB-C...), de qué gráfica sale y su frecuencia máxima, y decide en qué
#  pantalla se juega:
#   - Solo la pantalla de la laptop: a su frecuencia máxima.
#   - Laptop con TV o monitor externo: imagen solo en la externa (si estaba
#     duplicada) y a su frecuencia máxima.
#   - PC de escritorio: el monitor principal a su frecuencia máxima, con
#     aviso si está conectado a la placa base en vez de a la tarjeta gráfica.
#  "Restaurar PC" devuelve las pantallas y las frecuencias como estaban.
# ==========================================================================

# ---------- Funciones puras (se prueban en Linux) ----------
# outputTechnology de Windows (DISPLAYCONFIG_VIDEO_OUTPUT_TECHNOLOGY)
function Get-TipoConexion([double]$Tecnologia) {
    switch ([int64]$Tecnologia) {
        0 { return 'VGA' }
        4 { return 'DVI' }
        5 { return 'HDMI' }
        6 { return 'Interna' }
        10 { return 'DisplayPort' }
        11 { return 'Interna' }
        13 { return 'Interna' }
        15 { return 'Inalámbrica (Miracast)' }
        16 { return 'Adaptador USB' }
        17 { return 'Virtual' }
        2147483648 { return 'Interna' }
        default { return 'Otra' }
    }
}

# "VEN_10DE&DEV_28A1" a partir de una ruta PCI (\\?\PCI#VEN_10DE&DEV_28A1&... o PCI\VEN_10DE&DEV_28A1&...)
function Get-ClavePCI([string]$Ruta) {
    if ($Ruta -match '(?i)VEN_([0-9A-F]{4})&DEV_([0-9A-F]{4})') { return ('VEN_{0}&DEV_{1}' -f $Matches[1].ToUpper(), $Matches[2].ToUpper()) }
    return ''
}

function Get-MarcaPorPCI([string]$Clave) {
    if ($Clave -match '^VEN_10DE') { return 'NVIDIA' }
    if ($Clave -match '^VEN_(1002|1022)') { return 'AMD' }
    if ($Clave -match '^VEN_8086') { return 'Intel' }
    return ''
}

# Completa cada pantalla con la gráfica de la que sale (por su clave PCI).
function Completar-Pantallas($Perfil) {
    $res = @()
    # En Duplicar, Windows informa la misma gráfica, resolución y posición para todas
    # (las de la imagen compartida): no se sabe de qué gráfica sale cada salida.
    $clon = ([int]$Perfil.Topologia -eq 2 -and @(@(Como-Arreglo $Perfil.Pantallas) | Where-Object { $_.Conexion }).Count -gt 1)
    foreach ($p in @(Como-Arreglo $Perfil.Pantallas)) {
        if (-not $p.Conexion) { $res += $p; continue }
        if ($null -eq $p.Interna) { $p | Add-Member -Force NoteProperty Interna ($p.Conexion -eq 'Interna') }
        if ($null -eq $p.HzMax -or [int]$p.HzMax -lt [int]$p.Hz) { $p | Add-Member -Force NoteProperty HzMax ([int]$p.Hz) }
        $gpu = $null
        if ($p.GpuPCI) { $gpu = @(@(Como-Arreglo $Perfil.GPUs) | Where-Object { $_.PCI -and $_.PCI -eq $p.GpuPCI })[0] }
        if (-not $gpu -and $p.Gpu) { $gpu = @(@(Como-Arreglo $Perfil.GPUs) | Where-Object { $_.Nombre -eq $p.Gpu })[0] }
        if (-not $gpu -and $p.GpuPCI) {
            $marca = Get-MarcaPorPCI $p.GpuPCI
            $mismas = @(@(Como-Arreglo $Perfil.GPUs) | Where-Object { $_.Marca -eq $marca })
            if ($mismas.Count -eq 1) { $gpu = $mismas[0] }
        }
        if ($clon) {
            $p | Add-Member -Force NoteProperty Gpu ''
            $p | Add-Member -Force NoteProperty EnIntegrada $false
            $p | Add-Member -Force NoteProperty Principal $false
            $p | Add-Member -Force NoteProperty Duplicada $true
        } elseif ($gpu) {
            $p | Add-Member -Force NoteProperty Gpu $gpu.Nombre
            $p | Add-Member -Force NoteProperty EnIntegrada ([bool]$gpu.Integrada)
        } elseif ($null -eq $p.EnIntegrada) { $p | Add-Member -Force NoteProperty EnIntegrada $false }
        $res += $p
    }
    return $res
}

function Test-PantallasDetalladas($Perfil) {
    return (@(@(Como-Arreglo $Perfil.Pantallas) | Where-Object { $_.Conexion }).Count -gt 0)
}

# Puntaje para elegir la pantalla de juego: la que sale de la gráfica dedicada,
# luego la de más Hz y luego la más grande.
function Get-PuntajePantalla($P) {
    $s = 0
    if (-not $P.EnIntegrada) { $s += 1000000 }
    $s += [int]$P.HzMax * 1000
    $s += [int](([double]$P.Ancho * [double]$P.Alto) / 100000)
    return $s
}

# Decide en qué pantalla se juega y cómo dejarla. Modo (de la configuración):
#   'auto'    = si la laptop está duplicada en una externa, la imagen queda solo en la externa
#   'siempre' = también si está en Extender
#   'nunca'   = no cambia qué pantallas se usan (solo sube la frecuencia)
function Get-PlanPantalla($Perfil, [string]$Modo = 'auto') {
    if (-not (Test-PantallasDetalladas $Perfil)) { return $null }
    $todas = @(@(Como-Arreglo $Perfil.Pantallas) | Where-Object { $_.Conexion })
    $internas = @($todas | Where-Object { $_.Interna })
    $externas = @($todas | Where-Object { -not $_.Interna -and $_.Conexion -ne 'Virtual' })
    $topo = [int]$Perfil.Topologia
    $laptop = ($Perfil.Tipo -eq 'Laptop')
    $dedicada = $Perfil.GPUJuego -and -not $Perfil.GPUJuego.Integrada
    $soloExterna = $false; $caso = ''; $obj = $null
    $avisos = New-Object System.Collections.ArrayList
    $sugerencias = New-Object System.Collections.ArrayList

    if ($externas.Count -gt 0 -and $internas.Count -gt 0) {
        $obj = @($externas | Sort-Object { Get-PuntajePantalla $_ } -Descending)[0]
        $caso = 'Externa'
        if ($Modo -ne 'nunca') {
            if ($topo -eq 2) { $soloExterna = $true }
            elseif ($topo -eq 4 -and $Modo -eq 'siempre') { $soloExterna = $true }
        }
        if (-not $soloExterna -and $topo -eq 4) {
            [void]$sugerencias.Add(('Tienes la pantalla de la laptop extendida con {0}. Si solo juegas en {0}, en Game Mode Settings puedes pedir que la imagen quede solo ahí: la gráfica trabaja menos.' -f $(if ($obj.Nombre) { $obj.Nombre } else { 'la pantalla externa' })))
        }
    } elseif ($externas.Count -gt 0) {
        $principal = @($externas | Where-Object { $_.Principal })
        if ($principal.Count -gt 0) { $obj = $principal[0] } else { $obj = @($externas | Sort-Object { Get-PuntajePantalla $_ } -Descending)[0] }
        $caso = $(if ($laptop) { 'Externa' } else { 'Monitor' })
    } elseif ($internas.Count -gt 0) {
        $obj = $internas[0]; $caso = 'Interna'
    } else { return $null }

    # Monitor conectado a la placa base teniendo tarjeta gráfica (error muy común en PCs de escritorio)
    if ($dedicada -and $obj.EnIntegrada -and -not $obj.Interna) {
        if ($laptop) {
            [void]$sugerencias.Add(('La salida {0} de esta laptop va por la gráfica integrada: {1} hace el trabajo, pero cada cuadro se copia y se pierden algunos FPS. Si la laptop tiene otra salida (USB-C o DisplayPort) conectada a la dedicada, pruébala.' -f $obj.Conexion, $Perfil.GPUJuego.Nombre))
        } else {
            [void]$avisos.Add(('El monitor está conectado a la salida de video de la placa base, no a la tarjeta gráfica {0}. Conecta el cable a la tarjeta gráfica (la salida que está más abajo, atrás de la PC): suele dar muchísimos más FPS.' -f $Perfil.GPUJuego.Nombre))
        }
    }

    $hzObjetivo = [math]::Max([int]$obj.Hz, [int]$obj.HzMax)
    if ($topo -eq 2 -and -not $soloExterna) {
        # Duplicando, todas muestran lo mismo: manda la más lenta
        $hzObjetivo = [int](@($todas | ForEach-Object { [math]::Max([int]$_.Hz, [int]$_.HzMax) } | Measure-Object -Minimum).Minimum)
    }
    $subir = ($hzObjetivo -gt [int]$obj.Hz)
    return [pscustomobject]@{
        Caso = $caso; Pantalla = $obj; SoloExterna = $soloExterna; Topologia = $topo
        HzObjetivo = [int]$hzObjetivo; SubirHz = $subir
        Cambia = ($soloExterna -or $subir)
        Avisos = @($avisos); Sugerencias = @($sugerencias)
    }
}

function Get-NombrePantalla($P) {
    if ($P.Interna) { return 'la pantalla de la laptop' }
    $n = if ($P.Nombre) { $P.Nombre } else { 'la pantalla externa' }
    return ('{0} ({1})' -f $n, $P.Conexion)
}

function Get-TextoPlanPantalla($PP) {
    $n = Get-NombrePantalla $PP.Pantalla
    if ($PP.SoloExterna) { return ('Imagen solo en {0} a {1} Hz: la gráfica envía cada cuadro directo, sin duplicar en la laptop' -f $n, $PP.HzObjetivo) }
    return ('Poner {0} a su frecuencia máxima: {1} Hz (ahora {2} Hz)' -f $n, $PP.HzObjetivo, $PP.Pantalla.Hz)
}

# ---------- Resoluciones para un juego (0.1.18) ----------
# Pantalla donde se juega: la externa principal, otra externa, la principal o la primera.
function Get-PantallaDeJuego($Perfil) {
    $ps = @(Como-Arreglo $Perfil.Pantallas | Where-Object { $_ })
    if (-not $ps.Count) { return $null }
    foreach ($f in @({ param($x) -not $x.Interna -and $x.Principal }, { param($x) -not $x.Interna }, { param($x) $x.Principal })) {
        $c = @($ps | Where-Object { & $f $_ }); if ($c.Count) { return $c[0] }
    }
    return $ps[0]
}

$Script:ResolucionesComunes = @(
    '1280x720', '1600x900', '1920x1080', '2560x1440', '3200x1800', '3840x2160',     # 16:9
    '1280x800', '1440x900', '1680x1050', '1920x1200', '2560x1600', '3840x2400',     # 16:10
    '2560x1080', '3440x1440', '3840x1600', '5120x2160')                              # 21:9

# Opciones de resolución para un juego según la pantalla (sus modos reales), la gráfica
# y lo que el propio juego midió en este equipo. Función pura (sin Windows): se prueba sola.
#   $Modos: textos "AnchoxAlto@Hz" de la pantalla (vacío si no se pudieron leer).
#   $Juego: con .Recomendada "AnchoxAlto" (lo que el juego midió), opcional.
# Devuelve Opciones (de menor a mayor, cada una con Texto, X, Y, Hz), Recomendada, Nativa y Razon.
function Get-OpcionesResolucion($Perfil, [string[]]$Modos, $Juego) {
    $pant = Get-PantallaDeJuego $Perfil
    # Modos reales: resolución -> frecuencia más alta
    $hz = @{}
    foreach ($m in @($Modos | Where-Object { $_ })) {
        if ($m -match '^(\d+)x(\d+)(?:@(\d+))?') {
            $k = "$($Matches[1])x$($Matches[2])"; $h = if ($Matches[3]) { [int]$Matches[3] } else { 0 }
            if ($h -gt 500) { continue }
            if (-not $hz.ContainsKey($k) -or $h -gt $hz[$k]) { $hz[$k] = $h }
        }
    }
    # Nativa: la más grande que admite la pantalla (o la actual si no hay modos)
    $nx = 0; $ny = 0
    foreach ($k in $hz.Keys) { $d = $k -split 'x'; if ([int]$d[0] * [int]$d[1] -gt $nx * $ny) { $nx = [int]$d[0]; $ny = [int]$d[1] } }
    if ($nx -le 0 -and $pant) { $nx = [int]$pant.Ancho; $ny = [int]$pant.Alto }
    if ($nx -le 0) { $nx = 1920; $ny = 1080 }
    $prop = $nx / $ny
    $lista = New-Object System.Collections.ArrayList
    foreach ($r in @($Script:ResolucionesComunes + @("${nx}x${ny}") + @($hz.Keys))) {
        $d = $r -split 'x'; $x = [int]$d[0]; $y = [int]$d[1]
        if ($x -lt 1280 -or $x -gt $nx -or $y -gt $ny) { continue }
        if ([math]::Abs(($x / $y) - $prop) -gt 0.03) { continue }            # misma forma que la pantalla
        if ($hz.Count -and -not $hz.ContainsKey($r)) { continue }              # la pantalla la admite
        if (@($lista | Where-Object { $_.X -eq $x -and $_.Y -eq $y }).Count) { continue }
        $h = if ($hz.ContainsKey($r)) { [int]$hz[$r] } elseif ($pant) { [int]$pant.HzMax } else { 0 }
        [void]$lista.Add([pscustomobject]@{ X = $x; Y = $y; Hz = $h; Texto = "${x}x${y}" })
    }
    $ops = @($lista | Sort-Object { $_.X * $_.Y })
    # Recomendada según la gráfica: alta = nativa; media hasta 1440 de alto; entrada hasta 1200; integrada hasta 900
    $g = $Perfil.GPUJuego
    $clase = if ($g -and $g.Clase) { [string]$g.Clase } elseif ($g) { Get-ClaseGPU $g.Nombre ([int]$g.VRAM_MB) ([bool]$g.Integrada) } else { 'integrada' }
    $tope = switch ($clase) { 'alta' { 100000 } 'media' { 1440 } 'entrada' { 1200 } default { 900 } }
    $rec = @($ops | Where-Object { $_.Y -le $tope }) | Select-Object -Last 1
    if (-not $rec) { $rec = $ops[0] }
    $gnom = if ($g) { [string]$g.Nombre } else { 'la gráfica integrada' }
    $razon = switch ($clase) {
        'alta'    { "Tu gráfica ($gnom) puede con la resolución completa de la pantalla." }
        'media'   { "Con tu gráfica ($gnom), $($rec.Texto) equilibra nitidez y FPS." }
        'entrada' { "Tu gráfica ($gnom) es de gama de entrada: $($rec.Texto) da más FPS y menos calor; una resolución mayor se ve más nítida pero baja los FPS." }
        default   { "Con gráfica integrada, $($rec.Texto) es la que mejor rinde." }
    }
    # Lo que el juego midió en este equipo (Unreal guarda su propia recomendación): si es menor, manda.
    if ($Juego -and $Juego.Recomendada -and [string]$Juego.Recomendada -match '^(\d+)x(\d+)$') {
        $jx = [int]$Matches[1]; $jy = [int]$Matches[2]
        $j = @($ops | Where-Object { $_.X -eq $jx -and $_.Y -eq $jy })
        if ($j.Count -and ($jx * $jy) -lt ($rec.X * $rec.Y)) {
            $rec = $j[0]; $razon = "El propio juego midió este equipo y recomienda $($rec.Texto)."
        }
    }
    foreach ($o in $ops) {
        $marcas = @()
        if ($o.X -eq $nx -and $o.Y -eq $ny) { $marcas += 'nativa' }
        if ($o -eq $rec) { $marcas += 'recomendada' }
        $o | Add-Member -Force NoteProperty Etiqueta ("{0}{1}{2}" -f $o.Texto, $(if ($o.Hz -gt 0) { " · $($o.Hz) Hz" } else { '' }), $(if ($marcas.Count) { " (" + ($marcas -join ', ') + ")" } else { '' }))
    }
    return [pscustomobject]@{
        Pantalla = $(if ($pant) { $pant.Nombre } else { '' }); Nativa = "${nx}x${ny}"; Clase = $clase
        Opciones = $ops; Recomendada = $rec; Razon = $razon
    }
}

# Modos de una pantalla ("AnchoxAlto@Hz"); vacío si no se pueden leer.
function Get-ModosPantalla($Pantalla) {
    if (-not $Pantalla -or -not (Cargar-Pantallas)) { return @() }
    try { return @([PantallasMJB]::Modos([string]$Pantalla.Gdi)) } catch { return @() }
}

# Pantallas guardadas que ya no están conectadas o encendidas (0.1.25: TV apagada por un apagón).
# Devuelve sus nombres; vacío si están todas.
function Get-PantallasFaltantes($Guardadas, $Actuales) {
    $rutas = @(Como-Arreglo $Actuales | ForEach-Object { [string]$_.Ruta } | Where-Object { $_ })
    return @(Como-Arreglo $Guardadas | Where-Object { $_.Ruta -and $rutas -notcontains [string]$_.Ruta } | ForEach-Object { if ($_.Nombre) { [string]$_.Nombre } else { 'una pantalla' } })
}

# ¿Quedaron las pantallas como estaban? Misma disposición (si se sabe) y cada pantalla guardada
# con su resolución y frecuencia.
function Test-PantallasComoAntes($Datos, [int]$TopologiaActual, $Actuales) {
    $antes = [int]$Datos.TopologiaAntes
    if (@(1, 2, 4, 8) -contains $antes -and $TopologiaActual -ne $antes) { return $false }
    foreach ($m in @(Como-Arreglo $Datos.Modos)) {
        $a = @(Como-Arreglo $Actuales | Where-Object { $_.Ruta -eq $m.Ruta })
        if ($a.Count -eq 0) { return $false }
        if ([int]$a[0].Ancho -ne [int]$m.Ancho -or [int]$a[0].Alto -ne [int]$m.Alto -or [int]$a[0].Hz -ne [int]$m.Hz) { return $false }
    }
    return $true
}

# Vigilante de la pantalla de juego (0.1.25). Cada paso dice si está conectada:
# 'perdida' tras 2 revisiones seguidas sin ella, 'vuelta' tras 2 seguidas con ella
# después de perderla, '' en otro caso. Como mucho 6 cambios por partida (si la
# conexión va y viene, se deja de mover la imagen).
function Nuevo-VigilaPantalla { return [pscustomobject]@{ Perdida = $false; Ausente = 0; Presente = 0; Cambios = 0 } }
function Paso-VigilaPantalla($V, [bool]$Presente) {
    if ($V.Cambios -ge 6) { return '' }
    if ($Presente) {
        $V.Ausente = 0; $V.Presente++
        if ($V.Perdida -and $V.Presente -ge 2) { $V.Perdida = $false; $V.Cambios++; return 'vuelta' }
    } else {
        $V.Presente = 0; $V.Ausente++
        if (-not $V.Perdida -and $V.Ausente -ge 2) { $V.Perdida = $true; $V.Cambios++; return 'perdida' }
    }
    return ''
}

# ---------- Lectura y cambios reales (solo Windows) ----------
function Cargar-Pantallas {
    if (-not (Es-Windows)) { return $false }
    if ('PantallasMJB' -as [type]) { return $true }
    [void](Cargar-Nativo); if ('PantallasMJB' -as [type]) { return $true }
    try { Add-Type -Path (Join-Path $PSScriptRoot 'PantallasMJB.cs') -ErrorAction Stop; return $true }
    catch { Escribir-Log "No se pudo cargar el módulo de pantallas: $($_.Exception.Message)" 'aviso'; return $false }
}

function Get-TopologiaActual { if (-not (Cargar-Pantallas)) { return 0 }; return [int][PantallasMJB]::Topologia() }
function Poner-Topologia([int]$T) { if (-not (Cargar-Pantallas)) { return $false }; return ([PantallasMJB]::PonerTopologia([uint32]$T) -eq 0) }

function Leer-Pantallas {
    if (-not (Cargar-Pantallas)) { return @() }
    $res = @()
    foreach ($l in [PantallasMJB]::Activas()) {
        $c = $l -split '\|'
        if ($c.Count -lt 11) { continue }
        $gdi = $c[0]; $ancho = [int]$c[4]; $alto = [int]$c[5]; $hz = [int][math]::Round([double]$c[6])
        $max = $hz
        try {
            foreach ($m in [PantallasMJB]::Modos($gdi)) {
                if ($m -like "${ancho}x${alto}@*") { $h = [int]($m -split '@')[1]; if ($h -gt $max -and $h -le 500) { $max = $h } }
            }
        } catch { }
        $con = Get-TipoConexion ([double]$c[3])
        $res += [pscustomobject]@{
            Gdi = $gdi; Nombre = $(if ($c[1]) { $c[1] } else { $c[2] }); Conexion = $con; Interna = ($con -eq 'Interna')
            Ancho = $ancho; Alto = $alto; Hz = $hz; HzMax = $max
            Principal = ([int]$c[7] -eq 0 -and [int]$c[8] -eq 0)
            Ruta = $c[9]; GpuPCI = (Get-ClavePCI $c[10]); Gpu = ''
        }
    }
    return $res
}

# Frecuencia más alta que admite la pantalla en su resolución actual.
function Poner-HzMaximo($P, [int]$Hz = 0) {
    if (-not (Cargar-Pantallas)) { return 0 }
    $max = $Hz
    if ($max -le 0) {
        foreach ($m in [PantallasMJB]::Modos($P.Gdi)) {
            if ($m -like "$($P.Ancho)x$($P.Alto)@*") { $h = [int]($m -split '@')[1]; if ($h -gt $max -and $h -le 500) { $max = $h } }
        }
    }
    if ($max -gt 0 -and $max -ne [int]$P.Hz) {
        $r = [PantallasMJB]::PonerModo($P.Gdi, [uint32]$P.Ancho, [uint32]$P.Alto, [uint32]$max)
        Escribir-Log "Pantalla $($P.Nombre): $($P.Hz) -> $max Hz (resultado $r)"
        Esperar 1500
    }
    $actual = @(Leer-Pantallas | Where-Object { $_.Ruta -eq $P.Ruta })
    if ($actual.Count -gt 0) { return [int]$actual[0].Hz }
    return 0
}

# Pone una pantalla en la resolución y frecuencia guardadas. Devuelve la frecuencia que quedó.
function Poner-ModoGuardado($P, $Guardado) {
    if (-not (Cargar-Pantallas)) { return 0 }
    if ([int]$P.Ancho -ne [int]$Guardado.Ancho -or [int]$P.Alto -ne [int]$Guardado.Alto -or [int]$P.Hz -ne [int]$Guardado.Hz) {
        $r = [PantallasMJB]::PonerModo($P.Gdi, [uint32]$Guardado.Ancho, [uint32]$Guardado.Alto, [uint32]$Guardado.Hz)
        Escribir-Log "Pantalla $($P.Nombre): $($P.Ancho)x$($P.Alto) a $($P.Hz) Hz -> $($Guardado.Ancho)x$($Guardado.Alto) a $($Guardado.Hz) Hz (resultado $r)"
        Esperar 1500
    }
    $a = @(Leer-Pantallas | Where-Object { $_.Ruta -eq $P.Ruta })
    if ($a.Count -gt 0) { return [int]$a[0].Hz }
    return 0
}

# 0.1.26: si la pantalla externa ya no está, que la imagen quede en la de la laptop.
# Devuelve $true si la laptop queda mostrando imagen.
function Dejar-ImagenVisible {
    if (@(Leer-Pantallas | Where-Object { $_.Interna }).Count -gt 0) { return $true }
    if (-not (Poner-Topologia 1)) { return $false }
    Esperar 4000
    return (@(Leer-Pantallas | Where-Object { $_.Interna }).Count -gt 0)
}

function Buscar-PantallaActiva([string]$Ruta, [switch]$CualquierExterna) {
    $act = @(Leer-Pantallas)
    $p = @($act | Where-Object { $_.Ruta -and $_.Ruta -eq $Ruta })
    if ($p.Count -gt 0) { return $p[0] }
    if ($CualquierExterna) { $e = @($act | Where-Object { -not $_.Interna }); if ($e.Count -gt 0) { return $e[0] } }
    return $null
}

function Aplicar-Pantalla {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    $pp = $Accion.Parametros
    $antesTopo = if ($Prueba) { [int]$Perfil.Topologia } else { Get-TopologiaActual }
    $modos = @()
    if (-not $Prueba) { foreach ($a in @(Leer-Pantallas)) { $modos += [pscustomobject]@{ Ruta = $a.Ruta; Nombre = $a.Nombre; Ancho = $a.Ancho; Alto = $a.Alto; Hz = $a.Hz } } }
    $cambio = [pscustomobject]@{ TopologiaAntes = $antesTopo; Modos = @($modos); ModosSolo = @() }
    Anotar-Cambio $Diario 'Pantalla' $cambio
    if ($Prueba) { return $true }

    $obj = $null
    if ($pp.SoloExterna -and $antesTopo -ne 8) {
        if (-not (Poner-Topologia 8)) { return [pscustomobject]@{ Ok = $false; Texto = 'No se pudo dejar la imagen solo en la pantalla externa; las pantallas quedan como estaban' } }
        Esperar 4000
        $obj = Buscar-PantallaActiva $pp.Ruta -CualquierExterna
        if (-not $obj) {
            [void](Poner-Topologia $antesTopo)
            Esperar 3000
            return [pscustomobject]@{ Ok = $false; Texto = 'La pantalla externa no respondió al dejarla sola; las pantallas quedan como estaban' }
        }
        # Frecuencia de la externa en "solo segunda pantalla" antes de subirla, para devolverla al restaurar
        $cambio.ModosSolo = @([pscustomobject]@{ Ruta = $obj.Ruta; Ancho = $obj.Ancho; Alto = $obj.Alto; Hz = $obj.Hz })
        Guardar-Diario $Diario
    } else {
        $obj = Buscar-PantallaActiva $pp.Ruta
        if (-not $obj) { return [pscustomobject]@{ Ok = $false; Texto = 'No encontré la pantalla de juego; se deja como estaba' } }
    }
    $hz = Poner-HzMaximo $obj
    $n = Get-NombrePantalla $obj
    # 0.1.25: el registrador de la partida vigila esta pantalla; si se desconecta (apagón, TV
    # apagada) pasa la imagen a la laptop y, si vuelve, la deja otra vez como aquí.
    if ($pp.SoloExterna -and $hz -gt 0) {
        try { Guardar-Json (Get-RutaDatos 'pantalla-juego.json') ([pscustomobject]@{ Ruta = $obj.Ruta; Nombre = $n; Ancho = $obj.Ancho; Alto = $obj.Alto; Hz = $hz; SoloExterna = $true }) } catch { }
    }
    if ($pp.SoloExterna) { $t = 'Imagen solo en {0}, {1}x{2} a {3} Hz: la gráfica la envía directo, sin duplicar en la laptop' -f $n, $obj.Ancho, $obj.Alto, $hz }
    else { $t = '{0}: {1}x{2} a {3} Hz (su máximo)' -f $(if ($obj.Interna) { 'Pantalla de la laptop' } else { $n }), $obj.Ancho, $obj.Alto, $hz }
    return [pscustomobject]@{ Ok = ($hz -gt 0); Texto = $t }
}

function Restaurar-Pantalla($Datos) {
    Remove-Item (Get-RutaDatos 'pantalla-juego.json') -Force -ErrorAction SilentlyContinue
    $ok = $true
    $topo = Get-TopologiaActual
    foreach ($m in @(Como-Arreglo $Datos.ModosSolo)) {
        if ($topo -ne 8) { break }
        $a = Buscar-PantallaActiva $m.Ruta
        if ($a -and [int]$a.Hz -ne [int]$m.Hz -and $a.Ancho -eq $m.Ancho -and $a.Alto -eq $m.Alto) { [void](Poner-HzMaximo $a ([int]$m.Hz)) }
    }
    $antes = [int]$Datos.TopologiaAntes
    if (@(1, 2, 4, 8) -contains $antes -and $topo -ne $antes) {
        $ok = Poner-Topologia $antes
        Esperar 4000
    }
    foreach ($m in @(Como-Arreglo $Datos.Modos)) {
        $a = Buscar-PantallaActiva $m.Ruta
        if ($a -and [int]$a.Hz -ne [int]$m.Hz -and $a.Ancho -eq $m.Ancho -and $a.Alto -eq $m.Alto) {
            $h = Poner-HzMaximo $a ([int]$m.Hz)
            if ($h -ne [int]$m.Hz) { $ok = $false }
        }
    }
    # 0.1.25: Windows a veces responde con error pero deja las pantallas bien (o tarda en
    # aplicarlo). Se vuelve a mirar unos segundos después antes de darlo por fallido.
    if (-not $ok) {
        Esperar 3000
        $ok = Test-PantallasComoAntes $Datos (Get-TopologiaActual) @(Leer-Pantallas)
        if ($ok) { Escribir-Log 'Pantallas: quedaron como estaban al volver a revisarlas' }
    }
    return [bool]$ok
}

# ==========================================================================
#  Posición de los iconos del escritorio
#  Al pasar a una sola pantalla cambia el tamaño del escritorio y Windows recoloca
#  los iconos. Se leen de la lista del escritorio (Explorer) antes del cambio y se
#  vuelven a poner al restaurar. Funciona también con permiso de administrador.
# ==========================================================================

# ---------- Función pura (se prueba en Linux) ----------
# Qué iconos hay que mover: se emparejan por nombre (en orden si hay nombres repetidos).
# Iconos nuevos o borrados mientras se jugaba se dejan como estén.
function Get-MovimientosIconos($Guardados, $Actuales) {
    $porNombre = @{}
    foreach ($g in @(Como-Arreglo $Guardados)) {
        $k = [string]$g.Nombre
        if (-not $porNombre.ContainsKey($k)) { $porNombre[$k] = New-Object System.Collections.ArrayList }
        [void]$porNombre[$k].Add($g)
    }
    $mov = New-Object System.Collections.ArrayList
    foreach ($a in @(Como-Arreglo $Actuales)) {
        $k = [string]$a.Nombre
        if (-not $porNombre.ContainsKey($k) -or $porNombre[$k].Count -eq 0) { continue }
        $g = $porNombre[$k][0]; $porNombre[$k].RemoveAt(0)
        if ([int]$g.X -ne [int]$a.X -or [int]$g.Y -ne [int]$a.Y) {
            [void]$mov.Add([pscustomobject]@{ Nombre = $k; Indice = [int]$a.Indice; X = [int]$g.X; Y = [int]$g.Y })
        }
    }
    return @($mov)
}

# 0.1.27: cada forma de usar las pantallas (solo TV, Duplicar...) tiene su propia separación
# entre iconos. Si al restaurar la separación es otra, las posiciones en píxeles caen en la
# casilla más cercana y quedan huecos. Se convierten por casilla (columna y fila).
# $Esp* = [pscustomobject]@{ X; Y } (separación); devuelve la lista con X e Y convertidas,
# o la original si no hace falta o no se puede (falta un dato, o dos caerían en la misma casilla).
# Separación de la rejilla medida en las propias posiciones: el máximo común divisor de las
# distancias entre columnas (y entre filas). $null si no se puede saber o si los iconos están
# sueltos (sin rejilla: menos de 40 px).
function Get-RejillaIconos($Iconos) {
    $l = @(Como-Arreglo $Iconos)
    $mcd = { param($a, $b) while ($b -ne 0) { $t = $b; $b = $a % $b; $a = $t }; return $a }
    $paso = foreach ($eje in 'X', 'Y') {
        $v = @($l | ForEach-Object { [int]$_.$eje } | Sort-Object -Unique)
        $p = 0
        for ($i = 1; $i -lt $v.Count; $i++) { $p = & $mcd $p ($v[$i] - $v[0]) }
        $p
    }
    if ($paso[0] -lt 40 -or $paso[1] -lt 40) { return $null }
    return [pscustomobject]@{ X = [int]$paso[0]; Y = [int]$paso[1] }
}

function Convertir-IconosPorCasilla($Guardados, $EspGuardado, $EspActual, $Actuales) {
    $g = @(Como-Arreglo $Guardados)
    if ($g.Count -eq 0 -or -not $EspGuardado -or -not $EspActual) { return $g }
    $sxg = [int]$EspGuardado.X; $syg = [int]$EspGuardado.Y; $sxa = [int]$EspActual.X; $sya = [int]$EspActual.Y
    if ($sxg -le 0 -or $syg -le 0 -or $sxa -le 0 -or $sya -le 0) { return $g }
    if ($sxg -eq $sxa -and $syg -eq $sya) { return $g }
    $a = @(Como-Arreglo $Actuales)
    $ogx = [int](($g | Measure-Object X -Minimum).Minimum) % $sxg; $ogy = [int](($g | Measure-Object Y -Minimum).Minimum) % $syg
    $oax = $ogx; $oay = $ogy
    if ($a.Count -gt 0) { $oax = [int](($a | Measure-Object X -Minimum).Minimum) % $sxa; $oay = [int](($a | Measure-Object Y -Minimum).Minimum) % $sya }
    $res = @(); $vistos = @{}
    foreach ($i in $g) {
        $col = [int][math]::Round(([int]$i.X - $ogx) / $sxg); $fila = [int][math]::Round(([int]$i.Y - $ogy) / $syg)
        $k = "$col,$fila"
        if ($vistos.ContainsKey($k)) { return $g }
        $vistos[$k] = $true
        $res += [pscustomobject]@{ Nombre = $i.Nombre; X = $oax + $sxa * $col; Y = $oay + $sya * $fila }
    }
    return $res
}

# ---------- Lado real (Windows) ----------
$Script:CodigoIconos = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
namespace ModoJuegoB {
public class IconoPos { public string Nombre; public int Indice; public int X; public int Y; }
public static class Iconos {
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string w);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string w);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint acc, bool inh, uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr VirtualAllocEx(IntPtr p, IntPtr a, UIntPtr size, uint type, uint prot);
    [DllImport("kernel32.dll")] static extern bool VirtualFreeEx(IntPtr p, IntPtr a, UIntPtr size, uint type);
    [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr p, IntPtr a, byte[] b, UIntPtr n, out UIntPtr r);
    [DllImport("kernel32.dll")] static extern bool WriteProcessMemory(IntPtr p, IntPtr a, byte[] b, UIntPtr n, out UIntPtr w);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    const uint LVM_GETITEMCOUNT = 0x1004, LVM_SETITEMPOSITION = 0x100F, LVM_GETITEMPOSITION = 0x1010, LVM_GETITEMTEXTW = 0x1073;

    public static IntPtr Lista() {
        IntPtr def = FindWindowEx(FindWindow("Progman", null), IntPtr.Zero, "SHELLDLL_DefView", null);
        if (def == IntPtr.Zero) {
            EnumWindows(delegate (IntPtr h, IntPtr l) {
                IntPtr d = FindWindowEx(h, IntPtr.Zero, "SHELLDLL_DefView", null);
                if (d != IntPtr.Zero) { def = d; return false; }
                return true;
            }, IntPtr.Zero);
        }
        if (def == IntPtr.Zero) return IntPtr.Zero;
        return FindWindowEx(def, IntPtr.Zero, "SysListView32", null);
    }

    // Lee nombre y posición de cada icono. Explorer es de 64 bits: la estructura LVITEMW
    // tiene pszText en el byte 24 y cchTextMax en el 32.
    public static List<IconoPos> Leer() {
        List<IconoPos> res = new List<IconoPos>();
        if (IntPtr.Size != 8) return res;
        IntPtr lv = Lista();
        if (lv == IntPtr.Zero) return res;
        uint pid; GetWindowThreadProcessId(lv, out pid);
        IntPtr hp = OpenProcess(0x0008 | 0x0010 | 0x0020 | 0x0400, false, pid);
        if (hp == IntPtr.Zero) return res;
        IntPtr mem = VirtualAllocEx(hp, IntPtr.Zero, (UIntPtr)4096, 0x1000 | 0x2000, 0x04);
        if (mem == IntPtr.Zero) { CloseHandle(hp); return res; }
        try {
            int n = (int)SendMessage(lv, LVM_GETITEMCOUNT, IntPtr.Zero, IntPtr.Zero);
            for (int i = 0; i < n; i++) {
                byte[] item = new byte[96];
                BitConverter.GetBytes((uint)1).CopyTo(item, 0);
                BitConverter.GetBytes(i).CopyTo(item, 4);
                BitConverter.GetBytes(mem.ToInt64() + 512).CopyTo(item, 24);
                BitConverter.GetBytes(260).CopyTo(item, 32);
                UIntPtr io;
                WriteProcessMemory(hp, mem, item, (UIntPtr)item.Length, out io);
                int len = (int)SendMessage(lv, LVM_GETITEMTEXTW, (IntPtr)i, mem);
                byte[] txt = new byte[520];
                ReadProcessMemory(hp, new IntPtr(mem.ToInt64() + 512), txt, (UIntPtr)txt.Length, out io);
                string nombre = Encoding.Unicode.GetString(txt, 0, Math.Max(0, Math.Min(len, 260)) * 2);
                SendMessage(lv, LVM_GETITEMPOSITION, (IntPtr)i, new IntPtr(mem.ToInt64() + 1536));
                byte[] pt = new byte[8];
                ReadProcessMemory(hp, new IntPtr(mem.ToInt64() + 1536), pt, (UIntPtr)8, out io);
                IconoPos ip = new IconoPos();
                ip.Nombre = nombre; ip.Indice = i; ip.X = BitConverter.ToInt32(pt, 0); ip.Y = BitConverter.ToInt32(pt, 4);
                res.Add(ip);
            }
        } finally {
            VirtualFreeEx(hp, mem, UIntPtr.Zero, 0x8000);
            CloseHandle(hp);
        }
        return res;
    }

    public static bool Mover(int indice, int x, int y) {
        IntPtr lv = Lista();
        if (lv == IntPtr.Zero) return false;
        return SendMessage(lv, LVM_SETITEMPOSITION, (IntPtr)indice, (IntPtr)(((y & 0xFFFF) << 16) | (x & 0xFFFF))) != IntPtr.Zero;
    }
}
}
'@

function Cargar-Iconos { if (-not ('ModoJuegoB.Iconos' -as [type])) { [void](Cargar-Nativo) }; if (-not ('ModoJuegoB.Iconos' -as [type])) { Add-Type -TypeDefinition $Script:CodigoIconos -Language CSharp } }

function Get-IconosEscritorio {
    Cargar-Iconos
    return @([ModoJuegoB.Iconos]::Leer() | ForEach-Object { [pscustomobject]@{ Nombre = $_.Nombre; Indice = $_.Indice; X = $_.X; Y = $_.Y } })
}

function Aplicar-IconosEscritorio {
    param($Accion, $Diario, $Perfil, [switch]$Prueba)
    if ($Prueba) { Anotar-Cambio $Diario 'IconosEscritorio' ([pscustomobject]@{ Iconos = @() }); return $true }
    $lista = @()
    try { $lista = @(Get-IconosEscritorio) } catch { Escribir-Log "Iconos del escritorio: $($_.Exception.Message)" 'aviso' }
    if ($lista.Count -eq 0) {
        return [pscustomobject]@{ Ok = $true; Texto = 'Iconos del escritorio: no pude leer dónde están; si cambian de sitio, Windows los coloca solo' }
    }
    Anotar-Cambio $Diario 'IconosEscritorio' ([pscustomobject]@{ Iconos = @($lista | ForEach-Object { [pscustomobject]@{ Nombre = $_.Nombre; X = $_.X; Y = $_.Y } }); Espaciado = (Get-RejillaIconos $lista) })
    return [pscustomobject]@{ Ok = $true; Texto = "Guardada la posición de $($lista.Count) iconos del escritorio" }
}

# Se llama después de devolver las pantallas: se espera a que Windows termine de recolocar
# y se ponen en su sitio; una segunda vuelta corrige lo que Windows mueva después.
function Restaurar-IconosEscritorio($Datos) {
    $guardados = @(Como-Arreglo $Datos.Iconos)
    if ($guardados.Count -eq 0) { return $true }
    $movidos = 0; $pendientes = 0
    foreach ($vuelta in 1..2) {
        Start-Sleep -Milliseconds 2500
        $actuales = @()
        try { $actuales = @(Get-IconosEscritorio) } catch { Escribir-Log "Iconos del escritorio: $($_.Exception.Message)" 'aviso'; break }
        if ($vuelta -eq 1) {
            # 0.1.27: si la separación de los iconos no es la de cuando se guardaron, por casilla
            $espAct = Get-RejillaIconos $actuales
            $conv = @(Convertir-IconosPorCasilla $guardados $Datos.Espaciado $espAct $actuales)
            if ($Datos.Espaciado -and $espAct -and ([int]$Datos.Espaciado.X -ne $espAct.X -or [int]$Datos.Espaciado.Y -ne $espAct.Y)) {
                Escribir-Log "Iconos del escritorio: otra separación ($($Datos.Espaciado.X)x$($Datos.Espaciado.Y) -> $($espAct.X)x$($espAct.Y)), se ponen por casilla"
            }
            $guardados = $conv
        }
        $mov = @(Get-MovimientosIconos $guardados $actuales)
        $pendientes = $mov.Count
        if ($mov.Count -eq 0) { break }
        foreach ($m in $mov) { if ([ModoJuegoB.Iconos]::Mover($m.Indice, $m.X, $m.Y)) { $movidos++ } }
    }
    Escribir-Log "Iconos del escritorio: $movidos movidos a su sitio"
    return $true
}
