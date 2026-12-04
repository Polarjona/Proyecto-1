extends Node

## Tema único de la interfaz. Reúne la paleta, la tipografía y los estilos que
## antes estaban duplicados en cada escena. `apply()` se llama al entrar en un
## menú o en el HUD y sustituye cualquier tema local para que todas las pantallas
## compartan el mismo lenguaje visual.
##
## Criterio: el juego es una carrera de obstáculos para niños, así que el chrome
## es uva profundo y las acciones son caramelos saturados: chicle para jugar,
## turquesa para el torneo, sol para las monedas y la ruta, coral para lo
## destructivo. Toda la tipografía es Lilita One: gorda, redonda y legible a 720p.

const DISPLAY: FontFile = preload("res://ui/fonts/LilitaOne-Regular.ttf")

# Paleta de caramelo. El uva sustituye al navy anterior en todo el chrome.
const INK := Color("#2A1046")

const CREAM := Color("#FFF7E6")

const PLUM := Color("#4A1E7A")

const PLUM_DARK := Color("#33105A")

const ROYAL := Color("#5B2A91")

## Superficie del chrome: un paso por encima del panel.
const SURFACE := Color("#5A268F")

const SURFACE_HOVER := Color("#6B31A6")

const BLUE := Color("#3D7CFF")

const YELLOW := Color("#FFC83D")

const YELLOW_HOVER := Color("#FFDA7A")

const PINK := Color("#FF4D9D")

const PINK_HOVER := Color("#FF7FBB")

const CYAN := Color("#2FD9F0")

const CYAN_HOVER := Color("#8DF3FF")

const MINT := Color("#5BE3A6")

const CORAL := Color("#FF4D5E")

## Superficie clara: botones callados, filas del roster y teclas del tutorial.
const LILAC := Color("#F2E3FF")

## Fila de ruta seleccionada: frambuesa profunda para que el texto crema siga
## leyéndose sobre el uva.
const RASPBERRY := Color("#8E2A70")

var theme: Theme

var _display_font: FontFile

var _control_font: FontFile


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_display_font = DISPLAY
	_control_font = DISPLAY
	theme = _build()
	get_tree().root.theme = theme


## Aplica el tema a un árbol de UI. También normaliza la tipografía: el texto
## corrido usa Baloo 2, los titulares y botones Lilita One, y los textos
## pequeños suben a un mínimo legible a 720p.
func apply(root: Control) -> void:
	if root == null:
		return
	_apply(root)


func _apply(node: Node) -> void:
	if node is Control:
		var control := node as Control
		control.theme = theme
		if control is Label:
			var size := control.get_theme_font_size("font_size")
			if size < 14:
				control.add_theme_font_size_override("font_size", 14)
			control.add_theme_font_override("font", _display_font)
		elif control is Button:
			# Los estilos locales duplicados tapaban el tema común. Se retiran
			# para que cada botón use su variante semántica y el contraste sea
			# el mismo en todas las pantallas.
			for style in ["normal", "hover", "pressed", "focus", "disabled"]:
				control.remove_theme_stylebox_override(style)
			for color in [
				"font_color",
				"font_hover_color",
				"font_pressed_color",
				"font_focus_color",
				"font_disabled_color",
				"font_outline_color"
			]:
				control.remove_theme_color_override(color)
			control.remove_theme_constant_override("outline_size")
			var size := control.get_theme_font_size("font_size")
			var minimum := 14 if control.theme_type_variation == &"NavButton" else 15
			if size < minimum:
				control.add_theme_font_size_override("font_size", minimum)
			control.add_theme_font_override("font", _control_font)
		elif control is ProgressBar:
			control.remove_theme_stylebox_override("background")
			control.remove_theme_stylebox_override("fill")
		elif control is HSlider:
			control.remove_theme_stylebox_override("slider")
			control.remove_theme_stylebox_override("grabber_area")
			control.remove_theme_stylebox_override("grabber_area_highlight")
		elif control is RichTextLabel:
			control.add_theme_font_override("normal_font", _display_font)
			control.add_theme_font_override("bold_font", _display_font)
	for child in node.get_children():
		_apply(child)


