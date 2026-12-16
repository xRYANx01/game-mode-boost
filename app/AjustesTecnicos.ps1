# ==========================================================================
#  MODO JUEGO (versión B) - Ajustes técnicos
#  Pestañas: Equipo, Plan y niveles, Juegos, Registro, Acerca de.
#  Nada se aplica sin que el usuario pulse un botón y lo confirme.
# ==========================================================================
param([string]$Simulado, [switch]$SoloTexto, [switch]$QuitarPermiso, [switch]$Elevado)
$ErrorActionPreference = 'Continue'
foreach ($m in 'Comun', 'Nativo', 'Deteccion', 'Pantallas', 'Plan', 'Acciones', 'Cierre', 'Monitor', 'Analisis', 'Extras', 'Interfaz', 'Telemetria', 'Permisos', 'Accesos', 'Desinstalacion') { . (Join-Path $PSScriptRoot "$m.ps1") }

$Script:RutaAjustes = $PSCommandPath
# Quitar el permiso guardado (se abre así, con permisos, desde la pestaña Acerca de)
if ($QuitarPermiso) {
    if (Es-Administrador) {
        $ok = Quitar-Permiso
        Mostrar-Ventana 'Permiso de administrador' @($(if ($ok) { 'Listo: quité las tareas de Game Mode Boost y su copia en Archivos de programa. La próxima vez que uses Game Mode Boost, Windows volverá a pedir permiso.' } else { 'Quité las tareas de Game Mode Boost, pero no pude borrar su carpeta en Archivos de programa. Puedes borrarla a mano.' })) 12
    }
    return
}

# Con ventana, primero una ventanita que dice qué está haciendo (leer el equipo toma unos segundos).
$Script:ConVentana = (-not $SoloTexto) -and (Cargar-Formularios)
$Script:Cargando = $null
if ($Script:ConVentana) { $Script:Cargando = New-Cargando 'Game Mode Settings' 'Analizando tu equipo...' }
$perfil = Get-PerfilEquipo -Simulado $Simulado
Poner-Cargando $Script:Cargando 'Preparando los ajustes...'
$config = Leer-Config
$Script:Config = $config
$calib = Leer-Calibracion

$Script:NombresTopologia = @{ 1 = 'solo la pantalla de la laptop'; 2 = 'Duplicar'; 4 = 'Extender'; 8 = 'solo la pantalla externa' }

function Texto-Equipo($P, $C) {
    $l = New-Object System.Collections.ArrayList
    [void]$l.Add('EQUIPO')
    [void]$l.Add("  Tipo: $($P.Tipo)   Marca/modelo: $($P.Fabricante) $($P.Modelo)")
    [void]$l.Add("  Procesador: $($P.CPU.Nombre) ($($P.CPU.Nucleos) núcleos, $($P.CPU.Hilos) hilos)")
    foreach ($g in $P.GPUs) {
        $mem = if ($g.Integrada) { 'integrada, usa la RAM' } else { '{0} GB' -f [math]::Round([int]$g.VRAM_MB / 1024, 1) }
        $mx = if ([int]$g.MaxReferencia -gt 0) { ", boost de fábrica $($g.MaxReferencia) MHz" } elseif ($g.Marca -eq 'NVIDIA' -and -not $g.Integrada) { ', velocidad máxima: se mide en la primera partida' } else { '' }
        $usa = if ($P.GPUJuego -and $g.Nombre -eq $P.GPUJuego.Nombre) { '  <- para jugar' } else { '' }
        [void]$l.Add("  Gráfica: $($g.Nombre) ($mem, gama $($g.Clase)$mx)$usa")
    }
    [void]$l.Add(('  Memoria: {0} GB en {1} módulo(s){2}' -f $P.RAM.TotalGB, $P.RAM.Modulos, $(if ([int]$P.RAM.MHz -gt 0) { " a $($P.RAM.MHz) MHz" } else { '' })))
    foreach ($d in $P.Discos) { [void]$l.Add("  Disco: $($d.Tipo) de $($d.TamanoGB) GB") }
    if ($P.Bateria.Presente) { [void]$l.Add("  Batería: sí; cargador $(if ($P.Bateria.Cargador) { 'conectado' } else { 'DESCONECTADO' })") }
    [void]$l.Add("  Windows: $($P.Windows.Nombre) (compilación $($P.Windows.Build))")
    [void]$l.Add('')
    [void]$l.Add('SALIDAS DE VIDEO')
    if (Test-PantallasDetalladas $P) {
        if ([int]$P.Topologia -gt 0) { [void]$l.Add("  Modo de proyección (Win+P): $($Script:NombresTopologia[[int]$P.Topologia])") }
        foreach ($s in $P.Pantallas) {
            $n = if ($s.Interna) { 'Pantalla de la laptop' } elseif ($s.Nombre) { $s.Nombre } else { 'Pantalla externa' }
            $con = if ($s.Interna) { '' } else { " por $($s.Conexion)" }
            if ($s.Duplicada) {
                [void]$l.Add(('  {0}{1}: a {2} Hz (admite hasta {3} Hz)' -f $n, $con, $s.Hz, $s.HzMax))
            } else {
                $gpu = if ($s.Gpu) { $s.Gpu + $(if ($s.EnIntegrada) { ' (integrada)' } else { '' }) } else { 'gráfica no identificada' }
                [void]$l.Add(('  {0}{1}: {2}x{3} a {4} Hz (admite hasta {5} Hz), sale de {6}{7}' -f $n, $con, $s.Ancho, $s.Alto, $s.Hz, $s.HzMax, $gpu, $(if ($s.Principal) { ', principal' } else { '' })))
            }
        }
        if (@($P.Pantallas | Where-Object { $_.Duplicada }).Count -gt 0) { [void]$l.Add('  (En Duplicar las dos muestran la misma imagen y Windows no dice de qué gráfica sale cada una.)') }
        $pp = Get-PlanPantalla $P ([string]$C.PantallaExterna)
        if ($pp) {
            [void]$l.Add(('  Pantalla de juego: {0}{1}, a {2} Hz' -f (Get-NombrePantalla $pp.Pantalla), $(if ($pp.SoloExterna) { ' (la imagen queda solo ahí mientras juegas)' } else { '' }), $pp.HzObjetivo))
            foreach ($a in $pp.Avisos) { [void]$l.Add("  Aviso: $a") }
        }
    } else {
        foreach ($s in $P.Pantallas) { [void]$l.Add(('  Pantalla: {0} x {1} a {2} Hz' -f $s.Ancho, $s.Alto, $s.Hz)) }
        [void]$l.Add('  (No se pudo leer el detalle de las conexiones en este equipo.)')
    }
    [void]$l.Add('')
    [void]$l.Add('HERRAMIENTAS')
    [void]$l.Add("  MSI Afterburner (monitor en juego): $(if ($P.Herramientas.Afterburner) { 'instalado' } else { 'no encontrado' })")
    if ($P.Herramientas.Afterburner -and (Es-Windows)) {
        $t = Get-TeclaMonitor $P ([string]$C.TeclaMonitor)
        [void]$l.Add("  Tecla para ver u ocultar el monitor: $(if ($t) { $t.Nombre } else { 'no encontré una tecla simple; el monitor se verá desde el inicio' })")
    }
    [void]$l.Add("  RivaTuner (FPS y tope de FPS): $(if ($P.Herramientas.RTSS) { 'instalado' } else { 'no encontrado' })")
    [void]$l.Add("  nvidia-smi (límite de la gráfica): $(if ($P.Herramientas.NvidiaSmi) { 'disponible' } else { 'no disponible' })")
    [void]$l.Add("  Control de ventiladores: $(if ($P.ControlVentiladores -eq 'Acer') { 'Acer (el mismo que usa NitroSense)' } else { 'no disponible en este equipo (por ahora solo laptops Acer)' })")
    foreach ($t in (Get-LineasLimitesEquipo $P (Leer-Json (Get-RutaDatos 'ventiladores.json')))) { [void]$l.Add("  $t") }
    return @($l)
}

