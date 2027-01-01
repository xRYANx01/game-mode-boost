# Cambios

## 0.1.37 (1 ene 2027) - El registro de la partida ya no se corta a las 6 horas
- **Por qué:** el 31 dic Boost estuvo activo más de 11 horas con Cyberpunk 2077, pero el registro de la partida paró a las 6 horas por seguridad. Se perdieron 5 horas de datos, y con el registro paraban también el freno de calor, el guardián del límite de la gráfica y los ventiladores al máximo.
- **Qué cambia:** pasadas las 6 horas, el registro sigue mientras RivaTuner mida un juego. En el menú de pausa de Cyberpunk lo siguió midiendo; si minimizas el juego, puede dejar de medirlo. Cuando pasan 30 minutos sin ningún juego medido, el registro para, y nunca pasa de 24 horas. Al parar por tiempo, el registro de Boost dice el motivo, y Boost sigue activo hasta que pulses Recovery.
- **Solo cuentan los juegos:** los navegadores, Discord, Spotify, Teams, Zoom, Claude y las tiendas (Steam, Epic, EA, Ubisoft, GOG, Riot, Battle.net) no mantienen vivo el registro aunque RivaTuner los mida.
- **Sin MSI Afterburner y RivaTuner** Boost no ve los juegos, así que el registro para a las 6 horas, como antes.
- **Partidas largas:** un día entero de registro ocupa unos 10 MB. Recovery resume la partida más rápido que antes, pero con una partida de 24 horas puede tardar alrededor de medio minuto en "Resumiendo la partida". El resultado del resumen es el mismo que antes.
- Nada más cambia: los ventiladores, Quick Share, los avisos de logros y los programas que se cierran siguen igual que en la 0.1.36.

## 0.1.36 (30 dic 2026) - Quick Share ya no se reabre a mitad de partida
- **Por qué:** en Fortnite (27 y 30 dic) el juego pasó solo a ventana y se quedó sin sonido hasta pulsar Alt+Tab. La causa fue Quick Share de Google: Boost lo cierra al activarse, pero una tarea programada de Google ("Quick Share Relaunch") lo vuelve a abrir cada 15 minutos, y al abrirse en plena partida le quitaba el foco al juego dos segundos después.
- **Qué cambia:** al activar Boost, antes de cerrar ningún programa, esa tarea se pausa (se deshabilita) y queda anotada. Game Mode Recovery la vuelve a encender y vuelve a abrir Quick Share, como antes.
- **Solo si estaba encendida:** si la tarea ya estaba apagada (por ti o por Google), Boost no la toca ni la enciende después. En equipos sin Quick Share no pasa nada.
- **Si no se puede pausar** (por ejemplo, sin permiso de administrador), Boost lo avisa al activar y sigue como la 0.1.35, sin pedir permiso en Recovery por eso. La tarea se anota antes de pausarla, así que aunque Boost se corte en ese momento, Recovery la vuelve a encender. Si Recovery no puede encenderla, queda pendiente para la próxima vez que abras Recovery con permiso; si Quick Share se desinstaló entretanto, la da por hecha.
- Nada más cambia: los ventiladores, los avisos de logros, la prioridad del juego y los demás programas que se cierran siguen igual que en la 0.1.35.

## 0.1.35 (30 dic 2026) - Ventiladores al máximo en juegos exigentes
- **Por qué:** en Cyberpunk 2077 la gráfica iba al 98-100 % y cerca de 80 °C casi todo el tiempo, y bajaba sola a 1650-1950 MHz sin llegar al tope de Boost (2080 MHz), con unos 49 W de los 75 W que admite. Lo más probable es que sea por calor, y más aire es lo único que Boost puede hacer contra eso; si fuera otro límite de la gráfica, los ventiladores no lo cambiarían. Se confirma comparando la próxima partida de Cyberpunk con la anterior. En Fortnite la gráfica va al 78 % y no hace falta.
- **Cómo decide:** desde los primeros instantes de cada partida mira la gráfica cada segundo. Si un juego la lleva al 95 % o más y a 75 °C o más (5 grados por debajo del freno de calor) en 30 de los últimos 45 segundos, sube los ventiladores al máximo. Si la gráfica ya venía caliente, también los sube cuando lleva 20 segundos seguidos por encima del freno de calor, que actúa a los 30: así normalmente suben antes de que el freno baje la velocidad. No recuerda nada por juego ni usa una lista: vale para cualquiera. Mide el juego con MSI Afterburner y RivaTuner (sin ellos no sube nada): el juego es el programa con más FPS, y un segundo sin lectura o menos de 10 segundos con otro programa delante no borran lo medido.
- **Cuándo bajan:** 30 segundos después de cerrar ese juego, tras 10 segundos seguidos con otro juego, o si la gráfica pasa un minuto por debajo del 50 %, vuelven a lo de siempre (un 86 % de lo que da cada uno). Game Mode Recovery los deja como estaban antes de Boost.
- **Solo si Boost controla los ventiladores en esa sesión:** laptops Acer compatibles con NitroSense, nivel Equilibrado (el nivel Fresco sigue priorizando el silencio), "Controlar ventiladores" encendido en Game Mode Settings y después de la primera partida de prueba, y solo si al activar Boost pudo ponerlos en personalizado y anotarlo para Recovery. Si los ventiladores ya no están en personalizado (por ejemplo, si cambiaste el modo en NitroSense) o no confirman el máximo, Boost no los toca más en esa partida.
- **Lo que aprende Boost no se sube por el aire extra:** en una partida con los ventiladores al máximo, Boost puede bajar el límite de la gráfica si se calentó, pero nunca subirlo, ni bajar las temperaturas que recuerda, porque con más aire va más fresca de lo normal. El resumen de Recovery dice cuántos minutos estuvieron al máximo.
- **Al parar Boost:** el registro de la partida devuelve los ventiladores a lo de Boost antes de cerrarse, y luego Recovery los deja como estaban antes de Boost.
- El registro de cada partida anota en una columna nueva (VentMax) los segundos con los ventiladores de verdad al máximo, y si el freno de calor actúa dice si fue antes o después de subirlos.
- Nada más cambia: los avisos de logros, los programas que se cierran y la prioridad del juego siguen igual que en la 0.1.34.

