extends Control

const INTRO_ANIM := &"default"
const DEFAULT_ENEMY_ANIM := &"STSpirit"

@export var enabled := false
@export var player : FPSController
@export var camera_manager : CameraManager
@export var show_crosshair : bool = true

@export_group("Fear Effects")
@export var fear_detector : ProximityDetector
@export var fear_vignette : CanvasItem
@export var fear_audio : AudioStreamPlayer

@export_group("Clue Effects")
@export var clue_detector : ProximityDetector
@export var clue_vignette : CanvasItem
@export var clue_audio : AudioStreamPlayer

@export_group("Effect Tuning")
@export var rise_speed := 3.0
@export var fall_speed := 1.0
@export var fear_pitch_range := Vector2(0.9, 1.3)
@export var clue_pitch_range := Vector2(1.0, 1.0)
# Fear fully suppresses the clue effect once fear reaches 1.0 / this value.
# 2.0 = clue is gone at 50% fear. 1.0 = gentler blend.
@export var fear_override_strength := 2.0

@export_group("Banish Sprite")
# Distance from the top edge of the screen, in pixels.
@export var sprite_top_margin := 24.0
# Sprite height as a fraction of screen height (0.2 = 20%). 0 keeps the sprite's own scale.
@export_range(0.0, 1.0) var sprite_screen_height_ratio := 0.0
@export var hide_after_sequence := true

@onready var banished_player : AudioStreamPlayer = $BanishedSpiritAudioPlayer
@onready var banished_sprite : AnimatedSprite2D = $BanishedAnimatedSprite

# Enemy id -> animation to play after the intro animation.
var enemyAnim: Dictionary[String, String] = {
	"": "STSpirit",
}

var _banish_sequence_id := 0
var _fear: Effect
var _clue: Effect


func _ready() -> void:
	PlayerEvents.banished.connect(_on_spirit_banished)
	get_viewport().size_changed.connect(_layout_banished_sprite)

	banished_sprite.visible = false
	_layout_banished_sprite()

	_fear = Effect.new()
	_fear.vignette = fear_vignette
	_fear.audio = fear_audio
	_fear.pitch_range = fear_pitch_range

	_clue = Effect.new()
	_clue.vignette = clue_vignette
	_clue.audio = clue_audio
	_clue.pitch_range = clue_pitch_range

	# Make sure both vignettes start fully transparent.
	for vignette in [fear_vignette, clue_vignette]:
		if vignette:
			vignette.visible = true
	_fear.update(0.0, 0.0, rise_speed, fall_speed)
	_clue.update(0.0, 0.0, rise_speed, fall_speed)


func _process(delta: float) -> void:
	_update_proximity_effects(delta)


# --------------------------------------------------
# PROXIMITY EFFECTS
# --------------------------------------------------

func _update_proximity_effects(delta: float) -> void:
	var fear_target := fear_detector.intensity if fear_detector else 0.0
	var clue_target := clue_detector.intensity if clue_detector else 0.0

	_fear.update(fear_target, delta, rise_speed, fall_speed)

	# Fear overrides clue. Using the smoothed fear level makes the handoff a crossfade.
	clue_target *= 1.0 - clampf(_fear.level * fear_override_strength, 0.0, 1.0)
	_clue.update(clue_target, delta, rise_speed, fall_speed)


# --------------------------------------------------
# BANISH SEQUENCE
# --------------------------------------------------

func _on_spirit_banished(enemy_id: String) -> void:
	_play_banish_sequence(enemy_id)


# Intro animation -> enemy specific animation -> hide.
# Both animations must have looping off, or animation_finished never fires.
func _play_banish_sequence(enemy_id: String) -> void:
	# If another banish starts mid-sequence, the older sequence stops itself.
	_banish_sequence_id += 1
	var my_id := _banish_sequence_id

	banished_sprite.visible = true
	banished_player.play()

	_play_sprite_animation(INTRO_ANIM)
	await banished_sprite.animation_finished
	if my_id != _banish_sequence_id:
		return

	_play_sprite_animation(enemyAnim.get(enemy_id, DEFAULT_ENEMY_ANIM))
	await banished_sprite.animation_finished
	if my_id != _banish_sequence_id:
		return

	if hide_after_sequence:
		banished_sprite.visible = false


func _play_sprite_animation(anim: StringName) -> void:
	banished_sprite.play(anim)
	# Animations can have different frame sizes, so re-center for each one.
	_layout_banished_sprite()


# --------------------------------------------------
# SPRITE LAYOUT
# --------------------------------------------------

# Centers the sprite horizontally at the top of the screen.
func _layout_banished_sprite() -> void:
	if not is_node_ready():
		return

	var frames := banished_sprite.sprite_frames
	if frames == null:
		return

	var tex := frames.get_frame_texture(banished_sprite.animation, banished_sprite.frame)
	if tex == null:
		return

	var screen := get_viewport_rect().size

	if sprite_screen_height_ratio > 0.0:
		banished_sprite.scale = Vector2.ONE * (
			screen.y * sprite_screen_height_ratio / float(tex.get_height())
		)

	var tex_size := tex.get_size() * banished_sprite.scale
	var pos := Vector2(screen.x * 0.5, sprite_top_margin)

	if banished_sprite.centered:
		pos.y += tex_size.y * 0.5
	else:
		pos.x -= tex_size.x * 0.5

	banished_sprite.global_position = pos
