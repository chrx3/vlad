# Reglas de diseño de Vlad

Todo cambio visual o de movimiento tiene que cumplirlas. Las marcadas con
**[prueba]** las comprueba `blood test`; las demás se revisan mirando.

## 1. Vidrio y contenido son una sola pieza

- El contenido se ubica desde los bordes de su cuerpo (`spots` en
  `motion.blood`), nunca en coordenadas fijas de la ventana. **[prueba]**
- Aparece mientras el cuerpo crece y se va mientras se encoge. Nada queda
  visible fuera de su vidrio, ni un solo cuadro. **[prueba]**
- Si todavía no hay espacio para algo, espera (`Spots.show`). No se encima, y
  nada queda bajo el notch. **[prueba]**
- Vidrio, color y contenido avanzan en el mismo cuadro: un solo `step` por
  dibujo, dentro de `Native.hold`.
- Los bordes caen en puntos enteros. Entre píxeles titilan.

## 2. Hay dos cuerpos, y se funden

- El **borde** (arriba al centro, o el notch) y la **gota**. Uno nace del otro y
  vuelve a él; nunca se reemplazan de golpe. **[prueba]**
- Unirse: el borde se asoma, la gota pierde color, aparece un cuello de vidrio y
  el borde la absorbe con un pequeño rebote.
- Soltarse: lo mismo al revés. El cuello resiste hasta `TEAR` y se corta.
- El botón, el arrastre y el imán usan ese mismo recorrido.
- Todo recorrido se puede agarrar a medio camino. **[prueba]**
- La barra de filtros también sale del cuerpo y vuelve a entrar en él.

## 3. Legibilidad sobre vidrio transparente

| Elemento | Tratamiento |
|---|---|
| Filtro elegido | Almohadilla: relleno blanco al 34 % sobre la barra |
| Botones y buscador | Almohadilla esmerilada: desenfoque y relleno blanco al 20 % |
| Barra de filtros | Esmerilada y oscurecida (negro al 42 %): lleva palabras |
| Historial | Esmerilado y oscurecido (negro al 42 %) solo detrás; los bordes del vidrio quedan transparentes |
| Tarjetas | Velo blanco al 13 %, y 22 % con el puntero encima |
| Puntero encima de un botón | Velo blanco al 16 % |

- Íconos y textos blancos, sin sombra propia: el contraste lo da lo de atrás.
- Los íconos los dibuja macOS (`icons_of` y `vlad_icons`), en píxeles enteros. Los
  de Blood salen borrosos en pantallas que no son Retina.
- Nunca vidrio sobre vidrio. Encima del vidrio van rellenos y desenfoque.
- El rojo es del cuerpo. No se usa para marcar selección.

## 4. El historial

- Tantas columnas como quepan (tarjetas de 180 pt o más, de 2 a 6), siempre de
  borde a borde; lo último primero y agrupado por día. Las tarjetas no se
  enciman. **[prueba]**
- Las tarjetas se ensanchan con el vidrio mientras crece; el texto no cambia de
  línea. Arriba y abajo se desvanecen, no se cortan.
- Un clic copia y lo dice sobre la misma tarjeta. Nada se mueve bajo el puntero:
  lo copiado sube al abrir otra vez. **[prueba]**
- Mover más de 5 pt con el botón apretado saca la tarjeta: no copia ni despega
  la isla. **[prueba]** Siempre se copia, nunca se mueve, y lo que sale tiene un
  nombre legible.
- Mientras se arrastra, el panel se aparta apenas el puntero sale de él, para
  dejar ver lo de atrás, y el cierre por tiempo espera. **[prueba]**
- Clic derecho o Control-clic abren el menú de la tarjeta. Qué ofrece cada tipo
  lo decide `menu_of`. **[prueba]** Con el menú abierto el panel no se cierra.
- Borrar y fijar aparecen solo con el puntero encima. Lo que borra muchas cosas
  pregunta antes. **[prueba]**
- Borrar se puede deshacer: la pastilla «Borrado · Deshacer» dura 6 s, y del
  disco no sale nada hasta que se va, se borra otra, se cierra el panel o se
  sale. Toda ella deshace y va sobre la franja que se desvanece. **[prueba]**
