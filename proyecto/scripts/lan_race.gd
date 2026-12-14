extends Node

## Coordinador de una vuelta LAN dentro del circuito. Coloca a los corredores
## en la parrilla, crea los muñecos de los demás equipos, manda la posición
## propia y pinta el puesto en vivo. El cronómetro y los checkpoints siguen
## siendo del RaceManager local, así que cada jugador compite con las mismas
## reglas que en el modo individual.

const LAN_AVATAR := preload("res://scripts/lan_avatar.gd")

const SEND_INTERVAL := 1.0 / 20.0

const RANK_INTERVAL := 0.25

var _player: CharacterBody3D

var _manager: RaceManager

var _hud: Node

var _level: LevelInfo

var _local_id: int = 0

var _avatars: Dictionary = {}

var _remote_positions: Dictionary = {}

var _remote_flags: Dictionary = {}

var _send_clock: float = 0.0

var _rank_clock: float = 0.0

var _finished: bool = false

var _dnf: bool = false

var _results_shown: bool = false

var _finish_rank: int = 0

var _started: bool = false


func _ready() -> void:
	add_to_group("lan_race")
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	_manager = get_tree().get_first_node_in_group("race_manager") as RaceManager
	_hud = get_tree().get_first_node_in_group("hud")
	_level = get_tree().get_first_node_in_group("level_info") as LevelInfo
	_local_id = LanSession.local_id()
	if _player == null or _manager == null:
		return
	_place_grid()
	_spawn_avatars()
	if not _manager.finished.is_connected(_on_finished):
		_manager.finished.connect(_on_finished)
	if not _manager.eliminated.is_connected(_on_eliminated):
		_manager.eliminated.connect(_on_eliminated)
	LanSession.remote_state.connect(_on_remote_state)
	LanSession.round_go.connect(_on_round_go)
	LanSession.results_received.connect(_on_results)
	LanSession.peer_left.connect(_on_peer_left)
	if _player.has_method("set_input_locked"):
		_player.call("set_input_locked", true)
	LanSession.report_level_ready()
	if LanSession.has_round_go(LanSession.round_index):
		_on_round_go(LanSession.round_index)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _manager == null:
		return
	_send_clock += delta
	if _send_clock >= SEND_INTERVAL:
		_send_clock = 0.0
		_send_state()
	_rank_clock += delta
	if _rank_clock >= RANK_INTERVAL:
		_rank_clock = 0.0
		_update_rank()


func avatar_count() -> int:
	return _avatars.size()


func _send_state() -> void:
	var horizontal := Vector3(_player.velocity.x, 0.0, _player.velocity.z).length()
	var yaw := 0.0
	if _player.has_method("get_facing_yaw"):
		yaw = float(_player.call("get_facing_yaw"))
	var flags := 0
	if _manager.is_finished:
		flags |= 1
	if _dnf:
		flags |= 2
	if _player.has_method("is_swimming") and bool(_player.call("is_swimming")):
		flags |= 4
	LanSession.send_state(_player.global_position, yaw, horizontal, flags)


func _update_rank() -> void:
	if _hud == null or _results_shown:
		return
	var total := LanSession.match_count()
	var places := LanSession.round_places
	var filled := _qualified_count()
	if _finished and _finish_rank > 0:
		if _hud.has_method("show_lan_rank"):
			_hud.call("show_lan_rank", _finish_rank, total, filled, places)
		return
	var mine := _progress_of(_player.global_position, _dnf)
	var rank := 1
	for id: int in _remote_positions:
		var flags := int(_remote_flags.get(id, 0))
		if flags & 2 != 0:
			continue
		# Quien ya cruzó la meta va por delante de quien sigue corriendo.
		if flags & 1 != 0:
			rank += 1
			continue
		var progress := _progress_of(_remote_positions[id], false)
		if progress > mine + 0.0001:
			rank += 1
	if _hud.has_method("show_lan_rank"):
		_hud.call("show_lan_rank", rank, total, filled, places)


## Corredores que ya han cruzado la meta: el propio y los que avisan por red.
func _qualified_count() -> int:
	var filled := 1 if _finished else 0
	for id: int in _remote_flags:
		if int(_remote_flags.get(id, 0)) & 1 != 0:
			filled += 1
	return filled


