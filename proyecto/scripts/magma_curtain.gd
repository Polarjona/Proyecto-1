@tool

extends Node3D

## Cortina de magma: exclusiva del volcán. Una fila de chorros verticales cruza
## la rampa y erupciona en oleada, de un extremo al otro. No bloquea de forma
## permanente: hay que leer el pulso y cruzar por los huecos.
##
## Se coloca girada con la pendiente de la espiral, así que los chorros nacen
## pegados al suelo y suben perpendiculares al tramo.

@export var jets: int = 7

@export var spacing: float = 1.15

@export var height: float = 4.6

@export var cycle_speed: float = 2.2

## Altura máxima (m) a la que el chorro levanta al corredor, medida desde la
## base del chorro. El impulso se recalcula con lo que falta, así que por muchas
## veces que te pille no se acumula: nunca subes más de esto.
@export var lift_height: float = 2.2

@export var phase_offset: float = 0.0

var _time: float = 0.0

var _flames: Array[Node3D] = []

var _bodies: Array = []

var _light: OmniLight3D


func _ready() -> void:
	add_to_group("magma_curtains")
	var flame_material := StandardMaterial3D.new()
	flame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_material.albedo_color = Color(1.0, 0.52, 0.14, 0.5)
	flame_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	for i in jets:
		var x := (float(i) - float(jets - 1) * 0.5) * spacing
		var flame := Node3D.new()
		flame.name = "Jet%d" % i
		flame.position = Vector3(x, 0.0, 0.0)
		add_child(flame)
		var mesh_instance := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.05
		cone.bottom_radius = 0.34
		cone.height = height
		cone.radial_segments = 8
		mesh_instance.mesh = cone
		mesh_instance.material_override = flame_material
		mesh_instance.position.y = height * 0.5
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.add_child(mesh_instance)
		_flames.append(flame)

		var area := Area3D.new()
		area.name = "JetArea%d" % i
		area.collision_layer = 0
		area.collision_mask = 2
		area.monitoring = true
		area.monitorable = false
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(spacing * 0.9, height, spacing * 0.9)
		shape.shape = box
		area.add_child(shape)
		area.position = Vector3(x, height * 0.5, 0.0)
		add_child(area)
		_bodies.append([])
		area.body_entered.connect(_on_body_entered.bind(i))
		area.body_exited.connect(_on_body_exited.bind(i))

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.45, 0.12)
	_light.light_energy = 1.4
	_light.omni_range = 10.0
	_light.position.y = height * 0.6
	add_child(_light)


## True si el chorro más cercano a `local_x` está saliendo ahora mismo. Los
## bots lo usan para esperar el hueco de su carril y cruzar de una vez.
func jet_active_at(local_x: float) -> bool:
	if _flames.is_empty():
		return false
	var spacing_safe := maxf(spacing, 0.001)
	var slot := roundi(local_x / spacing_safe + float(jets - 1) * 0.5)
	var index := clampi(slot, 0, _flames.size() - 1)
	var wave := sin((_time + phase_offset) * cycle_speed - float(index) * 0.9)
	return wave > 0.15


func _on_body_entered(body: Node3D, index: int) -> void:
	if not (body.is_in_group("player") or body.is_in_group("bot")):
		return
	var list: Array = _bodies[index]
	if not list.has(body):
		list.append(body)


func _on_body_exited(body: Node3D, index: int) -> void:
	(_bodies[index] as Array).erase(body)


func _physics_process(delta: float) -> void:
	_time += delta
	for i in _flames.size():
		var wave := sin((_time + phase_offset) * cycle_speed - float(i) * 0.9)
		var active := wave > 0.15
		_flames[i].visible = active
		if not active:
			continue
		_flames[i].scale = Vector3(1.0, 0.8 + 0.35 * wave, 1.0)
		for body in _bodies[i]:
			if not is_instance_valid(body):
				continue
			_lift(body)
			# Bajo el chorro el corredor pierde velocidad mientras lo cruza.
			if body.has_method("slow"):
				body.slow(0.25, 0.6)
	var pulse := 0.85 + 0.35 * sin(_time * 7.0)
	if _light != null:
		_light.light_energy = 1.6 * pulse


## Empujón del chorro con techo: solo se aplica lo que falta para llegar a
## `lift_height`, así que quedarse dentro del chorro no suma altura. La
## velocidad se fija (no se acumula) y en cuanto queda menos de medio metro el
## chorro deja de empujar.
func _lift(body: Node3D) -> void:
	var rise := body.global_position.y - global_position.y
	var left := lift_height - maxf(rise, 0.0)
	if left < 0.5:
		return
	var speed := lift_speed(left)
	if body.has_method("bounce"):
		body.bounce(speed)
	elif body is CharacterBody3D:
		var runner := body as CharacterBody3D
		runner.velocity.y = maxf(runner.velocity.y, speed)


## Velocidad necesaria para subir `height` metros con la gravedad del proyecto
## (escala incluida).
func lift_speed(height: float) -> float:
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	return sqrt(2.0 * gravity * RunnerTuning.GRAVITY_SCALE * height)
