# Trailer de Tumble Rush

Trailer de 42,1 s con captura real del juego, música cinematográfica y montaje
fuera del repositorio, pensado para la ficha del proyecto.

## Entrega

| Archivo | Qué es |
| --- | --- |
| `proyecto/exports/trailer/TumbleRush_trailer_1080p.mp4` | Trailer: 1920×1080, 30 fps, 42,1 s, H.264 High + AAC 48 kHz estéreo. |
| `proyecto/exports/trailer/TumbleRush_thumbnail_1280x720.png` | Miniatura con el logotipo, 1280×720. |
| `proyecto/exports/trailer/audio/trailer_bed.mp3` | Música del trailer ya recortada y con fundidos. |
| `proyecto/exports/trailer/audio/victory_close.mp3` | Sting de victoria de 5 s para el cierre. |

El vídeo viaja por Git LFS. El README enlaza al adjunto `TumbleRush_trailer_1080p.mp4`
del release v1.0.0: al regenerar el trailer hay que sustituir ese adjunto.

## Guion

| Tiempo | Plano | Qué enseña |
| --- | --- | --- |
| 0–1,8 s | Entrada | Negro, línea de acento y «Corre. Cae. Vuelve a levantarte.» con fundido. |
| 1,8–5,8 s | Parrilla de torneo | Pivot Push, 23 bots en la salida y cuenta atrás. Rótulo: «5 circuitos». |
| 5,8–9,8 s | Pivot Push | La barra rosa del barrido cruza el cuadro y los bots saltan. Rótulo: «23 rivales». |
| 9,8–13,8 s | Pivot Push | Los péndulos naranjas oscilan sobre la pasarela y los bots pasan por debajo. Rótulo: «Pivot Push», con 368 m y 9 checkpoints. |
| 13,8–17,8 s | Spin Go Round | Cámara pegada a dos bots que esquivan las barras giratorias rosa y amarilla. Rótulo: «Spin Go Round», con 339 m y 10 checkpoints. |
| 17,8–21,8 s | Spin Go Round | Crumble: cámara elevada sobre el puente de losas; un bot pisa, las losas caen y queda el hueco. Sin rótulo. |
| 21,8–25,9 s | Glacier Gallop | Bots corriendo por el hielo entre muros de témpano y pinchos. Rótulo: «Glacier Gallop», con 367 m y 9 checkpoints. |
| 25,9–29,4 s | Abyss Run | Cámara sumergida: medusa, aro de impulso y bots nadando. Rótulo: «Abyss Run», con 428 m y 6 checkpoints. |
| 29,4–33,5 s | Lava Vortex | Cámara pegada a los bots: el géiser estalla a su paso y una barra rosa cruza el puente. Rótulo: «Lava Vortex», con 510 m y 0 checkpoints. |
| 33,5–37,1 s | Multijugador LAN | Panel LAN con una sala real de cuatro jugadores, la IP del anfitrión y «Iniciar torneo», con zoom lento y la leyenda «Juega con tus amigos». |
| 37,1–42,1 s | Cierre | Plano héroe del corredor en la peana: la cámara se acerca, cambia de skin cada 22 frames y entra el título «Tumble Rush» sobre un sting de victoria; fundido a negro. |

La entrada de texto va sobre negro y da paso directo a la parrilla, sin lobby ni
panel de personajes. Cada circuito lleva su rótulo con la distancia y los
checkpoints, en el mismo formato que la presentación. En el cierre se ven seis
skins: Chef, Cowboy, Ninja, Pirata, Vikingo y Caballero. El panel LAN se disuelve
en el plano del corredor y el título se apaga a la vez que el fundido final. Un
viñeteado suave cubre todo el vídeo.

## Herramientas

| Herramienta | Uso |
| --- | --- |
| Godot 4.7.2 (`.tools/`) | Captura del juego a 30 fps con cámaras propias. |
| FilmCraft | Montaje, música, SFX, rótulos, fundidos y exportación H.264 + AAC. |
| PhotoCraft | Miniatura a 1280×720 desde el logotipo. |
| Pillow | Dibuja los rótulos y el viñeteado en PNG con Lilita One. |

## Música y sonido

