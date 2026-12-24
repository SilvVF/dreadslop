class_name FPSController
extends CharacterBody3D

@export var look_sensitivity: float = 0.006
@export var controller_look_sensitivity := 0.05

@export var jump_velocity := 6.0
@export var auto_bhop := true
@export var jump_enabled := true

# If true, the character spawns knocked down and plays the get up animation.
@export var start_knocked_down := true

const HEADBOB_MOVE_AMOUNT = 0.06
const HEADBOB_FREQUENCY = 2.4
var headbob_time := 0.0

# Ground movement settings
@export var walk_speed := 7.0
@export var sprint_speed := 8.5
@export var ground_accel := 11.0
@export var crouch_ground_accel := 18.0
@export var ground_decel := 7.0
@export var ground_friction := 3.5
@export var crouch_blend_smoothing := 5.0
@export var max_stamina := 30.0
@export var stamina_gain_mult := 1.0
@export var stamina_drain_mult := 1.0
@export var stamina_timeout := 3.0

# Footstep settings
@export var walk_step_distance := 2.0
@export var sprint_step_distance := 2.4
@export var crouch_step_distance := 1.2

var distance_since_step := 0.0
var previous_position := Vector3.ZERO
var was_moving_last_frame := false

var last_footstep_index := -1

# How quickly the character turns to face the input direction in third person free look
@export var turn_speed := 4.0

# Air movement settings
@export var air_cap := 0.85
@export var air_accel := 800.0
@export var air_move_speed := 500.0

@export var swim_up_speed := 10.0
@export var climb_speed := 7.0

@export var health := 100.0
@export var max_health := 100.0

# Max look up/down angle in degrees for each camera mode
@export var camera_clamp_3rd_deg := 60.0
@export var camera_clamp_1st_deg := 90.0


enum Voice { BREATH, HURT, DEATH }

@onready var voice_player: AudioStreamPlayer3D = %LindaVoicePlayer
var _voice_priority := -1

@onready var footstep_player: AudioStreamPlayer = %FootstepPlayer

const breath_run_audio: AudioStream = preload("res://audio/AudioClip/Linda_breath_run.ogg")

const floor_footsteps: Array[AudioStream] = [
	preload("res://audio/AudioClip/ft_lantai1.wav"),
	preload("res://audio/AudioClip/ft_lantai2.wav"),
	preload("res://audio/AudioClip/ft_lantai3.wav"),
	preload("res://audio/AudioClip/ft_lantai4.wav"),
	preload("res://audio/AudioClip/ft_lantai5.wav"),
]

const hurt_sounds: Array[AudioStream] = [
	preload("res://audio/AudioClip/Linda_hit_1.ogg"),
	preload("res://audio/AudioClip/Linda_hit_2.ogg"),
	preload("res://audio/AudioClip/Linda_hit_3.ogg"),
	preload("res://audio/AudioClip/Linda_hit_4.ogg")
]

const death_sounds: Array[AudioStream] = [
	preload("res://audio/AudioClip/Linda_hit_defeat_1.ogg"),
	preload("res://audio/AudioClip/Linda_hit_defeat_2.ogg")
]

const floor_runsteps: Array[AudioStream] = [
	preload("res://audio/AudioClip/Lari_lantai_1.wav"),
	preload("res://audio/AudioClip/Lari_lantai_2.wav"),
	preload("res://audio/AudioClip/Lari_lantai_3.wav"),
	preload("res://audio/AudioClip/Lari_lantai_4.wav"),
	preload("res://audio/AudioClip/Lari_lantai_5.wav"),
]


func take_damage(damage: float) -> void:
	health -= damage
	if health <= 0.0:
		play_voice(death_sounds.pick_random(), Voice.DEATH)
	else:
		play_voice(hurt_sounds.pick_random(), Voice.HURT)

# A sound only plays if nothing more important is already playing.
func play_voice(stream: AudioStream, priority: Voice) -> void:
	if voice_player.playing and priority < _voice_priority:
		return
	_voice_priority = priority
	voice_player.stream = stream
	voice_player.play()

# Camera options
enum CameraStyle {
	FIRST_PERSON,
	THIRD_PERSON_VERTICAL_LOOK,
	THIRD_PERSON_FREE_LOOK
}

@export var camera_style: CameraStyle = CameraStyle.FIRST_PERSON:
	set(v):
		camera_style = v
		_update_camera()
		if is_inside_tree():
			_clamp_pitch()


var _camera_style_before_right_mouse := CameraStyle.FIRST_PERSON
var _camera_style_toggled := false

var wish_dir := Vector3.ZERO
var cam_aligned_wish_dir := Vector3.ZERO

const CROUCH_TRANSLATE = 0.7
const CROUCH_JUMP_ADD = CROUCH_TRANSLATE * 0.9