- Las fijadas van arriba, en «Fijadas», con un alfiler junto a la hora, y la
  limpieza no las toca. El alfiler se dibuja con Blood: los íconos nativos no se
  mueven con las tarjetas. **[prueba]**
- El teclado se toma al abrir con ⌃⌥V o al hacer clic en «Buscar»; al abrir con
  el puntero, no: se puede estar escribiendo en otra app. Al cerrar siempre
  vuelve a la app de antes. **[prueba]** Un clic en otra app cierra el panel.
- Lo que un gestor de contraseñas marca como secreto no se lee ni se guarda.
- Nada se borra solo y nada sale del Mac.
- De una app ignorada no se lee nada: ni su texto ni sus imágenes.
- Si algo no se puede guardar, se dice en el panel y Vlad sigue. Media copia no
  se guarda como si fuera entera. **[prueba]**

### Con el teclado

- Escribir busca de inmediato, sin perder la primera letra. Esc deshace un paso a
  la vez: vista previa, búsqueda, ajustes, selección, panel. **[prueba]**
- La elegida lleva un marco blanco fino y un velo leve, que se deslizan de una
  tarjeta a otra con resortes; con «Reducir movimiento», saltan. Solo existe al
  usar el teclado: mover el puntero no la cambia. **[prueba]**
- Los números de ⌘1 a ⌘9 aparecen solo mientras se mantiene ⌘.

### Vista previa

- La tarjeta crece desde su lugar hasta llenar la zona del mosaico y vuelve a
  él, sin salir del vidrio. **[prueba]**
- Muestra todo el contenido. De un texto enorme, el comienzo (200 KB o 3.000
  líneas), y lo dice; copiar entrega el texto completo. **[prueba]**
- Una imagen nunca se agranda más de un punto por píxel.

## 5. Texto con emojis

- Blood pinta los emojis como siluetas. Una tarjeta que muestra alguno se dibuja
  con CoreText a una imagen (`native/letters.m`), a píxeles exactos.
- Qué dice cada línea y dónde va se decide una sola vez (`text_lines`), para
  Blood y para la imagen: misma fuente, línea base, peso y opacidad.
- Cuentan los emojis a color; no «1», «#», «©», «→» ni las tildes. **[prueba]**

## 6. Ajustes

- Por grupos, cada uno sobre su velo (blanco al 11 %), con filas de 52 puntos:
  nombre y, debajo, qué hace.
- Lo que se activa usa un interruptor: pastilla blanca sobre velo, al 48 %
  encendido y al 14 % apagado. La perilla se desliza con resorte. Lo que no está
  disponible se atenúa y lo explica.
- La página se desplaza como el historial, y se desvanece igual. A 460 de ancho
  ningún texto llega a un control. **[prueba]**
- La versión va al pie, discreta.

## 7. Avisos

- Con el panel cerrado, una copia guardada asoma el borde a medias y lo suelta
  (flotando, un pulso de la gota). Dura menos de un segundo, se puede apagar y
  con «Reducir movimiento» no existe. **[prueba]**
- La bienvenida sale una sola vez, la primera: tres pasos y «Entendido».
  **[prueba]**

## 8. El tamaño

- El panel abierto se tira de los costados, del borde de abajo y de las dos
  esquinas de abajo (8 pt; 20 en las esquinas). La cabecera no: ahí se cierra y
  se despega. La barra de filtros queda fuera de la zona. **[prueba]**
- Acoplado crece parejo desde el centro. Flotando, el lado opuesto y el borde de
  arriba se quedan quietos. **[prueba]**
- De 460×320 (más ancho si el notch lo pide) al menor entre 1240×900 y lo que
  cabe en la pantalla con la barra. Pasado un límite resiste como elástico y
  vuelve; con «Reducir movimiento», tope seco. **[prueba]**
- ⌘+, ⌘- y ⌘0 (con el teclado tomado) y el doble clic en una esquina
  cambian el tamaño con el mismo resorte. **[prueba]**
- Mientras se tira, las tarjetas solo cambian de sitio y se recorta lo visible.
  La primera tarjeta a la vista no se mueve. **[prueba]**
- Se nota con un arco corto dentro de la esquina cercana al puntero, y con las
  flechas del puntero. Nada más.
- La ventana crece en escalones, o al máximo mientras se tira; nunca en cada
  cuadro.

## 9. Lo que se recuerda

