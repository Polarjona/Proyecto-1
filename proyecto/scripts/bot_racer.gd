extends CharacterBody3D

## Bot racer: follows a hand-tuned waypoint path over the real course.
## Improvements over the first version:
## - every bot keeps its own lane, so the pack spreads instead of overlapping;
## - a ground probe makes it jump at real ledges instead of relying only on
##   hard-coded waypoint jumps;
## - it times the rotating sweepers and waits for the pendulums;
## - it steers away from falling balls and from other bots;
## - progress is tracked towards the next waypoint, so a bot that is shoved
##   sideways gets rescued instead of running in circles.

signal finished(bot: Node3D, time: float)

const COLORS := [
	Color(0.95, 0.4, 0.55),
	Color(0.35, 0.75, 1.0),
	Color(0.55, 0.95, 0.45),
	Color(0.95, 0.7, 0.3),
	Color(0.7, 0.5, 1.0),
	Color(0.95, 0.55, 0.9),
	Color(0.4, 0.95, 0.85),
	Color(1.0, 0.85, 0.6),
]

## Estilos de bot: cada corredor pasa los obstáculos a su manera. El estilo
## cambia la velocidad, el carril, la paciencia antes de cruzar y las ganas de
## saltar, así que dos bots nunca resuelven el mismo tramo igual.
const STYLES := ["sprinter", "cauto", "acrobata", "linea"]

## Centre line of the course, matching `scenes/levels/pivot_push.tscn` section by section.
const WAYPOINTS: Array[Vector3] = [
	Vector3(0.0, 0.2, 1.0),
	Vector3(0.0, 0.2, -4.0),
	Vector3(0.0, 0.2, -12.0),
	Vector3(0.0, 0.2, -20.0),
	Vector3(0.0, 0.2, -25.0),
	Vector3(0.0, 0.2, -33.0),
	Vector3(0.0, 0.2, -41.0),
	Vector3(0.0, 0.13, -47.0),
	Vector3(0.0, 0.13, -50.6),
	Vector3(0.0, 0.13, -55.0),
	Vector3(0.0, 0.2, -62.0),
	Vector3(0.0, 0.2, -70.0),
	Vector3(0.0, 0.2, -80.0),
	Vector3(0.0, 0.2, -88.0),
	Vector3(0.0, 0.2, -94.0),
	Vector3(0.0, 0.14, -97.5),
	Vector3(0.0, 0.14, -101.0),
	Vector3(0.0, 0.7, -112.0),
	Vector3(0.0, 0.7, -115.5),
	Vector3(0.0, 0.7, -119.0),
	Vector3(0.0, 0.7, -126.0),
	Vector3(0.0, 0.7, -139.5),
	Vector3(0.0, 1.1, -152.0),
	Vector3(0.0, 1.1, -160.0),
	Vector3(0.0, 2.2, -168.0),
	Vector3(0.0, 3.4, -177.0),
	Vector3(0.0, 1.1, -186.0),
	Vector3(0.0, 1.1, -190.0),
	Vector3(0.0, 1.1, -194.0),
	Vector3(0.0, 4.2, -206.0),
	Vector3(0.0, 4.2, -209.0),
]

## Parte del empuje lateral que un bot compensa inclinándose hacia el viento.
## 0 = vuela con la ráfaga, 1 = la anula por completo.
const WIND_LEAN := 0.6

## Intentos que hace un bot en un mismo tramo antes de que se le empuje al
## punto siguiente. La carrera nunca se queda colgada por un bot al que se le
## atraganta una sección, pero el empujón es el último recurso: lo normal es
## que una caída cueste el tramo, como le cuesta al jugador.
const MAX_RETRIES := 2

## Maximum lateral distance from the centre line at each waypoint. Narrow
## bridges get almost none, open halls get room for the pack to spread.
const LANE_HALF_WIDTH: Array[float] = [
	3.2,
	3.2,
	2.0,
	2.0,
	1.5,
	2.4,
	2.0,
	1.6,
	0.4,
	1.6,
	2.2,
	0.5,
	0.4,
	0.5,
	1.2,
	0.4,
	0.4,
	2.2,
	0.3,
	0.3,
	0.3,
	0.5,
	2.4,
	2.0,
	1.1,
	0.8,
	1.6,
	1.6,
	0.3,
	2.6,
	2.6,
]

## Compartidos con el jugador (`scripts/runner_tuning.gd`).
const RUN_CLIP_SPEED := RunnerTuning.RUN_CLIP_SPEED

const JUMP_POSE_TIME := RunnerTuning.JUMP_POSE_TIME

## Suavizado con el que la cadencia del clip sigue a la velocidad.
const STRIDE_BLEND_SPEED := 10.0

## Cada cuanto se refresca la lista de hazards. Las bolas se crean en runtime,
## asi que no vale con cachearlas una sola vez al aparecer.
const HAZARD_SCAN_INTERVAL := 0.25

@export var speed_min: float = 4.8

@export var speed_max: float = 6.4

@export var speed_scale: float = 1.0

@export var finish_z: float = -209.0

@export var respawn_below_y: float = -5.0

## Ruta opcional por nivel. Si está vacía se usa la tabla WAYPOINTS de abajo
## (el circuito original), para no romper tests ni previews sueltas.
@export var waypoints: PackedVector3Array = PackedVector3Array()

@export var lane_widths: PackedFloat32Array = PackedFloat32Array()

@export var body_color: Color = Color(0.95, 0.4, 0.55)

@export var jump_velocity: float = 6.2

## Sonda de borde. Bajó de 1,8 a 1,15: saltando demasiado pronto no se llega
## al otro lado de los huecos de la espiral del volcán.
@export var look_ahead: float = 1.15

## En circuitos que giran sobre sí mismos hay que corregir el rumbo contra la
## propia ruta, no contra el eje X, porque la pista ya no está centrada en x=0.
@export var path_corridor: bool = false

## Velocidad de nado en Abyss Run. En el agua no hay gravedad: el bot nada
## hacia el waypoint en tres dimensiones.
@export var swim_speed: float = 7.4

## Volver al último checkpoint real al caer o morir. En Lava Vortex se apaga:
## allí la lava no devuelve a nadie a la pista.
@export var checkpoint_respawn: bool = true

## Personaje aleatorio asignado al bot (expuesto para tests).
var character_id: String = ""

var _index: int = 0

var _speed: float = 5.5

var _lane: float = 0.0

var _finished: bool = false

var _stumble_time: float = 0.0

var _stumble_cooldown: float = 0.0

## Frenazo de los hazards (misma regla que el jugador): los bots cruzan los
## mismos charcos y martillos, así que la carrera no se desequilibra.
var _slow_timer: float = 0.0

var _slow_factor: float = 1.0

var _start_ms: int = 0

var _jump_cooldown: float = 0.0

var _jump_request: float = 0.0

var _knockback: Vector3 = Vector3.ZERO

var _external: Vector3 = Vector3.ZERO

var _best_distance: float = 9999.0

## Último checkpoint pisado: waypoint de la ruta más cercano a su área.
var _has_checkpoint: bool = false

var _checkpoint_wp: int = -1

var _progress_time: float = 0.0

var _hold_time: float = 0.0

## Once a bot sees a safe gap in a sweeper/pendulum it commits to crossing.
var _sweeper_commits: Dictionary = {}

var _pendulum_commits: Dictionary = {}

var _rotor_commits: Dictionary = {}

var _rescue_count: int = 0

## Caídas al vacío y tramos perdidos por ellas (expuesto para tests).
var _fall_count: int = 0

## Veces que un tramo se le ha atragantado y ha habido que empujarlo.
var _shortcut_count: int = 0

## Intentos seguidos en el tramo actual, sin alcanzar el checkpoint siguiente.
var _retries: int = 0

var _was_on_floor: bool = true

var _step_timer: float = 0.0

## Bots hold at the line until the countdown ends, like the player.
var _waiting_for_start: bool = true

var _wait_elapsed: float = 0.0

## Respiro tras la cuenta atrás: todos arrancan a la vez y ninguno sale
## disparado antes de que el jugador pueda reaccionar.
var _start_delay: float = 0.0

var _start_delay_set: bool = false

var _anim: AnimationPlayer

## Cadencia a la que debe ir el clip; se interpola para no cortar la zancada.
var _stride_target: float = 1.0

## Capa procedural de animación (inclinación al correr, salto recogido).
var _rig: CharacterRig

## Modelo visible del bot: en el agua se tumba y bracea como el jugador.
var _model: Node3D

var _model_scale: Vector3 = Vector3.ONE

var _model_base_y: float = 0.0

var _swim_time: float = 0.0

## Zonas de agua del circuito (se refrescan con la caché de hazards).
var _water_zones: Array[Node] = []

## Ángulo con el que el cuerpo se tumba al nadar, igual que el jugador.
const SWIM_PITCH_DEGREES := 64.0

## Copia local de la ruta del nivel para no convertir PackedArray cada frame.
var _path: Array[Vector3] = []

var _path_widths: Array[float] = []

## RNG propio: la camara del jugador y los efectos tambien consumen el RNG
## global, asi que los bots no deben depender de el. Se siembra desde `randi()`
## para que `seed()` en los tests siga dando carreras reproducibles.
var _rng := RandomNumberGenerator.new()

var _hazard_scan_timer: float = 0.0

var _hazard_balls: Array[Node] = []

var _hazard_platforms: Array[Node] = []

var _hazard_sweepers: Array[Node] = []

var _hazard_rotors: Array[Node] = []

var _hazard_pendulums: Array[Node] = []

var _hazard_launchers: Array[Node] = []

var _hazard_geysers: Array[Node] = []

## Cortinas de magma del volcán: erupcionan en oleada y se esperan igual
## que un géiser.
var _hazard_curtains: Array[Node] = []

## Natación (Abyss Run). Mientras `_swimming` no hay gravedad y el rumbo va
## en tres dimensiones.
var _swimming: bool = false

var _swim_depth: float = 0.0

var _has_swim_depth: bool = false

var _swim_band_min: float = -1.0e9

var _swim_band_max: float = 1.0e9

var _has_swim_band: bool = false

## Cada cuánto se revisa por posición si sigue dentro del agua (un rescate
## teletransporta al bot y el `body_exited` no siempre llega).
var _water_check_timer: float = 0.0

