# Vlad

Historial del portapapeles para macOS. Vive como una isla de vidrio en el borde
superior (o fundida con el notch), o flotando donde la dejes. Guarda cada texto,
imagen y archivo que copias, y con un clic lo vuelve a copiar. También convierte
archivos a otros formatos.

Necesita macOS 26 o posterior. Está escrito en Blood, con un poco de
Objective-C en `native/`.

## Compilar

Con Blood en `~/.blood` y las herramientas de Xcode:

```sh
sh tools/app.sh          # arma build/Vlad.app, firmado ad hoc
blood check && blood test
```

Para firmar con una identidad propia:
`VLAD_SIGN="Apple Development: …" sh tools/app.sh`.
El ícono ya viene hecho en `tools/Vlad.icns`; si cambias `tools/icon.m`,
`sh tools/icon.sh` lo dibuja de nuevo.

## Instalar

```sh
ditto build/Vlad.app /Applications/Vlad.app
open /Applications/Vlad.app
```

Vlad no aparece en el Dock. Si ya está abierto y lo abres otra vez, muestra su
panel. Para que parta solo al encender el Mac, activa **Abrir al iniciar sesión**
en Ajustes (viene apagado). Con la firma ad hoc, macOS puede volver a pedir
permisos después de cada compilación.

## Atajos

| Acción | Cómo |
|---|---|
| Abrir o cerrar | ⌃⌥V, o clic en la isla |
| Copiar de nuevo | Clic en una tarjeta |
| Borrar una copia | ✕, al pasar el puntero; «Deshacer» dura 6 s |
| Fijar o soltar | El alfiler, al pasar el puntero, o clic derecho |
| No guardar lo de una app | Clic derecho en una tarjeta suya; se quita en Ajustes |
| Agrandar el panel | Arrastrar sus esquinas o bordes |
| Ver completa una copia | Clic derecho → Ver |
| Buscar | Clic en «Buscar» |
| Despegar del borde o volver | Arrastrar su parte de arriba |

Cuando entra una copia con el panel cerrado, la isla se asoma apenas; se apaga en
Ajustes (**Latido al guardar**). Las copias fijadas quedan arriba y la limpieza de
imágenes antiguas no las borra. Qué app se ignora lo decide la que está al frente
al copiar: lo que copie una app que trabaja por detrás no se distingue.

Al abrir con ⌃⌥V, Vlad toma el teclado. Al abrir con el puntero no lo toma hasta
que haces clic en «Buscar». Al cerrar lo devuelve, así que ⌘V pega al tiro.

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
| Fijar o soltar la elegida | ⌘P |
| Deshacer un borrado | ⌘Z |
| Cambiar de filtro | Tab y ⇧Tab |
| Ajustes | ⌘, |
| Tamaño | ⌘+, ⌘- y ⌘0 |
| Volver un paso o cerrar | Esc |
| Cerrar el panel (Vlad sigue abierto) | ⌘W o ⌘Q |

## Convertir archivos

Suelta uno o varios archivos sobre la isla y elige un formato, o haz clic derecho
en una tarjeta de imagen, archivo o texto y entra en **Convertir a**.

| De | A |
|---|---|
| PNG, JPG, HEIC, TIFF, GIF, BMP, WebP, AVIF, SVG, RAW, ICNS, ICO, PSD, TGA, EXR | PNG, JPG, HEIC, TIFF, GIF, BMP, PDF, ICNS, AVIF, JPEG 2000, PSD, ICO, TGA; varias imágenes, a un solo PDF |
| TXT, Markdown, RTF, RTFD, DOC, DOCX, ODT, HTML, webarchive | Entre sí y a PDF paginado (carta o A4 según la región) |
| PDF | TXT, PNG y JPG por página, DOCX y RTF (solo el texto) |
| CSV, TSV, JSON | Entre sí y a tabla HTML |
| Audio | M4A, WAV, AIFF, CAF |
| Video | MOV, MP4, M4V y su audio |

Lo que pierde algo lo dice bajo el formato («Solo el texto», «Sin imágenes»,
«Fondo blanco»…). Word, tal como lo escribe macOS, no guarda listas, enlaces ni
tablas: al convertir a DOC o DOCX quedan escritos como texto («Formato básico»).

El resultado queda junto al original, o en Descargas si ahí no se puede escribir
o si era una copia sin carpeta propia. Nunca se sobrescribe nada: si el nombre
está tomado se agrega un número. Desde «Listo» se muestra en el Finder o se
arrastra a otra app.

Si ya tienes `ffmpeg`, `pandoc` o LibreOffice instalados (en Homebrew,
`/usr/local`, MacPorts o Aplicaciones), aparecen además sus formatos, marcados
con el nombre del programa. Vlad no instala nada. Todo se convierte en el Mac.

## Dónde quedan los datos

- Historial e imágenes: `~/Library/Application Support/Vlad/`, legible solo por tu
  usuario. Nada sale del Mac.
- Registro de errores de la app: `~/Library/Logs/Vlad.log` (no pasa de 64 KB).

## Pruebas

```sh
blood test               # la lógica y la vista, sin ventana
sh tools/check.sh        # el lado nativo: portapapeles privado y conversiones
```

## Variables para probar

| Variable | Efecto |
|---|---|
| `VLAD_HOME` | Otra carpeta para el historial |
| `VLAD_BOARD` | Un portapapeles privado con ese nombre |
| `VLAD_FLOAT` | Parte flotando |
| `VLAD_SHOTS` | Dibuja PNG en esa carpeta, sin ventana |
| `VLAD_DOWNLOADS` | Otra carpeta en lugar de Descargas para lo convertido |
