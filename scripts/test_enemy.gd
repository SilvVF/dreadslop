class_name ChaserEnemy
extends CharacterBody3D

enum State { CHASE, WINDUP, STRIKE, RECOVERY, ANIMATED, CHARGE, CHARGE_MISS }

# State names inside the AnimationTree's state machine:
# "walk" (idle -> walk), "run" (idle -> run), "mutant_roar", "attack" (optional)
const ANIM_ROAR := &"mutant_roar"
const ANIM_ATTACK := &"attack"

const PARAM_PLAYBACK := "parameters/StateMachine/playback"
const PARAM_WALK_BLEND := "parameters/StateMachine/walk/blend_position"
const PARAM_RUN_BLEND := "parameters/StateMachine/run/blend_position"

@export var target: FPSController
@export var attack_component: KnockdownAttackComponent
@export var banish_component: BanishableComponent
# Prints what the enemy is doing so you can see where an attack stalls.
@export var debug_prints := true

@export_group("Movement")
@export var move_speed := 3.0
@export var charge_speed := 15.0
# How fast the enemy brakes after a missed charge (m/s per second).
@export var charge_brake := 15.0
# How long the enemy chases before it charges.
@export var chase_time := 10.0
# Hold position while the player is knocked down, getting up, or in the
# grace window after getting up.
@export var wait_while_player_down := true

@export_group("Attack Timing")
# false: windup / strike / recovery timers drive the hitbox.
# true: the attack animation drives it through Call Method tracks that call
#       enable_hitbox() and disable_hitbox() on the attack component.
@export var use_animation_events := false
# Time before the hit lands.
@export var windup_time := 0.4
# How long the hitbox stays active.
@export var strike_time := 0.2
# Time the enemy waits after a missed charge. Also the fallback recovery time
# if the roar clip can't be found.
@export var recovery_time := 5.4

# Set by the state code, then used to pick the animation.
@export_group("Animation Flags")
@export var is_charging := false
@export var is_chasing := false
@export var is_recovering := false
@export var is_attacking := false  # only needed with an "attack" state

@export_group("Animation")
@export var animation_tree: AnimationTree
# Name of the clip inside the "attack" node.
@export var attack_animation: StringName = &"attack"
# How fast the blend positions move (units per second).
@export var blend_speed := 6.0

var _state := State.RECOVERY
var _state_time := 0.0
var _roar_length := 0.0  # read from the roar clip
var _charge_direction := Vector3.ZERO
var _state_machine: AnimationNodeStateMachine
var _playback: AnimationNodeStateMachinePlayback
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	if target == null:
		target = get_tree().get_first_node_in_group("player") as FPSController

	if target == null:
		push_warning("ChaserEnemy: no target. Assign it or add the player to the 'player' group.")
	if attack_component == null:
		push_warning("ChaserEnemy: attack_component is not assigned, so this enemy will never attack.")

	if animation_tree == null:
		push_warning("ChaserEnemy: animation_tree is not assigned.")
		return

	_setup_animation_tree()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if target == null:
		_stop()
	else:
		_state_time += delta
		_update_state(delta)

	move_and_slide()
	_update_blend_positions(delta)
	_update_animation()


func take_damage(damage: int) -> void:
	if banish_component:
		banish_component.take_damage(damage)


func _setup_animation_tree() -> void:
	animation_tree.active = true

	var root: AnimationNode = animation_tree.tree_root
	_state_machine = root.get_node(&"StateMachine") as AnimationNodeStateMachine
	_playback = animation_tree.get(PARAM_PLAYBACK)

	if _state_machine == null or _playback == null:
		push_error("ChaserEnemy: no state machine at StateMachine/ in the AnimationTree.")
		_playback = null
		animation_tree = null
		return

	_read_roar_length()

	for state_name in [&"walk", &"run"]:
		if not _state_machine.has_node(state_name):
			push_error("ChaserEnemy: state machine has no state named '%s'." % state_name)

	animation_tree.animation_finished.connect(_on_animation_finished)
	_playback.start(ANIM_ROAR)
	_update_animation_flags()


