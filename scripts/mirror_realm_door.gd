extends Node3D

@export_file("*.tscn") var target_level := ""
@export var prompt := "Are you sure you want to enter this realm?"
@export var tile := 0

@onready var interactable: InteractableComponent = $StaticBody3D/InteractableComponent


func _ready() -> void:
	interactable.interacted.connect(_on_interact)


func _process(_delta: float) -> void:
	# The component fills this dictionary while a player is looking at the door
	# and clears it about a frame after they look away.
	if not interactable.characters_hovering.is_empty():
		InteractionUi.show_hint("interact")


func _on_interact() -> void:
	print("showing prompt")
	InteractionUi.ask_enter(target_level, prompt, tile)
