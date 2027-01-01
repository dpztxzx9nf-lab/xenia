extends Node

# Shared look for the Godot skeleton. Flat saturated color, no outlines.

const SKY_TOP := Color("95053C")
const SKY_MID := Color("E11851")
const SKY_CORAL := Color("FA4458")
const SKY_HORIZON := Color("FD5C26")
const SUN := Color("F7B317")
const CLOUD := Color("FFF4D6")
const GROUND := Color("FA8505")
const GROUND_SIDE := Color("D44E12")
const SKIN := Color("F0A070")
const SHIRT := Color("1AA6B8")
const PANTS := Color("2A1C2D")
const BOOTS := Color("7B4742")
const PLAY_ORANGE := Color("F56B1A")
const PANEL := Color("1F1828F0")
const TEXT := Color(0.93, 0.95, 0.98)
const HILL := Color("D44E12")
const ROCK := Color("912A0B")
const ZOMBIE_SKIN := Color("8FA36A")
const ZOMBIE_BODY := Color("5C6658")
const ZOMBIE_PANTS := Color("3A4038")
const ZOMBIE_BOOTS := Color("2A2E28")

const PLANET_RADIUS := 18000.0
const PLANET_CENTER := Vector3.ZERO

# A launch-only Windows debug workaround for remote pointers that cannot send raw mouse input.
var _confined_gameplay_pointer := OS.is_debug_build() and OS.has_feature("windows") \
	and "--skydive-mouse-look" in OS.get_cmdline_user_args()
var map_open := false
var camera_first_person := false
var camera_left_shoulder := false
var player_female := false
var player_shirt := SHIRT
var player_pants := PANTS
var player_skin := "drift"
var player_tint := ""  # Which of the crew in crew_skin.gd. Empty is Drift.
var range_shirt_chosen := false
var range_pants_chosen := false
## Directions from the planet's middle, or world places while flat_world is set.
var location_marks: Array[Vector3] = []
## The live open world is level country, not a ball: up is the same way everywhere.
var flat_world := false
const RESTART_LOOK := 0.25  # Asking Windows for a file on every frame adds up.
var _restart_look := 0.0
var _restart_armed := false
var _restart_left := 0.0
var _restart_n := 5
var _restart_label: Label
var _server_notice: Label
var _server_notice_left := 0.0
var _camera_view_notice: Label
var _camera_view_notice_tween: Tween


func _exit_tree() -> void:
	for path in ["res://scripts/zombie_gear.gd", "res://scripts/zombie_shot_surface.gd", "res://scripts/skin_surface_query.gd"]:
		if ResourceLoader.has_cached(path):  # Only what this game has used.
			load(path).finish()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--dedicated":
			set_process(false)  # The server counts down for its players instead.
			call_deferred("_start_dedicated")
			return
		if arg == "--anim-lab" and OS.is_debug_build():
			call_deferred("_start_anim_lab")  # Developers only: the animation Measure Court.
		if arg == "--gym" and OS.is_debug_build():
			call_deferred("_start_gym")
	preload("res://scripts/hud/ui_kit.gd").dress_everything()
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_restart_label = Label.new()
	_restart_label.visible = false
	_restart_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_restart_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_restart_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_restart_label.add_theme_font_size_override("font_size", 72)
	_restart_label.add_theme_color_override("font_color", Color.WHITE)
	_restart_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.06, 0.85))
	_restart_label.add_theme_constant_override("shadow_offset_x", 3)
	_restart_label.add_theme_constant_override("shadow_offset_y", 3)
	layer.add_child(_restart_label)
	_server_notice = Label.new()
	_server_notice.visible = false
	_server_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_server_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_server_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_server_notice.offset_top = 250.0
	_server_notice.add_theme_font_size_override("font_size", 34)
	_server_notice.add_theme_color_override("font_color", Color.WHITE)
	_server_notice.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.06, 0.85))
	_server_notice.add_theme_constant_override("shadow_offset_x", 2)
	_server_notice.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(_server_notice)
	_camera_view_notice = Label.new()
	_camera_view_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera_view_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_camera_view_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_camera_view_notice.offset_left = -310.0
	_camera_view_notice.offset_right = 310.0
	_camera_view_notice.offset_top = -88.0
	_camera_view_notice.offset_bottom = -44.0
	_camera_view_notice.add_theme_font_size_override("font_size", 23)
	_camera_view_notice.add_theme_color_override("font_shadow_color", Color("2A1416"))
	_camera_view_notice.add_theme_constant_override("shadow_offset_y", 2)
	_camera_view_notice.hide()
	layer.add_child(_camera_view_notice)