## 0.1.34 (28 dic 2026) - Más apps que no hacen falta para jugar
- **Reproductor multimedia de Windows:** el nuevo se cierra al activar Boost (es una app de la Tienda y no tiene ventana propia a la que pedirle que se cierre) y Game Mode Recovery lo vuelve a abrir, sin la lista de reproducción; si Windows lo tenía esperando en segundo plano, Recovery lo abre igual. El clásico (wmplayer) se cierra como al pulsar la X y Recovery también lo vuelve a abrir, con el archivo que tenía abierto desde el principio.
- **Más navegadores:** Floorp, LibreWolf, Waterfox y Thorium se cierran como al pulsar la X: si algo está sin guardar se deja abierto, y Recovery los vuelve a abrir. Edge, Chrome, Firefox, Brave, Opera y Vivaldi ya se cerraban así. Algunos de estos navegadores no recuperan las pestañas solos.
- **Más seguro:** al cerrar programas, navegadores o IA, no se toca nada instalado en las carpetas de juegos conocidas (juegos de Steam en steamapps, Epic Games, EA Games, Ubisoft, XboxGames, GOG, Riot Games y cualquier carpeta \Games\), por si un juego o su lanzador usa el mismo nombre. Si Windows no deja ver de dónde es un proceso, se trata como antes.
- **Lo que no se cierra:** el WebView de los lanzadores (msedgewebview2) y todo lo que dibuja avisos de logros (Epic, Steam y Xbox Game Bar). El WebView y el ayudante web de Steam siguen bajando de prioridad mientras juegas, como antes, y vuelven a la prioridad que tenían con Recovery.
- Incluye todo lo de la 0.1.33.

## 0.1.33 (28 dic 2026) - Avisos de logros: el juego ya no va en prioridad alta
- **El juego ya no se pone en prioridad alta:** los avisos de logros de Epic salían casi transparentes en Big Helmet Heroes y Cyberpunk 2077, y subir también la prioridad de la superposición (0.1.30 a 0.1.32) no lo arregló en Cyberpunk. En esas partidas Boost había puesto el juego en prioridad alta; en la de PBZ donde los logros se veían no consta. Ahora el juego se queda con la prioridad que le da Windows, igual que sin Boost. Falta confirmarlo jugando Cyberpunk 2077 y Big Helmet Heroes.
- **Superposiciones:** ya no se les cambia la prioridad. Si una versión anterior dejó alguna anotada, se devuelve al parar Boost, al activarlo de nuevo o con Game Mode Recovery.
- **Xbox:** mientras Boost está activo, Windows no muestra notificaciones y las apps de la Tienda no corren en segundo plano, así que los logros de Game Pass pueden no avisarse hasta que pulses Recovery.

## 0.1.32 (27 dic 2026) - Correcciones tras una segunda revisión
- **Recovery deja las prioridades exactamente como estaban:** antes de subir una superposición se anota la prioridad que tenía, y se le devuelve esa misma al cerrar el juego, al parar Boost o con Game Mode Recovery. Antes, Recovery ponía en normal cualquier superposición en alta, aunque no la hubiera subido Boost.
- **Solo si el juego va de verdad en alta:** algunos juegos con antitrampas no dejan cambiar su prioridad; entonces las superposiciones no se tocan.
- **Ubisoft Connect fuera de la lista:** su proceso tiene partes de gráfica que competirían con el juego.
- **Quick Share vuelve con Recovery:** Windows no lo reabre solo; ahora Boost lo cierra al activarse y Recovery lo abre de nuevo como estaba. La 0.1.31 decía lo contrario por error.
- **Ya no se cierran ventanas que saltan durante la partida:** ese cierre (0.1.31) se quitó; la tienda que el juego no usa se sigue cerrando como antes. Podía cerrar algo que abrías tú a propósito, pulsar Alt dentro del juego al devolverle el primer plano, y no siempre se podía deshacer con Recovery.
- **Solo para el juego de verdad:** las superposiciones suben solo cuando Boost ya confirmó el juego (el mismo programa medido 5 s seguidos) y vuelven a su prioridad en cuanto el juego se cierra, deja de ir en prioridad alta o se empieza a medir otro programa. Las superposiciones nunca cuentan como juego. Si devolver una prioridad falla, queda anotada: Recovery la marca como pendiente y se reintenta con el siguiente Recovery o al activar Boost otra vez.
- **Al pulsar Recovery** el registro de la partida no empieza cambios nuevos (ayudar al juego, cerrar la tienda, subir superposiciones) desde que ve la orden de parar.
- **Nivel 1:** la ayuda de las superposiciones funciona desde el nivel 2, que es cuando Boost vigila el juego.

## 0.1.31 (27 dic 2026) - Ventanas que saltan durante la partida
- **Quick Share de Google:** se abrió solo a mitad de una partida de Fortnite y, dos segundos después, el juego perdió la pantalla completa. Boost lo buscaba con otro nombre; ahora lo cierra al activarse.
- **Si salta durante la partida:** Quick Share, Enlace Móvil y Reanudar en otro dispositivo se cierran si se abren con un juego en marcha. Windows los vuelve a abrir cuando hacen falta.
- **30 FPS en el menú de Fortnite:** no es de Boost. Es el ahorro de energía del propio Fortnite cuando no tocas nada en el menú; se quita en cuanto pulsas una tecla o haces Alt+Tab.

