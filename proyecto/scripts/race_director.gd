extends Node

## Race director: spawns bots, keeps live standings and decides whether the
## player qualifies. Only active in "bots" and "tournament" modes.

signal rank_updated(rank: int, total: int)

signal qualification_result(qualified: bool, rank: int, qualifiers: int)

signal bot_finished(bot_name: String, rank: int)

## El jugador está fuera de la carrera y la cámara pasa a los bots que siguen.
signal spectating_changed(active: bool)

## Texto para el HUD mientras se especta: a quién se mira y cuántas plazas hay.
signal spectate_status(text: String)

## La ronda del torneo ya tiene sus plazas: llega el turno de los resultados.
signal round_decided

@export var bot_scene: PackedScene

@export var finish_z: float = -205.0

## Z of the starting line and total length of the course, for live ranking.
@export var start_z: float = 5.0

@export var course_length: float = 210.0

var total_racers: int = 0

var player_rank: int = 0

var player_qualified: bool = true

var qualifiers: int = 3

var bot_count: int = 7

var _bots: Array[Node3D] = []

var _finish_order: Array[Node] = []

## Bots que la lava se ha llevado: ya no van a llegar a meta.
var _dead_bots: int = 0

## Fase de lava (Lava Vortex): gana el último que sigue con vida, sin meta.
var _survivor_rule: bool = false

## El jugador ya está fuera: se hunde en la lava o mira desde fuera.
var _player_dead: bool = false

var _player_finished: bool = false

var _manager: RaceManager

var _player: Node3D

var _rank_timer: float = 0.0

var _level_info: LevelInfo

var _spawn_origin: Vector3 = Vector3.ZERO

## La carrera terminó: los bots se quedan quietos y el puesto del panel deja de
## moverse aunque el jugador tarde en cerrarlo.
var _frozen: bool = false

## Torneo: la ronda ya está decidida (plazas llenas) y no se reabre.
var _decided: bool = false

## El jugador mira desde fuera: cámara propia siguiendo a un bot.
var _spectating: bool = false

var _spectate_camera: Camera3D

var _spectate_target: Node3D

var _spectate_index: int = -1

var _spectate_snapped: bool = false

## Órbita libre de la cámara del espectador: el ratón gira y la rueda acerca.
var _spectate_yaw: float = 0.0

var _spectate_pitch: float = 0.32

var _spectate_distance: float = 7.5


func _ready() -> void:
	add_to_group("race_director")
	# Igual que RaceManager: dentro del editor solo se hornea la escena.
	if Engine.is_editor_hint():
		set_process(false)
		set_physics_process(false)
		return
	if not GameSession.is_bot_race():
		set_process(false)
		set_physics_process(false)
		return
	await get_tree().process_frame
	_manager = get_tree().get_first_node_in_group("race_manager") as RaceManager
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_level_info = get_tree().get_first_node_in_group("level_info") as LevelInfo
	if _level_info != null:
		start_z = _level_info.start_z
		finish_z = _level_info.finish_z
		course_length = _level_info.course_length
		_spawn_origin = _level_info.start_position
		# En Lava Vortex la lava acaba con todos: gana el último que siga vivo.
		_survivor_rule = String(_level_info.level_id) == "lava_vortex"
	bot_count = GameSession.bot_count
	qualifiers = GameSession.qualifiers
	# Si el jugador ya está eliminado la ronda se corre entera con bots y él
	# solo mira, así que no ocupa plaza en la parrilla.
	total_racers = bot_count + (0 if GameSession.is_spectator_round() else 1)
	_spawn_bots()
	if _manager != null:
		_manager.finished.connect(_on_player_finished)
		if _manager.has_signal("eliminated"):
			_manager.connect("eliminated", _on_player_eliminated)
	if GameSession.is_spectator_round():
		_sit_out_player()


