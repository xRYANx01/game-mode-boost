# ==========================================================================
#  MODO JUEGO (versión B) - Interfaz.ps1
#  Ventana de progreso con el estilo de la versión A: fondo oscuro, una línea
#  por paso ([OK] verde, [!] amarillo, [X] rojo), recomendaciones en cian y
#  cuenta atrás. Los pasos aparecen en vivo mientras se aplican.
#  Sin ventanas (pruebas o -SinVentana) escribe las mismas líneas en texto.
#  Los textos se arman en funciones aparte (puras) para poder probarlos.
# ==========================================================================

$Script:RaizInterfaz = $PSScriptRoot

function Cargar-Formularios {
    if (-not (Es-Windows)) { return $false }
    if ($Script:FormulariosListos) { return $true }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop
        if (-not ('ModoJuegoB.Dpi' -as [type])) { [void](Cargar-Nativo) }
        if (-not ('ModoJuegoB.Dpi' -as [type])) { Add-Type -Namespace ModoJuegoB -Name Dpi -MemberDefinition $Script:CodigoDpi }
        [void][ModoJuegoB.Dpi]::SetProcessDPIAware()
        [Windows.Forms.Application]::EnableVisualStyles()
        $g = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $Script:Esc = $g.DpiX / 96; $g.Dispose()
        $Script:FormulariosListos = $true
        return $true
    } catch { return $false }
}
function Px([double]$v) { $e = if ($Script:Esc) { $Script:Esc } else { 1 }; return [int]($v * $e) }

function Get-FuenteMono([double]$Tam) {
    # La lista de fuentes se lee una sola vez (leerla toma su tiempo)
    if (-not $Script:NombreMono) {
        $hay = @((New-Object Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name })
        $Script:NombreMono = if ($hay -contains 'Cascadia Mono') { 'Cascadia Mono' } else { 'Consolas' }
    }
    $n = $Script:NombreMono
    return (New-Object Drawing.Font($n, $Tam))
}

$Script:Colores = @{
    ok = @(22, 198, 12); aviso = @(249, 241, 165); error = @(231, 72, 86); info = @(190, 190, 190)
    seccion = @(97, 214, 214); titulo = @(242, 242, 242); vacio = @(190, 190, 190)
}
function Get-Color([string]$Tipo) { $c = $Script:Colores[$Tipo]; if (-not $c) { $c = $Script:Colores.info }; return [Drawing.Color]::FromArgb($c[0], $c[1], $c[2]) }

# ---------- Tema oscuro (0.1.18): el mismo para Boost, Recovery y Settings ----------
$Script:Tema = @{
    Fondo = @(18, 18, 20); Panel = @(24, 24, 28); Caja = @(12, 12, 12); Control = @(40, 40, 46); Borde = @(70, 70, 78)
    Encima = @(55, 55, 62); Texto = @(214, 214, 214); Tenue = @(150, 150, 158); Fuerte = @(242, 242, 242)
    Acento = @(22, 198, 12); AcentoOscuro = @(16, 124, 16); Cian = @(97, 214, 214)
}
function Get-ColorTema([string]$Nombre) { $c = $Script:Tema[$Nombre]; if (-not $c) { $c = $Script:Tema.Texto }; return [Drawing.Color]::FromArgb($c[0], $c[1], $c[2]) }

# Botón plano oscuro. Con -Primario queda en verde (la acción principal de la fila).
function Set-EstiloBoton($B, [switch]$Primario) {
    $B.FlatStyle = 'Flat'; $B.UseVisualStyleBackColor = $false
    $B.FlatAppearance.BorderColor = $(if ($Primario) { Get-ColorTema 'Acento' } else { Get-ColorTema 'Borde' })
    $B.FlatAppearance.MouseOverBackColor = $(if ($Primario) { Get-ColorTema 'Acento' } else { Get-ColorTema 'Encima' })
    $B.BackColor = $(if ($Primario) { Get-ColorTema 'AcentoOscuro' } else { Get-ColorTema 'Control' })
    $B.ForeColor = Get-ColorTema 'Fuerte'
    $B.Cursor = [Windows.Forms.Cursors]::Hand
}

