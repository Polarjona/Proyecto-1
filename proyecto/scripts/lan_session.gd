extends Node

## Autoload: partida LAN del torneo.
##
## Todos los jugadores de la red local corren las cinco rondas del torneo y
## suman puntos según el puesto de cada ronda. El anfitrión manda: reparte las
## plazas, decide cuándo arranca cada ronda y publica la clasificación. Cada
## equipo simula a su propio corredor y manda su posición; los demás corredores
## se ven como muñecos interpolados, así que cada jugador siente su mando al
## instante y los obstáculos le afectan en su propia máquina.

signal lobby_updated
signal status_message(text: String, error: bool)
signal hosts_found(hosts: Array)
signal round_go(round_index: int)
signal results_received(data: Dictionary)
signal session_ended(reason: String)
signal peer_left(id: int)
signal remote_state(id: int, position: Vector3, yaw: float, speed: float, flags: int)

const GAME_ID := "tumble_rush_lan"

const DEFAULT_PORT := 7777

const DISCOVERY_PORT := 7778

const MAX_PLAYERS := 8

const ROUNDS := 5

## Puntos por puesto. El octavo y los siguientes se llevan 1 punto.
const POINTS := [10, 8, 6, 5, 4, 3, 2, 1]

const GO_TIMEOUT := 15.0

## Margen extra sobre el doble del tiempo de bronce antes de cerrar una ronda
## con los que sigan en pista. Evita que un jugador ausente bloquee el torneo.
const ROUND_GRACE := 30.0

const MIN_ROUND_TIME := 180.0

const MAX_ROUND_TIME := 600.0

## El anfitrión avisa por UDP cada segundo para que los clientes vean la sala
## sin escribir una IP. Es una emisión a la red local, nada sale a Internet.
const BEACON_INTERVAL := 1.0

## Tiempo que se deja leer la clasificación antes de pasar solo a la ronda
## siguiente. El anfitrión siempre puede adelantarse con el botón.
const AUTO_NEXT_DELAY := 8.0

const HOST_TTL := 6.0

## Líneas del registro de avisos de búsqueda que se guardan.
const DISCOVERY_LOG_LINES := 40

var is_host: bool = false

var in_session: bool = false

var match_active: bool = false

var in_race: bool = false

## Plazas que clasifican en la ronda en curso de la sala. La calcula la sesión
## al empezar la ronda y la lee el HUD.
var round_places: int = 0

## Últimos avisos de búsqueda de salas. Sirve para saber qué lado del firewall
## falla: si el anfitrión escribe "aviso enviado" y el invitado no escribe
## "aviso recibido", lo que se pierde es el paquete, no el juego.
var discovery_log: Array[String] = []

## Avisos de sala recibidos desde que empezó la última búsqueda.
var beacons_received: int = 0

## Evita cambiar dos veces a la misma escena si el anfitrión cierra la sala
## mientras el invitado ya está saliendo.
var _returning_to_menu: bool = false

var players: Array = []

var round_index: int = 0

var _local_name: String = ""

var _local_character: String = ""

var _port: int = DEFAULT_PORT

var _match_players: Array = []

var _points: Dictionary = {}

var _finish_order: Array[int] = []

var _finish_times: Dictionary = {}

var _dnf: Dictionary = {}

var _last_state: Dictionary = {}

var _last_results: Dictionary = {}

var _ready_ids: Dictionary = {}

var _round_go: int = 0

var _round_started_ms: int = 0

var _round_deadline_ms: int = 0

var _published: bool = false

## Momento en que el anfitrión pasa solo a la ronda siguiente. 0 = no está
## programado (ronda en curso, final o vuelta al lobby).
var _auto_next_ms: int = 0

var _welcomed: bool = false

var _beacon: PacketPeerUDP

var _beacon_clock: float = 0.0

var _discovery: PacketPeerUDP

var _hosts: Dictionary = {}

var _last_prune_ms: int = 0

