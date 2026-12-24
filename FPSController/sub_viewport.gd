extends SubViewport

const WORLDMODEL_LAYER := 2
const VIEWMODEL_LAYER := 9

@export var player_camera: Camera3D
@export var screen: MeshInstance3D
@export var fps_controller: FPSController
@export_range(-180, 180, 90) var camera_roll: float = -90.0

@onready var pov_camera: Camera3D = %PovCamera

func _ready() -> void:
	size = Vector2i(720, 1280) if absf(camera_roll) == 90.0 else Vector2i(1280, 720)
	process_priority = 100  # run after the player has moved
	pov_camera.current = true
	# Keeps the player's FOV on the world's vertical axis when rolled
	pov_camera.keep_aspect = Camera3D.KEEP_WIDTH if absf(camera_roll) == 90.0 else Camera3D.KEEP_HEIGHT

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = get_texture()
	screen.material_override = mat

	screen.layers = 1 << (VIEWMODEL_LAYER - 1)
	pov_camera.set_cull_mask_value(VIEWMODEL_LAYER, false)
	pov_camera.set_cull_mask_value(WORLDMODEL_LAYER, false)

func _process(_delta: float) -> void:
	var raised := fps_controller.is_phone_raised()

	screen.visible = raised
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if raised else SubViewport.UPDATE_DISABLED

	if not raised:
		return

	pov_camera.global_transform = player_camera.global_transform
	pov_camera.rotate_object_local(Vector3.BACK, deg_to_rad(camera_roll))
	pov_camera.fov = player_camera.fov
