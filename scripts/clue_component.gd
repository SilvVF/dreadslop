class_name ClueComponent
extends Node

@export var clue_radius := 999
@export var clue_weight := 1.0

@export var parent: Node3D

var collected := false

func _ready() -> void:
	if parent:
		parent.set_meta(&"clue", self)


func get_proximity_intensity(from: Vector3) -> float:
	if collected:
		return 0.0
	var dist := from.distance_to(parent.global_position)
	return (1.0 - clampf(dist / clue_radius, 0.0, 1.0)) * clue_weight