## Perfil del bot: 0.45 torpe … 0.98 hábil.
var _skill: float = 0.6

var _style: String = "linea"

## Segundos que aguanta parado ante un obstáculo antes de cruzarlo a lo loco.
var _hold_limit: float = 2.2

## Cuánto se le abre el carril respecto al centro de la ruta.
var _lane_scale: float = 1.0

## Cortinas de magma cuyo pulso ya se ha leído.
var _curtain_commits: Dictionary = {}

## Carrerilla antes de un hueco ancho (los tres saltos del volcán): dura
## `_boost_time` segundos y sube la velocidad un 18 %.
var _boost_time: float = 0.0

## Hueco ancho a la vista: el salto sale con más impulso para llegar al otro
## lado (los tres saltos de la espiral del volcán).
var _wide_gap_timer: float = 0.0

## Dirección en la que se busca el hueco de una compuerta al nadar: -1 baja,
## +1 sube. Se alterna cada pocos segundos si no aparece.
var _swim_scan: float = 1.0

var _swim_scan_timer: float = 0.0

## Fase y amplitud del zigzag propio: dos bots con el mismo carril tampoco
## dibujan la misma recta. La suma nunca sale del ancho de la pista.
var _line_phase: float = 0.0

var _line_wave: float = 0.2

## Preferencia lateral y vertical al nadar, en metros. Sirve para
## cruzar el hueco de cada compuerta por un sitio distinto.
var _swim_bias: Vector2 = Vector2.ZERO

## Dirección para rodear el hazard que acaba de costarle el tramo: así no
## repite la misma línea recta contra el erizo o la tinta.
var _dodge: Vector3 = Vector3.ZERO
var _dodge_time: float = 0.0

## Red de seguridad: si el cuerpo no se mueve del sitio en varios segundos
## (esperando un hazard que no se apaga, contra un marco…), se rescata y, si
## reincide, se le salta el waypoint. Nunca se queda clavado toda la carrera.
var _watch_anchor: Vector3 = Vector3.ZERO
var _watch_armed: bool = false
var _watch_time: float = 0.0
var _watch_fails: int = 0

## Multiplicador de nado del estilo: el sprinter nada algo más rápido y el
## cauto reserva fuerzas.
var _swim_style: float = 1.0

## Distancia a la que cada bot mira el obstáculo bajo que tiene delante.
var _jump_look: float = 1.5

## Saltos dados por encima de un obstáculo bajo (no por un hueco del suelo).
var _obstacle_jumps: int = 0

## Saltos por encima de la barra del sweeper, para las pruebas.
var _sweeper_jumps: int = 0

## El barrido llega en este frame: hay que saltar (lo marca `_should_hold`).
var _sweeper_jump: bool = false

## Cuando se atasca, prueba unos segundos la línea central de la ruta antes de
## pedir rescate: su carril propio puede haberlo dejado pegado a una pared.
var _stuck_center: float = 0.0

## Solo se prueba el centro una vez por tramo: repetirlo alargaba la carrera.
var _center_tried: bool = false

## Caídas seguidas en el mismo tramo: si el obstáculo lo tira siempre en el
## mismo sitio, a la tercera se le deja al otro lado del punto.
var _fall_wp: int = -1

var _fall_streak: int = 0

## Compañeros de carrera, cacheados con el resto de hazards.
var _peers: Array[Node] = []

## Obstáculos marinos (erizos, medusas, remolinos…): se esquivan nadando.
var _ocean_hazards: Array[Node] = []

## Margen propio para cruzar: cuánto tiene que haberse apartado el barrido, el
## aspa o el péndulo. Cada bot arriesga distinto, así que no cruzan en bloque.
var _sweeper_margin: float = 0.3

var _rotor_margin: float = 0.45

var _pendulum_margin: float = 0.45

@onready var body: MeshInstance3D = $Body


func _ready() -> void:
	add_to_group("bot")
	add_to_group("bots")
	_rng.seed = randi()
	_start_ms = Time.get_ticks_msec()
	# Perfil propio: estilo, habilidad y velocidad. Cada bot corre y pasa los
	# obstáculos a su manera; no son siete copias del mismo corredor.
	_style = String(STYLES[_rng.randi_range(0, STYLES.size() - 1)])
	_skill = _rng.randf_range(0.45, 0.98)
	match _style:
		"sprinter":
			_hold_limit = 1.4
			_lane_scale = 0.55
			_swim_style = 1.06
		"cauto":
			_hold_limit = 2.6
			_lane_scale = 0.85
			_swim_style = 0.95
		"acrobata":
			_hold_limit = 1.9
			_lane_scale = 0.7
			_swim_style = 1.02
		_:
			_hold_limit = 2.2
			_lane_scale = 1.0
	_speed = (
		_rng.randf_range(speed_min, speed_max) * speed_scale * lerpf(0.93, 1.08, _skill)
	)
	# Keep bots off the exact centre line: that is where the sweeper bars and
	# pendulum heads are most dangerous. The sign gives each bot a side.
	_lane = (
		_rng.randf_range(0.55, 1.0) * _lane_scale * (-1.0 if _rng.randf() < 0.5 else 1.0)
	)
	_line_phase = _rng.randf_range(0.0, TAU)
	_line_wave = _rng.randf_range(0.1, 0.32)
	var cautious := 0.06 if _style == "cauto" else 0.0
	_sweeper_margin = clampf(_rng.randf_range(0.24, 0.38) + cautious, 0.22, 0.46)
	_rotor_margin = clampf(_rng.randf_range(0.4, 0.5) + cautious * 0.5, 0.38, 0.54)
	_pendulum_margin = clampf(_rng.randf_range(0.4, 0.5) + cautious * 0.5, 0.38, 0.54)
	_swim_bias = Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.45, 0.45))
	_jump_look = _rng.randf_range(1.25, 1.85)
	_stumble_cooldown = _rng.randf_range(6.0, 12.0)
	# Escaneo escalonado: que los once bots no refresquen en el mismo frame.
	_hazard_scan_timer = _rng.randf_range(0.0, HAZARD_SCAN_INTERVAL)
	_refresh_hazard_cache()
	_cache_path()
	_setup_model()


## Elige un personaje al azar del catálogo y uno de sus dos cuerpos, lo
## instancia con su escala. Cada bot tiene su propio AnimationPlayer.
func _setup_model() -> void:
	var index := mini(
		int(_rng.randf() * float(CharacterCatalog.CHARACTERS.size())),
		CharacterCatalog.CHARACTERS.size() - 1
	)
	character_id = String(CharacterCatalog.CHARACTERS[index]["id"])
	# El cuerpo se sortea con un generador aparte para no mover la secuencia
	# aleatoria de los carriles, las velocidades y los tropiezos.
	var body_rng := RandomNumberGenerator.new()
	body_rng.randomize()
	var variant := body_rng.randi_range(0, CharacterCatalog.variant_count(character_id) - 1)
	var model := CharacterCatalog.build_model(character_id, "Model", variant)
	if model == null:
		return
	model.scale *= _rng.randf_range(0.95, 1.05)
	body.add_child(model)
	_model = model
	_model_scale = model.scale
	_model_base_y = model.position.y
	_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_rig = CharacterCatalog.rig_of(model)
	if _anim:
		for clip_name in ["Idle", "Walking_A", "Running_A", "Jump_Idle", "Cheer", "Jump_Land"]:
			var clip := _anim.get_animation(clip_name)
			if clip:
				clip.loop_mode = Animation.LOOP_LINEAR
		_play_anim("Idle", 0.0)


func _play_anim(clip: String, blend: float = 0.15) -> void:
	if _anim == null:
		return
	if _anim.current_animation != clip:
		_anim.play(clip, blend)
	_stride_target = RUN_CLIP_SPEED if clip == "Running_A" else 1.0


## La cadencia persigue su objetivo en vez de cambiar de golpe: entrar y salir
## de la carrera no corta la zancada del bot.
func _apply_stride(delta: float) -> void:
	if _anim == null:
		return
	# La zancada también se arrastra: el frenazo se ve, no solo se calcula.
	_anim.speed_scale = lerpf(
		_anim.speed_scale,
		_stride_target * _slow_scale(),
		clampf(STRIDE_BLEND_SPEED * delta, 0.0, 1.0)
	)


## En el aire se congela una zancada de la carrera: el pack no trae salto y el
## idle de pie dejaba al bot tieso. El rig le suma la pose recogida.
func _play_air_pose(blend: float = 0.1) -> void:
	if _anim != null:
		if _anim.current_animation != "Running_A":
			_anim.play("Running_A", blend)
		_anim.seek(JUMP_POSE_TIME, true)
		_anim.speed_scale = 0.0
		_stride_target = 0.0
	if _rig:
		_rig.set_state("jump")


func _update_animation(walking: bool, delta: float) -> void:
	_apply_stride(delta)
	if not is_on_floor():
		_play_air_pose()
		return
	var clip := "Idle"
	if _stumble_time > 0.0:
		clip = "Hit_A"
	elif walking:
		clip = "Running_A"
	_play_anim(clip)
	if _rig:
		_rig.set_state("stun" if _stumble_time > 0.0 else ("run" if walking else "idle"))


