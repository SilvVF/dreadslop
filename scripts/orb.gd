extends MeshInstance3D

@export var amplitude := 0.5        # how far up and down (meters)
@export var period := 8.0           # seconds per full cycle
@export var cloth: MeshInstance3D   # drag the cloth node here (optional)
@export var cloth_follow := 0.6     # how much the hill rises with the orb

var base_y := 0.0
var t := 0.0

func _ready() -> void:
	base_y = position.y

func _process(delta: float) -> void:
	t += delta
	var s := sin(t * TAU / period)
	position.y = base_y + s * amplitude
	if cloth:
		cloth.set_instance_shader_parameter("orb_lift", s * amplitude * cloth_follow)