var is_crouched := false

var noclip_speed_mult := 3.0
var noclip := false

const MAX_STEP_HEIGHT = 0.5

var _snapped_to_stairs_last_frame := false
var _last_frame_was_on_floor = -INF

const VIEW_MODEL_LAYER = 9
const WORLD_MODEL_LAYER = 2

func get_move_speed() -> float:
	if is_crouched:
		return walk_speed * 0.6

	var can_sprint := not in_timeout() and stamina > 0
	return sprint_speed if Input.is_action_pressed("sprint") and can_sprint else walk_speed


func _ready() -> void:
	voice_player.finished.connect(func(): _voice_priority = -1)
	
	update_view_and_world_model_masks()
	_update_camera()

	if start_knocked_down:
		# Deferred so the AnimationTree has finished setting up.
		play_stand_anim.call_deferred()
		


# --------------------------------------------------
# KNOCKED DOWN -> GET UP
# --------------------------------------------------
# The state machines are the only source of truth. Both contain:
#   KnockedDown --(At End, Auto)--> GettingUp --(At End, Auto)--> Standing
# Controls are locked whenever the state machine is in KnockedDown or GettingUp.

func _get_state_playbacks() -> Array[AnimationNodeStateMachinePlayback]:
	return [
		animation_tree.get("parameters/AnimationNodeStateMachine/playback"),
		animation_tree.get("parameters/AnimationNodeStateMachine2/playback"),
	]


# True while the player can't move, crouch, jump or raise the phone.
var controls_locked: bool:
	get:
		if animation_tree == null or not animation_tree.active:
			return false

		var playback = animation_tree.get("parameters/AnimationNodeStateMachine2/playback")
		if playback == null:
			return false

		var node: StringName = playback.get_current_node()
		return node == &"KnockedDown" or node == &"GettingUp"


# Emitted when something knocks the player down (enemy_id is "" if unspecified).
signal knocked_down(enemy_id: String)
# Emitted when the get up animation finishes and controls come back.
signal got_up

# After getting up, the player can't be knocked down again for this long (seconds).
@export var invulnerable_after_getup := 1.0

var _was_locked := false
var _invulnerable_until_msec := 0


# True when a hit would knock the player down right now. False while already
# down or getting up, and during the grace window after getting up.
func can_be_knocked_down() -> bool:
	return not controls_locked and Time.get_ticks_msec() >= _invulnerable_until_msec


# Plays the fall, then the get up, then returns to Standing.
# Returns false (and does nothing) if the player can't be knocked down right now.
func knock_down(enemy_id: String = "") -> bool:
	if not can_be_knocked_down():
		return false

	# Locked controls skip the ladder logic, so drop off any ladder first.
	_cur_ladder_climbing = null

	_enter_sequence("KnockedDown")
	knocked_down.emit(enemy_id)
	return true


# Skips the fall and plays only the get up.
func play_stand_anim() -> void:
	_enter_sequence("GettingUp")


# Watches for controls unlocking, which marks the end of the get up animation.
func _track_get_up() -> void:
	var locked := controls_locked
	if _was_locked and not locked:
		_invulnerable_until_msec = Time.get_ticks_msec() + int(invulnerable_after_getup * 1000.0)
		got_up.emit()
	_was_locked = locked
	

func _enter_sequence(start_state: StringName) -> void:
	if _turn_tween:
		_turn_tween.kill()
	
	is_crouched = false
	_crouch_blend_position = Vector2.ZERO

	# Lower the phone if it was raised.
	if _camera_style_toggled:
		_camera_style_toggled = false
		camera_style = _camera_style_before_right_mouse

	animation_tree.active = true
	animation_tree.is_crouched = false
	animation_tree.is_in_air = false
	animation_tree.is_sprinting = false

	# start() jumps straight to the given state, even mid-air or while crouching.
	for pb in _get_state_playbacks():
		pb.start(start_state)

# --------------------------------------------------
# FOOTSTEPS
# --------------------------------------------------

func play_floor_footstep(is_running: bool = false) -> void:
	var footsteps := floor_runsteps if is_running else floor_footsteps

	if footsteps.is_empty():
		return

	var index := randi_range(0, footsteps.size() - 1)

	# Avoid playing the same sound twice in a row.
	if footsteps.size() > 1:
		while index == last_footstep_index:
			index = randi_range(0, footsteps.size() - 1)

	last_footstep_index = index

	# Restart the one-shot audio for each step.
	footstep_player.stop()
	footstep_player.volume_db = -15.0
	footstep_player.stream = footsteps[index]
	footstep_player.play()


@export var footstep_air_grace := 0.25

var footstep_air_timer := 0.0