func _physics_process(delta: float) -> void:
	if _finished:
		return
	if _waiting_for_start and not _wait_for_start(delta):
		return
	# Si se escurre de una plataforma móvil, se agarra al borde y vuelve
	# arriba: no es una caída de tramo, es un pie mal puesto.
	if _catch_platform_fall():
		pass
	elif global_position.y < respawn_below_y:
		_rescue(true)

	_jump_cooldown = maxf(0.0, _jump_cooldown - delta)
	_jump_request = maxf(0.0, _jump_request - delta)
	_stuck_center = maxf(0.0, _stuck_center - delta)
	_tick_stumble(delta)
	_tick_slow(delta)
	_tick_hazard_cache(delta)
	_tick_water_state(delta)
	_tick_watchdog(delta)

	var target := _target_position()
	var to_target := target - global_position
	var flat := Vector3(to_target.x, 0.0, to_target.z)
	# El radio de llegada era menor que el ancho útil de las cornisas: el bot
	# orbitaba el waypoint sin pisarlo (Glacier wp96). Bajo el agua la llegada
	# se mide en tres dimensiones: el waypoint puede estar seis metros abajo.
	var arrived := false
	if _swimming:
		arrived = to_target.length() < 2.8
	else:
		# En una espiral los puntos están a 4 m y hay lava debajo: no se puede
		# cortar la curva como en un pasillo ancho.
		arrived = flat.length() < (2.0 if path_corridor else 2.6)
	if arrived:
		_advance_waypoint()
		if _finished:
			return
		target = _target_position()
		to_target = target - global_position
		flat = Vector3(to_target.x, 0.0, to_target.z)

	if _swimming:
		_swim_step(delta, target)
		return
	# Fuera del agua el cuerpo vuelve a ir de pie.
	_reset_swim_visual(delta)

	var direction := flat.normalized() if flat.length_squared() > 0.001 else Vector3(0.0, 0.0, -1.0)
	# El reflejo de borde va aparte del desvío por hazards: en la espiral del
	# volcán un empujón podía dejar al bot mirando la lava sin corregir.
	direction = (
		(
			direction
			+ _avoidance() * 0.7
			+ _edge_guard() * 0.9
			+ _wall_avoid(direction) * 0.9
		)
		. limit_length(1.0)
	)

	_wide_gap_timer = maxf(0.0, _wide_gap_timer - delta)
	# El salto desde una plataforma móvil es siempre largo: el hueco hasta la
	# cornisa mide casi el alcance normal y el bot caía al vacío por poco.
	if is_on_floor() and (_gap_further(direction) or _near_moving_platform()):
		_wide_gap_timer = 0.9

	_sweeper_jump = false
	var holding := _should_hold()
	if _sweeper_jump and is_on_floor() and _jump_cooldown <= 0.0:
		# La barra pasa por debajo mientras el bot está en el aire.
		_jump_request = 0.3
		_hold_time = 0.0
		holding = false
		_sweeper_jumps += 1
	if holding:
		# Un hazard mal sincronizado (o parado) no puede dejar al bot
		# esperando para siempre: tras 2,5 s cruza aunque venga el golpe.
		_hold_time += delta
		if _hold_time > _hold_limit:
			holding = false
	var hold_shift := Vector3.ZERO
	if holding:
		# Aunque espere, no se pega al de delante: se aparta para no formar
		# un montón en el mismo metro cuadrado. En un puente estrecho se apaga.
		var room := _path_lane_width(mini(_index, _path_points().size() - 1))
		hold_shift = _separation() * 1.2 * clampf((room - 0.8) / 2.0, 0.0, 0.6)
		# Esperando se planta: la cinta inversa lo arrastraba hacia atrás y no
		# llegaba a cruzar nunca el barrido (FinalConveyor).
		_external = Vector3.ZERO
		_play_anim("Idle")

	# Real ledges get a jump even if the waypoint table missed one. En el abismo
	# no: la salida del muelle da al agua y se entra nadando, como el jugador.
	if (
		not holding
		and is_on_floor()
		and _jump_cooldown <= 0.0
		and _jump_request <= 0.0
		and not _water_ahead(direction)
	):
		# Do not jump into the cannon: the driver must run through its trigger.
		if not _near_cannon():
			var needs_jump := not _ground_ahead(direction)
			# Al bajar de una plataforma móvil la cornisa está más alta que los
			# pies: la sonda vertical ve suelo y el bot se cae al hueco en vez
			# de saltar. Cerca de una plataforma, una cornisa alta pide salto.
			if not needs_jump and _near_moving_platform():
				var step_dir := Vector3(direction.x, 0.0, direction.z)
				if step_dir.length_squared() > 0.0001:
					step_dir = step_dir.normalized()
					var ground_y := _ground_height(global_position + step_dir * look_ahead)
					needs_jump = not is_nan(ground_y) and ground_y > global_position.y + 0.2
			if needs_jump:
				_jump_request = 0.3
			elif _gap_further(direction):
				# Hueco ancho delante (los tres saltos de la espiral): se coge
				# carrerilla en los últimos metros para llegar al otro lado.
				_boost_time = 0.7
			elif not path_corridor and _low_obstacle_ahead(direction):
				# Pistón, trampa de pinchos o caja baja: se salta. Los barridos y
				# péndulos no, esos se esperan. En la espiral no se salta: al lado
				# está la lava.
				_jump_request = 0.3
				_obstacle_jumps += 1

	# Al bajar de una plataforma móvil, un salto corto garantiza cruzar el
	# hueco aunque la cornisa esté unos centímetros por debajo: andando se
	# quedaba corto y caía al foso.
	if (
		not holding
		and _near_moving_platform()
		and is_on_floor()
		and _jump_cooldown <= 0.0
		and _jump_request <= 0.0
	):
		_jump_request = 0.3

	# Los acróbatas saltan también las bolas que les llegan de frente: es su
	# forma de pasar el tramo, no un tropiezo.
	if (
		_style == "acrobata"
		and not holding
		and is_on_floor()
		and _jump_cooldown <= 0.0
		and _jump_request <= 0.0
		and _ball_ahead()
	):
		_jump_request = 0.35

	_boost_time = maxf(0.0, _boost_time - delta)
	var walk_speed := 0.0
	if not holding and _stumble_time <= 0.0:
		walk_speed = _speed * _slow_scale() * (1.18 if _boost_time > 0.0 else 1.0)
	velocity.x = direction.x * walk_speed + hold_shift.x + _knockback.x + _external.x
	velocity.z = direction.z * walk_speed + hold_shift.z + _knockback.z + _external.z
	velocity.y += _external.y
	_external = Vector3.ZERO
	_knockback = _knockback.move_toward(Vector3.ZERO, 10.0 * delta)

	if not is_on_floor():
		var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
		velocity.y -= gravity * RunnerTuning.GRAVITY_SCALE * delta
	elif _jump_request > 0.0 and _jump_cooldown <= 0.0:
		# Con un hueco ancho delante el salto sale reforzado: con el impulso
		# normal los bots se quedaban cortos en los tres saltos de la espiral.
		velocity.y = jump_velocity * (1.22 if _wide_gap_timer > 0.0 else 1.0)
		_jump_request = 0.0
		_jump_cooldown = 0.45
		_play_air_pose(0.08)
		AudioManager.play_sfx_at("jump", global_position, 0.14, -11.0)

	move_and_slide()
	_face(direction, delta)
	_update_animation(walk_speed > 0.0 and is_on_floor(), delta)
	_update_audio(delta)
	_tick_progress(delta, flat.length(), holding)
	# En una ruta propia la meta es el último waypoint: comprobar Z haría que
	# un bot terminase al pasar por el punto más bajo de la espiral.
	if _path.is_empty() and global_position.z <= finish_z:
		_finish()


## Pasos y aterrizajes de los bots: posicionales, con volumen bajo, para que
## la carrera suene viva sin tapar la música del menú ni los SFX del jugador.
func _update_audio(delta: float) -> void:
	var grounded := is_on_floor()
	if grounded and not _was_on_floor and _stumble_time <= 0.0:
		AudioManager.play_sfx_at("land", global_position, 0.18, -12.0)
	var speed := Vector3(velocity.x, 0.0, velocity.z).length()
	if grounded and speed > 1.0 and _stumble_time <= 0.0:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = clampf(0.46 - speed * 0.025, 0.22, 0.4)
			AudioManager.play_sfx_at("step", global_position, 0.22, -15.0)
	else:
		_step_timer = 0.0
	_was_on_floor = grounded


## Refresca las listas de hazards cada `HAZARD_SCAN_INTERVAL` segundos. Antes
## cada bot recorría el arbol cinco veces por frame; ahora son cinco consultas
## cada 0,25 s por bot.
func _tick_hazard_cache(delta: float) -> void:
	_hazard_scan_timer -= delta
	if _hazard_scan_timer > 0.0:
		return
	_hazard_scan_timer = HAZARD_SCAN_INTERVAL
	_refresh_hazard_cache()


func _refresh_hazard_cache() -> void:
	var tree := get_tree()
	if tree == null:
		return
	_hazard_balls = tree.get_nodes_in_group("hazard_balls")
	_hazard_platforms = tree.get_nodes_in_group("moving_platforms")
	_hazard_sweepers = tree.get_nodes_in_group("sweepers")
	_hazard_rotors = tree.get_nodes_in_group("rotors")
	_hazard_pendulums = tree.get_nodes_in_group("pendulums")
	_hazard_launchers = tree.get_nodes_in_group("launchers")
	_hazard_geysers = tree.get_nodes_in_group("lava_geysers")
	_hazard_curtains = tree.get_nodes_in_group("magma_curtains")
	_water_zones = tree.get_nodes_in_group("water_zones")
	_peers = tree.get_nodes_in_group("bots")
	_ocean_hazards = tree.get_nodes_in_group("ocean_hazards")


func _near_cannon() -> bool:
	for launcher in _hazard_launchers:
		if not is_instance_valid(launcher) or not (launcher is Node3D):
			continue
		var delta: Vector3 = (launcher as Node3D).global_position - global_position
		if delta.z < 2.5 and delta.z > -4.5 and absf(delta.x) < 3.0:
			return true
	return false


## Copia la ruta del nivel una sola vez. Si no hay LevelInfo con waypoints,
## usa la tabla histórica de pivot_push.tscn.
func _cache_path() -> void:
	_path.clear()
	_path_widths.clear()
	if waypoints.is_empty():
		return
	for point in waypoints:
		_path.append(point)
	for width in lane_widths:
		_path_widths.append(width)


func _path_points() -> Array:
	return _path if not _path.is_empty() else WAYPOINTS


func _path_lane_width(index: int) -> float:
	if _path_widths.is_empty():
		if _path.is_empty():
			return LANE_HALF_WIDTH[mini(index, LANE_HALF_WIDTH.size() - 1)]
		return 1.5
	return _path_widths[mini(index, _path_widths.size() - 1)]