func _start_dedicated() -> void:
	get_tree().change_scene_to_file("res://scenes/dedicated_server.tscn")


func _start_anim_lab() -> void:
	get_tree().change_scene_to_file("res://scenes/anim_lab.tscn")


func _start_gym() -> void:
	get_tree().change_scene_to_file("res://scenes/motion_gym.tscn")


func gameplay_mouse_mode() -> Input.MouseMode:
	return Input.MOUSE_MODE_CONFINED_HIDDEN if _confined_gameplay_pointer else Input.MOUSE_MODE_CAPTURED


func toggle_camera_perspective(announce := true) -> void:
	camera_first_person = not camera_first_person
	if announce:
		_show_camera_notice("First person selected" if camera_first_person else "Third person selected")


func toggle_camera_shoulder(announce := true) -> void:
	camera_left_shoulder = not camera_left_shoulder
	if announce:
		_show_camera_notice("Left shoulder selected" if camera_left_shoulder else "Right shoulder selected")


func _show_camera_notice(message: String) -> void:
	_camera_view_notice.text = message
	if _camera_view_notice_tween:
		_camera_view_notice_tween.kill()
	_camera_view_notice.modulate.a = 1.0
	_camera_view_notice.show()
	_camera_view_notice_tween = create_tween()
	_camera_view_notice_tween.tween_interval(1.5)
	_camera_view_notice_tween.tween_property(_camera_view_notice, "modulate:a", 0.0, 0.25)
	_camera_view_notice_tween.tween_callback(_camera_view_notice.hide)


## Words about the online world, which goes away while this game keeps running. Empty hides them.
func show_server_notice(text: String, seconds := 4.0) -> void:
	if _server_notice == null:
		return
	_server_notice.text = text
	_server_notice.visible = text != ""
	_server_notice_left = seconds


func _process(delta: float) -> void:
	if _server_notice.visible:
		_server_notice_left -= delta
		if _server_notice_left <= 0.0:
			_server_notice.hide()
	if not _restart_armed:
		_restart_look -= delta
		if _restart_look > 0.0:
			return
		_restart_look = RESTART_LOOK
	var path := ProjectSettings.globalize_path("res://restart-warning") if not _restart_armed else ""
	if not _restart_armed and FileAccess.file_exists(path):
		_restart_armed = true
		DirAccess.remove_absolute(path)
		_restart_n = 5
		_restart_left = 1.0
		_restart_label.text = "Restarting in 5"
		_restart_label.visible = true
	elif _restart_armed:
		_restart_left -= delta
		if _restart_left <= 0.0:
			_restart_n -= 1
			if _restart_n <= 0:
				get_tree().quit()
			else:
				_restart_label.text = "Restarting in %d" % _restart_n
				_restart_left = 1.0


func matte(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.88
	m.metallic = 0.0
	m.metallic_specular = 0.2
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return m


func surface_up(pos: Vector3) -> Vector3:
	if flat_world:
		return Vector3.UP
	var radial := pos - PLANET_CENTER
	if radial.length() < 0.001:
		return Vector3.UP
	return radial.normalized()


func align_to_up(node: Node3D, up: Vector3) -> void:
	var stands := node.global_transform.basis
	if stands.y.is_equal_approx(up) and absf(stands.x.dot(stands.y)) + absf(stands.z.dot(stands.y)) < 0.00001 and stands.is_conformal() and absf(stands.x.length_squared() - 1.0) < 0.00001:
		return  # It does already. Setting it again would move all that hangs from it.
	var basis := stands.orthonormalized()
	var forward := -basis.z
	forward = forward - up * forward.dot(up)
	if forward.length() < 0.001:
		forward = up.cross(Vector3.RIGHT)
		if forward.length() < 0.001:
			forward = up.cross(Vector3.FORWARD)
	forward = forward.normalized()
	var z := -forward
	var x := up.cross(z).normalized()
	node.global_transform.basis = Basis(x, up, z)


func face_direction(node: Node3D, up: Vector3, dir: Vector3) -> void:
	var forward := dir - up * dir.dot(up)
	if forward.length() < 0.001:
		align_to_up(node, up)
		return
	forward = forward.normalized()
	var z := -forward
	var x := up.cross(z).normalized()
	var stands := node.global_transform.basis
	if stands.z.is_equal_approx(z) and stands.y.is_equal_approx(up) and stands.x.is_equal_approx(x):
		return  # As above.
	node.global_transform.basis = Basis(x, up, z)


func unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.roughness = 1.0
	m.metallic = 0.0
	return m
