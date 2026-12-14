extends SceneTree

## Prueba de integración LAN: arranca dos procesos (anfitrión e invitado),
## levanta la sala, juega las cinco rondas del torneo y comprueba el lobby, la
## parrilla, los muñecos remotos, las clasificaciones y el campeón.
##
## Cubre además los dos cortes de una carrera real:
##  - En la ronda 5 (Lava Vortex) el invitado cae en la lava después de que el
##    anfitrión cruce meta. La caída es el último resultado que falta y el
##    anfitrión publica en el acto, sin agotar el tiempo límite.
##  - En una segunda partida el invitado sale a mitad de ronda, también después
##    de que el anfitrión cruce meta: la salida es lo último que falta y el
##    anfitrión publica en el acto, con el que se fue marcado sin meta.
##
##   godot --headless --path . -s res://tools/lan_test.gd -- --role=host
##   godot --headless --path . -s res://tools/lan_test.gd -- --role=client
##
## El puerto 17999 no choca con la partida normal (7777).

const PORT := 17999

## Umbral de sobra para demostrar que no se espera al cierre por tiempo: la
## ronda dura minutos (el doble del bronce + 30 s) y aquí no debe pasar de 5 s.
const PUBLISH_LIMIT_MS := 5000


var _failures: int = 0

var _role: String = "host"

var _lan: Node

var _session: Node


func _initialize() -> void:
	_role = _arg("--role", "host")
	_lan = root.get_node("LanSession")
	_session = root.get_node("GameSession")
	_run()


func _arg(key: String, fallback: String) -> String:
	for value in OS.get_cmdline_user_args():
		if value.begins_with(key + "="):
			return value.substr(key.length() + 1)
	return fallback


func _check(condition: bool, label: String) -> void:
	if condition:
		print("OK:   ", label)
	else:
		print("FAIL: ", label)
		_failures += 1


