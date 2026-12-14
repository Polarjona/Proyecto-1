class_name RaceManager

extends Node

## Tracks race time, checkpoints, splits, medal and finish state.
## Persists results through SaveManager (user://profile.json).

signal checkpoint_reached(checkpoint_name: String)

signal split_reached(checkpoint_name: String, split_time: float, delta: float)

signal finished(final_time: float)

signal respawned(penalty: float)

signal time_updated(elapsed: float)

signal best_time_updated(time: float)

signal checkpoints_updated(completed: int, total: int)

signal countdown_tick(value: int)

signal race_started

signal results_ready(data: Dictionary)

## La carrera termina en derrota (lava o vacío en la final sin checkpoints).
signal failed(reason: String)

## El jugador ha caído (lava, vacío o plazas): el director lo usa para saber
## cuántos corredores quedan con vida en la fase de lava.
signal eliminated(reason: String)

@export var time_penalty: float = 2.5

var elapsed_time: float = 0.0

var is_running: bool = true

var is_finished: bool = false

var last_checkpoint: Transform3D = Transform3D.IDENTITY

var has_checkpoint: bool = false

var player: CharacterBody3D

var best_time: float = 0.0

var has_best_time: bool = false

var checkpoints_completed: int = 0

var checkpoints_total: int = 0

var splits: Array[float] = []

var fall_count: int = 0

## Identidad y tiempos del circuito cargado. Se rellenan desde LevelInfo.
var level_id: String = ""

var level_name: String = ""

var gold_time: float = 70.0

var silver_time: float = 95.0

var bronze_time: float = 130.0

var _headless: bool = false

## Resultados que esperan a que la ronda del torneo llene sus plazas: mientras
## tanto los bots siguen corriendo y el jugador mira.
var _pending_results: Dictionary = {}

var _awaiting_field: bool = false

## La cuenta atrás solo arranca una vez. En LAN la lanza el anfitrión cuando
## todos los equipos han cargado el circuito.
var _intro_started: bool = false


func _ready() -> void:
	add_to_group("race_manager")
	# El generador crea este nodo también dentro del editor para hornear la
	# escena: ahí no hay partida y los autoloads son instancias de relleno.
	if Engine.is_editor_hint():
		set_process(false)
		return
	_headless = DisplayServer.get_name() == "headless"
	# Durante la partida solo suenan los efectos y el viento.
	AudioManager.stop_music(false)
	# Wait one frame so checkpoints/player have entered their groups.
	await get_tree().process_frame
	# La escena puede liberarse en ese frame si el anfitrión cierra la sala
	# mientras el invitado todavía está cargando el circuito.
	if not is_inside_tree():
		return
	var info := get_tree().get_first_node_in_group("level_info") as LevelInfo
	if info != null:
		level_id = info.level_id
		level_name = info.display_name
		gold_time = info.gold_time
		silver_time = info.silver_time
		bronze_time = info.bronze_time
	best_time = SaveManager.best_time(level_id)
	has_best_time = SaveManager.has_best(level_id)
	_count_checkpoints()
	player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if player and player.has_method("get_spawn_transform"):
		last_checkpoint = player.get_spawn_transform()
		has_checkpoint = true
	if not GameSession.is_lan():
		SaveManager.register_start()
	best_time_updated.emit(best_time)
	if GameSession.is_lan():
		# La carrera espera la señal del anfitrión. El reloj no corre y el
		# corredor no puede moverse hasta que todos están en la parrilla.
		is_running = false
		_set_player_locked(true)
	elif not _headless:
		_run_intro()


func _process(delta: float) -> void:
	if not is_running or is_finished:
		return
	elapsed_time += delta
	time_updated.emit(elapsed_time)


## Countdown: the clock stays at zero and the player cannot move until the
## light turns green, so a run never starts three seconds late.
## El anfitrión avisa de que todos han cargado: empieza la cuenta atrás de 3.
## En el resto de modos la llamada la hace `_ready`.
func begin_intro() -> void:
	if not GameSession.is_lan() or _intro_started:
		return
	_run_intro()