const LAN_RACE_SCRIPT := preload("res://scripts/lan_race.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_local_character = _safe_character(SaveManager.character_id())
	_local_name = _clean_name(String(SaveManager.get_setting("lan_name", _default_name())))
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	get_tree().scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	_stop_beacon()
	if _discovery != null:
		_discovery.close()
		_discovery = null


func _process(delta: float) -> void:
	_poll_discovery()
	if _beacon != null:
		_beacon_clock -= delta
		if _beacon_clock <= 0.0:
			_beacon_clock = BEACON_INTERVAL
			_send_beacon()
	if not is_host or not in_session or not match_active or not in_race:
		return
	var now := Time.get_ticks_msec()
	if _round_go != round_index:
		if _round_started_ms > 0 and now - _round_started_ms > int(GO_TIMEOUT * 1000.0):
			_go_round()
		return
	if not _published and _round_deadline_ms > 0 and now >= _round_deadline_ms:
		_publish_results()
	# La ronda ya está decidida: se deja leer la clasificación y se pasa solo a
	# la siguiente. Nadie tiene que buscar el botón, que además necesita ratón.
	if _published and _auto_next_ms > 0 and now >= _auto_next_ms:
		_auto_next_ms = 0
		request_next_round()


# --- Lobby ------------------------------------------------------------------


func default_port() -> int:
	return DEFAULT_PORT


func local_name() -> String:
	return _local_name


func local_character() -> String:
	return _local_character


func set_local_name(value: String) -> void:
	_local_name = _clean_name(value)
	SaveManager.set_setting("lan_name", _local_name)
	_push_local_profile()


func set_local_character(id: String) -> void:
	_local_character = _safe_character(id)
	_push_local_profile()


func local_id() -> int:
	var id := multiplayer.get_unique_id()
	return id if id > 0 else 1


func is_online() -> bool:
	if not in_session:
		return false
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED


func is_in_match() -> bool:
	return match_active


func local_ip() -> String:
	for address in IP.get_local_addresses():
		if address.contains(":") or address.begins_with("127."):
			continue
		if (
			address.begins_with("192.168.")
			or address.begins_with("10.")
			or _is_private_172(address)
		):
			return address
	var addresses := IP.get_local_addresses()
	return String(addresses[0]) if not addresses.is_empty() else "127.0.0.1"


func _is_private_172(address: String) -> bool:
	if not address.begins_with("172."):
		return false
	var parts := address.split(".")
	if parts.size() < 2:
		return false
	var second := int(parts[1])
	return second >= 16 and second <= 31


func host_game(display_name: String, port: int = DEFAULT_PORT) -> String:
	if in_session:
		return tr("Ya estás en una sala")
	_reset_session()
	_returning_to_menu = false
	_local_name = _clean_name(display_name)
	_local_character = _safe_character(SaveManager.character_id())
	SaveManager.set_setting("lan_name", _local_name)
	_port = port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(_port, MAX_PLAYERS - 1)
	if err != OK:
		return tr("No se pudo crear la sala (puerto %d)") % port
	# El estado debe estar listo antes de conectar el peer: un cliente puede
	# entrar y registrar en el mismo frame en que el servidor empieza a escuchar.
	is_host = true
	in_session = true
	players = [
		{
			"id": 1,
			"name": _local_name,
			"character": _local_character,
			"host": true,
		}
	]
	multiplayer.multiplayer_peer = peer
	_start_beacon()
	lobby_updated.emit()
	return ""


func join_game(address: String, display_name: String, port: int = DEFAULT_PORT) -> String:
	if in_session:
		return tr("Ya estás en una sala")
	_reset_session()
	_returning_to_menu = false
	_local_name = _clean_name(display_name)
	_local_character = _safe_character(SaveManager.character_id())
	SaveManager.set_setting("lan_name", _local_name)
	var target := address.strip_edges()
	if target.contains(":"):
		var parts := target.split(":")
		target = parts[0]
		if parts.size() > 1 and parts[1].is_valid_int():
			port = int(parts[1])
	if target.is_empty():
		target = "127.0.0.1"
	_port = port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target, _port)
	if err != OK:
		return tr("No se pudo conectar")
	# `connected_to_server` puede llegar en el mismo frame del cambio de peer.
	# Si `in_session` sigue en falso, el invitado se queda conectado pero sin
	# registrar: nunca aparece en el lobby ni recibe las rondas.
	is_host = false
	in_session = true
	players = []
	multiplayer.multiplayer_peer = peer
	return ""