# Pinta un control y todo lo que tiene dentro con el tema oscuro.
# Los botones marcados con Tag 'primario' quedan en verde; los textos con Tag 'tenue', en gris.
function Aplicar-Tema($C) {
    if (-not $C) { return }
    try {
        if ($C -is [Windows.Forms.Button]) { Set-EstiloBoton $C -Primario:([string]$C.Tag -eq 'primario') }
        elseif ($C -is [Windows.Forms.TextBoxBase]) { $C.BackColor = Get-ColorTema 'Caja'; $C.ForeColor = Get-ColorTema 'Texto'; $C.BorderStyle = 'None' }
        elseif ($C -is [Windows.Forms.ComboBox]) { $C.FlatStyle = 'Flat'; $C.BackColor = Get-ColorTema 'Control'; $C.ForeColor = Get-ColorTema 'Fuerte' }
        elseif ($C -is [Windows.Forms.CheckBox]) { $C.ForeColor = Get-ColorTema 'Texto'; $C.FlatStyle = 'Flat'; $C.FlatAppearance.BorderColor = Get-ColorTema 'Borde'; $C.FlatAppearance.CheckedBackColor = Get-ColorTema 'AcentoOscuro' }
        elseif ($C -is [Windows.Forms.Label]) { $C.ForeColor = $(if ([string]$C.Tag -eq 'tenue') { Get-ColorTema 'Tenue' } elseif ($C.Font -and $C.Font.Bold) { Get-ColorTema 'Fuerte' } else { Get-ColorTema 'Texto' }) }
    } catch { }
    foreach ($h in @($C.Controls)) { Aplicar-Tema $h }
}

# Ventanita "Analizando tu equipo..." mientras se lee el equipo (antes no se veía nada).
function New-Cargando([string]$Titulo, [string]$Texto) {
    if (-not (Cargar-Formularios)) { return $null }
    try {
        $f = New-Object Windows.Forms.Form
        $f.FormBorderStyle = 'None'; $f.StartPosition = 'CenterScreen'; $f.ShowInTaskbar = $true; $f.TopMost = $true; $f.AutoScaleMode = 'None'
        $f.Text = $Titulo; $f.ClientSize = New-Object Drawing.Size((Px 440), (Px 120)); $f.BackColor = Get-ColorTema 'Panel'
        try { $f.Icon = [Drawing.Icon]::ExtractAssociatedIcon("$env:SystemRoot\System32\joy.cpl") } catch { }
        $barra = New-Object Windows.Forms.Panel; $barra.Dock = 'Left'; $barra.Width = (Px 6); $barra.BackColor = Get-ColorTema 'Acento'
        $t1 = New-Object Windows.Forms.Label; $t1.Text = $Titulo.ToUpper(); $t1.AutoSize = $true; $t1.ForeColor = Get-ColorTema 'Fuerte'
        $t1.Font = New-Object Drawing.Font('Segoe UI Semibold', 15); $t1.Location = New-Object Drawing.Point((Px 22), (Px 18))
        $t2 = New-Object Windows.Forms.Label; $t2.Text = $Texto; $t2.AutoSize = $true; $t2.ForeColor = Get-ColorTema 'Cian'
        $t2.Font = New-Object Drawing.Font('Segoe UI', 10); $t2.Location = New-Object Drawing.Point((Px 24), (Px 58))
        # Barra que se mueve sola (no hay porcentaje real que mostrar)
        $pista = New-Object Windows.Forms.Panel; $pista.BackColor = Get-ColorTema 'Control'
        $pista.Location = New-Object Drawing.Point((Px 24), (Px 92)); $pista.Size = New-Object Drawing.Size((Px 392), (Px 4))
        $tramo = New-Object Windows.Forms.Panel; $tramo.BackColor = Get-ColorTema 'Acento'; $tramo.Size = New-Object Drawing.Size((Px 90), (Px 4)); $pista.Controls.Add($tramo)
        # Ancho según lo que mide el título, para que no se corte con pantallas de mucha escala
        try {
            $ancho = [Windows.Forms.TextRenderer]::MeasureText($t1.Text, $t1.Font).Width + (Px 50)
            if ($ancho -gt $f.ClientSize.Width) { $f.ClientSize = New-Object Drawing.Size($ancho, $f.ClientSize.Height); $pista.Width = $ancho - (Px 48) }
        } catch { }
        $f.Controls.AddRange(@($t1, $t2, $pista, $barra))
        $c = [pscustomobject]@{ Form = $f; Texto = $t2; Tramo = $tramo; Pista = $pista; Paso = 0 }
        $f.Show(); [Windows.Forms.Application]::DoEvents()
        return $c
    } catch { return $null }
}
function Poner-Cargando($C, [string]$Texto) {
    if (-not $C) { return }
    try {
        if ($Texto) { $C.Texto.Text = $Texto }
        $C.Paso = ($C.Paso + 1) % 40
        $C.Tramo.Left = [int](($C.Pista.Width - $C.Tramo.Width) * $C.Paso / 39)
        [Windows.Forms.Application]::DoEvents()
    } catch { }
}
function Cerrar-Cargando($C) { if (-not $C) { return }; try { $C.Form.Close(); $C.Form.Dispose() } catch { } }