func _read_roar_length() -> void:
	var roar: AnimationNodeAnimation
	if _state_machine.has_node(ANIM_ROAR):
		roar = _state_machine.get_node(ANIM_ROAR) as AnimationNodeAnimation
	var player := animation_tree.get_node_or_null(animation_tree.anim_player) as AnimationPlayer

	if roar and player and player.has_animation(roar.animation):
		_roar_length = player.get_animation(roar.animation).length
	else:
		push_warning("ChaserEnemy: roar clip not found, using recovery_time.")


# --------------------------------------------------
# STATES
# --------------------------------------------------

func _update_state(delta: float) -> void:
	match _state:
		State.CHASE:
			_process_chase()

		State.WINDUP:
			_stop()
			_face(_flat_vector_to_target())
			if _state_time >= windup_time:
				_enter(State.STRIKE)
				attack_component.enable_hitbox()

		State.STRIKE:
			_stop()
			if _state_time >= strike_time:
				attack_component.disable_hitbox()
				_enter(State.RECOVERY)

		State.ANIMATED:
			# The animation's Call Method track opens and closes the hitbox.
			_stop()

		State.RECOVERY:
			_stop()
			var duration := _roar_length if _roar_length > 0.0 else recovery_time
			if _state_time >= duration:
				_enter(State.CHARGE)

		State.CHARGE:
			_process_charge()

		State.CHARGE_MISS:
			velocity.x = move_toward(velocity.x, 0.0, charge_brake * delta)
			velocity.z = move_toward(velocity.z, 0.0, charge_brake * delta)
			if _state_time >= recovery_time:
				_enter(State.CHASE)


# Every state change goes through here, so animations are picked in one place.
func _enter(new_state: State) -> void:
	_state = new_state
	_state_time = 0.0

	if new_state == State.CHARGE:
		_aim_charge()
	_update_animation_flags()


func _process_chase() -> void:
	if _player_is_down():
		_stop()
	else:
		var to_target := _flat_vector_to_target()
		var distance := to_target.length()
		_face(to_target)

		# No attack range: keep walking until the hitbox touches the player.
		if _is_touching_target() or distance < 0.001:
			_stop()
			if attack_component and attack_component.can_attack():
				_begin_attack()
				return
			_print_waiting()
		else:
			var direction := to_target / distance
			velocity.x = direction.x * move_speed
			velocity.z = direction.z * move_speed

	if _state_time >= chase_time:
		_enter(State.CHARGE)


func _process_charge() -> void:
	if _player_is_down():
		_enter(State.CHARGE_MISS)
		return

	velocity.x = _charge_direction.x * charge_speed
	velocity.z = _charge_direction.z * charge_speed

	if _is_touching_target():
		if attack_component.can_attack():
			attack_component.enable_hitbox()
			attack_component.start_attack()
			_enter(State.STRIKE)
		else:
			_print_waiting()
			_enter(State.CHARGE_MISS)
	elif _flat_vector_to_target().dot(_charge_direction) <= 0.0:
		# Ran past the player.
		_enter(State.CHARGE_MISS)


# Locks in a direction that leads the player's current movement.
func _aim_charge() -> void:
	var to_target := _flat_vector_to_target()
	var target_velocity := target.velocity
	target_velocity.y = 0.0

	var aim := to_target
	var time := _intercept_time(to_target, target_velocity, charge_speed)
	if time > 0.0:
		aim += target_velocity * time

	_charge_direction = aim.normalized()
	_face(_charge_direction)


# --------------------------------------------------
# ATTACK
# --------------------------------------------------

