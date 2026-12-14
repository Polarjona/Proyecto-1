# Arquitectura del proyecto

Mapa de qué hace cada script y cómo se relacionan. Sirve para encontrar rápido
dónde tocar cuando se añade contenido o se arregla algo. Las cifras vigentes
(longitudes, medallas, recuentos y resultados de tests) están solo en
[Datos de referencia](Datos_circuitos.md); aquí no se repiten.

## 1. Autoloads

Viven en `proyecto/project.godot` y están disponibles en cualquier escena.

| Autoload | Script | Responsabilidad |
| --- | --- | --- |
| `SaveManager` | `save_manager.gd` | Perfil JSON, ajustes, monedas, medallas, personajes y migraciones. |
| `GameSession` | `game_session.gd` | Modo de juego, ronda, circuito cargado y mandos que se crean en runtime. |
| `LanSession` | `lan_session.gd` | Partida en red local: sala, anuncios, rondas, puntos y clasificación. |
| `GameFeel` | `game_feel.gd` | Hitstop, *slow motion*, sacudida de cámara y flash de pantalla. |
| `AudioManager` | `audio_manager.gd` | Música de menú, fanfarria de meta y pools de SFX 2D y 3D. |
| `TransitionManager` | `transition_manager.gd` | Fundidos entre escenas y reinicio del *game feel*. |
| `UITheme` | `ui_theme.gd` | Tema único de la interfaz: paleta, tipografía y estilos. |

## 2. Carrera

| Script | Qué hace |
| --- | --- |
| `race_manager.gd` | Cronómetro, checkpoints, splits, medallas, respawn, derrota sin meta y resultados. Emite las señales que escucha el HUD. |
| `race_director.gd` | Solo con bots: coloca la parrilla, lleva la clasificación en vivo, decide el pase de ronda y pasa la cámara al espectador. |
| `bot_racer.gd` | Bot corredor: sigue la ruta del `LevelInfo`, espera obstáculos, esquiva y vuelve a su checkpoint al caer. |
| `level_info.gd` | Contrato de un circuito: id, nombre, ronda, longitud, medallas, salida, ruta de bots y anchos de carril. |
| `level_paths.gd` | Rutas de las escenas de nivel en un solo sitio. |
| `checkpoint.gd` | Zona de control con banda luminosa, partículas y aviso al `RaceManager`. |
| `finish_line.gd` | Meta: para el reloj, lanza confeti (ver `fireworks.gd`) y avisa al `RaceManager`. |
| `kill_plane.gd` | Plano invisible de caída: respawn en carrera normal, derrota en circuitos sin checkpoints. |
| `tutorial_guide.gd` | Tres flechas 3D del primer tramo de la primera partida. |
| `hud.gd` | Cronómetro, récord, medalla, progreso, cuenta atrás, puesto, panel de resultados y tutorial de primera vez. |

## 3. Jugador y personajes

| Script | Qué hace |
| --- | --- |
| `player.gd` | Movimiento, salto variable, coyote time, buffer, ápice, aturdimiento, frenazo, nado, cámara, sombra de contacto y animación procedural. |
| `character_catalog.gd` | Catálogo único de personajes: cuerpos GLB, precios, paletas, clips, escala y acabado de plástico. |
| `character_rig.gd` | Capa de animación procedural sobre el clip: inclinación al esprintar, salto recogido y aterrizaje. |
| `runner_tuning.gd` | Valores que comparten jugador y bots (gravedad, cadencias y pose de salto). |
| `water_zone.gd` | Zona de agua: activa el nado, fija la cota de crucero y la franja vertical. |

## 4. Obstáculos reutilizables

Cada uno es una escena de `scenes/obstacles/` con su script.

