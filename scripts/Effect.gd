class_name Effect
extends RefCounted

var vignette: CanvasItem
var audio: AudioStreamPlayer
var pitch_range := Vector2(1.0, 1.0)
var level := 0.0

func update(target: float, delta: float, rise: float, fall: float) -> void:
	# Rise quickly, fall slowly.
	var speed := rise if target > level else fall
	level = move_toward(level, target, speed * delta)

	_apply_vignette()
	_apply_audio()

func _apply_vignette() -> void:
	if not vignette:
		return

	if vignette.material is ShaderMaterial:
		(vignette.material as ShaderMaterial).set_shader_parameter("intensity", level)
	else:
		vignette.modulate.a = level

func _apply_audio() -> void:
	if not audio:
		return

	if level > 0.01:
		if not audio.playing:
			audio.play()
		audio.volume_db = linear_to_db(level)
		audio.pitch_scale = lerpf(pitch_range.x, pitch_range.y, level)
	elif audio.playing:
		audio.stop()
