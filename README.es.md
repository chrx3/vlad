<p align="center">
  <img src="docs/assets/portada.png" alt="Vlad abierto bajo el notch, con tarjetas de textos e imágenes copiadas en filas" width="860">
</p>

<p align="center">
  <a href="https://github.com/chrx3/vlad/releases/latest"><img alt="Versión" src="https://img.shields.io/github/v/release/chrx3/vlad?label=versi%C3%B3n&color=b3161f"></a>
  <img alt="macOS 26 o posterior, Apple Silicon" src="https://img.shields.io/badge/macOS-26%2B%20%C2%B7%20Apple%20Silicon-1f2a37">
  <a href="https://github.com/anomalyco/blood"><img alt="Hecho en Blood" src="https://img.shields.io/badge/hecho%20en-Blood-b3161f"></a>
  <a href="LICENSE"><img alt="Licencia MIT" src="https://img.shields.io/badge/licencia-MIT-1f2a37"></a>
</p>

<p align="center"><a href="https://vlad.chrsx3.com/es/">vlad.chrsx3.com</a> · <a href="README.md">English</a> · <b>Español</b></p>

Vlad guarda cada texto, imagen y archivo que copias, y con un clic lo vuelve a
copiar. Vive en una isla de vidrio fundida con el notch, o flotando donde la dejes.

<p align="center">
  <img src="docs/assets/movimiento.webp" alt="La isla se abre desde el notch, se despega como una gota, se abre flotando y vuelve al borde" width="620">
</p>

<p align="center">
  <img src="docs/assets/lanzador.webp" alt="El lanzador sale del notch como una barra de vidrio, de su extremo nacen tres gotas, y con la primera letra se las bebe y muestra lo que encontró" width="620">
</p>

## Qué hace

- **Historial sin límite** de textos, imágenes, enlaces, colores y archivos, en una cuadrícula
  pareja y con el icono de la app de donde vino cada uno.
- **Todo con el teclado:** Control + Opción + V, escribes para buscar y Enter lo copia.
- **Arrastra una tarjeta** a otra app, al Finder o a la terminal.
- **Vista previa** con la barra espaciadora.
- **Recorta lo que quieras** manteniendo presionado sobre ello, en la vista previa, una captura o la pantalla congelada: cópialo
  como sticker, búscalo o arrástralo fuera, ya sin fondo.
- **El texto de las imágenes** se puede buscar, y también seleccionar sobre la misma imagen.
  Los códigos (QR y de barras) se copian, o se abren después de ver a dónde llevan.
- **Fija** lo que usas siempre y **deshaz** lo que borraste sin querer.
- **Encuentra lo que sea en tu Mac** desde el mismo buscador: apps, carpetas, archivos, lo
  escrito dentro de los documentos y los ajustes del sistema.
- **Lanza lo que sea** con Opción + Espacio: apps, archivos, copias, cálculos, comandos y
  la web, en una barra con tres gotas para los emoji, tus últimos archivos y el historial. Los
  videos y GIF se reproducen junto a la lista.
- **Captura la pantalla** con Control + Opción + S, o solo el texto que se ve: vuela al
  notch, queda ahí un momento para arrastrarla y se guarda en el historial. Si trae texto o
  un código, debajo salen botones para copiar el texto, buscarlo, traducirlo o abrir su enlace.
- **Marca cualquier imagen:** flechas, recuadros, texto, pasos numerados, recorte y un
  tapado que esconde los datos para siempre.
- **Leer la pantalla** con Control + Opción + F: la congela y cualquier texto se
  selecciona como en una página, para copiarlo, buscarlo o traducirlo, abrir sus enlaces y
  códigos QR o copiar un trozo como imagen.
- **Toma un color** de cualquier punto de la pantalla y cópialo como HEX, RGB, HSL o SwiftUI.
- **Notch o píldora:** donde no hay notch dibuja uno, y como píldora se esconde hasta que
  subes el puntero.
- **Convierte archivos** soltándolos en la isla: imágenes, documentos, PDF, tablas, audio
  y video.
- **Mejora una imagen** con un clic derecho: quítale el fondo, ponle un fondo bonito a una
  captura, cámbiale el tamaño o haz que pese menos. El resultado queda listo para pegar.
- **A tu gusto:** color, intensidad, vidrio, tamaño del texto y movimiento, con el cambio a
  la vista.