func _spawn_bots() -> void:
	if bot_scene == null:
		return
	for i in bot_count:
		var bot := bot_scene.instantiate() as Node3D
		if bot == null:
			continue
		var bot_scale := GameSession.bot_speed_scale()
		# La dificultad asistida afloja a los bots un 10 % sin tocar el jugador.
		if bool(SaveManager.get_setting("assisted", false)):
			bot_scale *= 0.9
		bot.set("speed_scale", bot_scale)
		# El mismo bot recorre todos los circuitos: la ruta y la meta viven en
		# LevelInfo. Sin ruta (pivot_push.tscn) conserva su tabla por defecto.
		if _level_info != null:
			bot.set("finish_z", finish_z)
			bot.set("path_corridor", _level_info.path_corridor)
			if _level_info.has_bot_path():
				bot.set("waypoints", _level_info.waypoints)
				bot.set("lane_widths", _level_info.lane_widths)
		# Altura a la que el bot se considera caído. En el abismo se nada diez
		# metros por debajo de la superficie: con el valor de serie (-5) se
		# rescataban en bucle y no avanzaban nunca. Con agua manda el fondo del
		# túnel, que es donde de verdad se ha caído.
		bot.set("respawn_below_y", _bot_respawn_floor())
		# En la final de lava no hay checkpoints: el bot que cae se hunde.
		if _survivor_rule:
			bot.set("checkpoint_respawn", false)
		# Nombre fijo: el HUD y la cámara del espectador lo usan para decir a
		# quién se está siguiendo (Bot1 … Bot23).
		bot.name = "Bot%d" % (i + 1)
		add_child(bot)
		# Parrilla ancha para los 24 del torneo: seis columnas de 2 m y filas
		# cada 1,8 m, que entran de sobra en las salidas de 19 m.
		var column := i % 6
		var row := floori(float(i) / 6.0)
		var x := -5.0 + float(column) * 2.0
		var z := 0.8 + float(row) * 1.8
		bot.global_position = _spawn_origin + Vector3(x, 1.0, z)
		if bot.has_signal("finished"):
			bot.connect("finished", Callable(self, "_on_bot_finished"))
		if bot.has_signal("died"):
			bot.connect("died", Callable(self, "_on_bot_died"))
		_bots.append(bot)


## Suelo de rescate de los bots: por debajo del fondo de las zonas de agua si
## el circuito tiene agua, y si no el de siempre (-5).
func _bot_respawn_floor() -> float:
	var floor_y := -5.0
	for zone in get_tree().get_nodes_in_group("water_zones"):
		if not is_instance_valid(zone) or not (zone is Node3D):
			continue
		var size_value: Variant = (zone as Node3D).get("size")
		if not (size_value is Vector3):
			continue
		var bottom: float = (
			(zone as Node3D).global_position.y - (size_value as Vector3).y * 0.5
		)
		floor_y = minf(floor_y, bottom - 3.0)
	# En el volcán el suelo es el mar de lava: el bot que cae se hunde en ella y
	# muere, así que no se le rescata a media caída por encima de la superficie.
	if get_tree().get_first_node_in_group("lava_sea") != null:
		return -70.0
	return floor_y


func _process(delta: float) -> void:
	if _frozen:
		return
	if _spectating:
		if Input.is_action_just_pressed("spectate_next"):
			spectate_next()
		if (
			InputMap.has_action("spectate_prev")
			and Input.is_action_just_pressed("spectate_prev")
		):
			spectate_previous()
		_update_spectate_camera(delta)
	_rank_timer -= delta
	if _rank_timer > 0.0:
		return
	_rank_timer = 0.25
	var rank := _live_rank()
	if rank > 0:
		rank_updated.emit(rank, total_racers)


## Puesto que consigue el jugador si cruza la meta ahora mismo. Lo consulta el
## RaceManager antes de repartir las monedas.
## Corredores que ya han entrado en las plazas de la ronda. El HUD lo pinta
## como "clasificados/plazas" junto al puesto.
func qualified_filled() -> int:
	return _finish_order.size()


func player_position_now() -> int:
	return _finish_order.size() + 1


func _live_rank() -> int:
	if _player_finished:
		return player_rank
	var progress := _progress_of(_player)
	var rank := 1
	for bot in _bots:
		if is_instance_valid(bot) and _progress_of(bot) > progress:
			rank += 1
	return rank


func _progress_of(racer: Node3D) -> float:
	if racer == null or not is_instance_valid(racer):
		return -1.0
	# El que se ha hundido en la lava ya no cuenta como rival en pista.
	if racer.has_method("is_dead") and bool(racer.call("is_dead")):
		return -1.0
	# El que ya ha cruzado no puede perder el puesto a manos de quien sigue en
	# pista, por muy cerca que esté del último punto.
	if racer in _finish_order:
		return 2.0
	# La medida del avance vive en LevelInfo (por waypoint cuando el circuito
	# no es una línea recta); el HUD usa exactamente la misma.
	if _level_info != null:
		return _level_info.progress_at(racer.global_position)
	if racer.global_position.z <= finish_z:
		return 2.0
	return clampf((start_z - racer.global_position.z) / maxf(course_length, 1.0), 0.0, 1.0)


## Congela la carrera cuando el jugador llega a meta o pierde. Sin esto el
## mundo seguía corriendo detrás del panel de resultados y el puesto que se
## leía podía cambiar después de mostrarse.
func freeze_race() -> void:
	if _frozen:
		return
	_frozen = true
	set_process(false)
	for bot in _bots:
		if is_instance_valid(bot):
			bot.set_physics_process(false)
			bot.set_process(false)


func is_frozen() -> bool:
	return _frozen


## El jugador está mirando desde fuera (o a punto de hacerlo).
func is_spectating() -> bool:
	return _spectating