func _build() -> Theme:
	var result := Theme.new()
	result.default_font = _display_font
	result.default_font_size = 17
	result.set_font("font", "Label", _display_font)
	result.set_font("font", "Button", _display_font)
	result.set_color("font_color", "Label", CREAM)
	result.set_constant("outline_size", "Label", 0)
	result.set_color("font_outline_color", "Label", Color(INK, 0.9))
	result.set_stylebox("panel", "PanelContainer", _chrome())
	result.set_stylebox("panel", "Panel", _chrome())
	# Barras compactas (monedas, ficha del jugador): menos aire que un panel.
	result.set_type_variation("ChromeBar", "PanelContainer")
	result.set_stylebox("panel", "ChromeBar", _box(PLUM, 1, Color(CREAM, 0.18), 14, 16, 10))
	# Insignia de monedas: una chapa de sol con tinta uva. Es el propio botón,
	# sin panel de fondo ni capa transparente encima.
	result.set_type_variation("CoinButton", "Button")
	result.set_stylebox("normal", "CoinButton", _box(YELLOW, 2, CREAM, 14, 15, 8))
	result.set_stylebox(
		"hover", "CoinButton", _box(YELLOW_HOVER, 2, CREAM, 14, 15, 8)
	)
	result.set_stylebox(
		"pressed", "CoinButton", _box(YELLOW.darkened(0.12), 2, CREAM, 14, 15, 12)
	)
	result.set_stylebox("focus", "CoinButton", _focus(14, CREAM))
	result.set_color("font_color", "CoinButton", INK)
	result.set_color("font_hover_color", "CoinButton", INK)
	result.set_color("font_pressed_color", "CoinButton", INK)
	result.set_color("font_focus_color", "CoinButton", INK)
	result.set_font_size("font_size", "CoinButton", 16)
	# Teclas del tutorial: una pastilla pequeña, no un botón que parezca pulsable.
	result.set_type_variation("KeyCap", "PanelContainer")
	result.set_stylebox(
		"panel", "KeyCap", _box(Color(CREAM, 0.1), 1, Color(CREAM, 0.24), 8, 10, 5)
	)
	# Chips del HUD en carrera: pegatinas de crema con borde de tinta, para que
	# se lean sobre cualquier circuito sin competir con la pista.
	result.set_type_variation("HudChip", "PanelContainer")
	result.set_stylebox("panel", "HudChip", _box(CREAM, 3, INK, 16, 12, 4, true, 3))
	# Medallón del contador de checkpoints.
	result.set_type_variation("HudBadge", "PanelContainer")
	result.set_stylebox("panel", "HudBadge", _box(CYAN, 2, INK, 13, 0, 0))
	# Puesto de torneo: una chapa de chicle bajo el marcador.
	result.set_type_variation("HudRankPill", "PanelContainer")
	result.set_stylebox("panel", "HudRankPill", _box(PINK, 3, CREAM, 14, 12, 4, true, 3))

	# Botón base: superficie clara de caramelo con tinta uva. Es la fila del
	# roster y las pastillas de Ajustes; nunca compite con la acción principal.
	result.set_stylebox("normal", "Button", _box(LILAC, 2, Color(PLUM, 0.3), 14, 20, 10))
	result.set_stylebox(
		"hover", "Button", _box(LILAC.lightened(0.5), 2, Color(PLUM, 0.55), 14, 20, 10)
	)
	result.set_stylebox("pressed", "Button", _box("#FFD9EC", 2, PINK, 14, 20, 14))
	result.set_stylebox("focus", "Button", _focus(14))
	result.set_stylebox(
		"disabled", "Button", _box(Color(PLUM_DARK, 0.9), 2, Color(CREAM, 0.12), 14, 20, 10)
	)
	result.set_color("font_color", "Button", INK)
	result.set_color("font_hover_color", "Button", INK)
	result.set_color("font_pressed_color", "Button", INK)
	result.set_color("font_focus_color", "Button", INK)
	result.set_color("font_disabled_color", "Button", Color(CREAM, 0.4))
	# Los tooltips son parte del chrome: nada de la caja gris del tema base.
	result.set_stylebox(
		"panel", "TooltipPanel", _box(INK, 2, Color(CREAM, 0.22), 10, 12, 7)
	)
	result.set_color("font_color", "TooltipLabel", CREAM)
	result.set_font("font", "TooltipLabel", _display_font)
	result.set_font_size("font_size", "TooltipLabel", 14)
	result.set_font_size("font_size", "Button", 16)

	# Variantes semánticas. Solo la primaria lleva pegatina con sombra.
	_sticker_button(result, "PrimaryButton", PINK, PINK_HOVER, INK, 20, 18)
	_variation(result, "InfoButton", CYAN, CYAN_HOVER, INK, 17)
	result.set_stylebox("normal", "InfoButton", _box(CYAN, 2, Color(CREAM, 0.55), 12, 20, 10))
	result.set_stylebox("hover", "InfoButton", _box(CYAN_HOVER, 2, Color(CREAM, 0.8), 12, 20, 10))
	result.set_stylebox("pressed", "InfoButton", _box(CYAN, 2, CREAM, 12, 20, 14))
	_quiet_button(
		result, "GhostButton", Color(0, 0, 0, 0), Color(CREAM, 0.1), Color(CREAM, 0.16),
		CREAM, 16, 12
	)
	result.set_stylebox(
		"normal", "GhostButton", _box(Color(0, 0, 0, 0), 1, Color(CREAM, 0.28), 12, 20, 10)
	)
	result.set_stylebox(
		"hover", "GhostButton", _box(Color(CREAM, 0.1), 1, Color(CREAM, 0.4), 12, 20, 10)
	)
	result.set_stylebox(
		"pressed", "GhostButton", _box(Color(CREAM, 0.16), 1, Color(CREAM, 0.5), 12, 20, 14)
	)
	_quiet_button(
		result, "DangerButton", Color(0, 0, 0, 0), Color(CORAL, 0.12), Color(CORAL, 0.2),
		CORAL, 15, 12
	)
	result.set_stylebox(
		"normal", "DangerButton", _box(Color(0, 0, 0, 0), 1, Color(CORAL, 0.55), 12, 16, 9)
	)
	result.set_stylebox(
		"hover", "DangerButton", _box(Color(CORAL, 0.12), 1, Color(CORAL, 0.85), 12, 16, 9)
	)
	result.set_stylebox(
		"pressed", "DangerButton", _box(Color(CORAL, 0.2), 1, CORAL, 12, 16, 13)
	)

	# Navegación: enlaces de texto. El chrome no compite con el personaje.
	result.set_type_variation("NavButton", "Button")
	result.set_stylebox(
		"normal", "NavButton", _box(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 10, 12, 8)
	)
	result.set_stylebox(
		"hover", "NavButton", _box(Color(CREAM, 0.1), 0, Color(0, 0, 0, 0), 10, 12, 8)
	)
	result.set_stylebox(
		"pressed", "NavButton", _box(Color(CREAM, 0.16), 0, Color(0, 0, 0, 0), 10, 12, 8)
	)
	result.set_stylebox("focus", "NavButton", _focus(10))
	result.set_color("font_color", "NavButton", Color(CREAM, 0.82))
	result.set_color("font_hover_color", "NavButton", CREAM)
	result.set_color("font_focus_color", "NavButton", CREAM)
	result.set_color("font_pressed_color", "NavButton", CREAM)
	result.set_font_size("font_size", "NavButton", 14)

	# Nodos de la ruta de temporada: superficie callada sobre el uva. El
	# seleccionado se enciende en frambuesa y el lobby le añade un subrayado sol.
	result.set_type_variation("RouteButton", "Button")
	result.set_stylebox(
		"normal", "RouteButton", _box(Color(CREAM, 0.08), 1, Color(CREAM, 0.16), 10, 10, 8)
	)
	result.set_stylebox(
		"hover",
		"RouteButton",
		_box(Color(CREAM, 0.16), 1, Color(CREAM, 0.3), 10, 10, 8)
	)
	result.set_stylebox(
		"pressed", "RouteButton", _box(RASPBERRY, 2, YELLOW, 10, 10, 7)
	)
	result.set_stylebox("focus", "RouteButton", _focus(10))
	result.set_color("font_color", "RouteButton", CREAM)
	result.set_color("font_hover_color", "RouteButton", CREAM)
	result.set_color("font_focus_color", "RouteButton", CREAM)
	result.set_color("font_pressed_color", "RouteButton", CREAM)
	result.set_font_size("font_size", "RouteButton", 15)

	# Tarjetas de modo: dos caramelos, chicle y turquesa.
	_sticker_button(result, "ActionCard", PINK, PINK_HOVER, INK, 20, 20)
	result.set_stylebox("normal", "ActionCard", _box(PINK, 4, CREAM, 20, 24, 16, true, 4))
	result.set_stylebox("hover", "ActionCard", _box(PINK_HOVER, 4, CREAM, 20, 24, 16, true, 6))
	result.set_stylebox(
		"pressed", "ActionCard", _box(Color("#D9357C"), 4, CREAM, 20, 24, 22, true, 1)
	)
	_sticker_button(result, "InfoCard", CYAN, CYAN_HOVER, INK, 20, 20)
	result.set_stylebox("normal", "InfoCard", _box(CYAN, 4, CREAM, 20, 24, 16, true, 4))
	result.set_stylebox("hover", "InfoCard", _box(CYAN_HOVER, 4, CREAM, 20, 24, 16, true, 6))
	result.set_stylebox(
		"pressed", "InfoCard", _box(Color("#17A8BE"), 4, CREAM, 20, 24, 22, true, 1)
	)

	_variation(result, "PillButton", YELLOW, YELLOW_HOVER, INK, 15)

	# Controles.
	result.set_stylebox("background", "ProgressBar", _box(Color(INK, 0.65), 1, Color(CREAM, 0.2), 6, 0, 0))
	result.set_stylebox("fill", "ProgressBar", _box(CYAN, 0, Color(0, 0, 0, 0), 6, 0, 0))
	result.set_color("font_color", "ProgressBar", CREAM)
	result.set_font_size("font_size", "ProgressBar", 14)
	# El margen vertical da altura al rail: sin él el StyleBox mide 0 px y solo
	# se ve el punto del grabber.
	result.set_stylebox("slider", "HSlider", _box(Color(INK, 0.55), 1, Color(CREAM, 0.2), 6, 0, 6))
	result.set_stylebox(
		"grabber_area", "HSlider", _box(CYAN, 0, Color(0, 0, 0, 0), 6, 0, 6)
	)
	result.set_stylebox(
		"grabber_area_highlight", "HSlider", _box(CYAN_HOVER, 0, Color(0, 0, 0, 0), 6, 0, 6)
	)

	# El margen del estilo es lo que da ancho a la barra: sin él, el ScrollContainer
	# la coloca a 0 px y el contenido parece cortado sin aviso.
	result.set_stylebox(
		"scroll", "VScrollBar", _box(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 8, 4, 4)
	)
	result.set_stylebox(
		"grabber", "VScrollBar", _box(Color(CREAM, 0.4), 0, Color(0, 0, 0, 0), 8, 4, 4)
	)
	result.set_stylebox(
		"grabber_highlight",
		"VScrollBar",
		_box(Color(CREAM, 0.65), 0, Color(0, 0, 0, 0), 8, 4, 4)
	)
	result.set_stylebox(
		"grabber_pressed", "VScrollBar", _box(YELLOW, 0, Color(0, 0, 0, 0), 8, 4, 4)
	)

	var sep := StyleBoxLine.new()
	sep.color = Color(CREAM, 0.16)
	sep.thickness = 1
	result.set_stylebox("separator", "HSeparator", sep)

	# Escala tipográfica reutilizable.
	result.set_font_size("font_size", "Label", 17)
	result.set_constant("line_spacing", "Label", 4)
	return result