## 0.1.30 (25 dic 2026) - Superposiciones de logros en todas las tiendas
- **Superposición con la misma prioridad que el juego:** los avisos de logros los dibuja un programa aparte de cada tienda (la superposición de Epic, la de Steam, la de EA, la de Ubisoft y la Xbox Game Bar). El juego va con prioridad alta y su superposición se quedaba en normal, así que con un juego que exige mucho al procesador el aviso podía salir a medias o casi transparente. Ahora, mientras juegas, la superposición sube a la misma prioridad que el juego, y vuelve a normal al terminar o con Game Mode Recovery.
- **Xbox Game Bar ya no se cierra:** es la que muestra los logros de los juegos de Game Pass y de la Microsoft Store.

## 0.1.29 (24 dic 2026) - Avisos de logros visibles en todas las tiendas
- **La tienda del juego ya no se toca:** antes, si el juego era de Steam u otra tienda que no fuera Epic, Boost le bajaba la prioridad y le vaciaba la memoria a esa tienda mientras jugabas. Sus avisos de logros dentro del juego los dibuja ella, y así salían a medias o casi invisibles. Ahora la tienda del juego, sea cual sea, se queda con su prioridad y memoria normales (lo mismo que ya se hacía con Epic). Las otras tiendas abiertas se siguen cerrando.
- **Steam:** si el juego es de Steam, su ayudante web (el que dibuja la superposición) vuelve a prioridad normal en cuanto Boost detecta el juego.

## 0.1.28 (21 dic 2026) - Avisos de logros de Epic visibles
- **"Mostrar animaciones" de Windows ya no se apaga:** los avisos de logros de Epic se dibujan como una página web dentro del juego y, con esa opción apagada, se quedaban a medio aparecer (translúcidos, casi invisibles). Boost sigue apagando las transparencias y la animación de minimizar y maximizar, que son las que ahorran recursos. Si Recovery encuentra un diario de una versión anterior que sí la apagó, la deja como estaba.

## 0.1.27 (20 dic 2026) - Iconos del escritorio sin huecos
- **Iconos por casilla:** Windows separa los iconos distinto según cómo uses las pantallas (por ejemplo, más separados con solo la TV que en Duplicar). Al pasar de una forma a otra, cada icono caía en la casilla más cercana y quedaban filas o columnas vacías. Ahora Boost guarda también la separación, y si Recovery encuentra otra, pone cada icono en la misma columna y fila en vez de en el mismo píxel. Si no puede saber la separación (iconos sueltos, sin rejilla), los deja como antes.

## 0.1.26 (19 dic 2026) - Game Mode Recovery ya no deja Boost trabado
- **Pantallas en "solo segunda pantalla":** si Boost dejó la imagen solo en la TV o el monitor, Recovery buscaba la pantalla de la laptop entre las encendidas, no la encontraba (estaba apagada, no desconectada) y nunca terminaba: los iconos tampoco volvían y Boost seguía diciendo que estaba activo. Ahora Recovery vuelve primero a la disposición que tenías (por ejemplo, Duplicar) y luego revisa. Si una pantalla falta de verdad, la imagen queda en la laptop.
- **Boost nunca se queda trabado:** antes, si un paso de Recovery fallaba, Boost seguía "activo" y no había forma clara de salir. Ahora Recovery termina siempre: lo que no pudo deshacer queda anotado y se vuelve a intentar la próxima vez que abras Recovery, aunque Boost ya no esté activo. Mientras tanto puedes volver a usar Boost.
- **Salida clara:** si abres Game Mode Boost y ya estaba activo (o se cortó a mitad), te pregunta si quieres deshacerlo ahí mismo con Game Mode Recovery.
- **Cada partida se aprende una sola vez:** si abrías Recovery varias veces, la misma partida se volvía a sumar para ajustar temperaturas y límites. Ahora se cuenta una sola vez.

## 0.1.25 (18 dic 2026) - Pantalla que se desconecta, más apps de fondo y Enlace Móvil
- **Si la TV o el monitor se desconecta en plena partida** (un apagón, la TV se apaga): cuando Boost dejó la imagen solo en la pantalla externa, mientras juegas revisa cada pocos segundos que siga ahí. Si desaparece, pasa la imagen a la pantalla de la laptop a su máxima frecuencia; si vuelve, deja otra vez la imagen solo en ella con la resolución y frecuencia que tenía. Un corte de un segundo no cuenta, y si la conexión va y viene, como mucho hace 6 cambios por partida. El menú de resolución del propio juego no se puede cambiar desde fuera mientras corre.
- **Game Mode Recovery con una pantalla apagada:** si falta una pantalla que había al activar Boost, Recovery no toca las pantallas ni los iconos del escritorio (Windows los volvería a desordenar), deshace todo lo demás y te pide encenderla o conectarla y volver a abrir Recovery. Si Windows responde con error al devolver las pantallas, Recovery vuelve a mirar unos segundos después antes de darlo por fallido. Los pasos que fallan ahora quedan como error en el registro.
- **Ajustes de Windows que se devuelven bien:** al restaurar, el modo de juego, las notificaciones, la grabación en segundo plano, las transparencias y el permiso de segundo plano de las apps se borraban en lugar de volver a su valor anterior, porque dos partes de la app tenían una función con el mismo nombre. Windows los dejaba en su valor de fábrica. Ahora vuelven al valor exacto que tenían, y una prueba revisa que no haya funciones repetidas.
- **Más programas de fondo que se cierran:** el monitor de experiencia de usuario de Acer, el actualizador de apps del fabricante y el navegador interno del panel de Acer (solo el que está en la carpeta de Acer; otras apps que usan el mismo componente no se tocan). No se vuelven a abrir: los abre Windows o su programa cuando hacen falta.
- **Enlace Móvil:** Windows volvía a abrir "Reanudar en este PC" aunque Boost lo cerrara. Ahora, mientras juegas, se apaga esa opción y Recovery la deja como estaba. Solo en equipos que la tienen.
- **McAfee WebAdvisor:** si está instalado (viene en muchas laptops nuevas), se pausa mientras juegas, con los otros servicios opcionales, y vuelve con Recovery.
- **Prueba de logros de Epic:** si el juego es de Epic, ya no se le baja la prioridad ni la memoria a Epic Games Launcher, para comprobar si así vuelven a salir los avisos de logros. Steam sigue igual.