| Script | Escena | Qué hace |
| --- | --- | --- |
| `sweeper.gd` | `sweeper.tscn` | Barra que gira y barre el pasillo a la altura de las piernas. |
| `pendulum.gd` | `pendulum.tscn` | Martillo que oscila y lanza al corredor. |
| `spinning_platform.gd` | `spinning_platform.tscn` | Disco que gira sobre el eje Y. |
| `piston.gd` | `piston.tscn` | Émbolo que sale y empuja, con luz de aviso. |
| `crumble_tile.gd` | `crumble_tile.tscn` | Losa frágil que tiembla, se desploma y vuelve. |
| `boulder.gd` | `boulder.tscn` | Roca persecutoria que rueda por el pasillo. |
| `spike_trap.gd` | `spike_trap.tscn` | Pinchos que salen del suelo tras un aviso. |
| `rotor_gate.gd` | `rotor_gate.tscn` | Aspa que gira en el plano de la marcha: hay que saltarla. |
| `wall.gd` | `wall.tscn` | Pared de límite, estática. |
| `bounce_pad.gd` | `bounce_pad.tscn` | Trampolín que lanza hacia arriba y se comprime al pisarlo. |
| `moving_platform.gd` | `moving_platform.tscn` | Plataforma que va y vuelve entre dos puntos. |
| `ball.gd` | `ball.tscn` | Bola física que rueda por la pendiente. |
| `ball_dropper.gd` | `ball_dropper.tscn` | Dispensador que recicla sus bolas en vez de crear y destruir. |
| `conveyor.gd` | `conveyor.tscn` | Cinta que arrastra a quien está encima. |
| `wind_tunnel.gd` | `wind_tunnel.tscn` | Ráfaga lateral que empuja el rumbo. |
| `launcher.gd` | `launcher.tscn` | Cañón que dispara cuando alguien pisa el gatillo. |
| `see_saw.gd` | `see_saw.tscn` | Balancín que se vuelca y desliza a quien lo pisa. |

`hazard_pad.gd` no es una escena: es la placa pintada en el suelo que frena al
corredor mientras la pisa. Se hornea dentro de los mapas.

## 5. Temas de los circuitos

Los circuitos generados nacen de `scripts/levels/level_builder.gd`, que elige un
kit. Un kit describe su pista sobre la base común de `level_kit.gd`:
materiales, escenario, actores y geometría. El generador es `@tool`: construir
ocurre en el editor y el resultado se guarda en la escena.

| Fichero | Qué aporta |
| --- | --- |
| `levels/level_builder.gd` | Elige el tema y mantiene la cámara del volcán. |
| `levels/level_kit.gd` | Base compartida: materiales, atrezo, actores y geometría. |
| `levels/glacier_kit.gd` | Pista del glaciar. |
| `levels/volcano_kit.gd` | Espiral del volcán. |
| `levels/ocean_kit.gd` | Túnel submarino del abismo. |
| `level_lod.gd` | Recorte de atrezo por distancia y oclusores de las losas grandes. |

### Glaciar

| Script | Qué hace |
| --- | --- |
| `ice_rampart.gd` | Muros de témpanos que suben y bajan por carriles; siempre queda uno abierto. |
| `ice_crevasse.gd` | Grieta que se abre por carriles y vuelve a cerrarse en oleadas. |
| `ice_arena_dressing.gd` | Atrezo de la arena giratoria: solo mallas, sin colisión. |
| `snowfall.gd` | Nieve que cae alrededor del corredor. |

### Volcán

| Script | Qué hace |
| --- | --- |
| `lava_rise.gd` | Superficie de lava que sube y persigue al corredor. |
| `lava_geyser.gd` | Géiser que empuja hacia arriba con aviso. |
| `meteor_rain.gd` | Lluvia de meteoros con aviso previo. |
| `meteor.gd` | El meteoro suelto: caída, impacto y aviso. |
| `ash_vortex.gd` | Vórtice de ceniza que arrastra y frena. |
| `magma_curtain.gd` | Cortina de magma que corta el paso por franjas. |

### Abismo

Los peligros marinos comparten la clase base `ocean/ocean_hazard.gd`: volumen de
detección, aviso de color (rojo mata, naranja empuja, cian aturde), empuje
continuo y muerte al checkpoint. `ocean/ocean_style.gd` es la paleta que usan el
generador y los peligros.

| Script | Peligro |
| --- | --- |
| `ocean/urchin.gd` | Erizo de mar: bola de púas giratoria. |
| `ocean/jellyfish.gd` | Medusa: campana que sube y baja y aturde al tocarla. |
| `ocean/bubble_mine.gd` | Mina de burbujas: flota y estalla en un empujón. |
| `ocean/mine_chain.gd` | Cadena de minas en fila. |
| `ocean/starfish_spinner.gd` | Estrella de mar de cinco brazos que barre el carril. |
| `ocean/boost_ring.gd` | Aro que acelera hacia delante al cruzar por dentro. |
| `ocean/updraft.gd` | Corriente ascendente que sube al corredor. |
| `ocean/current_ribbon.gd` | Corriente cruzada que empuja de lado. |
| `ocean/whirlpool.gd` | Remolino que succiona y hace girar. |
| `ocean/pufferfish.gd` | Pez globo que bloquea el paso cuando está lleno. |
| `ocean/clam_snap.gd` | Almeja que se cierra y empuja. |
| `ocean/coral_fan.gd` | Abanico de coral con aspas que giran. |
| `ocean/kelp_whip.gd` | Alga látigo que barre el paso. |
| `ocean/ink_cloud.gd` | Nube de tinta que aturde más que el resto. |
| `ocean/drift_ice.gd` | Témpano que cruza el pasillo de un lado a otro. |
| `ocean/thermal_vent.gd` | Chimenea térmica que sube de golpe. |
| `ocean/angler_lure.gd` | Señuelo de rape que se balancea sobre el paso. |

