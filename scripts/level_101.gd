extends Node3D

@export var player: CharacterBody3D

@onready var bgm_player : AudioStreamPlayer = $BGMPlayer
@onready var enter_level_player := $EnterLevelPlayer

@export_file("*.wav") var outdoors_track: String

@onready var current_player: AudioStreamPlayer = enter_level_player

var _looping: AudioStream = null

func crossfade_to(track: AudioStream) -> void:
	var next_player := bgm_player

	next_player.stream = track
	next_player.volume_db = -80.0
	next_player.play()

	var time_current := current_player.stream.get_length()
	var fade_time := time_current + 2.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(enter_level_player, "volume_db", -80.0, fade_time)
	tween.tween_property(next_player, "volume_db", 0.0, fade_time)
	
	_looping = track
	current_player = bgm_player

func _loop_looping_track():
	if _looping != null:
		bgm_player.stream = _looping
		bgm_player.play()
		
func _ready() -> void:
	var track := load(outdoors_track)
	crossfade_to(track)
	bgm_player.finished.connect(_loop_looping_track)
	player.play_stand_anim()
