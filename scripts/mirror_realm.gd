extends Node3D

@onready var bgm_player := $BGMPlayer
@onready var enter_level_player := $EnterLevelPlayer


func _ready() -> void:
	enter_level_player.finished.connect(_start_bgm)


func _start_bgm() -> void:
	bgm_player.play()
