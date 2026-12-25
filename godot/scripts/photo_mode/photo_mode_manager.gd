extends Node3D
## Free-cam photo mode and highlight clips for the open world.
##
## [P] toggles a 6-DOF camera held inside 35 m of the player. [F9] writes the last 15 s
## highlight. [G] opens the gallery while photo mode is on. The settings overlay, which
## stands in for pause in the open world, also offers Photo Mode and Gallery.

const Hud := preload("res://scripts/photo_mode/photo_hud.gd")
const Gallery := preload("res://scripts/photo_mode/photo_gallery_ui.gd")
const Recorder := preload("res://scripts/photo_mode/highlight_recorder.gd")
const Sounds := preload("res://scripts/photo_mode/photo_sounds.gd")
const HudCurtain := preload("res://scripts/hud/hud_curtain.gd")

const PHOTO_KEY := KEY_P
const HIDE_KEY := KEY_H
const GALLERY_KEY := KEY_G
const HIGHLIGHT_KEY := KEY_F9
const SNAP_KEY := KEY_ENTER
const RADIUS := 35.0
const FOV_MIN := 35.0
const FOV_MAX := 95.0
const TILT_MAX := 25.0
const FLY_SPEED := 9.5
const LOOK := 0.0024
const SOFT := 10.0
const PHOTOS := "user://photos"
const FILTERS: Array[Dictionary] = [
	{"id": "natural", "name": "Natural", "grade": Color(1, 1, 1, 0), "sat": 1.0, "contrast": 1.0, "bright": 1.0},
	{"id": "crisp", "name": "Crisp V1 Daylight", "grade": Color(0.92, 0.96, 1.0, 0.08), "sat": 1.12, "contrast": 1.18, "bright": 1.06},
	{"id": "golden", "name": "Golden Hour Contrast", "grade": Color(1.0, 0.72, 0.38, 0.16), "sat": 1.2, "contrast": 1.22, "bright": 1.04},
	{"id": "noir", "name": "Noir Tactical", "grade": Color(0.12, 0.12, 0.14, 0.28), "sat": 0.05, "contrast": 1.35, "bright": 0.92},
	{"id": "nvg", "name": "Night Vision Green", "grade": Color(0.18, 0.85, 0.28, 0.32), "sat": 0.35, "contrast": 1.28, "bright": 1.1},
]

var world: Node
var player: CharacterBody3D
var zone: Node3D
var hud: Hud
var gallery: Gallery
var recorder: Recorder
var camera: Camera3D
var active := false
var listen_keys := true
var filter_index := 0
var last_photo := ""

var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _fov := 70.0
var _held_cam: Camera3D
var _held_mouse: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _held_overlay := false
var _held_chat := false
var _env: Environment
var _env_saved: Dictionary = {}
var _voice: AudioStreamPlayer
var _pause_layer: CanvasLayer
var _space_held := 0.0
var _snapping := false


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node:
	var made := new()
	made.setup(host, live_zone, who)
	return made


func setup(host: Node, live_zone: Node3D, who: CharacterBody3D) -> void:
	world = host
	zone = live_zone
	player = who
	name = "PhotoMode"


func _ready() -> void:
	recorder = Recorder.new()
	recorder.setup(world, player, zone)
	add_child(recorder)
	hud = Hud.new()
	hud.setup(self)
	hud.snap_pressed.connect(snap)
	hud.gallery_pressed.connect(open_gallery)
	hud.filter_pressed.connect(cycle_filter)
	hud.exit_pressed.connect(func() -> void: set_active(false))
	add_child(hud)
	gallery = Gallery.new()
	gallery.setup(self, recorder)
	gallery.closed.connect(_on_gallery_closed)
	add_child(gallery)
	camera = Camera3D.new()
	camera.name = "PhotoCamera"
	camera.fov = _fov
	camera.far = 50000.0
	camera.current = false
	add_child(camera)
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PHOTOS))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Recorder.FOLDER))
	set_process_unhandled_input(true)
	set_process_input(true)