## 0.1.24 (17 dic 2026) - Game Mode Recovery sin Boost activo
- **"No hay nada que recuperar":** si abres Game Mode Recovery cuando Game Mode Boost no está activo, la ventana lo dice desde el principio. Antes mostraba "Deshaciendo lo que hizo Game Mode Boost" y "Deshaciendo los cambios..." y solo al final avisaba que no había nada que deshacer, lo que podía confundir. Siguen el botón Cerrar y el cierre automático.

## 0.1.23 (17 dic 2026) - Si Boost se cierra de golpe, y Fortnite en ventana
- **Fortnite (y otros juegos) arrancaba en ventana:** el lanzador que el juego no usa (Steam, en el caso de Fortnite) se cerraba un segundo después de detectar el juego, justo cuando el juego pasaba a pantalla completa. Al cerrarse, Steam le quitaba el primer plano al juego y este quedaba en ventana hasta pulsar Alt+Tab. Ahora ese cierre espera a que el juego lleve 45 segundos con FPS, y durante los 20 segundos siguientes Boost vigila que el juego no pierda el primer plano: si se lo quita la tienda o el escritorio, se lo devuelve (como mucho 2 veces). Si tú cambias a otra app, no se toca. Bajar la prioridad del lanzador del juego, ponerle prioridad alta al juego y la gráfica dedicada siguen pasando a los 5 segundos.
- **Si Boost se cierra de golpe a mitad de la activación** (Administrador de tareas, apagón o un fallo): cada cambio ya se anotaba antes de hacerse, así que Game Mode Recovery deshace lo que alcanzó a cambiar. Ahora además:
  - Los archivos de la app (el diario de cambios incluido) se guardan de forma que un corte nunca los deja a medias, y queda una copia del anterior por si el principal no se puede leer.
  - Los programas cerrados se anotan desde el principio y tras cada cierre, no al final: si el corte llega mientras se cierran, Recovery reabre los que ya se cerraron.
  - El archivo de ajustes del juego se reemplaza entero de una vez, nunca a medias.
  - Al volver a pulsar Game Mode Boost, avisa si la activación anterior no terminó y pide abrir Game Mode Recovery.
  - Si abres Game Mode Recovery mientras Boost se está activando, espera a que termine en lugar de deshacer a medias.
- **AMD Adrenalin:** también se cierra cncmd, otra parte de Adrenalin que quedaba abierta (vuelve sola con Adrenalin).

## 0.1.22 (16 dic 2026) - Epic y Steam: se cierra el lanzador que el juego no usa
- **Lanzador del juego con menos consumo:** cuando Boost detecta el juego (unos 5 segundos con FPS, nivel 2 o más), el lanzador del que viene (Epic o Steam) se queda abierto, porque el juego puede necesitarlo, pero con prioridad baja y su memoria recortada. Game Mode Recovery le devuelve la prioridad que tenía.
- **El otro lanzador se cierra**, como ya pasaba, y Game Mode Recovery lo vuelve a abrir. Si tienes abiertos un juego de Epic y otro de Steam a la vez, no se cierra ninguno.
- **Juegos de Epic en otra carpeta:** antes solo se reconocían los instalados en una carpeta "Epic Games". Ahora también los que instalaste en otra carpeta, porque se leen de la lista de juegos de Epic al activar Boost.
- Antes de que abras el juego, Boost no sabe de qué lanzador será, así que al activarlo los dos siguen abiertos; el cambio llega al detectar el juego.

## 0.1.21 (16 dic 2026) - Copilot y otras IA se cierran, y más programas de fondo
- **Copilot y otras IA en segundo plano:** al activar Boost se cierran, además de Claude, Copilot (también la versión de la Tienda y Microsoft 365 Copilot), ChatGPT, Perplexity, Gemini, Grok, DeepSeek, Poe, Character.AI y los programas de IA local (Ollama, LM Studio, Jan, Msty, GPT4All). Se reconocen por nombre y por la carpeta donde están instalados, así que también se cierran si el proceso tiene otro nombre. Nunca se toca Microsoft Edge WebView2 (lo usan otras apps), nada de Windows ni nada de las carpetas de juegos. Al desactivar Boost se vuelven a abrir los que estaban abiertos, como el resto.
- **Programas que se vuelven a abrir solos:** unos segundos después de cerrar los programas de fondo, Boost revisa si alguno volvió (por ejemplo, porque otro programa lo relanza) y lo cierra otra vez. Si sigue volviendo, el registro lo anota.
- **Más programas de fondo que se cierran:** los actualizadores de Google, Microsoft Edge, Adobe Reader y Java, CCleaner y los fondos de pantalla animados (Wallpaper Engine, Lively, Rainmeter).
- **No se cierran a propósito:** Epic Games, Steam y demás lanzadores (el juego puede necesitarlos), Microsoft Defender y los procesos de Windows, el panel de NVIDIA y AMD como servicio (solo se recorta su memoria), y las ventanas de consola de la propia app.
- **Donaciones:** el repositorio tiene un botón "Sponsor" y una sección en el README para invitar un café en Ko-fi. No cambia nada en la app.

