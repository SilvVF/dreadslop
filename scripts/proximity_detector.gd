class_name ProximityDetector
extends Area3D

@export var meta_key: StringName

var intensity := 0.0
var _threats := {}   # node -> component


func _ready() -> void:
	body_entered.connect(_on_entered)
	body_exited.connect(_on_exited)
	area_entered.connect(_on_entered)
	area_exited.connect(_on_exited)


func _on_entered(node: Node3D) -> void:
	var c = _find_component(node)
	if c:
		_threats[node] = c


func _on_exited(node: Node3D) -> void:
	_threats.erase(node)


func _find_component(node: Node):
	while node:
		if node.has_meta(meta_key):
			return node.get_meta(meta_key)
		node = node.get_parent()
	return null


func _physics_process(_delta: float) -> void:
	var level := 0.0
	for node in _threats.keys():
		var c = _threats[node]
		if not is_instance_valid(node) or not is_instance_valid(c):
			_threats.erase(node)
			continue
		level = maxf(level, c.get_proximity_intensity(global_position))
	intensity = clampf(level, 0.0, 1.0)
