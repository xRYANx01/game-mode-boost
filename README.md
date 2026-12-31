# Game Mode Boost

**Game Mode Boost** deja una PC con Windows lista para jugar con **un clic** y la devuelve a como estaba con **otro clic**.
Analiza los componentes del equipo donde corre y adapta sus ajustes a ese equipo: no hace falta configurar nada.

> Versión de prueba 0.1.36. Si algo falla, usa **Game Mode Settings > Registro > Enviar registro** y abre un reporte aquí en GitHub.

## Qué trae

| Acceso | Qué hace |
|---|---|
| **Game Mode Boost** | Analiza el equipo y sus pantallas, cierra lo que sobra, pone la energía al máximo, deja la pantalla de juego a su frecuencia máxima, abre MSI Afterburner y, según el equipo, controla la temperatura. Muestra en vivo qué hace. |
| **Game Mode Recovery** | Deshace **todo** lo que hizo Game Mode Boost, en orden inverso, y resume tu partida (FPS y temperaturas). |
| **Game Mode Settings** | Análisis del equipo y sus salidas de video, niveles 1 a 4, sugerencias para Fortnite, registro de partidas y envío de errores. |

## Cómo se adapta a cada equipo

1. **Analiza**: procesador, gráficas (integrada o dedicada, memoria, reloj máximo), RAM y módulos, pantallas (de la laptop, HDMI, DisplayPort o USB-C), sus Hz actuales y máximos y de qué gráfica salen, batería y cargador, discos, y si tienes MSI Afterburner, RivaTuner y nvidia-smi.
2. **Elige un nivel**: 3 (Equilibrado) en laptops y 2 (Rendimiento) en PC de escritorio. Puedes cambiarlo en Game Mode Settings.
3. **Primera prueba**: la primera vez te pide jugar 10 a 15 minutos en tus condiciones normales. No da por hecho que tienes aire acondicionado: con esa partida ve cuánto se calientan tu procesador y tu gráfica.
4. **Ajusta**:
   - Pausa mientras juegas la tarea programada de Google que vuelve a abrir Quick Share cada 15 minutos (al abrirse en plena partida le quitaba el foco al juego). Game Mode Recovery la vuelve a encender si estaba encendida.
   - Pone la pantalla donde juegas a su frecuencia máxima. Si una laptop está duplicada en una TV o un monitor, la imagen queda solo en esa pantalla mientras juegas. En una PC de escritorio avisa si el monitor está conectado a la placa base en vez de a la tarjeta gráfica.
   - En laptops apaga el turbo del procesador (99 %, sin impulso y energía Equilibrada: mucho menos calor por pocos FPS). En laptops Acer compatibles con NitroSense pone los ventiladores a un 86 % de lo que da cada uno en ese equipo (la primera vez mide hasta dónde llegan, sin pasar del 85 % de potencia). En el nivel Equilibrado, si un juego lleva la gráfica al 95 % o más y caliente (30 de los últimos 45 segundos, desde los primeros instantes de cada partida, medido con RivaTuner), los sube al máximo hasta 30 segundos después de cerrarlo; con ellos al máximo, Boost no sube el límite de la gráfica por lo aprendido en esa partida; Game Mode Recovery los deja como estaban antes de Boost.
   - En gráficas NVIDIA limita el reloj a un porcentaje de su máximo de fábrica (85 % en laptops, 92 % en escritorio, en el nivel 3) y, si se acerca a la temperatura a la que esa gráfica se frena sola (un 92 % de ella en laptops y un 90 % en escritorio; 80 °C y 83 °C si la gráfica no la informa) durante 30 segundos seguidos, lo baja un poco más el resto de la partida. Lo mismo con el procesador: "caliente" es el 90 % de su temperatura máxima.
   - Con RivaTuner instalado, pone un tope de FPS igual a los Hz de tu pantalla: los cuadros de más no se ven y solo calientan.
   - Cuando detecta el juego (nivel 2 o más), en laptops con dos gráficas le pide a Windows la dedicada y, entre Epic y Steam, cierra el lanzador que el juego no usa y deja el suyo sin tocar, para que se vean los avisos de logros (el cerrado vuelve con Game Mode Recovery).
5. **Aprende** (opcional): si marcas *Permitir autoajuste*, después de cada partida de 5 minutos o más sube o baja un poco el límite de la gráfica según su temperatura, sin pasar nunca del 92 % en laptops.

La idea es **equilibrio entre rendimiento y temperatura**: no fuerza los componentes ni deja la gráfica al máximo en sesiones largas.

## Niveles

| Nivel | Qué incluye |
|---|---|
| 1 Ligero | Cierra navegadores y apps de fondo, activa el modo de juego de Windows y apaga la grabación en segundo plano. |
| 2 Rendimiento | Lo anterior, más energía al máximo, sin apps de la Tienda en segundo plano, sin transparencias ni animaciones, USB sin ahorro de energía, telemetría y búsqueda de Windows en pausa, y ayuda al juego al detectarlo. |
| 3 Equilibrado | Lo anterior, más control de temperatura (turbo, límite de gráfica NVIDIA, tope de FPS). |
| 4 Fresco | Prioriza temperatura y silencio: turbo apagado, gráfica al 75 % y tope de 60 FPS. |

## Requisitos