func _variation(
	result: Theme, name: String, normal: Color, hover: Color, ink: Color, font_size: int
) -> void:
	result.set_type_variation(name, "Button")
	result.set_stylebox("normal", name, _box(normal, 1, Color(CREAM, 0.4), 12, 20, 10))
	result.set_stylebox("hover", name, _box(hover, 1, Color(CREAM, 0.6), 12, 20, 10))
	result.set_stylebox("pressed", name, _box(normal, 1, Color(CREAM, 0.6), 12, 20, 14))
	result.set_stylebox("focus", name, _focus(12))
	result.set_color("font_color", name, ink)
	result.set_color("font_hover_color", name, ink)
	result.set_color("font_focus_color", name, ink)
	result.set_color("font_pressed_color", name, ink)
	result.set_font_size("font_size", name, font_size)


func _quiet_button(
	result: Theme,
	name: String,
	normal: Color,
	hover: Color,
	pressed: Color,
	ink: Color,
	font_size: int,
	radius: int
) -> void:
	if name != "Button":
		result.set_type_variation(name, "Button")
	result.set_stylebox("normal", name, _box(normal, 1, Color(CREAM, 0.18), radius, 20, 11))
	result.set_stylebox("hover", name, _box(hover, 1, Color(CREAM, 0.32), radius, 20, 11))
	result.set_stylebox("pressed", name, _box(pressed, 1, Color(CREAM, 0.42), radius, 20, 15))
	result.set_stylebox("focus", name, _focus(radius))
	result.set_color("font_color", name, ink)
	result.set_color("font_hover_color", name, ink)
	result.set_color("font_focus_color", name, ink)
	result.set_color("font_pressed_color", name, ink)
	result.set_font_size("font_size", name, font_size)