func _handle_footsteps(delta: float, frame_start_position: Vector3, special_movement: bool) -> void:
	var grounded := is_on_floor() or _snapped_to_stairs_last_frame

	if grounded:
		footstep_air_timer = footstep_air_grace
	else:
		footstep_air_timer = maxf(footstep_air_timer - delta, 0.0)

	if footstep_air_timer <= 0.0:
		distance_since_step = 0.0
		return

	# Do not play footsteps during special movement modes.
	if special_movement:
		distance_since_step = 0.0
		return

	# Check whether the character is actually sprinting.
	var is_running := (
		not is_crouched
		and Input.is_action_pressed("sprint")
		and not in_timeout()
		and stamina > 0.0
	)

	var displacement := global_position - frame_start_position
	var horizontal_distance := Vector2(displacement.x, displacement.z).length()

	distance_since_step += horizontal_distance

	var current_step_distance := crouch_step_distance

	if is_running:
		current_step_distance = sprint_step_distance
	elif not is_crouched:
		current_step_distance = walk_step_distance

	while distance_since_step >= current_step_distance:
		distance_since_step -= current_step_distance
		play_floor_footstep(is_running)


func reset_footstep_tracking() -> void:
	distance_since_step = 0.0
	footstep_air_timer = 0.0

# --------------------------------------------------
# RENDER LAYERS
# --------------------------------------------------

func update_view_and_world_model_masks() -> void:
	for child in %WorldModel.find_children("*", "VisualInstance3D", true, false):
		child.set_layer_mask_value(1, false)
		child.set_layer_mask_value(WORLD_MODEL_LAYER, true)

	for child in %ViewModel.find_children("*", "VisualInstance3D", true, false):
		child.set_layer_mask_value(1, false)
		child.set_layer_mask_value(VIEW_MODEL_LAYER, true)

		if child is GeometryInstance3D:
			child.cast_shadow = false

	%Camera3D.set_cull_mask_value(WORLD_MODEL_LAYER, false)
	%ThirdPersonCamera3D.set_cull_mask_value(VIEW_MODEL_LAYER, false)