func _target_position() -> Vector3:
	var points := _path_points()
	var index := mini(_index, points.size() - 1)
	# En una plataforma móvil o giratoria (4 m o menos) el carril lateral deja
	# al bot fuera del borde; en el cañón, un carril lo hace fallar el gatillo.
	var centered := (
		_stuck_center > 0.0
		or _near_moving_platform()
		or _near_cannon()
		or get_platform_velocity().length_squared() > 0.01
	)
	# Las rutas antiguas del abismo guardaban 20 m de carril y metían a los
	# bots dentro de la pared: el carril nunca se abre más de 3 m.
	var width := 0.0 if centered else minf(_path_lane_width(index), 3.0)
	var offset := 0.0
	if width > 0.0:
		# Se deja medio metro de margen al borde: el carril más el vaivén no
		# pueden dejar el punto de llegada fuera de una cornisa estrecha.
		var limit := maxf(width - 0.5, 0.15)
		offset = _lane * limit
		# En una espiral el vaivén solo sirve para rozar los muros: se queda la
		# línea del carril, sin zigzag.
		if not path_corridor:
			offset += sin(float(index) * 0.7 + _line_phase) * limit * _line_wave * 0.6
		offset = clampf(offset, -limit, limit)
	var aim := (points[index] as Vector3) + Vector3(offset, 0.0, 0.0)
	if _dodge_time > 0.0:
		var side := Vector3(_dodge.x, 0.0, _dodge.z)
		if side.length_squared() > 0.0001:
			aim += side.normalized() * 2.0
	return aim


func _near_moving_platform() -> bool:
	for platform in _hazard_platforms:
		if not is_instance_valid(platform) or not (platform is Node3D):
			continue
		var delta: Vector3 = (platform as Node3D).global_position - global_position
		if (
			absf(delta.x) < 3.0
			and absf(delta.y) < 2.5
			and (absf(delta.z) < 3.0 or (delta.z < 0.5 and delta.z > -8.0))
		):
			return true
	return false


func _advance_waypoint() -> void:
	_index += 1
	if _index >= _path_points().size():
		_finish()
		return
	_best_distance = 9999.0
	_progress_time = 0.0
	_hold_time = 0.0
	# Checkpoint nuevo: el tramo queda cerrado y el bot vuelve a tener todos
	# sus intentos para el siguiente.
	_retries = 0
	_center_tried = false


func _tick_stumble(delta: float) -> void:
	if _stumble_time > 0.0:
		_stumble_time = maxf(0.0, _stumble_time - delta)
	if _dodge_time > 0.0:
		_dodge_time = maxf(0.0, _dodge_time - delta)
	_stumble_cooldown -= delta
	if _stumble_cooldown > 0.0:
		return
	_stumble_cooldown = _rng.randf_range(8.0 + _skill * 5.0, 15.0 + _skill * 7.0)
	# Bots are allowed the occasional stumble, but no longer stop every few
	# seconds for no reason. Cuanta más habilidad, menos tropiezos.
	if _rng.randf() < 0.35 * (1.0 - _skill * 0.7):
		_stumble_time = _rng.randf_range(0.15, 0.35)


## Los hazards frenan a los bots igual que al corredor. Se queda el factor más
## fuerte mientras dura el frenazo, para que una zona suave no anule el golpe
## de un martillo.
func slow(duration: float = 0.8, factor: float = 0.6) -> void:
	var clamped := clampf(factor, 0.2, 1.0)
	_slow_factor = minf(_slow_factor, clamped) if _slow_timer > 0.0 else clamped
	_slow_timer = maxf(_slow_timer, duration)


func _tick_slow(delta: float) -> void:
	_slow_timer = maxf(0.0, _slow_timer - delta)


func _slow_scale() -> float:
	return _slow_factor if _slow_timer > 0.0 else 1.0


## Para el HUD y los tests.
func is_slowed() -> bool:
	return _slow_timer > 0.0


func slow_ratio() -> float:
	return _slow_scale()


## Returns true once the race is running. Until then the bot just stands on
## the floor (gravity still applies) and its clock has not started.
func _wait_for_start(delta: float) -> bool:
	_wait_elapsed += delta
	var manager := get_tree().get_first_node_in_group("race_manager")
	var running := false
	if manager == null:
		# Standalone scene (tests, preview): do not wait forever for a manager.
		running = _wait_elapsed > 0.5
	elif "is_running" in manager:
		running = bool(manager.get("is_running"))
	else:
		running = true
	if running:
		if not _start_delay_set:
			_start_delay = 0.25
			_start_delay_set = true
		if _start_delay > 0.0:
			_start_delay -= delta
			velocity.x = 0.0
			velocity.z = 0.0
			if not is_on_floor():
				var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
				velocity.y -= gravity * RunnerTuning.GRAVITY_SCALE * delta
			move_and_slide()
			return false
		_waiting_for_start = false
		_start_ms = Time.get_ticks_msec()
		return true
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
		velocity.y -= gravity * RunnerTuning.GRAVITY_SCALE * delta
	move_and_slide()
	return false


## Lateral steering away from falling balls, plus a hard correction back to
## the safe corridor if a hazard has already pushed the bot outwards.
func _avoidance() -> Vector3:
	var avoid := Vector3.ZERO

	for ball in _hazard_balls:
		if not is_instance_valid(ball) or not (ball is Node3D):
			continue
		# El géiser solo quema al jugador y no empuja: tratarlo como bola
		# apartaba al bot del waypoint que pasa por encima de la grieta.
		if ball.is_in_group("lava_geysers"):
			continue
		var delta: Vector3 = (ball as Node3D).global_position - global_position
		if delta.z > 1.5 or delta.z < -4.5 or absf(delta.x) > 3.0 or absf(delta.y) > 4.0:
			continue
		var side := signf(global_position.x - (ball as Node3D).global_position.x)
		if absf(side) < 0.1:
			side = 1.0 if _lane >= 0.0 else -1.0
		var urgency := 1.0 - clampf(Vector2(delta.x, delta.z).length() / 5.0, 0.0, 1.0)
		avoid.x += side * (0.8 + urgency * 1.6)

	var corridor := _path_lane_width(mini(_index, _path_points().size() - 1))
	if path_corridor:
		var target := _target_position()
		var to_path := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
		if to_path.length() > corridor + 0.8:
			avoid += to_path.normalized() * 2.0
	elif absf(global_position.x) > corridor + 0.8:
		avoid.x += -signf(global_position.x) * 2.0

	# Separación: el que va delante no arrastra al resto en fila india. Solo
	# cuenta en pasillos anchos; en un puente estrecho empujar de lado tira a
	# los bots al vacío.
	if corridor >= 1.4:
		var sep := _separation()
		if sep != Vector3.ZERO:
			avoid += sep * clampf((corridor - 1.0) / 2.2, 0.1, 0.5)

	if avoid.length_squared() > 2.25:
		avoid = avoid.normalized() * 1.5
	return avoid


## Holds the bot before a sweeper bar that is currently blocking the path, or
## before a pendulum that is hanging vertically in the middle.
func _should_hold() -> bool:
	if not is_on_floor() or _jump_request > 0.0:
		return false

	# Ride moving platforms instead of running off their front edge, and wait
	# at the boarding edge until the platform is close enough.
	for platform in _hazard_platforms:
		if not is_instance_valid(platform) or not (platform is Node3D):
			continue
		var delta: Vector3 = (platform as Node3D).global_position - global_position
		# Solo se espera a la plataforma que de verdad es la siguiente: con 14 m
		# el bot se quedaba esperando en la plataforma anterior, que se volvía
		# a marchar y lo dejaba en el hueco.
		if absf(delta.x) > 2.5 or delta.z > 0.5 or delta.z < -8.0 or absf(delta.y) > 2.5:
			continue
		var progress := float((platform as Node3D).call("get_progress"))
		# La plataforma mide 4 m: con 2,4 el bot ya no se consideraba encima
		# en el borde delantero y caminaba al hueco.
		var riding := absf(delta.z) < 4.0 and absf(delta.y) < 1.3 and absf(delta.x) < 2.4
		# Primero camina al centro de la plataforma; una vez centrado espera
		# a que llegue cerca del final y sale con carrerilla. Con 0,95 el bot
		# pisaba el borde y se caía antes de que le diera tiempo a saltar.
		if riding and progress < 0.9:
			return true
		# The extra edge waypoints mean the bot only has a short hop left;
		# waiting for the platform to come near is enough. It then rides it to
		# the far end instead of running off the front.
		if not riding and delta.z < -1.2 and progress > 0.15:
			return true

	for sweeper in _hazard_sweepers:
		if not is_instance_valid(sweeper) or not (sweeper is Node3D):
			continue
		var delta: Vector3 = (sweeper as Node3D).global_position - global_position
		var id := (sweeper as Node3D).get_instance_id()
		if delta.z > 1.0 or delta.z < -8.0 or absf(delta.x) > 5.0 or absf(delta.y) > 3.0:
			_sweeper_commits.erase(id)
			continue
		if delta.z > -0.6:
			# Already at the bar: never stop in the middle of it.
			_sweeper_commits[id] = true
			continue
		if bool(_sweeper_commits.get(id, false)):
			continue
		var bar := (sweeper as Node3D).get_node_or_null("Bar") as Node3D
		if bar == null:
			continue
		# No se espera porque la barra esté cruzada, sino porque vaya a pasar
		# justo por donde está el bot. Antes se paraba el pelotón entero aunque
		# la barra estuviera a cuatro metros de su carril.
		var bar_pos := bar.global_position
		var bot_angle := atan2(global_position.x - bar_pos.x, global_position.z - bar_pos.z)
		var spin := float(sweeper.get("spin_speed")) * float(sweeper.get("spin_direction"))
		if absf(spin) < 0.05:
			spin = 1.6
		var t_hit := _bar_time_to(bot_angle, bar.rotation.y, spin)
		# En un puente estrecho no se salta: el salto acaba en el vacío y el
		# barrido apenas cubre el ancho del pasillo.
		var room := _path_lane_width(mini(_index, _path_points().size() - 1))
		if delta.z > -6.0 and is_on_floor() and room >= 1.0:
			# TODOS los barridos se saltan, también SweeperLow, SweeperFinalA/B
			# y los de arena. Se salta en el último medio segundo: antes el bot
			# aterrizaba justo cuando llegaba la barra.
			if t_hit < 0.62 and _skill > 0.3:
				# Sin marcar el cruce: con una cinta en contra el salto puede
				# quedarse corto y el bot tiene que poder volver a saltar.
				_sweeper_jump = true
				continue
			if t_hit < 0.4 and _skill > 0.45:
				return true
		# Si el hueco es amplio no se marca el cruce: dentro de un segundo
		# puede tocar el salto y una marca prematura lo cancelaba.

	# Aspas giratorias: el brazo solo deja paso cuando apunta hacia arriba. El
	# bot espera a media distancia y cruza de una vez, sin saltar (saltar lo
	# dejaba a merced del brazo en el aire).
	for rotor in _hazard_rotors:
		if not is_instance_valid(rotor) or not (rotor is Node3D):
			continue
		var rotor_node := rotor as Node3D
		var rotor_delta: Vector3 = rotor_node.global_position - global_position
		var rotor_id := rotor_node.get_instance_id()
		if (
			rotor_delta.z > 1.5
			or rotor_delta.z < -6.5
			or absf(rotor_delta.x) > 3.0
			or absf(rotor_delta.y) > 3.0
		):
			_rotor_commits.erase(rotor_id)
			continue
		if rotor_delta.z > -1.4:
			# No colarse con el brazo abajo: acababa subido encima del aspa
			# y sin poder avanzar hacia el waypoint.
			var arm := rotor_node.get_node_or_null("Rotor") as Node3D
			if arm != null and cos(arm.rotation.z) < _rotor_margin:
				return true
			_rotor_commits[rotor_id] = true
			continue
		if bool(_rotor_commits.get(rotor_id, false)):
			continue
		var rotor_body := rotor_node.get_node_or_null("Rotor") as Node3D
		if rotor_body != null and cos(rotor_body.rotation.z) < _rotor_margin:
			return true
		_rotor_commits[rotor_id] = true

	# Géiser: solo pasa mientras está inactivo; durante la erupción espera.
	for geyser in _hazard_geysers:
		if not is_instance_valid(geyser) or not (geyser is Node3D):
			continue
		var geyser_delta: Vector3 = (geyser as Node3D).global_position - global_position
		if (
			geyser_delta.z > 2.0
			or geyser_delta.z < -4.5
			or absf(geyser_delta.x) > 2.5
			or absf(geyser_delta.y) > 2.0
		):
			continue
		if bool((geyser as Node3D).call("is_erupting")):
			return true

	# Cortinas de magma: son una fila de chorros que erupciona en oleada. El bot
	# espera a que se apague el chorro de su carril y cruza de una vez; una vez
	# debajo no se para, porque quedarse en mitad es peor.
	for curtain in _hazard_curtains:
		if not is_instance_valid(curtain) or not (curtain is Node3D):
			continue
		var curtain_node := curtain as Node3D
		var local := curtain_node.global_transform.affine_inverse() * global_position
		var curtain_id := curtain_node.get_instance_id()
		if (
			absf(local.x) > 5.6
			or local.z > 2.6
			or local.z < -4.6
			or absf(local.y) > 3.0
		):
			_curtain_commits.erase(curtain_id)
			continue
		if local.z > -0.7:
			_curtain_commits[curtain_id] = true
			continue
		if bool(_curtain_commits.get(curtain_id, false)):
			continue
		if curtain_node.has_method("jet_active_at"):
			if bool(curtain_node.call("jet_active_at", local.x)):
				return true
		_curtain_commits[curtain_id] = true

	for pendulum in _hazard_pendulums:
		if not is_instance_valid(pendulum) or not (pendulum is Node3D):
			continue
		var delta: Vector3 = (pendulum as Node3D).global_position - global_position
		var id := (pendulum as Node3D).get_instance_id()
		if delta.z > 1.5 or delta.z < -5.5 or absf(delta.y) > 3.0:
			_pendulum_commits.erase(id)
			continue
		if delta.z > -0.5:
			_pendulum_commits[id] = true
			continue
		if bool(_pendulum_commits.get(id, false)):
			continue
		var hammer := (pendulum as Node3D).get_node_or_null("Hammer") as Node3D
		if hammer != null and absf(hammer.rotation.z) < _pendulum_margin:
			return true
		_pendulum_commits[id] = true
	return false


