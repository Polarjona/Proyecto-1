extends SceneTree

## Verifica los cuatro circuitos del torneo: escena cargable, LevelInfo, meta,
## checkpoints, ruta de bots, decoración y obstáculos propios de cada ronda.
## Se cargan uno a uno Pivot Push, Spin Go Round, Glacier Gallop y Lava Vortex;
## aparte se comprueba el orden del catálogo: Abyss Run es el cuarto circuito
## y Lava Vortex la final del torneo.

var _failures := 0


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("OK:   ", label)
	else:
		print("FAIL: ", label)
		_failures += 1


## Nodo del circuito, esté en el propio `Course` o dentro de un acto
## instanciado (los circuitos largos se guardan en `_act1..3.tscn`).
func _course_node(course: Node, node_name: String) -> Node:
	var direct := course.get_node_or_null(node_name)
	if direct != null:
		return direct
	for act in course.get_children():
		var found := act.get_node_or_null(node_name)
		if found != null:
			return found
	return null


## Piezas del circuito, aplanando los actos si el mapa está dividido.
func _course_children(course: Node) -> Array[Node]:
	var items: Array[Node] = []
	for child in course.get_children():
		if child.get_child_count() > 0 and String(child.name).begins_with("Act"):
			items.append_array(child.get_children())
		else:
			items.append(child)
	return items


func _check_pause_checkpoint(expected: bool, label: String) -> void:
	var pause := get_first_node_in_group("pause_menu")
	_check(pause != null, label)
	if pause == null:
		return
	pause.call("show_menu")
	var button := pause.get_node_or_null("PanelContainer/VBoxContainer/CheckpointButton") as Button
	_check(button != null and button.visible == expected, label)
	pause.call("hide_menu")


func _check_tutorial_blocks_pause() -> void:
	var hud := get_first_node_in_group("hud")
	var pause := get_first_node_in_group("pause_menu")
	_check(hud != null and pause != null, "HUD y pausa disponibles para probar el tutorial")
	if hud == null or pause == null:
		return
	var tutorial := hud.get_node("Root/TutorialPanel") as Control
	tutorial.show()
	var event := InputEventAction.new()
	event.action = "pause"
	event.pressed = true
	pause.call("_unhandled_input", event)
	_check(not pause.visible, "El tutorial bloquea la apertura de la pausa")
	tutorial.hide()