function Texto-Plan($P, [int]$N, $C) {
    $plan = New-PlanOptimizacion -Perfil $P -Nivel $N -Calibracion $C -Config $Script:Config
    $l = New-Object System.Collections.ArrayList
    [void]$l.Add("Nivel $($plan.Nivel): $($plan.NombreNivel)$(if ($plan.Nivel -eq $plan.NivelRecomendado) { '  (recomendado para este equipo)' })")
    [void]$l.Add('')
    foreach ($a in $plan.Acciones) { [void]$l.Add("  - $($a.Texto)$(if ($a.Admin) { ' [pide permiso de administrador]' })") }
    [void]$l.Add('')
    [void]$l.Add(('FPS esperados: unos {0} en competitivos y {1} en exigentes (gama {2}, pantalla de {3} Hz).' -f $plan.MetaFPS.Competitivos, $plan.MetaFPS.Exigentes, $plan.MetaFPS.Clase, $plan.MetaFPS.Hz))
    if (@($plan.Avisos).Count) { [void]$l.Add(''); foreach ($a in $plan.Avisos) { [void]$l.Add("Aviso: $a") } }
    if (@($plan.Sugerencias).Count) { [void]$l.Add(''); foreach ($s in $plan.Sugerencias) { [void]$l.Add("Sugerencia: $s") } }
    return @($l)
}

function Texto-Permiso([string]$Estado) {
    switch ($Estado) {
        'Listo'          { return 'Permiso de administrador guardado: sí. Game Mode Boost y Game Mode Recovery arrancan sin el aviso de Windows.' }
        'Desactualizado' { return 'Permiso de administrador guardado: hay archivos nuevos; Windows lo pedirá una vez más para copiarlos.' }
        default          { return 'Permiso de administrador guardado: no. Windows lo pedirá la próxima vez y quedará guardado.' }
    }
}

function Texto-Grados($v) { if ($null -ne $v -and [double]$v -gt 0) { return "$v °C" }; return 'sin dato' }

function Texto-Registro($C) {
    $l = New-Object System.Collections.ArrayList
    if (-not $C) { [void]$l.Add('Aún no hay partidas registradas. Activa Game Mode Boost, juega 10 a 15 minutos y luego usa Game Mode Recovery.'); return @($l) }
    [void]$l.Add(('Partidas analizadas: {0}. Prueba inicial: procesador {1}, gráfica {2} (parte más caliente).' -f $C.Sesiones, (Texto-Grados $C.CPU_p95), (Texto-Grados $C.GPU_p95)))
    if ($C.FactorGPU) { [void]$l.Add(('Límite aprendido de la gráfica: {0} % de su máximo.' -f [int]([double]$C.FactorGPU * 100))) }
    [void]$l.Add('')
    foreach ($h in @(Como-Arreglo $C.Historial)) {
        [void]$l.Add(('{0}  {1}  {2} min  FPS {3}  CPU {4}  GPU {5}{6}' -f ([string]$h.Fecha).Replace('T', ' ').Substring(0, 16), $(if ($h.Juego) { $h.Juego } else { '(sin juego detectado)' }), [math]::Round([int]$h.Segundos / 60), $(if ($h.FPS) { $h.FPS } else { 'sin dato' }), (Texto-Grados $h.CPU_p95), (Texto-Grados $h.GPU_p95), $(if ($h.Freno) { '  freno' })))
    }
    return @($l)
}