func _run() -> void:
	await process_frame
	if _role == "host":
		var error: String = _lan.host_game("HostTest", PORT)
		_check(error.is_empty(), "El anfitrión crea la sala")
	else:
		var error: String = _lan.join_game("127.0.0.1", "ClientTest", PORT)
		_check(error.is_empty(), "El invitado inicia la conexión")

	var joined := false
	for _i in 1800:
		if _lan.players.size() >= 2:
			joined = true
			break
		await process_frame
	_check(joined, "Los dos jugadores están en el lobby")
	if not joined:
		_finish()
		return
	if _role == "host":
		await create_timer(0.3, true).timeout
		_lan.start_match()

	var local_player_id := int(_lan.local_id())
	var final_results: Dictionary = {}
	for round_number in range(1, 6):
		var manager := await _wait_manager(round_number)
		_check(manager != null, "Ronda %d: el circuito está cargado" % round_number)
		if manager == null:
			_finish()
			return
		await create_timer(0.2, true).timeout
		_check(
			String(manager.get("level_id")) == String(_session.call("level_id", round_number - 1)),
			"Ronda %d: %s" % [round_number, String(manager.get("level_name"))]
		)
		var race := get_first_node_in_group("lan_race")
		_check(
			race != null and int(race.call("avatar_count")) == 1,
			"Ronda %d: cada equipo ve al otro corredor" % round_number
		)
		var running := await _wait_running(manager)
		_check(running, "Ronda %d: la cuenta atrás termina y el reloj corre" % round_number)
		if not running:
			_finish()
			return
		var lava_round := round_number == 5
		var finish_ms := 0
		if lava_round and _role == "client":
			# El invitado se mete de verdad en el área de la lava: el propio
			# LavaRise detecta el cuerpo y llama a fail_race("lava"). El
			# anfitrión ya ha cruzado meta y la caída es lo último que falta.
			await create_timer(0.9, true).timeout
			var lava := get_first_node_in_group("lava_sea") as Node3D
			var player := get_first_node_in_group("player") as Node3D
			_check(lava != null and player != null, "Ronda 5: hay lava y corredor")
			if lava != null and player != null:
				var surface := float(lava.call("current_surface"))
				player.global_position = Vector3(
					lava.global_position.x, surface - 1.5, lava.global_position.z
				)
				var fell := false
				for _i in 240:
					if bool(manager.get("is_finished")):
						fell = true
						break
					await physics_frame
				_check(fell, "Ronda 5: el invitado cae de verdad en la lava")
		else:
			await create_timer(0.4, true).timeout
			if _role == "host":
				finish_ms = Time.get_ticks_msec()
			manager.call("finish_race")
		final_results = await _wait_results(round_number)
		var latency := Time.get_ticks_msec() - finish_ms if finish_ms > 0 else 0
		_check(not final_results.is_empty(), "Ronda %d: llega la clasificación" % round_number)
		if final_results.is_empty():
			_finish()
			return
		var hud := get_first_node_in_group("hud")
		_check(
			hud != null and bool(hud.get("_results_shown")),
			"Ronda %d: el panel de resultados se abre" % round_number
		)
		var rows: Array = final_results.get("rows", [])
		_check(rows.size() == 2, "Ronda %d: la tabla tiene dos corredores" % round_number)
		var finished := 0
		var dnf := 0
		for row: Dictionary in rows:
			if bool(row.get("dnf", false)):
				dnf += 1
			else:
				finished += 1
		var my_row := _row_for(rows, local_player_id)
		if lava_round:
			_check(
				finished == 1 and dnf == 1,
				"Ronda 5: uno cruza la meta y el otro cae en la lava"
			)
			_check(
				bool(my_row.get("dnf", false)) == (_role == "client"),
				"Ronda 5: la tabla marca bien al que cae sin meta"
			)
			if _role == "client":
				_check(int(my_row.get("points", -1)) == 0, "Ronda 5: el que cae no suma puntos")
			else:
				_check(not bool(my_row.get("dnf", true)), "Ronda 5: el anfitrión cruza la meta")
				_check(latency < PUBLISH_LIMIT_MS, _publish_label("Ronda 5", latency))
		else:
			_check(finished == 2, "Ronda %d: los dos cruzan la meta" % round_number)
			_check(
				not bool(my_row.get("dnf", true)),
				"Ronda %d: el jugador local figura con meta" % round_number
			)
		if _role == "host" and round_number < 5:
			await create_timer(0.25, true).timeout
			_lan.request_next_round()

	_check(int(final_results.get("champion", 0)) > 0, "La final corona a un campeón")
	if _role == "host":
		await create_timer(0.25, true).timeout
		_lan.request_next_round()
	var returned := false
	for _i in 1200:
		if not _lan.is_in_match():
			returned = true
			break
		await process_frame
	_check(returned, "El torneo vuelve al lobby sin cerrar la conexión")
	for _i in 120:
		if current_scene != null and current_scene.name == "MainMenu":
			break
		await process_frame
	_check(current_scene != null and current_scene.name == "MainMenu", "Vuelve al menú principal")
	if current_scene != null and current_scene.name == "MainMenu":
		await process_frame
		_check(
			bool((current_scene.get("lan_panel") as Control).visible),
			"El panel LAN se abre al volver de la partida"
		)
		var roster := current_scene.get("lan_roster") as VBoxContainer
		_check(roster != null and roster.get_child_count() == 2, "El lobby LAN muestra dos jugadores")

	# Segunda partida: el invitado abandona con la carrera en marcha.
	if _role == "host":
		await create_timer(2.0, true).timeout
		_lan.start_match()
	else:
		var started := false
		for _i in 900:
			if _lan.is_in_match() and int(_lan.round_index) == 1:
				started = true
				break
			await process_frame
		_check(started, "Salida: empieza la segunda partida")
		if not started:
			_finish()
			return

	var second_finish_ms := 0

	var second_manager := await _wait_manager(1)
	_check(second_manager != null, "Salida: el circuito está cargado")
	if second_manager == null:
		_finish()
		return
	var second_running := await _wait_running(second_manager)
	_check(second_running, "Salida: la carrera está en marcha")
	if not second_running:
		_finish()
		return

	if _role == "host":
		# El anfitrión cruza meta antes de que el invitado se marche: se queda
		# esperando y la salida del otro es lo último que falta para publicar.
		await create_timer(0.3, true).timeout
		second_finish_ms = Time.get_ticks_msec()
		second_manager.call("finish_race")
	else:
		await create_timer(0.9, true).timeout
		_lan.leave_and_return()
		var offline := false
		for _i in 600:
			if not _lan.is_online():
				offline = true
				break
			await process_frame
		_check(offline, "Salida: el invitado abandona a mitad de ronda")
		for _i in 600:
			if current_scene != null and current_scene.name == "MainMenu":
				break
			await process_frame
		_check(
			current_scene != null and current_scene.name == "MainMenu",
			"Salida: el invitado vuelve al menú"
		)
		_finish()
		return

	# Anfitrión: ya ha terminado; espera a que el invitado desaparezca.
	var client_left := false
	for _i in 1200:
		if _lan.players.size() <= 1:
			client_left = true
			break
		await process_frame
	_check(client_left, "Salida: el anfitrión ve marchar al invitado")
	if not client_left:
		_finish()
		return
	var leave_results := await _wait_results(1)
	var leave_latency := Time.get_ticks_msec() - second_finish_ms
	_check(not leave_results.is_empty(), "Salida: llega la clasificación")
	_check(leave_latency < PUBLISH_LIMIT_MS, _publish_label("Salida", leave_latency))
	var leave_rows: Array = leave_results.get("rows", [])
	_check(leave_rows.size() == 2, "Salida: la tabla conserva a los dos jugadores")
	var gone_row: Dictionary = {}
	for row: Dictionary in leave_rows:
		if int(row.get("id", 0)) != local_player_id:
			gone_row = row
	_check(bool(gone_row.get("dnf", false)), "Salida: el que se fue queda sin meta")
	_check(int(gone_row.get("points", -1)) == 0, "Salida: el que se fue no suma puntos")
	_lan.return_to_lobby()
	var back := false
	for _i in 600:
		if current_scene != null and current_scene.name == "MainMenu":
			back = true
			break
		await process_frame
	_check(back, "Salida: el anfitrión vuelve al lobby")
	_finish()