func _begin_attack() -> void:
	if debug_prints:
		print("ChaserEnemy: attack begins. enemy at ", global_position,
			" player at ", target.global_position)
	attack_component.debug_target = target
	attack_component.start_attack()

	if use_animation_events and _has_anim_state(ANIM_ATTACK):
		_enter(State.ANIMATED)
	else:
		# Line up the animation's impact frame with windup_time.
		_enter(State.WINDUP)


func _on_animation_finished(anim_name: StringName) -> void:
	if _state == State.ANIMATED and anim_name == attack_animation:
		# Safety: close the hitbox if the track missed disable_hitbox().
		attack_component.disable_hitbox()
		_enter(State.RECOVERY)


# --------------------------------------------------
# ANIMATION
# --------------------------------------------------

func _update_animation_flags() -> void:
	is_chasing = _state == State.CHASE
	is_charging = _state in [State.CHARGE, State.CHARGE_MISS]
	is_recovering = _state == State.RECOVERY
	is_attacking = _state in [State.WINDUP, State.STRIKE, State.ANIMATED]


# Runs every physics frame so the animation can't get stuck on an old state.
func _update_animation() -> void:
	if _playback == null:
		return

	var wanted := &""
	if is_recovering:
		wanted = ANIM_ROAR
	elif is_charging:
		wanted = &"run"
	elif is_chasing:
		wanted = &"walk"
	elif is_attacking:
		wanted = ANIM_ATTACK if _has_anim_state(ANIM_ATTACK) else &"walk"

	if wanted == &"" or _playback.get_current_node() == wanted:
		return

	if _playback.is_playing():
		_playback.travel(wanted)
	else:
		_playback.start(wanted)


func _has_anim_state(anim_state: StringName) -> bool:
	return _state_machine != null and _state_machine.has_node(anim_state)


func _update_blend_positions(delta: float) -> void:
	if animation_tree == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	_blend_toward(PARAM_WALK_BLEND, speed / move_speed, delta)
	_blend_toward(PARAM_RUN_BLEND, speed / charge_speed, delta)


func _blend_toward(param: String, value: float, delta: float) -> void:
	var current: float = animation_tree.get(param)
	var goal := clampf(value, 0.0, 1.0)
	animation_tree.set(param, move_toward(current, goal, blend_speed * delta))


# --------------------------------------------------
# HELPERS
# --------------------------------------------------

func _player_is_down() -> bool:
	return wait_while_player_down and not target.can_be_knocked_down()


func _is_touching_target() -> bool:
	return attack_component != null and attack_component.is_target_in_hitbox()


func _print_waiting() -> void:
	if debug_prints and Engine.get_physics_frames() % 60 == 0:
		print("ChaserEnemy: touching player, waiting (cooldown or banished)")


# Time until a charger moving at `speed` can meet the target, or -1 if never.
func _intercept_time(offset: Vector3, target_velocity: Vector3, speed: float) -> float:
	var a := target_velocity.length_squared() - speed * speed
	var b := 2.0 * offset.dot(target_velocity)
	var c := offset.length_squared()

	if absf(a) < 0.0001:
		if absf(b) < 0.0001:
			return -1.0
		var t := -c / b
		return t if t > 0.0 else -1.0

	var discriminant := b * b - 4.0 * a * c
	if discriminant < 0.0:
		return -1.0

	var root := sqrt(discriminant)
	var t1 := (-b - root) / (2.0 * a)
	var t2 := (-b + root) / (2.0 * a)

	if t1 > 0.0 and t2 > 0.0:
		return minf(t1, t2)
	var latest := maxf(t1, t2)
	return latest if latest > 0.0 else -1.0


func _flat_vector_to_target() -> Vector3:
	var v := target.global_position - global_position
	v.y = 0.0
	return v


func _face(flat_direction: Vector3) -> void:
	# look_at() errors on a zero-length direction.
	if not flat_direction.is_zero_approx():
		look_at(global_position + flat_direction, Vector3.UP)


func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
