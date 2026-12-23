extends Control

@onready var play_button := %Play
@onready var quit_button := %Quit
@onready var dev_area_button := %DevArea
@onready var vbox : VBoxContainer = %VBoxContainer

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	dev_area_button.pressed.connect(_on_dev_pressed)
	
	for level in SceneManager.levels:
		var btn := Button.new()
		btn.text = level
		btn.pressed.connect(func(): _on_level_pressed(level))
		vbox.add_child(btn)
		
func _on_level_pressed(level: String):
	SceneManager.go_to_level(level)

func _on_play_pressed() -> void:
	SceneManager.start_game()

func _on_quit_pressed() -> void:
	get_tree().quit()
	
func _on_dev_pressed() -> void:
	SceneManager.go_to_dev_area()
