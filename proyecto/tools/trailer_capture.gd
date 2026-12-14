extends SceneTree

## Captura el trailer del juego: recorre el menú y los circuitos con cámaras de
## cine y guarda un fotograma JPEG por frame en la carpeta temporal del sistema.
##
## Uso, desde `proyecto/` y con ventana (no sirve `--headless`):
##   ../.tools/Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1920x1080 \
##     --fixed-fps 30 -s res://tools/trailer_capture.gd
##
## Los frames van a `%TEMP%\tumble_trailer\frames` y el manifiesto a
## `%TEMP%\tumble_trailer\manifest.json`. No toca el perfil del jugador y no
## forma parte de la batería de tests.

const OUT_DIR := "tumble_trailer"

const PROFILE := "user://profile.trailer.json"

const MENU_SCENE := "res://scenes/menu/main_menu.tscn"

const FPS := 30

## Frames que se guardan por plano.
const SHOT_FRAMES := {
	"03_grid": 120,
	"04_sweeper": 150,
	"05_pendulum": 120,
	"06_spin": 120,
	"07_crumble": 120,
	"08_glacier": 150,
	"09_abyss": 150,
	"10_lava": 180,
	"11_lan": 110,
	"12_hero": 150,
}

var _dir := ""

var _shot := ""

var _frame := 0

## Frames guardados en toda la captura (el contador del manifiesto).
var _total_frames := 0

## Planos que se repiten sin repetir la captura entera: `-- --shots=03,04`.
var _only: Array = []

var _report: Array = []


func _initialize() -> void:
	_run()