## True when there is still floor under the next step. If not, the bot is at
## a real ledge and should jump.
## ¿Está este nodo (o uno de sus padres) en el grupo? El rayo golpea la
## cabeza del pistón, que no lleva el grupo: lo lleva el nodo raíz.
func _in_group_up(node: Node, group: String) -> bool:
	var current: Node = node
	while current != null:
		if current.is_in_group(group):
			return true
		current = current.get_parent()
	return false


func _ground_ahead(direction: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var forward := Vector3(direction.x, 0.0, direction.z)
	if forward.length_squared() < 0.001:
		forward = Vector3(0.0, 0.0, -1.0)
	forward = forward.normalized()
	var origin := global_position + Vector3.UP * 0.45 + forward * look_ahead
	var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * 2.6, 1)
	query.exclude = [get_rid()]
	return not space.intersect_ray(query).is_empty()


func _face(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.01:
		return
	var target_yaw := atan2(direction.x, direction.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 10.0 * delta)
	var wobble := sin(Time.get_ticks_msec() * 0.02) * 0.18 if _stumble_time > 0.0 else 0.0
	rotation.z = lerp_angle(rotation.z, wobble, 8.0 * delta)


## A bot that keeps moving sideways but never gets closer to its waypoint is
## just as stuck as one standing still: rescue both.
func _tick_progress(delta: float, distance: float, holding: bool) -> void:
	if holding:
		# Waiting for a platform, sweeper or pendulum is intentional; do not
		# count it as being stuck.
		_progress_time = 0.0
		_best_distance = minf(_best_distance, distance)
		return
	_progress_time += delta
	if distance < _best_distance - 0.3:
		_best_distance = distance
		_progress_time = 0.0
	elif _progress_time > 7.5:
		if not _center_tried:
			# Un intento antes del rescate: ir por el centro exacto.
			_center_tried = true
			_stuck_center = 2.8
			_best_distance = distance
			_progress_time = 5.0
		else:
			_rescue(false)
			_progress_time = 0.0


## Último checkpoint que el bot ya pisó: el waypoint anterior al que persigue.
## Si todavía no ha llegado a ninguno es el primero, que está en la salida.
func _checkpoint_index() -> int:
	return clampi(_index - 1, 0, _path_points().size() - 1)


## Checkpoint real del mapa. Lo llama `checkpoint.gd` cuando el bot cruza el
## área: guarda el waypoint que le queda más cerca para volver allí al caer.
func remember_checkpoint(spawn: Transform3D) -> void:
	if not checkpoint_respawn:
		return
	var wp := _nearest_waypoint(spawn.origin)
	if _has_checkpoint and wp < _checkpoint_wp:
		return
	_checkpoint_wp = wp
	_has_checkpoint = true


func _nearest_waypoint(point: Vector3) -> int:
	var points := _path_points()
	var best := 0
	var best_distance := INF
	for i in points.size():
		var distance := (points[i] as Vector3).distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


## Devuelve al bot al último checkpoint que alcanzó, nunca al siguiente: una
## caída cuesta el tramo entero, igual que al jugador. Solo si el tramo se le
## atraganta (`MAX_RETRIES` intentos) se le empuja al punto siguiente, para que
## la carrera no se quede colgada con un bot que nunca aprende a pasarlo.
func _rescue(from_fall: bool) -> void:
	_rescue_count += 1
	if from_fall:
		_fall_count += 1
		if _index == _fall_wp:
			_fall_streak += 1
		else:
			_fall_wp = _index
			_fall_streak = 1
	_retries += 1
	var point := _checkpoint_index()
	_slow_timer = 0.0
	# Caída o muerte: se vuelve al checkpoint del mapa, no al waypoint suelto.
	# En Lava Vortex `checkpoint_respawn` está apagado y se usa la ruta.
	# Nadando se vuelve al waypoint: un checkpoint seco puede quedar a 40 m y
	# en el abismo eso deja al bot sin aire y sin carrera.
	var use_checkpoint := (
		from_fall and _has_checkpoint and _retries < MAX_RETRIES and not _swimming
	)
	# Tres caídas en el mismo punto: el salto o la plataforma no salen con su
	# carril. Se le deja en el waypoint siguiente para que la carrera avance.
	if from_fall and _fall_streak >= 3:
		point = mini(_index, _path_points().size() - 1)
		use_checkpoint = false
		_fall_streak = 0
	elif _retries >= MAX_RETRIES:
		_shortcut_count += 1
		_retries = 0
		# Se le deja en el waypoint que perseguia (el siguiente checkpoint): al
		# llegar, `_advance_waypoint` mueve el objetivo. Avanzar tambien
		# `_index` saltaba un tramo entero y provocaba mas caidas.
		point = mini(point + 1, _path_points().size() - 1)
		use_checkpoint = false
	if OS.is_debug_build():
		print(
			(
				"BOT RESCATE id=%d desde=%s wp=%d -> checkpoint %d"
				% [get_instance_id(), global_position, _index, point]
			)
		)
	if use_checkpoint:
		# Se sale desde el punto de ruta del checkpoint, no desde su marcador:
		# el marcador puede caer al borde de un hueco y el bot volvía a caer.
		_index = clampi(_checkpoint_wp + 1, 1, _path_points().size() - 1)
		global_position = (_path_points()[_checkpoint_wp] as Vector3) + Vector3(0.0, 0.7, 0.0)
	else:
		var target: Vector3 = _path_points()[point]
		global_position = target + Vector3(0.0, 0.7, 0.0)
	velocity = Vector3.ZERO
	# Al teletransportar el cuerpo, el `body_exited` del agua no siempre llega:
	# se fuerza una revisión para nadar o correr según dónde haya caído.
	_water_check_timer = 0.0
	_swimming = false
	clear_swim_depth()
	clear_swim_band()
	_knockback = Vector3.ZERO
	_external = Vector3.ZERO
	_jump_request = 0.0
	_best_distance = 9999.0
	_progress_time = 0.0
	_hold_time = 0.0
	_stuck_center = 0.0
	_center_tried = false
	_sweeper_commits.clear()
	_pendulum_commits.clear()


## Último corredor en pie en la fase de lava: gana ahí mismo, sin llegar a la
## meta. Se cierra la carrera como si hubiera cruzado.
func win_now() -> void:
	if _dead or _finished:
		return
	_finish()


func _finish() -> void:
	if _finished:
		return
	_finished = true
	velocity = Vector3.ZERO
	set_physics_process(false)
	_play_anim("Cheer", 0.2)
	if _rig:
		_rig.set_state("idle")
	var elapsed := float(Time.get_ticks_msec() - _start_ms) / 1000.0
	finished.emit(self, elapsed)


## Hazards can shove bots too (sweeper, pendulum, balls).
func apply_push(force: Vector3) -> void:
	# El golpe se nota según su fuerza, como al jugador: uno flojo apenas
	# empuja y uno fuerte tambalea. En un puente estrecho se recorta para no
	# tirarlo al vacío, pero en Lava Vortex (pasillo de 2,4 m) entra casi entero.
	var corridor := _path_lane_width(mini(_index, maxi(_path_points().size() - 1, 0)))
	var narrow := corridor < 1.2
	# En Lava Vortex el golpe entra casi entero; en los circuitos de pasarelas
	# se recorta como antes para no tirar al bot al vacío en cada barrido.
	var cap := (
		8.0
		if path_corridor and corridor >= 1.2
		else (6.0 if corridor >= 2.0 else 3.4)
	)
	# En una plataforma móvil de 4 m un empujón normal tira al bot al hueco:
	# se agarra al borde y solo le llega un golpe corto.
	if _near_moving_platform():
		cap = minf(cap, 2.0)
	var strength := Vector2(force.x, force.z).length()
	_knockback += Vector3(force.x, 0.0, force.z).limit_length(cap)
	velocity.y = maxf(velocity.y, force.y)
	if strength >= 4.0:
		var stagger := clampf(0.25 + strength * 0.04, 0.3, 0.85)
		# En una pasarela de 0,4 m un aturdimiento largo lo tira al vacío.
		if narrow or _near_moving_platform():
			stagger = minf(stagger, 0.4 if narrow else 0.15)
		elif not path_corridor:
			stagger = minf(stagger, 0.35)
		_stumble_time = maxf(_stumble_time, stagger)
	elif strength > 1.5:
		_stumble_time = maxf(_stumble_time, 0.2)
	slow(0.8, clampf(0.72 - strength * 0.02, 0.6, 0.7))


## Trampoline launch. Kept explicit so the bot cancels any pending ledge
## jump instead of immediately re-requesting one.
func bounce(strength: float) -> void:
	velocity.y = strength
	_jump_request = 0.0
	_jump_cooldown = 0.6


func launch(impulse: Vector3) -> void:
	_knockback += Vector3(impulse.x, 0.0, impulse.z)
	velocity.y = maxf(velocity.y, impulse.y)
	_stumble_time = maxf(_stumble_time, 0.2)


## Light shove used by the first sweeper: no stumble, just knockback.
func apply_push_soft(force: Vector3) -> void:
	_knockback += Vector3(force.x, 0.0, force.z)
	velocity.y = maxf(velocity.y, force.y)
	slow(0.6, 0.72)


## Empujes externos que van enteros (el balancín, por ejemplo): el bot recibe
## el mismo deslizamiento que el jugador.
func add_external_velocity(velocity_delta: Vector3) -> void:
	_external += velocity_delta


## El viento entra por su propio canal para que el bot pueda inclinarse hacia
## él: recibe el empuje entero y devuelve `WIND_LEAN` con su velocidad, igual
## que un jugador que empuja el stick a contraviento. Con el resto del empuje
## sigue siendo arrastrado de lado y puede acabar tirándose del puente.
func add_wind_velocity(push: Vector3) -> void:
	_external += push + Vector3(-push.x, 0.0, -push.z) * WIND_LEAN


## Deslizamiento del balancín: se aplica entero, como al jugador, para que la
## tabla volcada no sea un obstáculo que solo sufre el humano.
func add_slide_velocity(push: Vector3) -> void:
	_external += push


func add_belt_velocity(belt: Vector3) -> void:
	if belt.length_squared() < 0.0001:
		return
	# Cinta que va de frente o de espaldas: entra entera, como al jugador
	# (GateBelt y la galería inversa se notan). Cinta lateral: se limita a lo
	# que un corredor puede contrarrestar, o los empuja fuera de la pista.
	var to_target := _target_position() - global_position
	var forward := Vector3(to_target.x, 0.0, to_target.z)
	var along := 0.0
	if forward.length_squared() > 0.0001:
		along = absf(belt.normalized().dot(forward.normalized()))
	_external += belt * 0.7 if along > 0.6 else belt.limit_length(3.2)


func is_stunned() -> bool:
	return _stumble_time > 0.0


## Golpe duro: el barrido y los martillos llaman aquí igual que al jugador.
## Sin este método los bots cruzaban el barrido sin tambalearse.
func stun(duration: float = -1.0) -> void:
	if _dead or _finished:
		return
	_stumble_time = maxf(_stumble_time, 0.4 if duration < 0.0 else duration)


## Si lleva demasiado tiempo sin moverse, algo lo tiene bloqueado: primero
## vuelve a su checkpoint y, si sigue igual, se salta el waypoint.
func _tick_watchdog(delta: float) -> void:
	if _dead:
		return
	if not _watch_armed:
		_watch_armed = true
		_watch_anchor = global_position
		return
	if global_position.distance_to(_watch_anchor) > 1.2:
		_watch_anchor = global_position
		_watch_time = 0.0
		return
	if _stumble_time > 0.0:
		return
	_watch_time += delta
	if _watch_time < 14.0:
		return
	_watch_time = 0.0
	_watch_fails += 1
	if _watch_fails >= 3:
		_watch_fails = 0
		_advance_waypoint()
	else:
		_rescue(false)


## Punto que le acaba de costar el tramo: lo rodea unos segundos para no
## volver a meterse en el mismo erizo, tinta o abanico de coral.
func avoid_point(point: Vector3) -> void:
	_dodge = global_position - point
	if _dodge.length_squared() < 0.01:
		_dodge = Vector3.UP
	_dodge = _dodge.normalized()
	_dodge_time = 4.0


## Golpe letal de un hazard (géiser, erizo que mata, fuego): le cuesta el
## tramo, igual que al jugador, y vuelve a su último checkpoint.
func burn() -> void:
	if _dead or _finished:
		return
	_rescue(true)


## Alias genérico que usan algunos obstáculos para el golpe letal.
func lose_segment() -> void:
	burn()


## Saltos sobre la barra del sweeper, para las pruebas de comportamiento.
func get_sweeper_jump_count() -> int:
	return _sweeper_jumps


## Exposed for diagnostics/tests.
func get_lane() -> float:
	return _lane


func get_waypoint_index() -> int:
	return _index


func get_waypoint_count() -> int:
	return _path_points().size()


## Number of times the watchdog had to put the bot back on the course.
func get_rescue_count() -> int:
	return _rescue_count


## Caídas al vacío del bot.
func get_fall_count() -> int:
	return _fall_count


## Saltos por encima de obstáculos bajos, para las pruebas de comportamiento.
func get_obstacle_jump_count() -> int:
	return _obstacle_jumps


## Veces que ha habido que empujarlo hacia delante (último recurso).
func get_shortcut_count() -> int:
	return _shortcut_count

## Estilo del bot, para la cámara del espectador y los tests.
func get_style() -> String:
	return _style


## La lava se lo ha llevado: el bot queda fuera de la carrera.
signal died(bot: Node3D)

var _dead: bool = false


func is_swimming() -> bool:
	return _swimming


func is_dead() -> bool:
	return _dead


## La lava acaba con el bot igual que con el jugador: se queda inmóvil, deja
## de competir y no vuelve a la pista ni con rescates. Se hunde y desaparece.
func die_in_lava() -> void:
	if _dead or _finished:
		return
	_dead = true
	_swimming = false
	velocity = Vector3.ZERO
	_knockback = Vector3.ZERO
	_external = Vector3.ZERO
	_jump_request = 0.0
	clear_swim_depth()
	clear_swim_band()
	# Ni gravedad, ni rescates, ni meta: a partir de aqui el bot no hace nada.
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	_play_anim("Jump_Land", 0.2)
	if _rig:
		_rig.set_state("idle")
	died.emit(self)
	await get_tree().create_timer(0.9).timeout
	if is_instance_valid(self):
		visible = false


## Entra o sale del agua. Lo llaman las zonas de agua del circuito abisal,
## igual que al jugador.
func set_swimming(value: bool) -> void:
	if _swimming == value:
		return
	_swimming = value
	if _swimming:
		velocity.y = minf(velocity.y, 1.5)
		_jump_request = 0.0
		# En el agua no se tropieza: nadar ya cuesta lo suyo.
		_stumble_time = 0.0
	else:
		clear_swim_depth()
		clear_swim_band()
		if velocity.y > 0.0:
			velocity.y = minf(velocity.y, 2.0)


func set_swim_depth(target_y: float) -> void:
	_swim_depth = target_y
	_has_swim_depth = true


func clear_swim_depth() -> void:
	_has_swim_depth = false


func set_swim_band(min_y: float, max_y: float) -> void:
	_swim_band_min = min_y
	_swim_band_max = maxf(min_y, max_y)
	_has_swim_band = true


func clear_swim_band() -> void:
	_has_swim_band = false
	_swim_band_min = -1.0e9
	_swim_band_max = 1.0e9


## La franja del tramo evita que el bot se cuele por encima o por debajo del
## pasillo de obstáculos.
func _clamp_swim_band() -> void:
	if not _has_swim_band:
		return
	var y := global_position.y
	if y > _swim_band_max:
		global_position.y = _swim_band_max
		velocity.y = minf(velocity.y, 0.0)
	elif y < _swim_band_min:
		global_position.y = _swim_band_min
		velocity.y = maxf(velocity.y, 0.0)


## Revisa por posición si el bot sigue dentro de una zona de agua. Un rescate
## lo teletransporta y el `body_exited` del `Area3D` no siempre se emite.
func _tick_water_state(delta: float) -> void:
	_water_check_timer -= delta
	if _water_check_timer > 0.0:
		return
	_water_check_timer = 0.5
	var tree := get_tree()
	if tree == null:
		return
	var inside := false
	for zone in tree.get_nodes_in_group("water_zones"):
		if not is_instance_valid(zone) or not (zone is Node3D):
			continue
		if not zone.has_method("contains_point"):
			continue
		if not bool(zone.call("contains_point", global_position)):
			continue
		inside = true
		if zone.has_method("apply_to"):
			zone.call("apply_to", self)
		break
	if not inside and _swimming:
		set_swimming(false)


## Rayo de verdad en tres dimensiones: el de correr aplana la Y y no vale
## dentro del agua, donde la salida casi siempre está hacia arriba.
func _wall_blocking_3d(direction: Vector3, distance: float) -> bool:
	if direction.length_squared() < 0.0001:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var origin := global_position + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(
		origin, origin + direction.normalized() * distance, 1
	)
	query.exclude = [get_rid()]
	return not space.intersect_ray(query).is_empty()


## Atasco nadando: se prueban direcciones hasta encontrar una libre. Subir
## pegado a la pared va primero, que es como se sube de un tramo a la isla.
func _swim_detour(dir: Vector3) -> Vector3:
	var forward := Vector3(dir.x, 0.0, dir.z)
	if forward.length_squared() < 0.0001:
		forward = Vector3(0.0, 0.0, -1.0)
	forward = forward.normalized()
	var up := (forward * 0.25 + Vector3.UP).normalized()
	var down := (forward * 0.25 + Vector3.DOWN).normalized()
	var candidates: Array[Vector3] = [
		up,
		(forward + Vector3.UP * 0.9).normalized(),
		down,
		(forward + Vector3.DOWN * 0.9).normalized(),
		(forward + Vector3(1.0, 0.0, 0.0) * 0.9).normalized(),
		(forward + Vector3(-1.0, 0.0, 0.0) * 0.9).normalized(),
	]
	for candidate in candidates:
		if not _wall_blocking_3d(candidate, 2.4):
			return candidate
	return up


## El bot nada como el jugador: el cuerpo se tumba hacia delante y bracea, en
## vez de ir corriendo erguido por el agua.
func _animate_swim_visual(delta: float) -> void:
	if _model == null or not is_instance_valid(_model):
		return
	_swim_time += delta
	_model.rotation.x = lerpf(_model.rotation.x, deg_to_rad(SWIM_PITCH_DEGREES), 5.0 * delta)
	var stroke := 1.0 + sin(_swim_time * 6.4) * 0.02
	_model.scale = Vector3(
		_model_scale.x / stroke, _model_scale.y * stroke, _model_scale.z / stroke
	)
	_model.position.y = _model_base_y + sin(_swim_time * 3.2) * 0.035


## Fuera del agua el modelo vuelve a su sitio, de pie y sin bracear.
func _reset_swim_visual(delta: float) -> void:
	if _model == null or not is_instance_valid(_model):
		return
	if absf(_model.rotation.x) < 0.01 and _model.scale.is_equal_approx(_model_scale):
		return
	_model.rotation.x = lerpf(_model.rotation.x, 0.0, 10.0 * delta)
	_model.scale = _model.scale.lerp(_model_scale, clampf(10.0 * delta, 0.0, 1.0))
	_model.position.y = lerpf(_model.position.y, _model_base_y, 10.0 * delta)


## ¿El punto al que corre el bot es agua? En el abismo el muelle termina en el
## agua: ahí no se salta, se entra nadando.
func _water_ahead(direction: Vector3) -> bool:
	if _water_zones.is_empty():
		return false
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return false
	var probe := global_position + flat.normalized() * 2.6
	for zone in _water_zones:
		if not is_instance_valid(zone) or not (zone is Node3D):
			continue
		if not zone.has_method("contains_point"):
			continue
		var level := Vector3(probe.x, (zone as Node3D).global_position.y, probe.z)
		if bool(zone.call("contains_point", level)):
			return true
	return false


## Compuertas de arrecife del abismo. Cada compuerta tiene cuatro marcas
## luminosas (`ReefGateNGlow*`) que dibujan el rectángulo del paso: de ellas
## sale el centro exacto del agujero, sin depender de datos horneados a mano.
var _gates: Array[Dictionary] = []

var _gates_scanned: bool = false


func _scan_gates() -> void:
	if _gates_scanned:
		return
	_gates_scanned = true
	var tree := get_tree()
	if tree == null:
		return
	var marks: Dictionary = {}
	for node in tree.root.find_children("ReefGate*", "", true, false):
		if not (node is Node3D):
			continue
		var label := String(node.name)
		if not label.contains("Glow"):
			continue
		var rest := label.trim_prefix("ReefGate")
		var digits := ""
		for ch in rest:
			if ch >= "0" and ch <= "9":
				digits += ch
			else:
				break
		if digits.is_empty():
			continue
		var side := rest.trim_prefix(digits).trim_prefix("Glow")
		var point: Vector3 = (node as Node3D).global_position
		var entry: Dictionary = marks.get(digits, {})
		if side == "L":
			entry["left"] = point.x
			entry["z"] = point.z
		elif side == "R":
			entry["right"] = point.x
		elif side == "B":
			entry["bottom"] = point.y
		elif side == "T":
			entry["top"] = point.y
		else:
			continue
		marks[digits] = entry
	for key in marks.keys():
		var mark: Dictionary = marks[key]
		if not (
			mark.has("left") and mark.has("right") and mark.has("bottom") and mark.has("top")
		):
			continue
		_gates.append(
			{
				"z": float(mark.get("z", 0.0)),
				"x": (float(mark["left"]) + float(mark["right"])) * 0.5,
				"y": (float(mark["bottom"]) + float(mark["top"])) * 0.5,
				"width": absf(float(mark["right"]) - float(mark["left"])),
				"height": absf(float(mark["top"]) - float(mark["bottom"])),
			}
		)
	_gates.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return float(a["z"]) > float(b["z"])
	)


