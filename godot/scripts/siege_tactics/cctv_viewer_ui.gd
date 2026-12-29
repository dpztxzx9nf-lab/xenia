extends CanvasLayer
## The CCTV pad: a handheld screen on which the placed cameras can be seen one after another, and
## turned. The picture is the world itself, drawn a second time and only while there is one.
##
## A shot-out camera and a grid without power both give static, and it says which.

signal closed

const Cam := preload("res://scripts/siege_tactics/security_camera.gd")
const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const PICTURE := Vector2i(640, 360)
const SHOWN := Vector2(960, 540)
const EVERY := 1.0 / 30.0
const WORDS := {Cam.State.LIVE: "LIVE", Cam.State.DESTROYED: "DESTROYED", Cam.State.OUTAGE: "POWER OUTAGE STATIC"}
const LIVE := Color("FF3B2F")
const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const MUTED := Color("AEBBC9")
const STATIC := "
shader_type canvas_item;
uniform float still = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float t = floor(TIME * 24.0) * (1.0 - still);
	vec2 cell = floor(UV * vec2(320.0, 180.0));
	float grain = hash(cell + vec2(t * 7.13, t * 3.71));
	float roll = smoothstep(0.0, 0.12, abs(fract(UV.y - TIME * 0.35 * (1.0 - still)) - 0.5));
	float line = 0.82 + 0.18 * step(0.5, fract(UV.y * 90.0));
	COLOR = vec4(vec3(mix(0.75, grain, 0.85) * (0.55 + 0.45 * roll) * line), 1.0);
}
"

## Every camera there is, whatever has become of it.
var cameras: Array[Cam] = []
var index := 0
var grid_powered := true
var feed: SubViewport
var eye: Camera3D
## Says what time it is in the world, in hours.
var hour_of: Callable

var _player: CharacterBody3D
var _open := false
var _wait := 0.0
var _mouse_before := Input.MOUSE_MODE_CAPTURED
var _root: Control
var _pad: Control
var _picture: TextureRect
var _snow: ColorRect
var _title: Label
var _status: Label
var _dot: Panel
var _clock: Label
var _angles: Label
var _none: Label
var _keys: Label


func setup(player: CharacterBody3D) -> void:
	name = "CctvViewerUi"
	_player = player
	layer = 30


func _ready() -> void:
	_build()
	visible = false
	set_process(false)


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	index = clampi(index, 0, maxi(cameras.size() - 1, 0))
	_player.overlay_locked = true
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# The keys that walk and use things belong to the pad for now.
	add_to_group(&"holds_interact")
	eye.add_to_group(&"world_eyes")  # world_perf_culler.gd shows what it looks at.
	var view := get_viewport().get_visible_rect().size
	_pad.scale = Vector2.ONE * minf(minf(view.x / (SHOWN.x + 120.0), view.y / (SHOWN.y + 150.0)), 1.6)
	_pad.position = view * 0.5
	_wait = 0.0
	set_process(true)
	_watch()
	_say()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	set_process(false)
	feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	remove_from_group(&"holds_interact")
	eye.remove_from_group(&"world_eyes")
	_watch()
	if is_instance_valid(_player):
		_player.overlay_locked = false
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not Boot.map_open:
		Input.mouse_mode = _mouse_before
	closed.emit()


func _exit_tree() -> void:
	close()


func current() -> Cam:
	return cameras[index] if index >= 0 and index < cameras.size() else null


func cycle(step: int) -> void:
	if cameras.is_empty():
		return
	index = posmod(index + step, cameras.size())
	Parts.play("switch", _player.global_position)
	_watch()
	_wait = 0.0
	_say()


func add(camera: Cam) -> void:
	cameras.append(camera)
	camera.set_grid_powered(grid_powered)


func forget(camera: Cam) -> void:
	var at := cameras.find(camera)
	if at < 0:
		return
	camera.set_viewed(false)
	cameras.remove_at(at)
	if index > at or index >= cameras.size():
		index = maxi(index - 1, 0)
	_watch()


## The hook for the grid: a blackout cuts every feed to static until the power is back.
func set_grid_powered(powered: bool) -> void:
	grid_powered = powered
	for camera in cameras:
		camera.set_grid_powered(powered)
	if _open:
		_wait = 0.0
		_say()


func state() -> Cam.State:
	return current().state() if current() else Cam.State.OUTAGE


func status_text() -> String:
	return WORDS[state()] if current() else "NO CAMERAS"


func is_static() -> bool:
	return current() == null or state() != Cam.State.LIVE


## Only the one on the screen has its lamp lit.
func _watch() -> void:
	for camera in cameras:
		camera.set_viewed(_open and camera == current())


# Every frame while it is up

func _process(delta: float) -> void:
	if _player.dying or _player.in_match or Boot.map_open or _player.chat_controls_locked:
		close()
		return
	var camera := current()
	if camera:
		camera.look(Input.get_vector("move_left", "move_right", "move_back", "move_forward"), delta)
	_say()
	if is_static():
		feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	eye.global_transform = camera.lens()
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		feed.render_target_update_mode = SubViewport.UPDATE_ONCE