## 0.1.20 (16 dic 2026) - límites en porcentaje de cada equipo
- **Ventiladores (laptops Acer):** ya no buscan unos 6000 RPM fijos, que eran el valor de la laptop donde se hicieron las pruebas. La primera vez que Boost los pone en personalizado mide hasta dónde llega cada ventilador en ese equipo (unos 24 segundos al 60 % y al 85 % de potencia, nunca al 100 %) y luego los deja en un 86 % de ese máximo. Si no puede medirlos, los deja en automático. La calibración guardada por versiones anteriores se vuelve a medir una vez.
- **Gráfica NVIDIA:** el freno por calor ya no es 80 °C fijos. Se lee de la gráfica la temperatura a la que ella misma se frena y el freno de Boost queda en un 92 % de ella en laptops (90 % en escritorio). En la laptop de pruebas sigue saliendo 80 °C. Si la gráfica no informa ese dato, se usan 80 °C y 83 °C como antes.
- **Procesador:** "caliente" pasa a ser el 90 % de su temperatura máxima y "fresco" el 80 %. En Intel sigue siendo 90 °C; en AMD, 86 °C. Lo usan el impulso del procesador, el autoajuste y el resumen de cada partida.
- **Game Mode Settings > Equipo y pantallas** muestra estos límites del equipo en porcentaje y, cuando ya se midieron, las RPM máximas de cada ventilador.
- **Claude abierto:** si en *Plan y opciones* está apagado "Cerrar Claude mientras juego", el plan ahora lo dice al aplicar, para que no parezca un fallo.

## 0.1.19 (16 dic 2026) - desinstalar con un botón y avisos de Windows explicados
- **Desinstalar Game Mode Boost** (*Game Mode Settings > Acerca de*): pregunta antes y, en orden, deja la PC como estaba si Boost seguía activo, devuelve si lo eliges los ajustes que cambió en tus juegos, quita sus tareas de Windows y su copia en *Archivos de programa*, quita sus accesos del escritorio y, al cerrar la ventana, borra sus datos y sus propios archivos. Si algo no se puede deshacer (por ejemplo, un juego abierto), se detiene sin borrar nada.
  - Solo borra los archivos que trae el zip. La carpeta misma se borra si queda vacía y se llama como la app, así que nunca borra Descargas ni el Escritorio aunque hayas extraído el zip ahí.
  - No toca MSI Afterburner, RivaTuner, la versión A ni las copias de respaldo que hayas hecho.
- **Ajustes de juegos que se pueden devolver:** desde esta versión, al poner un juego sin bordes o aplicar las sugerencias de Fortnite se anota el valor original de cada ajuste. Lo cambiado con versiones anteriores se saca de la copia más antigua que la app guardó.
- **LEEME:** explica uno por uno los avisos de Windows (desbloquear el zip, "Windows protegió su PC", "Advertencia de seguridad" y el permiso de administrador), qué hacer si el antivirus lo bloquea y cómo desinstalar.
- **Arreglo:** Game Mode Settings ya no se cierra solo a los 4 segundos. La ventanita de carga nueva de la 0.1.18 quedaba como dueña de la ventana principal y, al cerrarse, se la llevaba. Ahora se cierra antes de abrir la principal.
- **Arreglo:** los cuadros de texto de Settings vuelven a usar la letra de ancho fijo (fallaba desde antes y dejaba un error en el registro).
- La ventanita de carga se ensancha si el título no cabe, para pantallas con mucha escala.

## 0.1.18 (16 dic 2026) - se ve mejor, abre más rápido y elige la resolución según tu equipo
- **Game Mode Settings con tema oscuro**, igual que la ventana de Game Mode Boost: cabecera con el nombre, la versión y tu equipo, menú de secciones a la izquierda (Equipo y pantallas, Plan y opciones, Juegos, Registro y autoajuste, Acerca de), textos sobre fondo oscuro con margen y botones planos; la acción principal de cada sección va en verde.
- **Game Mode Boost:** barra de avance bajo la cabecera y "Paso 3 de 12: ..." mientras aplica cada cambio. La barra termina en verde, o en amarillo si algún paso tuvo un aviso.
- **Mientras analiza el equipo** se ve una ventanita "Analizando tu equipo..." en Boost y en Settings (antes no se veía nada esos segundos).
- **Abre y activa más rápido, sin cambiar lo que hace:**
  - Todo el código de Windows se compila una sola vez y se guarda; las veces siguientes solo se carga. Con permisos de administrador solo se usa lo guardado en Archivos de programa. Si algo falla, cada parte se carga como antes.
  - Los discos y las tareas de Windows se leen directo (sin cargar módulos lentos de PowerShell), con el método anterior de respaldo.
  - Los archivos bajados de internet se desbloquean una vez por versión, no en cada arranque, y el permiso guardado se revisa una sola vez.
  - La búsqueda de versión nueva va al final: la PC queda lista sin esperar a internet.
  - Settings busca los juegos al abrir la sección Juegos, no antes de mostrar la ventana.
- **Resoluciones según tu equipo y el juego** (*Settings > Juegos*): ya no es una lista fija de tres. Salen de los modos reales de la pantalla donde juegas (la externa si hay una), con su frecuencia, y se marcan la nativa y la recomendada. La recomendada depende de la gráfica (gama alta: la nativa; media: hasta 1440; entrada: hasta 1080/1200; integrada: 900) y, si el juego de Unreal midió tu equipo, de lo que él recomienda cuando es menor. Debajo dice por qué. Si ya habías elegido una para ese juego, se muestra esa.
- Incluye los cambios de la 0.1.17.

