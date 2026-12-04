extends SceneTree

## Genera los retratos headshot de las fichas de personaje a partir de los
## modelos reales, con el cuerpo fijado en el catálogo.
##
## Uso, desde `proyecto/` y con ventana (no `--headless`, hace falta render):
##   ../.tools/Godot_v4.7.2-stable_win64_console.exe --path . -s res://tools/render_portraits.gd
##
## Escribe en `res://assets/ui/portraits/`; después hay que importar los PNG
## (Godot los recoge al abrir el proyecto o con `--import`).

const OUT_DIR := "res://assets/ui/portraits/"
const SIZE := 256
const CAMERA_POS := Vector3(0.0, 1.02, 1.0)
const LOOK_AT := Vector3(0.0, 1.0, 0.0)


func _initialize() -> void:
	_run()


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path(OUT_DIR)
	if DirAccess.make_dir_recursive_absolute(out_dir) != OK:
		push_error("No se pudo crear " + out_dir)
		quit(1)
		return
	var manifest := {}
	for entry in CharacterCatalog.CHARACTERS:
		var id := String(entry["id"])
		var variant := CharacterCatalog.fixed_variant(id)
		if variant < 0:
			push_warning("%s no tiene cuerpo fijo; el retrato puede variar." % id)
			variant = CharacterCatalog.session_variant(id)
		var model_path := String(CharacterCatalog.variant_paths(id)[variant])
		var viewport := _make_viewport()
		root.add_child(viewport)
		var model := CharacterCatalog.build_model(id, "PortraitModel")
		if model == null:
			push_error("No se pudo cargar el retrato de " + id)
			viewport.free()
			continue
		# El retrato es un primer plano limpio: sin sombra proyectada sobre la
		# cara (el mismo motivo que en el escaparate del lobby).
		for mesh in model.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
		viewport.add_child(model)
		var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim != null and anim.has_animation("Idle"):
			anim.play("Idle")
		for _frame in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		var path := OUT_DIR + id + ".png"
		var error := image.save_png(path)
		print("%-10s -> %s err=%d" % [id, path, error])
		manifest[id] = {
			"variant": variant,
			"model": model_path,
			"model_md5": FileAccess.get_md5(model_path),
			"portrait_md5": FileAccess.get_md5(path),
		}
		viewport.free()
		await process_frame
	var manifest_path := OUT_DIR + "manifest.json"
	var manifest_file := FileAccess.open(manifest_path, FileAccess.WRITE)
	if manifest_file == null:
		push_error("No se pudo escribir " + manifest_path)
		quit(1)
		return
	manifest_file.store_string(JSON.stringify(manifest, "\t"))
	manifest_file.close()
	print("Manifiesto de retratos -> ", manifest_path)
	quit(0)


func _make_viewport() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X

	var camera := Camera3D.new()
	camera.name = "PortraitCamera"
	camera.fov = 40.0
	camera.near = 0.01
	camera.far = 10.0
	camera.current = true
	# look_at exige estar dentro del árbol; esta variante también funciona
	# antes de añadir la cámara al viewport.
	camera.look_at_from_position(CAMERA_POS, LOOK_AT, Vector3.UP)
	viewport.add_child(camera)

	var key := DirectionalLight3D.new()
	key.name = "Key"
	key.rotation_degrees = Vector3(-25.0, 25.0, 0.0)
	key.light_color = Color(1.0, 0.96, 0.88)
	key.light_energy = 1.0
	key.shadow_enabled = false
	viewport.add_child(key)

	var fill := OmniLight3D.new()
	fill.name = "Fill"
	fill.position = Vector3(-0.8, 1.2, 1.2)
	fill.light_color = Color(0.45, 0.86, 1.0)
	fill.light_energy = 0.5
	fill.omni_range = 4.0
	viewport.add_child(fill)

	var rim := OmniLight3D.new()
	rim.name = "Rim"
	rim.position = Vector3(0.8, 1.5, -0.8)
	rim.light_color = Color(1.0, 0.55, 0.16)
	rim.light_energy = 0.6
	rim.omni_range = 4.0
	viewport.add_child(rim)
	return viewport