## Cierra la sala y avisa a los demás. El anfitrión manda el aviso antes de
## cortar la conexión; un cliente solo pide que lo quiten de la lista.
func leave() -> void:
	if not in_session:
		return
	var peer := multiplayer.multiplayer_peer
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		if is_host:
			_session_closed.rpc(tr("El anfitrión cerró la sala"))
		else:
			_client_leaving.rpc_id(1)
		await get_tree().create_timer(0.15, true).timeout
	_close_peer()
	_reset_session()


func leave_and_return() -> void:
	var was_racing := in_race
	if in_session:
		await leave()
	if was_racing:
		_go_to_menu()


func _go_to_menu() -> void:
	if _returning_to_menu:
		return
	_returning_to_menu = true
	get_tree().paused = false
	GameSession.reset()
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")


func _push_local_profile() -> void:
	if not in_session:
		return
	if is_host:
		for entry: Dictionary in players:
			if int(entry.get("id", 0)) == 1:
				entry["name"] = _local_name
				entry["character"] = _local_character
		_broadcast_roster()
		lobby_updated.emit()
	elif is_online():
		_update_profile.rpc_id(1, _local_name, _local_character)


func players_count() -> int:
	return players.size()


func match_count() -> int:
	if not _match_players.is_empty():
		return _match_players.size()
	return maxi(players.size(), 1)


func match_roster() -> Array:
	return _match_players


func slot_of(id: int) -> int:
	for i in _match_players.size():
		if int(_match_players[i].get("id", -1)) == id:
			return i
	return 0


func player_name(id: int) -> String:
	for entry: Dictionary in _match_players:
		if int(entry.get("id", -1)) == id:
			return String(entry.get("name", ""))
	for entry: Dictionary in players:
		if int(entry.get("id", -1)) == id:
			return String(entry.get("name", ""))
	return ""


func host_name() -> String:
	for entry: Dictionary in players:
		if bool(entry.get("host", false)):
			return String(entry.get("name", ""))
	return ""


func last_results() -> Dictionary:
	return _last_results


# --- Partida ----------------------------------------------------------------


func start_match() -> void:
	if not is_host or not in_session or match_active:
		return
	if players.is_empty():
		return
	match_active = true
	_match_players = players.duplicate(true)
	_points = {}
	for entry: Dictionary in _match_players:
		_points[int(entry.get("id", 0))] = 0
	_start_round(1)


func request_next_round() -> void:
	if not is_host or not match_active or _last_results.is_empty():
		return
	if round_index >= ROUNDS:
		return_to_lobby()
	else:
		_start_round(round_index + 1)


func return_to_lobby() -> void:
	if not is_host:
		return
	_return_lobby.rpc()
	_do_return_lobby()


func _do_return_lobby() -> void:
	if not in_race:
		return
	match_active = false
	in_race = false
	_last_results = {}
	get_tree().paused = false
	GameSession.reset()
	get_tree().change_scene_to_file("res://scenes/menu/main_menu.tscn")


func _start_round(next_round: int) -> void:
	round_index = clampi(next_round, 1, ROUNDS)
	_trim_disconnected()
	in_race = true
	_finish_order.clear()
	_finish_times.clear()
	_dnf.clear()
	_last_state.clear()
	_ready_ids.clear()
	_round_go = 0
	_round_started_ms = Time.get_ticks_msec()
	_round_deadline_ms = 0
	_published = false
	_auto_next_ms = 0
	_last_results = {}
	_begin_round_rpc.rpc(round_index, _match_players)
	_begin_round_local(round_index)


## En la segunda ronda en adelante solo corren los que siguen conectados.
func _trim_disconnected() -> void:
	if _match_players.size() <= 1:
		return
	var keep: Array = []
	for entry: Dictionary in _match_players:
		var id := int(entry.get("id", 0))
		if id == 1 or _is_peer_connected(id):
			keep.append(entry)
	if not keep.is_empty():
		_match_players = keep