## Cada equipo suelta el ratón al cruzar la meta o al quedarse fuera: el panel
## de la ronda tiene botones en todas las pantallas.
func _release_cursor() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _progress_of(point: Vector3, finished: bool) -> float:
	if finished:
		return 2.0
	if _level != null:
		return _level.progress_at(point)
	return 0.0


func _place_grid() -> void:
	var base: Transform3D = _player.get_spawn_transform()
	var total := maxi(LanSession.match_count(), 1)
	var slot := clampi(LanSession.slot_of(_local_id), 0, total - 1)
	var spawn := _grid_transform(base, slot, total)
	_player.global_transform = spawn
	if _player.has_method("set_spawn_transform"):
		_player.call("set_spawn_transform", spawn)
	_manager.last_checkpoint = spawn
	_manager.has_checkpoint = true


## Rejilla de salida de cuatro columnas como mucho, centrada en la plataforma.
## La última fila se centra con los jugadores que tenga, no con huecos.
func _grid_transform(base: Transform3D, slot: int, total: int) -> Transform3D:
	var columns := mini(total, 4)
	var rows := int(ceil(float(total) / float(columns)))
	var row := slot / columns
	var in_row := total - row * columns
	in_row = mini(in_row, columns)
	var column := slot % columns
	var x := (float(column) - float(in_row - 1) * 0.5) * 1.7
	var z := float(row) * 1.9
	var result := base
	result.origin += base.basis * Vector3(x, 0.05, z)
	return result


func _spawn_avatars() -> void:
	var base: Transform3D = _player.get_spawn_transform()
	var total := maxi(LanSession.match_count(), 1)
	for entry: Dictionary in LanSession.match_roster():
		var id := int(entry.get("id", 0))
		if id == _local_id:
			continue
		var avatar := LAN_AVATAR.new() as Node3D
		if avatar == null:
			continue
		avatar.name = "LanAvatar%d" % id
		avatar.call("setup", String(entry.get("character", CharacterCatalog.default_id())), String(entry.get("name", "?")))
		add_child(avatar)
		var slot := clampi(LanSession.slot_of(id), 0, total - 1)
		avatar.global_position = _grid_transform(base, slot, total).origin
		_avatars[id] = avatar


func _on_round_go(value: int) -> void:
	if value != LanSession.round_index or _started:
		return
	_started = true
	if _manager.has_method("begin_intro"):
		_manager.call("begin_intro")


func _on_remote_state(id: int, position: Vector3, yaw: float, speed: float, flags: int) -> void:
	if id == _local_id:
		return
	_remote_positions[id] = position
	_remote_flags[id] = flags
	if _avatars.has(id):
		var avatar: Node = _avatars[id]
		if is_instance_valid(avatar) and avatar.is_inside_tree():
			avatar.call("apply_state", position, yaw, speed, flags)


func _on_finished(time: float) -> void:
	if _finished or _dnf:
		return
	_finished = true
	# Puesto al cruzar la meta: los que ya habían llegado van delante.
	_finish_rank = 1
	for id: int in _remote_flags:
		if int(_remote_flags.get(id, 0)) & 1 != 0:
			_finish_rank += 1
	LanSession.report_finish(time)
	_release_cursor()
	if _hud != null and _hud.has_method("show_lan_waiting"):
		_hud.call("show_lan_waiting", true)


func _on_eliminated(_reason: String) -> void:
	if _finished or _dnf:
		return
	_dnf = true
	LanSession.report_dnf(_reason)
	_release_cursor()
	if _hud != null and _hud.has_method("show_lan_waiting"):
		_hud.call("show_lan_waiting", false)


func _on_results(data: Dictionary) -> void:
	if int(data.get("round", 0)) != LanSession.round_index or _results_shown:
		return
	_results_shown = true
	if _player.has_method("set_input_locked"):
		_player.call("set_input_locked", true)
	if _manager != null:
		_manager.set("is_running", false)
		_manager.set("is_finished", true)
	_release_cursor()
	if _hud != null and _hud.has_method("show_lan_results"):
		_hud.call("show_lan_results", data)


func _on_peer_left(id: int) -> void:
	if _avatars.has(id):
		var avatar: Node = _avatars[id]
		_avatars.erase(id)
		if is_instance_valid(avatar):
			avatar.queue_free()
	_remote_positions.erase(id)
	_remote_flags.erase(id)