## Punto al que nadar cuando hay una compuerta por delante: primero se alinea
## delante del hueco y, en los últimos metros, apunta justo al agujero.
func _gate_guide(target: Vector3) -> Vector3:
	_scan_gates()
	if _gates.is_empty():
		return target
	var chosen: Dictionary = {}
	var closest := 1.0e9
	for gate in _gates:
		var gate_z := float(gate["z"])
		var dz := global_position.z - gate_z
		# Compuertas por delante y cerca; ya pasadas se ignoran.
		if dz < -0.8 or dz > 20.0:
			continue
		if dz < closest:
			closest = dz
			chosen = gate
	if chosen.is_empty():
		return target
	var hole := Vector3(float(chosen["x"]), float(chosen["y"]), float(chosen["z"]))
	# Cada bot cruza el hueco por su esquina: sin esto todos apuntaban al centro
	# exacto y el pelotón nadaba en fila india.
	# Las compuertas llevan un erizo y una medusa a 2,1 m del centro: el paso
	# seguro es el hueco entre los dos, no la esquina del marco.
	var safe_w := minf(float(chosen.get("width", 9.0)) * 0.5 - 1.4, 0.95)
	var safe_h := minf(float(chosen.get("height", 9.0)) * 0.5 - 1.3, 0.75)
	hole.x += clampf(_lane * 1.6 + _swim_bias.x * 0.8, -safe_w, safe_w)
	hole.y += clampf(_swim_bias.y * 1.2, -safe_h, safe_h)
	if closest > 7.0:
		hole.z += 6.0
	else:
		hole.z -= 2.5
	return hole


