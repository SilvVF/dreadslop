extends Node

@export var player: CharacterBody3D
@export var orb: Node3D
@export var rect: ColorRect
@export_file("*.tscn") var next_level: String

@export var start_distance := 25.0
@export var end_distance := 4.0
@export var curve := 1.6          # higher = stays normal longer, ramps up near the orb
@export var fade_time := 1.5

var mat: ShaderMaterial
var loading := false

func _ready() -> void:
	mat = rect.material as ShaderMaterial
	player.play_stand_anim()

func _process(_delta: float) -> void:
	if loading:
		return
	var d := player.global_position.distance_to(orb.global_position)
	var k := pow(clampf(inverse_lerp(start_distance, end_distance, d), 0.0, 1.0), curve)
	mat.set_shader_parameter("amount", k)
	mat.set_shader_parameter("whiteout", clampf((k - 0.6) / 0.4, 0.0, 1.0) * 0.7)
	if k >= 0.999:
		_finish()

func _finish() -> void:
	loading = true
	player.set_physics_process(false)
	
	var start: float = mat.get_shader_parameter("whiteout")
	var tw := create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("whiteout", v), start, 1.0, fade_time)
	await tw.finished
	await get_tree().create_timer(0.5).timeout   # hold on the white frame briefly
	get_tree().change_scene_to_file(next_level)
