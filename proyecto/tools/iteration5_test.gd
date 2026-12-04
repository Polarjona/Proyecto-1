extends SceneTree

## Iteration 5 checks: menú de dos modos, submenú Personaje con desbloqueos por
## monedas, vista previa entera, flecha única, recompensas según tiempo y
## puesto, respawns sobre suelo firme y salida del balancín conectada con la
## plataforma de llegada. También comprueba que el balancín empuja a los bots
## igual que al jugador.

## Personaje de pago con el que se prueba la compra (y la fila del roster que
## le corresponde).
const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const PAID_ID := "worker"
const PAID_ROW := "Worker"
## Última fila del roster, para comprobar que la lista entera cabe en el panel.
const LAST_ROW := "Caballero"

var _failures := 0
var _last_results: Dictionary = {}


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("OK:   ", label)
	else:
		print("FAIL: ", label)
		_failures += 1


func _run() -> void:
	var save: Node = root.get_node("SaveManager")
	var session: Node = root.get_node("GameSession")
	await process_frame
	await process_frame
	# Perfil aislado: este test compra, equipa y guarda personajes.
	var test_profile := "user://profile.iteration5_test.json"
	save.call("use_profile_path", test_profile)
	# Tambien el respaldo: si queda uno viejo, `load_profile` lo recupera.
	for path in [test_profile, test_profile + ".bak", test_profile + ".corrupt"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	save.call("load_profile")
	# El perfil aislado nace en español; sin esto el idioma del perfil real manda.
	save.call("apply_settings")
	# GameSession ya se ha inicializado con el perfil real: fija el circuito del
	# perfil aislado para que la ruta empiece en el primer nodo, pase lo que pase
	# en la partida del usuario.
	session.call("set_classic_level", 0)
	await process_frame
	var original_profile: Dictionary = (save.get("data") as Dictionary).duplicate(true)

	# --- Menú: dos modos y submenú Personaje ------------------------------
	var menu := (load(MENU_SCENE) as PackedScene).instantiate() as Control
	root.add_child(menu)
	current_scene = menu
	await process_frame
	await process_frame
	_check(
		menu.get_node_or_null("ModeCards/ClassicCard") != null,
		"El menú ofrece la carrera clásica"
	)
	_check(
		menu.get_node_or_null("ModeCards/TournamentCard") != null,
		"El menú ofrece el torneo con bots"
	)
	_check(
		menu.get_node_or_null("ModeCards/BotsButton") == null,
		"Ya no hay un tercer modo de juego"
	)
	_check(
		String(ProjectSettings.get_setting("application/config/name")) == "Tumble Rush",
		"El juego tiene nombre propio: %s" % ProjectSettings.get_setting("application/config/name")
	)
	_check(
		(menu.get_node("TopBar/HBox/Logo/Title") as Label).text == "TUMBLE RUSH",
		"El lobby muestra el nombre nuevo"
	)

	# --- Lobby: fondo y estilo cartoon ------------------------------------
	var background := menu.get_node_or_null("Background") as ColorRect
	_check(
		(
			background != null
			and background.material is ShaderMaterial
			and menu.get_node_or_null("Rings") == null
		),
		"El fondo del lobby es un campo de color con foco, sin líneas"
	)

	# --- Lobby: puesta en escena ------------------------------------------
	var classic_card: Button = menu.get_node("ModeCards/ClassicCard")
	var tournament_card: Button = menu.get_node("ModeCards/TournamentCard")
	var classic_style := classic_card.get_theme_stylebox("normal") as StyleBoxFlat
	var classic_pressed := classic_card.get_theme_stylebox("pressed") as StyleBoxFlat
	_check(
		(
			classic_style != null
			and classic_style.corner_radius_top_left >= 16
			and classic_style.border_width_top >= 4
			and classic_style.shadow_size >= 1
			and classic_style.shadow_offset.y >= 3
		),
		(
			"La tarjeta clásica es una pegatina con sombra real (radio %d, borde %d, sombra %d px)"
			% [
				classic_style.corner_radius_top_left if classic_style else 0,
				classic_style.border_width_top if classic_style else 0,
				classic_style.shadow_size if classic_style else 0
			]
		)
	)
	_check(
		(
			classic_style != null
			and classic_pressed != null
			and classic_pressed.shadow_offset.y < classic_style.shadow_offset.y
			and classic_pressed.content_margin_top > classic_style.content_margin_top
		),
		(
			"Al pulsar la tarjeta clásica se hunde (sombra %d -> %d px, texto %d -> %d px)"
			% [
				classic_style.shadow_offset.y if classic_style else 0,
				classic_pressed.shadow_offset.y if classic_pressed else 0,
				classic_style.content_margin_top if classic_style else 0,
				classic_pressed.content_margin_top if classic_pressed else 0
			]
		)
	)
	var nav_button: Button = menu.get_node("TopBar/HBox/NavRow/CharacterButton")
	var nav_style := nav_button.get_theme_stylebox("normal") as StyleBoxFlat
	_check(
		(
			nav_style != null
			and nav_button.theme_type_variation == &"NavButton"
			and nav_style.border_width_top == 0
			and nav_style.shadow_size == 0
			and nav_style.bg_color.a < 0.1
		),
		(
			"Los accesos del lobby son enlaces callados, sin pegatina (fondo %.2f)"
			% [nav_style.bg_color.a if nav_style else -1.0]
		)
	)
	var panel_style := (
		(menu.get_node("SeasonCard") as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	)
	_check(
		(
			panel_style != null
			and panel_style.border_width_top <= 1
			and panel_style.shadow_size == 0
			and panel_style.bg_color.a > 0.9
		),
		"La ruta de circuitos es un panel callado, no una pegatina"
	)
	_check(
		menu.theme != null and menu.theme.default_font != null,
		"El lobby usa una tipografía redondeada propia"
	)
	_check(
		not (menu.get_node("Scrim") as ColorRect).visible,
		"El lobby empieza sin scrim ni modal de modos"
	)
	_check(
		classic_card.visible and tournament_card.visible,
		"El lobby muestra las dos tarjetas de modo"
	)
	_check(
		(
			classic_card.get_global_rect().size.x >= 280.0
			and classic_card.get_global_rect().size.y >= 80.0
		),
		(
			"La tarjeta clásica es el protagonista (%.0fx%.0f)"
			% [classic_card.get_global_rect().size.x, classic_card.get_global_rect().size.y]
		)
	)
	_check(
		classic_card.theme_type_variation == &"ActionCard",
		"La carrera clásica es la tarjeta de acción"
	)
	_check(
		tournament_card.theme_type_variation == &"InfoCard",
		"El torneo es una tarjeta informativa, no la acción principal"
	)
	var route_list: VBoxContainer = menu.get_node("SeasonCard/VBox/RouteList")
	var route_count := int(session.call("level_count"))
	_check(
		route_list.get_child_count() == route_count,
		"La ruta ofrece los %d circuitos (%d nodos)" % [route_count, route_list.get_child_count()]
	)
	var route_one := route_list.get_child(0) as Button
	_check(route_one.button_pressed, "El circuito guardado aparece seleccionado en la ruta")
	var route_medal := route_one.get_node("Row/Medal") as Label
	_check(
		route_medal != null and not route_medal.text.is_empty(),
		(
			"Cada nodo de la ruta muestra su medalla (%s)"
			% (route_medal.text if route_medal else "sin medalla")
		)
	)

	var lobby_stage: Node3D = menu.get_node("LobbyStage/SubViewport/Stage")
	var lobby_viewport := menu.get_node("LobbyStage/SubViewport") as SubViewport
	var lobby_camera := menu.get_node("LobbyStage/SubViewport/Camera3D") as Camera3D
	var lobby_model := lobby_stage.get_node_or_null("LobbyModel") as Node3D
	_check(lobby_model != null, "El lobby enseña al corredor equipado en 3D")
	if lobby_model != null:
		var bounds := _screen_bounds(lobby_stage, lobby_camera)
		_check(
			(
				int(bounds["outside"]) == 0
				and int(bounds["vertices"]) > 0
				and float(bounds["top"]) > 6.0
				and float(bounds["bottom"]) < float(lobby_viewport.size.y) - 6.0
				and float(bounds["left"]) > 6.0
				and float(bounds["right"]) < float(lobby_viewport.size.x) - 6.0
			),
			(
				(
					"El lobby encuadra al personaje y su peana enteros "
					+ "(%.0f..%.0f de %d px, %d vértices, %d fuera, x %.0f..%.0f)"
				)
				% [
					float(bounds["top"]),
					float(bounds["bottom"]),
					lobby_viewport.size.y,
					int(bounds["vertices"]),
					int(bounds["outside"]),
					float(bounds["left"]),
					float(bounds["right"])
				]
			)
		)
	var player_name: Label = menu.get_node("PlayerBadge/HBox/VBox/PlayerNameLabel")
	_check(
		player_name.text == CharacterCatalog.display_name(save.call("character_id")),
		"El lobby muestra el nombre del corredor equipado (%s)" % player_name.text
	)
	var removed_season_nodes := [
		"SeasonCard/VBox/Separator",
		"SeasonCard/VBox/BestTimeLabel",
		"SeasonCard/VBox/MedalLabel",
		"SeasonCard/VBox/LobbyProgress",
		"SeasonCard/VBox/LobbyProgressLabel",
	]
	var removed_found := 0
	for path in removed_season_nodes:
		if menu.get_node_or_null(path) != null:
			removed_found += 1
	_check(
		removed_found == 0,
		"La tarjeta de temporada no conserva récord, umbrales, progreso ni ayuda (%d restos)"
		% removed_found
	)
	var season_vbox: VBoxContainer = menu.get_node("SeasonCard/VBox") as VBoxContainer
	_check(
		season_vbox.get_child_count() == 3 and season_vbox.get_node_or_null("RouteList") != null,
		"La tarjeta de temporada queda en cabecera y ruta, sin bloques extra"
	)
	var pieces: Array[Rect2] = [
		(menu.get_node("SeasonCard") as Control).get_global_rect(),
		(menu.get_node("PlayerBadge") as Control).get_global_rect(),
		classic_card.get_global_rect(),
		tournament_card.get_global_rect(),
		(menu.get_node("LobbyStage") as Control).get_global_rect(),
		(menu.get_node("TopBar") as Control).get_global_rect(),
	]
	var overlapping := 0
	for i in pieces.size():
		for j in range(i + 1, pieces.size()):
			if pieces[i].intersects(pieces[j]):
				overlapping += 1
	_check(overlapping == 0, "Las piezas del lobby no se solapan (%d cruces)" % overlapping)

	var character_panel: Control = menu.get_node("CharacterPanel")
	_check(
		character_panel != null and not character_panel.visible,
		"El submenú Personaje empieza cerrado"
	)
	# La insignia es el propio botón: sin panel de fondo ni capa transparente
	# encima, cualquier punto de la pastilla recibe el clic.
	var coins_badge: Button = menu.get_node("TopBar/HBox/CoinsBadge") as Button
	var coins_skin: StyleBoxFlat = null
	if coins_badge != null:
		coins_skin = coins_badge.get_theme_stylebox("normal") as StyleBoxFlat
	_check(
		(
			coins_badge != null
			and coins_badge.get_child_count() == 0
			and coins_badge.focus_mode == Control.FOCUS_ALL
			and coins_badge.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND
			and not coins_badge.text.is_empty()
			and coins_skin != null
			and coins_skin.bg_color.a > 0.9
		),
		"La insignia de monedas es un único botón con la piel de la barra"
	)
	var top_bar: Control = menu.get_node("TopBar")
	_check(
		(
			coins_badge != null
			and is_equal_approx(coins_badge.size.x, 132.0)
			and top_bar.get_global_rect().encloses(coins_badge.get_global_rect())
		),
		"La insignia conserva su hueco de 132 px dentro de la barra"
	)
	# Una sola conexión: la misma ruta que abre el resto del lobby, sin un
	# manejador paralelo que pueda duplicar la navegación.
	var coins_links: Array = []
	if coins_badge != null:
		coins_links = coins_badge.pressed.get_connections()
	_check(
		(
			coins_links.size() == 1
			and coins_links[0]["callable"].get_object() == menu
			and coins_links[0]["callable"].get_method() == &"_on_character_pressed"
		),
		"La insignia abre Personaje por una sola conexión"
	)
	coins_badge.pressed.emit()
	await process_frame
	_check(character_panel.visible, "La insignia de monedas abre Personaje")
	menu.call("_close_panels")
	await process_frame
	_check(not character_panel.visible, "Cerrar Personaje desde monedas devuelve el lobby")
	# La ficha del jugador ya no es una pegatina muerta: abre Personaje.
	var change_button: Button = menu.get_node("PlayerBadge/ChangeButton") as Button
	_check(change_button != null, "La ficha del jugador tiene zona pulsable")
	change_button.pressed.emit()
	await process_frame
	_check(character_panel.visible, "La ficha del jugador abre Personaje")
	menu.call("_close_panels")
	await process_frame
	_check(not character_panel.visible, "Cerrar el panel devuelve el lobby")
	# La peana también es una zona clicable: el escaparate no es decorativo.
	var stage_button: Button = menu.get_node("LobbyStageButton") as Button
	_check(stage_button != null, "El corredor y su peana tienen zona clicable")
	stage_button.pressed.emit()
	await process_frame
	_check(character_panel.visible, "Clicar el corredor abre Personaje")
	menu.call("_close_panels")
	await process_frame
	_check(not character_panel.visible, "Cerrar Personaje devuelve el lobby")
	var character_button: Button = menu.get_node("TopBar/HBox/NavRow/CharacterButton")
	character_button.pressed.emit()
	await process_frame
	_check(character_panel.visible, "El botón PERSONAJE abre su submenú")
	var panel_rect := character_panel.get_global_rect()
	var last_row: Control = menu.get_node(
		(
			"CharacterPanel/VBox/Body/RosterScroll/Roster/%sButton/%sRow/%sLabels/%sStatus"
			% [LAST_ROW, LAST_ROW, LAST_ROW, LAST_ROW]
		)
	)
	_check(
		panel_rect.size.x <= menu.size.x and panel_rect.size.y <= menu.size.y,
		"El submenú cabe en la pantalla"
	)
	# Con diez personajes la lista es más alta que su ventana: se baja hasta el
	# final y se comprueba que el último también queda dentro del panel.
	var scroll: ScrollContainer = menu.get_node("CharacterPanel/VBox/Body/RosterScroll")
	scroll.scroll_vertical = 100000
	await process_frame
	await process_frame
	_check(
		panel_rect.encloses(last_row.get_global_rect()),
		"Al bajar del todo, el último personaje sigue dentro del panel"
	)
	scroll.scroll_vertical = 0
	await process_frame

	# Cuenta las filas del roster en vez de una lista fija: añadir personajes al
	# catálogo no debe obligar a tocar el test.
	var roster := 0
	for row in menu.get_node("CharacterPanel/VBox/Body/RosterScroll/Roster").get_children():
		if row is Button:
			roster += 1
	_check(
		roster == CharacterCatalog.CHARACTERS.size(),
		"El submenú lista los %d personajes (%d)" % [CharacterCatalog.CHARACTERS.size(), roster]
	)
	var preview_stage: Node3D = menu.get_node(
		"CharacterPanel/VBox/Body/PreviewBox/CharacterPreview/SubViewport/Stage"
	)
	var preview_viewport := (
		menu.get_node("CharacterPanel/VBox/Body/PreviewBox/CharacterPreview/SubViewport")
		as SubViewport
	)
	await process_frame
	var framed_model := preview_stage.get_node_or_null("PreviewModel") as Node3D
	_check(framed_model != null, "El submenú muestra una vista previa 3D")
	if framed_model != null:
		var preview_camera := preview_viewport.get_node("Camera3D") as Camera3D
		var bounds := _screen_bounds(preview_stage, preview_camera)
		_check(
			(
				int(bounds["outside"]) == 0
				and int(bounds["vertices"]) > 0
				and float(bounds["top"]) > 6.0
				and float(bounds["bottom"]) < float(preview_viewport.size.y) - 6.0
			),
			(
				(
					"La vista previa encuadra al personaje y su peana enteros "
					+ "(%.0f..%.0f de %d px, %d vértices, %d fuera, x %.0f..%.0f)"
				)
				% [
					float(bounds["top"]),
					float(bounds["bottom"]),
					preview_viewport.size.y,
					int(bounds["vertices"]),
					int(bounds["outside"]),
					float(bounds["left"]),
					float(bounds["right"])
				]
			)
		)

	# --- Desbloqueos con monedas ------------------------------------------
	var profile: Dictionary = save.get("data")
	var old_coins: int = int(profile.get("coins", 0))
	var old_unlocks: Array = (profile.get("unlocked_characters", []) as Array).duplicate()
	var old_character := String(save.call("character_id"))
	profile["coins"] = 50
	profile["unlocked_characters"] = [CharacterCatalog.default_id()]
	profile["character"] = CharacterCatalog.default_id()
	save.call("save_profile")

	_check(
		bool(save.call("is_character_unlocked", CharacterCatalog.default_id())),
		"El personaje gratis viene desbloqueado de fábrica"
	)
	_check(
		not bool(save.call("is_character_unlocked", PAID_ID)),
		"%s empieza bloqueado" % CharacterCatalog.display_name(PAID_ID)
	)
	save.call("set_character", PAID_ID)
	_check(
		String(save.call("character_id")) == CharacterCatalog.default_id(),
		"No se puede equipar un personaje bloqueado"
	)
	_check(
		not bool(save.call("buy_character", PAID_ID)),
		"Sin monedas suficientes no se desbloquea %s" % CharacterCatalog.display_name(PAID_ID)
	)

	menu.call("_refresh_character_panel")
	var paid_button: Button = menu.get_node(
		"CharacterPanel/VBox/Body/RosterScroll/Roster/%sButton" % PAID_ROW
	)
	paid_button.pressed.emit()
	await process_frame
	var buy_button: Button = menu.get_node("CharacterPanel/VBox/Body/PreviewBox/BuyButton")
	_check(
		buy_button.disabled and buy_button.text.begins_with("NECESITAS"),
		"El botón de compra avisa de las monedas que faltan (%s)" % buy_button.text
	)

	profile["coins"] = 1000
	save.call("save_profile")
	menu.call("_refresh_character_panel")
	_check(
		not buy_button.disabled and buy_button.text.begins_with("DESBLOQUEAR"),
		"Con monedas suficientes se puede comprar (%s)" % buy_button.text
	)
	buy_button.pressed.emit()
	await process_frame
	_check(
		bool(save.call("is_character_unlocked", PAID_ID)),
		"%s queda desbloqueado al comprarlo" % CharacterCatalog.display_name(PAID_ID)
	)
	_check(
		int(save.call("coins")) == 1000 - int(save.call("character_price", PAID_ID)),
		"La compra descuenta su precio (%d monedas)" % int(save.call("coins"))
	)
	_check(String(save.call("character_id")) == PAID_ID, "El personaje comprado queda equipado")
	var paid_status: Label = menu.get_node(
		(
			"CharacterPanel/VBox/Body/RosterScroll/Roster/%sButton/%sRow/%sLabels/%sStatus"
			% [PAID_ROW, PAID_ROW, PAID_ROW, PAID_ROW]
		)
	)
	_check(
		paid_status.text == "ELEGIDO",
		"El submenú marca el personaje elegido (%s)" % paid_status.text
	)
	var preview_model: Node3D = preview_stage.get_node_or_null("PreviewModel")
	_check(
		preview_model != null and String(menu.get("_preview_id")) == PAID_ID,
		"La vista previa muestra el personaje comprado (%s)" % String(menu.get("_preview_id"))
	)

	# El elegido se guarda en el perfil y sobrevive a una recarga.
	save.call("load_profile")
	_check(
		(
			String(save.call("character_id")) == PAID_ID
			and bool(save.call("is_character_unlocked", PAID_ID))
		),
		"El desbloqueo y el personaje se conservan en el perfil"
	)

	# Restaura el perfil de quien ejecuta el test.
	profile = save.get("data")
	profile["coins"] = old_coins
	profile["unlocked_characters"] = old_unlocks
	profile["character"] = old_character
	save.call("save_profile")
	menu.queue_free()
	await process_frame

	# --- Monedas según tiempo y puesto ------------------------------------
	# Umbral de bronce del circuito de prueba: el reparto ya no lleva un tiempo
	# global por defecto, cada circuito pasa el suyo.
	var bronze := 130.0
	var fast_win: Dictionary = save.call("coin_reward", 70.0, "gold", 1, bronze)
	var slow_last: Dictionary = save.call("coin_reward", 150.0, "none", 8, bronze)
	var slow_win: Dictionary = save.call("coin_reward", 125.0, "bronze", 1, bronze)
	var no_bonus: Dictionary = save.call("coin_reward", 400.0, "none", 0, bronze)
	_check(
		int(fast_win["total"]) > int(slow_last["total"]),
		(
			"Una carrera rápida y ganada paga más que una lenta y última (%d vs %d)"
			% [int(fast_win["total"]), int(slow_last["total"])]
		)
	)
	_check(
		int(fast_win["time"]) > int(slow_win["time"]),
		(
			"Mejor tiempo paga más monedas de tiempo (%d vs %d)"
			% [int(fast_win["time"]), int(slow_win["time"])]
		)
	)
	_check(
		int(slow_win["position"]) > int(no_bonus["position"]),
		"Mejor puesto paga más monedas de clasificación"
	)
	_check(
		int(no_bonus["total"]) == int(no_bonus["base"]),
		"Sin tiempo ni puesto solo queda la base (%d)" % int(no_bonus["total"])
	)

	# --- Carrera: arranque del modo correcto ------------------------------
	session.call("start_classic")
	_check(not bool(session.call("is_bot_race")), "El modo clásico no tiene bots")
	_check(bool(session.call("is_tournament")) == false, "El modo clásico no es torneo")

	# --- Repaso geométrico del circuito ----------------------------------
	var game := (load(LevelPaths.PIVOT_PUSH) as PackedScene).instantiate() as Node3D
	root.add_child(game)
	current_scene = game
	for i in 3:
		await process_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state

	for node in get_nodes_in_group("checkpoints"):
		var checkpoint := node as Node3D
		var marker := checkpoint.get_node("SpawnMarker") as Node3D
		var spawn: Vector3 = marker.global_position + Vector3.UP * 0.5
		var floor_y := _floor_y(space, Vector3(spawn.x, spawn.y + 0.05, spawn.z))
		_check(
			floor_y > -50.0 and floor_y < spawn.y,
			(
				"%s respawnea sobre suelo firme (suelo %.2f, spawn %.2f)"
				% [String(checkpoint.get("checkpoint_name")), floor_y, spawn.y]
			)
		)

	# Respawn real en el checkpoint del pasillo de cintas: el jugador debe
	# quedarse sobre la plataforma, no caer al vacío.
	var player := get_first_node_in_group("player") as CharacterBody3D
	var conveyor_cp: Node3D = null
	for node in get_nodes_in_group("checkpoints"):
		if String(node.get("checkpoint_name")) == "Checkpoint 2":
			conveyor_cp = node as Node3D
	if conveyor_cp != null:
		var spawn: Transform3D = (conveyor_cp.get_node("SpawnMarker") as Node3D).global_transform
		spawn.origin.y += 0.5
		player.call("respawn_at", spawn)
		for i in 60:
			await physics_frame
		_check(
			player.is_on_floor() and player.global_position.y > -1.0,
			(
				"Tras el respawn del pasillo de cintas el jugador sigue en la plataforma (y=%.2f)"
				% player.global_position.y
			)
		)

	# El jugador real cruza el balancín y llega andando a su plataforma.
	player.call("respawn_at", Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -45.5)))
	await physics_frame
	Input.action_press("move_forward")
	# Se para al pisar la landing: seguir andando acaba en las rampas de bolas y
	# la comprobación miraba un estado de la carrera que no es el del balancín.
	var crossed := false
	for i in 480:
		await physics_frame
		if player.global_position.z < -62.0:
			crossed = player.is_on_floor() and player.global_position.y > -3.5
			break
	Input.action_release("move_forward")
	_check(
		crossed,
		(
			"Se puede cruzar del balancín a su landing (z=%.2f, y=%.2f)"
			% [player.global_position.z, player.global_position.y]
		)
	)

	# La salida del balancín tiene que ser continua hasta la plataforma.
	var max_step := 0.0
	var void_gaps := 0
	var previous := 0.0
	var first := true
	for i in 21:
		var z := -56.5 - float(i) * 0.5
		var floor_y := _floor_y(space, Vector3(0, 20, z))
		if floor_y <= -50.0:
			void_gaps += 1
			continue
		if not first:
			max_step = maxf(max_step, absf(floor_y - previous))
		previous = floor_y
		first = false
	_check(void_gaps == 0, "No hay huecos entre el balancín y su landing (%d)" % void_gaps)
	_check(max_step <= 0.65, "La salida del balancín es pisable (escalón máx %.2f m)" % max_step)
	_check(_floor_y(space, Vector3(0, 20, -58)) < -1.0, "Hay rampa descendente tras la tabla")
	_check(
		absf(_floor_y(space, Vector3(0, 20, -65))) < 0.3,
		"La rampa termina al nivel de la plataforma de llegada"
	)

	# La punta volcada de la tabla cae sobre la rampa, no al vacío.
	var board := game.get_node("Course/SeeSaw") as Node3D
	var tip: Vector3 = (
		board.global_position + Basis(Vector3.RIGHT, -0.5) * Vector3(0.0, 0.175, -5.0)
	)
	var landing_under_tip := _floor_y(space, Vector3(tip.x, tip.y + 2.0, tip.z))
	_check(
		landing_under_tip > -50.0 and absf(landing_under_tip - tip.y) < 1.2,
		(
			"La punta volcada del balancín tiene rampa debajo (punta %.2f, suelo %.2f)"
			% [tip.y, landing_under_tip]
		)
	)

	# --- El balancín empuja a los bots igual que al jugador ---------------
	var saw := (load("res://scenes/obstacles/see_saw.tscn") as PackedScene).instantiate() as Node3D
	saw.set_physics_process(false)
	game.add_child(saw)
	saw.global_position = Vector3(0, 0, -51)
	saw.rotation = Vector3(-0.5, 0, 0)
	saw.set("_tilt", -0.5)
	var bot := (load("res://scenes/race/bot_racer.tscn") as PackedScene).instantiate() as Node3D
	bot.set_physics_process(false)
	game.add_child(bot)
	bot.global_position = saw.global_position + Vector3(0, 0.6, -3.0)
	var riders: Array[Node3D] = [bot]
	saw.call("_apply_slide", riders)
	var external: Vector3 = bot.get("_external")
	_check(
		external.z < -1.0,
		"La tabla volcada desliza al bot cuesta abajo (empuje z=%.2f)" % external.z
	)
	_check(
		absf(external.z) >= float(saw.get("slide_speed")) * 0.95,
		"El bot recibe el mismo deslizamiento que el jugador"
	)

	# --- La tarjeta de torneo arranca el modo con bots --------------------
	game.queue_free()
	await process_frame
	await process_frame
	var menu2 := (load(MENU_SCENE) as PackedScene).instantiate() as Control
	root.add_child(menu2)
	current_scene = menu2
	await process_frame
	var tournament_card2: Button = menu2.get_node("ModeCards/TournamentCard")
	tournament_card2.pressed.emit()
	await process_frame
	_check(
		bool(session.call("is_tournament")) and bool(session.call("is_bot_race")),
		"La tarjeta de torneo activa el modo con bots"
	)
	await create_timer(1.2).timeout
	_check(
		(
			current_scene != null
			and current_scene.scene_file_path.ends_with("scenes/levels/pivot_push.tscn")
		),
		"El torneo carga la escena de carrera"
	)

	# --- Resultado de una carrera con bots ---------------------------------
	var race_manager: Node = get_first_node_in_group("race_manager")
	_check(race_manager != null, "El torneo arranca su RaceManager")
	if race_manager != null:
		race_manager.results_ready.connect(_on_results)
		race_manager.call("finish_race")
		# El torneo cierra la ronda cuando el director decide las plazas; el
		# test fuerza esa publicación para comprobar el panel sin esperar.
		race_manager.call("publish_pending")
		await process_frame
	# Al acabar, el mundo se congela: el corredor suelta el mando y los bots
	# dejan de correr, así el puesto del panel no cambia después de mostrarse.
	var racing_player := get_first_node_in_group("player")
	var director := get_first_node_in_group("race_director")
	_check(
		racing_player != null and bool(racing_player.get("input_locked")),
		"Al terminar, el jugador deja de responder"
	)
	_check(
		director != null and bool(director.call("is_frozen")), "Al terminar, los bots se congelan"
	)
	_check(
		int(_last_results.get("position", 0)) >= 1,
		"La carrera con bots registra el puesto (%d)" % int(_last_results.get("position", 0))
	)
	_check(
		(
			int(_last_results.get("coins", 0)) > 0
			and not (_last_results.get("coins_breakdown", {}) as Dictionary).is_empty()
		),
		"El resultado trae monedas y su desglose (%d)" % int(_last_results.get("coins", 0))
	)
	var hud := current_scene.get_node_or_null("HUD")
	var breakdown_node := (
		hud.get_node_or_null("Root/ResultsPanel/VBox/ResultsCoinBreakdown") if hud else null
	)
	_check(
		breakdown_node == null,
		"El HUD de meta ya no enseña el desglose Base/Tiempo/Medalla"
	)
	var results_panel5: PanelContainer = (
		hud.get_node_or_null("Root/ResultsPanel") as PanelContainer if hud else null
	)
	_check(
		results_panel5 != null and results_panel5.size.y <= 560.0,
		"El panel de meta usa el layout compacto sin el desglose"
	)
	var results_time5: Label = (
		hud.get_node_or_null("Root/ResultsPanel/VBox/ResultsTime") as Label if hud else null
	)
	_check(
		(
			results_time5 != null
			and results_time5.get_theme_font_size("font_size") >= 60
			and not results_time5.text.begins_with("Tiempo")
		),
		(
			"El tiempo manda en los resultados (%s, %d px)"
			% [
				results_time5.text if results_time5 else "sin tiempo",
				results_time5.get_theme_font_size("font_size") if results_time5 else 0,
			]
		)
	)
	var medal_chip5: PanelContainer = (
		hud.get_node_or_null("Root/ResultsPanel/VBox/ResultsMedalChip") as PanelContainer
		if hud
		else null
	)
	_check(
		medal_chip5 != null and medal_chip5.visible,
		"La medalla aparece en un chip visible"
	)

	# --- Canción de victoria ----------------------------------------------
	var audio: Node = root.get_node("AudioManager")
	_check(
		bool(audio.call("is_victory_playing")), "Al acabar la partida suena la canción de victoria"
	)
	var victory_stream := audio.get("_victory_stream") as AudioStream
	var victory_length := victory_stream.get_length() if victory_stream else 0.0
	_check(
		victory_stream != null and victory_length > 20.0 and victory_length < 24.0,
		"La fanfarria está recortada a ~22 s (%.1f s)" % victory_length
	)
	var victory_player: AudioStreamPlayer = audio.get_node("VictoryPlayer")
	_check(
		victory_player.bus == "Victory",
		"La fanfarria suena en su propio bus, sin depender del volumen de música"
	)
	_check(
		victory_player.volume_db <= -6.0,
		"La fanfarria deja margen en el Master (%.1f dB)" % victory_player.volume_db
	)
	audio.call("play_music", false)
	_check(
		not bool(audio.call("is_victory_playing")) and bool(audio.call("is_music_playing")),
		"Volver al lobby corta la fanfarria y recupera la música"
	)

	# --- Carrera clásica: el circuito se elige en el menú ----------------
	# El circuito vive en el perfil, así que se deja en el primero para que el
	# test no dependa de lo que guardara la partida anterior.
	save.call("set_setting", "classic_level", 0)
	session.set("classic_level", 0)
	var menu3 := (load(MENU_SCENE) as PackedScene).instantiate() as Control
	root.add_child(menu3)
	current_scene = menu3
	await process_frame
	await process_frame
	var route_list3: VBoxContainer = menu3.get_node("SeasonCard/VBox/RouteList")
	var route_one3 := route_list3.get_node("Route1") as Button
	var route_two3 := route_list3.get_node("Route2") as Button
	var level_count := int(session.call("level_count"))
	_check(
		route_list3.get_child_count() == level_count,
		(
			"El menú ofrece los %d circuitos (%d nodos)"
			% [level_count, route_list3.get_child_count()]
		)
	)
	_check(
		(
			(route_two3.get_node("Row/Name") as Label).text
			== String(session.call("level_name", 1))
			and route_one3.button_pressed
		),
		(
			"La carrera clásica empieza en %s y el nodo elegido está marcado"
			% (route_one3.get_node("Row/Name") as Label).text
		)
	)
	route_two3.pressed.emit()
	await process_frame
	_check(
		(
			int(session.get("classic_level")) == 1
			and route_two3.button_pressed
			and not route_one3.button_pressed
		),
		"Elegir circuito marca el nodo y lo recuerda en la sesión"
	)
	_check(
		int(save.call("get_setting", "classic_level", -1)) == 1,
		"El circuito elegido se guarda en el perfil"
	)
	(menu3.get_node("ModeCards/ClassicCard") as Button).pressed.emit()
	await create_timer(1.2).timeout
	_check(
		(
			String(session.get("mode")) == "classic"
			and current_scene != null
			and current_scene.scene_file_path.ends_with("scenes/levels/spin_go_round.tscn")
		),
		(
			"La carrera clásica arranca en el circuito elegido (%s)"
			% (current_scene.scene_file_path if current_scene else "sin escena")
		)
	)

	# Deja el perfil como estaba antes de ejecutar el test.
	save.set("data", original_profile)
	save.call("save_profile")

	print("RESULT: %s" % ("TODO OK" if _failures == 0 else "%d FALLOS" % _failures))
	quit(1 if _failures > 0 else 0)