if (-not $Script:ConVentana) {
    Texto-Equipo $perfil $config; ''; Texto-Plan $perfil ([int]$config.Nivel) $calib; ''; Texto-Registro $calib; ''; Texto-Permiso (Get-EstadoPermiso)
    return
}

# ---------------- Ventana: tema oscuro como Game Mode Boost (0.1.18) ----------------
# Cabecera con el nombre y el equipo, menú a la izquierda con las secciones y,
# a la derecha, la sección elegida. Los juegos se buscan al abrir la sección Juegos.
# (dentro de una función para que el modo solo texto no cargue tipos de dibujo)
function Mostrar-VentanaAjustes {
    $Fuente = New-Object Drawing.Font('Segoe UI', 10)
    $Negrita = New-Object Drawing.Font('Segoe UI', 10, [Drawing.FontStyle]::Bold)
    $Mono = Get-FuenteMono 9.5
    function Nuevo($tipo, $props) { $c = New-Object "Windows.Forms.$tipo"; foreach ($k in $props.Keys) { $c.$k = $props[$k] }; return $c }
    function Boton($texto, $accion, $primario = $false) { $b = Nuevo Button @{ Text = $texto; AutoSize = $true; Padding = (New-Object Windows.Forms.Padding((Px 10), (Px 3), (Px 10), (Px 3))); Margin = (New-Object Windows.Forms.Padding(4)) }; if ($primario) { $b.Tag = 'primario' }; $b.Add_Click($accion); return $b }
    function Fila { Nuevo FlowLayoutPanel @{ Dock = 'Top'; AutoSize = $true; WrapContents = $true; Padding = (New-Object Windows.Forms.Padding(6)) } }
    function FilaAbajo { Nuevo FlowLayoutPanel @{ Dock = 'Bottom'; AutoSize = $true; WrapContents = $true; Padding = (New-Object Windows.Forms.Padding(6)) } }
    function Etiqueta($t, $neg = $false, $tenue = $false) { $e = Nuevo Label @{ Text = $t; AutoSize = $true; Margin = (New-Object Windows.Forms.Padding(4, 9, 4, 4)); Font = $(if ($neg) { $Negrita } else { $Fuente }) }; if ($tenue) { $e.Tag = 'tenue' }; return $e }
    # El texto va dentro de un marco con margen, para que no toque los bordes
    # (el parámetro no puede llamarse $mono: PowerShell no distingue mayúsculas y taparía $Mono)
    function Texto([string[]]$Lineas, $ConMono = $true) {
        $c = Nuevo TextBox @{ Multiline = $true; ReadOnly = $true; Dock = 'Fill'; ScrollBars = 'Vertical'; WordWrap = $true; Font = $(if ($ConMono) { $Mono } else { $Fuente }); Text = ($Lineas -join "`r`n") }
        $m = Nuevo Panel @{ Dock = 'Fill'; Padding = (New-Object Windows.Forms.Padding((Px 12), (Px 10), (Px 4), (Px 6))); BackColor = (Get-ColorTema 'Caja') }
        $m.Controls.Add($c); $m | Add-Member -Force NoteProperty Caja $c; return $m
    }
    function Aviso($t) { [void][Windows.Forms.MessageBox]::Show($t, (Get-NombreApp)) }

    $f = Nuevo Form @{ Text = "Game Mode Settings ($((Get-InfoVersion).Version))"; StartPosition = 'CenterScreen'; Font = $Fuente }
    $f.AutoScaleMode = 'None'; $f.BackColor = Get-ColorTema 'Fondo'; $f.ForeColor = Get-ColorTema 'Texto'
    $f.ClientSize = New-Object Drawing.Size((Px 1140), (Px 740)); $f.MinimumSize = New-Object Drawing.Size((Px 900), (Px 580))
    try { $f.Icon = [Drawing.Icon]::ExtractAssociatedIcon("$env:SystemRoot\System32\perfmon.exe") } catch { }

    # Cabecera (como la de Game Mode Boost)
    $cab = Nuevo Panel @{ Dock = 'Top'; Height = (Px 74); BackColor = (Get-ColorTema 'Panel') }
    $acento = Nuevo Panel @{ Dock = 'Left'; Width = (Px 6); BackColor = (Get-ColorTema 'Acento') }
    $tit = Nuevo Label @{ Text = 'GAME MODE SETTINGS'; AutoSize = $true; ForeColor = (Get-ColorTema 'Fuerte'); Font = (New-Object Drawing.Font('Segoe UI Semibold', 17)); Location = (New-Object Drawing.Point((Px 20), (Px 8))) }
    $sub = Nuevo Label @{ Text = ("Versión {0}   ·   {1}" -f (Get-InfoVersion).Version, (Get-ResumenEquipo $perfil)); AutoSize = $true; ForeColor = (Get-ColorTema 'Cian'); Font = $Fuente; Location = (New-Object Drawing.Point((Px 22), (Px 44))) }
    $cab.Controls.AddRange(@($tit, $sub, $acento))

    # Menú de secciones a la izquierda y la sección elegida a la derecha
    $menu = Nuevo Panel @{ Dock = 'Left'; Width = (Px 240); BackColor = (Get-ColorTema 'Panel'); Padding = (New-Object Windows.Forms.Padding(0, (Px 12), 0, 0)) }
    $linea = Nuevo Panel @{ Dock = 'Left'; Width = 1; BackColor = (Get-ColorTema 'Borde') }
    $cuerpo = Nuevo Panel @{ Dock = 'Fill'; BackColor = (Get-ColorTema 'Fondo'); Padding = (New-Object Windows.Forms.Padding((Px 14), (Px 12), (Px 14), (Px 10))) }
    $f.Controls.Add($cuerpo); $f.Controls.Add($linea); $f.Controls.Add($menu); $f.Controls.Add($cab)
    $Script:Secciones = New-Object System.Collections.ArrayList
    $Script:AlAbrirSeccion = @{}
    $elegir = {
        param([int]$i)
        for ($k = 0; $k -lt $Script:Secciones.Count; $k++) {
            $x = $Script:Secciones[$k]; $sel = ($k -eq $i)
            $x.Pagina.Visible = $sel
            $x.Boton.BackColor = $(if ($sel) { Get-ColorTema 'Control' } else { Get-ColorTema 'Panel' })
            $x.Boton.ForeColor = $(if ($sel) { Get-ColorTema 'Acento' } else { Get-ColorTema 'Texto' })
            $x.Marca.Visible = $sel
        }
        $Script:Secciones[$i].Pagina.BringToFront()
        $al = $Script:AlAbrirSeccion[$i]
        if ($al) { $Script:AlAbrirSeccion.Remove($i); $f.Cursor = [Windows.Forms.Cursors]::WaitCursor; try { & $al } finally { $f.Cursor = [Windows.Forms.Cursors]::Default } }
    }
    function Pestana($t) {
        $i = $Script:Secciones.Count
        $p = Nuevo Panel @{ Dock = 'Fill'; Visible = $false; BackColor = (Get-ColorTema 'Fondo') }
        $cuerpo.Controls.Add($p)
        $b = Nuevo Button @{ Text = ('   ' + ($t -replace '^\d+\.\s*', '')); Dock = 'Top'; Height = (Px 46); TextAlign = 'MiddleLeft'; Font = $Fuente; Tag = $i }
        Set-EstiloBoton $b; $b.FlatAppearance.BorderSize = 0; $b.BackColor = Get-ColorTema 'Panel'
        $m = Nuevo Panel @{ Dock = 'Left'; Width = (Px 4); BackColor = (Get-ColorTema 'Acento'); Visible = $false }
        $b.Controls.Add($m)
        $b.Add_Click({ param($o) & $elegir ([int]$o.Tag) })
        $menu.Controls.Add($b); $b.BringToFront()   # Dock Top: el último agregado queda abajo
        [void]$Script:Secciones.Add([pscustomobject]@{ Pagina = $p; Boton = $b; Marca = $m })
        return $p
    }
    # El cuadro de texto (Fill) se coloca al final para que ocupe el espacio que dejan las filas
    function Armar($Pagina, $Caja, [object[]]$Filas) { $Pagina.Controls.Add($Caja); foreach ($x in $Filas) { $Pagina.Controls.Add($x) }; $Caja.BringToFront() }

    # ============ 1. EQUIPO ============
    $t1 = Pestana '1. Equipo y pantallas'
    $txtEq = Texto (Texto-Equipo $perfil $config)
    $f1 = Fila
    $f1.Controls.Add((Etiqueta 'Lo que Game Mode Boost encontró en este equipo. Solo lee: no cambia nada.' $true))
    $f1b = FilaAbajo
    $f1b.Controls.Add((Boton 'Página oficial de MSI Afterburner' { if ((Preguntar '¿Abrir la página oficial de MSI Afterburner en el navegador?') -eq 'Si') { Abrir-ComoUsuario -Ruta $Script:PaginaAfterburner } }))
    $f1b.Controls.Add((Boton 'Volver a analizar' { $Script:perfil = Get-PerfilEquipo; $txtEq.Caja.Text = ((Texto-Equipo $Script:perfil $Script:Config) -join "`r`n") }))
    Armar $t1 $txtEq @($f1, $f1b)

    # ============ 2. PLAN Y OPCIONES ============
    $t2 = Pestana '2. Plan y opciones'
    $f2 = Fila
    $f2.Controls.Add((Etiqueta 'Nivel:' $true))
    $combo = Nuevo ComboBox @{ DropDownStyle = 'DropDownList'; Width = (Px 560); Margin = (New-Object Windows.Forms.Padding(4, 6, 4, 4)) }
    $rec = Get-NivelRecomendado $perfil
    [void]$combo.Items.Add("Recomendado para este equipo (nivel $rec)")
    foreach ($n in 1..4) { [void]$combo.Items.Add("Nivel ${n}: $($Script:NombresNivel[$n])") }
    $combo.SelectedIndex = [int]$config.Nivel
    $f2.Controls.Add($combo)
    $f2.Controls.Add((Boton 'Usar este nivel' -primario $true -accion { $Script:Config.Nivel = $combo.SelectedIndex; Guardar-Config $Script:Config; Aviso 'Listo. Se usará la próxima vez que actives Game Mode Boost.' }))
    $f2c = Fila
    $f2c.Controls.Add((Etiqueta 'Con pantalla externa:' $true))
    $comboPant = Nuevo ComboBox @{ DropDownStyle = 'DropDownList'; Width = (Px 520); Margin = (New-Object Windows.Forms.Padding(4, 6, 4, 4)) }
    $opcPant = @('auto', 'siempre', 'nunca')
    [void]$comboPant.Items.Add('Imagen solo en la externa si la laptop está duplicada (recomendado)')
    [void]$comboPant.Items.Add('Imagen solo en la externa también si está extendida')
    [void]$comboPant.Items.Add('No cambiar qué pantallas se usan (solo subir la frecuencia)')
    $comboPant.SelectedIndex = [math]::Max(0, [array]::IndexOf($opcPant, [string]$config.PantallaExterna))
    $f2c.Controls.Add($comboPant)
    $chkClaude = Nuevo CheckBox @{ Text = 'Cerrar Claude mientras juego'; AutoSize = $true; Checked = ($config.CerrarClaude -ne $false); Margin = (New-Object Windows.Forms.Padding(12, 9, 4, 4)) }
    $chkVent = Nuevo CheckBox @{ Text = 'Controlar ventiladores (laptops Acer)'; AutoSize = $true; Checked = ($config.Ventiladores -ne $false); Margin = (New-Object Windows.Forms.Padding(12, 9, 4, 4)) }
    $chkEpic = Nuevo CheckBox @{ Text = 'RivaTuner fuera de los juegos de Epic (sin monitor ni tope de FPS en ellos)'; AutoSize = $true; Checked = ($config.RTSSFueraEpic -eq $true); Margin = (New-Object Windows.Forms.Padding(12, 9, 4, 4)) }
    $f2c.Controls.Add($chkClaude); $f2c.Controls.Add($chkVent); $f2c.Controls.Add($chkEpic)
    # Tecla para ver u ocultar el monitor: cada juego usa teclas distintas (Phantom Blade Zero usa *),
    # así que la elige el usuario. Se escribe en Afterburner al activar y se devuelve al restaurar.
    $f2d = Fila
    $f2d.Controls.Add((Etiqueta 'Tecla del monitor en juego:' $true))
    $comboTecla = Nuevo ComboBox @{ DropDownStyle = 'DropDownList'; Width = (Px 420); Margin = (New-Object Windows.Forms.Padding(4, 6, 4, 4)) }
    $teclaAB = $null; try { $teclaAB = Get-TeclaMonitor $perfil '' } catch { }
    $opcTecla = @('') + @($Script:TeclasMonitor | ForEach-Object { Get-NombreTecla $_ })
    [void]$comboTecla.Items.Add("La que tenga MSI Afterburner$(if ($teclaAB) { " (ahora: $($teclaAB.Nombre))" })")
    foreach ($x in $opcTecla[1..($opcTecla.Count - 1)]) { [void]$comboTecla.Items.Add($x) }
    $comboTecla.SelectedIndex = [math]::Max(0, [array]::IndexOf($opcTecla, [string](Get-NombreTecla (Get-VkDeTecla ([string]$config.TeclaMonitor)))))
    $f2d.Controls.Add($comboTecla)
    $f2d.Controls.Add((Etiqueta 'Si el juego usa esa tecla, elige otra.' $false))
    $txtPl = Texto (Texto-Plan $perfil ([int]$config.Nivel) $calib) $false
    $refrescarPlan = {
        $Script:Config.PantallaExterna = $opcPant[$comboPant.SelectedIndex]
        $Script:Config.CerrarClaude = $chkClaude.Checked; $Script:Config.Ventiladores = $chkVent.Checked
        $Script:Config.RTSSFueraEpic = $chkEpic.Checked
        $Script:Config.TeclaMonitor = $opcTecla[$comboTecla.SelectedIndex]
        $txtPl.Caja.Text = ((Texto-Plan $perfil $combo.SelectedIndex $calib) -join "`r`n")
    }
    $combo.Add_SelectedIndexChanged($refrescarPlan)
    $comboPant.Add_SelectedIndexChanged({ & $refrescarPlan; Guardar-Config $Script:Config })
    $chkClaude.Add_CheckedChanged({ & $refrescarPlan; Guardar-Config $Script:Config })
    $chkVent.Add_CheckedChanged({ & $refrescarPlan; Guardar-Config $Script:Config })
    $chkEpic.Add_CheckedChanged({ & $refrescarPlan; Guardar-Config $Script:Config })
    $comboTecla.Add_SelectedIndexChanged({ & $refrescarPlan; Guardar-Config $Script:Config })
    Armar $t2 $txtPl @($f2d, $f2c, $f2)

    # ============ 3. JUEGOS ============
    $t3 = Pestana '3. Juegos'
    $rutaFn = Get-RutaFortnite
    $Script:cambiosFn = @()
    $lineasJu = New-Object System.Collections.ArrayList
    [void]$lineasJu.Add('Gráficos de Fortnite (lo de abajo es solo para Fortnite; la pantalla de los demás juegos se elige arriba).')
    [void]$lineasJu.Add('Fortnite guarda sus ajustes gráficos en un archivo, así que puedo sugerirte cambios para este equipo.')
    [void]$lineasJu.Add('Antes de cambiar nada hago una copia, y solo aplico si tú lo confirmas. Otros juegos: cambia los gráficos dentro del juego.')
    [void]$lineasJu.Add('')
    if ($rutaFn -and (Test-Path $rutaFn)) {
        $Script:cambiosFn = @(Sugerir-Fortnite $perfil ([int](New-PlanOptimizacion -Perfil $perfil -Nivel ([int]$config.Nivel) -Config $config).Nivel) (Leer-Ini $rutaFn))
        if ($Script:cambiosFn.Count -eq 0) { [void]$lineasJu.Add('Tus ajustes de Fortnite ya están bien para este equipo.') }
        else { [void]$lineasJu.Add('Sugerencias para Fortnite:'); foreach ($c in $Script:cambiosFn) { [void]$lineasJu.Add("  - $($c.Texto)") } }
    } else { [void]$lineasJu.Add('No encontré los ajustes de Fortnite en este equipo (ábrelo al menos una vez).') }
    $txtJu = Texto @($lineasJu) $false
    $f3 = FilaAbajo
    $bAplicarFn = Boton 'Aplicar sugerencias (con copia)' -primario $true -accion {
        $txt = "Voy a cambiar en Fortnite:`n" + (($Script:cambiosFn | ForEach-Object { '- ' + $_.Texto }) -join "`n") + "`n`nAntes hago una copia de tus ajustes. ¿Aplicar?"
        if ((Preguntar $txt "$(Get-NombreApp) - Fortnite") -eq 'Si') {
            try { $r = Aplicar-AjustesJuego $rutaFn $Script:cambiosFn; Aviso "Listo. Copia guardada: $([IO.Path]::GetFileName($r))"; $bAplicarFn.Enabled = $false }
            catch { Aviso $_.Exception.Message }
        }
    }
    $bAplicarFn.Enabled = ($Script:cambiosFn.Count -gt 0)
    $f3.Controls.Add($bAplicarFn)
    $f3.Controls.Add((Boton 'Volver a mis ajustes anteriores' {
        $r = Ultimo-RespaldoFortnite
        if (-not $r) { Aviso 'No hay copias guardadas de Fortnite.'; return }
        if ((Preguntar "¿Volver a los ajustes de Fortnite guardados el $($r.LastWriteTime)?" "$(Get-NombreApp) - Fortnite") -eq 'Si') { Copy-Item $r.FullName $rutaFn -Force; Aviso 'Listo.' }
    }))
    # Pantalla de juegos de Unreal según Boost (0.1.11): sin Boost en ventana sin bordes,
    # con Boost en pantalla completa a la resolución elegida. Recovery devuelve la de antes.
    # 0.1.13: busca juegos de Epic y Steam cada vez que se abre y con el botón Buscar juegos,
    # así un juego instalado después aparece solo; los que aún no guardaron ajustes se muestran igual.
    $Script:juegosUE = @()
    $f3b = Fila
    $f3b.Controls.Add((Etiqueta 'Pantalla del juego:' $true))
    $comboJu = Nuevo ComboBox @{ DropDownStyle = 'DropDownList'; Width = (Px 460); Margin = (New-Object Windows.Forms.Padding(4, 6, 4, 4)) }
    # 0.1.18: las resoluciones salen de la pantalla donde se juega (sus modos reales),
    # de la gráfica y de lo que el propio juego midió; se marca la recomendada y por qué.
    $Script:opcRes = @()
    $comboRes = Nuevo ComboBox @{ DropDownStyle = 'DropDownList'; Width = (Px 300); Margin = (New-Object Windows.Forms.Padding(4, 6, 4, 4)) }
    $lblRes = Etiqueta '' $false $true
    $lblRes.MaximumSize = New-Object Drawing.Size((Px 780), 0)
    $Script:ModosJuego = $null
    $llenarRes = {
        $comboRes.Items.Clear(); $Script:opcRes = @(); $lblRes.Text = ''
        if (-not $Script:juegosUE.Count -or $comboJu.SelectedIndex -lt 0) { $comboRes.Enabled = $false; return }
        $j = $Script:juegosUE[$comboJu.SelectedIndex]
        if ($null -eq $Script:ModosJuego) { $Script:ModosJuego = @(Get-ModosPantalla (Get-PantallaDeJuego $perfil)) }
        $medida = ''; if ($j.Unreal -and $j.Archivo) { $medida = Get-ResolucionMedidaJuego $j.Archivo }
        $o = Get-OpcionesResolucion $perfil $Script:ModosJuego ([pscustomobject]@{ Recomendada = $medida })
        $Script:opcRes = @($o.Opciones)
        foreach ($x in $Script:opcRes) { [void]$comboRes.Items.Add($x.Etiqueta) }
        $guardada = @(Como-Arreglo $Script:Config.PantallaJuegos | Where-Object { $_ -and $_.Archivo -and $_.Archivo -eq $j.Archivo })
        $i = -1
        if ($guardada.Count) { for ($k = 0; $k -lt $Script:opcRes.Count; $k++) { if ($Script:opcRes[$k].X -eq [int]$guardada[0].X -and $Script:opcRes[$k].Y -eq [int]$guardada[0].Y) { $i = $k } } }
        if ($i -lt 0) { $i = [array]::IndexOf($Script:opcRes, $o.Recomendada) }
        if ($comboRes.Items.Count) { $comboRes.SelectedIndex = [math]::Max(0, $i) }
        $comboRes.Enabled = [bool]($j.Unreal -and $comboRes.Items.Count)
        $lblRes.Text = $(if (-not $j.Unreal) { 'Este juego no usa Unreal Engine: su resolución se elige dentro del juego.' }
                         elseif ($guardada.Count) { "Elegida antes: $($guardada[0].X)x$($guardada[0].Y). $($o.Razon)" } else { $o.Razon })
    }
    $comboJu.Add_SelectedIndexChanged({ & $llenarRes })
    $listarPant = {
        $l = @(Como-Arreglo $Script:Config.PantallaJuegos | Where-Object { $_ })
        if ($l.Count) { 'Con Boost en pantalla completa: ' + (($l | ForEach-Object { '{0} ({1}x{2})' -f $_.Nombre, $_.X, $_.Y }) -join ', ') } else { 'Pantalla según Boost: todavía no elegiste ningún juego.' }
    }
    $lblPant = Etiqueta (& $listarPant) $false
    # 0.1.15: todos los juegos instalados (Epic, Steam, EA, Ubisoft, GOG, Xbox...) con su nombre
    # completo; solo a los de Unreal se les puede elegir la pantalla según Boost.
    $lblMods = Etiqueta '' $false
    $llenarJuegos = {
        $Script:juegosUE = @(); try { $Script:juegosUE = @(Get-JuegosInstalados) } catch { }
        $Script:modsEncontrados = @(); try { $Script:modsEncontrados = @(Get-LanzadoresMods @(Get-AccesosDirectos)) } catch { }
        $comboJu.Items.Clear()
        $ancho = $comboJu.Width
        foreach ($j in $Script:juegosUE) {
            $t = Get-TextoJuego $j
            [void]$comboJu.Items.Add($t)
            try { $w = [Windows.Forms.TextRenderer]::MeasureText($t, $comboJu.Font).Width + (Px 30); if ($w -gt $ancho) { $ancho = $w } } catch { }
        }
        $comboJu.DropDownWidth = [Math]::Min($ancho, (Px 900))
        if ($comboJu.Items.Count) { $comboJu.Enabled = $true; $comboJu.SelectedIndex = 0 }   # el cambio llena las resoluciones
        else { [void]$comboJu.Items.Add('(no encontré juegos instalados)'); $comboJu.SelectedIndex = 0; $comboJu.Enabled = $false }
        $lblMods.Text = $(if ($Script:modsEncontrados.Count) { 'Lanzadores de mods (Game Mode Boost no los cierra): ' + (($Script:modsEncontrados | ForEach-Object { $_.Nombre }) -join ', ') } else { '' })
    }
    $avisoNoUnreal = { param($j) Aviso "$($j.Nombre) no usa Unreal Engine, así que Game Mode Boost no puede cambiar su pantalla: elígela dentro del juego.`n`nIgual lo reconoce como juego y no lo cierra mientras juegas." }
    # Los juegos se buscan al abrir esta sección (recorrer los discos toma unos segundos).
    [void]$comboJu.Items.Add('Buscando juegos...'); $comboJu.SelectedIndex = 0; $comboJu.Enabled = $false; $comboRes.Enabled = $false
    $Script:AlAbrirSeccion[2] = $llenarJuegos
    $f3b.Controls.Add($comboJu); $f3b.Controls.Add($comboRes)
    $f3b.Controls.Add((Boton 'Pantalla completa con Boost, sin bordes sin Boost' -primario $true -accion {
        if (-not $Script:juegosUE.Count) { return }
        $j = $Script:juegosUE[$comboJu.SelectedIndex]
        if (-not $j.Unreal) { & $avisoNoUnreal $j; return }
        if (-not $j.Archivo) { Aviso "$($j.Nombre) todavía no guardó sus ajustes de pantalla. Ábrelo una vez, ciérralo y pulsa Buscar juegos."; return }
        if ($comboRes.SelectedIndex -lt 0 -or -not $Script:opcRes.Count) { return }
        $sel = $Script:opcRes[$comboRes.SelectedIndex]
        $res = @($sel.X, $sel.Y)
        $txt = "$($j.Nombre):`n- Sin Game Mode Boost: ventana sin bordes (se ve completo con cualquier pantalla).`n- Con Game Mode Boost: pantalla completa a $($sel.Texto); Game Mode Recovery lo devuelve a sin bordes.`n`nAntes hago una copia de sus ajustes. El juego debe estar cerrado. ¿Aplicar?"
        if ((Preguntar $txt "$(Get-NombreApp) - $($j.Nombre)") -ne 'Si') { return }
        try {
            $r = Poner-SinBordes $j.Archivo $j.Proceso $j.Nombre
            $otros = @(Como-Arreglo $Script:Config.PantallaJuegos | Where-Object { $_ -and $_.Archivo -ne $j.Archivo })
            $Script:Config.PantallaJuegos = @($otros) + @([pscustomobject]@{ Nombre = $j.Nombre; Proceso = $j.Proceso; Archivo = $j.Archivo; X = [int]$res[0]; Y = [int]$res[1] })
            Guardar-Config $Script:Config
            $lblPant.Text = (& $listarPant); & $llenarRes
            Aviso "Listo. Copia guardada: $([IO.Path]::GetFileName($r))"
        } catch { Aviso $_.Exception.Message }
    }))
    $f3b.Controls.Add((Boton 'Quitar este juego' {
        if (-not $Script:juegosUE.Count) { return }
        $j = $Script:juegosUE[$comboJu.SelectedIndex]
        if (-not $j.Unreal) { & $avisoNoUnreal $j; return }
        if (-not $j.Archivo) { return }
        $Script:Config.PantallaJuegos = @(Como-Arreglo $Script:Config.PantallaJuegos | Where-Object { $_ -and $_.Archivo -ne $j.Archivo })
        Guardar-Config $Script:Config
        $lblPant.Text = (& $listarPant)
        Aviso "Listo. Game Mode Boost ya no cambia la pantalla de $($j.Nombre). Su ajuste actual queda como está; cámbialo dentro del juego si quieres."
    }))
    $f3b.Controls.Add((Boton 'Buscar juegos' {
        & $llenarJuegos
        $ue = @($Script:juegosUE | Where-Object { $_.Unreal })
        $sinAjustes = @($ue | Where-Object { -not $_.Archivo } | ForEach-Object { $_.Nombre })
        $msj = "Encontré $($Script:juegosUE.Count) juego(s) instalado(s). A $($ue.Count) (los de Unreal Engine) les puedo elegir la pantalla según Boost; a los demás se les cambia dentro del juego."
        if ($sinAjustes.Count) { $msj += "`n`nAún sin ajustes guardados (ábrelos una vez): " + ($sinAjustes -join ', ') }
        if ($Script:modsEncontrados.Count) { $msj += "`n`nLanzadores de mods que Game Mode Boost no cierra: " + (($Script:modsEncontrados | ForEach-Object { $_.Nombre }) -join ', ') }
        Aviso $msj
    }))
    $f3b.Controls.Add($lblRes)
    $f3b.Controls.Add($lblPant)
    $f3b.Controls.Add($lblMods)
    Armar $t3 $txtJu @($f3, $f3b)

    # ============ 4. REGISTRO ============
    $t4 = Pestana '4. Registro y autoajuste'
    $txtRe = Texto (Texto-Registro $calib)
    $f4 = Fila
    $chk = Nuevo CheckBox @{ Text = 'Permitir autoajuste: después de cada partida de 5 minutos o más, subir o bajar un poco el límite de la gráfica según su temperatura'; AutoSize = $true; Checked = [bool]$config.AutoajustePermitido; Margin = (New-Object Windows.Forms.Padding(4, 8, 4, 4)) }
    $chk.Add_CheckedChanged({ $Script:Config.AutoajustePermitido = $chk.Checked; Guardar-Config $Script:Config })
    $f4.Controls.Add($chk)
    $f4b = FilaAbajo
    $f4b.Controls.Add((Boton 'Enviar registro para reportar un error' {
        $zip = Crear-PaqueteRegistro $perfil
        $pag = Get-PaginaReporte
        $msg = "Preparé el archivo $([IO.Path]::GetFileName($zip)) en tu escritorio. No lleva tu nombre de usuario ni el nombre de tu PC."
        if ($pag) { $msg += "`n`nAhora se abrirá la página para reportar el error en GitHub: describe qué pasó y arrastra ese archivo al cuadro de texto." }
        Aviso $msg
        Start-Process explorer.exe "/select,`"$zip`""
        if ($pag) { Abrir-ComoUsuario -Ruta $pag }
    }))
    $f4b.Controls.Add((Boton 'Abrir carpeta de registros' { Start-Process explorer.exe (Get-RutaDatos 'registros') }))
    Armar $t4 $txtRe @($f4, $f4b)

    # ============ 5. ACERCA DE ============
    $t5 = Pestana '5. Acerca de'
    $info = Get-InfoVersion
    $txtAc = Texto @("$($info.Nombre) $($info.Version)", '', 'Deja la PC lista para jugar con un clic y la devuelve a como estaba con Game Mode Recovery.', 'Funciona en cualquier PC con Windows 10 u 11: analiza el equipo y sus pantallas y adapta los ajustes.', 'Usa Windows PowerShell, que viene incluido en Windows 10 y 11 (no hay que instalar nada).', '', (Texto-Permiso (Get-EstadoPermiso)), '', 'Para quitar Game Mode Boost de esta PC usa "Desinstalar Game Mode Boost": primero deja todo como estaba y luego borra sus tareas, accesos, datos y archivos. Te pregunta antes, y no toca MSI Afterburner, RivaTuner ni tus juegos salvo que lo elijas.', '', $(if ($info.Repositorio) { "Página del proyecto: https://github.com/$($info.Repositorio)" } else { 'Versión de prueba (aún sin publicar).' })) $false
    $f5 = FilaAbajo
    $f5.Controls.Add((Boton 'Buscar versión nueva' {
        $n = Buscar-VersionNueva -Forzar
        if ($n) { if ((Preguntar "Hay una versión nueva: $($n.Version). ¿Abrir la página de descargas?") -eq 'Si') { Abrir-ComoUsuario -Ruta $n.Pagina } }
        else { Aviso 'Tienes la versión más reciente (o no pude consultar GitHub).' }
    }))
    $f5.Controls.Add((Boton 'Accesos en el escritorio' {
        $n = Crear-Accesos
        Aviso ("Listo: creé en el escritorio {0}. Abren Game Mode Boost sin la ventana negra." -f ($n -join ', '))
    }))
    $f5.Controls.Add((Boton 'Quitar el permiso guardado' {
        if ((Get-EstadoPermiso) -eq 'No') { Aviso 'No hay ningún permiso guardado.'; return }
        if ((Preguntar 'Esto quita las tareas de Game Mode Boost del Programador de tareas y su copia en Archivos de programa. Windows pedirá permiso para hacerlo. ¿Seguir?') -ne 'Si') { return }
        if (Es-Administrador) { [void](Quitar-Permiso); Aviso 'Listo: permiso quitado.' }
        else { [void](Reabrir-ComoAdministrador $Script:RutaAjustes @('-QuitarPermiso')) }
    }))
    $f5.Controls.Add((Boton 'Desinstalar Game Mode Boost' {
        # Se abre aparte (pregunta allí) y esta ventana se cierra: sus archivos deben quedar libres.
        $s = Join-Path (Split-Path $Script:RutaAjustes -Parent) 'Desinstalar.ps1'
        try {
            $cmd = Get-ComandoOculto "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$s`" -Esperar $PID" (Get-LanzadorOculto)
            Start-Process -FilePath $cmd.Programa -ArgumentList $cmd.Argumentos -WindowStyle Hidden -ErrorAction Stop
            $f.Close()
        } catch { Aviso "No pude abrir el desinstalador: $($_.Exception.Message)" }
    }))
    Armar $t5 $txtAc @($f5)

    Aplicar-Tema $cuerpo
    & $elegir 0
    # La ventanita de carga se cierra ANTES de ShowDialog: si sigue abierta, Windows la toma
    # como dueña de esta ventana y al cerrarla se cierra también esta (fallo de la 0.1.18).
    Cerrar-Cargando $Script:Cargando; $Script:Cargando = $null
    $f.Add_Shown({ $f.Activate() })
    [void]$f.ShowDialog()
    Cerrar-Cargando $Script:Cargando
}

Mostrar-VentanaAjustes