## Si la compuerta ya quedó atrás y el waypoint perseguido está antes de ella,
## se avanza: volver a por él metía al bot otra vez por el agujero al revés.
func _pass_gates_behind() -> void:
	_scan_gates()
	if _gates.is_empty():
		return
	var points := _path_points()
	if points.is_empty():
		return
	var target: Vector3 = points[mini(_index, points.size() - 1)]
	for gate in _gates:
		var gate_z := float(gate["z"])
		if global_position.z > gate_z - 0.6:
			continue
		if target.z <= gate_z - 0.6:
			continue
		_advance_waypoint()
		return


## Natación: sin gravedad y rumbo en tres dimensiones. Si entre el bot y su
## waypoint hay una compuerta de arrecife, primero se centra en su hueco y lo
## cruza por el agujero. El hazard marino sigue empujando igual.
func _swim_step(delta: float, target: Vector3) -> void:
	_pass_gates_behind()
	var seek := _gate_guide(target)
	var guided := seek != target
	if not guided:
		# Sin compuerta cerca, el waypoint también se abre a los lados y en
		# altura: cada bot traza su propia diagonal dentro del túnel.
		seek += Vector3(
			clampf(_lane * 1.6 + _swim_bias.x * 1.2, -1.8, 1.8), _swim_bias.y * 1.0, 0.0
		)
	var to_seek := seek - global_position
	var dir := (
		to_seek.normalized()
		if to_seek.length_squared() > 0.0001
		else Vector3(0.0, 0.0, -1.0)
	)
	# Guiado por el hueco de la compuerta manda el hueco: los empujones de
	# esquivar y separarse se recortan para no meterlo contra el marco.
	var avoid_scale := 0.6 if guided else 1.0
	dir = (dir + _avoidance() * 0.5 + _ocean_avoid() * avoid_scale).limit_length(1.0)
	if _dodge_time > 0.0:
		dir = (dir + _dodge * 1.4).limit_length(1.0)
	var swim_sep := _separation()
	if swim_sep != Vector3.ZERO:
		dir = (dir + swim_sep * (0.25 if guided else 0.45)).limit_length(1.0)
	# Si el waypoint está por encima se empieza a subir ya: llegar a la pared de
	# la isla a la cota de crucero era quedarse pegado a ella.
	if to_seek.y > 1.5:
		dir = (dir + Vector3.UP * 0.9).limit_length(1.0)
	# Con una compuerta guiada manda su hueco y se cruza de frente. La búsqueda
	# a ciegas (bajar y subir pegado a la pared) queda para paredes sin
	# compuerta: es la que dejaba a los bots dando vueltas contra el panel.
	var blocked := false
	if not guided:
		# Sondeo en 3D y, si hay pared, se prueban direcciones de verdad: subir
		# pegado a ella es la primera (así se sale del agua a la isla).
		blocked = _wall_blocking_3d(dir, 2.8)
	if blocked:
		dir = _swim_detour(dir)
	var holding := _should_hold()
	if holding:
		_hold_time += delta
		if _hold_time > _hold_limit:
			holding = false
	if blocked:
		# Buscar el hueco de la compuerta no cuenta como estar atascado.
		_hold_time = 0.0
	var speed := (
		0.0
		if holding or _stumble_time > 0.0
		else swim_speed * lerpf(0.9, 1.05, _skill) * _swim_style
	)
	speed *= _slow_scale()
	velocity = dir * speed + _knockback + _external
	_external = Vector3.ZERO
	_knockback = _knockback.move_toward(Vector3.ZERO, 10.0 * delta)
	# Nadar no acumula caída: la vertical va limitada para no atravesar el
	# techo del túnel ni salir disparado al salir del agua.
	velocity.y = clampf(velocity.y, -swim_speed, swim_speed)
	move_and_slide()
	_clamp_swim_band()
	_face(Vector3(dir.x, 0.0, dir.z), delta)
	# Nadar se ve como nada el jugador: el cuerpo se tumba y bracea.
	_play_anim("Walking_A")
	_stride_target = RUN_CLIP_SPEED
	_apply_stride(delta)
	_animate_swim_visual(delta)
	if _rig:
		_rig.set_state("run")
	_tick_progress(delta, to_seek.length(), holding or blocked)