func _run_intro() -> void:
	if _intro_started:
		return
	_intro_started = true
	is_running = false
	_set_player_locked(true)
	# Give the HUD one beat to connect before the first number. Los temporizadores
	# son pausables: si el tutorial congela el arbol (primera partida), la cuenta
	# atras espera en vez de consumirse detras del panel.
	await get_tree().create_timer(0.2, false).timeout
	if not is_inside_tree():
		return
	for value in [3, 2, 1]:
		countdown_tick.emit(value)
		AudioManager.play_sfx("countdown", 0.0)
		await get_tree().create_timer(0.65, false).timeout
		if not is_inside_tree():
			return
	elapsed_time = 0.0
	is_running = true
	# En una ronda de espectador el jugador no vuelve a coger el mando: sigue
	# mirando a los bots que acaban de arrancar con la cuenta atrás.
	if not GameSession.is_spectator_round():
		_set_player_locked(false)
	time_updated.emit(elapsed_time)
	countdown_tick.emit(0)
	race_started.emit()


func _set_player_locked(locked: bool) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("set_input_locked"):
		player.call("set_input_locked", locked)


## Se acabó la carrera: el jugador suelta el mando y los bots se congelan. Sin
## esto el mundo seguía corriendo detrás del panel de resultados y el puesto
## podía cambiar después de mostrarse.
func _freeze_field() -> void:
	_set_player_locked(true)
	var director := get_tree().get_first_node_in_group("race_director")
	if director != null and director.has_method("freeze_race"):
		director.call("freeze_race")


func register_checkpoint(checkpoint_transform: Transform3D, checkpoint_name: String = "") -> void:
	if is_finished:
		return
	last_checkpoint = checkpoint_transform
	has_checkpoint = true
	var split_time := elapsed_time
	var reference := SaveManager.best_splits(level_id)
	var delta := 0.0
	if checkpoints_completed < reference.size():
		delta = split_time - float(reference[checkpoints_completed])
	splits.append(split_time)
	checkpoints_completed = mini(checkpoints_completed + 1, checkpoints_total)
	checkpoints_updated.emit(checkpoints_completed, checkpoints_total)
	checkpoint_reached.emit(checkpoint_name)
	split_reached.emit(checkpoint_name, split_time, delta)


func respawn_player() -> void:
	if player == null or not has_checkpoint:
		return
	if player.has_method("respawn_at"):
		player.respawn_at(last_checkpoint)
	fall_count += 1
	var penalty := 1.0 if bool(SaveManager.get_setting("assisted", false)) else time_penalty
	elapsed_time += penalty
	if not GameSession.is_lan():
		SaveManager.register_fall()
	respawned.emit(penalty)
	time_updated.emit(elapsed_time)
	GameFeel.flash(Color(1.0, 0.35, 0.4), 0.35)
	GameFeel.shake(2.5)


## Final sin checkpoints: caer en la lava o al vacío acaba la carrera en vez
## de devolver al corredor al último punto. El HUD muestra la derrota y el
## botón para volver al lobby.
func fail_race(reason: String = "lava") -> void:
	if is_finished:
		return
	is_finished = true
	is_running = false
	fall_count += 1
	if GameSession.is_lan():
		# En LAN caer en la lava deja al jugador sin meta y la ronda sigue:
		# el panel de espera lo pinta LanRace cuando llega la clasificación.
		time_updated.emit(elapsed_time)
		eliminated.emit(reason)
		_set_player_locked(true)
		return
	SaveManager.register_fall()
	time_updated.emit(elapsed_time)
	eliminated.emit(reason)
	if GameSession.is_tournament():
		# Eliminado en plena ronda: se sigue mirando a los bots hasta que se
		# llenen las plazas y el panel llega con `publish_pending`.
		_pending_results = _failure_data(reason)
		_awaiting_field = true
		_set_player_locked(true)
		_hand_to_director()
		return
	_freeze_field()
	if not _headless:
		# La pantalla de derrota tiene botones: el cursor vuelve a verse.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	failed.emit(reason)