func _publish_label(title: String, latency: int) -> String:
	return "%s: el anfitrión publica sin esperar al límite (%d ms)" % [title, latency]


func _row_for(rows: Array, id: int) -> Dictionary:
	for row: Dictionary in rows:
		if int(row.get("id", 0)) == id:
			return row
	return {}


## Espera a que el circuito de la ronda esté montado. La escena anterior se
## libera antes, así que se pide además que el nodo esté dentro del árbol.
func _wait_manager(round_number: int) -> Node:
	for _i in 3600:
		if int(_lan.round_index) == round_number:
			var manager := get_first_node_in_group("race_manager")
			if manager != null and manager.is_inside_tree():
				return manager
		await process_frame
	return null


func _wait_running(manager: Node) -> bool:
	for _i in 900:
		if not is_instance_valid(manager):
			return false
		if bool(manager.get("is_running")):
			await create_timer(0.1, true).timeout
			return true
		await process_frame
	return false


func _wait_results(round_number: int) -> Dictionary:
	for _i in 1200:
		var data: Dictionary = _lan.last_results()
		if int(data.get("round", 0)) == round_number:
			return data
		await process_frame
	return {}


func _finish() -> void:
	print("RESULT: %d fallos (%s)" % [_failures, _role])
	quit(1 if _failures > 0 else 0)