func _on_bot_finished(bot: Node3D, _time: float) -> void:
	if bot in _finish_order:
		return
	_finish_order.append(bot)
	bot_finished.emit(String(bot.name), _finish_order.size())
	if not _player_finished:
		player_rank = _finish_order.size() + 1
		rank_updated.emit(player_rank, total_racers)
	# Al que estaba mirando ya no le queda nada en pista: se pasa al siguiente.
	if _spectating and bot == _spectate_target:
		spectate_next()
	_check_decided()


## Un bot se ha hundido en la lava: sale de la carrera y la ronda sigue con los
## que quedan. Si era al que se miraba, la cámara pasa al siguiente.
func _on_bot_died(bot: Node3D) -> void:
	_dead_bots += 1
	if _spectating and bot == _spectate_target:
		spectate_next()
	_check_last_survivor()
	_check_decided()


## El jugador ha caído en la lava: a partir de aquí cuenta como uno menos.
func _on_player_eliminated(_reason: String) -> void:
	if _player_finished:
		return
	_player_dead = true
	_check_last_survivor()


## Fase de lava: en cuanto queda un solo corredor con vida, gana directamente,
## sin necesidad de llegar a la meta. Si no queda ninguno, la ronda se cierra
## sin ganador.
func _check_last_survivor() -> void:
	if not _survivor_rule or _decided or _bots.is_empty():
		return
	if not GameSession.is_bot_race():
		return
	var survivor: Node3D = null
	var alive := 0
	for bot in _bots:
		if not is_instance_valid(bot):
			continue
		if bot in _finish_order:
			continue
		if bot.has_method("is_dead") and bool(bot.call("is_dead")):
			continue
		alive += 1
		survivor = bot
	if _player != null and not _player_dead and not _player_finished:
		alive += 1
		survivor = _player
	if alive > 1:
		return
	if alive == 1:
		if survivor == _player:
			# El jugador es el último en pie: se le da la victoria.
			if _manager != null and _manager.has_method("finish_race"):
				_manager.call("finish_race")
		elif survivor != null and survivor.has_method("win_now"):
			survivor.call("win_now")
		return
	# Nadie queda con vida: se cierra la ronda sin ganador.
	_check_decided()


func _on_player_finished(_time: float) -> void:
	if _player_finished:
		return
	_player_finished = true
	player_rank = _finish_order.size() + 1
	player_qualified = player_rank <= qualifiers
	qualification_result.emit(player_qualified, player_rank, qualifiers)
	if not GameSession.is_tournament():
		return
	GameSession.set_player_active(player_qualified)
	# Aunque ya sepa su puesto, la ronda sigue hasta llenar las plazas: se mira
	# a los bots desde fuera y el panel llega cuando la ronda se decide.
	begin_spectating()
	_check_decided()


## Nombre del primero que cruzó la meta (vacío si aún no hay).
func winner_name() -> String:
	if _finish_order.is_empty():
		return ""
	return String(_finish_order[0].name)


## El jugador ya no compite en esta ronda: fuera del camino y mirando desde
## la cámara del espectador.
func _sit_out_player() -> void:
	_player_dead = true
	if _player != null and _player.has_method("set_input_locked"):
		_player.call("set_input_locked", true)
	if _player is CollisionObject3D:
		var body := _player as CollisionObject3D
		body.collision_layer = 0
		body.collision_mask = 0
	begin_spectating(true)


## Cámara propia siguiendo a los bots que siguen en carrera.
func begin_spectating(hide_player: bool = false) -> void:
	if _spectating or _bots.is_empty():
		return
	_spectating = true
	if hide_player and _player != null and is_instance_valid(_player):
		_player.visible = false
	_release_player_camera()
	_spectate_camera = Camera3D.new()
	_spectate_camera.name = "SpectateCamera"
	_spectate_camera.fov = 68.0
	_spectate_camera.far = 900.0
	add_child(_spectate_camera)
	_spectate_camera.current = true
	# El ratón gira la cámara del espectador: se bloquea como en carrera.
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	spectate_next()
	spectating_changed.emit(true)


## La cámara del jugador se apaga y él deja de moverse: sin esto se quedaba
## mirando el arco mientras los bots decidían las plazas.
func _release_player_camera() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	for node in _player.find_children("*", "Camera3D", true, false):
		(node as Camera3D).current = false
	_player.set_physics_process(false)
	if _player.has_method("set_input_locked"):
		_player.call("set_input_locked", true)


## Pasa al siguiente bot que siga corriendo. Con Tab, espacio o el botón de
## arriba del mando se recorren uno a uno, como en una retransmisión.
func spectate_next() -> void:
	_spectate_step(1)


func spectate_previous() -> void:
	_spectate_step(-1)