## 0.1.17 (15 dic 2026) - el proceso de cada juego es el juego
- Al buscar el ejecutable de un juego ya no se toman el programa de informes de errores de Unity (UnityCrashHandler), los servidores dedicados (srcds), el auxiliar de Epic (EOSBootstrapper) ni las versiones de prueba (_trial). Antes, Battlefront II salía con su versión de prueba y siete juegos de Unity con su informe de errores.

## 0.1.16 (15 dic 2026) - nombres de juegos corregidos
- Los nombres con símbolos de Steam ya se leen bien: "STAR WARS™ Battlefront™ II" y "HELLDIVERS™ 2" salían con letras raras.
- Un juego de Steam cuyo manifiesto no trae nombre (Alien Swarm: "appid_563560") toma el nombre de su acceso directo, de Windows o de su carpeta.
- La app de EA ya no aparece como si fuera un juego.
- Los juegos que no son de Unreal también tienen su proceso (Battlefront II: starwarsbattlefrontii).

## 0.1.15 (15 dic 2026) - todos los juegos, con su nombre completo, y los mods a salvo
- *Game Mode Settings > Juegos* ya no muestra solo los juegos de Unreal: lista todos los juegos instalados de Epic, Steam, EA app, Ubisoft, GOG, Xbox, Riot y Rockstar. A los de Unreal se les puede elegir la pantalla según Boost; los demás dicen "pantalla: dentro del juego".
- Cada juego aparece con su nombre completo y su tienda, por ejemplo "Phantom Blade Zero (Epic)". El nombre sale del manifiesto de la tienda, del acceso directo del Escritorio o del menú Inicio, de la lista de programas de Windows o del propio ejecutable.
- No muestra las carpetas casi vacías que Steam deja al desinstalar un juego, y un juego instalado en dos discos sale una sola vez.
- Encuentra los ajustes de pantalla en la carpeta del proyecto que tiene el ejecutable (Expedition 33 en "Sandfall", Palworld en "Pal", Dead as Disco en "Pagoda") y reconoce juegos de Unreal con el proyecto una carpeta más adentro (CYGNI).
- **Mods:** Game Mode Boost ya no cierra KYBER Launcher ni Vortex al activar. Ningún lanzador o gestor de mods se cierra (KYBER, Maxima, Vortex, Mod Organizer, r2modman, CurseForge, Frosty y otros), porque pueden estar lanzando el juego, como KYBER con Star Wars Battlefront II. La pestaña Juegos muestra los que encontró.

## 0.1.14 (15 dic 2026) - Fortnite una sola vez en la lista de juegos
- Fortnite salía dos veces en *Game Mode Settings > Juegos*: una de ellas tomaba el desinstalador (UninstallHelper) como si fuera el juego. Ahora cada carpeta da un solo juego y no se cuentan desinstaladores ni lanzadores.
- Fortnite salía sin ajustes aunque los tiene: el ejecutable se llama FortniteClient y los ajustes están en la carpeta FortniteGame. Ahora también busca los ajustes por el nombre de la carpeta que tiene el ejecutable.
- Entre FortniteClient-Win64-Shipping y sus variantes _EAC o _BE, elige el que es el juego de verdad.

## 0.1.13 (15 dic 2026) - juegos instalados después
- *Game Mode Settings > Juegos* busca los juegos de Unreal cada vez que se abre, en las carpetas de Epic y en las bibliotecas de Steam de cada disco. Un juego instalado después de Game Mode Boost aparece solo, y el botón nuevo **Buscar juegos** vuelve a buscar sin cerrar la ventana.
- Reconoce juegos de Unreal cuyo ejecutable no termina en "-Shipping", como Phantom Blade Zero (PBZ.exe), por la carpeta del proyecto.
- Busca el archivo de ajustes también en Mis documentos\My Games, Saved Games y la carpeta WinGDK. Si el juego todavía no lo guardó, aparece en la lista con "(ábrelo una vez)".
- La pestaña Juegos aclara que las sugerencias de gráficos de abajo son solo para Fortnite, y que ningún juego tiene todavía la pantalla según Boost.
- Que Windows vuelva a abrir los widgets al cerrarlos ya no cuenta como aviso.

## 0.1.12 (15 dic 2026) - la tecla Insert del monitor, como la guarda Afterburner
- Game Mode Boost escribía Insert en Afterburner como `0000002Dh`, que para Afterburner es el 0/Ins del teclado numérico (con Bloq Num apagado). Ahora la escribe como `0008002Dh`, igual que cuando se elige Insert desde la ventana de Afterburner. Lo mismo para Inicio, Fin, Re Pág, Av Pág, Supr y / del teclado numérico. Las teclas del teclado numérico, como *, no cambian.
- Al leer la tecla que ya tiene Afterburner, distingue el Insert normal del Ins del teclado numérico.
- Si la tecla del monitor también está puesta en otro atajo de Afterburner (por ejemplo, "bloquear servidor de OSD"), lo avisa al activar y en el registro.
- Game Mode Recovery devuelve el valor exacto que tenía Afterburner.

## 0.1.11 (15 dic 2026) - pantalla del juego según Boost
- En *Game Mode Settings > Juegos*, opción nueva para juegos de Unreal instalados con Epic (por ejemplo, Phantom Blade Zero): **pantalla completa con Boost, sin bordes sin Boost**. Sin Game Mode Boost el juego queda en ventana sin bordes y se ve completo con cualquier pantalla; al activar Boost pasa a pantalla completa a la resolución elegida, y Game Mode Recovery lo devuelve a sin bordes. Antes de cambiar nada guarda una copia de los ajustes del juego. Solo toca los ajustes de pantalla, y el juego debe estar cerrado.