func _input(event: InputEvent) -> void:
	if not listen_keys:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if key == PHOTO_KEY:
			if not active and _busy():
				return
			toggle()
			get_viewport().set_input_as_handled()
			return
		if key == HIGHLIGHT_KEY:
			save_highlight()
			get_viewport().set_input_as_handled()
			return
		if active and key == HIDE_KEY:
			hud.toggle_chrome()
			get_viewport().set_input_as_handled()
			return
		if active and key == GALLERY_KEY:
			if gallery.is_open():
				gallery.hide_gallery()
			else:
				open_gallery()
			get_viewport().set_input_as_handled()
			return
		if active and not gallery.is_open() and key == SNAP_KEY:
			snap()
			get_viewport().set_input_as_handled()
			return
		if active and key == KEY_SPACE:
			_space_held = 0.0
	if (active or gallery.is_open()) and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		if gallery.is_open():
			gallery.hide_gallery()
		else:
			set_active(false)
		get_viewport().set_input_as_handled()
		return
	if active and not gallery.is_open() and event is InputEventKey and not event.pressed and event.physical_keycode == KEY_SPACE:
		if _space_held < 0.18:
			snap()
			get_viewport().set_input_as_handled()
	if active and not gallery.is_open() and event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			look(event.relative.x, event.relative.y)
			get_viewport().set_input_as_handled()
	if active and not gallery.is_open() and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_fov(_fov - 3.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_fov(_fov + 3.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT and hud.chrome_visible() == false:
			snap()
			get_viewport().set_input_as_handled()
	# The map, chat, skills and career keys wait until photo mode is over.
	if active and _is_game_press(event):
		get_viewport().set_input_as_handled()


## Typing, reading the map or using a panel.
func _busy() -> bool:
	return Boot.map_open or (player != null and (player.chat_controls_locked or player.overlay_locked))


func _is_game_press(event: InputEvent) -> bool:
	if not (event is InputEventKey or event is InputEventJoypadButton) or not event.is_pressed():
		return false
	if event is InputEventKey and event.physical_keycode == KEY_F10:
		return false
	if event is InputEventKey and not gallery.is_open():
		return true
	return not ["ui_accept", "ui_left", "ui_right", "ui_up", "ui_down", "ui_focus_next", "ui_focus_prev"].any(
			func(action: String) -> bool: return event.is_action(action))


func _process(delta: float) -> void:
	_sync_pause_buttons()
	if not active:
		return
	if Input.is_physical_key_pressed(KEY_SPACE):
		_space_held += delta
	if gallery.is_open():
		return
	_fly(delta)
	_apply_pose()
	_clamp_camera(delta)


func toggle() -> void:
	set_active(not active)


func set_active(on: bool) -> void:
	if on == active:
		if on:
			hud.set_photo_visible(true)
		return
	if on:
		_enter()
	else:
		_leave()


func look(dx: float, dy: float) -> void:
	_yaw -= dx * LOOK
	_pitch = clampf(_pitch - dy * LOOK, deg_to_rad(-89.0), deg_to_rad(89.0))
	_apply_pose()


func set_fov(value: float) -> void:
	_fov = clampf(value, FOV_MIN, FOV_MAX)
	if camera:
		camera.fov = _fov


func fov() -> float:
	return _fov


func set_roll_degrees(value: float) -> void:
	_roll = deg_to_rad(clampf(value, -TILT_MAX, TILT_MAX))
	_apply_pose()


func roll_degrees() -> float:
	return rad_to_deg(_roll)


func nudge(offset: Vector3) -> void:
	if camera:
		camera.global_position += offset
		_clamp_camera(1.0)


func fly(wish: Vector3, delta: float) -> void:
	if camera == null:
		return
	camera.global_position += wish * FLY_SPEED * delta
	_clamp_camera(delta)


func cycle_filter() -> void:
	filter_index = (filter_index + 1) % FILTERS.size()
	_apply_filter()


func set_filter(index: int) -> void:
	filter_index = clampi(index, 0, FILTERS.size() - 1)
	_apply_filter()


func filter_name() -> String:
	return String(FILTERS[filter_index]["name"])


func radius_to_player() -> float:
	if player == null or camera == null:
		return 0.0
	return camera.global_position.distance_to(_anchor())


func snap() -> String:
	if _snapping:
		return last_photo
	_snapping = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PHOTOS))
	var stamp := _stamp()
	var path := PHOTOS.path_join("xenia_photo_%s.png" % stamp)
	var img := _capture_image()
	var err := img.save_png(path)
	_snapping = false
	if err != OK:
		hud.toast("Photo could not be saved")
		_play(Sounds.deny())
		return ""
	last_photo = path
	hud.toast("Photo saved")
	_play(Sounds.shutter())
	return path


func save_highlight() -> String:
	var path := recorder.save_highlight(recorder.last_trigger if recorder.last_trigger != "" else "manual")
	if path.is_empty():
		hud.toast("Highlight could not be saved")
		return ""
	hud.toast("Highlight Saved")
	if not active:
		_flash_toast("Highlight Saved")
	return path


func open_gallery() -> void:
	gallery.show_gallery()
	if player:
		player.overlay_locked = true