# --------------------------------------------------
# INPUT
# --------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.is_pressed() and not controls_locked and not _is_turning():
				if not _camera_style_toggled:
					_raise_phone()
				else:
					_camera_style_toggled = false
					camera_style = _camera_style_before_right_mouse

	elif event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseMotion and not _is_turning():
			if camera_style == CameraStyle.THIRD_PERSON_FREE_LOOK:
				%ThirdPersonOrbitCamYaw.rotate_y(
					-event.relative.x * look_sensitivity
				)
			else:
				%ThirdPersonOrbitCamYaw.rotation.y = 0
				rotate_y(-event.relative.x * look_sensitivity)

			%Camera3D.rotate_x(-event.relative.y * look_sensitivity)
			_clamp_pitch()

	if event is InputEventMouseButton and event.is_pressed():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			noclip_speed_mult = min(100.0, noclip_speed_mult * 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			noclip_speed_mult = max(0.1, noclip_speed_mult * 0.9)

	if event.is_action_pressed("debug_knockdown"):
		knock_down()
		take_damage(0)

func is_phone_raised() -> bool:
	return _camera_style_toggled


func get_active_camera() -> Camera3D:
	if camera_style == CameraStyle.FIRST_PERSON:
		return %Camera3D
	else:
		return %ThirdPersonCamera3D

# --------------------------------------------------
# CAMERA
# --------------------------------------------------

func _clamp_pitch() -> void:
	var limit_deg := camera_clamp_1st_deg if camera_style == CameraStyle.FIRST_PERSON else camera_clamp_3rd_deg
	var limit := deg_to_rad(limit_deg)

	%Camera3D.rotation.x = clampf(
		%Camera3D.rotation.x,
		-limit,
		limit
	)

	%ThirdPersonOrbitCamPitch.rotation.x = %Camera3D.rotation.x


func _update_camera() -> void:
	if not is_inside_tree():
		return

	var cameras = [%Camera3D, %ThirdPersonCamera3D]

	if not cameras.any(func(c: Camera3D): return c.current):
		return

	get_active_camera().current = true


# TURNING FROM AIM CAMERA
@export var turn_to_phone_time := 0.25

var _turn_tween: Tween
var _turned_amount := 0.0

func _is_turning() -> bool:
	return _turn_tween != null and _turn_tween.is_running()

func _raise_phone() -> void:
	_camera_style_before_right_mouse = camera_style

	if camera_style != CameraStyle.THIRD_PERSON_FREE_LOOK:
		_finish_raise_phone()
		return

	var angle := wrapf(%ThirdPersonOrbitCamYaw.rotation.y, -PI, PI)
	_turned_amount = 0.0

	_turn_tween = create_tween()
	_turn_tween.tween_method(_apply_turn, 0.0, angle, turn_to_phone_time)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turn_tween.tween_callback(_finish_raise_phone)

func _apply_turn(amount: float) -> void:
	var step := amount - _turned_amount
	_turned_amount = amount
	rotate_y(step)
	%ThirdPersonOrbitCamYaw.rotation.y -= step

func _finish_raise_phone() -> void:
	_camera_style_toggled = true
	camera_style = CameraStyle.FIRST_PERSON

# --------------------------------------------------
# RECOIL
# --------------------------------------------------

var target_recoil := Vector2.ZERO
var current_recoil := Vector2.ZERO

const RECOIL_APPLY_SPEED: float = 10.0
const RECOIL_RECOVER_SPEED: float = 7.0


func add_recoil(pitch: float, yaw: float) -> void:
	target_recoil.x += pitch
	target_recoil.y += yaw


func get_current_recoil() -> Vector2:
	return current_recoil


func update_recoil(delta: float) -> void:
	target_recoil = target_recoil.lerp(
		Vector2.ZERO,
		RECOIL_RECOVER_SPEED * delta
	)

	var prev_recoil = current_recoil

	current_recoil = current_recoil.lerp(
		target_recoil,
		RECOIL_APPLY_SPEED * delta
	)

	var recoil_difference = current_recoil - prev_recoil

	rotate_y(recoil_difference.y)
	%Camera3D.rotate_x(recoil_difference.x)

	_clamp_pitch()


# --------------------------------------------------
# HEADBOB
# --------------------------------------------------

func _headbob_effect(delta: float) -> void:
	headbob_time += delta * self.velocity.length()

	%Camera3D.transform.origin = Vector3(
		cos(headbob_time * HEADBOB_FREQUENCY * 0.5) * HEADBOB_MOVE_AMOUNT,
		sin(headbob_time * HEADBOB_FREQUENCY) * HEADBOB_MOVE_AMOUNT,
		0
	)


# --------------------------------------------------
# CONTROLLER LOOK
# --------------------------------------------------

var _cur_controller_look = Vector2()


func _handle_controller_look_input(delta: float) -> void:
	var target_look = Input.get_vector(
		"look_left",
		"look_right",
		"look_down",
		"look_up"
	)

	if target_look.length() < _cur_controller_look.length():
		_cur_controller_look = target_look
	else:
		_cur_controller_look = _cur_controller_look.lerp(
			target_look,
			5.0 * delta
		)

	if camera_style == CameraStyle.THIRD_PERSON_VERTICAL_LOOK or camera_style == CameraStyle.FIRST_PERSON:
		rotate_y(-_cur_controller_look.x * controller_look_sensitivity)
	else:
		%ThirdPersonOrbitCamYaw.rotate_y(
			-_cur_controller_look.x * controller_look_sensitivity
		)

	%Camera3D.rotate_x(
		_cur_controller_look.y * controller_look_sensitivity
	)

	_clamp_pitch()


# --------------------------------------------------
# ANIMATIONS
# --------------------------------------------------

@onready var animation_tree: AnimationTree = $WorldModel/LindaContainer/AnimationTree

var _crouch_blend_position := Vector2.ZERO

@export var phone_blend_speed := 6.0   # blend units per second; 6.0 = ~0.17s fade

var _hold_phone_blend := 1.0
var _take_picture_blend := 0.0
var _full_blend := 1.0


func _update_phone_blends(delta: float, hold_target: float, picture_target: float, full_target: float) -> void:
	var step := phone_blend_speed * delta

	_hold_phone_blend = move_toward(_hold_phone_blend, hold_target, step)
	_take_picture_blend = move_toward(_take_picture_blend, picture_target, step)
	_full_blend = move_toward(_full_blend, full_target, step)

	animation_tree.set("parameters/HoldPhone/blend_amount", _hold_phone_blend)
	animation_tree.set("parameters/TakePicture/blend_amount", _take_picture_blend)
	animation_tree.set("parameters/FullBlend/blend_amount", _full_blend)

func update_animations(delta: float) -> void:
	if controls_locked:
		_update_phone_blends(delta, 0.0, 0.0, 1.0)
		animation_tree.is_crouched = false
		animation_tree.is_in_air = false
		animation_tree.is_sprinting = false
		return

	animation_tree.is_crouched = is_crouched
	animation_tree.is_in_air = noclip or (not is_on_floor() and not _snapped_to_stairs_last_frame)
	animation_tree.is_sprinting = Input.is_action_pressed("sprint") and not in_timeout()

	var rel_vel = self.global_basis.inverse() * (
		(self.velocity * Vector3(1, 0, 1)) / get_move_speed()
	)

	var rel_vel_xz = Vector2(rel_vel.x, -rel_vel.z)

	_update_phone_blends(
		delta,
		0.0 if _camera_style_toggled else 1.0,
		1.0 if _camera_style_toggled else 0.0,
		0.0 if _camera_style_toggled else 1.0
	)

	if is_crouched:
		var blend_weight = 1.0 - exp(-crouch_blend_smoothing * delta)

		_crouch_blend_position = _crouch_blend_position.lerp(
			rel_vel_xz,
			blend_weight
		)

		animation_tree.set(
			"parameters/AnimationNodeStateMachine/Crouched/CrouchBlendSpace2D/blend_position",
			_crouch_blend_position
		)

		animation_tree.set(
			"parameters/AnimationNodeStateMachine2/Crouched/CrouchBlendSpace2D/blend_position",
			_crouch_blend_position
		)

	elif Input.is_action_pressed("sprint"):
		animation_tree.set(
			"parameters/AnimationNodeStateMachine/Standing/RunBlendSpace2D/blend_position",
			rel_vel_xz
		)

		animation_tree.set(
			"parameters/AnimationNodeStateMachine2/Standing/RunBlendSpace2D/blend_position",
			rel_vel_xz
		)

	else:
		animation_tree.set(
			"parameters/AnimationNodeStateMachine/Standing/WalkBlendSpace2D/blend_position",
			rel_vel_xz
		)

		animation_tree.set(
			"parameters/AnimationNodeStateMachine2/Standing/WalkBlendSpace2D/blend_position",
			rel_vel_xz
		)


# --------------------------------------------------
# PROCESS
# --------------------------------------------------

func _process(delta: float) -> void:
	if not _is_turning():
		_handle_controller_look_input(delta)

	var interactable = get_interactable_component_at_shapecast()

	if interactable:
		interactable.hover_cursor(self)

		if Input.is_action_just_pressed("interact"):
			interactable.interact_with(self)

	if camera_style == CameraStyle.THIRD_PERSON_FREE_LOOK and wish_dir.length() > 0.001 and not _is_turning():
		var target_yaw := atan2(-wish_dir.x, -wish_dir.z)

		var weight := 1.0 - exp(-turn_speed * delta)

		var new_yaw := lerp_angle(global_rotation.y, target_yaw, weight)
		var rot_towards := angle_difference(global_rotation.y, new_yaw)

		rotation.y += rot_towards
		%ThirdPersonOrbitCamYaw.rotation.y -= rot_towards

	update_recoil(delta)
	update_animations(delta)


func get_interactable_component_at_shapecast() -> InteractableComponent:
	for i in %InteractShapeCast3D.get_collision_count():
		if i > 0 and %InteractShapeCast3D.get_collider(0) != self:
			return null

		var collider = %InteractShapeCast3D.get_collider(i)

		if collider and collider.get_node_or_null("InteractableComponent") is InteractableComponent:
			return collider.get_node_or_null("InteractableComponent")

	return null


# --------------------------------------------------
# CAMERA SMOOTHING
# --------------------------------------------------

var _saved_camera_global_pos = null


func _save_camera_pos_for_smoothing() -> void:
	if _saved_camera_global_pos == null:
		_saved_camera_global_pos = %CameraSmooth.global_position


func _slide_camera_smooth_back_to_origin(delta: float) -> void:
	if _saved_camera_global_pos == null:
		return

	%CameraSmooth.global_position.y = _saved_camera_global_pos.y

	%CameraSmooth.position.y = clampf(
		%CameraSmooth.position.y,
		-CROUCH_TRANSLATE,
		CROUCH_TRANSLATE
	)

	var move_amount = max(
		self.velocity.length() * delta,
		walk_speed / 2 * delta
	)

	%CameraSmooth.position.y = move_toward(
		%CameraSmooth.position.y,
		0.0,
		move_amount
	)

	_saved_camera_global_pos = %CameraSmooth.global_position

	if %CameraSmooth.position.y == 0:
		_saved_camera_global_pos = null


# --------------------------------------------------
# RIGID BODY PUSHING
# --------------------------------------------------

func _push_away_rigid_bodies() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)

		if c.get_collider() is RigidBody3D:
			var push_dir = -c.get_normal()

			var velocity_diff_in_push_dir = (
				self.velocity.dot(push_dir)
				- c.get_collider().linear_velocity.dot(push_dir)
			)

			velocity_diff_in_push_dir = max(0.0, velocity_diff_in_push_dir)

			const MY_APPROX_MASS_KG = 80.0

			var mass_ratio = min(
				1.0,
				MY_APPROX_MASS_KG / c.get_collider().mass
			)

			if mass_ratio < 0.25:
				continue

			push_dir.y = 0

			var push_force = mass_ratio * 5.0

			c.get_collider().apply_impulse(
				push_dir * velocity_diff_in_push_dir * push_force,
				c.get_position() - c.get_collider().global_position
			)


