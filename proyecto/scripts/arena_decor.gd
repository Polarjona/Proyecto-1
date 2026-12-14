extends Node3D

## Set-dressing del circuito construido en runtime: mar de nubes bajo el mapa,
## islas flotantes, arcos de neón, torres de luz, bordes luminosos en cada
## plataforma, montañas lejanas, anillos de estadio y chispas ambientales.
## Todo es decorativo: no añade colisión ni altera el recorrido.

const TOY_SHADER: Shader = preload("res://shaders/toy.gdshader")

const SEA_SHADER: Shader = preload("res://shaders/void_sea.gdshader")

## Top surface of every walkable slab in `pivot_push.tscn` (center + size).
const SECTIONS := [
	{
		"name": "Start",
		"center": Vector3(0.0, 0.0, 2.0),
		"size": Vector2(14.0, 12.0),
		"color": Color(1.0, 0.8, 0.2)
	},
	{
		"name": "SweeperHall",
		"center": Vector3(0.0, 0.0, -15.5),
		"size": Vector2(9.0, 18.0),
		"color": Color(1.0, 0.8, 0.2)
	},
	{
		"name": "ConveyorHall",
		"center": Vector3(0.0, 0.0, -34.75),
		"size": Vector2(12.0, 14.5),
		"color": Color(1.0, 0.84, 0.3)
	},
	{
		"name": "SeeSawLanding",
		"center": Vector3(0.0, 0.0, -62.5),
		"size": Vector2(10.0, 5.0),
		"color": Color(1.0, 0.8, 0.2)
	},
	{
		"name": "PendulumBridge",
		"center": Vector3(0.0, 0.0, -78.0),
		"size": Vector2(5.0, 22.0),
		"color": Color(1.0, 0.84, 0.26)
	},
	{
		"name": "LandingA",
		"center": Vector3(0.0, 0.6, -112.5),
		"size": Vector2(10.0, 7.0),
		"color": Color(1.0, 0.8, 0.2)
	},
	{
		"name": "WindBridge",
		"center": Vector3(0.0, 0.6, -131.5),
		"size": Vector2(4.0, 17.0),
		"color": Color(1.0, 0.76, 0.24)
	},
	{
		"name": "CannonLanding",
		"center": Vector3(0.0, 1.0, -154.0),
		"size": Vector2(12.0, 14.0),
		"color": Color(1.0, 0.82, 0.24)
	},
	{
		"name": "FinalRun",
		"center": Vector3(0.0, 1.0, -189.0),
		"size": Vector2(9.0, 14.0),
		"color": Color(1.0, 0.78, 0.18)
	},
	{
		"name": "Finish",
		"center": Vector3(0.0, 4.0, -206.0),
		"size": Vector2(14.0, 16.0),
		"color": Color(1.0, 0.86, 0.28)
	},
	# Acto 3 de Pivot Push: la forja.
	{
		"name": "ForgeDeck",
		"center": Vector3(0.0, 2.0, -232.0),
		"size": Vector2(11.5, 24.0),
		"color": Color(1.0, 0.62, 0.75)
	},
	{
		"name": "ChimneyBridge",
		"center": Vector3(0.0, 4.8, -260.0),
		"size": Vector2(4.6, 20.0),
		"color": Color(1.0, 0.82, 0.28)
	},
	{
		"name": "ChimneyLanding",
		"center": Vector3(0.0, 4.8, -275.0),
		"size": Vector2(9.0, 10.0),
		"color": Color(1.0, 0.6, 0.8)
	},
	{
		"name": "ForgeSummit",
		"center": Vector3(0.0, 9.2, -305.0),
		"size": Vector2(13.0, 14.0),
		"color": Color(1.0, 0.86, 0.3)
	},
	{
		"name": "ForgeFinal",
		"center": Vector3(0.0, 3.6, -342.0),
		"size": Vector2(13.0, 24.0),
		"color": Color(1.0, 0.62, 0.75)
	},
	{
		"name": "ForgePlaza",
		"center": Vector3(0.0, 3.6, -363.0),
		"size": Vector2(16.0, 18.0),
		"color": Color(1.0, 0.86, 0.3)
	},
]

const ISLAND_COLORS := [
	Color(0.98, 0.42, 0.7),
	Color(1.0, 0.78, 0.2),
	Color(0.32, 0.62, 1.0),
	Color(1.0, 0.55, 0.34),
	Color(0.62, 0.48, 1.0),
]

const ROCK_COLOR := Color(0.2, 0.26, 0.55)

