extends Node

const MAIN_MENU := "res://levels/main_menu.tscn"

const MIRROR_REALM := "res://levels/MirrorRealm.tscn"
const DEV_AREA := "res://levels/StarterScene.tscn"

var levels: Array[String] = [
	"res://levels/limbo.tscn",
	"res://levels/MirrorRealm.tscn",
	"res://levels/level_101.tscn"
]
var current_level := 0

func start_game() -> void:
	current_level = 0
	_load_level()

func return_to_mirror_realm() -> void:
	go_to_level(MIRROR_REALM)
	
func go_to_dev_area() -> void:
	go_to_level(DEV_AREA)

func go_to_level(path: String) -> void:
	var i := levels.find(path)
	if i != -1:
		current_level = i
	get_tree().paused = false
	get_tree().change_scene_to_file(path)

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