func _sticker_button(
	result: Theme, name: String, normal: Color, hover: Color, ink: Color, font_size: int, radius: int
) -> void:
	result.set_type_variation(name, "Button")
	result.set_stylebox("normal", name, _box(normal, 4, CREAM, radius, 22, 12, true, 4))
	result.set_stylebox("hover", name, _box(hover, 4, CREAM, radius, 22, 12, true, 5))
	result.set_stylebox("pressed", name, _box(normal, 4, CREAM, radius, 22, 18, true, 1))
	result.set_stylebox("focus", name, _focus(radius))
	result.set_color("font_color", name, ink)
	result.set_color("font_hover_color", name, ink)
	result.set_color("font_focus_color", name, ink)
	result.set_color("font_pressed_color", name, ink)
	result.set_font_size("font_size", name, font_size)


func _chrome() -> StyleBoxFlat:
	return _box(PLUM, 2, Color(CREAM, 0.22), 22, 24, 24, true, 5)


func _box(
	bg: Color,
	border: int,
	border_color: Color,
	radius: int,
	margin_h: float,
	margin_v: float,
	shadow: bool = false,
	shadow_offset: int = 0
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_width_left = border
	box.border_width_top = border
	box.border_width_right = border
	box.border_width_bottom = border
	box.border_color = border_color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = maxi(radius - 2, 4)
	box.corner_radius_bottom_right = radius + 2
	box.corner_radius_bottom_left = maxi(radius - 2, 4)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	if shadow:
		box.shadow_color = Color(0.16, 0.05, 0.28, 0.32)
		box.shadow_size = 6
		box.shadow_offset = Vector2(0, shadow_offset)
	return box


func _focus(radius: int = 12, color: Color = YELLOW) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 2
	box.border_color = color
	box.corner_radius_top_left = radius + 2
	box.corner_radius_top_right = radius + 2
	box.corner_radius_bottom_right = radius + 2
	box.corner_radius_bottom_left = radius + 2
	box.expand_margin_left = 2
	box.expand_margin_top = 2
	box.expand_margin_right = 2
	box.expand_margin_bottom = 2
	return box