# Texto de una línea tal como se ve (también sin ventana)
function Format-Linea([string]$Texto, [string]$Tipo) {
    switch ($Tipo) {
        'ok'      { return "  [OK] $Texto" }
        'aviso'   { return "  [!]  $Texto" }
        'error'   { return "  [X]  $Texto" }
        'info'    { return "       $Texto" }
        'seccion' { return "  $Texto" }
        'titulo'  { return "  $Texto" }
        default   { return $Texto }
    }
}

# ---------- Ventana ----------
function New-VentanaProgreso([string]$Titulo, [string]$Subtitulo, [switch]$SinVentana) {
    $v = [pscustomobject]@{ Form = $null; Caja = $null; Estado = $null; Boton = $null; Ajustes = $null; Cerrada = $false; Ocupada = $true; Lineas = (New-Object System.Collections.ArrayList); Ultima = '' }
    if ($SinVentana -or -not (Cargar-Formularios)) { return $v }
    $f = New-Object Windows.Forms.Form
    $f.Text = $(if ($Titulo -like 'Game Mode*') { $Titulo } else { "$(Get-NombreApp) - $Titulo" }); $f.StartPosition = 'CenterScreen'; $f.AutoScaleMode = 'None'
    $f.ClientSize = New-Object Drawing.Size((Px 780), (Px 600)); $f.MinimumSize = New-Object Drawing.Size((Px 600), (Px 420))
    $f.BackColor = [Drawing.Color]::FromArgb(12, 12, 12); $f.TopMost = $true
    try { $f.Icon = [Drawing.Icon]::ExtractAssociatedIcon("$env:SystemRoot\System32\joy.cpl") } catch { }

    $cab = New-Object Windows.Forms.Panel; $cab.Dock = 'Top'; $cab.Height = (Px 74); $cab.BackColor = [Drawing.Color]::FromArgb(24, 24, 28)
    $barra = New-Object Windows.Forms.Panel; $barra.Dock = 'Left'; $barra.Width = (Px 6); $barra.BackColor = Get-Color 'ok'
    $t1 = New-Object Windows.Forms.Label; $t1.Text = $Titulo.ToUpper(); $t1.AutoSize = $true; $t1.ForeColor = Get-Color 'titulo'
    $t1.Font = New-Object Drawing.Font('Segoe UI Semibold', 17); $t1.Location = New-Object Drawing.Point((Px 20), (Px 8))
    $t2 = New-Object Windows.Forms.Label; $t2.Text = $Subtitulo; $t2.AutoSize = $true; $t2.ForeColor = Get-Color 'seccion'
    $t2.Font = New-Object Drawing.Font('Segoe UI', 10); $t2.Location = New-Object Drawing.Point((Px 22), (Px 44))
    $cab.Controls.AddRange(@($t1, $t2, $barra))

    $caja = New-Object Windows.Forms.RichTextBox
    $caja.Dock = 'Fill'; $caja.ReadOnly = $true; $caja.BorderStyle = 'None'; $caja.DetectUrls = $false
    $caja.BackColor = [Drawing.Color]::FromArgb(12, 12, 12); $caja.ForeColor = Get-Color 'info'
    $caja.Font = Get-FuenteMono 10.5; $caja.WordWrap = $true; $caja.ScrollBars = 'Vertical'
    $marco = New-Object Windows.Forms.Panel; $marco.Dock = 'Fill'; $marco.Padding = New-Object Windows.Forms.Padding((Px 10), (Px 10), (Px 6), (Px 6))
    $marco.BackColor = $caja.BackColor; $marco.Controls.Add($caja)

    $pie = New-Object Windows.Forms.Panel; $pie.Dock = 'Bottom'; $pie.Height = (Px 52); $pie.BackColor = [Drawing.Color]::FromArgb(24, 24, 28)
    $est = New-Object Windows.Forms.Label; $est.AutoSize = $false; $est.Dock = 'Fill'; $est.TextAlign = 'MiddleLeft'
    $est.Padding = New-Object Windows.Forms.Padding((Px 16), 0, 0, 0); $est.ForeColor = Get-Color 'info'; $est.Font = New-Object Drawing.Font('Segoe UI', 10)
    $est.Text = 'Preparando...'
    $botones = New-Object Windows.Forms.FlowLayoutPanel; $botones.Dock = 'Right'; $botones.AutoSize = $true; $botones.WrapContents = $false
    $botones.Padding = New-Object Windows.Forms.Padding(0, (Px 9), (Px 10), 0)
    $estilo = {
        param($b)
        Set-EstiloBoton $b
        $b.Font = New-Object Drawing.Font('Segoe UI', 10); $b.AutoSize = $true
        $b.Padding = New-Object Windows.Forms.Padding((Px 10), (Px 2), (Px 10), (Px 2)); $b.Margin = New-Object Windows.Forms.Padding((Px 6), 0, 0, 0)
    }
    $aj = New-Object Windows.Forms.Button; $aj.Text = 'Game Mode Settings'; & $estilo $aj; $aj.Enabled = $false
    $btn = New-Object Windows.Forms.Button; $btn.Text = 'Cerrar'; & $estilo $btn; $btn.Enabled = $false
    $botones.Controls.AddRange(@($aj, $btn))
    $pie.Controls.Add($est); $pie.Controls.Add($botones)

    # Barra de progreso fina bajo la cabecera (Poner-Progreso); vacía hasta que hay pasos.
    $pista = New-Object Windows.Forms.Panel; $pista.Dock = 'Top'; $pista.Height = (Px 4); $pista.BackColor = Get-ColorTema 'Control'
    $lleno = New-Object Windows.Forms.Panel; $lleno.Dock = 'Left'; $lleno.Width = 0; $lleno.BackColor = Get-ColorTema 'Acento'; $pista.Controls.Add($lleno)

    $f.Controls.Add($marco); $f.Controls.Add($pie); $f.Controls.Add($pista); $f.Controls.Add($cab)
    $v.Form = $f; $v.Caja = $caja; $v.Estado = $est; $v.Boton = $btn; $v.Ajustes = $aj
    $v | Add-Member -Force NoteProperty Barra $barra
    $v | Add-Member -Force NoteProperty Pista $pista
    $v | Add-Member -Force NoteProperty Lleno $lleno
    # Los manejadores leen la ventana de $Script:Ventana (sin cierres: así ven las funciones del script)
    $Script:Ventana = $v
    $btn.Add_Click({ $Script:Ventana.Form.Close() })
    $aj.Add_Click({
        $s = Join-Path $Script:RaizInterfaz 'AjustesTecnicos.ps1'
        Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$s`"") -WindowStyle Hidden
        $Script:Ventana.Form.Close()
    })
    $f.Add_FormClosing({ param($s, $e) if ($Script:Ventana.Ocupada) { $e.Cancel = $true } else { $Script:Ventana.Cerrada = $true } })
    $f.Show(); $f.Activate()
    [Windows.Forms.Application]::DoEvents()
    $Script:AlEsperar = { [Windows.Forms.Application]::DoEvents() }
    return $v
}

function Agregar-Linea($V, [string]$Texto, [string]$Tipo = 'info') {
    $linea = Format-Linea $Texto $Tipo
    [void]$V.Lineas.Add($linea)
    if (-not $V.Form) { Write-Host $linea; return }
    if ($V.Cerrada) { return }
    Pintar-Linea $V $linea $Tipo
}

# Aparte para que Agregar-Linea no cargue tipos de dibujo cuando no hay ventana
function Pintar-Linea($V, [string]$Linea, [string]$Tipo) {
    try {
        $c = $V.Caja
        $c.SelectionStart = $c.TextLength; $c.SelectionLength = 0
        $c.SelectionColor = Get-Color $Tipo
        $neg = @('seccion', 'titulo') -contains $Tipo
        $c.SelectionFont = New-Object Drawing.Font($c.Font, $(if ($neg) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }))
        $c.SelectionHangingIndent = $(if (@('ok', 'aviso', 'error', 'info') -contains $Tipo) { (Px 56) } else { 0 })
        $c.AppendText($Linea + "`n")
        $c.SelectionStart = $c.TextLength; $c.ScrollToCaret()
        [Windows.Forms.Application]::DoEvents()
    } catch { }
}

# Avance de los pasos: llena la barra fina de la ventana. $Hechos de $Total.
function Poner-Progreso($V, [int]$Hechos, [int]$Total) {
    if (-not $V.Form -or $V.Cerrada -or $Total -le 0) { return }
    try { $V.Lleno.Width = [int]($V.Pista.ClientSize.Width * [math]::Min(1, [math]::Max(0, $Hechos / $Total))); [Windows.Forms.Application]::DoEvents() } catch { }
}

# Texto del estado mientras se aplica: "Paso 3 de 12: Subir la frecuencia..."
function Get-TextoPaso([int]$Numero, [int]$Total, [string]$Texto) {
    if ($Total -gt 0) { return ("Paso {0} de {1}: {2}..." -f $Numero, $Total, $Texto) }
    return "Aplicando: $Texto..."
}

function Poner-Estado($V, [string]$Texto) {
    if (-not $V.Form -or $V.Cerrada) { return }
    try { $V.Estado.Text = $Texto; [Windows.Forms.Application]::DoEvents() } catch { }
}

# Fin: botones activos y cuenta atrás (se cierra sola)
function Terminar-Ventana($V, [int]$Segundos = 12, [string]$Color = 'ok') {
    $V.Ocupada = $false
    if (-not $V.Form) { return }
    try { if ($V.Lleno) { $V.Lleno.BackColor = Get-Color $Color; $V.Lleno.Width = $V.Pista.ClientSize.Width } } catch { }
    try { $V.Barra.BackColor = Get-Color $Color; $V.Boton.Enabled = $true; $V.Ajustes.Enabled = $true; $V.Form.TopMost = $false; $V.Form.Activate() } catch { }
    $fin = (Get-Date).AddSeconds([math]::Max(3, $Segundos))
    while (-not $V.Cerrada -and (Get-Date) -lt $fin) {
        $r = [math]::Ceiling(($fin - (Get-Date)).TotalSeconds)
        Poner-Estado $V ("Esta ventana se cierra sola en {0} s" -f $r)
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 100
    }
    $Script:AlEsperar = $null
    try { if (-not $V.Cerrada) { $V.Form.Close() }; $V.Form.Dispose() } catch { }
}

# Ejecuta un trabajo largo (aplicar o deshacer) sin congelar la ventana.
# Con ventana, el trabajo corre en un hilo aparte y la ventana sigue respondiendo
# (minimizar, mover, desplazarse); cada paso llega por una cola y se pinta aquí.
# Sin ventana (pruebas) corre directamente, igual que antes.
#   $Funcion: 'Aplicar-Plan' o 'Restaurar-Todo'; $Parametros: sus parámetros
#   $Avisos: nombre del parámetro de aviso -> bloque que pinta en la ventana
$Script:ModulosMJB = @('Comun', 'Nativo', 'Deteccion', 'Pantallas', 'Plan', 'Acciones', 'Cierre', 'Monitor', 'Analisis', 'Extras', 'Interfaz', 'Telemetria', 'Permisos', 'Accesos', 'Desinstalacion')
function Ejecutar-Trabajo($V, [string]$Funcion, [hashtable]$Parametros, [hashtable]$Avisos) {
    if (-not $V.Form) {
        $p = @{} + $Parametros
        foreach ($k in $Avisos.Keys) { $p[$k] = $Avisos[$k] }
        return (& $Funcion @p)
    }
    $cola = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $ps = [PowerShell]::Create(); $ps.Runspace = $rs
    $codigo = {
        param($Raiz, $Modulos, $Funcion, $Parametros, $Nombres, $Cola)
        $ErrorActionPreference = 'Continue'
        foreach ($m in $Modulos) { . (Join-Path $Raiz "$m.ps1") }
        $p = @{} + $Parametros
        foreach ($n in $Nombres) { $p[$n] = [scriptblock]::Create("param(`$x) `$Cola.Enqueue(@('$n', `$x))") }
        & $Funcion @p
    }
    [void]$ps.AddScript($codigo.ToString()).AddArgument($Script:RaizInterfaz).AddArgument($Script:ModulosMJB).AddArgument($Funcion).AddArgument($Parametros).AddArgument(@($Avisos.Keys)).AddArgument($cola)
    $vaciar = {
        $x = $null
        while ($cola.TryDequeue([ref]$x)) { $b = $Avisos[[string]$x[0]]; if ($b) { try { $null = & $b $x[1] } catch { } } }
    }
    $h = $ps.BeginInvoke()
    while (-not $h.IsCompleted) {
        & $vaciar
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 40
    }
    & $vaciar
    $res = @()
    try { $res = @($ps.EndInvoke($h)) } catch { Escribir-Log "Trabajo en segundo plano: $($_.Exception.Message)" 'error' }
    foreach ($e in $ps.Streams.Error) { Escribir-Log "Trabajo en segundo plano: $e" 'error' }
    $ps.Dispose(); $rs.Close(); $rs.Dispose()
    return $res
}

# Mensaje corto (por ejemplo: "Modo Juego ya está activo")
function Mostrar-Ventana([string]$Titulo, [string[]]$Lineas, [int]$Segundos = 12, [switch]$SinVentana) {
    $v = New-VentanaProgreso $Titulo '' -SinVentana:$SinVentana
    foreach ($l in $Lineas) { Agregar-Linea $v $l 'info' }
    Terminar-Ventana $v $Segundos 'aviso'
}

# Abre Game Mode Recovery de esta misma carpeta, sin ventana negra (0.1.26).
function Abrir-Recovery {
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $script = Join-Path $PSScriptRoot 'RestaurarPC.ps1'
    Start-Process -FilePath $ps -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$script`"")
}

function Preguntar([string]$Texto, [string]$Titulo = '', [switch]$ConCancelar) {
    if (-not $Titulo) { $Titulo = Get-NombreApp }
    # Devuelve 'Si', 'No' o 'Cancelar'. Sin ventanas (pruebas) responde 'No'.
    if (-not (Cargar-Formularios)) { return 'No' }
    $botones = if ($ConCancelar) { 'YesNoCancel' } else { 'YesNo' }
    $r = [Windows.Forms.MessageBox]::Show($Texto, $Titulo, $botones, 'Question')
    switch ("$r") { 'Yes' { return 'Si' } 'Cancel' { return 'Cancelar' } default { return 'No' } }
}

# ---------- Textos (funciones puras) ----------
# Líneas de un paso aplicado: la principal y, debajo, los detalles y avisos.
function Get-LineasPaso($Hecho) {
    $res = @()
    $res += [pscustomobject]@{ Texto = $Hecho.Texto; Tipo = $(if ($Hecho.Ok) { 'ok' } else { 'aviso' }) }
    foreach ($d in @(Como-Arreglo $Hecho.Detalles)) { $res += [pscustomobject]@{ Texto = $d; Tipo = 'info' } }
    foreach ($d in @(Como-Arreglo $Hecho.Avisos)) { $res += [pscustomobject]@{ Texto = $d; Tipo = 'aviso' } }
    return $res
}

# Lo que va después de los pasos: avisos, FPS esperados, recomendaciones y cierre.
function Get-LineasFinalActivacion($Plan, $Hechos) {
    $res = @()
    $fallos = @($Hechos | Where-Object { -not $_.Ok })
    if (@($Plan.Avisos).Count -gt 0) {
        $res += [pscustomobject]@{ Texto = ''; Tipo = 'vacio' }
        $res += [pscustomobject]@{ Texto = 'IMPORTANTE:'; Tipo = 'seccion' }
        foreach ($a in $Plan.Avisos) { $res += [pscustomobject]@{ Texto = $a; Tipo = 'aviso' } }
    }
    $res += [pscustomobject]@{ Texto = ''; Tipo = 'vacio' }
    $res += [pscustomobject]@{ Texto = 'RECOMENDACIÓN PARA ESTE EQUIPO:'; Tipo = 'seccion' }
    $res += [pscustomobject]@{ Texto = ('FPS esperados (orientativo): unos {0} en juegos competitivos como Fortnite y unos {1} en juegos exigentes.' -f $Plan.MetaFPS.Competitivos, $Plan.MetaFPS.Exigentes); Tipo = 'info' }
    foreach ($s in $Plan.Sugerencias) { $res += [pscustomobject]@{ Texto = "- $s"; Tipo = 'info' } }
    $res += [pscustomobject]@{ Texto = ''; Tipo = 'vacio' }
    if ($fallos.Count -gt 0) { $res += [pscustomobject]@{ Texto = ('Listo, con {0} paso(s) que no se pudieron aplicar (arriba en amarillo). Abre tu juego igual.' -f $fallos.Count); Tipo = 'seccion' } }
    else { $res += [pscustomobject]@{ Texto = 'Listo. Ahora abre tu juego.'; Tipo = 'seccion' } }
    $res += [pscustomobject]@{ Texto = 'Al terminar de jugar abre "Game Mode Recovery" para dejar todo como estaba.'; Tipo = 'seccion' }
    return $res
}

function Texto-Activacion($Plan, $Hechos, [int]$Segundos) {
    $l = @("MODO JUEGO ACTIVO - nivel $($Plan.Nivel): $($Plan.NombreNivel)", "Equipo: $($Plan.ResumenEquipo)", '')
    foreach ($h in $Hechos) { foreach ($x in (Get-LineasPaso $h)) { $l += (Format-Linea $x.Texto $x.Tipo) } }
    foreach ($x in (Get-LineasFinalActivacion $Plan $Hechos)) { $l += (Format-Linea $x.Texto $x.Tipo) }
    return $l
}

# Paso de la restauración: "Tope de FPS: como estaba"
function Get-LineaRestauracion($Paso) {
    if ($Paso.Tipo -eq 'Nada') { return [pscustomobject]@{ Texto = $Paso.Texto; Tipo = 'info' } }
    if (-not $Paso.Ok) { return [pscustomobject]@{ Texto = $Paso.Texto; Tipo = 'error' } }
    $t = if ($Paso.Texto -match ':') { $Paso.Texto } else { "$($Paso.Texto): como estaba" }
    return [pscustomobject]@{ Texto = $t; Tipo = 'ok' }
}

function Get-LineasFinalRestauracion($Resultados, $Resumen, $Aprendizaje) {
    $res = @()
    $fallos = @($Resultados | Where-Object { -not $_.Ok })
    $res += [pscustomobject]@{ Texto = ''; Tipo = 'vacio' }
    if (@($Resultados | Where-Object { $_.Tipo -eq 'Nada' }).Count -gt 0) { $res += [pscustomobject]@{ Texto = 'Game Mode Boost no está activo, así que tu PC ya está como siempre.'; Tipo = 'ok' } }
    elseif ($fallos.Count -eq 0) { $res += [pscustomobject]@{ Texto = 'PC RESTAURADA: todo quedó como estaba antes de Game Mode Boost.'; Tipo = 'seccion' } }
    else {
        $res += [pscustomobject]@{ Texto = 'PC RESTAURADA CON PENDIENTES (en rojo arriba).'; Tipo = 'seccion' }
        $res += [pscustomobject]@{ Texto = 'Ya puedes volver a usar Game Mode Boost. Lo que quedó en rojo se intenta otra vez la próxima vez que abras "Game Mode Recovery" (acepta el permiso de administrador si lo pide).'; Tipo = 'aviso' }
    }
    if ($Resumen -and $Resumen.Segundos -gt 0) {
        $res += [pscustomobject]@{ Texto = ''; Tipo = 'vacio' }
        $min = [math]::Round($Resumen.Segundos / 60)
        $res += [pscustomobject]@{ Texto = ('TU PARTIDA{0}: {1} min' -f $(if ($Resumen.Juego) { " DE $($Resumen.Juego.ToUpper())" } else { '' }), $min); Tipo = 'seccion' }
        if ($null -ne $Resumen.FPS_media) { $res += [pscustomobject]@{ Texto = ('FPS: {0} de media, {1} como máximo' -f $Resumen.FPS_media, $Resumen.FPS_max); Tipo = 'info' } }
        if ($null -ne $Resumen.CPU_max) { $res += [pscustomobject]@{ Texto = ('Procesador: {0} °C de media, {1} °C como máximo' -f $Resumen.CPU_media, $Resumen.CPU_max); Tipo = 'info' } }
        if ($null -ne $Resumen.GPU_max) { $res += [pscustomobject]@{ Texto = ('Gráfica: {0} °C de media, {1} °C como máximo' -f $Resumen.GPU_media, $Resumen.GPU_max); Tipo = 'info' } }
        if ($Resumen.PSObject.Properties.Name -contains 'VentMaxSeg' -and [int]$Resumen.VentMaxSeg -gt 0) { $res += [pscustomobject]@{ Texto = ('Ventiladores al máximo: {0} min (la gráfica iba al tope y caliente)' -f [math]::Max(1, [int][math]::Round([int]$Resumen.VentMaxSeg / 60))); Tipo = 'info' } }
        if ($Resumen.Freno) { $res += [pscustomobject]@{ Texto = 'El freno de la gráfica se activó por calor.'; Tipo = 'aviso' } }
    }
    if ($Aprendizaje) { foreach ($n in $Aprendizaje.Notas) { $res += [pscustomobject]@{ Texto = "- $n"; Tipo = 'info' } } }
    return $res
}

function Texto-Restauracion($Resultados, $Resumen, $Aprendizaje) {
    $l = @()
    foreach ($p in $Resultados) { $x = Get-LineaRestauracion $p; $l += (Format-Linea $x.Texto $x.Tipo) }
    foreach ($x in (Get-LineasFinalRestauracion $Resultados $Resumen $Aprendizaje)) { $l += (Format-Linea $x.Texto $x.Tipo) }
    return $l
}

function Reabrir-ComoAdministrador([string]$Script, [string[]]$Argumentos) {
    $exe = (Get-Process -Id $PID).Path
    $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$Script`"") + $Argumentos + @('-Elevado')
    try { Start-Process -FilePath $exe -ArgumentList $args2 -Verb RunAs -WindowStyle Hidden -ErrorAction Stop; return $true }
    catch { return $false }   # el usuario dijo que no al permiso
}