## 0.1.10 (15 dic 2026) - monitor de Afterburner y modo prueba
- Con el permiso guardado, Game Mode Boost abre MSI Afterburner y RivaTuner por fuera de la tarea de Windows, como la versión A, para que la tecla del monitor (Insert) responda en el juego. Si eso falla, los abre de la forma normal y lo anota en el registro.
- El modo prueba (`-Prueba`) ya no escribe ni cierra el diario real: usa su propio archivo. Antes podía dejar un diario falso y Game Mode Boost creía que ya estaba activo.

## 0.1.9 (15 dic 2026) - juegos de Epic con el lanzador nuevo
- La opción **RivaTuner fuera de los juegos de Epic** también encuentra los juegos cuando el lanzador de Epic no deja su lista en ProgramData: busca las carpetas *Epic Games* de cada disco.

## 0.1.8 (15 dic 2026) - logros de Epic
- Game Mode Boost ya no toca los programas de Epic: no baja la prioridad de EpicWebHelper y nunca cierra la superposición de Epic (la que muestra los logros).
- Opción nueva en *Game Mode Settings > Plan*: **RivaTuner fuera de los juegos de Epic**. Lee los juegos instalados desde el lanzador de Epic y apaga RivaTuner solo en ellos. A cambio, en esos juegos no se ven el monitor de Afterburner ni el tope de FPS. Viene apagada; Game Mode Recovery la deshace.
- Para comprobar si la superposición de Epic se dibuja sin esperar un logro: dentro del juego pulsa Shift+F3.
- Como la app cambió, Windows pide el permiso de administrador una vez más.

## 0.1.7 (15 dic 2026) - nombre público
- La app se llama **Game Mode Boost** en GitHub y en la descarga (`GameModeBoost.zip`). La app, sus ventanas, sus archivos y los accesos directos llevan los nombres nuevos: **Game Mode Boost** (activar), **Game Mode Recovery** (antes Restaurar PC) y **Game Mode Settings** (antes Ajustes técnicos). Los accesos de versiones anteriores se renombran solos. Los datos y el permiso guardado no cambian de sitio.
- Como la app cambió, Windows pide el permiso de administrador una vez más.

## 0.1.6 (15 dic 2026) - correcciones tras la cuarta prueba
- La tecla del monitor de Afterburner vuelve a funcionar: RivaTuner se prepara antes de abrir Afterburner. Antes se reiniciaba con Afterburner ya abierto y la tecla dejaba de responder.
- Tecla del monitor elegible en *Ajustes técnicos > Plan*: la que ya tenga Afterburner, o Insert, Inicio, Fin, Re Pág, Av Pág, Pausa, Bloq Despl o las del teclado numérico (* / - +). Modo Juego la pone en Afterburner al activar (si estaba cerrado) y Restaurar PC devuelve la anterior.
- Insert e Inicio se pulsan como teclas extendidas (antes Windows las podía leer como teclas del teclado numérico).
- Iconos del escritorio: al pasar a solo la TV, Modo Juego guarda dónde están y Restaurar PC los devuelve a su sitio cuando vuelven las pantallas.
- Como la app cambió, Windows pide el permiso de administrador una vez más para guardarlo.

## 0.1.5 (15 dic 2026) - correcciones tras la tercera prueba (sin aire acondicionado)
- Al abrir Modo Juego ya no aparece una ventana que se minimiza antes de la lista de cambios. En Windows 11 era Windows Terminal, que no se oculta; ahora los accesos y las tareas abren PowerShell sin consola. Con el permiso ya guardado, pasa directo a la ventana de la lista.
- Los accesos de la 0.1.4 se rehacen solos la primera vez. Como la app cambió, Windows vuelve a pedir el permiso de administrador una vez para guardar las tareas nuevas.
- Logros y avisos de Epic: RivaTuner ya no se engancha a la superposición de Epic mientras juegas (un perfil propio con la detección apagada). Restaurar PC lo quita.

## 0.1.4 (14 dic 2026) - correcciones tras la segunda prueba (sin aire acondicionado) y lo que pasa de la versión A
- **Permiso de administrador una sola vez**: la primera vez Windows lo pide y Modo Juego lo guarda (una tarea de Windows que solo abre Modo Juego y Restaurar PC, con una copia de la app en Archivos de programa). Después ya no aparece la ventana de PowerShell pidiendo permiso. Se quita en *Ajustes técnicos > Acerca de > Quitar el permiso guardado*.
- Accesos directos en el escritorio con icono propio que abren la app sin ventana de consola.
- La ventana de avance ya no se congela en los pasos largos (cerrar programas, ventiladores, Afterburner): se puede mover y minimizar.
- **Límite de la gráfica**: MSI Afterburner borraba el límite al abrirse con su propio perfil. Ahora se pone después de abrir Afterburner y el registrador lo vuelve a poner si la gráfica lo pasa.
- Las partidas con el límite roto no se usan para calibrar, y las calibraciones de versiones anteriores se ignoran (la próxima partida es otra vez la prueba inicial).
- Claude se vuelve a abrir siempre al restaurar, aunque tarde en cerrarse.
- **Turbo apagado de verdad**, como la versión A: procesador al 99 %, sin impulso y modo de energía Equilibrado ("Mejor rendimiento" lo volvía a encender).
- **Ayuda al juego al detectarlo** (nivel 2 o más): le da prioridad alta, en laptops con dos gráficas le pide a Windows la dedicada (desde la próxima vez que se abra) y cierra la tienda que no usa (Epic si juegas en Steam, Steam si juegas en Epic). Restaurar PC lo deshace y vuelve a abrir la tienda.
- Más ajustes de Windows mientras juegas: notificaciones en pausa, modo de juego automático, transparencias y animaciones apagadas, puertos USB sin ahorro de energía, y telemetría y búsqueda de Windows en pausa (si hay permiso de administrador). Restaurar PC lo devuelve todo.
- Registro de la partida con más datos: uso y velocidad del procesador, memoria usada de la gráfica y el límite activo. El resumen no cuenta el primer minuto (cargas), calcula los "1 % bajos" como el promedio del peor 1 % y descarta temperaturas imposibles (más de 110 °C).
- Arreglado: el recorte de memoria de los programas en segundo plano no se aplicaba.