- **Dicta** en cualquier app con ⌃⌥M: macOS convierte tu voz en texto en tu Mac.
- **En inglés y en español.**
- **Privado:** todo queda en tu Mac. No guarda lo que los gestores de contraseñas marcan
  como secreto, y puedes ignorar las apps que elijas.
- **Al día:** el notch te avisa cuando hay una versión nueva, y con un clic se instala y se
  vuelve a abrir.
- **Liviano:** pesa unos 7 MB, y en reposo casi no usa procesador.

| Flotante | Vista previa |
|---|---|
| ![Vlad como panel flotante](site/media/float-es.webp) | ![Una imagen copiada, en grande, con parte de su texto seleccionado](site/media/peek-es.webp) |
| **Dibujar en una imagen** | **Leer la pantalla** |
| ![Un pedido con una flecha, un cuadro y el número de su tarjeta tapado, en el editor](site/media/edit-es.webp) | ![Texto seleccionado en la pantalla, y lo que se puede hacer con él](site/media/circle-es.webp) |
| **Buscar en tu Mac** | **Convertir** |
| ![Archivos del Mac que calzan con una palabra](site/media/find-es.webp) | ![Los formatos a los que puede pasar una imagen](site/media/convert-es.webp) |

## Instalar

Necesita **macOS 26 o posterior** y un Mac con **Apple Silicon**. No hay versión para Windows.

**Con Homebrew**

```sh
brew tap chrx3/vlad https://github.com/chrx3/vlad
brew install --cask chrx3/vlad/vlad
```

**A mano**

