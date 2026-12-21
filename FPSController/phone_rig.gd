extends Node3D
## Attach to the PhoneRig Node3D.

@export var player: FPSController
@export var source_camera: Camera3D
@export var feed_viewport: SubViewport
@export var feed_camera: Camera3D
@export var screen_mesh: MeshInstance3D
@export var screen_surface := 0

@export_group("Screen Orientation")
@export_range(0, 3) var screen_quarter_turns := 1
@export var screen_flip_h := false
@export var screen_flip_v := false

## Swap viewport width and height.
@export var viewport_sideways := false

@export_group("Viewport")
## Aspect ratio based on the phone screen.
@export var viewport_size := Vector2i(1024, 632)

@export_group("Overlay")
@export var screen_overlay: Texture2D
@export_range(0, 1) var overlay_mode := 0
@export_range(0, 3) var overlay_quarter_turns := 0
@export var overlay_flip_h := false
@export var overlay_flip_v := false

@export_group("Phone Animation")
@export var lower_offset := Vector3(0.0, -0.7, 0.15)
@export var raise_speed := 4.0
@export var raised_fov := 60.0

@export var hide_while_raised: Array[Node3D] = []
@export var debug_always_raised := false
@export var show_when_not_raised := false

const OVERLAY_PATH := "res://textures/Texture2D/00_linda_3rd_phone_screen_a.png"

const SCREEN_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D feed : source_color, filter_linear;
uniform int quarter_turns = 1;
uniform bool flip_h = false;
uniform bool flip_v = false;

uniform sampler2D overlay : source_color, filter_linear;
uniform bool use_overlay = false;
uniform int overlay_mode = 0;
uniform int overlay_turns = 0;
uniform bool overlay_fh = false;
uniform bool overlay_fv = false;

vec2 orient(vec2 uv, int turns, bool fh, bool fv) {
	if (turns == 1) {
		uv = vec2(1.0 - uv.y, uv.x);
	} else if (turns == 2) {
		uv = vec2(1.0 - uv.x, 1.0 - uv.y);
	} else if (turns == 3) {
		uv = vec2(uv.y, 1.0 - uv.x);
	}

	if (fh) {
		uv.x = 1.0 - uv.x;
	}

	if (fv) {
		uv.y = 1.0 - uv.y;
	}

	return uv;
}

void fragment() {
	vec3 col = texture(
		feed,
		orient(UV, quarter_turns, flip_h, flip_v)
	).rgb;

	if (use_overlay) {
		vec4 o = texture(
			overlay,
			orient(UV, overlay_turns, overlay_fh, overlay_fv)
		);

		if (overlay_mode == 0) {
			col = mix(col, o.rgb, o.a);
		} else {
			col += o.rgb;
		}
	}

	ALBEDO = col;
}
"""

var _raised_pos := Vector3.ZERO
var _base_fov := 75.0
var _t := 0.0


func _ready() -> void:
	if player == null or source_camera == null \
			or feed_viewport == null or feed_camera == null \
			or screen_mesh == null:
		push_error("PhoneRig: Assign all required nodes in the Inspector.")
		set_process(false)
		return

	if not player.has_method("is_phone_raised"):
		push_error("PhoneRig: Add is_phone_raised() to FPSController.")
		set_process(false)
		return

	_raised_pos = position
	_base_fov = source_camera.fov

	_configure_viewport()

	feed_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	feed_camera.set_cull_mask_value(9, false)
	feed_camera.set_cull_mask_value(2, false)
	
	feed_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

	if screen_overlay == null and ResourceLoader.exists(OVERLAY_PATH):
		screen_overlay = load(OVERLAY_PATH)

	var shader := Shader.new()
	shader.code = SCREEN_SHADER_CODE

	var mat := ShaderMaterial.new()
	mat.shader = shader

	mat.set_shader_parameter("feed", feed_viewport.get_texture())
	mat.set_shader_parameter("quarter_turns", screen_quarter_turns)
	mat.set_shader_parameter("flip_h", screen_flip_h)
	mat.set_shader_parameter("flip_v", screen_flip_v)

	if screen_overlay != null:
		mat.set_shader_parameter("overlay", screen_overlay)
		mat.set_shader_parameter("use_overlay", true)
		mat.set_shader_parameter("overlay_mode", overlay_mode)
		mat.set_shader_parameter("overlay_turns", overlay_quarter_turns)
		mat.set_shader_parameter("overlay_fh", overlay_flip_h)
		mat.set_shader_parameter("overlay_fv", overlay_flip_v)

	screen_mesh.set_surface_override_material(screen_surface, mat)

	position = _raised_pos + lower_offset
	visible = false


func _configure_viewport() -> void:
	var final_size := viewport_size

	# Swap dimensions for sideways viewport orientation.
	if viewport_sideways:
		final_size = Vector2i(
			viewport_size.y,
			viewport_size.x
		)

	feed_viewport.size = final_size

	print(
		"PhoneRig viewport: ",
		final_size.x,
		" x ",
		final_size.y
	)


func _process(delta: float) -> void:
	var show_feed := !player.is_phone_raised() if show_when_not_raised else player.is_phone_raised()
	var raised := debug_always_raised or show_feed

	_t = move_toward(
		_t,
		1.0 if raised else 0.0,
		raise_speed * delta
	)

	var s := smoothstep(0.0, 1.0, _t)

	position = (_raised_pos + lower_offset).lerp(_raised_pos, s)
	visible = _t > 0.0

	source_camera.fov = lerpf(_base_fov, raised_fov, s)

	for n in hide_while_raised:
		if is_instance_valid(n):
			n.visible = _t <= 0.0

	if _t > 0.5:
		feed_camera.global_transform = source_camera.global_transform
		feed_camera.fov = raised_fov
		feed_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		feed_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