func _begin_round_local(value: int) -> void:
	# Plazas que clasifican: la tabla del torneo acotada a los jugadores que hay.
	# Con poca gente las primeras rondas clasifican a todos y la criba llega en
	# las últimas. Se calcula aquí y aquí solo; el HUD lee `round_places`.
	round_places = clampi(
		GameSession.qualifiers_for_round(value), 1, maxi(_match_players.size(), 1)
	)
	GameSession.start_lan(value)
	get_tree().paused = false
	get_tree().change_scene_to_file(GameSession.level_path)


@rpc("authority", "call_remote", "reliable")
func _begin_round_rpc(value: int, roster: Array) -> void:
	if is_host or not in_session:
		return
	_match_players = roster.duplicate(true)
	round_index = value
	match_active = true
	in_race = true
	_round_go = 0
	_begin_round_local(value)


func _go_round() -> void:
	if not is_host or _published:
		return
	if _round_go == round_index:
		return
	_round_go = round_index
	_round_deadline_ms = Time.get_ticks_msec() + int(_round_seconds() * 1000.0)
	_round_go_rpc.rpc(round_index)
	round_go.emit(round_index)


func _round_seconds() -> float:
	var info := get_tree().get_first_node_in_group("level_info") as LevelInfo
	var bronze := 120.0
	if info != null:
		bronze = maxf(info.bronze_time, 30.0)
	return clampf(bronze * 2.2 + ROUND_GRACE, MIN_ROUND_TIME, MAX_ROUND_TIME)


func has_round_go(value: int) -> bool:
	return _round_go > 0 and _round_go == value


func report_level_ready() -> void:
	if not in_session or not in_race:
		return
	var id := local_id()
	if is_host:
		_ready_ids[id] = true
		_check_all_ready()
	elif is_online():
		_level_ready.rpc_id(1)


func _check_all_ready() -> void:
	if not is_host or _round_go == round_index:
		return
	for entry: Dictionary in _match_players:
		var id := int(entry.get("id", 0))
		if id == 1:
			if not _ready_ids.has(1):
				return
		elif _is_peer_connected(id) and not _ready_ids.has(id):
			return
	_go_round()


## Snapshots del corredor local. Posición, giro, velocidad y banderas:
## bit 1 = ha llegado a meta, bit 2 = sin meta, bit 4 = nadando.
func send_state(position: Vector3, yaw: float, speed: float, flags: int) -> void:
	if not in_session or not in_race:
		return
	if is_host:
		_last_state[local_id()] = {"pos": position}
		_state.rpc(local_id(), position, yaw, speed, flags)
	else:
		_relay_state.rpc_id(1, position, yaw, speed, flags)


func report_finish(time: float) -> void:
	if not in_session or not match_active or not in_race:
		return
	if is_host:
		_record_finish(local_id(), time)
	elif is_online():
		_report_finish.rpc_id(1, time)


func report_dnf(reason: String) -> void:
	if not in_session or not match_active or not in_race:
		return
	if is_host:
		_record_dnf(local_id(), reason)
	elif is_online():
		_report_dnf.rpc_id(1, reason)


func _record_finish(id: int, time: float) -> void:
	if _published or _finish_times.has(id) or _dnf.has(id):
		return
	if not _in_match(id):
		return
	_finish_times[id] = time
	_finish_order.append(id)
	_check_round_done()


func _record_dnf(id: int, reason: String) -> void:
	if _published or _dnf.has(id):
		return
	if not _in_match(id):
		return
	_dnf[id] = reason
	_check_round_done()


func _in_match(id: int) -> bool:
	for entry: Dictionary in _match_players:
		if int(entry.get("id", -1)) == id:
			return true
	return false