func _spectate_step(step: int) -> void:
	if _bots.is_empty():
		return
	for _turn in _bots.size():
		_spectate_index = (_spectate_index + step + _bots.size()) % _bots.size()
		var bot := _bots[_spectate_index]
		if (
			is_instance_valid(bot)
			and not (bot in _finish_order)
			and not (bot.has_method("is_dead") and bool(bot.call("is_dead")))
		):
			_spectate_target = bot
			_spectate_snapped = false
			# La cámara arranca detrás del bot nuevo: el giro manual del
			# jugador manda a partir de ahí.
			_spectate_yaw = wrapf(bot.rotation.y + PI, -PI, PI)
			_emit_spectate_status()
			return
	# Todos están en meta: se queda con el último que estaba mirando.


func _emit_spectate_status() -> void:
	if _spectate_target == null or not is_instance_valid(_spectate_target):
		return
	var places := mini(qualifiers, maxi(total_racers, 1))
	var label := String(_spectate_target.name)
	if _spectate_target.has_method("get_style"):
		label += " · " + String(_spectate_target.call("get_style"))
	spectate_status.emit(
		tr("ESPECTANDO · %s (%d/%d en meta)")
		% [label, _finish_order.size(), places]
	)


## Ratón: girar alrededor del bot; rueda: acercarse o alejarse. Es la misma
## idea que la cámara del jugador, pero sin colisiones y mirando siempre al
## corredor que se está siguiendo.
func _unhandled_input(event: InputEvent) -> void:
	if not _spectating:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var motion := event as InputEventMouseMotion
		_spectate_yaw = wrapf(_spectate_yaw - motion.relative.x * 0.006, -PI, PI)
		_spectate_pitch = clampf(
			_spectate_pitch - motion.relative.y * 0.0045, -0.35, 1.05
		)
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			_spectate_distance = clampf(_spectate_distance - 0.9, 3.0, 26.0)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			_spectate_distance = clampf(_spectate_distance + 0.9, 3.0, 26.0)


func _update_spectate_camera(delta: float) -> void:
	if _spectate_camera == null or not is_instance_valid(_spectate_camera):
		return
	if _spectate_target == null or not is_instance_valid(_spectate_target):
		spectate_next()
		if _spectate_target == null:
			return
	# Mando: el stick derecho también gira la cámara del espectador.
	var stick_x := Input.get_axis("camera_left", "camera_right")
	var stick_y := Input.get_axis("camera_up", "camera_down")
	if absf(stick_x) > 0.08 or absf(stick_y) > 0.08:
		_spectate_yaw = wrapf(_spectate_yaw - stick_x * 2.2 * delta, -PI, PI)
		_spectate_pitch = clampf(_spectate_pitch - stick_y * 1.4 * delta, -0.35, 1.05)
	var target := _spectate_target.global_position
	# Esfera alrededor del corredor: se ve la pista que tiene delante desde
	# donde se quiera, también desde arriba en la espiral del volcán.
	var flat := Vector3(sin(_spectate_yaw), 0.0, cos(_spectate_yaw))
	var lift := sin(_spectate_pitch) * _spectate_distance
	var spread := cos(_spectate_pitch) * _spectate_distance
	var wanted := target + flat * spread + Vector3.UP * (lift + 0.9)
	if not _spectate_snapped:
		_spectate_snapped = true
		_spectate_camera.global_position = wanted
	else:
		_spectate_camera.global_position = (
			_spectate_camera.global_position.lerp(wanted, clampf(delta * 8.0, 0.0, 1.0))
		)
	_spectate_camera.look_at(target + Vector3.UP * 0.9, Vector3.UP)


## La ronda tiene sus plazas. Si el jugador seguía en pista se queda fuera; el
## RaceManager publica entonces el panel con la clasificación definitiva.
func _check_decided() -> void:
	if _decided or not GameSession.is_tournament():
		return
	var needed := mini(qualifiers, maxi(total_racers, 1))
	# El jugador también ocupa meta: en la final, el primero que llega cierra la
	# ronda aunque los bots sigan en pista.
	var done := _finish_order.size()
	if _player_finished:
		done = maxi(done, player_rank)
	# Los que se han hundido en la lava ya no llegan: si todos han terminado o
	# muerto, la ronda no puede quedarse esperando para siempre.
	var settled := _finish_order.size() + _dead_bots
	if done < needed and settled < _bots.size():
		return
	_decided = true
	round_decided.emit()
	if not _player_finished and GameSession.player_active:
		# Se agotaron las plazas con el jugador todavía corriendo.
		GameSession.set_player_active(false)
		player_qualified = false
		qualification_result.emit(false, player_rank, qualifiers)
		if _manager != null and _manager.has_method("fail_race"):
			_manager.call("fail_race", "spots")
	if _manager != null and _manager.has_method("publish_pending"):
		_manager.call("publish_pending")
	else:
		freeze_race()