## Plataforma móvil cercana bajo los pies. Si el bot se ha escurrido por un
## borde, se le devuelve encima sin contarlo como caída: las plataformas de
## 4 m no perdonan un pie fuera y no hay forma de agarrarse.
func _catch_platform_fall() -> bool:
	for platform in _hazard_platforms:
		if not is_instance_valid(platform) or not (platform is Node3D):
			continue
		var delta: Vector3 = global_position - (platform as Node3D).global_position
		if absf(delta.x) > 4.0 or delta.z > 2.0 or delta.z < -14.0:
			continue
		if delta.y > -0.8 or delta.y < -8.0:
			continue
		global_position = (platform as Node3D).global_position + Vector3(0.0, 1.2, 0.0)
		velocity = Vector3.ZERO
		_knockback = Vector3.ZERO
		_external = Vector3.ZERO
		_jump_request = 0.0
		return true
	return false


## Reflejo de borde: si a un lado del bot ya no hay suelo, se cierra hacia el
## centro. Es lo que evita que la espiral del volcán se lo coma tras un
## empujón del pistón o del barrido.
func _edge_guard() -> Vector3:
	if not is_on_floor():
		return Vector3.ZERO
	var corridor := _path_lane_width(mini(_index, _path_points().size() - 1))
	if corridor < 1.6:
		return Vector3.ZERO
	var ahead := _target_position() - global_position
	var dir := Vector3(ahead.x, 0.0, ahead.z)
	if dir.length_squared() < 0.01:
		return Vector3.ZERO
	dir = dir.normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var guard := Vector3.ZERO
	for s: float in [1.0, -1.0]:
		var probe := global_position + side * s * 1.6
		if not _ground_at(probe):
			guard -= side * s * 1.6
	return guard


## ¿Hay un muro en esa dirección a menos de `distance`? Los muros del abismo
## son compuertas con un hueco: saber que hay pared es el primer paso para
## encontrar el paso.
func _wall_blocking(direction: Vector3, distance: float) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var forward := Vector3(direction.x, 0.0, direction.z)
	if forward.length_squared() < 0.0001:
		return false
	forward = forward.normalized()
	var origin := global_position + Vector3.UP * 0.6
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * distance, 1)
	query.exclude = [get_rid()]
	return not space.intersect_ray(query).is_empty()


## Esquiva lateral de muros al correr: si hay pared de frente, se prueba a
## pasarla por un lado. En el agua manda la búsqueda vertical.
func _wall_avoid(direction: Vector3) -> Vector3:
	var forward := Vector3(direction.x, 0.0, direction.z)
	if forward.length_squared() < 0.0001:
		return Vector3.ZERO
	forward = forward.normalized()
	if not _wall_blocking(forward, 3.2):
		return Vector3.ZERO
	var side := Vector3(-forward.z, 0.0, forward.x)
	for bias: float in [0.45, -0.45, 0.9, -0.9]:
		var candidate := (forward + side * bias).normalized()
		if not _wall_blocking(candidate, 3.2):
			return side * bias * 1.5
	return Vector3.ZERO


## ¿Hueco ancho delante? Hay suelo donde se salta pero no tres metros y pico
## más allá: toca coger carrerilla.
func _gap_further(direction: Vector3) -> bool:
	var forward := Vector3(direction.x, 0.0, direction.z)
	if forward.length_squared() < 0.0001:
		return false
	forward = forward.normalized()
	if _ground_at(global_position + forward * 3.4):
		return false
	return _ground_ahead(direction)


## ¿Hay suelo en ese punto? Lo usa el reflejo de borde.
func _ground_at(point: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	# Ventana generosa hacia arriba: en una rampa el suelo de tres metros más
	# allá está más alto que los pies y una sonda baja no lo vería.
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 1.4, point + Vector3.DOWN * 3.6, 1
	)
	query.exclude = [get_rid()]
	return not space.intersect_ray(query).is_empty()


## Empuje lateral para no pisar al que va delante. Solo cuenta a los bots, y
## solo si están cerca y a la misma altura: dos corredores en pisos distintos
## de la espiral no se estorban.
func _separation() -> Vector3:
	var push := Vector3.ZERO
	for other in _peers:
		if other == self or not is_instance_valid(other) or not (other is Node3D):
			continue
		var delta: Vector3 = global_position - (other as Node3D).global_position
		if absf(delta.y) > 1.6:
			continue
		delta.y = 0.0
		var distance := delta.length()
		if distance < 0.01 or distance > 2.6:
			continue
		# El de delante estorba más, pero el de al lado también separa: sin
		# esto el pelotón se apilaba en el mismo metro cuadrado.
		var weight := 1.0 if delta.z > 0.0 else 0.6
		push += delta.normalized() * (1.0 - distance / 2.6) * weight
	return push.limit_length(0.8)


## Reflejo contra erizos, medusas y demás hazards marinos: se aparta del que
## tiene al lado, en tres dimensiones.
func _ocean_avoid() -> Vector3:
	var push := Vector3.ZERO
	for hazard in _ocean_hazards:
		if not is_instance_valid(hazard) or not (hazard is Node3D):
			continue
		var kind := String(hazard.get("touch_override"))
		if kind == "":
			kind = String(hazard.get("touch_kind"))
		# Solo se esquiva lo que mata; lo que empuja o aturde se recibe como el
		# jugador. Rodear también esos hazards sacaba al bot de su compuerta.
		if kind != "kill":
			continue
		var delta: Vector3 = global_position - (hazard as Node3D).global_position
		var reach := 3.6
		var distance := delta.length()
		if distance > reach:
			continue
		if distance < 0.05:
			continue
		push += delta.normalized() * (1.0 - distance / reach) * 1.9
	return push.limit_length(1.1)


## Tiempo hasta que un brazo del sweeper vuelve a pasar por el ángulo del bot.
func _bar_time_to(bot_angle: float, bar_angle: float, spin: float) -> float:
	var turn := TAU / absf(spin)
	var best := turn
	for offset in [0.0, PI]:
		var gap := wrapf(bot_angle - bar_angle - offset, -PI, PI)
		var t := gap / spin
		if t <= 0.0:
			t += turn
		best = minf(best, t)
	return best


## Barridos, aspas, péndulos, géiseres y cortinas se cruzan esperando su hueco.
## Saltar cerca de uno de ellos es peor que quedarse quieto.
func _hazard_timing_near() -> bool:
	var lists := [
		_hazard_sweepers, _hazard_rotors, _hazard_pendulums, _hazard_geysers, _hazard_curtains
	]
	for list in lists:
		for hazard in list:
			if not is_instance_valid(hazard) or not (hazard is Node3D):
				continue
			var delta: Vector3 = global_position - (hazard as Node3D).global_position
			if delta.z > -5.0 and delta.z < 0.3 and absf(delta.x) < 3.2 and absf(delta.y) < 2.6:
				return true
	return false


## Altura del suelo en un punto, o NAN si no hay suelo bajo él.
func _ground_height(point: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return NAN
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 1.4, point + Vector3.DOWN * 3.6, 1
	)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var position: Vector3 = hit["position"]
	return position.y


## ¿Hay un obstáculo bajo justo delante? Hace falta que se pueda saltar por
## encima y que haya suelo al otro lado; si es una pared, se rodea.
func _low_obstacle_ahead(direction: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var forward := Vector3(direction.x, 0.0, direction.z)
	if forward.length_squared() < 0.0001:
		return false
	forward = forward.normalized()
	if _hazard_timing_near():
		return false
	var origin := global_position + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * _jump_look, 1)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	# Los pistones de pasillo no se saltan: su golpe lateral tiene que empujar
	# al bot igual que al jugador. En la espiral sí se saltan: allí el empujón
	# lo tira a la lava y el tramo no se puede pasar de otra forma.
	var collider: Variant = hit.get("collider")
	if not path_corridor and collider is Node and _in_group_up(collider as Node, "pistons"):
		return false
	# Un obstáculo vertical, no la propia cuesta del suelo.
	var normal: Vector3 = hit["normal"]
	if absf(normal.y) > 0.55:
		return false
	# El borde tiene que ser bajo: una pared alta no se salta, se rodea.
	var point: Vector3 = hit["position"]
	if point.y - global_position.y > 0.85:
		return false
	# Si ya lo está rozando, saltar ahora no sirve de nada.
	var ahead := point.distance_to(origin)
	if ahead < 0.8:
		return false
	# Dos sondas de aterrizaje, a la misma altura: si el borde es ancho y alto
	# (un muro de hielo) el suelo de detrás está más arriba y no se salta; y
	# tampoco se salta hacia un borde corto que no da para aterrizar.
	var landing_a := _ground_height(global_position + forward * (ahead + 0.8))
	var landing_b := _ground_height(global_position + forward * (ahead + 1.6))
	if (
		is_nan(landing_a)
		or is_nan(landing_b)
		or absf(landing_a - global_position.y) > 0.35
		or absf(landing_b - global_position.y) > 0.35
	):
		return false
	# Aire libre por encima del obstáculo.
	var head := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.1, point + Vector3.UP * 1.7, 1
	)
	head.exclude = [get_rid()]
	if not space.intersect_ray(head).is_empty():
		return false
	return true


## Bola de frente, para el salto del acróbata.
func _ball_ahead() -> bool:
	for ball in _hazard_balls:
		if not is_instance_valid(ball) or not (ball is Node3D):
			continue
		if ball.is_in_group("lava_geysers"):
			continue
		var delta: Vector3 = (ball as Node3D).global_position - global_position
		if (
			delta.z < 0.5
			and delta.z > -3.2
			and absf(delta.x) < 1.4
			and delta.y > 0.4
			and delta.y < 3.5
		):
			return true
	return false