func _run() -> void:
	# Espera a que los autoloads existan antes de cargar escenas con scripts
	# que usan AudioManager, SaveManager, etc.
	await process_frame
	await process_frame

	var paths := [
		LevelPaths.PIVOT_PUSH,
		"res://scenes/levels/spin_go_round.tscn",
		"res://scenes/levels/glacier_gallop.tscn",
		"res://scenes/levels/lava_vortex.tscn",
	]
	var ids := ["pivot_push", "spin_go_round", "glacier_gallop", "lava_vortex"]
	var names := ["Pivot Push", "Spin Go Round", "Glacier Gallop", "Lava Vortex"]
	var round_counts := [11, 12, 9, 0]
	# Orden del catálogo: es el que decide las rondas del torneo.
	var catalog := [
		LevelPaths.PIVOT_PUSH,
		"res://scenes/levels/spin_go_round.tscn",
		"res://scenes/levels/glacier_gallop.tscn",
		"res://scenes/levels/abyss_run.tscn",
		"res://scenes/levels/lava_vortex.tscn",
	]
	var catalog_names := [
		"Pivot Push",
		"Spin Go Round",
		"Glacier Gallop",
		"Abyss Run",
		"Lava Vortex",
	]

	var session: Node = root.get_node("GameSession")
	_check(int(session.call("level_count")) == 5, "GameSession registra cinco circuitos")
	_check(int(session.call("level_count")) == 5, "El menú ofrece cinco circuitos")
	_check(
		String(session.call("level_path_at", 3)) == "res://scenes/levels/abyss_run.tscn",
		"El cuarto circuito es Abyss Run"
	)
	_check(
		String(session.call("level_path_at", 4)) == LevelPaths.LAVA_VORTEX,
		"El quinto circuito es Lava Vortex"
	)
	for i in catalog.size():
		_check(
			String(session.call("level_path_at", i)) == catalog[i],
			"Ronda %d apunta a %s" % [i + 1, catalog[i]]
		)
		_check(ResourceLoader.exists(catalog[i]), "Existe %s" % catalog[i])

	for i in paths.size():
		print("--- ", names[i], " ---")
		session.call("reset")
		var packed := load(paths[i]) as PackedScene
		_check(packed != null, "%s carga como PackedScene" % names[i])
		if packed == null:
			continue
		var level := packed.instantiate() as Node3D
		root.add_child(level)
		await process_frame
		await process_frame
		await process_frame

		var catalog_index := catalog.find(paths[i])
		var info := get_first_node_in_group("level_info") as Node
		_check(info != null, "%s tiene LevelInfo en su grupo" % names[i])
		if info != null:
			_check(
				String(info.get("level_id")) == ids[i], "%s guarda el id %s" % [names[i], ids[i]]
			)
			_check(
				String(info.get("display_name")) == names[i],
				"%s muestra su nombre de ronda" % names[i]
			)
			_check(
				int(info.get("round_index")) == catalog_index + 1,
				"%s es la ronda %d" % [names[i], catalog_index + 1]
			)
			# GameSession y LevelInfo guardan los mismos tiempos: si divergen, el
			# menu ensena una medalla y la carrera reparte otra.
			var medals: Dictionary = session.call("level_medals", catalog_index)
			_check(
				(
					is_equal_approx(float(info.get("gold_time")), float(medals["gold"]))
					and is_equal_approx(float(info.get("silver_time")), float(medals["silver"]))
					and is_equal_approx(float(info.get("bronze_time")), float(medals["bronze"]))
				),
				"%s comparte tiempos de medalla con GameSession" % names[i]
			)
			var waypoints: PackedVector3Array = info.get("waypoints")
			var lanes: PackedFloat32Array = info.get("lane_widths")
			_check(
				waypoints.size() >= 15,
				"%s tiene ruta de bots (%d puntos)" % [names[i], waypoints.size()]
			)
			_check(
				lanes.size() == waypoints.size(), "%s tiene un ancho de carril por punto" % names[i]
			)
			_check(
				float(info.get("finish_z")) < float(info.get("start_z")),
				"%s avanza hacia delante" % names[i]
			)
			if i == 3:
				_check(
					bool(info.get("path_corridor")),
					"Lava Vortex corrige el rumbo del bot contra la ruta"
				)

		var manager := get_first_node_in_group("race_manager") as Node
		_check(manager != null, "%s tiene RaceManager" % names[i])
		if manager != null:
			_check(
				String(manager.get("level_id")) == ids[i],
				"%s carga el récord de su circuito" % names[i]
			)
			var checkpoints := get_nodes_in_group("checkpoints")
			_check(
				checkpoints.size() == round_counts[i],
				(
					"%s tiene %d checkpoints (encontrados %d)"
					% [names[i], round_counts[i], checkpoints.size()]
				)
			)
			_check(
				int(manager.get("checkpoints_total")) == round_counts[i],
				"%s cuenta los checkpoints en el HUD" % names[i]
			)

		var course := level.get_node_or_null("Course") as Node3D
		_check(course != null, "%s tiene Course" % names[i])
		if course != null:
			# Los circuitos largos viven dentro de actos instanciados: se busca en
			# profundidad para que la prueba valga dividida o de una pieza.
			_check(course.find_child("FinishLine", true, false) != null, "%s tiene meta" % names[i])
			_check(
				course.find_child("StartPlatform", true, false) != null,
				"%s tiene salida" % names[i]
			)
			var platforms := 0
			var bad_material := 0
			for child in _course_children(course):
				# Vale el CSG antiguo y la losa ya horneada a malla.
				if child is CSGBox3D or child is StaticBody3D:
					platforms += 1
					# Los obstáculos instanciados traen su material en su propia escena,
					# y las mallas que no son cajas (el cono de la montaña) no son losas.
					if not child.scene_file_path.is_empty():
						continue
					var slab_size := BoxSize.of(child)
					if slab_size == Vector3.ZERO:
						continue
					if BoxSize.material_of(child) == null or slab_size.y <= 0.0:
						bad_material += 1
			_check(platforms >= 6, "%s tiene %d plataformas" % [names[i], platforms])
			_check(bad_material == 0, "%s tiene todas las plataformas con material" % names[i])

		if i == 0:
			_check(
				_course_node(course, "SeeSaw") != null, "Pivot Push conserva el balancín editado"
			)
			_check(_course_node(course, "Sweeper") != null, "Pivot Push conserva los barridos")
			_check(
				(
					_course_node(course, "ForgeDeck") != null
					and get_nodes_in_group("boulders").size() == 2
				),
				"Pivot Push tiene el pasillo de las rocas"
			)
			_check(
				(
					_course_node(course, "ChimneyBridge") != null
					and get_nodes_in_group("rotors").size() == 3
				),
				"Pivot Push tiene el puente de las aspas"
			)
			_check(
				get_nodes_in_group("spike_traps").size() == 12,
				"Pivot Push tiene sus doce trampas de pinchos"
			)
			_check(
				(
					_course_node(course, "ForgeSummit") != null
					and _course_node(course, "ForgeDrop") != null
					and _course_node(course, "ForgePlaza") != null
				),
				"Pivot Push sube a la cima y baja a la meta"
			)
			_check_pause_checkpoint(true, "Pivot Push ofrece reiniciar desde checkpoint")
		elif i == 1:
			_check(_course_node(course, "SweeperA") != null, "Spin Go Round tiene barridos")
			_check(
				_course_node(course, "Centrifuge") != null,
				"Spin Go Round tiene plataforma giratoria"
			)
			_check(
				_course_node(course, "MovingPlatform") != null,
				"Spin Go Round tiene plataforma móvil"
			)
			_check(_course_node(course, "BallRain") != null, "Spin Go Round tiene lluvia de bolas")
			_check(
				(
					_course_node(course, "SpinClimb") != null
					and _course_node(course, "SpinDrop") != null
				),
				"Spin Go Round tiene subida y bajada"
			)
			_check(
				(
					_course_node(course, "PressDeck") != null
					and _course_node(course, "PistonLeft") != null
					and _course_node(course, "PistonRight") != null
				),
				"Spin Go Round tiene la plataforma de los pistones"
			)
			_check(
				get_nodes_in_group("crumble_tiles").size() == 12,
				"Spin Go Round tiene el puente de 12 losas frágiles"
			)
			_check(
				(
					_course_node(course, "BoulderDeck") != null
					and get_nodes_in_group("boulders").size() == 4
				),
				"Spin Go Round tiene el descenso de cuatro rocas"
			)
			_check(
				(
					_course_node(course, "SpikeDeck") != null
					and get_nodes_in_group("spike_traps").size() == 16
				),
				"Spin Go Round tiene la galería de 16 pinchos"
			)
			_check(
				(
					_course_node(course, "GateBridge") != null
					and get_nodes_in_group("rotors").size() == 3
				),
				"Spin Go Round tiene el puente de las tres aspas"
			)
			_check(
				(
					_course_node(course, "SummitClimb") != null
					and _course_node(course, "SummitDeck") != null
				),
				"Spin Go Round sube al mirador"
			)
		elif i == 2:
			_check(
				_course_node(course, "IceLift") != null,
				"Glacier Gallop tiene la plataforma móvil del lago"
			)
			_check(
				(
					_course_node(course, "BallRain0") != null
					and _course_node(course, "BallRain17") != null
				),
				"Glacier Gallop reparte dieciocho lanzadores de bolas"
			)
			_check(
				(
					_course_node(course, "IceGallery") != null
					and _course_node(course, "PistonL") != null
					and _course_node(course, "PistonR") != null
					and _course_node(course, "GalleryConveyor") != null
				),
				"Glacier Gallop tiene la galería de pistones con cinta"
			)
			_check(
				get_nodes_in_group("crumble_tiles").size() == 35,
				"Glacier Gallop tiene el puente de 35 placas frágiles"
			)
			_check(
				(
					_course_node(course, "GaleLedgeL") != null
					and _course_node(course, "GaleLedgeR") != null
					and get_nodes_in_group("rotors").size() == 2
				),
				"Glacier Gallop tiene el puente del vendaval"
			)
			_check(
				(
					_course_node(course, "BoulderDeck") != null
					and get_nodes_in_group("boulders").size() == 5
				),
				"Glacier Gallop tiene el pasillo de las cinco rocas"
			)
			_check(
				get_nodes_in_group("spike_traps").size() == 24,
				"Glacier Gallop tiene la terraza de 24 pinchos"
			)
			# El cierre del glaciar son dos muros de témpanos: los tres bloques
			# del tramo final tienen que funcionar igual que los tres primeros.
			_check(
				get_nodes_in_group("ice_ramparts").size() >= 2,
				"Glacier Gallop cierra con dos muros de témpanos"
			)
			_check(
				_course_node(course, "SummitPlatform") != null,
				"Glacier Gallop acaba en la cumbre helada"
			)
		else:
			_check(
				(
					_course_node(course, "SpiralDeck0") != null
					and _course_node(course, "SpiralDeck3") != null
				),
				"Lava Vortex construye la espiral completa"
			)
			_check(level.get_node_or_null("LavaSea") != null, "Lava Vortex tiene el mar de lava")
			_check(
				level.get_node_or_null("MeteorRain") != null,
				"Lava Vortex tiene la lluvia de meteoros"
			)
			_check(
				get_nodes_in_group("lava_geysers").size() >= 6,
				"Lava Vortex tiene al menos seis géiseres de lava"
			)
			_check(
				get_nodes_in_group("sweepers").size() >= 4,
				"Lava Vortex tiene al menos cuatro barridos en la espiral"
			)
			_check(
				get_nodes_in_group("spike_traps").size() >= 18,
				"Lava Vortex tiene al menos dieciocho trampas de pinchos"
			)
			_check(
				_course_node(course, "SummitPlatform") != null,
				"Lava Vortex termina en la plataforma de la cumbre"
			)
			_check(
				get_nodes_in_group("checkpoints").is_empty(),
				"Lava Vortex no tiene checkpoints: la lava termina la carrera"
			)
			_check(
				get_nodes_in_group("ball_droppers").size() == 3,
				"Lava Vortex añade tres lanzadores de bolas a la espiral"
			)
			_check_pause_checkpoint(false, "Lava Vortex no ofrece checkpoint en pausa")
			_check_tutorial_blocks_pause()

		if i < 2:
			var arena := level.get_node_or_null("ArenaDecor") as Node3D
			_check(arena != null, "%s tiene decoración de estadio" % names[i])
		else:
			var decor := level.get_node_or_null("Decor") as Node3D
			_check(
				decor != null and decor.get_child_count() >= 5,
				(
					"%s tiene atrezo propio (%d piezas)"
					% [names[i], decor.get_child_count() if decor != null else 0]
				)
			)

		var kill := level.get_node_or_null("KillPlane") as Node3D
		_check(kill != null and kill.position.y < 0.0, "%s tiene plano de caída" % names[i])
		var player := get_first_node_in_group("player") as Node3D
		_check(player != null, "%s coloca al jugador" % names[i])

		root.remove_child(level)
		level.free()
		await process_frame

	# Flujo de cinco rondas del torneo.
	session.call("start_bots", true)
	_check(String(session.get("level_path")) == paths[0], "El torneo empieza en Pivot Push")
	for round_number in [2, 3, 4, 5]:
		session.call("advance_round")
		_check(
			int(session.get("round")) == round_number,
			"La ronda %d es la ronda %d" % [round_number, round_number]
		)
		_check(
			String(session.get("level_path")) == catalog[round_number - 1],
			"La ronda %d carga %s" % [round_number, catalog_names[round_number - 1]]
		)
	session.call("advance_round")
	_check(int(session.get("round")) == 5, "El torneo se detiene en la final")
	_check(int(session.call("total_rounds")) == 5, "El torneo anuncia cinco rondas")
	session.call("reset")

	print("RESULT: %s (%d fallos)" % ["TODO OK" if _failures == 0 else "HAY FALLOS", _failures])
	quit(1 if _failures > 0 else 0)
