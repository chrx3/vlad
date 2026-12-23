# Vlad

Historial del portapapeles para macOS. Vive como una isla de vidrio en el borde
superior (o fundida con el notch), o flotando donde la dejes. Guarda cada texto,
imagen y archivo que copias, y con un clic lo vuelve a copiar. El mismo campo
«Buscar» encuentra además apps, carpetas, archivos y ajustes del Mac.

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

## Buscar en el Mac

Escribe 2 letras o más. En **Todo** salen primero tus copias y debajo «En tu Mac»
con lo mejor; el filtro **Mac** muestra la lista completa, por grupos. Con más de
2 letras también busca dentro de los documentos.

| Con un resultado elegido | Tecla o gesto |
|---|---|
| Abrir | Enter o clic |
| Vista rápida | Barra espaciadora |
| Mostrar en el Finder | ⌘Enter |
| Copiar el archivo | ⌘C |
| Copiar la ruta | ⌘⌥C |
| Llevarlo a otra app | Arrastrarlo |
| Todo lo anterior | Clic derecho |

Lo que copias desde un resultado no entra al historial. Los paneles de Ajustes
del Sistema solo se abren.

Vlad no arma un índice propio: le pregunta a Spotlight, el de macOS, y por eso
casi no gasta memoria ni batería. Tiene sus límites:

- **No aparecen** los archivos y carpetas ocultos (`~/.config`, `~/.claude`,
  `~/.npm`…), `/opt` (Homebrew), `/private` (incluido `/tmp`), los archivos del
  sistema, lo que hay dentro de una app ni lo que excluyas en Ajustes del
  Sistema › Spotlight. Los `node_modules` de tus carpetas sí, pero van al final.
- El **contenido** y las letras sueltas (`ifnl` para «Informe final») se buscan
  solo en tu carpeta de inicio.
- Con Spotlight desactivado quedan las apps y los ajustes, y el panel lo dice.
- Si el índice está al día depende de macOS. `mdutil -s /` dice su estado; si
  responde «Index is read-only» (puede pasar con el disco lleno), los archivos
  nuevos no aparecen hasta que vuelva a indexar.

Vlad no pide Acceso total al disco. macOS puede preguntar, la primera vez, si lo
dejas ver Escritorio, Documentos o Descargas; si dices que no, o sin ese
permiso, lo de esas carpetas puede faltar. Se cambia en Ajustes del Sistema ›
Privacidad y seguridad › Archivos y carpetas.

Lo que buscas no se guarda ni sale del Mac, y Vlad no abre ningún archivo para
leerlo: el contenido lo conoce Spotlight.

## Dónde quedan los datos

- Historial e imágenes: `~/Library/Application Support/Vlad/`, legible solo por tu
  usuario. Nada sale del Mac.
- Registro de errores de la app: `~/Library/Logs/Vlad.log` (no pasa de 64 KB).

## Pruebas

```sh
blood test               # la lógica y la vista, sin ventana
sh tools/check.sh        # el lado nativo, con un portapapeles privado, y la búsqueda
```

## Variables para probar

| Variable | Efecto |
|---|---|
| `VLAD_HOME` | Otra carpeta para el historial |
| `VLAD_BOARD` | Un portapapeles privado con ese nombre |
| `VLAD_FLOAT` | Parte flotando |
| `VLAD_SHOTS` | Dibuja PNG en esa carpeta, sin ventana |