func hide_gameplay_hud() -> void:
	# The career notices and the frame rate live outside the world, and would be in the picture.
	var others := get_tree().root.find_children("CareerOverlay", "CanvasLayer", false, false)
	others.append_array(Settings.find_children("PerfOverlay", "CanvasLayer", false, false))
	HudCurtain.of(_hud_host()).hold(&"photo", others)


func restore_gameplay_hud() -> void:
	HudCurtain.of(_hud_host()).release(&"photo")


func gameplay_hud_hidden() -> bool:
	return HudCurtain.of(_hud_host()).holding(&"photo")


func _hud_host() -> Node:
	return world if world else get_parent()


func _enter() -> void:
	active = true
	_held_mouse = Input.mouse_mode
	_held_cam = get_viewport().get_camera_3d() if get_viewport() else null
	if player:
		_held_overlay = player.overlay_locked
		player.overlay_locked = true
		# E tilts the camera here. It must not also use what the player stands next to.
		_held_chat = player.chat_controls_locked
		player.chat_controls_locked = true
	_seed_from_view()
	if _held_cam:
		_held_cam.current = false
	camera.current = true
	hide_gameplay_hud()
	hud.set_photo_visible(true)
	_apply_filter()
	_apply_pose()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _leave() -> void:
	active = false
	if gallery.is_open():
		gallery.hide_gallery()
	camera.current = false
	if _held_cam and is_instance_valid(_held_cam):
		_held_cam.current = true
	restore_gameplay_hud()
	hud.set_photo_visible(false)
	hud.set_grade(Color(1, 1, 1, 0))
	_restore_env()
	if player:
		player.overlay_locked = _held_overlay
		player.chat_controls_locked = _held_chat
	Input.mouse_mode = _held_mouse


func _seed_from_view() -> void:
	var from := _held_cam
	var at := _anchor() + Vector3(0.0, 1.6, 3.2)
	if from:
		at = from.global_position
		_fov = clampf(from.fov, FOV_MIN, FOV_MAX)
		var e := from.global_transform.basis.get_euler()
		_yaw = e.y
		_pitch = e.x
		_roll = 0.0
	camera.global_position = at
	camera.fov = _fov
	_clamp_camera(1.0)


func _fly(delta: float) -> void:
	var wish := Vector3.ZERO
	var basis := camera.global_transform.basis
	if Input.is_physical_key_pressed(KEY_W):
		wish -= basis.z
	if Input.is_physical_key_pressed(KEY_S):
		wish += basis.z
	if Input.is_physical_key_pressed(KEY_A):
		wish -= basis.x
	if Input.is_physical_key_pressed(KEY_D):
		wish += basis.x
	var up := _up()
	if Input.is_physical_key_pressed(KEY_SPACE) and _space_held >= 0.18:
		wish += up
	if Input.is_physical_key_pressed(KEY_CTRL):
		wish -= up
	if Input.is_physical_key_pressed(KEY_Q):
		set_roll_degrees(roll_degrees() - 40.0 * delta)
	if Input.is_physical_key_pressed(KEY_E):
		set_roll_degrees(roll_degrees() + 40.0 * delta)
	if wish.length() > 0.001:
		fly(wish.normalized(), delta)
	_pad_fly(delta)


func _pad_fly(delta: float) -> void:
	if Input.get_connected_joypads().is_empty():
		return
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() > 0.2:
		var basis := camera.global_transform.basis
		fly((-basis.z * -stick.y + basis.x * stick.x).normalized(), delta)
	var look_stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if look_stick.length() > 0.2:
		look(look_stick.x * 18.0, look_stick.y * 18.0)


func _apply_pose() -> void:
	if camera == null:
		return
	var up := _up()
	var basis := Basis.from_euler(Vector3(_pitch, _yaw, _roll))
	if up.dot(Vector3.UP) < 0.999:
		basis = Basis(Quaternion(Vector3.UP, up)) * basis
	camera.global_transform = Transform3D(basis, camera.global_position)
	camera.fov = _fov


func _clamp_camera(delta: float) -> void:
	if camera == null:
		return
	var anchor := _anchor()
	var at := camera.global_position
	var offset := at - anchor
	var dist := offset.length()
	if dist > RADIUS:
		var pulled := anchor + offset * (RADIUS / dist)
		at = at.lerp(pulled, clampf(SOFT * delta, 0.0, 1.0)) if delta < 0.99 else pulled
	at = _soft_collide(anchor, at)
	offset = at - anchor
	if offset.length() > RADIUS:
		at = anchor + offset.normalized() * RADIUS
	camera.global_position = at


