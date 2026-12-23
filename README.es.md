<p align="center">
  <img src="docs/assets/portada.png" alt="Vlad abierto bajo el notch, con textos e imágenes copiadas en un mosaico" width="860">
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

## Qué hace

- **Historial sin límite** de textos, imágenes, enlaces, colores y archivos, en un mosaico.
- **Todo con el teclado:** Control + Opción + V, escribes para buscar y Enter lo copia.
- **Arrastra una tarjeta** a otra app, al Finder o a la terminal.
- **Vista previa** con la barra espaciadora, y copia el texto que aparece en una imagen.
- **Fija** lo que usas siempre y **deshaz** lo que borraste sin querer.
- **Privado:** todo queda en tu Mac. No guarda lo que los gestores de contraseñas marcan
  como secreto, y puedes ignorar las apps que elijas.
- **Liviano:** pesa 3 MB, y en reposo casi no usa procesador.

| Flotando | Vista previa |
|---|---|
| ![Vlad como panel flotante](docs/assets/flotante.png) | ![Una imagen copiada, en grande](docs/assets/vista.png) |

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

## Atajos

| Acción | Cómo |
|---|---|
| Abrir o cerrar | Control + Opción + V (⌃⌥V), o clic en la isla |
| Copiar de nuevo | Clic en una tarjeta |
| Borrar una copia | ✕, al pasar el puntero; «Deshacer» dura 6 s |
| Fijar o soltar | El alfiler, al pasar el puntero, o clic derecho |
| No guardar lo de una app | Clic derecho en una tarjeta suya; se quita en Ajustes |
| Agrandar el panel | Arrastrar sus esquinas o bordes |
| Ver completa una copia | Clic derecho → Ver |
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
| Fijar o soltar la elegida | ⌘P |
| Deshacer un borrado | ⌘Z |
| Cambiar de filtro | Tab y ⇧Tab |
| Ajustes | ⌘, |
| Tamaño | ⌘+, ⌘- y ⌘0 |
| Volver un paso o cerrar | Esc |
| Cerrar el panel (Vlad sigue abierto) | ⌘W o ⌘Q |

## Bueno saber

- **Tus datos** están en `~/Library/Application Support/Vlad/`, legibles solo por tu
  usuario y **sin cifrar**. El registro de errores está en `~/Library/Logs/Vlad.log`
  (no pasa de 64 KB). Nada sale del Mac.
- **Contraseñas:** solo se saltan las que su app marca como secretas. Una contraseña
  copiada desde otro lugar sí queda guardada.
- **Apps ignoradas:** cuenta la app que está al frente al copiar. Lo que copie una app
  que trabaja por detrás no se distingue.
- **Terminal:** al soltar un texto de varias líneas, la terminal puede ejecutarlo, igual
  que al pegar.
- **Apps que solo aceptan archivos** no reciben un texto arrastrado: cópialo y pégalo.
- **El vidrio** usa una opción de macOS que Apple no documenta, porque la pública empaña
  el fondo. Una actualización del sistema podría cambiar cómo se ve.
- Vlad está solo en español y es una versión temprana.

## Compilar

Está escrito en [Blood](https://github.com/anomalyco/blood), con Objective-C en
`native/` para el vidrio y lo que es propio de macOS. Con Blood en `~/.blood` y las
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

## Licencia

[MIT](LICENSE)