1. Baja el `.dmg` de la [última versión](https://github.com/chrx3/vlad/releases/latest).
2. Ábrelo y arrastra Vlad a Aplicaciones.
3. Abre Vlad. macOS dirá que no pudo verificarlo, porque la app no está notarizada por Apple.
4. Ve a **Ajustes del Sistema → Privacidad y seguridad**, baja hasta Vlad y elige
   **Abrir de todos modos**. Es solo la primera vez.

En vez del paso 4, también puedes quitarle la marca de descarga:

```sh
xattr -dr com.apple.quarantine /Applications/Vlad.app
```

Vlad no aparece en el Dock: búscalo en el borde superior de la pantalla. Si ya está
abierto y lo abres otra vez, muestra su panel. Para que parta solo al encender el Mac,
activa **Abrir al iniciar sesión** en Ajustes (viene apagado).

Vlad parte en inglés. Para verlo en español, elige **Español** en Settings → General.

## Atajos

| Acción | Cómo |
|---|---|
| Abrir Vlad | Clic en la isla: tus últimas copias, el convertidor y todo lo demás. Un clic afuera la cierra |
| Abrir o cerrar el portapapeles | Control + Opción + V (⌃⌥V) |
| Ver la última copia sin abrir | Deja el puntero sobre la isla acoplada |
| Esconder la isla hasta que la necesites | Ajustes → Apariencia → Píldora flotante; sale al acercar el puntero |
| Cambiar un atajo | Ajustes → Atajos: haz clic en él y pulsa el nuevo. Esc lo deja como estaba y Borrar lo quita |
| Oír una gota suave al copiar, abrir o cerrar | Ajustes → General → Sonidos (apagados hasta que los enciendas) |
| Ver las novedades | Tras actualizar, la píldora del panel; después, Ajustes → General → Novedades |
| Ver de nuevo la bienvenida | Ajustes → General → Bienvenida; tiene sonido, y M lo silencia |
| Actualizar | Te avisa el notch: abre el panel y haz clic en **Actualizar**. O en Ajustes → General → Actualizaciones |
| Capturar la pantalla | La cámara de arriba, o Control + Opción + S (⌃⌥S); haz clic en la sección que se ilumina (la rueda la agranda o achica, hasta la pantalla entera), arrastra un área, o Espacio para una ventana. Queda unos segundos colgando del notch: arrástrala adonde quieras, o usa los botones de debajo para su texto y sus enlaces |
| Dibujar en una imagen | El lápiz de la captura que cuelga del notch, o clic derecho en una tarjeta → Editar |
| Hacer una captura más larga que la pantalla | ⌃⌥S y Mayúsculas + clic en una sección, o arrastra con Mayúsculas. Te desplazas tú, arriba o abajo, y haces clic en **Listo** o pulsas Enter |
| Leer la pantalla | Control + Opción + F (⌃⌥F) y selecciona texto como en una página (doble clic una palabra, triple el párrafo, ⌘A todo), o arrastra desde un hueco para tomar una zona. Después Enter o ⌘C copia, S busca, T traduce, I copia la imagen de la zona y O abre el enlace |
| Traducir la pantalla en su lugar | ⌃⌥F y luego T: sin nada seleccionado, toda. Se traduce en tu Mac; T de nuevo muestra el original |
| Traducir más rápido | D mientras traduce, Ajustes › General › Traducción más rápida, o escribe `traducción más rápida` en el lanzador: macOS pide descargar sus idiomas rápidos (macOS 26.4 o posterior) |
| Copiar un color como RGB, HSL o SwiftUI | Clic derecho en su tarjeta → Copiar como |
| Volver al inicio | Los cuatro cuadrados de arriba, o Esc |
| Abrir o cerrar el lanzador | Opción + Espacio (⌥Espacio) |
| Ver todo lo que se puede hacer con una fila del lanzador | ⌘K |
| Poner un temporizador | En el lanzador, `10 min pasta`, `temporizador 5` o `1:30`; el notch cuenta lo que queda y avisa al terminar. `temporizador` lista los que corren |
| Poner un recordatorio | `recuérdame llamar a Ana mañana a las 9`: la fila dice cuándo antes de apretar Enter, hasta a un año, sin permisos ni otra app. `recordatorios` los lista |
| Dictar | Control + Opción + M (⌃⌥M), habla, y otra vez para terminar; o mantenlo mientras hablas. Las palabras salen en el notch y se pegan donde estabas escribiendo. Esc las descarta. macOS las convierte en texto en tu Mac, gratis y sin enviar tu voz a ninguna parte |
| Ver tu próxima reunión | Con el calendario permitido, encabeza el lanzador (pulsa ↓ sin escribir nada): Enter entra a la videollamada y ⌘⏎ copia su enlace. `Mi agenda` lista hoy y mañana, y es lo único que pide permiso |
| Copiar de nuevo | Clic en una tarjeta |
| Borrar una copia | ✕, al pasar el puntero; «Deshacer» dura 6 s |
| Fijar o soltar | El alfiler, al pasar el puntero, o clic derecho |
| No guardar lo de una app | Clic derecho en una tarjeta suya; se quita en Ajustes |
| Agrandar el panel | Arrastrar sus esquinas o bordes |
| Ver completa una copia | Clic derecho → Ver |
| Quitar el fondo de una imagen, agregarle uno, achicarla o comprimirla | Clic derecho → Mejorar imagen |
| Buscar | Clic en «Buscar» |
| Despegar del borde o volver | Arrastrar su parte de arriba |

Al abrir con ⌃⌥V, Vlad toma el teclado. Al abrir con el puntero no lo toma hasta
que haces clic en «Buscar». Al cerrar lo devuelve, así que ⌘V pega donde estabas.

| Con el teclado | Tecla |
|---|---|
| Buscar | Escribir, o ⌘F |
| Elegir una tarjeta | Flechas, Inicio, Fin, RePág y AvPág |
| Copiar la elegida y cerrar | Enter |
| Copiar una de las nueve más recientes a la vista | ⌘1 a ⌘9 (con ⌘ apretado se ven los números) |
| Ver la elegida | Barra espaciadora |
| Pasar a la anterior o siguiente, en la vista | ← y → |
| Borrar la elegida | Retroceso (con el buscador vacío) o ⌘⌫ |
| Copiar la elegida sin cerrar | ⌘C |
| Seleccionar texto de una imagen, en la vista | Arrastrar sobre él, o ⌘A; ⌘C lo copia |
| Fijar o soltar la elegida | ⌘P |
| Dibujar en la imagen elegida | ⌘E |
| Deshacer un borrado | ⌘Z |
| Cambiar de filtro | Tab y ⇧Tab |
| Ajustes | ⌘, |
| Tamaño | ⌘+, ⌘- y ⌘0 |
| Volver un paso o cerrar | Esc |
| Cerrar el panel (Vlad sigue abierto) | ⌘W o ⌘Q |

## El lanzador

Opción + Espacio abre la isla como lanzador: una barra con tres botones al lado, para los
emojis (⌘1), los últimos archivos que usaste (⌘2) y el historial de copias (⌘3); → y ← van a ellos y Enter abre el elegido. Al escribir
crece y muestra los resultados; ↓ muestra las últimas apps que usaste, tres cosas para
probar y los comandos. Escribe `?` para ver todo lo que sabe hacer, por grupos y con
un ejemplo de cada cosa. Escribe y aprieta Enter:

| Lo que escribes | Lo que hace Enter |
|---|---|
| Una app, una carpeta, un archivo o un ajuste del sistema | Lo abre; ⌘Enter lo muestra en el Finder |
| Un cálculo: `12*1,19`, `200+19%`, `raíz de 16`, o una de las preguntas de abajo | Copia el resultado |
| Algo que copiaste | Lo copia de nuevo |
| El nombre de un fragmento tuyo, o su principio | Copia su texto, con lo que lleva entre llaves ya puesto |
| `nota comprar pan` · `notas` | Guarda una nota; las muestra, y lo que escribas después las filtra. ⌘K edita, fija o borra una. Texto simple, solo en tu Mac |
| Un resultado, una copia, un emoji, un color, un fragmento o una nota, con ⌘Enter | Lo copia, cierra y lo pega en la app en la que estabas (necesita Accesibilidad) |
| Una dirección web: `github.com` | La abre en tu navegador |
| `:fuego` o `:fire` | Muestra los emojis y símbolos (`→`, `⌘`, `€`) en una cuadrícula para copiar uno; `:` solo los muestra todos por grupo. Una palabra suelta muestra unos pocos bajo lo demás |
| ⌘K sobre un emoji de personas o manos › Tono de piel… | Elige un tono para todos, y se recuerda |
| Un color: `#FF5733`, `#f53`, `rgb(255, 87, 51)`, `hsl(11, 100%, 60%)` | Lo muestra y lo copia como HEX, RGB, HSL o SwiftUI |
| Capturar un área, Capturar toda la pantalla, Copiar texto de la pantalla, Tomar un color | Lo deja en el portapapeles y en el historial |
| Leer la pantalla | Congela la pantalla para seleccionar cualquier texto que haya en ella |
| Cambiar de ventana | Muestra las ventanas abiertas; escribe para filtrar y Enter va a una. Pide Accesibilidad |
| Buscar en los menús | Muestra los menús de la app de delante; Enter ejecuta uno. Pide Accesibilidad |
| El nombre de uno de tus atajos de Apple | Lo ejecuta en segundo plano; ⌘K también lo abre en Atajos |
| `cerrar chrome`, `cerrar`, `cerrar todas` | Pide a la app que se cierre, lista las abiertas o las cierra todas (dos veces). ⌘K fuerza el cierre, preguntando dos veces |
| `procesos`, `procesos node`, `puerto 3000`, `puertos` | Lista tus procesos por uso del procesador, o dice quién escucha en un puerto. Enter termina uno, preguntando dos veces (a una app del Dock se le pide que se cierre); si a los 5 s sigue, se puede forzar. ⌘K copia su número o su ruta. Lo que es del sistema solo se muestra |
| `desinstalar foo` | Lista la app y sus restos, con su tamaño, y mueve a la Papelera lo que dejes en la lista (dos veces). También en ⌘K sobre una app |
| Bloquear pantalla, Apagar pantalla, Poner en reposo, Historial de copias, Ajustes de Vlad | Lo ejecuta |
| Un atajo y palabras: `gh vlad`, `yt lofi` | Las busca en ese sitio |
| Cualquier otra cosa | **Usar “…” con**, al final de la lista: Google, YouTube, Google Maps, Wikipedia o el Diccionario de tu Mac |
| `silencio`, `volumen 50`, `micrófono`, `modo oscuro`, `ocultos`, `expulsar`, `papelera`, `protector`, `ocultar` | El sonido, el micrófono, claro u oscuro, los archivos ocultos del Finder, los discos externos, la Papelera, el protector de pantalla y las demás apps |
| `ventana`, `mitad izquierda`, `cuarto`, `tercio`, `maximizar`, `centrar`, `pantalla siguiente`, `restaurar` | Mueve y cambia el tamaño de la ventana de delante: mitades, cuartos, tercios y dos tercios, maximizar, casi maximizar, centrar, pasar a la pantalla siguiente o dejarla como estaba |
| ⌃⌥ y ←, →, ↑, ↓, Enter, C, U, I, J, K, D, G, T, N o Borrar, con **Ajustes → General → Mover ventanas con el teclado** activado | Lo mismo sin abrir el lanzador: las cuatro mitades, maximizar, centrar, los cuatro cuartos, los tres tercios, la pantalla siguiente y dejarla como estaba. Pide Accesibilidad |
| `despierto` o `café` | Mantiene despiertos el Mac y su pantalla 1 hora, 4 horas o hasta que lo detengas |
| `reiniciar`, `apagar`, `cerrar sesión` | Te pide Enter otra vez; cualquier otra tecla lo cancela |
| Cualquier otra cosa | La busca en Google, siempre en la última fila |

**Ajustes → General → Enter en el lanzador** elige qué hace Enter con lo que es texto (un
resultado, una copia, un emoji, un color, un fragmento o una nota): **Copiar**, como viene, o
**Pegar**, y entonces ⌘Enter copia.

Los **fragmentos** son textos tuyos que encuentras por un nombre. En una copia de texto, ⌘K
tiene **Guardar como fragmento…**: escribe un nombre y aprieta Enter. Al escribir
`fragmento` salen todos; ⌘K edita el texto o el nombre de uno, o lo borra. En un fragmento, `{fecha}`, `{hora}` y
`{portapapeles}` (el último texto copiado) se ponen al usarlo; lo demás entre llaves queda
igual. Hasta 200, de hasta 10.000 caracteres, guardados solo en tu Mac. Nada se expande
mientras escribes en otras apps: Vlad nunca escucha el teclado.

↑ y ↓ (o Tab) eligen, ⌘1 a ⌘9 abren una de las que están a la vista, ⌘Y es la vista
rápida (o haz clic en la imagen junto a la lista, donde los videos y GIF ya se mueven, sin sonido), ⌘⌥C copia la ruta y Esc borra el texto y después cierra. ⌘C copia la fila elegida
y deja el panel abierto: el archivo o la app, el resultado de un cálculo, una copia, o la
dirección de un sitio o de una búsqueda (con texto seleccionado en el campo, ese texto).
⌃⌥V pasa del lanzador al historial.

⌘K muestra todo lo que puedes hacer con la fila elegida; escribe para filtrar y Esc vuelve.
⌘⇧F deja una app, una carpeta, un archivo, un ajuste o un comando en **Favoritos**, arriba
del lanzador vacío; ⌥⌘↑ y ⌥⌘↓ los ordenan. Desde ⌘K también le pones un alias, un nombre
corto que, escrito entero, la deja siempre primera.

La calculadora también responde, en español o en inglés y sin enviar nada:

| Lo que pides | Por ejemplo |
|---|---|
| Unidades (longitud, peso, temperatura, volumen, superficie, velocidad, tiempo, datos, px y rem) | `10 ft en m`, `72 f a c`, `1,5 GB en MB`, `24 px en rem` |
| Porcentajes | `20% de descuento en 80`, `15% de propina en 80`, `52 es qué % de 900` |
| Raíces, redondeo, π y otras bases | `raíz de 16`, `redondear 3,7`, `2*pi`, `255 en hex`, `0xff en decimal` |
| Fechas | `hoy + 45 días`, `días hasta 31 mar`, `días entre 1 ene y 15 mar`, `próximo viernes`, `en 3 semanas`, `fin de mes`, `qué semana es`, `hoy + 10 días hábiles` |
| La hora en otro lugar | `hora en Tokio`, `17:00 Londres en Santiago` |

**Atajos web.** Vlad trae `g` Google, `yt` YouTube, `gh` GitHub, `w` Wikipedia, `maps`
Google Maps, `tr` Traductor de Google, `ddg` DuckDuckGo y `so` Stack Overflow. Crea los tuyos
escribiendo una palabra, un espacio y una dirección con `{}` donde van las palabras, como
`mdn https://developer.mozilla.org/es/search?q={}`, y aprieta Enter; sin `{}` la palabra abre
esa dirección. Para borrar uno, clic derecho en su fila. Se quedan en tu Mac, y nada de lo que
escribes se envía hasta que ejecutas una fila web.

Estos comandos de más solo salen al escribir. Ninguno borra nada y al expulsar nunca se
tocan los discos internos ni los de red. Cambiar entre claro y oscuro pide la primera vez
el permiso de Automatización. No hay reproducir, pausar ni saltar de canción: macOS no
ofrece una forma fiable de hacerlo sin más permisos. Mover ventanas necesita que permitas a
Vlad en Accesibilidad; lo pide la primera vez que eliges uno de esos comandos.

Aprende de ti: lo que eliges después de escribir algo sale primero la próxima vez. En
**Ajustes → General** lo olvidas todo con un botón, y ahí también eliges otro atajo:
Espacio con ⌥, ⌥⇧, ⌃⌥ o ⌘, o ninguno. Si macOS u otra app ya lo usa, te lo dice.

## Dibujar en una imagen

Cada herramienta tiene su letra: flecha (A), rectángulo (R), lápiz (P), resaltador (H),
texto (T), pasos numerados (N), tapar (C) y recortar (X). Con ⇧ la línea sale derecha y el
rectángulo, cuadrado. Haz clic en una marca para moverla, cambiarle el tamaño o el color, o
borrarla con Retroceso, y doble clic en un texto para volver a escribirlo.

Pellizca, o desplázate con ⌘, para verla de más cerca; ⌘+ y ⌘− hacen lo mismo, y ⌘0 vuelve a
mostrarla entera. Desplázate para recorrerla, o arrástrala con la barra espaciadora pulsada.

La varita (I) mejora la imagen entera: quítale el fondo, ponle uno detrás o haz que salga
más chica. Cada opción se ve al instante y reemplaza a la anterior.

Enter deja el resultado en el portapapeles y en el historial como una copia nueva; la
original queda como estaba. ⌘S lo guarda en un archivo, y también puedes arrastrarlo directo
a otra app. Esc cierra, y pregunta antes si vas a perder algo; salir de Vlad, también.

Lo que tapas se reemplaza por un color sólido en la imagen misma, así que nadie puede
recuperarlo de lo que compartes. La original, sin tapar, sigue en tu historial: bórrala ahí
si hace falta.

## Buscar en el Mac

Escribe dos letras o más. **Todo** muestra primero tus copias y debajo lo mejor de tu Mac;
el filtro **Mac** muestra la lista completa, por grupos. Desde la tercera letra también
busca dentro de los documentos.

| Con un resultado elegido | Tecla o gesto |
|---|---|
| Abrir | Enter o clic |
| Vista rápida | Barra espaciadora |
| Mostrar en el Finder | ⌘Enter |
| Copiar el archivo | ⌘C |
| Copiar la ruta | ⌘⌥C |
| Llevarlo a otra app | Arrastrarlo |
| Todo lo anterior | Clic derecho |

Vlad no arma un índice propio: le pregunta a Spotlight. Por eso es liviano, y tiene sus
mismos límites: no aparecen los archivos ocultos, `/opt` (Homebrew), `/private`, el
interior de las apps ni lo que excluyas de Spotlight. Si faltan archivos recientes,
`mdutil -s /` dice cómo está el índice. macOS puede preguntar antes de dejarlo ver
Escritorio, Documentos o Descargas. Lo que buscas aquí no se guarda ni
sale del Mac. El lanzador guarda, en tu Mac, lo que escribiste antes de abrir algo, y solo
lo manda afuera si eliges la fila que busca en la web o la que abre una dirección.

## Convertir archivos

Suelta uno o varios archivos sobre la isla y elige un formato. También puedes arrastrar una tarjeta o una
captura de Vlad hasta **Suelta para convertir**, o hacer clic derecho en una tarjeta y entrar en **Convertir a**. **Historial** muestra lo que ya convertiste: haz clic en una fila para ver el
archivo en el Finder, o arrástralo. La lista, con los nombres y las rutas, se queda en tu Mac.

| De | A |
|---|---|
| PNG, JPG, HEIC, TIFF, GIF, BMP, WebP, AVIF, SVG, RAW, ICNS, ICO, PSD, TGA, EXR | PNG, JPG, HEIC, TIFF, GIF, BMP, PDF, ICNS, AVIF, JPEG 2000, PSD, ICO, TGA; varias imágenes, a un solo PDF o a un PPTX con una por lámina |
| TXT, Markdown, RTF, RTFD, DOC, DOCX, ODT, HTML, webarchive | Entre sí, y a PDF por páginas |
| PDF | TXT, PNG y JPG por página, DOCX y RTF (solo el texto), PPTX (cada página como imagen); varios, a uno solo |
| CSV, TSV, JSON | Entre sí, a tabla HTML y a XLSX |
| XLSX | CSV y JSON, uno por hoja (solo los datos) |
| PPTX | TXT y Markdown (solo el texto) |
| Audio | M4A, WAV, AIFF, CAF |
| Video | MOV, MP4, M4V y su audio |

Lo que se pierde aparece escrito bajo cada formato. En DOC y DOCX, las listas, los enlaces
y las tablas quedan como texto. El resultado queda junto al original, o en Descargas si ahí
no se puede escribir, y nunca se sobrescribe nada. Si tienes `ffmpeg`, `pandoc` o
LibreOffice, aparecen además sus formatos: con `ffmpeg`, un MP4 más liviano (HEVC), Opus o
un GIF como MP4. Vlad no instala nada. Todo ocurre en tu Mac.
Sin LibreOffice, los archivos de Word y PowerPoint pasan a un PDF fiel con Pages y Keynote,
si los tienes: Vlad abre ahí una copia y la cierra al terminar. La primera vez, macOS
pregunta si Vlad puede controlarlos.
Un TIFF de varias páginas da una imagen por página, en una carpeta, como un PDF.

## Bueno saber

- **Tus datos** están en `~/Library/Application Support/Vlad/`, legibles solo por tu
  usuario y **sin cifrar**. El registro de errores está en `~/Library/Logs/Vlad.log`
  (no pasa de 64 KB). Nada tuyo sale del Mac, salvo lo que elijas buscar,
  traducir o abrir en la web.
- **Actualizaciones:** al abrir y una vez al día, Vlad le pregunta a GitHub cuál es la
  última versión. La pregunta no lleva nada tuyo ni de tus copias; GitHub ve lo que ve
  cualquier servidor web, como tu dirección IP. En **Ajustes → General** lo puedes apagar.
  No se instala nada hasta que haces clic. Mientras Vlad no esté firmado con una cuenta de
  Apple, macOS puede volver a pedir el permiso de grabar la pantalla tras actualizar.
- **El texto de tus imágenes** se lee en tu Mac y queda junto a lo demás. En
  **Ajustes → Historial** lo puedes apagar, y entonces también se olvida lo ya leído.
- **Contraseñas:** solo se saltan las que su app marca como secretas. Una contraseña
  copiada desde otro lugar sí queda guardada.
- **Apps ignoradas:** cuenta la app que está al frente al copiar. Lo que copie una app
  que trabaja por detrás no se distingue.
- **Terminal:** al soltar un texto de varias líneas, la terminal puede ejecutarlo, igual
  que al pegar.
- **Apps que solo aceptan archivos** no reciben un texto arrastrado: cópialo y pégalo.
- **El vidrio** usa una opción de macOS que Apple no documenta, porque la pública empaña
  el fondo. Una actualización del sistema podría cambiar cómo se ve.
- Es una versión temprana.

## Compilar

Está escrito en [Blood](https://github.com/anomalyco/blood), con Objective-C en
`native/` para el vidrio y lo que es propio de macOS, y un archivo de Swift para el dictado. Con Blood en `~/.blood` y las
herramientas de Xcode:

```sh
sh tools/app.sh          # arma build/Vlad.app, firmado ad hoc
sh tools/dmg.sh          # y además el .dmg
blood check && blood test
sh tools/check.sh        # el lado nativo, con un portapapeles privado
```

Para firmar con una identidad propia:
`VLAD_SIGN="Apple Development: …" sh tools/app.sh`. Con la firma ad hoc, macOS puede
volver a pedir permisos después de cada compilación.

El ícono ya viene hecho en `tools/Vlad.icns`; si cambias `tools/icon.m`,
`sh tools/icon.sh` lo dibuja de nuevo. Antes de tocar la interfaz, lee
[`DESIGN.md`](DESIGN.md).

| Variable para probar | Efecto |
|---|---|
| `VLAD_HOME` | Otra carpeta para el historial |
| `VLAD_BOARD` | Un portapapeles privado con ese nombre |
| `VLAD_FLOAT` | Parte flotando |
| `VLAD_SHOTS` | Dibuja PNG en esa carpeta, sin ventana |
| `VLAD_UPDATE_FROM` | Una dirección o carpeta `file://` con un `vlad.rb` y su `.dmg`, en lugar de GitHub. Con `VLAD_HOME` y sin esta, no busca actualizaciones por su cuenta |
| `VLAD_DOWNLOADS` | Otra carpeta en lugar de Descargas para lo convertido |

## Licencia

[MIT](LICENSE). Los nombres de la mayoría de los emojis son de Unicode: [su licencia](LICENSE-UNICODE).