### Atrezo común

| Script | Qué hace |
| --- | --- |
| `arena_decor.gd` | Mar de nubes, islas, arcos de neón, torres de luz y bordes de plataforma. |
| `crowd.gd` | Gradas con multitud en `MultiMeshInstance3D`. |
| `fireworks.gd` | Fuegos artificiales de meta con destello y sonido. |

## 6. Red local

| Script | Qué hace |
| --- | --- |
| `lan_session.gd` | Autoload de la sala: anuncios UDP, jugadores, rondas, puntos, clasificación y orden de cambio de escena. |
| `lan_race.gd` | Coordinador de la vuelta: parrilla, muñecos remotos, envío de posición y puesto en vivo. Lo crea `LanSession` dentro del circuito. |
| `lan_avatar.gd` | Muñeco de otro jugador: cuerpo, nombre y animación; sin física. |

Las reglas y el diagnóstico están en [Torneo LAN](Lan.md).

## 7. Datos, utilidades e interfaz

| Script | Qué hace |
| --- | --- |
| `save_manager.gd` | Perfil `user://profile.json` con escritura atómica, respaldo y perfil aparte en headless. |
| `localization.gd` | Traducciones ES/CA/EN. Las claves son el texto en español que ya usan escenas y scripts. |
| `ui_theme.gd` | Paleta, tipografía y estilos de la interfaz; `apply()` se llama al entrar en cada escena de UI. |
| `main_menu.gd` | Lobby: escaparate 3D, ruta de circuitos, tarjetas de modo, panel Personaje y panel LAN. |
| `pause_menu.gd` | Pausa con reanudar, reiniciar desde checkpoint, reiniciar carrera y volver al menú, con confirmación. |
| `settings_menu.gd` | Ajustes de audio, vídeo, controles, accesibilidad e idioma; se abre desde el menú y desde la pausa. |
| `post_process.gd` | Postproceso global: viñeta, grano, aberración, líneas de velocidad, aturdimiento y flash. |
| `shader_warmup.gd` | Templa los shaders de los obstáculos antes de la primera carrera. |
| `box_size.gd` | Tamaño y material de una losa, venga de CSG o de malla horneada. |
| `audio_manager.gd` | Música y SFX con *pitch* variable, buses `Music`/`SFX`/`Victory` y degradación elegante si falta un archivo. |
| `transition_manager.gd` | Fundido a negro y cambio de escena. |

## 8. Grupos

`player`, `bot`, `bots`, `checkpoints`, `race_manager`, `race_director`,
`pause_menu`, `hud`, `lan_race`, `level_info`, `water_zones`, `lava_sea`,
`wind_tunnels`, `launchers`, `see_saws`.

## 9. Archivos de usuario

| Ruta | Contenido |
| --- | --- |
| `user://profile.json` | Récord y splits por circuito, medallas, monedas, personajes, ajustes y tutorial. |
| `user://profile.json.bak` | Copia de la última escritura buena. |
| `user://profile.headless.json` | Perfil aparte que usan los tests. |
| `user://best_time.save` | Solo legado: se importa una vez y no se vuelve a escribir. |

## 10. Dónde tocar

| Quiero… | Toco… |
| --- | --- |
| Añadir un personaje | Una entrada en `character_catalog.gd` y sus dos cuerpos en `assets/characters/ultimate/`. |
| Añadir un obstáculo | Escena en `scenes/obstacles/` con su script, y lo coloco en el mapa. |
| Añadir un circuito | Una entrada en `game_session.gd` (`LEVEL_DEFINITIONS`), su ruta en `level_paths.gd` y una escena con `LevelInfo`. |
| Añadir un texto traducido | La clave en español en `localization.gd`, en los tres idiomas. |
| Añadir un sonido | Un `.wav` en `audio/sfx/` y una entrada en `audio_manager.gd`. |
| Cambiar dificultad o control | Los `@export` de `player.gd` y `runner_tuning.gd`. |
| Cambiar la interfaz | `ui_theme.gd` para el estilo; la escena concreta para la disposición. |

Las herramientas, generadores y tests están en
[`proyecto/tools/README.md`](../proyecto/tools/README.md).
