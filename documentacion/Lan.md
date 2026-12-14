# Torneo LAN

**Proyecto:** Tumble Rush
**Autores:** Pol Arjona e Yazan Issa
**Motor:** Godot Engine 4.7.2 (Forward Plus, física Jolt)

Cómo funciona la partida en red local: qué hace cada equipo, quién manda y qué
límites tiene. Las cifras (jugadores, puntos, esperas y puertos) están en
[Datos de referencia](Datos_circuitos.md#lan). Cómo se monta una partida, paso a
paso, está en el [README](../README.md#jugar-por-lan).

---

## 1. Qué es

El torneo LAN es la versión en red del torneo con bots: los jugadores de la
misma red local corren las rondas en el mismo orden de circuitos y suman puntos
por puesto. Gana quien más puntos tiene al terminar la última ronda.

No hay Internet ni servidor dedicado: una de las máquinas hace de anfitrión y el
resto se une a ella.

## 2. Cómo se juega cada ronda

Cada equipo simula **solo a su propio corredor**. Su posición viaja a los demás,
que lo dibujan como un muñeco interpolado. Así el mando responde al instante y
los obstáculos solo mueven al corredor de la máquina donde se juega.

- **Muñecos remotos:** `scripts/lan_avatar.gd` enseña el cuerpo elegido y el
  nombre del jugador; no tiene física ni cámara. Se mueve interpolando la última
  posición recibida.
- **Coordinador local:** `scripts/lan_race.gd` coloca a los corredores en la
  parrilla, crea los muñecos de los demás equipos, manda la posición propia y
  pinta el puesto en vivo. El cronómetro y los checkpoints siguen siendo los del
  `RaceManager` local, así que cada jugador compite con las mismas reglas que en
  el modo individual.
- **Cronómetro y meta:** `RaceManager` corre en cada máquina. Al cruzar la meta
  avisa a `LanSession`, que manda el tiempo al anfitrión y espera la
  clasificación oficial.

## 3. Quién manda

`scripts/lan_session.gd` es el autoload de la partida. El anfitrión decide:

- las **plazas que clasifican** en cada ronda: la tabla del torneo acotada a los
  jugadores que hay en la sala (con poca gente las primeras rondas clasifican a
  todos y la criba llega al final);
- el **arranque** de cada ronda, cuando todos los equipos han cargado el
  circuito;
- la **clasificación**: puntos por puesto de cada ronda, totales y campeón;
- el **cierre**: en cuanto las plazas se llenan, la ronda pasa sola a la
  siguiente. El anfitrión puede adelantarse con el botón, que enseña la cuenta
  atrás.

Quien no entra en las plazas ve **ELIMINADO** en el panel y sigue la ronda como
espectador. En la final solo corona el primero en meta (o el último que sigue
vivo en Lava Vortex).

Si un jugador no aparece o se queda en pista, la ronda no se cuelga: el
anfitrión la cierra al llegar al límite de tiempo, que sale del tiempo de bronce
del circuito con un margen de cortesía.

## 4. Búsqueda de salas

- El anfitrión anuncia la sala por **UDP broadcast** cada segundo, con un tiempo
  de validez. El mensaje no sale de la red local.
- Los clientes escuchan esos avisos y rellenan la lista de salas del panel LAN.
  Si no llega ninguno, el panel lo dice y recuerda que escribir la IP a mano
  funciona igual.
- Las cifras de intervalos, validez y puertos están en
  [Datos de referencia](Datos_circuitos.md#lan).

### Si no se ven las salas

El registro `[LAN]` de la consola marca cada aviso enviado y recibido. Si el
anfitrión escribe «aviso enviado» y el invitado no escribe «aviso recibido», lo
que se pierde es el paquete y no el juego: casi siempre es el firewall de
Windows o una red con los equipos aislados.

## 5. Qué no cambia el perfil

En LAN no se tocan récords, monedas ni medallas del perfil: el resultado oficial
vive en la partida y no en `user://profile.json`. Caer en la lava tampoco suma
una caída al perfil.

## 6. Prueba

`proyecto/tools/lan_test.gd` levanta una sala real con dos procesos headless y
juega el torneo entero, además de la plaza única de la final y una salida a
mitad de ronda. El comando está en
[`proyecto/tools/README.md`](../proyecto/tools/README.md#prueba-lan). No entra en
la batería obligatoria porque necesita dos procesos y un puerto libre.

## 7. Límites conocidos

- Los equipos tienen que estar en la misma red local y verse entre ellos.
- No hay servidor autoritativo: cada equipo calcula su corredor y manda su
  posición. Un cliente modificado podría mentir en su tiempo; para una partida
  entre compañeros no hace falta más.
- Los muñecos remotos no empujan ni chocan: los choques entre jugadores no
  existen en LAN (ni fuera de ella).
