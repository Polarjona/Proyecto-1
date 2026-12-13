extends Area3D

@export var checkpoint_name: String = "Checkpoint"

@export var spawn_height_offset: float = 0.5

var _activated: bool = false

@onready var spawn_marker: Marker3D = $SpawnMarker

@onready var floor_band: MeshInstance3D = $FloorBand

@onready var particles: CPUParticles3D = $Particles


func _ready() -> void:
	add_to_group("checkpoints")
	body_entered.connect(_on_body_entered)
	monitoring = true
	monitorable = false


func _on_body_entered(body: Node3D) -> void:
	var spawn := spawn_marker.global_transform if spawn_marker else global_transform
	spawn.origin.y += spawn_height_offset
	# Los bots también guardan el checkpoint (sin activarlo para el jugador):
	# al caer vuelven aquí en vez de a un waypoint suelto.
	if not body.is_in_group("player"):
		if body.is_in_group("bot") and body.has_method("remember_checkpoint"):
			body.call("remember_checkpoint", spawn)
		return
	if _activated:
		return
	var manager := _get_race_manager()
	if manager == null:
		return
	_activated = true
	manager.register_checkpoint(spawn, checkpoint_name)
	_play_feedback()


func _play_feedback() -> void:
	AudioManager.play_sfx("checkpoint")
	if particles:
		particles.restart()
	if floor_band:
		var tween := create_tween()
		tween.tween_property(floor_band, "scale", Vector3(1.1, 1.0, 1.6), 0.12)
		tween.tween_property(floor_band, "scale", Vector3.ONE, 0.22)


func _get_race_manager() -> Node:
	return get_tree().get_first_node_in_group("race_manager")