func _say() -> void:
	var camera := current()
	var snow := is_static()
	_snow.visible = snow
	_picture.visible = not snow
	(_snow.material as ShaderMaterial).set_shader_parameter("still", 1.0 if HUD_PREFS.reduced_flashes() else 0.0)
	_status.text = status_text()
	_status.add_theme_color_override("font_color", GOLD if snow else INK)
	_dot.modulate = (LIVE if Time.get_ticks_msec() % 1000 < 600 else Color(LIVE, 0.25)) if not snow else GOLD
	_none.visible = camera == null
	_title.text = "%s    %d / %d" % [camera.label, index + 1, cameras.size()] if camera else "CCTV"
	_angles.text = "PAN %+04d°   TILT %+03d°" % [roundi(-rad_to_deg(camera.pan)), roundi(rad_to_deg(camera.tilt))] if camera else ""
	_clock.text = stamp()


func stamp() -> String:
	var hours: float = hour_of.call() if hour_of.is_valid() else Time.get_time_dict_from_system()["hour"]
	var seconds := int(fposmod(hours, 24.0) * 3600.0)
	return "%02d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]


func _input(event: InputEvent) -> void:
	if not _open:
		return
	var key: int = event.physical_keycode if event is InputEventKey else KEY_NONE
	var fresh := event.is_pressed() and not event.is_echo()
	if fresh:
		if key in [KEY_C, KEY_ESCAPE] or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
			close()
		elif key in [KEY_E, KEY_RIGHT] or key == KEY_NONE and event.is_action_pressed("weapon_next"):
			cycle(1)
		elif key in [KEY_Q, KEY_LEFT] or key == KEY_NONE and event.is_action_pressed("weapon_prev"):
			cycle(-1)
	if event is InputEventKey or event is InputEventMouse or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


# Putting it together

func _build() -> void:
	feed = SubViewport.new()
	feed.size = PICTURE
	feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	feed.audio_listener_enable_3d = false
	feed.gui_disable_input = true
	add_child(feed)
	eye = Camera3D.new()
	eye.fov = 78.0
	eye.near = 0.08
	eye.far = 400.0
	feed.add_child(eye)
	eye.current = true
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_pad = Control.new()
	_root.add_child(_pad)
	_plate(Rect2(-SHOWN * 0.5 - Vector2(46, 44), SHOWN + Vector2(92, 118)), Color("F7B317"), 34)
	_plate(Rect2(-SHOWN * 0.5 - Vector2(34, 32), SHOWN + Vector2(68, 94)), Color("27313C"), 26)
	var screen := Control.new()
	screen.position = -SHOWN * 0.5
	screen.size = SHOWN
	screen.clip_contents = true
	_pad.add_child(screen)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = SHOWN
	screen.add_child(black)
	_picture = TextureRect.new()
	_picture.texture = feed.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.size = SHOWN
	screen.add_child(_picture)
	_snow = ColorRect.new()
	_snow.size = SHOWN
	var noise := Shader.new()
	noise.code = STATIC
	var coat := ShaderMaterial.new()
	coat.shader = noise
	_snow.material = coat
	screen.add_child(_snow)
	_corners(screen)
	_title = _label(screen, Rect2(34, 26, 600, 36), 26, INK)
	_dot = Panel.new()
	var spot := StyleBoxFlat.new()
	spot.bg_color = Color.WHITE
	spot.set_corner_radius_all(9)
	_dot.add_theme_stylebox_override("panel", spot)
	_dot.position = Vector2(34, 74)
	_dot.size = Vector2(18, 18)
	screen.add_child(_dot)
	_status = _label(screen, Rect2(62, 65, 500, 36), 24, INK)
	_clock = _label(screen, Rect2(SHOWN.x - 334, 26, 300, 36), 26, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_angles = _label(screen, Rect2(34, SHOWN.y - 60, 500, 36), 22, INK)
	_none = _label(screen, Rect2(0, SHOWN.y * 0.5 - 20, SHOWN.x, 40), 28, INK, HORIZONTAL_ALIGNMENT_CENTER)
	_none.text = "NO CAMERAS PLACED"
	_keys = _label(_pad, Rect2(-SHOWN.x * 0.5, SHOWN.y * 0.5 + 14, SHOWN.x, 34), 19, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_name_keys()
	Controller.hand_changed.connect(_name_keys)


func _name_keys() -> void:
	_keys.text = "LB / RB  Camera      L STICK  Pan / Tilt      B  Put away" if Controller.in_hand() else "Q / E  Camera      W A S D  Pan / Tilt      C  Put away"


func _corners(screen: Control) -> void:
	for right in 2:
		for low in 2:
			var at := Vector2(16.0 if right == 0 else SHOWN.x - 16.0, 14.0 if low == 0 else SHOWN.y - 14.0)
			for bar: Vector2 in [Vector2(34, 3), Vector2(3, 34)]:
				var mark := ColorRect.new()
				mark.color = Color(INK, 0.85)
				mark.size = bar
				mark.position = at - Vector2(bar.x if right else 0.0, bar.y if low else 0.0)
				screen.add_child(mark)


func _plate(place: Rect2, tint: Color, round_by: int) -> void:
	var plate := Panel.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = tint
	skin.set_corner_radius_all(round_by)
	plate.add_theme_stylebox_override("panel", skin)
	plate.position = place.position
	plate.size = place.size
	_pad.add_child(plate)


func _label(into: Control, place: Rect2, big: int, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.position = place.position
	label.size = place.size
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", big)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	into.add_child(label)
	return label
