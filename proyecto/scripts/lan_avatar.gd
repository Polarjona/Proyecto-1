extends Node3D

## Muñeco de otro jugador en una carrera LAN. No tiene física ni cámara: solo
## enseña el cuerpo elegido y sigue la posición que manda su dueño. Así los
## obstáculos solo mueven al corredor de cada equipo, sin peleas de física
## entre máquinas.

const NAME_HEIGHT := 1.95

var character_id: String = ""

var player_name: String = ""

var _model: Node3D

var _anim: AnimationPlayer

var _label: Label3D

var _target := Vector3.ZERO

var _target_yaw := 0.0

var _speed := 0.0

var _flags := 0

var _has_state := false

var _facing := 0.0


func setup(id: String, display: String) -> void:
	character_id = id
	player_name = display


func _ready() -> void:
	_model = CharacterCatalog.build_model(character_id, "Model")
	if _model != null:
		add_child(_model)
		_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim != null:
			for clip_name in ["Idle", "Walking_A"]:
				var clip := _anim.get_animation(clip_name)
				if clip != null:
					clip.loop_mode = Animation.LOOP_LINEAR
			_anim.play("Idle", 0.0)
	_label = Label3D.new()
	_label.name = "NameLabel"
	_label.text = player_name
	_label.font = UITheme.DISPLAY
	_label.font_size = 38
	_label.pixel_size = 0.0065
	_label.outline_size = 12
	_label.outline_modulate = Color(0.1, 0.03, 0.19, 0.95)
	_label.modulate = Color(1.0, 0.97, 0.9)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position = Vector3(0.0, NAME_HEIGHT, 0.0)
	_label.render_priority = 10
	add_child(_label)
	_target = global_position


func _process(delta: float) -> void:
	if not _has_state or not is_inside_tree():
		return
	var weight := clampf(delta * 14.0, 0.0, 1.0)
	global_position = global_position.lerp(_target, weight)
	_facing = lerp_angle(_facing, _target_yaw, weight)
	if _model != null:
		_model.rotation.y = _facing
	if _anim != null:
		var running := _speed > 0.8 and (_flags & 3) == 0
		var clip := "Walking_A" if running else "Idle"
		if _anim.current_animation != clip:
			_anim.play(clip, 0.18)
		_anim.speed_scale = clampf(_speed * 0.75, 0.8, 3.2) if running else 1.0


## Posición y banderas del dueño. Un salto grande (respawn o cambio de ronda)
## se pega en el sitio en vez de cruzar medio mapa interpolando.
func apply_state(position: Vector3, yaw: float, speed: float, flags: int) -> void:
	if not is_inside_tree():
		return
	if not _has_state or global_position.distance_squared_to(position) > 64.0:
		global_position = position
		_facing = yaw
	_has_state = true
	_target = position
	_target_yaw = yaw
	_speed = speed
	if flags != _flags:
		_flags = flags
		_refresh_label()


func _refresh_label() -> void:
	if _label == null:
		return
	var suffix := ""
	if (_flags & 2) != 0:
		suffix = "  ✖"
	elif (_flags & 1) != 0:
		suffix = "  ✓"
	_label.text = player_name + suffix