func _on_results(data: Dictionary) -> void:
	_last_results = data


## Caja en pantalla que ocupa el modelo: sirve para comprobar que la cámara lo
## enseña entero. Se proyectan los vértices reales y no la caja envolvente: las
## esquinas de la caja de un cilindro caen fuera del propio cilindro y daban
## falsos recortes.
func _screen_bounds(model: Node3D, camera: Camera3D) -> Dictionary:
	var bounds := {
		"vertices": 0,
		"outside": 0,
		"top": 9999.0,
		"bottom": -9999.0,
		"left": 9999.0,
		"right": -9999.0,
	}
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		if not instance.visible or instance.mesh == null:
			continue
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			var vertex_array: Variant = arrays[Mesh.ARRAY_VERTEX]
			if vertex_array == null:
				continue
			for vertex in (vertex_array as PackedVector3Array):
				var point: Vector3 = instance.global_transform * vertex
				bounds["vertices"] = int(bounds["vertices"]) + 1
				if not camera.is_position_in_frustum(point):
					bounds["outside"] = int(bounds["outside"]) + 1
				var pixel := camera.unproject_position(point)
				bounds["top"] = minf(float(bounds["top"]), pixel.y)
				bounds["bottom"] = maxf(float(bounds["bottom"]), pixel.y)
				bounds["left"] = minf(float(bounds["left"]), pixel.x)
				bounds["right"] = maxf(float(bounds["right"]), pixel.x)
	return bounds


func _floor_y(space: PhysicsDirectSpaceState3D, from: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, 1)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return -999.0
	var point: Vector3 = hit["position"]
	return point.y