func _run() -> void:
	var temp := OS.get_environment("TEMP")
	if temp.is_empty():
		push_error("No hay variable TEMP")
		quit(1)
		return
	_dir = temp.path_join(OUT_DIR)
	var frames_dir := _dir.path_join("frames")
	if DirAccess.make_dir_recursive_absolute(frames_dir) != OK:
		push_error("No se pudo crear " + frames_dir)
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_only = arg.trim_prefix("--shots=").split(",")
	# Restos de una captura anterior: se borran los planos que se van a repetir.
	for path in DirAccess.get_files_at(frames_dir):
		var file_name := String(path)
		if not file_name.ends_with(".jpg"):
			continue
		if _only.is_empty() or _only.has(file_name.substr(0, 2)):
			DirAccess.remove_absolute(frames_dir.path_join(file_name))

	var save: Node = root.get_node("SaveManager")
	save.call("use_profile_path", PROFILE)
	for suffix in ["", ".bak", ".tmp", ".corrupt"]:
		var path := PROFILE + String(suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	save.call("load_profile")
	await process_frame
	save.call("set_setting", "language", "es")
	save.call("set_setting", "quality", 2)
	save.call("mark_tutorial_seen")
	await process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("TRAILER -> ", _dir)
	print("Resolucion del viewport: ", root.get_texture().get_size())

	if _wants("03"):
		await _shot_grid()
	if _wants("04"):
		await _shot_hazard("04_sweeper", 1, "sweepers", 0.5, 4.8, 1.6)
	if _wants("05"):
		await _shot_gate("05_pendulum", 1, "pendulums", Vector3(3.0, 1.2, 7.0))
	if _wants("06"):
		await _shot_action("06_spin", 2, ["spinningplatform", "spinarena"], "", 300, Vector3(8.0, 5.0, 8.0))
	if _wants("07"):
		await _shot_gate("07_crumble", 2, "crumble_tiles", Vector3(0.8, 2.4, 4.5))
	if _wants("08"):
		await _shot_follow("08_glacier", 3, ["rampart"], "ice_ramparts", 240, Vector3(4.6, 2.2, 4.6), 3.5)
	if _wants("09"):
		await _shot_follow("09_abyss", 4, ["jellyfish", "boostring"], "", 300, Vector3(2.8, 0.5, 2.8), 2.5)
	if _wants("10"):
		await _shot_action("10_lava", 5, ["geyser", "magma", "meteor"], "lava_geysers", 240, Vector3(7.0, 4.0, 7.0))
	if _wants("11"):
		await _shot_lan()
	if _wants("12"):
		await _shot_hero()

	_write_manifest()
	print("CAPTURA OK: ", _total_frames, " frames")
	quit(0)


## Con `--shots=` solo se repiten los planos pedidos.
func _wants(prefix: String) -> bool:
	if _only.is_empty():
		return true
	return _only.has(prefix)


# --- Planos -----------------------------------------------------------------


## Panel LAN con una sala real: este proceso hace de anfitrión y dos invitados
## headless (tools/lan_guest.gd) se conectan a localhost. Así se ven los tres
## jugadores en la lista y queda claro que se puede jugar en red.
func _shot_lan() -> void:
	await _show_scene(MENU_SCENE)
	await _frames(12)
	var menu := current_scene
	var lan := root.get_node_or_null("LanSession")
	if menu == null or lan == null:
		push_error("LAN: falta el menú o LanSession")
		return
	var error := String(lan.call("host_game", "Polar", 7801))
	if not error.is_empty():
		push_error("LAN: " + error)
		return
	menu.call("_open_lan_panel")
	var stage_node := menu.get_node_or_null("LobbyStage") as CanvasItem
	if stage_node != null:
		# La peana del escaparate asoma por debajo del panel y distrae.
		stage_node.visible = false
	await _frames(3)
	var players: int = lan.get("players").size()
	for _i in 300:
		await process_frame
		players = lan.get("players").size()
		if players >= 4:
			break
	await _frames(24)
	if players < 4:
		push_warning("LAN: solo %d jugadores en la sala" % players)
	_begin("11_lan")
	var total := int(SHOT_FRAMES["11_lan"])
	for _i in total:
		await _save_frame()
	_report.append({"shot": "11_lan", "frames": total, "target": "panel LAN", "players": players})
	await lan.call("leave")


## Plano héroe de cierre: el corredor en la peana, cámara baja que se acerca y
## cambio de skin cada 25 frames para enseñar varios personajes.
func _shot_hero() -> void:
	await _show_scene(MENU_SCENE)
	await _frames(20)
	var menu := current_scene
	var rig := _stage_full(menu)
	if rig.is_empty():
		push_error("No hay escaparate para el cierre")
		return
	var cam: Camera3D = rig["cam"]
	var model: Node3D = rig["model"]
	var stage: Node3D = rig["view"].get_node_or_null("Stage") as Node3D
	var skins := ["chef", "cowboy", "ninja", "pirate", "vikingo", "caballero"]
	_begin("12_hero")
	var total := int(SHOT_FRAMES["12_hero"])
	for i in total:
		var t := _ease(float(i) / float(total - 1))
		var angle := lerpf(-0.55, 0.15, t)
		var radius := lerpf(6.2, 4.3, t)
		if i % 25 == 0 and stage != null and skins.size() > i / 25:
			var swapped: Node3D = menu.call("_swap_model", stage, model, skins[i / 25], "LobbyModel")
			if swapped != null:
				model = swapped
		if model != null:
			model.rotation.y = angle
		cam.global_position = Vector3(sin(angle) * radius, lerpf(2.2, 1.1, t), cos(angle) * radius)
		cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
		await _save_frame()
	_report.append({"shot": "12_hero", "frames": total, "target": "corredor"})
	_stage_restore(menu, rig)


## Pone el escenario del lobby a pantalla completa y oculta la interfaz.
func _stage_full(menu: Node) -> Dictionary:
	if menu == null:
		return {}
	var container := menu.get_node_or_null("LobbyStage") as SubViewportContainer
	if container == null:
		return {}
	var view := container.get_node_or_null("SubViewport") as SubViewport
	var cam := container.get_node_or_null("SubViewport/Camera3D") as Camera3D
	if view == null or cam == null:
		return {}
	var hidden := {}
	for child in menu.get_children():
		if child == container or not (child is CanvasItem):
			continue
		if String(child.name) == "Background":
			continue
		hidden[child] = (child as CanvasItem).visible
		(child as CanvasItem).visible = false
	var rig := {
		"container": container,
		"view": view,
		"cam": cam,
		"model": view.get_node_or_null("Stage/LobbyModel") as Node3D,
		"hidden": hidden,
		"anchors": [container.anchor_left, container.anchor_top, container.anchor_right, container.anchor_bottom],
		"offsets": [container.offset_left, container.offset_top, container.offset_right, container.offset_bottom],
		"stretch": container.stretch,
	}
	container.stretch = false
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.size = Vector2i(1920, 1080)
	return rig


func _stage_restore(menu: Node, rig: Dictionary) -> void:
	var container: SubViewportContainer = rig["container"]
	container.stretch = rig["stretch"]
	var anchors: Array = rig["anchors"]
	var offsets: Array = rig["offsets"]
	container.anchor_left = anchors[0]
	container.anchor_top = anchors[1]
	container.anchor_right = anchors[2]
	container.anchor_bottom = anchors[3]
	container.offset_left = offsets[0]
	container.offset_top = offsets[1]
	container.offset_right = offsets[2]
	container.offset_bottom = offsets[3]
	for child in rig["hidden"]:
		if is_instance_valid(child):
			(child as CanvasItem).visible = rig["hidden"][child]


## Parrilla del torneo: la cámara mira desde la pista hacia los corredores.
func _shot_grid() -> void:
	await _load_level(1)
	_set_hud_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var cam := _new_camera()
	var info := _level_info()
	var origin := info.start_position if info != null else Vector3.ZERO
	var eye := origin + Vector3(6.2, 2.3, -3.6)
	var look := origin + Vector3(0.0, 1.0, 2.0)
	_begin("03_grid")
	var total := int(SHOT_FRAMES["03_grid"])
	for i in total:
		var t := _ease(float(i) / float(total - 1))
		cam.global_position = eye.lerp(eye + Vector3(-2.2, 0.3, -1.0), t)
		cam.look_at(look + Vector3(0.0, 0.1, 0.0), Vector3.UP)
		await _save_frame()
	_report.append({"shot": "03_grid", "frames": total, "target": "salida", "pos": eye})
	_free_camera(cam)


## Plano de peligro: espera a que la carrera arranque, elige el obstáculo más
## cercano por delante del líder y sigue al bot que va a cruzarlo. La cámara
## va detrás del bot y mira al obstáculo, así el peligro siempre está en cuadro.
func _shot_hazard(
	shot_name: String, round_index: int, group: String, aim_height: float, back: float, high: float
) -> void:
	await _load_level(round_index)
	_set_hud_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var cam := _new_camera()
	var feet_start := _leader_position()
	var running := 0
	while running < 600 and _leader_position().distance_to(feet_start) < 4.0:
		await process_frame
		running += 1
	var target := _hazard_ahead(group, 8.0, 150.0)
	if target == null:
		push_warning("%s: sin obstáculo por delante, se omite el plano" % shot_name)
		_free_camera(cam)
		return
	var focus := _visual_center(target)
	var bot := await _bot_before(focus, 7.0, 16.0)
	if bot == null:
		push_warning("%s: ningún bot se acerca, se omite el plano" % shot_name)
		_free_camera(cam)
		return
	_begin(shot_name)
	var total := int(SHOT_FRAMES.get(shot_name, 120))
	var heading := Vector3.FORWARD
	for i in total:
		if not is_instance_valid(bot):
			break
		var feet := bot.global_position
		var to_hazard := focus - feet
		to_hazard.y = 0.0
		if to_hazard.length() > 0.5:
			heading = heading.lerp(to_hazard.normalized(), 0.15).normalized()
		var t := float(i) / float(total - 1)
		var side := heading.cross(Vector3.UP).normalized()
		cam.global_position = feet - heading * back + side * (1.1 + 0.5 * t) + Vector3(0.0, high, 0.0)
		cam.look_at(focus + Vector3(0.0, aim_height, 0.0), Vector3.UP)
		await _save_frame()
	_report.append(
		{
			"shot": shot_name,
			"frames": total,
			"target": String(target.name),
			"bot": String(bot.name),
			"pos": _xyz(focus),
		}
	)
	_free_camera(cam)


## Plano de puerta: cámara fija delante del obstáculo, mirándolo de frente.
## Los bots entran en cuadro y lo cruzan durante el plano.
func _shot_gate(shot_name: String, round_index: int, group: String, offset: Vector3) -> void:
	await _load_level(round_index)
	_set_hud_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var cam := _new_camera()
	var feet_start := _leader_position()
	var running := 0
	while running < 600 and _leader_position().distance_to(feet_start) < 4.0:
		await process_frame
		running += 1
	var target := _hazard_ahead(group, 6.0, 120.0)
	if target == null:
		push_warning("%s: sin obstáculo por delante, se omite el plano" % shot_name)
		_free_camera(cam)
		return
	var focus := _visual_center(target)
	var bot := await _bot_before(focus, 3.0, 9.0)
	if bot == null:
		push_warning("%s: ningún bot llega, se omite el plano" % shot_name)
		_free_camera(cam)
		return
	_begin(shot_name)
	var total := int(SHOT_FRAMES.get(shot_name, 120))
	for i in total:
		var t := float(i) / float(total - 1)
		cam.global_position = focus + offset + Vector3(-0.8 * t, 0.15 * sin(t * PI), -0.6 * t)
		cam.look_at(focus, Vector3.UP)
		await _save_frame()
	_report.append(
		{
			"shot": shot_name,
			"frames": total,
			"target": String(target.name),
			"bot": String(bot.name),
			"pos": _xyz(focus),
		}
	)
	_free_camera(cam)


func _leader_position() -> Vector3:
	var best := INF
	var where := Vector3.ZERO
	for node in get_nodes_in_group("bots"):
		if node is Node3D:
			var at := (node as Node3D).global_position
			if at.z < best:
				best = at.z
				where = at
	return where


## Obstáculo del grupo que está por delante del líder, entre `near` y `far` m.
func _hazard_ahead(group: String, near: float, far: float) -> Node3D:
	var leader_z := _leader_position().z
	var best: Node3D = null
	var best_gap := INF
	for node in get_nodes_in_group(group):
		if not (node is Node3D):
			continue
		var hazard := node as Node3D
		var gap := leader_z - hazard.global_position.z
		if gap < near or gap > far:
			continue
		if gap < best_gap:
			best_gap = gap
			best = hazard
	return best


## Centro visual del obstáculo (la raíz puede estar en el origen del mapa).
func _visual_center(node: Node3D) -> Vector3:
	var box := AABB()
	var found := false
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var part := mesh.global_transform * mesh.get_aabb()
		box = part if not found else box.merge(part)
		found = true
	if not found:
		return node.global_position
	return box.get_center()


## Espera a un bot que esté entre `near` y `far` metros del obstáculo.
func _bot_before(point: Vector3, near: float, far: float) -> Node3D:
	var waited := 0
	while waited < 1800:
		var best: Node3D = null
		var best_distance := INF
		for node in get_nodes_in_group("bots"):
			if not (node is Node3D):
				continue
			var bot := node as Node3D
			if bot.has_method("is_dead") and bool(bot.call("is_dead")):
				continue
			var distance := bot.global_position.distance_to(point)
			if distance >= near and distance <= far and distance < best_distance:
				best_distance = distance
				best = bot
		if best != null:
			return best
		await process_frame
		waited += 1
	return null


## Plano de seguimiento: la cámara va con uno de los bots que pasan por el
## obstáculo, así el corredor y el peligro entran siempre en el plano.
func _shot_follow(
	shot_name: String,
	round_index: int,
	keywords: Array,
	group: String,
	warm: int,
	offset: Vector3,
	ahead: float
) -> void:
	await _load_level(round_index)
	_set_hud_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var cam := _new_camera()
	await _frames(warm)
	var target := _pick_target(keywords, group, 30.0)
	var bot := _bot_near(target)
	if bot == null:
		push_warning("%s: sin bot que seguir, se omite el plano" % shot_name)
		_free_camera(cam)
		return
	_begin(shot_name)
	var total := int(SHOT_FRAMES.get(shot_name, 120))
	var focus := Vector3.ZERO
	for i in total:
		var t := _ease(float(i) / float(total - 1))
		var focus_now := bot.global_position
		focus = focus_now if i == 0 else focus.lerp(focus_now, 0.2)
		var moved := offset.rotated(Vector3.UP, -0.18 * t)
		cam.global_position = focus + moved
		var aim := focus + Vector3(0.0, 0.9, 0.0) + Vector3(0.0, 0.0, -ahead)
		cam.look_at(aim, Vector3.UP)
		await _save_frame()
	_report.append(
		{
			"shot": shot_name,
			"frames": total,
			"target": String(bot.name),
			"pos": _xyz(bot.global_position),
		}
	)
	_free_camera(cam)


## Bot más cercano a un punto (el que va a pasar por el obstáculo).
func _bot_near(target: Node3D) -> Node3D:
	var bots := get_nodes_in_group("bots")
	if bots.is_empty():
		return null
	if target == null:
		return bots[0] as Node3D
	var best: Node3D = null
	var best_distance := INF
	for node in bots:
		if not (node is Node3D):
			continue
		var bot := node as Node3D
		if bot.has_method("is_dead") and bool(bot.call("is_dead")):
			continue
		var distance := bot.global_position.distance_squared_to(target.global_position)
		if distance < best_distance:
			best_distance = distance
			best = bot
	return best


## Plano de acción: espera a que los bots lleguen al obstáculo y orbita cerca.
func _shot_action(
	shot_name: String, round_index: int, keywords: Array, group: String, warm: int, offset: Vector3
) -> void:
	await _load_level(round_index)
	_set_hud_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var cam := _new_camera()
	await _frames(warm)
	var target := _pick_target(keywords, group, 34.0)
	if target == null:
		push_warning("%s: sin objetivo, se omite el plano" % shot_name)
		_free_camera(cam)
		return
	var focus := target.global_position + Vector3(0.0, 1.0, 0.0)
	_begin(shot_name)
	var total := int(SHOT_FRAMES.get(shot_name, 120))
	var spin := 0.34 if offset.length() > 5.0 else 0.22
	for i in total:
		var t := _ease(float(i) / float(total - 1))
		var moved := offset.rotated(Vector3.UP, -spin * t)
		cam.global_position = focus + moved
		cam.look_at(focus, Vector3.UP)
		await _save_frame()
	_report.append(
		{
			"shot": shot_name,
			"frames": total,
			"target": String(target.name),
			"pos": _xyz(target.global_position),
		}
	)
	_free_camera(cam)


# --- Utilidades -------------------------------------------------------------


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _begin(name: String) -> void:
	_shot = name
	_frame = 0
	print("  plano ", name)


func _save_frame() -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := _dir.path_join("frames").path_join("%s_%04d.jpg" % [_shot, _frame])
	var error := image.save_jpg(path, 0.92)
	if error != OK:
		push_error("No se pudo guardar " + path)
	_frame += 1
	_total_frames += 1
	await process_frame


func _ease(t: float) -> float:
	var clamped := clampf(t, 0.0, 1.0)
	return clamped * clamped * (3.0 - 2.0 * clamped)


func _show_scene(path: String) -> bool:
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
		await process_frame
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("No se pudo cargar " + path)
		return false
	var scene := packed.instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	return true


## Carga una ronda del torneo sin jugador: los bots corren solos y él no estorba.
func _load_level(round_index: int) -> bool:
	var game: Node = root.get_node("GameSession")
	game.call("start_tournament_at", round_index)
	game.call("set_player_active", false)
	game.set("bot_count", int(game.call("field_for_round", round_index)))
	var path := String(game.get("level_path"))
	if not await _show_scene(path):
		return false
	await _frames(2)
	var player := get_first_node_in_group("player") as Node3D
	if player != null:
		player.visible = false
	return true


func _set_hud_visible(value: bool) -> void:
	var hud := get_first_node_in_group("hud") as CanvasLayer
	if hud != null:
		hud.visible = value


func _new_camera() -> Camera3D:
	var cam := Camera3D.new()
	cam.name = "TrailerCamera"
	cam.fov = 58.0
	cam.near = 0.05
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	return cam


func _free_camera(cam: Camera3D) -> void:
	if cam != null and is_instance_valid(cam):
		cam.queue_free()


func _level_info() -> LevelInfo:
	return get_first_node_in_group("level_info") as LevelInfo


## Nodo de interés justo por delante del bot que va primero. Así los bots
## entran en el plano en vez de quedarse fuera de cámara.
func _pick_target(keywords: Array, group: String, ahead: float) -> Node3D:
	var leader_z := INF
	for bot in get_nodes_in_group("bots"):
		if bot is Node3D:
			leader_z = minf(leader_z, (bot as Node3D).global_position.z)
	var candidates: Array[Node3D] = []
	if not group.is_empty():
		for node in get_nodes_in_group(group):
			if node is Node3D:
				candidates.append(node as Node3D)
	if candidates.is_empty() and current_scene != null:
		for node in current_scene.find_children("*", "Node3D", true, false):
			var node_name := String(node.name).to_lower()
			for keyword in keywords:
				if node_name.contains(String(keyword).to_lower()):
					candidates.append(node as Node3D)
					break
	if candidates.is_empty():
		return null
	var best: Node3D = null
	var best_score := INF
	for node in candidates:
		var z := node.global_position.z
		# Prefiere lo que está por delante del líder y cerca de él.
		var score := absf(z - (leader_z - ahead))
		if z > leader_z + 6.0:
			score += 40.0
		if score < best_score:
			best_score = score
			best = node
	return best


func _xyz(value: Vector3) -> Array:
	return [snappedf(value.x, 0.01), snappedf(value.y, 0.01), snappedf(value.z, 0.01)]


func _write_manifest() -> void:
	var data := {
		"fps": FPS,
		"resolution": str(root.get_texture().get_size()),
		"frames": str(_total_frames),
		"seconds": str(float(_total_frames) / float(FPS)),
		"shots": _report,
	}
	var file := FileAccess.open(_dir.path_join("manifest.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))
		file.close()
