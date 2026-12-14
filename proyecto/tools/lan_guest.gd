extends SceneTree

## Invitado de mentira para el trailer: se conecta a la sala LAN del proceso de
## captura y se queda dentro mientras se graba el panel. No toca el perfil del
## jugador ni escribe nada en disco.
##
## Uso:
##   godot --headless --path . -s res://tools/lan_guest.gd -- \
##     --name=Marta --character=cowboy


const PORT := 7801


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var display_name := "Invitado"
	var character := "chef"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--name="):
			display_name = arg.trim_prefix("--name=")
		elif arg.begins_with("--character="):
			character = arg.trim_prefix("--character=")
	await process_frame

	var lan := root.get_node_or_null("LanSession")
	if lan == null:
		push_error("No hay LanSession en el árbol")
		quit(1)
		return

	var joined := false
	for _attempt in 25:
		if String(lan.call("join_game", "127.0.0.1", display_name, PORT)).is_empty():
			joined = true
			break
		await create_timer(1.0).timeout
	if not joined:
		push_error("No se pudo entrar en la sala de captura")
		quit(1)
		return

	await create_timer(1.0).timeout
	lan.call("set_local_character", character)
	await create_timer(40.0).timeout
	await lan.call("leave")
	quit()