func _check_round_done() -> void:
	if not is_host or _published or not in_race:
		return
	# Las plazas que clasifican ya están llenas: la ronda está decidida y no se
	# espera a los que siguen corriendo. Quedan sin meta y eliminados.
	if round_places < _match_players.size() and _finish_order.size() >= round_places:
		_publish_results()
		return
	for entry: Dictionary in _match_players:
		var id := int(entry.get("id", 0))
		if id == 1:
			continue
		if not _is_peer_connected(id):
			if not _dnf.has(id):
				_dnf[id] = "left"
			continue
		if not _finish_times.has(id) and not _dnf.has(id):
			return
	if not _finish_times.has(1) and not _dnf.has(1):
		return
	_publish_results()


func _publish_results() -> void:
	if not is_host or _published:
		return
	_published = true
	var places := round_places
	var filled := _finish_order.size() >= places
	for entry: Dictionary in _match_players:
		var id := int(entry.get("id", 0))
		if not _finish_times.has(id) and not _dnf.has(id):
			_dnf[id] = "spots" if filled else "timeout"
	var info := get_tree().get_first_node_in_group("level_info") as LevelInfo
	var rows: Array = []
	var order: Array[int] = []
	for id in _finish_order:
		if _in_match(id):
			order.append(id)
	var dnf_ids: Array[int] = []
	for entry: Dictionary in _match_players:
		var id := int(entry.get("id", 0))
		if not _finish_times.has(id):
			dnf_ids.append(id)
	dnf_ids.sort_custom(
		func(a: int, b: int) -> bool: return _progress_of(a, info) > _progress_of(b, info)
	)
	for id in dnf_ids:
		order.append(id)
	for i in order.size():
		var id := order[i]
		var finished := _finish_times.has(id)
		# Clasificar es llegar dentro de las plazas. Quien no entra con las
		# plazas ya llenas queda eliminado del torneo de la sala.
		var qualified := finished and i + 1 <= places
		var points := 0
		if finished:
			points = int(POINTS[i]) if i < POINTS.size() else 1
			_points[id] = int(_points.get(id, 0)) + points
		rows.append(
			{
				"id": id,
				"name": player_name(id),
				"character": _character_of(id),
				"position": i + 1,
				"time": float(_finish_times.get(id, -1.0)),
				"points": points,
				"total": int(_points.get(id, 0)),
				"dnf": not finished,
				"qualified": qualified,
				"eliminated": filled and not qualified,
				"connected": id == 1 or _is_peer_connected(id),
			}
		)
	var final := round_index >= ROUNDS
	var champion := 0
	if final:
		champion = _champion(rows)
	var data := {
		"lan": true,
		"round": round_index,
		"rounds": ROUNDS,
		"final": final,
		"level_name": info.display_name if info != null else "",
		"level_id": info.level_id if info != null else "",
		"rows": rows,
		"auto_next_delay": 0.0 if final else AUTO_NEXT_DELAY,
		"champion": champion,
		"points": _points.duplicate(),
	}
	_round_results.rpc(data)
	_handle_results(data)
	# Fuera de la final el anfitrión pasa solo a la ronda siguiente. En la final
	# el botón lleva al lobby y esa decisión se queda en sus manos.
	if not final:
		_auto_next_ms = Time.get_ticks_msec() + int(AUTO_NEXT_DELAY * 1000.0)


func _champion(rows: Array) -> int:
	var best_id := 0
	var best_points := -1
	var best_position := 1 << 30
	for row: Dictionary in rows:
		var id := int(row.get("id", 0))
		var points := int(_points.get(id, 0))
		var position := int(row.get("position", 999))
		if (
			points > best_points
			or (points == best_points and position < best_position)
		):
			best_points = points
			best_position = position
			best_id = id
	return best_id if best_points > 0 else 0


func _progress_of(id: int, info: LevelInfo) -> float:
	var entry: Variant = _last_state.get(id, null)
	if not (entry is Dictionary):
		return -1.0
	var pos: Vector3 = entry.get("pos", Vector3.ZERO)
	if info != null:
		return info.progress_at(pos)
	return 0.0


func _character_of(id: int) -> String:
	for entry: Dictionary in _match_players:
		if int(entry.get("id", -1)) == id:
			return String(entry.get("character", CharacterCatalog.default_id()))
	return CharacterCatalog.default_id()


