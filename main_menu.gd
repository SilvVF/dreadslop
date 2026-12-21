extends Control

@onready var play_button := %Play
@onready var quit_button := %Quit
@onready var dev_area_button := %DevArea


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	dev_area_button.pressed.connect(_on_dev_pressed)

func _on_play_pressed() -> void:
	SceneManager.start_game()

func _on_quit_pressed() -> void:
	get_tree().quit()
	
func _on_dev_pressed() -> void:
	SceneManager.go_to_dev_area()