- Pista: **Generic Trailer Music**, de Emma_MA, publicada en
  [OpenGameArt](https://opengameart.org/content/generic-trailer-music) como
  CC0 (dominio público, sin atribución obligatoria).
- Se usa el tramo 84–126,2 s, con fundido de entrada de 0,6 s y de salida de
  1,7 s.
- El resultado está en `exports/trailer/audio/trailer_bed.mp3` y se le baja
  −3 dB en el montaje para dejar margen a los SFX.
- El cierre lleva un sting de `audio/music/victory.mp3` (5 s, fundido final),
  a −12 dB. El panel de resultados ya no está en el vídeo, así que la victoria
  suena bajo el plano del corredor.
- SFX del juego en A3: cuenta atrás, impacto, viento, seis `whoosh` y meta,
  con ganancias de −7 a −20 dB.

## Regenerar

Todo se lanza desde `proyecto/` y escribe en la carpeta temporal del sistema,
nunca dentro del repo.

### 1. Captura

```bash
../.tools/Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1920x1080 \
  --fixed-fps 30 -s res://tools/trailer_capture.gd
```

- Se abre una ventana del juego. No toques el teclado ni el ratón: algunos
  planos mueven la cámara y otros esperan a los bots.
- Guarda JPEG en `%TEMP%\tumble_trailer\frames` (`03_grid_0000.jpg`, …) y un
  `manifest.json`. Tarda unos 10–15 minutos.
- El viewport real sale a 2880×1620 (Windows al 150 %); FilmCraft lo baja a
  1920×1080 al exportar, así que el plano queda con sobremuestreo.
- Usa un perfil aislado (`user://profile.trailer.json`) y marca el tutorial como
  visto, así que no toca la partida del jugador.

El plano LAN (`11_lan`) necesita invitados: el proceso de captura abre una sala
en el puerto 7801 y espera a cuatro jugadores. Antes de lanzar la captura, en
otra terminal:

```bash
../.tools/Godot_v4.7.2-stable_win64_console.exe --headless --path . \
  -s res://tools/lan_guest.gd -- --name=Marta --character=cowboy
```

Repite con `Diego/pirata` y `Lucia/vikingo`. Los invitados reintentan la
conexión durante 25 s y salen solos. Si faltan jugadores, el plano se graba con
los que haya.

Para repetir solo algunos planos:

```bash
../.tools/Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1920x1080 \
  --fixed-fps 30 -s res://tools/trailer_capture.gd -- --shots=05,11
```

El filtro solo borra y reescribe los planos indicados.

### 2. Montaje

```bash
python tools/trailer_edit.py
```

El script:

1. Crea `%TEMP%\tumble_trailer\trailer.fcproj` con una secuencia 1920×1080 a
   30 fps.
2. Pone la entrada de texto sobre negro y, después, las diez secuencias de
   imágenes seguidas en V1, con el plano LAN y el héroe al final.
3. Recorta los planos que salen tapados: 30 frames al inicio del barrido, 20 al
   inicio del abisal y 24 al inicio de la lava (un muro rojo); deja 120 frames de
   barrido, 124 de glaciar, 104 de abisal y 122 de lava.
   Renumera las secuencias en `%TEMP%\tumble_trailer\trim`.
4. Monta el audio: `trailer_bed.mp3` de principio a fin, el sting de victoria en
   A2 y los SFX en A3. Si falta la pista, usa `audio/music/menu_theme.wav` como
   reserva.
5. Dibuja el viñeteado (V2) y los rótulos (V3), y el título del cierre, y los
   funde con keyframes de opacidad. Cada circuito lleva su rótulo con distancia
   y checkpoints. El panel LAN lleva un zoom lento y la leyenda «Juega con tus
   amigos» en su hueco libre.
6. Funde desde negro al empezar y a negro al final, disuelve el panel LAN en el
   plano del corredor y apaga el título a la vez que el fundido final.
7. Exporta a `exports/trailer/TumbleRush_trailer_1080p.mp4` y genera la
   miniatura con PhotoCraft.

Si FilmCraft está en otra ruta, define `FILMCRAFT` (y `PHOTOCRAFT` para la
miniatura).

### 3. Comprobación

```bash
cd exports/trailer
"/c/Program Files/FilmCraft/filmcraft-cli.exe" probe TumbleRush_trailer_1080p.mp4
```

Debe dar 42,1 s, 1264 fotogramas, 1920×1080 a 30 fps y una pista AAC de 48 kHz.
Para mirar un fotograma del montaje:

```bash
"/c/Program Files/FilmCraft/filmcraft-cli.exe" \
  --project "$TEMP/tumble_trailer/trailer.fcproj" render --seconds 35 --out frame.png
```

## Notas

- La entrada de texto es una tarjeta de FilmCraft sobre negro; el primer plano
  del juego entra con un fundido desde negro.
- El plano LAN es el panel real del menú con una sala viva: anfitrión y tres
  invitados headless en localhost, con nombres y personajes distintos. La peana
  del escaparate se oculta para que no asome por debajo del panel.
- El cierre es el escenario 3D del menú a pantalla completa, sin interfaz: la
  cámara se acerca y el modelo se cambia con `_swap_model` del menú cada 22
  frames. Así se ven seis personajes aunque no estén desbloqueados, porque el
  escaparate solo pinta modelos.
- El logotipo del banner se usa solo para la miniatura; en el vídeo el cierre es
  tipográfico.
- El barrido se captura siguiendo a un bot a la altura de un corredor, con la
  barra de frente. Péndulos y crumble usan una cámara fija delante del
  obstáculo y esperan a que los bots lo crucen; spin, glaciar, abisal y lava
  siguen a un bot junto al obstáculo.
- El juego no se toca: la captura oculta el HUD con `SubViewport` y un perfil
  aparte.
- Los fundidos de los rótulos usan el efecto `opacity` con
  `effects.setParam` y `keyframe: true`; los cortes usan `dip_to_black`.
- `trailer_capture.gd`, `trailer_edit.py` y `lan_guest.gd` no forman parte del
  juego ni de la batería de tests.
- La música vive en `exports/` y no se versiona. Para regenerarla, descarga la
  pista original del enlace de OpenGameArt y recórtala con los mismos tiempos.