- En `ajustes`, dentro de la carpeta del historial: `clave=valor` por línea
  (`ancho`, `alto`, `modo`, `gota_x`, `gota_y`, `latido`, `bienvenida` y un
  `ignorar.<bundle>=<nombre>` por app). Lo que no se entiende se conserva. Se escribe cuando un cambio termina. **[prueba]**
- Los cortes de línea del registro son siempre los de la tarjeta original (172 pt
  de texto). Los de otro ancho se calculan en memoria y no se guardan: así el
  formato no cambia y los historiales viejos se leen igual.
- Lo nuevo del registro va en líneas aparte (`*` fijar, `@` app de una copia),
  que las versiones anteriores se saltan. Una línea a medias se sella antes de
  escribir otra. **[prueba]**

## 10. Accesibilidad

- «Reducir movimiento»: sin rebotes ni estiramientos.
- «Reducir transparencia»: vidrio normal en vez del transparente, y más color.
- «Aumentar contraste»: lo oscurecido detrás de las palabras pasa del 42 % al 80 %.
- VoiceOver: cada control tiene nombre y rol en español, los interruptores dicen
  su estado y los avisos se anuncian sin mover el foco. **[prueba]**

## 11. Buscar en el Mac

- Es el mismo campo «Buscar». El filtro **Mac** muestra la lista completa, por
  grupos (Apps, Ajustes, Carpetas, Documentos, Imágenes, Otros). En **Todo**, con
  2 letras o más, van primero las copias y debajo «En tu Mac» con 6 resultados y
  «Ver N resultados más». En los otros filtros no se busca. **[prueba]**
- Filas, no tarjetas: 44 pt, sin relleno hasta que el puntero está encima (velo
  blanco al 11 %). La elegida lleva el mismo marco que una tarjeta. Van en la
  misma lista que las tarjetas: se desplazan y se desvanecen con ellas.
- Cada fila: el ícono real del archivo (32 pt, lo dibuja macOS), el nombre con lo
  encontrado en negrita sobre un velo, y la carpeta como la nombra el Finder con
  la fecha. De una app la fecha no se muestra.
- ↑ y ↓ pasan de las tarjetas a las filas y vuelven. ⌘1 a ⌘9 siguen siendo de
  las copias. **[prueba]**
- Se abre al soltar; tirar de una fila se lleva el archivo. Un panel de Ajustes
  solo se abre: no se copia, no se arrastra ni tiene vista previa. **[prueba]**
- Los resultados llegan en tandas y no mueven la elección: la fila elegida sigue
  siéndolo aunque cambie de lugar. Una letra nueva la suelta. **[prueba]**
- «Buscando», «sin resultados», «escribe 2 letras» y «Spotlight está desactivado»
  tienen cada uno su texto, en el centro del panel. Con copias a la vista, «Buscando»
  y «Spotlight está desactivado» van debajo de ellas. **[prueba]**
- El orden lo decide `mac_rank`: cómo calza el nombre (entero, comienzo, palabra,
  trozo, letras sueltas; sin mayúsculas ni tildes), y suben las apps, los
  ajustes, lo usado hace poco y las carpetas del usuario; bajan cachés,
  librerías, dependencias y lo oculto. **[prueba]**
- Nada de lo buscado se guarda ni sale del Mac, y Vlad no abre archivos para
  leerlos. La vista rápida solo si se pide.

## De dónde sale

De Apple:

- El vidrio transparente necesita una capa que oscurezca lo de atrás; en
  elementos pequeños, solo donde hace falta.
- No se pone vidrio sobre vidrio, y el tinte se reserva para lo principal.
- El vidrio se transforma; no aparece y desaparece. Los elementos cercanos se
  funden dentro de un mismo contenedor.
- El movimiento es breve, sigue el gesto y se puede interrumpir.

Fuentes: [Materials](https://developer.apple.com/design/human-interface-guidelines/materials),
[Motion](https://developer.apple.com/design/human-interface-guidelines/motion),
[Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons),
[Applying Liquid Glass to custom views](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)
y [Meet Liquid Glass](https://developer.apple.com/videos/play/wwdc2025/219/).

Las medidas exactas (20 %, 30 %, `TEAR`, rebotes, tamaños) y la regla de una almohadilla
por elemento elegido son decisiones de Vlad, no cifras de Apple.