# --------------------------------------------------
# STAIRS
# --------------------------------------------------

func _snap_down_to_stairs_check() -> void:
	var did_snap := false

	%StairsBelowRayCast3D.force_raycast_update()

	var floor_below: bool = (
		%StairsBelowRayCast3D.is_colliding()
		and not is_surface_too_steep(
			%StairsBelowRayCast3D.get_collision_normal()
		)
	)

	var was_on_floor_last_frame = (
		Engine.get_physics_frames() == _last_frame_was_on_floor
	)

	if not is_on_floor() and velocity.y <= 0 and (
		was_on_floor_last_frame or _snapped_to_stairs_last_frame
	) and floor_below:

		var body_test_result = KinematicCollision3D.new()

		if self.test_move(
			self.global_transform,
			Vector3(0, -MAX_STEP_HEIGHT, 0),
			body_test_result
		):
			_save_camera_pos_for_smoothing()

			var translate_y = body_test_result.get_travel().y
			self.position.y += translate_y

			apply_floor_snap()
			did_snap = true

	_snapped_to_stairs_last_frame = did_snap


func _snap_up_stairs_check(delta: float) -> bool:
	if not is_on_floor() and not _snapped_to_stairs_last_frame:
		return false

	if self.velocity.y > 0 or (
		(self.velocity * Vector3(1, 0, 1)).length() == 0
	):
		return false

	var expected_move_motion = self.velocity * Vector3(1, 0, 1) * delta

	var step_pos_with_clearance = self.global_transform.translated(
		expected_move_motion + Vector3(0, MAX_STEP_HEIGHT * 2, 0)
	)

	var down_check_result = KinematicCollision3D.new()

	if self.test_move(
		step_pos_with_clearance,
		Vector3(0, -MAX_STEP_HEIGHT * 2, 0),
		down_check_result
	) and (
		down_check_result.get_collider().is_class("StaticBody3D")
		or down_check_result.get_collider().is_class("CSGShape3D")
	):
		var step_height = (
			(step_pos_with_clearance.origin + down_check_result.get_travel())
			- self.global_position
		).y

		if step_height > MAX_STEP_HEIGHT or step_height <= 0.01 or (
			down_check_result.get_position() - self.global_position
		).y > MAX_STEP_HEIGHT:
			return false

		%StairsAheadRayCast3D.global_position = (
			down_check_result.get_position()
			+ Vector3(0, MAX_STEP_HEIGHT, 0)
			+ expected_move_motion.normalized() * 0.1
		)

		%StairsAheadRayCast3D.force_raycast_update()

		if %StairsAheadRayCast3D.is_colliding() and not is_surface_too_steep(
			%StairsAheadRayCast3D.get_collision_normal()
		):
			_save_camera_pos_for_smoothing()

			self.global_position = (
				step_pos_with_clearance.origin
				+ down_check_result.get_travel()
			)

			apply_floor_snap()

			_snapped_to_stairs_last_frame = true

			return true

	return false


