class_name KnockdownAttackComponent
extends Node

# Emitted once per attack when the hitbox connects with the player.
signal player_hit(player: FPSController)

# A dedicated Area3D (with its own CollisionShape3D) used only for the strike.
# This must NOT be the enemy's body shape. Set its Mask to the player's layer.
@export var hitbox: Area3D
@export var banishable: BanishableComponent
@export var hit_sound: AudioStreamPlayer3D
# Passed to the player and its knocked_down signal. Use the same ids as banishing.
@export var enemy_id := ""
# Prints hitbox state and why a hit was accepted or rejected.
@export var debug_prints := true

@export_group("Attack")
# Chance that a connecting hit knocks the player down (1.0 = always).
@export_range(0.0, 1.0) var knockdown_chance := 1.0
# Minimum seconds between attacks. Check can_attack() before starting one.
@export var attack_cooldown := 2.0
# Optional damage applied on hit. 0 = no damage.
@export var damage := 0.0

# Set by ChaserEnemy when an attack begins. Only used for the debug prints.
var debug_target: Node3D

var _hitbox_active := false
var _has_hit := false
var _next_attack_msec := 0


func _ready() -> void:
	if hitbox == null:
		push_warning("KnockdownAttackComponent: no hitbox assigned.")
		return

	# The component is a plain Node, so an Area3D parented to it has nothing to
	# follow and stays at a fixed spot in the world instead of moving with the enemy.
	if not (hitbox.get_parent() is Node3D):
		push_warning("KnockdownAttackComponent: hitbox parent is '%s', which has no transform, so the hitbox will NOT follow the enemy. Move the hitbox under the enemy's CharacterBody3D." % hitbox.get_parent().name)

	if debug_prints:
		var has_shape := false
		for child in hitbox.get_children():
			if child is CollisionShape3D and child.shape != null and not child.disabled:
				has_shape = true
		if not has_shape:
			push_warning("KnockdownAttackComponent: hitbox has no enabled CollisionShape3D with a shape.")
		print("KnockdownAttackComponent: hitbox mask=", hitbox.collision_mask,
			" (player layer 2 = bit value 2)")

	# The hitbox always listens so the enemy can tell when it is touching the
	# player (see is_target_in_hitbox). Hits only count while _hitbox_active.
	hitbox.monitoring = true
	hitbox.monitorable = false
	hitbox.body_entered.connect(_on_hitbox_body_entered)


# --------------------------------------------------
# API FOR THE ENEMY AI / ANIMATION
# --------------------------------------------------

# True while the hitbox shape overlaps the player. The enemy uses this to
# decide when to stop and attack.
func is_target_in_hitbox() -> bool:
	if hitbox == null:
		return false

	for body in hitbox.get_overlapping_bodies():
		if body is FPSController:
			return true
	return false


# True when the cooldown has passed and the enemy hasn't been banished.
func can_attack() -> bool:
	return Time.get_ticks_msec() >= _next_attack_msec and not _is_banished()


# Call when an attack begins (when you start the attack animation).
func start_attack() -> void:
	_next_attack_msec = Time.get_ticks_msec() + int(attack_cooldown * 1000.0)
	

# Call at the impact frame of the attack animation (Call Method track).
func enable_hitbox() -> void:
	if hitbox == null or _is_banished():
		return

	# A new strike window allows one new hit.
	if not _hitbox_active:
		_has_hit = false

	_hitbox_active = true

	if debug_prints:
		print("KnockdownAttackComponent: hitbox ON at ", hitbox.global_position,
			" parent=", hitbox.get_parent().name)
		_print_player_offset()


# Call a few frames after the impact frame (Call Method track).
func disable_hitbox() -> void:
	_hitbox_active = false



# --------------------------------------------------
# HIT HANDLING
# --------------------------------------------------

# body_entered only fires for bodies that ENTER the area. If the player is
# already standing inside when the strike starts, it never fires, so poll too.
func _physics_process(_delta: float) -> void:
	if not _hitbox_active or _has_hit or hitbox == null:
		return

	var bodies := hitbox.get_overlapping_bodies()
	if debug_prints:
		print("KnockdownAttackComponent: overlaps = ", bodies)

	for body in bodies:
		_try_hit(body)
		if _has_hit:
			break


func _on_hitbox_body_entered(body: Node3D) -> void:
	_try_hit(body)


func _try_hit(body: Node3D) -> void:
	if not _hitbox_active or _has_hit:
		return

	var player: FPSController = body as FPSController
	if player == null:
		if debug_prints:
			print("KnockdownAttackComponent: overlapped ", body.name, " but it is not an FPSController")
		return

	# Ignore the player while they're down, getting up, or in the grace window.
	if _is_banished() or not player.can_be_knocked_down():
		if debug_prints:
			print("KnockdownAttackComponent: hit ignored (banished=", _is_banished(),
				", can_be_knocked_down=", player.can_be_knocked_down(), ")")
		return

	_has_hit = true

	if debug_prints:
		print("KnockdownAttackComponent: PLAYER HIT")

	if hit_sound:
		hit_sound.play()

	player.take_damage(damage)
	player_hit.emit(player)

	if randf() <= knockdown_chance:
		player.knock_down(enemy_id)

# Debug: where is the player relative to the hitbox, in the hitbox's own space?
# The player must land inside the shape's half-size on every axis to be hit.
func _print_player_offset() -> void:
	if debug_target == null:
		print("KnockdownAttackComponent: debug_target not set, cannot print player offset")
		return

	print("KnockdownAttackComponent: Area3D local position=", hitbox.position)
	var local := hitbox.to_local(debug_target.global_position)
	for child in hitbox.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			print("KnockdownAttackComponent: box center (hitbox space)=", child.position,
				" half-size=", child.shape.size * 0.5)
		elif child is CollisionShape3D:
			print("KnockdownAttackComponent: shape is ", child.shape, " at ", child.position)
	print("KnockdownAttackComponent: player origin in hitbox space=", local,
		"  (box must contain this, give or take the player's capsule radius/height)")


func _is_banished() -> bool:
	return banishable != null and banishable.is_banished
