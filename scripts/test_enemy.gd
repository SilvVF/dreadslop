class_name ChaserEnemy
extends CharacterBody3D
 
enum State { CHASE, WINDUP, CHARGE_MISS, STRIKE, RECOVERY, ANIMATED, CHARGE }
 
@export var target: FPSController
@export var attack_component: KnockdownAttackComponent
@export var banish_component: BanishableComponent
# Prints what the enemy is doing so you can see where an attack stalls.
@export var debug_prints := true
 
@export_group("Movement")
@export var move_speed := 3.0
# Hold position while the player is knocked down, getting up, or in the
# grace window after getting up.
@export var wait_while_player_down := true
 
@export_group("Attack Timing")
# false: windup / strike / recovery timers below drive the hitbox.
# true: the attack animation drives it through Call Method tracks that call
#       enable_hitbox() and disable_hitbox() on the attack component.
@export var use_animation_events := false
@export var animation_player: AnimationPlayer
@export var attack_animation: StringName = &"attack"
# Time before the hit lands.
@export var windup_time := 0.4
# How long the hitbox stays active.
@export var strike_time := 0.2
# Time the enemy stands still after the strike.
@export var recovery_time := 0.6
 
var _state := State.CHASE
var _state_time := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
 
func take_damage(damage: int) -> void:
	banish_component.take_damage(damage)


func _ready() -> void:
	if target == null:
		target = get_tree().get_first_node_in_group("player") as FPSController

	if target == null:
		push_warning("ChaserEnemy: no target. Assign it or add the player to the 'player' group.")
	if attack_component == null:
		push_warning("ChaserEnemy: attack_component is not assigned, so this enemy will never attack.")
 
	if animation_player:
		animation_player.animation_finished.connect(_on_animation_finished)
 
 
func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
 
	if target == null:
		_stop()
		move_and_slide()
		return
 
	_state_time += delta
 
	match _state:
		State.CHASE:
			_process_chase()
			if _state_time >= 10.0:
				_enter(State.CHARGE)
 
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
		
		State.CHARGE_MISS:
			velocity.move_toward(Vector3.ZERO, charge_speed * delta) 
			if _state_time >= recovery_time:
				attack_component.disable_hitbox()
				_enter(State.CHASE)
		State.RECOVERY:
			_stop()
			if _state_time >= recovery_time:
				_enter(State.CHARGE)
 
		State.ANIMATED:
			# The animation's Call Method track opens and closes the hitbox.
			_stop()
		
		State.CHARGE:
			var done := _process_charge()
			if done:
				charge_direction = Vector3.ZERO
				_enter(State.CHARGE_MISS)
				
 
	move_and_slide()
 
 
# --------------------------------------------------
# CHASE
# --------------------------------------------------

var charge_speed := 15.0
var charge_direction := Vector3.ZERO
func _redirect_charge_to_player() -> void:
	var r: Vector3 = target.global_position - global_position
	r.y = 0.0

	var target_v: Vector3 = target.velocity
	target_v.y = 0.0

	var t := intercept_time(r, target_v, charge_speed)
	var aim_offset := r
	if t > 0.0:
		aim_offset = r + target_v * t

	if not aim_offset.is_zero_approx():
		charge_direction = aim_offset.normalized()

func _process_charge() -> bool:
	if wait_while_player_down and not target.can_be_knocked_down():
		return true
	
	if charge_direction == Vector3.ZERO:
		_redirect_charge_to_player()
	
	velocity.x = charge_direction.x * charge_speed
	velocity.z = charge_direction.z * charge_speed
	velocity.y = 0.0
	var to_target := target.global_position - global_position
	to_target.y = 0.0
 
	# No attack range: the enemy keeps walking until its hitbox touches the player.
	var touching := attack_component != null and attack_component.is_target_in_hitbox()

	if touching:
		attack_component.enable_hitbox()
		if attack_component and attack_component.can_attack():
			attack_component.start_attack()
			
		elif debug_prints and Engine.get_physics_frames() % 60 == 0:
			print("ChaserEnemy: touching player, waiting (cooldown or banished)")
		return true

	if to_target.dot(charge_direction) <= 0.0:
		return true
	return false

func intercept_time(r: Vector3, target_v: Vector3, sp: float) -> float:
	var a := target_v.dot(target_v) - sp * sp
	var b := 2.0 * r.dot(target_v)
	var c := r.dot(r)

	if absf(a) < 0.0001:
		if absf(b) < 0.0001:
			return -1.0
		var t := -c / b
		return t if t > 0.0 else -1.0

	var discriminant := b * b - 4.0 * a * c
	if discriminant < 0.0:
		return -1.0 # No intercept with these speeds and velocities.

	var root := sqrt(discriminant)
	var t1 := (-b - root) / (2.0 * a)
	var t2 := (-b + root) / (2.0 * a)

	if t1 > 0.0 and t2 > 0.0:
		return minf(t1, t2)
	if t1 > 0.0:
		return t1
	if t2 > 0.0:
		return t2
	return -1.0

func _process_chase() -> void:
	if wait_while_player_down and not target.can_be_knocked_down():
		_stop()
		return
 
	var to_target := _flat_vector_to_target()
	var dist := to_target.length()
 
	# No attack range: the enemy keeps walking until its hitbox touches the player.
	var touching := attack_component != null and attack_component.is_target_in_hitbox()

	if touching or dist < 0.001:
		_stop()
		_face(to_target)
 
		if attack_component and attack_component.can_attack():
			_begin_attack()
		elif debug_prints and Engine.get_physics_frames() % 60 == 0:
			print("ChaserEnemy: touching player, waiting (cooldown or banished)")
		return
 
	var dir := to_target / dist
	velocity.x = dir.x * move_speed
	velocity.z = dir.z * move_speed
	_face(to_target)
 
 
# --------------------------------------------------
# ATTACK
# --------------------------------------------------
 
func _begin_attack() -> void:
	if debug_prints:
		print("ChaserEnemy: attack begins. enemy at ", global_position,
			" player at ", target.global_position)
	attack_component.debug_target = target
	attack_component.start_attack()
 
	if use_animation_events and animation_player:
		animation_player.play(attack_animation)
		_enter(State.ANIMATED)
		return
 
	# Timer mode. The animation (if any) is only visual here, so line up the
	# animation's impact frame with windup_time.
	if animation_player and animation_player.has_animation(attack_animation):
		animation_player.play(attack_animation)
 
	_enter(State.WINDUP)
 
 
func _on_animation_finished(anim_name: StringName) -> void:
	if _state == State.ANIMATED and anim_name == attack_animation:
		# Safety: make sure the hitbox is closed if the track missed disable_hitbox().
		attack_component.disable_hitbox()
		_enter(State.RECOVERY)
 
 
# --------------------------------------------------
# HELPERS
# --------------------------------------------------
 
func _enter(new_state: State) -> void:
	_state = new_state
	_state_time = 0.0
 
 
func _flat_vector_to_target() -> Vector3:
	var v := target.global_position - global_position
	v.y = 0.0
	return v
 
 
func _face(flat_dir: Vector3) -> void:
	if flat_dir.length() > 0.001:
		look_at(global_position + flat_dir, Vector3.UP)
 
 
func _stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
 