func _soft_collide(from: Vector3, to: Vector3) -> Vector3:
	var world3 := get_world_3d()
	if world3 == null:
		return to
	var space := world3.direct_space_state
	if space == null:
		return to
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	if player:
		query.exclude = [player.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return to
	var point: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	return point + normal * 0.38


func _anchor() -> Vector3:
	if player:
		return player.global_position + _up() * 1.2
	return Vector3.ZERO


func _up() -> Vector3:
	if player and player.up_direction.length() > 0.1:
		return player.up_direction.normalized()
	return Vector3.UP


func _apply_filter() -> void:
	var preset: Dictionary = FILTERS[filter_index]
	hud.set_filter_name(String(preset["name"]))
	hud.set_grade(preset["grade"])
	_grade_env(preset)


func _grade_env(preset: Dictionary) -> void:
	_env = _find_env()
	if _env == null:
		return
	if _env_saved.is_empty():
		_env_saved = {
			"on": _env.adjustment_enabled,
			"sat": _env.adjustment_saturation,
			"contrast": _env.adjustment_contrast,
			"bright": _env.adjustment_brightness,
		}
	_env.adjustment_enabled = true
	_env.adjustment_saturation = float(_env_saved["sat"]) * float(preset["sat"])
	_env.adjustment_contrast = float(_env_saved["contrast"]) * float(preset["contrast"])
	_env.adjustment_brightness = float(_env_saved["bright"]) * float(preset["bright"])


func _restore_env() -> void:
	if _env == null or _env_saved.is_empty():
		return
	_env.adjustment_enabled = bool(_env_saved["on"])
	_env.adjustment_saturation = float(_env_saved["sat"])
	_env.adjustment_contrast = float(_env_saved["contrast"])
	_env.adjustment_brightness = float(_env_saved["bright"])
	_env_saved.clear()


func _find_env() -> Environment:
	var root := world if world else get_tree().current_scene
	if root == null:
		return null
	for node in root.find_children("*", "WorldEnvironment", true, false):
		var holder := node as WorldEnvironment
		if holder and holder.environment:
			return holder.environment
	return null


func _capture_image() -> Image:
	if DisplayServer.get_name() == "headless" or get_viewport() == null:
		var blank := Image.create(32, 18, false, Image.FORMAT_RGB8)
		blank.fill(Color(0.16, 0.18, 0.2))
		return blank
	var tex := get_viewport().get_texture()
	if tex == null:
		var blank := Image.create(32, 18, false, Image.FORMAT_RGB8)
		blank.fill(Color(0.16, 0.18, 0.2))
		return blank
	var shot := tex.get_image()
	if shot == null:
		var blank := Image.create(32, 18, false, Image.FORMAT_RGB8)
		blank.fill(Color(0.16, 0.18, 0.2))
		return blank
	return shot


func _sync_pause_buttons() -> void:
	var open: bool = Settings.menu_open()
	if open and _pause_layer == null:
		_pause_layer = CanvasLayer.new()
		_pause_layer.layer = 31
		_pause_layer.add_to_group(HudCurtain.KEEP)
		_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		var photo := Button.new()
		photo.text = "PHOTO MODE"
		photo.position = Vector2(36, 640)
		photo.custom_minimum_size = Vector2(160, 40)
		photo.pressed.connect(func() -> void:
			if _leave_menus():
				set_active(true)
		)
		_pause_layer.add_child(photo)
		var pics := Button.new()
		pics.text = "GALLERY"
		pics.position = Vector2(208, 640)
		pics.custom_minimum_size = Vector2(140, 40)
		pics.pressed.connect(func() -> void:
			if _leave_menus():
				open_gallery()
		)
		_pause_layer.add_child(pics)
		var host := get_tree().current_scene
		if host:
			host.add_child(_pause_layer)
	elif not open and _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null


## Back to the game from the settings, and from the pause menu they may have been opened from.
## False while the settings still ask about unsaved changes.
func _leave_menus() -> bool:
	Settings.close_menu()
	if Settings.menu_open():
		return false
	var pause := world.get_node_or_null("PauseMenu") if world else null
	if pause:
		pause.resume()
	return true


func _on_gallery_closed() -> void:
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif player and not active:
		player.overlay_locked = false
		Input.mouse_mode = Boot.gameplay_mouse_mode()


func _flash_toast(text: String) -> void:
	hud.show_toast_only()
	hud.toast(text)
	await get_tree().create_timer(2.2).timeout
	if not active:
		hud.visible = false


func _play(stream: AudioStreamWAV) -> void:
	if _voice == null:
		return
	_voice.stream = stream
	_voice.play()


func _stamp() -> String:
	var now := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d%02d_%d" % [now.year, now.month, now.day, now.hour, now.minute, now.second, Time.get_ticks_msec() % 1000]
