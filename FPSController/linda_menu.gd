extends Control

@export var linda : FPSController
@onready var root := %LindaMenu
@onready var resume_btn := %ResumeBtn
@onready var main_menu_btn := %MainMenuBtn

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	resume_btn.pressed.connect(unpause)
	main_menu_btn.pressed.connect(func(): SceneManager.go_to_main_menu())
	root.visible = false	


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
	
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if not unpause():
			get_tree().paused = true
			root.visible = true
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			
func unpause() -> bool:
	if get_tree().paused:
		get_tree().paused = false
		root.visible = false
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		return true
	return false
