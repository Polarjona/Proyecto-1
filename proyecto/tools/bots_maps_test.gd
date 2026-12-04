extends SceneTree

## Bots en los dos circuitos con más miga: nadan en Abyss Run y trepan la
## espiral de Lava Vortex sin quedarse atascados.
##
## Headless: `godot --headless -s tools/bots_maps_test.gd`. Cada mapa se corre
## con tres bots a doble velocidad de simulación y se comprueba que todos
## terminan, que apenas necesitan rescates y que en el abismo se les vio nadar.

const BOTS := 3

const MAX_SIM_SECONDS := 420.0

var _failures := 0


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("OK:   ", label)
	else:
		print("FAIL: ", label)
		_failures += 1


func _run() -> void:
	var session: Variant = root.get_node("GameSession")
	await _run_map(session, LevelPaths.ABYSS_RUN, "Abyss Run")
	await _run_map(session, LevelPaths.LAVA_VORTEX, "Lava Vortex")
	Engine.time_scale = 1.0
	session.reset()
	print("RESULT: %s (%d fallos)" % ["TODO OK" if _failures == 0 else "HAY FALLOS", _failures])
	quit(1 if _failures > 0 else 0)


func _run_map(session: Variant, path: String, label: String) -> void:
	session.reset()
	session.start_bots(false)
	session.set("bot_count", BOTS)
	session.set("qualifiers", BOTS)
	var level := (load(path) as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	Engine.time_scale = 2.0
	for i in 3:
		await process_frame
	var bots: Array = get_nodes_in_group("bots")
	_check(bots.size() == BOTS, "%s: se crean %d bots (%d)" % [label, BOTS, bots.size()])
	var swam := {}
	var elapsed := 0.0
	while elapsed < MAX_SIM_SECONDS:
		await process_frame
		elapsed += (1.0 / float(Engine.physics_ticks_per_second)) * Engine.time_scale
		var all_done := true
		for bot in bots:
			if not is_instance_valid(bot):
				continue
			if bot.has_method("is_swimming") and bool(bot.call("is_swimming")):
				swam[bot.get_instance_id()] = true
			if not bool(bot.get("_finished")):
				all_done = false
		if all_done:
			break
	var finished := 0
	var max_rescues := 0
	for bot in bots:
		if not is_instance_valid(bot):
			continue
		if bool(bot.get("_finished")):
			finished += 1
		var rescues := int(bot.call("get_rescue_count"))
		max_rescues = maxi(max_rescues, rescues)
		print(
			"  %s estilo=%s wp=%d/%d rescates=%d caidas=%d y=%.1f"
			% [
				bot.name,
				String(bot.call("get_style")),
				int(bot.call("get_waypoint_index")),
				int(bot.call("get_waypoint_count")),
				rescues,
				int(bot.call("get_fall_count")),
				(bot as Node3D).global_position.y,
			]
		)
	_check(finished == BOTS, "%s: terminan los %d bots (%d)" % [label, BOTS, finished])
	_check(max_rescues <= 8, "%s: rescates contenidos (máx %d)" % [label, max_rescues])
	if path == LevelPaths.ABYSS_RUN:
		_check(swam.size() >= BOTS - 1, "Abyss Run: los bots nadan (%d de %d)" % [swam.size(), BOTS])
	Engine.time_scale = 1.0
	current_scene = null
	level.queue_free()
	await process_frame
