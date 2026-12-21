class_name BanishableComponent
extends Node

const META_KEY := &"banishable"

@export var health := 100
@export var parent: Node3D
@export var enemey_id: String
@export var hit_player: AudioStreamPlayer3D

@export_group("Fear")
@export var causes_fear := true
@export_range(0.0, 2.0) var fear_weight := 1.0   # how strongly this enemy scares the player
@export var fear_radius := 999                   # distance at which the effect starts

var is_banished := false

func _ready() -> void:
	if parent:
		parent.set_meta(&"banishable", self)


func get_proximity_intensity(from: Vector3) -> float:
	if not causes_fear or is_banished:
		return 0.0
	var dist := from.distance_to(parent.global_position)
	return (1.0 - clampf(dist / fear_radius, 0.0, 1.0)) * fear_weight


func take_damage(damage: int):
	health -= damage
	print("taking damage", damage)
	if hit_player:
		hit_player.play()

	if health <= 0 and not is_banished:
		is_banished = true
		causes_fear = false   # stop scaring the player immediately
		PlayerEvents.banished.emit(enemey_id)
		parent.queue_free()