## Derrota sin meta (lava, vacío o plazas agotadas): mismo formato que los
## resultados para que el HUD pinte un solo panel.
func _failure_data(reason: String) -> Dictionary:
	return {
		"time": elapsed_time,
		"best": best_time,
		"new_best": false,
		"medal": "none",
		"medal_label": "",
		"coins": 0,
		"coins_breakdown": {},
		"coins_total": SaveManager.coins(),
		"position": 0,
		"splits": splits.duplicate(),
		"falls": fall_count,
		"checkpoints": checkpoints_completed,
		"total_checkpoints": checkpoints_total,
		"mode": GameSession.mode,
		"round": GameSession.round,
		"total_rounds": GameSession.total_rounds(),
		"final_round": GameSession.is_final_round(),
		"level_id": level_id,
		"level_name": level_name,
		"gold_time": gold_time,
		"silver_time": silver_time,
		"bronze_time": bronze_time,
		"defeated": true,
		"reason": reason,
	}


## La cámara pasa a los bots: la ronda se sigue mirando desde fuera.
func _hand_to_director() -> void:
	var director := get_tree().get_first_node_in_group("race_director")
	if director != null and director.has_method("begin_spectating"):
		director.call("begin_spectating")


## El director ya tiene la clasificación de la ronda: ahora sí se congela el
## campo y se publica el panel (meta o eliminación). Una ronda mirada entera
## desde fuera no tiene resultado propio y se cierra igualmente.
func publish_pending() -> void:
	if not _awaiting_field:
		_pending_results = _failure_data("spectator")
	_awaiting_field = false
	var data := _pending_results
	_pending_results = {}
	_freeze_field()
	if not _headless:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	results_ready.emit(data)


## Puesto del jugador en la carrera con bots (1 = primero). 0 en clásico.
func player_position() -> int:
	if not GameSession.is_bot_race():
		return 0
	var director := get_tree().get_first_node_in_group("race_director")
	if director == null or not director.has_method("player_position_now"):
		return 0
	return int(director.call("player_position_now"))


func finish_race() -> void:
	if is_finished:
		return
	is_finished = true
	is_running = false
	if GameSession.is_lan():
		# En LAN no se tocan récords ni monedas: el resultado oficial lo lleva
		# el anfitrión. Aquí solo se para el reloj local y se avisa a LanRace.
		time_updated.emit(elapsed_time)
		finished.emit(elapsed_time)
		_set_player_locked(true)
		return
	var medal := SaveManager.medal_for_values(elapsed_time, gold_time, silver_time, bronze_time)
	var position := player_position()
	var info := SaveManager.register_finish(
		elapsed_time,
		fall_count,
		splits.duplicate(),
		position,
		level_id,
		gold_time,
		silver_time,
		bronze_time
	)
	best_time = SaveManager.best_time(level_id)
	has_best_time = SaveManager.has_best(level_id)
	best_time_updated.emit(best_time)
	finished.emit(elapsed_time)

	if not _headless:
		GameFeel.slow_motion(0.6, 0.45)
		GameFeel.flash(Color(1.0, 0.9, 0.35), 0.25)
		# Los resultados se pulsan con el ratón: se suelta el cursor.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var data := {
		"time": elapsed_time,
		"best": best_time,
		"new_best": bool(info.get("new_best", false)),
		"medal": medal,
		"medal_label": SaveManager.medal_label(medal),
		"coins": int(info.get("coins", 0)),
		"coins_breakdown": info.get("coins_breakdown", {}),
		"coins_total": SaveManager.coins(),
		"position": int(info.get("position", 0)),
		"splits": splits.duplicate(),
		"falls": fall_count,
		"checkpoints": checkpoints_completed,
		"total_checkpoints": checkpoints_total,
		"mode": GameSession.mode,
		"round": GameSession.round,
		"total_rounds": GameSession.total_rounds(),
		"final_round": GameSession.is_final_round(),
		"level_id": level_id,
		"level_name": level_name,
		"gold_time": gold_time,
		"silver_time": silver_time,
		"bronze_time": bronze_time,
	}
	data["defeated"] = false
	data["reason"] = ""
	if GameSession.is_tournament():
		# La ronda no está decidida: los bots siguen peleando por las plazas y
		# el panel sale cuando el director llama a `publish_pending`.
		_pending_results = data
		_awaiting_field = true
		_set_player_locked(true)
		_hand_to_director()
		return
	_freeze_field()
	results_ready.emit(data)


func _count_checkpoints() -> void:
	var count := 0
	for node in get_tree().get_nodes_in_group("checkpoints"):
		count += 1
	checkpoints_total = count
	checkpoints_updated.emit(checkpoints_completed, checkpoints_total)