func _handle_results(data: Dictionary) -> void:
	_last_results = data
	var totals: Dictionary = data.get("points", {})
	if totals is Dictionary:
		_points = totals.duplicate()
	results_received.emit(data)


func _on_scene_changed() -> void:
	if not in_session or not in_race:
		return
	var scene := get_tree().current_scene
	if scene == null or not scene.has_node("RaceManager"):
		return
	if get_tree().get_first_node_in_group("lan_race") != null:
		return
	var race := LAN_RACE_SCRIPT.new() as Node
	race.name = "LanRace"
	scene.add_child(race)


func _is_peer_connected(id: int) -> bool:
	if id == 0:
		return false
	if id == 1:
		return true
	if multiplayer.multiplayer_peer == null:
		return false
	return multiplayer.get_peers().has(id)


# --- Red --------------------------------------------------------------------


func _on_connected_to_server() -> void:
	if not in_session or is_host:
		return
	_register.rpc_id(1, _local_name, _local_character)


func _on_connection_failed() -> void:
	if not in_session:
		return
	_close_peer()
	_reset_session()
	status_message.emit(tr("No se pudo conectar"), true)


func _on_server_disconnected() -> void:
	if is_host or not in_session:
		return
	_do_session_end(tr("El anfitrión cerró la sala"))


func _on_peer_disconnected(id: int) -> void:
	if not is_host:
		return
	var kept: Array = []
	for entry: Dictionary in players:
		if int(entry.get("id", 0)) == id:
			continue
		kept.append(entry)
	players = kept
	peer_left.emit(id)
	_peer_gone.rpc(id)
	if match_active and in_race and _in_match(id) and not _finish_times.has(id) and not _dnf.has(id):
		_dnf[id] = "left"
	_broadcast_roster()
	lobby_updated.emit()
	_check_all_ready()
	_check_round_done()


func _do_session_end(reason: String) -> void:
	if not in_session:
		return
	var was_racing := in_race
	_close_peer()
	_reset_session()
	session_ended.emit(reason)
	status_message.emit(reason, true)
	if was_racing:
		_go_to_menu()


func _close_peer() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _reset_session() -> void:
	is_host = false
	in_session = false
	match_active = false
	in_race = false
	round_index = 0
	players = []
	_match_players = []
	_points = {}
	_finish_order.clear()
	_finish_times.clear()
	_dnf.clear()
	_last_state.clear()
	_last_results = {}
	_ready_ids.clear()
	_round_go = 0
	_round_started_ms = 0
	_round_deadline_ms = 0
	_published = false
	_auto_next_ms = 0
	round_places = 0
	_welcomed = false
	_stop_beacon()
	scan_hosts(false)


func _broadcast_roster() -> void:
	if is_host:
		_roster.rpc(players)


func _default_name() -> String:
	var name := OS.get_environment("USERNAME")
	if name.strip_edges().is_empty():
		name = "Jugador"
	return name


func _clean_name(value: String) -> String:
	var text := value.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	text = text.substr(0, 16)
	return text if not text.is_empty() else _default_name()


func _safe_character(id: String) -> String:
	return id if CharacterCatalog.ids().has(id) else CharacterCatalog.default_id()


# --- Descubrimiento de salas ------------------------------------------------


## Anota una línea del registro de avisos y la escribe en la salida estándar,
## que es lo que se mira cuando la sala no aparece en otro equipo.
func _log_discovery(text: String) -> void:
	var line := "%s %s" % [Time.get_time_string_from_system(), text]
	discovery_log.append(line)
	if discovery_log.size() > DISCOVERY_LOG_LINES:
		discovery_log.pop_front()
	print("[LAN] ", line)


