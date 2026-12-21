extends CanvasLayer
## Register as an Autoload named "InteractionUI"
## (Project Settings > Globals > Autoload).
##
## - show_hint() draws the key hint ("E") while something is being looked at.
## - ask_enter() opens the CANCEL / OK dialog with a background tile taken from
##   an atlas image, then loads the chosen level.
 
# CHANGE THIS to where your atlas image lives in the project.
const ATLAS_PATH := "res://textures/Texture2D/AtlasConfirmDialog.png"
 
# Atlas layout as fractions of the full image, so it works at any resolution.
# If a tile looks cropped or shows a sliver of its neighbour, nudge these numbers.
const TILE_SIZE := Vector2(0.3325, 0.176)
const COLUMN_X := [0.0, 0.3325, 0.665]
const ROW_Y := [0.117, 0.294, 0.470, 0.647, 0.823]
# Tile index -> (column, row).
#   0-2: left column, top to bottom
#   3-5: fourth row, left to right
#   6-8: fifth row, left to right
const TILES := [
	Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2),
	Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3),
	Vector2i(0, 4), Vector2i(1, 4), Vector2i(2, 4),
]
 
const HINT_FONT_SIZE := 24
const DIALOG_FONT_SIZE := 26
const DIALOG_SIZE := Vector2(760, 408)
 
var _atlas: Texture2D
var _hint_panel: PanelContainer
var _hint_label: Label
var _dialog: Control
var _bg: TextureRect
var _dialog_label: Label
var _ok: Button
var _cancel: Button
 
var _hint_frames := 0
var _pending_scene := ""
 
 
func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS # keep working while the game is paused
	if ResourceLoader.exists(ATLAS_PATH):
		_atlas = load(ATLAS_PATH)
	else:
		push_warning("InteractionUI: atlas not found at %s (using a plain background)." % ATLAS_PATH)
	_build_hint()
	_build_dialog()
 
 
func _process(_delta: float) -> void:
	# The hint stays on only while something keeps calling show_hint() each frame.
	if _hint_frames > 0:
		_hint_frames -= 1
	_hint_panel.visible = _hint_frames > 0 and not _dialog.visible
 
 
func _unhandled_input(event: InputEvent) -> void:
	if _dialog.visible and event.is_action_pressed("ui_cancel"):
		_on_cancel()
		get_viewport().set_input_as_handled()
 
 
# ---------------------------------------------------------------- public API
 
## Call every frame while the player is looking at something interactable.
func show_hint(action: String = "interact") -> void:
	_hint_label.text = _key_text(action)
	_hint_frames = 2
 
 
## Opens the confirmation dialog. OK loads scene_path. tile picks the atlas picture (0-8).
func ask_enter(scene_path: String, message: String = "Are you sure you want to enter this realm?", tile: int = 0) -> void:
	if _dialog.visible:
		return
#	if scene_path.is_empty():
#		push_warning("InteractionUI.ask_enter: this door has no Target Level set.")
#		return
	_pending_scene = scene_path
	_dialog_label.text = message
	_set_background(tile)
	_hint_panel.hide()
	_dialog.show()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ok.grab_focus()
 
 
# ------------------------------------------------------------------ callbacks
 
func _on_ok() -> void:
	var path := _pending_scene
	_close()
	# Use the SceneManager autoload (fade to white) if you have one.
	var mgr := get_node_or_null("/root/SceneManager")
	if mgr and mgr.has_method("go_to"):
		mgr.go_to(path)
	else:
		get_tree().change_scene_to_file(path)
 
 
func _on_cancel() -> void:
	_close()
 
 
func _close() -> void:
	_dialog.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
 
 
# ---------------------------------------------------------------- UI building
 
func _set_background(tile: int) -> void:
	if _atlas == null:
		_bg.texture = null
		return
	tile = clampi(tile, 0, TILES.size() - 1)
	var t: Vector2i = TILES[tile]
	var sz := _atlas.get_size()
	var at := AtlasTexture.new()
	at.atlas = _atlas
	at.region = Rect2(
		Vector2(float(COLUMN_X[t.x]) * sz.x, float(ROW_Y[t.y]) * sz.y),
		Vector2(TILE_SIZE.x * sz.x, TILE_SIZE.y * sz.y))
	_bg.texture = at
 
 
func _build_hint() -> void:
	_hint_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.92, 0.92, 0.92, 0.95)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	_hint_panel.add_theme_stylebox_override("panel", style)
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
 
	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", HINT_FONT_SIZE)
	_hint_label.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	_hint_panel.add_child(_hint_label)
 
	_center(_hint_panel, 0.5, 0.72) # lower middle of the screen
	add_child(_hint_panel)
	_hint_panel.hide()
 
 
func _build_dialog() -> void:
	_dialog = Control.new()
	_dialog.custom_minimum_size = DIALOG_SIZE
	_center(_dialog, 0.5, 0.5)
	add_child(_dialog)
 
	# Plain panel underneath, so the dialog is always visible even without the atlas.
	var fallback := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.08, 0.11, 0.94)
	style.border_color = Color(0.5, 0.33, 0.16)
	style.set_border_width_all(4)
	fallback.add_theme_stylebox_override("panel", style)
	_dialog.add_child(fallback)
	fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 
	# Atlas picture on top of it. Slightly darkened so the text stays readable.
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.modulate = Color(0.8, 0.8, 0.8)
	_dialog.add_child(_bg)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	_dialog.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 40)
	margin.add_child(box)
 
	_dialog_label = Label.new()
	_dialog_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dialog_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_label.add_theme_font_size_override("font_size", DIALOG_FONT_SIZE)
	_dialog_label.add_theme_constant_override("outline_size", 8)
	_dialog_label.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(_dialog_label)
 
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 120)
	box.add_child(row)
 
	_cancel = _make_button("CANCEL")
	_ok = _make_button("OK")
	row.add_child(_cancel)
	row.add_child(_ok)
	_cancel.pressed.connect(_on_cancel)
	_ok.pressed.connect(_on_ok)
 
	_dialog.hide()
 
 
func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_size_override("font_size", DIALOG_FONT_SIZE)
	b.add_theme_constant_override("outline_size", 8)
	b.add_theme_color_override("font_outline_color", Color.BLACK)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.85, 0.5))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.85, 0.5))
	return b
 
 
func _center(c: Control, x: float, y: float) -> void:
	c.anchor_left = x
	c.anchor_right = x
	c.anchor_top = y
	c.anchor_bottom = y
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
 
 
## Name of the key bound to an input action, so the hint follows rebinding.
func _key_text(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var code: Key = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
			return OS.get_keycode_string(code)
	return "?"
 
