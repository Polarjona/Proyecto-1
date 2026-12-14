extends SceneTree

## Prueba LAN de cuatro jugadores. Cuatro procesos (anfitrión y tres invitados)
## levantan una sala, juegan una ronda y comprueban la parrilla de salida, los
## tres avatares rivales y la tabla de resultados de cuatro filas.
##
##   godot --headless --path . -s res://tools/lan_quad_test.gd -- --role=host
##   godot --headless --path . -s res://tools/lan_quad_test.gd -- --role=client --index=1
##   godot --headless --path . -s res://tools/lan_quad_test.gd -- --role=client --index=2
##   godot --headless --path . -s res://tools/lan_quad_test.gd -- --role=client --index=3
##
## Con `--shots=1` y una ventana por proceso guarda capturas en
## `res://tools/lan4_shots/`. El puerto 18000 no choca con la partida normal.

const PORT := 18000

var _failures: int = 0

var _role: String = "host"

var _index: int = 0

var _shots: bool = false

var _lan: Node


func _initialize() -> void:
	_role = _arg("--role", "host")
	_index = int(_arg("--index", "0"))
	_shots = _arg("--shots", "0") == "1"
	_lan = root.get_node("LanSession")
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
	var display := "Host4" if _role == "host" else "Client%d" % _index
	if _role == "host":
		var error: String = _lan.host_game(display, PORT)
		_check(error.is_empty(), "El anfitrión crea la sala")
	else:
		var error: String = _lan.join_game("127.0.0.1", display, PORT)
		_check(error.is_empty(), "El cliente %d inicia la conexión" % _index)

	var joined := false
	for _i in 1800:
		if _lan.players.size() >= 4:
			joined = true
			break
		await process_frame
	_check(joined, "Hay cuatro jugadores en el lobby")
	if not joined:
		_finish()
		return

	if _role == "host":
		await create_timer(0.4, true).timeout
		_lan.start_match()

	var manager := await _wait_manager(1)
	_check(manager != null, "La ronda 1 está cargada")
	if manager == null:
		_finish()
		return
	var race := get_first_node_in_group("lan_race")
	_check(race != null, "La carrera LAN está montada")
	if race == null:
		_finish()
		return

	await create_timer(0.2, true).timeout
	_check_grid(race)
	if _shots and _index <= 1:
		await _shot("race")

	var running := await _wait_running(manager)
	_check(running, "La cuenta atrás termina y la carrera corre")
	if not running:
		_finish()
		return

	# El anfitrión llega primero y cada invitado un poco después: la tabla debe
	# quedar ordenada 1-4 con 10, 8, 6 y 5 puntos.
	await create_timer(0.2 + float(_index) * 0.2, true).timeout
	manager.call("finish_race")
	var results := await _wait_results(1)
	_check(not results.is_empty(), "Llega la clasificación de la ronda 1")
	if results.is_empty():
		_finish()
		return
	_check_results(results)
	if _shots and _index <= 1:
		await create_timer(0.3, true).timeout
		await _shot("results")
	_finish()


func _check_grid(race: Node) -> void:
	var player := get_first_node_in_group("player") as Node3D
	_check(player != null, "La parrilla tiene jugador local")
	var roster: Array = _lan.match_roster()
	_check(roster.size() == 4, "La parrilla tiene cuatro corredores")
	if player == null:
		return

	var local_id := int(_lan.local_id())
	var local_slot := int(_lan.slot_of(local_id))
	var basis: Basis = player.global_transform.basis
	_check(int(race.call("avatar_count")) == 3, "Se ven los tres avatares rivales")
	var seen := { "local": true }
	for entry: Dictionary in roster:
		var id := int(entry.get("id", 0))
		if id == local_id:
			continue
		var display := String(entry.get("name", "?"))
		var avatar := race.get_node_or_null("LanAvatar%d" % id) as Node3D
		_check(avatar != null, "Existe el avatar de %s" % display)
		if avatar == null:
			continue
		_check(
			String(avatar.get("player_name")) == display,
			"El avatar de %s lleva su nombre" % display
		)
		_check(
			String(avatar.get("character_id")) == String(entry.get("character", "")),
			"El avatar de %s usa su personaje" % display
		)
		var label := avatar.get_node_or_null("NameLabel") as Label3D
		_check(
			label != null and label.text.begins_with(display),
			"La etiqueta de %s se ve" % display
		)
		_check(avatar.is_visible_in_tree(), "El avatar de %s está visible" % display)
		var remote_slot := int(_lan.slot_of(id))
		var delta := avatar.global_position - player.global_position
		var expected_x := float(remote_slot - local_slot) * 1.7
		_check(
			absf(delta.dot(basis.x) - expected_x) < 0.35,
			"El avatar de %s ocupa su puesto" % display
		)
		_check(
			absf(delta.dot(basis.z)) < 0.35,
			"El avatar de %s comparte la fila de salida" % display
		)
		_check(
			absf(delta.y) < 0.6,
			"El avatar de %s está a la altura del suelo" % display
		)
		var key := "%d_%d" % [
			roundi(delta.dot(basis.x) * 10.0),
			roundi(delta.dot(basis.z) * 10.0),
		]
		_check(not seen.has(key), "El avatar de %s no se solapa" % display)
		seen[key] = true
	_check(seen.size() == 4, "Los cuatro corredores están repartidos")


