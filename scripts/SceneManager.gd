extends Node

const MAIN_MENU := "" #res://scenes/main_menu.tscn"

var levels: Array[String] = [
]
var current_level := 0

func start_game() -> void:
	current_level = 0
	_load_level()

func next_level() -> void:
	current_level += 1
	if current_level >= levels.size():
		go_to_main_menu()
	else:
		_load_level()

func restart_level() -> void:
	_load_level()

func go_to_main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU)

func _load_level() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(levels[current_level])