const DISTANT_COLOR := Color(0.52, 0.64, 0.92)

## Los mapas nuevos pueden sobrescribir estos datos desde su escena para
## reutilizar todo el set-dressing con su propia paleta. Si se dejan vacios,
## arena_decor usa la tabla SECTIONS y los colores por defecto (pivot_push.tscn).
@export var section_centers: PackedVector3Array = PackedVector3Array()

@export var section_sizes: PackedVector2Array = PackedVector2Array()

@export var section_colors: PackedColorArray = PackedColorArray()

@export var sea_deep: Color = Color(0.1, 0.22, 0.52)

@export var sea_mid: Color = Color(0.3, 0.5, 0.86)

@export var sea_foam: Color = Color(0.78, 0.88, 1.0)

@export var island_palette: PackedColorArray = PackedColorArray()

@export var rock_color: Color = ROCK_COLOR

@export var distant_color: Color = DISTANT_COLOR

## Los adornos con posiciones fijas (arcos, marcos de péndulo y torres) son
## del circuito original; los mapas nuevos construyen los suyos y apagan
## estos para que no aparezcan flotando en el vacio.
@export var build_arches: bool = true

@export var build_pendulum_frames: bool = true

@export var build_light_towers: bool = true

## Secciones (por nombre) sin el panel de luz amarillo de debajo.
@export var skip_under_glow: PackedStringArray = PackedStringArray()

var _rng := RandomNumberGenerator.new()

var _toy_cache: Dictionary = {}

## Adornos que respiran: globos, anillos de neón y rocas flotantes.
var _floaters: Array = []

var _time: float = 0.0


func _ready() -> void:
	_rng.seed = 20261023
	_build_cloud_sea()
	_build_platform_edges()
	_build_islands()
	_build_distant_mountains()
	_build_backdrop()
	if build_arches:
		_build_arches()
	if build_pendulum_frames:
		_build_pendulum_frames()
	else:
		# Los mapas nuevos no traen las vigas fijas del circuito original: se
		# cuelga cada martillo de una estructura construida aquí.
		_build_pendulum_supports.call_deferred()
	if build_light_towers:
		_build_light_towers()
	_build_ramp_trims()
	_build_ambient_sparks()


# ---------------------------------------------------------------- materials
func _toy_material(color: Color, rim: float = 0.9, emission: float = 0.08) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f" % [color.to_html(), rim, emission]
	if _toy_cache.has(key):
		return _toy_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = TOY_SHADER
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("rim_color", color.lightened(0.4))
	mat.set_shader_parameter("rim_strength", rim)
	mat.set_shader_parameter("emission_strength", emission)
	_toy_cache[key] = mat
	return mat