## Activa o apaga la escucha de salas. Con `active` se limpia la lista: cada
## búsqueda empieza de cero y no deja salas fantasma.
func scan_hosts(active: bool) -> void:
	if not active:
		if _discovery != null:
			_discovery.close()
			_discovery = null
		_hosts.clear()
		return
	if _discovery != null:
		return
	var udp := PacketPeerUDP.new()
	udp.set_broadcast_enabled(true)
	beacons_received = 0
	if udp.bind(DISCOVERY_PORT, "0.0.0.0") != OK:
		_log_discovery("no se pudo escuchar en el puerto %d" % DISCOVERY_PORT)
		# Sin el puerto de búsqueda no llega ningún aviso: mejor decirlo que
		# dejar la lista en «Buscando salas…» para siempre.
		status_message.emit(tr("No se pudo buscar salas. Revisa el firewall."), true)
		return
	_discovery = udp
	_hosts.clear()
	_last_prune_ms = Time.get_ticks_msec()
	_log_discovery("escuchando avisos en el puerto %d" % DISCOVERY_PORT)
	hosts_found.emit([])


func discovered_hosts() -> Array:
	var list: Array = _hosts.values()
	list.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return String(a.get("name", "")) < String(b.get("name", ""))
	)
	return list


func _start_beacon() -> void:
	_stop_beacon()
	var udp := PacketPeerUDP.new()
	if udp.bind(0) != OK:
		return
	udp.set_broadcast_enabled(true)
	udp.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_beacon = udp
	_beacon_clock = 0.0


func _stop_beacon() -> void:
	if _beacon != null:
		_beacon.close()
		_beacon = null


func _send_beacon() -> void:
	# Durante una partida no se anuncia la sala: quien entre ahora no podría
	# jugar. El aviso vuelve solo al terminar y volver al lobby.
	if _beacon == null or not in_session or match_active:
		return
	var payload := {
		"game": GAME_ID,
		"name": _local_name,
		"players": players.size(),
		"max": MAX_PLAYERS,
		"port": _port,
	}
	var error := _beacon.put_packet(JSON.stringify(payload).to_utf8_buffer())
	if error == OK:
		_log_discovery("aviso enviado como «%s»" % _local_name)
	else:
		_log_discovery("el aviso no salió (error %d)" % error)


func _poll_discovery() -> void:
	if _discovery == null:
		return
	var now := Time.get_ticks_msec()
	var changed := false
	while _discovery.get_available_packet_count() > 0:
		var packet := _discovery.get_packet()
		var ip := _discovery.get_packet_ip()
		var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if not (parsed is Dictionary):
			_log_discovery("paquete ilegible de %s" % ip)
			continue
		var info: Dictionary = parsed
		if String(info.get("game", "")) != GAME_ID:
			_log_discovery("paquete ajeno de %s: otro programa usa el puerto" % ip)
			continue
		var port := int(info.get("port", DEFAULT_PORT))
		var key := "%s:%d" % [ip, port]
		var previous: Dictionary = _hosts.get(key, {})
		beacons_received += 1
		if previous.is_empty():
			_log_discovery("aviso recibido de %s · «%s»" % [ip, String(info.get("name", "?"))])
		if (
			previous.is_empty()
			or int(previous.get("players", -1)) != int(info.get("players", 0))
			or String(previous.get("name", "")) != String(info.get("name", ""))
		):
			changed = true
		_hosts[key] = {
			"address": ip,
			"port": port,
			"name": String(info.get("name", "?")),
			"players": int(info.get("players", 0)),
			"max": int(info.get("max", MAX_PLAYERS)),
			"seen": now,
		}
	if now - _last_prune_ms > 1000:
		_last_prune_ms = now
		var stale: Array = []
		for key: String in _hosts:
			if now - int(_hosts[key].get("seen", 0)) > int(HOST_TTL * 1000.0):
				stale.append(key)
		for key: String in stale:
			_hosts.erase(key)
			changed = true
	if changed:
		hosts_found.emit(discovered_hosts())


# --- RPC --------------------------------------------------------------------


@rpc("any_peer", "call_remote", "reliable")
func _register(display_name: String, character: String) -> void:
	if not is_host or not in_session:
		return
	var id := multiplayer.get_remote_sender_id()
	if match_active:
		_notice.rpc_id(id, tr("Torneo en curso"), true)
		_kick(id)
		return
	if players.size() >= MAX_PLAYERS and not _has_player(id):
		_notice.rpc_id(id, tr("Sala llena"), true)
		_kick(id)
		return
	var clean := _clean_name(display_name)
	var valid_character := _safe_character(character)
	if _has_player(id):
		for entry: Dictionary in players:
			if int(entry.get("id", 0)) == id:
				entry["name"] = clean
				entry["character"] = valid_character
				break
	else:
		players.append(
			{"id": id, "name": clean, "character": valid_character, "host": false}
		)
	_broadcast_roster()
	lobby_updated.emit()
	_notice.rpc_id(id, tr("Te has unido a la sala"), false)


