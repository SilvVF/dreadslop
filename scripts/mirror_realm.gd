extends Node3D

@onready var bgm_player := $BGMPlayer
@onready var enter_level_player := $EnterLevelPlayer
@onready var reveal_sprite : AnimatedSprite2D = %RevealAnimatedSprite
@onready var overlay : Control = %Overlay

func _ready() -> void:
	enter_level_player.finished.connect(_start_bgm)
	reveal_sprite.stop()
	reveal_sprite.visible = false


func _start_bgm() -> void:
	bgm_player.play()
	
func _layout_reveal_sprite() -> void:
	if not is_node_ready():
		return

	var frames := reveal_sprite.sprite_frames
	if frames == null:
		return

	var tex := frames.get_frame_texture(reveal_sprite.animation, reveal_sprite.frame)
	if tex == null:
		return

	var screen := overlay.get_viewport_rect().size
	reveal_sprite.scale = Vector2.ONE * (
		screen.y * 0.5 / float(tex.get_height())
	)

	var tex_size := tex.get_size() * reveal_sprite.scale
	var pos := Vector2(screen.x * 0.5, 0)

	if reveal_sprite.centered:
		pos.y += tex_size.y * 0.5
	else:
		pos.x -= tex_size.x * 0.5

	reveal_sprite.global_position = pos