# --------------------------------------------------
# LADDER
# --------------------------------------------------

var _cur_ladder_climbing: Area3D = null


func _handle_ladder_physics() -> bool:
	var was_climbing_ladder := (
		_cur_ladder_climbing
		and _cur_ladder_climbing.overlaps_body(self)
	)

	if not was_climbing_ladder:
		_cur_ladder_climbing = null

		for ladder in get_tree().get_nodes_in_group("ladder_area3d"):
			if ladder.overlaps_body(self):
				_cur_ladder_climbing = ladder
				break

	if _cur_ladder_climbing == null:
		return false

	var ladder_gtransform: Transform3D = _cur_ladder_climbing.global_transform

	var pos_rel_to_ladder = (
		ladder_gtransform.affine_inverse() * self.global_position
	)

	var forward_move = (
		Input.get_action_strength("up")
		- Input.get_action_strength("down")
	)

	var side_move = (
		Input.get_action_strength("right")
		- Input.get_action_strength("left")
	)

	var ladder_forward_move = (
		ladder_gtransform.affine_inverse().basis
		* get_active_camera().global_transform.basis
		* Vector3(0, 0, -forward_move)
	)

	var ladder_side_move = (
		ladder_gtransform.affine_inverse().basis
		* get_active_camera().global_transform.basis
		* Vector3(side_move, 0, 0)
	)

	var ladder_strafe_vel: float = climb_speed * (
		ladder_side_move.x + ladder_forward_move.x
	)

	var ladder_climb_vel: float = climb_speed * -ladder_side_move.z

	var up_wish = Vector3.UP.rotated(
		Vector3(1, 0, 0),
		deg_to_rad(-45)
	).dot(ladder_forward_move)

	ladder_climb_vel += climb_speed * up_wish

	var should_dismount = false

	if not was_climbing_ladder:
		var mounting_from_top = (
			pos_rel_to_ladder.y
			> _cur_ladder_climbing.get_node("TopOfLadder").position.y
		)

		if mounting_from_top:
			if ladder_climb_vel > 0:
				should_dismount = true
		else:
			if (
				ladder_gtransform.affine_inverse().basis * wish_dir
			).z >= 0:
				should_dismount = true

		if abs(pos_rel_to_ladder.z) > 0.1:
			should_dismount = true

	if is_on_floor() and ladder_climb_vel <= 0:
		should_dismount = true

	if should_dismount:
		_cur_ladder_climbing = null
		return false

	if was_climbing_ladder and Input.is_action_just_pressed("jump"):
		self.velocity = (
			_cur_ladder_climbing.global_transform.basis.z
			* jump_velocity * 1.5
		)

		_cur_ladder_climbing = null
		return false

	self.velocity = ladder_gtransform.basis * Vector3(
		ladder_strafe_vel,
		ladder_climb_vel,
		0
	)

	pos_rel_to_ladder.z = 0

	self.global_position = ladder_gtransform * pos_rel_to_ladder

	move_and_slide()

	return true