func _has_player(id: int) -> bool:
	for entry: Dictionary in players:
		if int(entry.get("id", 0)) == id:
			return true
	return false


func _kick(id: int) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer != null:
		peer.disconnect_peer(id)


@rpc("any_peer", "call_remote", "reliable")
func _update_profile(display_name: String, character: String) -> void:
	if not is_host or not in_session or match_active:
		return
	var id := multiplayer.get_remote_sender_id()
	for entry: Dictionary in players:
		if int(entry.get("id", 0)) == id:
			entry["name"] = _clean_name(display_name)
			entry["character"] = _safe_character(character)
			break
	_broadcast_roster()
	lobby_updated.emit()


@rpc("any_peer", "call_remote", "reliable")
func _client_leaving() -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	var kept: Array = []
	for entry: Dictionary in players:
		if int(entry.get("id", 0)) != id:
			kept.append(entry)
	players = kept
	peer_left.emit(id)
	_peer_gone.rpc(id)
	if match_active and in_race and _in_match(id) and not _finish_times.has(id) and not _dnf.has(id):
		_dnf[id] = "left"
	_broadcast_roster()
	lobby_updated.emit()
	_check_all_ready()
	_check_round_done()


@rpc("authority", "call_remote", "reliable")
func _peer_gone(id: int) -> void:
	if is_host:
		return
	peer_left.emit(id)


@rpc("any_peer", "call_remote", "reliable")
func _level_ready() -> void:
	if not is_host:
		return
	_ready_ids[multiplayer.get_remote_sender_id()] = true
	_check_all_ready()


@rpc("authority", "call_remote", "reliable")
func _roster(roster: Array) -> void:
	if is_host:
		return
	players = roster
	var first := not _welcomed
	_welcomed = true
	lobby_updated.emit()
	if first:
		status_message.emit(tr("Te has unido a la sala"), false)


@rpc("authority", "call_remote", "reliable")
func _notice(text: String, error: bool) -> void:
	status_message.emit(text, error)


@rpc("authority", "call_remote", "reliable")
func _round_go_rpc(value: int) -> void:
	if is_host:
		return
	_round_go = value
	round_go.emit(value)


@rpc("any_peer", "call_remote", "reliable")
func _report_finish(time: float) -> void:
	if not is_host:
		return
	_record_finish(multiplayer.get_remote_sender_id(), time)


@rpc("any_peer", "call_remote", "reliable")
func _report_dnf(reason: String) -> void:
	if not is_host:
		return
	_record_dnf(multiplayer.get_remote_sender_id(), reason)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _relay_state(position: Vector3, yaw: float, speed: float, flags: int) -> void:
	if not is_host or not in_race:
		return
	var id := multiplayer.get_remote_sender_id()
	_last_state[id] = {"pos": position}
	_state.rpc(id, position, yaw, speed, flags)
	remote_state.emit(id, position, yaw, speed, flags)


@rpc("authority", "call_remote", "unreliable_ordered")
func _state(id: int, position: Vector3, yaw: float, speed: float, flags: int) -> void:
	if is_host:
		return
	_last_state[id] = {"pos": position}
	remote_state.emit(id, position, yaw, speed, flags)


@rpc("authority", "call_remote", "reliable")
func _round_results(data: Dictionary) -> void:
	if is_host:
		return
	_handle_results(data)


@rpc("authority", "call_remote", "reliable")
func _return_lobby() -> void:
	if is_host:
		return
	_do_return_lobby()


@rpc("authority", "call_remote", "reliable")
func _session_closed(reason: String) -> void:
	if is_host:
		return
	_do_session_end(reason)