func _glow_material(color: Color, energy: float = 1.2) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _flat_material(color: Color, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 0.95
	mat.emission_enabled = emission_energy > 0.0
	mat.emission = color
	mat.emission_energy_multiplier = emission_energy
	return mat


# ------------------------------------------------------------------ helpers
func _box(
	size: Vector3,
	position: Vector3,
	material: Material,
	node_name: String,
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation_degrees = rot
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _cylinder(
	top_radius: float,
	bottom_radius: float,
	height: float,
	position: Vector3,
	material: Material,
	node_name: String,
	segments: int = 12,
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 2
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation_degrees = rot
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _sphere(
	radius: float,
	height: float,
	position: Vector3,
	material: Material,
	node_name: String,
	scale: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 10
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.scale = scale
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _torus(
	inner_radius: float,
	outer_radius: float,
	position: Vector3,
	material: Material,
	node_name: String,
	rot: Vector3 = Vector3.ZERO,
	rings: int = 24
) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_radius
	mesh.outer_radius = outer_radius
	mesh.rings = rings
	mesh.ring_segments = 10
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.rotation_degrees = rot
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _omni_light(
	position: Vector3, color: Color, energy: float, light_range: float, node_name: String
) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = position
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	add_child(light)
	return light


# ------------------------------------------------------------------- pieces
func _build_cloud_sea() -> void:
	var material := ShaderMaterial.new()
	material.shader = SEA_SHADER
	material.set_shader_parameter("deep_color", sea_deep)
	material.set_shader_parameter("mid_color", sea_mid)
	material.set_shader_parameter("foam_color", sea_foam)
	material.set_shader_parameter("wave_height", 1.3)
	material.set_shader_parameter("wave_scale", 0.065)
	material.set_shader_parameter("flow_speed", 0.4)

	var plane := PlaneMesh.new()
	plane.size = Vector2(620.0, 780.0)
	plane.subdivide_width = 72
	plane.subdivide_depth = 90
	plane.material = material

	var sea := MeshInstance3D.new()
	sea.name = "CloudSea"
	sea.mesh = plane
	sea.position = Vector3(0.0, -16.0, -100.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)


func _build_platform_edges() -> void:
	var support_material := _toy_material(rock_color, 0.6, 0.02)

	var sections: Array = SECTIONS
	if not section_centers.is_empty() and section_centers.size() == section_sizes.size():
		sections = []
		for i in section_centers.size():
			var color := Color(1.0, 0.8, 0.2)
			if i < section_colors.size():
				color = section_colors[i]
			(
				sections
				. append(
					{
						"name": "Section%d" % i,
						"center": section_centers[i],
						"size": section_sizes[i],
						"color": color,
					}
				)
			)

	for section in sections:
		var section_name: String = section["name"]
		var center: Vector3 = section["center"]
		var size: Vector2 = section["size"]
		var color: Color = section["color"]
		var glow := _glow_material(color, 1.2)
		var top_y: float = center.y

		# Neon trim along both long edges.
		var rail_x: float = size.x * 0.5 - 0.12
		var rail_length: float = size.y - 0.25
		_box(
			Vector3(0.16, 0.1, rail_length),
			Vector3(center.x - rail_x, top_y + 0.05, center.z),
			glow,
			"RailL_%s" % section_name
		)
		_box(
			Vector3(0.16, 0.1, rail_length),
			Vector3(center.x + rail_x, top_y + 0.05, center.z),
			glow,
			"RailR_%s" % section_name
		)

		# Soft glow on the underside, visible while falling.
		if not skip_under_glow.has(section_name):
			_box(
				Vector3(minf(size.x * 0.7, 4.0), 0.08, rail_length * 0.85),
				Vector3(center.x, top_y - 0.58, center.z),
				_glow_material(color, 0.7),
				"UnderGlow_%s" % section_name
			)

		# Hanging supports.
		var pylon_count := 2
		for i in pylon_count:
			var side := -1.0 if i == 0 else 1.0
			var px: float = center.x + side * minf(size.x * 0.32, 2.6)
			var pz: float = center.z + (1.0 if i == 0 else -1.0) * size.y * 0.32
			var pylon_height := 11.0
			_cylinder(
				0.16,
				0.38,
				pylon_height,
				Vector3(px, top_y - pylon_height * 0.5 - 0.45, pz),
				support_material,
				"Pylon_%s_%d" % [section_name, i],
				8
			)
			_torus(
				0.42,
				0.58,
				Vector3(px, top_y - 0.62, pz),
				_glow_material(color, 0.9),
				"PylonRing_%s_%d" % [section_name, i],
				Vector3.ZERO,
				16
			)


func _build_islands() -> void:
	for i in 16:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var x := side * _rng.randf_range(24.0, 44.0)
		var z := _rng.randf_range(-235.0, 18.0)
		var top_y := _rng.randf_range(-9.0, -2.0)
		var radius := _rng.randf_range(3.0, 6.5)
		var rock_height := _rng.randf_range(2.5, 4.5)
		var palette: Array = ISLAND_COLORS
		if not island_palette.is_empty():
			palette = []
			for entry in island_palette:
				palette.append(entry)
		var color: Color = palette[_rng.randi() % palette.size()]

		_cylinder(
			radius * 0.92,
			radius * 0.42,
			rock_height,
			Vector3(x, top_y - rock_height * 0.5, z),
			_toy_material(ROCK_COLOR, 0.55, 0.02),
			"IslandRock_%d" % i,
			9
		)
		_sphere(
			radius,
			radius * 0.5,
			Vector3(x, top_y + 0.05, z),
			_toy_material(color, 0.7, 0.09),
			"IslandTop_%d" % i,
			Vector3(1.0, 1.0, 1.0)
		)

		# Crystal garden: small glowing cones.
		for c in _rng.randi_range(1, 3):
			var cx := x + _rng.randf_range(-radius * 0.45, radius * 0.45)
			var cz := z + _rng.randf_range(-radius * 0.45, radius * 0.45)
			var crystal_height := _rng.randf_range(1.0, 2.4)
			_cylinder(
				0.0,
				_rng.randf_range(0.18, 0.32),
				crystal_height,
				Vector3(cx, top_y + crystal_height * 0.5, cz),
				_glow_material(color.lightened(0.25), 1.0),
				"Crystal_%d_%d" % [i, c],
				6,
				Vector3(_rng.randf_range(-16.0, 16.0), 0.0, _rng.randf_range(-16.0, 16.0))
			)

		if radius > 4.4:
			var tx := x + _rng.randf_range(-radius * 0.4, radius * 0.4)
			var tz := z + _rng.randf_range(-radius * 0.4, radius * 0.4)
			_cylinder(
				0.16,
				0.24,
				1.4,
				Vector3(tx, top_y + 0.7, tz),
				_toy_material(Color(0.42, 0.3, 0.26), 0.4),
				"Trunk_%d" % i,
				6
			)
			_cylinder(
				0.0,
				1.15,
				2.4,
				Vector3(tx, top_y + 2.4, tz),
				_toy_material(Color(0.42, 0.88, 0.52), 0.6, 0.05),
				"Tree_%d" % i,
				8
			)


func _build_distant_mountains() -> void:
	for i in 12:
		var angle := TAU * float(i) / 12.0 + _rng.randf_range(-0.12, 0.12)
		var distance := _rng.randf_range(210.0, 300.0)
		var x := cos(angle) * distance
		var z := -100.0 + sin(angle) * distance
		var height := _rng.randf_range(40.0, 84.0)
		var bottom := _rng.randf_range(22.0, 48.0)
		var shade := distant_color.lerp(Color(1.0, 0.95, 0.98), _rng.randf_range(0.0, 0.22))
		_cylinder(
			0.0,
			bottom,
			height,
			Vector3(x, -38.0 + height * 0.5, z),
			_flat_material(shade.darkened(0.04), 0.0),
			"Mountain_%d" % i,
			7,
			Vector3(0.0, _rng.randf_range(0.0, 360.0), 0.0)
		)


## Fondo 3D lejano: globos aerostáticos, anillos de neón en el cielo, islas
## grandes de segunda fila y rocas flotantes. Todo se mece despacio en
## `_process`, así que el horizonte nunca se queda quieto.
func _build_backdrop() -> void:
	var palette: Array = ISLAND_COLORS
	if not island_palette.is_empty():
		palette = []
		for entry in island_palette:
			palette.append(entry)
	_build_balloons(palette)
	_build_sky_rings(palette)
	_build_far_islands(palette)
	_build_floaters(palette)


func _register_floater(node: Node3D, amplitude: float, speed: float) -> void:
	(
		_floaters
		. append(
			{
				"node": node,
				"base": node.position,
				"phase": _rng.randf_range(0.0, TAU),
				"amplitude": amplitude,
				"speed": speed,
			}
		)
	)


func _process(delta: float) -> void:
	if _floaters.is_empty():
		return
	_time += delta
	for entry in _floaters:
		var node: Node3D = entry["node"]
		if not is_instance_valid(node):
			continue
		var base: Vector3 = entry["base"]
		var phase: float = entry["phase"]
		var amplitude: float = entry["amplitude"]
		var speed: float = entry["speed"]
		node.position = base + Vector3(0.0, sin(_time * speed + phase) * amplitude, 0.0)
		node.rotation.y = sin(_time * speed * 0.4 + phase) * 0.25


func _build_balloons(palette: Array) -> void:
	var basket_material := _toy_material(Color(0.55, 0.36, 0.22), 0.4, 0.02)
	var rope_material := _toy_material(Color(0.95, 0.92, 0.8), 0.3, 0.02)
	for i in 12:
		var angle := TAU * float(i) / 12.0 + 0.37
		var distance := _rng.randf_range(52.0, 108.0)
		var root := Node3D.new()
		root.name = "Balloon%d" % i
		root.position = Vector3(
			cos(angle) * distance,
			_rng.randf_range(9.0, 36.0),
			-120.0 + sin(angle) * distance * 1.45
		)
		add_child(root)
		var color: Color = palette[i % palette.size()]

		var envelope_mesh := SphereMesh.new()
		envelope_mesh.radius = 2.4
		envelope_mesh.height = 5.4
		envelope_mesh.radial_segments = 16
		envelope_mesh.rings = 10
		var envelope := MeshInstance3D.new()
		envelope.name = "Envelope"
		envelope.mesh = envelope_mesh
		envelope.material_override = _toy_material(color, 0.8, 0.12)
		envelope.scale = Vector3(1.0, 1.15, 1.0)
		envelope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(envelope)

		var band_mesh := TorusMesh.new()
		band_mesh.inner_radius = 2.05
		band_mesh.outer_radius = 2.3
		band_mesh.rings = 20
		band_mesh.ring_segments = 6
		var band := MeshInstance3D.new()
		band.name = "Band"
		band.mesh = band_mesh
		band.material_override = _glow_material(color.lightened(0.35), 1.1)
		band.position.y = -1.5
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(band)

		var basket_mesh := BoxMesh.new()
		basket_mesh.size = Vector3(1.15, 0.85, 1.15)
		var basket := MeshInstance3D.new()
		basket.name = "Basket"
		basket.mesh = basket_mesh
		basket.material_override = basket_material
		basket.position.y = -3.9
		basket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(basket)

		for rope_index in 2:
			var rope_mesh := BoxMesh.new()
			rope_mesh.size = Vector3(0.06, 1.9, 0.06)
			var rope := MeshInstance3D.new()
			rope.name = "Rope%d" % rope_index
			rope.mesh = rope_mesh
			rope.material_override = rope_material
			rope.position = Vector3(-0.5 if rope_index == 0 else 0.5, -2.5, 0.0)
			rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(rope)
		_register_floater(root, 1.1, _rng.randf_range(0.18, 0.32))


func _build_sky_rings(palette: Array) -> void:
	for i in 8:
		var angle := TAU * float(i) / 8.0 + 0.2
		var distance := _rng.randf_range(120.0, 190.0)
		var ring := Node3D.new()
		ring.name = "SkyRing%d" % i
		ring.position = Vector3(
			cos(angle) * distance, _rng.randf_range(16.0, 52.0), -140.0 + sin(angle) * distance
		)
		ring.rotation_degrees = Vector3(
			_rng.randf_range(-30.0, 30.0),
			_rng.randf_range(0.0, 360.0),
			_rng.randf_range(-30.0, 30.0)
		)
		add_child(ring)
		var color: Color = palette[(i + 2) % palette.size()]

		var outer := _rng.randf_range(9.0, 16.0)
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = outer
		ring_mesh.outer_radius = outer + _rng.randf_range(0.5, 1.1)
		ring_mesh.rings = 36
		ring_mesh.ring_segments = 8
		var mesh := MeshInstance3D.new()
		mesh.name = "Ring"
		mesh.mesh = ring_mesh
		mesh.material_override = _glow_material(color, 0.85)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(mesh)
		_register_floater(ring, 1.6, _rng.randf_range(0.12, 0.22))


func _build_far_islands(palette: Array) -> void:
	for i in 14:
		var angle := TAU * float(i) / 14.0 + 0.45
		var distance := _rng.randf_range(80.0, 150.0)
		var x := cos(angle) * distance
		var z := -150.0 + sin(angle) * distance * 1.15
		var top_y := _rng.randf_range(-12.0, 2.0)
		var radius := _rng.randf_range(7.0, 15.0)
		var color: Color = palette[i % palette.size()]

		_cylinder(
			radius * 0.95,
			radius * 0.35,
			radius * 0.9,
			Vector3(x, top_y - radius * 0.45, z),
			_toy_material(ROCK_COLOR, 0.5, 0.02),
			"FarRock_%d" % i,
			8
		)
		_sphere(
			radius,
			radius * 0.42,
			Vector3(x, top_y, z),
			_toy_material(color, 0.7, 0.08),
			"FarTop_%d" % i
		)
		for t in 3:
			var tx := x + _rng.randf_range(-radius * 0.4, radius * 0.4)
			var tz := z + _rng.randf_range(-radius * 0.4, radius * 0.4)
			var trunk_height := _rng.randf_range(1.6, 3.0)
			_cylinder(
				0.2,
				0.32,
				trunk_height,
				Vector3(tx, top_y + trunk_height * 0.5, tz),
				_toy_material(Color(0.42, 0.3, 0.26), 0.4),
				"FarTrunk_%d_%d" % [i, t],
				6
			)
			_cylinder(
				0.0,
				_rng.randf_range(1.2, 2.2),
				_rng.randf_range(2.2, 3.6),
				Vector3(tx, top_y + trunk_height + 1.4, tz),
				_toy_material(Color(0.42, 0.88, 0.52), 0.6, 0.05),
				"FarTree_%d_%d" % [i, t],
				7
			)


func _build_floaters(palette: Array) -> void:
	for i in 16:
		var side := -1.0 if i % 2 == 0 else 1.0
		var root := Node3D.new()
		root.name = "Floater%d" % i
		root.position = Vector3(
			side * _rng.randf_range(13.0, 30.0),
			_rng.randf_range(3.0, 16.0),
			_rng.randf_range(-360.0, 10.0)
		)
		root.rotation_degrees = Vector3(
			_rng.randf_range(0.0, 360.0), _rng.randf_range(0.0, 360.0), _rng.randf_range(0.0, 360.0)
		)
		add_child(root)
		var color: Color = palette[(i + 1) % palette.size()]
		var size := _rng.randf_range(0.7, 1.8)
		var cube_mesh := BoxMesh.new()
		cube_mesh.size = Vector3(size, size, size)
		var cube := MeshInstance3D.new()
		cube.name = "Cube"
		cube.mesh = cube_mesh
		cube.material_override = _toy_material(color, 0.9, 0.14)
		cube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cube)
		_register_floater(root, _rng.randf_range(0.35, 0.9), _rng.randf_range(0.2, 0.45))


func _build_arches() -> void:
	# Every arch stands entirely on a platform: the two that used to float in
	# the gaps before SeeSawLanding and LandingA were moved onto those slabs.
	var arches := [
		{"z": -62.5, "width": 8.5, "height": 6.5, "y": 0.0, "color": Color(1.0, 0.82, 0.2)},
		{"z": -112.5, "width": 9.0, "height": 6.0, "y": 0.6, "color": Color(1.0, 0.7, 0.86)},
		{"z": -148.5, "width": 10.0, "height": 6.0, "y": 1.0, "color": Color(1.0, 0.82, 0.2)},
		{"z": -201.0, "width": 13.0, "height": 7.0, "y": 4.0, "color": Color(1.0, 0.86, 0.3)},
	]
	for i in arches.size():
		var arch: Dictionary = arches[i]
		var z: float = arch["z"]
		var width: float = arch["width"]
		var height: float = arch["height"]
		var base_y: float = arch["y"]
		var color: Color = arch["color"]
		var solid := _toy_material(color.darkened(0.2), 0.9, 0.15)
		var glow := _glow_material(color, 1.4)
		_box(
			Vector3(0.45, height, 0.45),
			Vector3(-width * 0.5, base_y + height * 0.5, z),
			solid,
			"ArchPillarL_%d" % i
		)
		_box(
			Vector3(0.45, height, 0.45),
			Vector3(width * 0.5, base_y + height * 0.5, z),
			solid,
			"ArchPillarR_%d" % i
		)
		_box(
			Vector3(width + 0.45, 0.5, 0.55),
			Vector3(0.0, base_y + height, z),
			solid,
			"ArchBeam_%d" % i
		)
		_box(
			Vector3(width - 0.9, 0.12, 0.14),
			Vector3(0.0, base_y + height - 0.55, z),
			glow,
			"ArchGlow_%d" % i
		)
		_box(
			Vector3(0.12, height - 0.9, 0.14),
			Vector3(-width * 0.5, base_y + height * 0.5 - 0.2, z),
			glow,
			"ArchStripL_%d" % i
		)
		_box(
			Vector3(0.12, height - 0.9, 0.14),
			Vector3(width * 0.5, base_y + height * 0.5 - 0.2, z),
			glow,
			"ArchStripR_%d" % i
		)


## Steel gantries over the pendulum bridge: the hammers hang from these
## beams instead of floating in the air.
func _build_pendulum_frames() -> void:
	var metal := _toy_material(Color(0.18, 0.28, 0.62), 0.55, 0.02)
	var glow := _glow_material(Color(1.0, 0.8, 0.2), 1.2)
	var pendulum_z := [-71.0, -76.5, -82.0, -86.5]
	for i in pendulum_z.size():
		var z: float = pendulum_z[i]
		for side in [-1.0, 1.0]:
			var x: float = side * 4.2
			# Tall pylon: top at beam height, bottom fades into the cloud sea.
			_box(
				Vector3(0.42, 11.5, 0.42),
				Vector3(x, -0.35, z),
				metal,
				"PendulumPost_%d_%s" % [i, "L" if side < 0.0 else "R"]
			)
			_box(
				Vector3(0.7, 0.2, 0.7),
				Vector3(x, 5.25, z),
				glow,
				"PendulumFoot_%d_%s" % [i, "L" if side < 0.0 else "R"]
			)
		_box(Vector3(8.9, 0.42, 0.42), Vector3(0.0, 5.35, z), metal, "PendulumBeam_%d" % i)
		_box(Vector3(7.6, 0.08, 0.14), Vector3(0.0, 5.09, z), glow, "PendulumGlow_%d" % i)
		_box(Vector3(0.7, 0.55, 0.7), Vector3(0.0, 5.2, z), metal, "PendulumMount_%d" % i)
	# Longitudinal rails tie the four gantries together.
	for side in [-1.0, 1.0]:
		_box(
			Vector3(0.34, 0.34, 22.8),
			Vector3(side * 4.2, 5.35, -78.75),
			metal,
			"PendulumRail_%s" % ("L" if side < 0.0 else "R")
		)

	# The final pendulum sits on the raised last straight, so its gantry is
	# taller and reaches down through FinalRun instead of floating above it.
	var final_z := -192.0
	var final_beam_y := 6.35
	for side in [-1.0, 1.0]:
		var x: float = side * 4.2
		_box(
			Vector3(0.42, 13.5, 0.42),
			Vector3(x, 0.35, final_z),
			metal,
			"PendulumPost_4_%s" % ("L" if side < 0.0 else "R")
		)
		_box(
			Vector3(0.7, 0.2, 0.7),
			Vector3(x, final_beam_y, final_z),
			glow,
			"PendulumFoot_4_%s" % ("L" if side < 0.0 else "R")
		)
	_box(Vector3(8.9, 0.42, 0.42), Vector3(0.0, final_beam_y, final_z), metal, "PendulumBeam_4")
	_box(
		Vector3(7.6, 0.08, 0.14), Vector3(0.0, final_beam_y - 0.26, final_z), glow, "PendulumGlow_4"
	)
	_box(
		Vector3(0.7, 0.55, 0.7),
		Vector3(0.0, final_beam_y - 0.15, final_z),
		metal,
		"PendulumMount_4"
	)


func _build_light_towers() -> void:
	var towers := [
		{"x": -21.5, "z": -32.0, "color": Color(0.65, 0.95, 1.0)},
		{"x": 21.5, "z": -32.0, "color": Color(1.0, 0.75, 0.9)},
		{"x": -21.5, "z": -104.0, "color": Color(1.0, 0.9, 0.55)},
		{"x": 21.5, "z": -104.0, "color": Color(0.65, 0.95, 1.0)},
		{"x": -21.5, "z": -176.0, "color": Color(0.85, 0.75, 1.0)},
		{"x": 21.5, "z": -176.0, "color": Color(0.75, 1.0, 0.65)},
	]
	var metal := _toy_material(Color(0.2, 0.28, 0.6), 0.55, 0.02)
	for i in towers.size():
		var tower: Dictionary = towers[i]
		var x: float = tower["x"]
		var z: float = tower["z"]
		var color: Color = tower["color"]
		_cylinder(0.16, 0.42, 12.0, Vector3(x, 6.0, z), metal, "TowerPole_%d" % i, 8)
		_box(
			Vector3(1.4, 0.85, 2.4),
			Vector3(x, 12.3, z),
			_glow_material(color, 1.6),
			"TowerLamp_%d" % i
		)
		_omni_light(Vector3(x * 0.82, 11.4, z), color, 1.5, 20.0, "TowerLight_%d" % i)


## Detalle de todas las rampas del mapa: dos guías luminosas a los lados y dos
## filas de remaches. Cuelgan como hijos de la propia rampa, así siguen su
## inclinación sin repetir transformaciones en cada escena.
func _build_ramp_trims() -> void:
	var root := get_parent()
	if root == null:
		return
	var glow := _glow_material(Color(1.0, 0.86, 0.3), 1.45)
	var metal := _toy_material(Color(0.16, 0.2, 0.45), 0.55, 0.03)
	for ramp in _find_ramps(root):
		var size: Vector3 = BoxSize.of(ramp)
		var half_width: float = size.x * 0.5 - 0.55
		var depth: float = maxf(size.z - 0.8, 1.0)
		for side in [-1.0, 1.0]:
			var trim := MeshInstance3D.new()
			trim.name = "RampTrim%s" % ("L" if side < 0.0 else "R")
			var trim_mesh := BoxMesh.new()
			trim_mesh.size = Vector3(0.16, 0.06, depth)
			trim.mesh = trim_mesh
			trim.material_override = glow
			trim.position = Vector3(side * half_width, 0.29, 0.0)
			trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ramp.add_child(trim)
		for row in 2:
			var row_z := -1.0 if row == 0 else 1.0
			for i in 4:
				var bolt := MeshInstance3D.new()
				var bolt_mesh := BoxMesh.new()
				bolt_mesh.size = Vector3(0.18, 0.05, 0.18)
				bolt.mesh = bolt_mesh
				bolt.material_override = metal
				bolt.position = Vector3(
					lerpf(-half_width + 0.4, half_width - 0.4, float(i) / 3.0),
					0.29,
					row_z * (depth * 0.5 - 0.35)
				)
				bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ramp.add_child(bolt)


## Rampas del mapa: losas inclinadas, distinguidas por el nombre. Vale tanto
## para los mapas antiguos (CSG) como para los horneados a malla: en los dos se
## busca el tamaño de la caja para colgarle los remates.
func _find_ramps(root: Node) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for child in root.get_children():
		if (
			child is Node3D
			and _is_ramp_name(String(child.name))
			and BoxSize.of(child) != Vector3.ZERO
		):
			found.append(child as Node3D)
			continue
		found.append_array(_find_ramps(child))
	return found


func _is_ramp_name(node_name: String) -> bool:
	return node_name.contains("Ramp") or node_name.contains("Climb") or node_name.contains("Drop")


## Vigas de soporte para los péndulos de los mapas que no traen la estructura
## del circuito original: dos postes hasta el suelo, la viga y el cepo del eje.
func _build_pendulum_supports() -> void:
	var metal := _toy_material(Color(0.18, 0.28, 0.62), 0.55, 0.02)
	var glow := _glow_material(Color(1.0, 0.8, 0.2), 1.3)
	for node in get_tree().get_nodes_in_group("pendulums"):
		var pivot := node as Node3D
		if pivot == null:
			continue
		var center := pivot.global_position
		var beam_y := center.y + 0.35
		var ground_y := _ground_below(center)
		var tag := String(pivot.name)
		for side in [-1.0, 1.0]:
			var post_height: float = maxf(beam_y - ground_y, 1.0)
			_box(
				Vector3(0.36, post_height, 0.36),
				Vector3(center.x + side * 4.2, ground_y + post_height * 0.5, center.z),
				metal,
				"PendulumPost_%s_%s" % [tag, "L" if side < 0.0 else "R"]
			)
		_box(
			Vector3(8.9, 0.34, 0.34),
			Vector3(center.x, beam_y, center.z),
			metal,
			"PendulumBeam_%s" % tag
		)
		_box(
			Vector3(7.4, 0.06, 0.12),
			Vector3(center.x, beam_y - 0.22, center.z),
			glow,
			"PendulumGlow_%s" % tag
		)
		_box(
			Vector3(0.72, 0.42, 0.72),
			Vector3(center.x, center.y + 0.05, center.z),
			metal,
			"PendulumMount_%s" % tag
		)


func _ground_below(point: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return point.y - 4.0
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 7.0, point + Vector3.DOWN * 40.0, 1
	)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return point.y - 4.0
	return (hit["position"] as Vector3).y


func _build_ambient_sparks() -> void:
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.045
	spark_mesh.height = 0.09
	spark_mesh.radial_segments = 8
	spark_mesh.rings = 4
	var spark_material := _glow_material(Color(1.0, 0.97, 0.8), 1.5)
	spark_mesh.material = spark_material

	var particles := CPUParticles3D.new()
	particles.name = "AmbientSparks"
	particles.amount = 110
	particles.lifetime = 12.0
	particles.preprocess = 8.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(24.0, 7.0, 118.0)
	particles.position = Vector3(0.0, 3.0, -100.0)
	particles.direction = Vector3(0.0, 1.0, 0.0)
	particles.spread = 180.0
	particles.gravity = Vector3(0.0, 0.12, 0.0)
	particles.initial_velocity_min = 0.15
	particles.initial_velocity_max = 0.7
	particles.scale_amount_min = 0.4
	particles.scale_amount_max = 1.4
	particles.color = Color(1.0, 1.0, 1.0, 0.8)
	particles.mesh = spark_mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)

	var motes := CPUParticles3D.new()
	motes.name = "AmbientMotes"
	motes.amount = 70
	motes.lifetime = 14.0
	motes.preprocess = 8.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(18.0, 10.0, 110.0)
	motes.position = Vector3(0.0, 6.0, -100.0)
	motes.direction = Vector3(0.0, 1.0, 0.0)
	motes.spread = 180.0
	motes.gravity = Vector3(0.05, 0.05, 0.0)
	motes.initial_velocity_min = 0.1
	motes.initial_velocity_max = 0.45
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.8
	motes.color = Color(0.7, 0.9, 1.0, 0.65)
	motes.mesh = spark_mesh
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
