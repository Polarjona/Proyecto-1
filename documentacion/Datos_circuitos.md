# Datos de referencia

**Proyecto:** Tumble Rush
**Última revisión:** 14 de diciembre de 2026

Este documento es la **fuente única de las cifras compartidas** por el README y los informes: longitudes, checkpoints, medallas, configuración del torneo, recuentos de contenido y resultados de la batería. El resto de documentos enlaza aquí en vez de copiar la tabla. El detalle de producción de los actos (losas, pinchos, alturas y tuning) vive en [Torneo de circuitos](Torneo_cuatro_circuitos.md) y no se duplica aquí.

<a id="circuitos"></a>
## Circuitos

| Ronda | Modo    | id               | Circuito      | Escena                              | Longitud | Checkpoints | Oro / Plata / Bronce |
| ----- | ------- | ---------------- | ------------- | ----------------------------------- | -------- | ----------- | -------------------- |
| 1     | Torneo  | `pivot_push`     | Pivot Push    | `scenes/levels/pivot_push.tscn`     | 368 m    | 9           | 130 / 170 / 215 s    |
| 2     | Torneo  | `spin_go_round`  | Spin Go Round | `scenes/levels/spin_go_round.tscn`  | 339 m    | 10          | 115 / 145 / 185 s    |
| 3     | Torneo  | `glacier_gallop` | Glacier Gallop | `scenes/levels/glacier_gallop.tscn` | 367 m    | 9           | 145 / 180 / 225 s    |
| 4     | Torneo  | `abyss_run`      | Abyss Run     | `scenes/levels/abyss_run.tscn`      | 428 m    | 6           | 112 / 138 / 172 s    |
| 5     | Torneo  | `lava_vortex`    | Lava Vortex   | `scenes/levels/lava_vortex.tscn`    | 510 m    | 0           | 84 / 100 / 116 s     |

Las longitudes se muestran redondeadas al metro entero. `LevelInfo.course_length` de Lava Vortex guarda `509.5636739730835`; por eso el valor documentado es **510 m**, no 509.

<a id="configuracion-del-torneo"></a>
## Configuración del torneo

| Dato                         | Valor                                      |
| ---------------------------- | ------------------------------------------ |
| Rondas                       | 5                                          |
| Circuitos                    | Pivot Push → Spin Go Round → Glacier Gallop → Abyss Run → Lava Vortex |
| Bots iniciales               | 7                                          |
| Bots máximos                 | 11                                         |
| Corredores por ronda (torneo) | 24 → 20 → 16 → 10 → 6                     |
| Bots por ronda (torneo)      | 23 → 19 → 15 → 9 → 5                       |
| Plazas que clasifican        | 20 → 16 → 10 → 6 → 1                        |
| Velocidad de bots por ronda  | +5 % acumulado                             |

«Bots iniciales» y «Bots máximos» son del modo carrera con bots, sin torneo: la parrilla empieza con 7 y sube uno por ronda hasta 11. En el torneo manda la parrilla de la ronda: el jugador ocupa una plaza y los bots rellenan el resto (`FIELD_BY_ROUND` en `game_session.gd`). Si el jugador queda eliminado, esa ronda la corren todos los bots.

<a id="lan"></a>
## Configuración del torneo LAN

Son los valores de `scripts/lan_session.gd` y `scripts/lan_race.gd`.

| Regla | Valor |
| --- | --- |
| Jugadores por sala | 8 |
| Rondas | 5 |
| Puntos por puesto | 10, 8, 6, 5, 4, 3, 2 y 1 |
| Plazas que clasifican por ronda | Las del torneo, acotadas a los jugadores de la sala |
| Límite de tiempo de ronda | Bronce del circuito × 2,2 + 30 s, acotado entre 180 y 600 s |
| Espera del anfitrión al arrancar | 15 s |
| Pase automático a la ronda siguiente | 8 s |
| Aviso de sala por UDP | Cada 1 s, con 6 s de validez |
| Puertos | 7777 (partida) y 7778 (búsqueda de salas) |
| Envío de posición de cada equipo | 20 veces por segundo |

Las reglas de juego y el diagnóstico están en [Torneo LAN](Lan.md).

<a id="recuentos-de-contenido"></a>
## Recuentos de contenido

| Elemento                              | Cantidad |
| ------------------------------------- | -------- |
| Circuitos                             | 5        |
| Circuitos del torneo                  | 5        |
| Escenas de obstáculo reutilizables    | 17       |
| Personajes                            | 10       |
| Cuerpos de personaje                  | 20       |
| SFX sintetizados                      | 15       |
| Tramos de la espiral de Lava Vortex   | 116      |

<a id="verificacion"></a>
## Verificación

Resultado de la última pasada con Godot 4.7.2 en esta máquina:

**Procedencia:** 19 de noviembre de 2026 · `cd proyecto && bash tools/run_tests.sh` (los tests largos se lanzan aparte con `--long`). El resumen local queda en `proyecto/tools/test-logs/summary.md`, que Git ignora; en CI se publica como artefacto del job.

| Comprobación                         | Resultado |
| ------------------------------------ | --------- |
| Suite obligatoria (`run_tests.sh`)   | 15/15 en verde |
| Escenas (`check_scenes`)             | 40/40 OK |
| Tests largos de bots                 | 3/3 OK |
| `levels_bots_test` — Spin Go Round   | 126,0 s |
| `levels_bots_test` — Glacier Gallop  | 183,0 s |
| `levels_bots_test` — Lava Vortex     | 116,5 s |

La lista de tests y los comandos están en [`proyecto/tools/README.md`](../proyecto/tools/README.md). Las capturas propias están en [`Capturas.md`](Capturas.md) y en `documentacion/capturas/`.

> Si cambia un circuito, una medalla, un recuento o el resultado de la suite, se actualiza **solo este documento** y se comprueba que los enlaces de los informes siguen apuntando aquí.