## 0.1.3 (14 dic 2026) - correcciones tras revisar la 0.1.2 en la laptop de prueba
- Lee bien la tecla del monitor de MSI Afterburner (Afterburner la guarda con una "h" al final, por ejemplo 0000006Ah = * del teclado numérico).
- En Duplicar, Windows informa la misma gráfica y resolución para todas las pantallas: ya no adivina de qué gráfica sale cada una ni sugiere cambiar de salida por error.
- Las partidas de versiones anteriores (jugadas sin control de ventiladores ni turbo apagado) ya no bajan el límite de la gráfica: la próxima partida vuelve a ser la prueba inicial.
- Si no hubo dato de temperatura del procesador, dice "sin dato" en vez de 0 °C.

## 0.1.2 (14 dic 2026) - correcciones tras la comparación con la versión A en Phantom Blade Zero
- Salida de video: detecta cada pantalla (de la laptop, HDMI, DisplayPort, USB-C), su resolución, sus Hz actuales y máximos y de qué gráfica sale.
  - Laptop sola: pone su pantalla a la frecuencia máxima.
  - PC de escritorio: pone el monitor a su frecuencia máxima y avisa si el cable va a la placa base en vez de a la tarjeta gráfica.
  - Laptop con TV o monitor en Duplicar: la imagen queda solo en la pantalla externa a su frecuencia máxima (en Duplicar el juego se veía recortado). Si la pantalla no responde, vuelve sola a como estaba. En Extender solo cambia si lo pides en Ajustes técnicos.
  - Restaurar PC devuelve el modo de proyección y las frecuencias de cada pantalla.
- Cierre de programas como en la versión A: unos 50 programas de fondo, navegadores y documentos (sin forzar si hay algo sin guardar), ventanas del Explorador y Claude con sus consolas. Los que se pueden reabrir vuelven a abrirse al restaurar, sin permisos de administrador.
- MSI Afterburner se abre al activar (con su monitor en pantalla y el atajo de tu configuración) y se cierra al restaurar.
- Laptops Acer compatibles con NitroSense: ventiladores a unos 6000 RPM, sin llegar al máximo, y modo Rendimiento. Se devuelven al restaurar.
- En laptops el turbo del procesador se apaga desde la primera vez: calienta mucho y apenas sube los FPS.
- Ventanas nuevas con el estilo de la versión A: avance en vivo, colores ([OK] verde, [!] amarillo, [X] rojo) y cuenta atrás. Ajustes técnicos más grande, con la pestaña "Equipo y pantallas" y opciones para la pantalla externa, cerrar Claude y los ventiladores.
- PowerShell ya no muestra su ventana. Si falta o está bloqueado, los accesos directos explican qué hacer.

## 0.1.1 (13 dic 2026) - correcciones tras la primera prueba en un Windows real
- La velocidad máxima de las gráficas NVIDIA ya no sale de nvidia-smi, que da el límite teórico del chip (3105 MHz en una RTX 4050 Laptop). Ahora usa el boost de fábrica de las laptops RTX 30 y 40 o, si el modelo no está en la tabla, mide la velocidad real en la primera partida y mientras tanto solo usa el freno por calor (baja un 10 %).
- Laptops con dos gráficas: corregida la detección en PowerShell 5.1 y reconocidas las Radeon integradas con "(TM)" en el nombre.
- Sensores: con dos gráficas, Afterburner las llama GPU1 y GPU2; ahora se usa la dedicada. Con NVIDIA, los datos de la gráfica salen siempre de nvidia-smi.
- FPS imposibles de Afterburner (cuando no hay juego) se descartan.
- Con varias pantallas activas, la meta y el tope de FPS usan la más lenta (por ejemplo, la TV a 120 Hz).
- El tope de FPS de RivaTuner pide administrador, porque su perfil está en Archivos de programa.
- Modo Juego ya no cierra la app de Claude.

## 0.1.0 (13 dic 2026) - primera versión de prueba
- Basada en la versión A (laptop Acer Nitro V 15 con RTX 4050), generalizada para cualquier PC con Windows 10 u 11.
- Análisis del equipo y plan adaptado: niveles 1 a 4, nivel recomendado según laptop o escritorio.
- Primera prueba en condiciones normales y aprendizaje de temperaturas; autoajuste opcional del límite de la gráfica.
- Límite de reloj para gráficas NVIDIA como porcentaje de su máximo, con freno por calor sostenido.
- Tope de FPS con RivaTuner igual a los Hz de la pantalla.
- Diario de cambios: Restaurar PC deshace todo, también tras un apagado.
- Detección de MSI Afterburner con oferta de abrir su página oficial.
- Aviso de versión nueva desde GitHub y paquete de registro sin datos personales para reportar errores.
- Sugerencias para Fortnite con copia previa y vuelta atrás.