# --------------------------------------------------
# WATER
# --------------------------------------------------

func _handle_water_physics(delta: float) -> bool:
	if get_tree().get_nodes_in_group("water_area").all(
		func(area): return not area.overlaps_body(self)
	):
		return false

	if not is_on_floor():
		velocity.y -= ProjectSettings.get_setting(
			"physics/3d/default_gravity"
		) * 0.1 * delta

	self.velocity += cam_aligned_wish_dir * get_move_speed() * delta

	if Input.is_action_pressed("jump"):
		self.velocity.y += swim_up_speed * delta

	self.velocity = self.velocity.lerp(Vector3.ZERO, 2 * delta)

	return true


# --------------------------------------------------
# CROUCH
# --------------------------------------------------

@onready var _original_capsule_height = $CollisionShape3D.shape.height


func _handle_crouch(delta: float) -> void:
	var was_crouched_last_frame = is_crouched

	if Input.is_action_pressed("crouch") and not controls_locked:
		is_crouched = true
	elif is_crouched and not self.test_move(
		self.global_transform,
		Vector3(0, CROUCH_TRANSLATE, 0)
	):
		is_crouched = false

	var translate_y_if_possible := 0.0

	if was_crouched_last_frame != is_crouched and not is_on_floor() and not _snapped_to_stairs_last_frame:
		translate_y_if_possible = (
			CROUCH_JUMP_ADD if is_crouched else -CROUCH_JUMP_ADD
		)

	if translate_y_if_possible != 0.0:
		var result = KinematicCollision3D.new()

		self.test_move(
			self.global_transform,
			Vector3(0, translate_y_if_possible, 0),
			result
		)

		self.position.y += result.get_travel().y

		%Head.position.y -= result.get_travel().y

		%Head.position.y = clampf(
			%Head.position.y,
			-CROUCH_TRANSLATE,
			0
		)

	%Head.position.y = move_toward(
		%Head.position.y,
		-CROUCH_TRANSLATE if is_crouched else 0.0,
		7.0 * delta
	)

	$CollisionShape3D.shape.height = (
		_original_capsule_height - CROUCH_TRANSLATE
		if is_crouched
		else _original_capsule_height
	)

	$CollisionShape3D.position.y = $CollisionShape3D.shape.height / 2


# --------------------------------------------------
# NOCLIP
# --------------------------------------------------

func _handle_noclip(delta: float) -> bool:
	if Input.is_action_just_pressed("_noclip") and OS.has_feature("debug"):
		noclip = not noclip
		noclip_speed_mult = 3.0

	$CollisionShape3D.disabled = noclip

	if not noclip:
		return false

	var speed = get_move_speed() * noclip_speed_mult

	if Input.is_action_pressed("sprint"):
		speed *= 3.0

	self.velocity = cam_aligned_wish_dir * speed

	global_position += self.velocity * delta

	return true


# --------------------------------------------------
# AIR MOVEMENT
# --------------------------------------------------

func clip_velocity(normal: Vector3, overbounce: float, _delta: float) -> void:
	var backoff := self.velocity.dot(normal) * overbounce

	if backoff >= 0:
		return

	var change := normal * backoff

	self.velocity -= change

	var adjust := self.velocity.dot(normal)

	if adjust < 0.0:
		self.velocity -= normal * adjust


func is_surface_too_steep(normal: Vector3) -> bool:
	return normal.angle_to(Vector3.UP) > self.floor_max_angle


