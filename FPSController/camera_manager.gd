class_name CameraManager
extends Node3D

@export var animation_tree : AnimationTree
@export var player : FPSController

@export var flashlight: SpotLight3D
@export var flash_led: MeshInstance3D

@export var view_distance := 20.0
@export var view_angle_deg := 45.0  # half-angle of the cone

@export var damage := 50
@export var shoot_sound : AudioStream

@export var max_fire_rate_ms : float = 600

@onready var enemey_in_range_player :AudioStreamPlayer3D = %EnemeyInRangeAudioPlayer3D
@onready var audio_stream_player : AudioStreamPlayer3D = %CameraAudioStreamPlayer3D
@export var hit_area: ShapeCast3D

var last_fire_time := -999999

var flashlight_on: bool = true:
	set(v):
		flashlight_on = v
		flashlight.visible = v
		flash_led.visible = v
		
func _ready() -> void:
	print("CameraManager initialized: ", get_path(), " | ", get_instance_id())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("flashlight"):
		flashlight_on = not flashlight_on

	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and event.is_action_pressed("shoot") and not event.is_echo():
		if player.is_phone_raised():
			var current_time := Time.get_ticks_msec()

			if current_time - last_fire_time >= max_fire_rate_ms:
				last_fire_time = current_time
				_fire_camera()
		
func play_world_anim():
	pass
	
func play_anim():
	pass
	
func play_sound(sound : AudioStream):
	if sound:
		if audio_stream_player.stream != sound:
			audio_stream_player.stream = sound
		audio_stream_player.play()


var tween: Tween = null
var _was_detected := false
var damaged_bodies: Dictionary = {}

func _process(_delta: float) -> void:
	if !player.is_phone_raised():
		_kill_tween()
		enemey_in_range_player.stop()
		_was_detected = false
		return

	var detected: bool = _get_visible_bodies().any(
		func(n): return n.has_method("take_damage")
	)
	if detected == _was_detected:
		return  # nothing changed, leave the current fade alone
	_was_detected = detected

	_kill_tween()
	tween = create_tween()

	if detected:
		if !enemey_in_range_player.playing:
			enemey_in_range_player.volume_db = -80.0
			enemey_in_range_player.play()
		# fades in from whatever the current volume is
		tween.tween_property(enemey_in_range_player, "volume_db", 0.0, 0.5)
	else:
		tween.tween_property(enemey_in_range_player, "volume_db", -80.0, 3.0)
		tween.tween_callback(enemey_in_range_player.stop)

func _kill_tween() -> void:
	if tween and tween.is_valid():
		tween.kill()

func _fire_camera() -> void:
	print("--- CAMERA FIRED ---")

	play_world_anim()
	play_anim()
	play_sound(shoot_sound)

	var bodies := _get_visible_bodies()

	print("Unique bodies found: ", bodies.size())

	for body in bodies:
		if body.has_method("take_damage"):
			print("Sending damage to: ", body.get_instance_id())
			body.take_damage(damage)
	
	
func _get_visible_bodies() -> Array[Node3D]:
	var visible_bodies: Array[Node3D] = []
	var found_bodies: Dictionary = {}

	hit_area.force_shapecast_update()

	print("ShapeCast collision count: ", hit_area.get_collision_count())

	for i in range(hit_area.get_collision_count()):
		var body = hit_area.get_collider(i)

		if not body is Node3D:
			continue

		print("Collider ", i, ": ", body.get_instance_id())

		if body == player or found_bodies.has(body.get_instance_id()):
			continue

		found_bodies[body.get_instance_id()] = true

		if _is_in_view(body):
			visible_bodies.append(body)

	return visible_bodies

func _is_in_view(target: Node3D) -> bool:
	var to_target = target.global_position - global_position
	var dist = to_target.length()

	if dist > view_distance:
		return false

	# Angle check against the forward direction (-Z in Godot)
	var forward = -global_transform.basis.z
	var angle = rad_to_deg(forward.angle_to(to_target.normalized()))

	if angle > view_angle_deg:
		return false

	# Line-of-sight check (nothing blocking)
	var space = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(
		global_position,
		target.global_position
	)

	query.exclude = [player]

	var result = space.intersect_ray(query)

	return not result.is_empty() and result.collider == target