- Windows 10 u 11. No hay que instalar nada: es PowerShell, que ya viene con Windows.
- **Recomendado: [MSI Afterburner](https://www.msi.com/Landing/afterburner/graphics-cards)** (incluye RivaTuner). Sin él Game Mode Boost funciona, pero no puede medir FPS ni la temperatura del procesador. Si no lo tienes, la app te ofrece abrir su página oficial; nunca lo descarga por su cuenta. En Afterburner, activa en *Monitoreo* la temperatura del procesador y de la gráfica.
- El límite de la gráfica, el tope de FPS y MSI Afterburner piden **permiso de administrador**. Windows lo pregunta **una sola vez**: Game Mode Boost lo guarda en una tarea de Windows que solo abre Game Mode Boost y Game Mode Recovery (con una copia de la app en *Archivos de programa*, donde nadie más puede cambiarla). Si dices que no, se aplica todo lo demás. Para quitarlo: *Game Mode Settings > Acerca de > Quitar el permiso guardado* (o desinstala todo, ver abajo).

## Instalación

1. Descarga `GameModeBoost.zip` desde [Releases](../../releases/latest).
2. Clic derecho sobre el zip > **Propiedades** > marca **Desbloquear** > Aceptar (así Windows no bloquea los archivos).
3. Extrae la carpeta donde quieras (por ejemplo, en Documentos).
4. Abre **Game Mode Boost.bat** antes de jugar y **Game Mode Recovery.bat** al terminar. La primera vez te ofrece poner accesos directos en el escritorio (también en *Game Mode Settings > Acerca de*).

**Avisos de Windows** (son normales; el `LEEME.txt` los explica uno por uno):
- *"Windows protegió su PC"* (SmartScreen): la app es nueva y no tiene firma digital (cuesta dinero cada año). Pulsa **Más información > Ejecutar de todas formas**. Si desbloqueas el zip antes de extraerlo (paso 2), casi nunca sale.
- *"Advertencia de seguridad: ¿Desea ejecutar este archivo?"*: quita la marca *Preguntar siempre* y pulsa **Ejecutar**.
- *"¿Quieres permitir que esta aplicación haga cambios?"* con **Windows PowerShell**: es el permiso de administrador; sale la primera vez y con cada versión nueva.
- Si tu antivirus lo bloquea, no lo desactives: abre un reporte y di qué antivirus usas.

Todo el código está a la vista en la carpeta `app`.

## Desinstalar

*Game Mode Settings > Acerca de > **Desinstalar Game Mode Boost***. Te pregunta antes y luego:
1. Si Game Mode Boost está activo, deja todo como estaba (igual que Game Mode Recovery). Si algo no se puede deshacer, se detiene sin borrar nada.
2. Si lo eliges, devuelve los ajustes que cambió en tus juegos (pantalla sin bordes, gráficos de Fortnite) a como estaban antes de usarla.
3. Quita sus tareas de Windows y su copia en *Archivos de programa* (Windows pide permiso).
4. Quita sus accesos del escritorio.
5. Al cerrar la ventana borra tus datos (`%LOCALAPPDATA%\ModoJuegoB`) y sus propios archivos de la carpeta donde la extrajiste. Si en esa carpeta hay otras cosas tuyas, se quedan.

No toca MSI Afterburner, RivaTuner ni tus juegos (salvo el paso 2).

## Qué NO hace

- No toca el antivirus, Windows Update, el registro del sistema (solo ajustes de tu usuario), los controladores ni el BIOS. Lo único del sistema que pausa son la telemetría y la búsqueda de Windows mientras juegas.
- No hace overclock ni sube voltajes. Solo pone límites por debajo de lo que trae el equipo de fábrica.
- No cambia los gráficos de ningún juego sin que tú lo confirmes. Para Fortnite sugiere cambios, hace una copia antes y puedes volver atrás con un botón.
- No envía nada por internet por su cuenta. Solo consulta en GitHub si hay una versión nueva (una vez al día).

## Game Mode Recovery deshace todo

Antes de cada cambio, Game Mode Boost anota el valor anterior en un diario (`%LOCALAPPDATA%\ModoJuegoB\diario.json`). Game Mode Recovery lo recorre al revés. Si la PC se apagó a mitad de camino, o algo no se pudo deshacer, el diario se conserva para reintentarlo.

## Reportar un error

1. Abre **Game Mode Settings > Registro > Enviar registro para reportar un error**.
2. Se crea un `.zip` en tu escritorio **sin tu nombre de usuario ni el nombre de tu PC** y se abre la página de reportes.
3. Cuenta qué pasó y arrastra el zip al cuadro de texto.

## Para desarrolladores

- Código en `app/` (PowerShell 5.1, sin dependencias). Pruebas con 9 equipos y varias partidas simulados: `powershell -File pruebas\Probar.ps1`.
- `-Prueba` ejecuta Game Mode Boost o Restaurar sin cambiar nada; `-Simulado pruebas\equipos\<equipo>.json` usa un equipo simulado.

## Apoya Game Mode Boost

Game Mode Boost lo hago y lo mantengo en mi tiempo libre. Si te ayudó a que tu laptop corra los juegos un poco mejor, puedes invitarme un café. Cada aporte me ayuda a seguir mejorando la app.

[Invítame un café en Ko-fi](https://ko-fi.com/xryanx01)

## Support Game Mode Boost

I build and maintain Game Mode Boost in my spare time. If it helped your laptop run games a little smoother, you can buy me a coffee. Every bit helps me keep improving the app.

[Buy me a coffee on Ko-fi](https://ko-fi.com/xryanx01)