func _check_results(data: Dictionary) -> void:
	var rows: Array = data.get("rows", [])
	_check(int(data.get("round", 0)) == 1, "La tabla es de la ronda 1")
	_check(rows.size() == 4, "La tabla tiene cuatro corredores")
	if rows.size() != 4:
		return
	var local_id := int(_lan.local_id())
	var my_row := _row_for(rows, local_id)
	_check(not my_row.is_empty(), "La tabla incluye al jugador local")
	var expected_position := _index + 1
	_check(
		int(my_row.get("position", 0)) == expected_position,
		"El puesto local es %d" % expected_position
	)
	var expected_points: int = [10, 8, 6, 5][_index]
	_check(
		int(my_row.get("points", -1)) == expected_points,
		"Los puntos de la ronda son %d" % expected_points
	)
	_check(
		int(my_row.get("total", -1)) == expected_points,
		"El total local es %d" % expected_points
	)
	_check(not bool(my_row.get("dnf", true)), "El jugador local tiene meta")
	var names := {}
	for row: Dictionary in rows:
		names[String(row.get("name", ""))] = true
	_check(names.size() == 4, "La tabla muestra los cuatro nombres")

	var hud := get_first_node_in_group("hud")
	_check(hud != null and bool(hud.get("_results_shown")), "El panel de resultados se abre")
	if hud == null:
		return
	var reason := hud.get("results_reason") as Label
	_check(reason != null, "La tabla del HUD existe")
	if reason != null:
		var lines := reason.text.split("\n")
		_check(lines.size() == 4, "La tabla del HUD tiene cuatro filas")
		var marked := 0
		for line in lines:
			if line.begins_with("▶"):
				marked += 1
		_check(marked == 1, "Solo la fila local lleva la marca")
	var rank := hud.get("results_rank") as Label
	_check(rank != null and rank.text.contains("4"), "El puesto local se lee sobre cuatro")
	var next := hud.get("next_round_button") as Button
	var expected_next := (
		TranslationServer.translate("SIGUIENTE RONDA")
		if _role == "host"
		else TranslationServer.translate("ESPERANDO AL ANFITRIÓN")
	)
	_check(next != null, "El botón de ronda existe")
	if next != null:
		_check(next.text == expected_next, "El botón de ronda dice lo que toca")
		_check(next.disabled == (_role != "host"), "Solo el anfitrión puede pasar de ronda")
	var panel := hud.get("results_panel") as Control
	_check(panel != null and panel.visible, "La tabla está visible")


func _row_for(rows: Array, id: int) -> Dictionary:
	for row: Dictionary in rows:
		if int(row.get("id", 0)) == id:
			return row
	return {}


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


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var directory := "res://tools/lan4_shots"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var image := get_root().get_texture().get_image()
	var path := "%s/%s_%d_%s.jpg" % [directory, _role, _index, label]
	image.save_jpg(ProjectSettings.globalize_path(path))


func _finish() -> void:
	print("RESULT: %d fallos (%s %d)" % [_failures, _role, _index])
	quit(1 if _failures > 0 else 0)