func _handle_air_physics(delta: float) -> void:
	self.velocity.y -= ProjectSettings.get_setting(
		"physics/3d/default_gravity"
	) * delta

	var cur_speed_in_wish_dir = self.velocity.dot(wish_dir)

	var capped_speed = min(
		(air_move_speed * wish_dir).length(),
		air_cap
	)

	var add_speed_till_cap = capped_speed - cur_speed_in_wish_dir

	if add_speed_till_cap > 0:
		var accel_speed = air_accel * air_move_speed * delta

		accel_speed = min(accel_speed, add_speed_till_cap)

		self.velocity += accel_speed * wish_dir

	if is_on_wall():
		var wall_normal = get_wall_normal()

		var is_wall_vertical = abs(wall_normal.dot(Vector3.UP)) < 0.1

		if is_surface_too_steep(wall_normal) and not is_wall_vertical:
			self.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		else:
			self.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

		clip_velocity(wall_normal, 1, delta)


# --------------------------------------------------
# GROUND MOVEMENT
# --------------------------------------------------

func _handle_ground_physics(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)

	# Friction
	var speed := horizontal.length()
	if speed > 0.0:
		var drop := maxf(speed, ground_decel) * ground_friction * delta
		horizontal *= maxf(speed - drop, 0.0) / speed

	# Separate the input's direction from how far it's pushed.
	var input_strength := minf(wish_dir.length(), 1.0)

	if input_strength > 0.0:
		var direction := wish_dir.normalized()
		var wish_speed := get_move_speed() * input_strength

		# Acceleration may not push total speed above this. Using the current
		# speed when it's higher keeps momentum from bhops and sprinting.
		var speed_limit := maxf(horizontal.length(), wish_speed)

		var add_speed := wish_speed - horizontal.dot(direction)
		if add_speed > 0.0:
			var accel := crouch_ground_accel if is_crouched else ground_accel
			horizontal += direction * minf(accel * delta * wish_speed, add_speed)
			horizontal = horizontal.limit_length(speed_limit)

	velocity.x = horizontal.x
	velocity.z = horizontal.z

	_headbob_effect(delta)


# --------------------------------------------------
# STAMINA
# --------------------------------------------------

var stamina := max_stamina
var current_timeout := 0.0


func in_timeout() -> bool:
	return current_timeout > 0


func _handle_stamina(delta: float) -> void:
	if (
		Input.is_action_pressed("sprint") or not is_on_floor()
	) and not in_timeout():
		stamina -= delta
		stamina = maxf(stamina, 0.0)

		if stamina == 0 and current_timeout <= 0:
			play_voice(breath_run_audio, Voice.BREATH)
			current_timeout = stamina_timeout

	else:
		if in_timeout():
			current_timeout -= delta

		var base_mult := 2.0 if is_crouched else 1.0
		stamina += delta * stamina_gain_mult * base_mult
		stamina = minf(max_stamina, stamina)


# --------------------------------------------------
# PHYSICS PROCESS
# --------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_on_floor():
		_last_frame_was_on_floor = Engine.get_physics_frames()

	_track_get_up()

	var locked := controls_locked

	var footstep_start_position := global_position
	_update_camera()

	var input_dir = Input.get_vector(
		"left",
		"right",
		"up",
		"down"
	)

	# No movement input while knocked down or getting up.
	if locked:
		input_dir = Vector2.ZERO
		velocity.x = 0.0
		velocity.z = 0.0

	wish_dir = self.global_transform.basis * Vector3(
		input_dir.x,
		0.0,
		input_dir.y
	)

	cam_aligned_wish_dir = get_active_camera().global_transform.basis * Vector3(
		input_dir.x,
		0.0,
		input_dir.y
	)

	if camera_style == CameraStyle.THIRD_PERSON_FREE_LOOK:
		wish_dir = %ThirdPersonOrbitCamYaw.global_transform.basis * Vector3(
			input_dir.x,
			0.0,
			input_dir.y
		)

	_handle_crouch(delta)
	_handle_stamina(delta)

	var no_clipped := _handle_noclip(delta)
	var climbed_ladder := false if locked else _handle_ladder_physics()
	var swam := false

	if not no_clipped and not climbed_ladder:
		swam = _handle_water_physics(delta)
		if not swam:
			if is_on_floor() or _snapped_to_stairs_last_frame:
				if jump_enabled and not locked and (
					Input.is_action_just_pressed("jump")
					or (auto_bhop and Input.is_action_pressed("jump"))
				):
					self.velocity.y = jump_velocity
					# Don't accumulate footstep distance when jumping.
					reset_footstep_tracking()

				_handle_ground_physics(delta)
			else:
				_handle_air_physics(delta)

		if not _snap_up_stairs_check(delta):
			_push_away_rigid_bodies()
			move_and_slide()
			_snap_down_to_stairs_check()

	var special := swam or no_clipped or climbed_ladder
	_handle_footsteps(delta, footstep_start_position, special)
	_slide_camera_smooth_back_to_origin(delta)
