extends Node3D

## The Gunsmith studio. Pick a weapon on the left, a tile over or under it for a place on the
## weapon, and a part for that place from the shelf on the right. The bar pulls the weapon apart,
## fires it, and turns its laser or light on and off. The four live skins are equipped and saved
## the moment they are picked.
##
## From the main menu it has every part, and every weapon changed since the last save is saved
## together. Out in the open world (see gunsmith_field.gd) `pack` is set: then there are only the
## guns and the loose parts that the player carries, and a part goes from the pack onto the gun,
## or back, the moment it is picked.

signal left
## Out in the world, someone wants the blueprint mods instead.
signal mods_wanted

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const WeaponModel := preload("res://scripts/rifle_mockup.gd")
const Sockets := preload("res://scripts/weapon_sockets.gd")
const Finish := preload("res://scripts/weapon_finish.gd")
const Explode := preload("res://scripts/gunsmith_explode.gd")
const Bench := preload("res://scripts/gunsmith_bench.gd")
const Callouts := preload("res://scripts/gunsmith_callouts.gd")
const GRID := preload("res://shaders/studio_grid.gdshader")
const BACKDROP := preload("res://shaders/studio_backdrop.gdshader")
const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Slots := preload("res://scripts/part_slots.gd")
const Shelf := preload("res://scripts/part_shelf.gd")

const YAW_DEFAULT := -0.42
const PITCH_DEFAULT := 0.24
const PITCH_MIN := 0.02
const PITCH_MAX := 1.30
const ZOOM_MIN := 0.70
const ZOOM_MAX := 2.60
const FOV := 34.0
## How quickly the view catches up with the mouse.
const TURN_EASE := 16.0
## The parts of the screen the panels cover, in pixels of the 900-high layout.
const LIST_EDGE := 262.0
const HEAD_EDGE := 112.0
## The bar of bench controls along the bottom, and the tiles of the places over it.
const BAR_EDGE := 72.0
const FOOT_EDGE := BAR_EDGE + Slots.TILE.y + 8.0
const TOP_EDGE := HEAD_EDGE + Slots.TILE.y
## The skins and finish swatches, with the shelf of parts over them.
const SWATCH_EDGE := 376.0
const SIDE_EDGE := SWATCH_EDGE + 32.0
const FINISH_TALL := 286.0
const SWATCH_COLUMNS := 6
## The numbers of the weapon on show, under the list of weapons.
const STATS_TALL := 249.0
const TRACK := 52.0
## Numbers that are better when they are small.
const CAN_SCRAP := 60  # For a suppressor made by hand, see the skill "can_maker".
const LESS := ["KICK", "SPREAD", "AIM TIME", "RELOAD", "NOISE"]
## The tiles over and under the weapon, from its stock to its muzzle.
const ABOVE := ["stock", "optic", "muzzle"]
const BELOW := ["magazine", "underbarrel", "side"]
## The studio floor, and how far above it the weapon hangs.
const BENCH_TOP := 0.0
const CLEARANCE := 0.045
## Wide enough that the camera is inside it at the furthest zoom on the longest rifle.
const ROOM := 12.0
## The skins with a big button of their own. Picking one equips it at once.
const LIVE_SKINS: Array[String] = ["standard", "ember_pulse", "cobalt_arc", "verdant_volt"]
## The other finishes, in the order their swatches are laid out. They are saved with the build.
const SWATCHES := ["black", "fde", "od", "steel", "cobalt", "prisma", "silver", "bronze", "tactical_black", "titanium", "desert_gold"]

const INK := UiKit.INK
const ACCENT := UiKit.AMBER
const AMBER := UiKit.AMBER
const MUTED := UiKit.MUTED

## The bag of loose parts, out in the open world. See vehicle_trunk.gd.
var pack: RefCounted
## The guns that are carried there.
var carried: Array = []
## Where the studio itself stands: here, or in a view of its own over the world.
var stage: Node

var _kind := ""
var _category := "optic"
var _model: Node3D
## Carries the weapon, so its recoil is played on the weapon itself.
var _mount: Node3D
var _explode: Explode
var _bench: Bench
var _callouts: Callouts
var _trigger := false
var _pad_trigger := false
var _shoot := false
## Whether this pull of the trigger has fired yet. A quick tap always gets its one shot.
var _shot := false
var _camera: Camera3D
var _yaw := YAW_DEFAULT
var _pitch := PITCH_DEFAULT
var _zoom := 1.0
## Where the view is turning and zooming to.
var _yaw_goal := YAW_DEFAULT
var _pitch_goal := PITCH_DEFAULT
var _zoom_goal := 1.0
var _dragging := false
## The weapon's size put together and pulled apart, and the one the camera is framing.
var _closed_bounds := AABB()
var _open_bounds := AABB()
var _bounds := AABB()
var _look := Vector3.ZERO
var _look_goal := Vector3.ZERO
var _reach := 1.0
var _reach_goal := 1.0
var _leave_armed := false
## A weapon is shown whole until a part of it is picked.
var _whole := true
## A locked skin being looked at. It is never fitted or saved.
var _peek := ""

var _status: Label
var _title: Label
var _save_button: Button
var _slots: Slots
var _shelf: Shelf
var _swatches: GridContainer
var _skins: GridContainer
var _finish_name: Label
var _explode_button: Button
var _fire_button: Button
var _device_button: Button
var _leave_button: Button
var _prev_button: Button
var _next_button: Button
## [value label, bar], by stat.
var _stat_rows := {}
var _best := {}
var _weapon_buttons := {}
var _fonts: Dictionary = {}


func _ready() -> void:
	# Everything here moves once a frame. Smoothing between physics ticks would only make the view
	# lag behind the mouse, and the callouts behind the view.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if stage == null:
		stage = self
	if pack == null:
		Boot.map_open = true
		WeaponBuild.reset_drafts()
	_build_world()
	_build_ui()
	# In the world it opens with the gun in hand, which comes first.
	_show_weapon(WeaponBuild.bench if pack == null and WeaponBuild.bench in _weapons() else _weapons()[0])
	_name_keys()
	Controller.hand_changed.connect(_name_keys)
	MENU_FEEDBACK.install($HUD/Root)
	(_weapon_buttons[_kind] as Button).grab_focus()


func _weapons() -> Array:
	return WeaponBuild.weapons() if pack == null else carried


## The parts on the weapon as it lies here.
func _build_of(kind: String) -> Dictionary:
	return WeaponBuild.working(kind) if pack == null else WeaponBuild.current(kind)


func _process(delta: float) -> void:
	var pad := Vector2(Input.get_axis("pad_look_left", "pad_look_right"), Input.get_axis("pad_look_up", "pad_look_down"))
	if pad.length() > 0.18:
		_turn(-pad.x * delta * 2.0, -pad.y * delta * 1.5)
	var swing := 1.0 - exp(-TURN_EASE * delta)
	_yaw = lerpf(_yaw, _yaw_goal, swing)
	_pitch = lerpf(_pitch, _pitch_goal, swing)
	_zoom = lerpf(_zoom, _zoom_goal, swing)
	var ease := 1.0 - exp(-8.0 * delta)
	_look = _look.lerp(_look_goal, ease)
	_reach = lerpf(_reach, _reach_goal, ease)
	_run_bench(delta)
	_aim_camera()
	_follow_callouts(delta)
	_follow_slots()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_trigger = false
		_dragging = false


## The order matters: the weapon poses its parts, the exploded view spreads them, and the
## beam leaves from wherever the module ended up.
func _run_bench(delta: float) -> void:
	if _shoot and _explode.progress == 0.0 and _bench.ready_to_fire():
		_bench.fire()
		_shot = true
		_shoot = _trigger and _bench.automatic()
	_bench.tick(delta)
	_explode.tick(delta)
	var share := _explode.amount()
	_mount.position = _seat(_closed_bounds).lerp(_seat(_open_bounds), share)
	_bench.aim_device()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		get_viewport().set_input_as_handled()
		_leave()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		_step_weapon(1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1)
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_X, JOY_BUTTON_Y]:
		get_viewport().set_input_as_handled()
		if event.button_index == JOY_BUTTON_X:
			_toggle_explode()
		else:
			_toggle_device()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_TRIGGER_RIGHT:
		if _pad_trigger != (event.axis_value > 0.5):
			_pad_trigger = not _pad_trigger
			_pull(_pad_trigger)
	elif event is InputEventKey and event.physical_keycode == KEY_SPACE:
		# Space is the trigger here, whichever button has the focus. Enter still presses it.
		get_viewport().set_input_as_handled()
		if not event.echo:
			_pull(event.pressed)
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_Q, KEY_R, KEY_F, KEY_E if pack == null else KEY_X]:
		get_viewport().set_input_as_handled()
		match event.physical_keycode:
			KEY_E, KEY_X:
				_toggle_explode()
			KEY_F:
				_toggle_device()
			_:
				_step_weapon(1 if event.physical_keycode == KEY_R else -1)
	elif event is InputEventMouseButton:
		var free := get_viewport().gui_get_hovered_control() == null
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed and free
		elif event.pressed and free and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_goal = clampf(_zoom_goal * 1.10, ZOOM_MIN, ZOOM_MAX)
		elif event.pressed and free and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_goal = clampf(_zoom_goal / 1.10, ZOOM_MIN, ZOOM_MAX)
	elif event is InputEventMouseMotion and _dragging:
		_turn(-event.relative.x * 0.007, event.relative.y * 0.007)


## Turn the view around the weapon. It goes round as often as it is dragged, so both ends are
## brought back by a whole turn together.
func _turn(around: float, over: float) -> void:
	_yaw_goal += around
	_pitch_goal = clampf(_pitch_goal + over, PITCH_MIN, PITCH_MAX)
	if absf(_yaw_goal) > TAU:
		var whole := TAU * signf(_yaw_goal)
		_yaw_goal -= whole
		_yaw -= whole


func _reset_view() -> void:
	_yaw_goal = YAW_DEFAULT
	_pitch_goal = PITCH_DEFAULT
	_zoom_goal = 1.0
	_yaw = _yaw_goal
	_pitch = _pitch_goal
	_zoom = _zoom_goal


# --- The bench --------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var look := Environment.new()
	look.background_mode = Environment.BG_COLOR
	look.background_color = UiKit.WELL
	look.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color = Color("AEBBCB")
	look.ambient_light_energy = 1.0
	# Pale paint and bare steel roll off here instead of clipping to white.
	look.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	look.tonemap_white = 4.0
	env.environment = look
	stage.add_child(env)

	# Broad ambient light lifts the dark polymer, so the direct lights can stay low. The key most
	# of all: it casts a shadow, so Compatibility adds it after the roll-off, where it can still clip.
	# A warm key from the front, a soft fill, and two cool rims from behind that draw the
	# outline of the weapon against the dark.
	var key := _add_light(Vector3(-48, -30, 0), Color("FFF3E4"), 0.15)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 6.0
	_add_light(Vector3(-10, 26, 0), Color("DCE6F0"), 0.40)
	_add_light(Vector3(-24, 152, 0), Color("A9CBF5"), 0.46)
	_add_light(Vector3(-30, -142, 0), Color("C4D8F2"), 0.38)
	# One spotlight overhead puts the weapon in a soft pool of light. The key casts the shadow.
	var spot := SpotLight3D.new()
	spot.name = "Spotlight"
	spot.light_color = Color("FFF1DC")
	spot.light_energy = 0.40
	spot.spot_range = 4.5
	spot.spot_angle = 24.0
	spot.spot_angle_attenuation = 1.6
	spot.position = Vector3(0.0, 2.3, 0.55)
	spot.rotation_degrees.x = -78.0
	stage.add_child(spot)

	var ground := PlaneMesh.new()
	ground.size = Vector2.ONE * ROOM
	_scenery(ground, GRID).position.y = BENCH_TOP
	var dome := SphereMesh.new()
	dome.radius = ROOM * 0.5
	dome.height = ROOM
	_scenery(dome, BACKDROP)

	_mount = Node3D.new()
	_mount.name = "Mount"
	stage.add_child(_mount)
	_model = WeaponModel.new()
	_model.use_saved_build = true
	_mount.add_child(_model)
	_explode = Explode.new()
	_explode.closed.connect(func() -> void: WorldSfx.play_2d("gunsmith_snap", -5.0))
	stage.add_child(_explode)
	_bench = Bench.new()
	stage.add_child(_bench)
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = FOV
	_camera.near = 0.02
	stage.add_child(_camera)


func _refresh_weapon() -> void:
	var build := _build_of(_kind)
	if _peek != "":
		build["finish"] = _peek
	_model.preview_spec = build
	_model.preview_active = _category
	_model.show_kind(_kind)
	_model.transform = Transform3D.IDENTITY
	_explode.attach(_model, _kind, build)
	_bench.attach(_model, _kind, build)
	_measure()
	_callouts.attach(_explode, _kind, build)
	_mark_device()
	_show_stats(build)


func _measure() -> void:
	_explode.pose(0.0)
	_closed_bounds = _weapon_bounds()
	_open_bounds = _closed_bounds
	if _explode.open or _explode.progress > 0.0:
		_explode.pose(1.0)
		_open_bounds = _weapon_bounds()
	_explode.pose(_explode.amount())
	_frame()


## Where a weapon this size hangs: over the middle of the floor, and clear of it however
## long the magazine is.
func _seat(box: AABB) -> Vector3:
	return Vector3(-box.get_center().x, BENCH_TOP + CLEARANCE - box.position.y, 0.0)


func _weapon_bounds() -> AABB:
	var box := AABB()
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mesh.top_level or not mesh.is_visible_in_tree():
			continue
		var part := _model.global_transform.affine_inverse() * mesh.global_transform * mesh.mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return box


## Where on the weapon a part of this sort sits.
func _spot(category: String) -> Vector3:
	var gun := Sockets.of(_kind)
	match category:
		"optic":
			return Vector3(Sockets.seat(_kind, String(_build_of(_kind)["optic"])).x, Sockets.rail(_kind)[0] + 0.02, 0.0)
		"muzzle":
			return Vector3(gun["muzzle"][0], gun["muzzle"][1], 0.0)
		"underbarrel":
			return Vector3(gun["under"][0], gun["under"][1], 0.0)
		"side":
			var spots: Array = gun["side"]["at"]
			var face: Array = gun["side"].get("face", gun["side"].get("below", gun["side"].get("tube", [_bounds.get_center().y])))
			return Vector3(spots[clampi(int(_build_of(_kind)["side_slot"]), 0, spots.size() - 1)], face[0], face[1] if gun["side"].has("face") else 0.0)
		"magazine":
			var foot: Array = gun["mag"]["slices"][-1]
			return Vector3((float(foot[1]) + float(foot[2])) * 0.5, foot[0], 0.0)
		"stock":
			return Vector3((float(gun["stock"][0]) + float(gun["stock"][2])) * 0.5, gun["stock"][1] - 0.03, 0.0)
	return _bounds.get_center()


## Turn towards the part being changed, and stand closer the smaller it is.
func _frame() -> void:
	_bounds = _open_bounds if _explode.open else _closed_bounds
	var seat := _seat(_bounds)
	var middle := _bounds.get_center()
	# The whole weapon shows while it is apart, and while its laser or light is shining.
	var far := _whole or _explode.open or (_category == "side" and _bench.shining())
	var goal := middle if far else _spot(_category)
	var close: float = 1.0 if far else {"muzzle": 0.82, "stock": 0.84}.get(_category, 0.78)
	# A pistol is already close enough.
	if _bounds.size.x < 0.62:
		close = lerpf(close, 1.0, 0.65)
	_look_goal = seat + middle.lerp(goal, clampf((1.0 - close) * 2.0, 0.0, 0.85))
	var view := get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(FOV) * 0.5) * 2.0
	var wide := tall * view.x / view.y
	_reach_goal = 1.06 * close * maxf(_bounds.size.x / (wide * (view.x - LIST_EDGE - SIDE_EDGE) / view.x), _bounds.size.y / (tall * (view.y - FOOT_EDGE - TOP_EDGE) / view.y)) + _bounds.size.z
	if _explode.open:
		_reach_goal *= 1.10  # room for the names of the pieces


func _aim_camera() -> void:
	var reach := _reach / _zoom
	var out := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_camera.position = _look + out * reach
	_camera.look_at(_look, Vector3.UP)
	# Centre the weapon in the part of the screen the panels leave free.
	var pixel := 2.0 * tan(deg_to_rad(FOV) * 0.5) * reach / get_viewport().get_visible_rect().size.y
	_camera.h_offset = (SIDE_EDGE - LIST_EDGE) * 0.5 * pixel
	_camera.v_offset = -(FOOT_EDGE - TOP_EDGE) * 0.5 * pixel


## The part of the screen between the panels.
func _middle() -> Rect2:
	var view := get_viewport().get_visible_rect().size
	return Rect2(LIST_EDGE + 8.0, HEAD_EDGE - 8.0, view.x - LIST_EDGE - SIDE_EDGE - 16.0, view.y - HEAD_EDGE - BAR_EDGE)


func _follow_slots() -> void:
	var share := 1.0 - smoothstep(0.0, 0.5, _explode.amount())
	_slots.visible = share > 0.0
	_slots.modulate.a = share
	if not _slots.visible:
		return
	_slots.area = _middle()
	var spots := {}
	for category: String in WeaponBuild.slots(_kind):
		var at := _model.global_transform * _spot(category)
		if not _camera.is_position_behind(at):
			spots[category] = _camera.unproject_position(at)
	_slots.follow(spots)


func _add_light(angles: Vector3, tint: Color, strength: float) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = strength
	stage.add_child(light)
	return light


func _scenery(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	var look := ShaderMaterial.new()
	look.shader = shader
	piece.material_override = look
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(piece)
	return piece


# --- The bar ----------------------------------------------------------------

func _toggle_explode() -> void:
	_explode.toggle()
	_shoot = false
	if _explode.open:
		WorldSfx.play_2d("gunsmith_snap", -9.0)
	_measure()
	_callouts.attach(_explode, _kind, _build_of(_kind))
	_mark(_explode_button, _explode.open)
	_explode_button.text = ("ASSEMBLE  " if _explode.open else "EXPLODE VIEW  ") + _explode_key()


## E is the key that opened the bench out in the world, and that closes it again.
func _cap(key: String, pad: String) -> String:
	return "[%s]" % Controller.either(key, pad)


## Names the keys, or the buttons of a controller, whichever is in hand.
func _name_keys() -> void:
	_explode_button.text = ("ASSEMBLE  " if _explode.open else "EXPLODE VIEW  ") + _explode_key()
	_fire_button.text = "TEST FIRE  " + _cap("SPACE", "RT")
	_prev_button.text = "‹  PREV  " + _cap("Q", "LB")
	_next_button.text = "NEXT  %s  ›" % _cap("R", "RB")
	_leave_button.text = ("BACK" if pack == null else "CLOSE  [E]") if not Controller.in_hand() else ("BACK  [B]" if pack == null else "CLOSE  [B]")
	_mark_device()


func _explode_key() -> String:
	return _cap("E" if pack == null else "X", "X")


func _follow_callouts(delta: float) -> void:
	_callouts.area = _middle()
	_callouts.follow(_camera, _explode.amount(), delta)


## Hold or let go of the trigger. A weapon that is in pieces is put together first.
func _pull(on: bool) -> void:
	_trigger = on
	if not on:
		_shoot = _shoot and not _shot
		return
	_shot = false
	if _explode.open:
		_toggle_explode()
	_shoot = _explode.progress > 0.0 or _bench.ready_to_fire()


func _toggle_device() -> void:
	if not _bench.has_device():
		_say("FIT A LASER OR FLASHLIGHT UNDER RAIL FIRST" if "side" in WeaponBuild.slots(_kind) else "THIS WEAPON HAS NO RAIL FOR A LASER OR LIGHT")
		return
	_bench.set_device(not _bench.device_on)
	WorldSfx.play_2d("gunsmith_snap", -12.0)
	_frame()
	_mark_device()


func _mark_device() -> void:
	var title: String = {"laser": "LASER", "light": "LIGHT"}.get(Bench.device(_build_of(_kind)), "")
	_device_button.text = "LASER / LIGHT  %s" % _cap("F", "Y") if title == "" else "%s %s  %s" % [title, "ON" if _bench.device_on else "OFF", _cap("F", "Y")]
	_device_button.modulate.a = 0.55 if title == "" else 1.0
	_mark(_device_button, _bench.shining())


# --- Panels -----------------------------------------------------------------

func _build_ui() -> void:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(root)
	_callouts = Callouts.new()
	_callouts.font = _font(700)
	_callouts.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_callouts)

	var heading := _label("GUNSMITH", 34, INK, 800)
	heading.position = Vector2(28, 18)
	root.add_child(heading)
	_title = _label("", 16, ACCENT, 650)
	_title.position = Vector2(30, 66)
	root.add_child(_title)

	var corner := HBoxContainer.new()
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.offset_top = 22
	corner.offset_right = -24
	corner.add_theme_constant_override("separation", 10)
	root.add_child(corner)
	_save_button = _button("SAVE", _save)
	_save_button.name = "SaveBuild"
	_save_button.custom_minimum_size = Vector2(150, 48)
	if pack != null:
		# What is picked out here is fitted at once, so this leads to the blueprints instead.
		_save_button.text = "BLUEPRINT MODS"
		_save_button.name = "Mods"
		_save_button.pressed.disconnect(_save)
		_save_button.pressed.connect(func() -> void: mods_wanted.emit())
	corner.add_child(_save_button)
	var leave := _button("BACK" if pack == null else "CLOSE", _leave)
	_leave_button = leave
	leave.name = "LeaveGunsmith"
	leave.custom_minimum_size = Vector2(170, 48)
	corner.add_child(leave)

	_status = _label("", 16, UiKit.MUTED, 550)
	_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_status.offset_left = LIST_EDGE + 16
	_status.offset_right = -SIDE_EDGE
	_status.offset_top = 34
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_status)

	var rack := PanelContainer.new()
	rack.name = "Weapons"
	rack.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	rack.offset_left = 20
	rack.offset_right = LIST_EDGE - 8
	rack.offset_top = HEAD_EDGE - 14
	rack.offset_bottom = -STATS_TALL - 26
	rack.add_theme_stylebox_override("panel", _panel(Color(UiKit.PLATE, 0.92), UiKit.LINE, 10, 8))
	root.add_child(rack)
	var rack_scroll := ScrollContainer.new()
	rack_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rack_scroll.follow_focus = true
	rack.add_child(rack_scroll)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 3)
	rack_scroll.add_child(names)
	for kind: String in _weapons():
		var button := _button("", _show_weapon.bind(kind), 14, 4)
		button.name = "Weapon_" + kind
		button.custom_minimum_size.y = 33
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		names.add_child(button)
		_weapon_buttons[kind] = button

	_slots = Slots.new()
	_slots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slots.chosen.connect(_select_category)
	root.add_child(_slots)
	_shelf = Shelf.new()
	_shelf.anchor_left = 1.0
	_shelf.anchor_right = 1.0
	_shelf.anchor_bottom = 1.0
	_shelf.offset_left = -SWATCH_EDGE - 20
	_shelf.offset_right = -20
	_shelf.offset_top = HEAD_EDGE - 30
	_shelf.offset_bottom = -FINISH_TALL - 26
	_shelf.picked.connect(_pick_part)
	_shelf.looked.connect(_look_at_part)
	_shelf.turned.connect(_pick_slot)
	root.add_child(_shelf)
	_build_swatches(root)
	_build_bar(root)
	_build_stats(root)


## The four live skins, and a swatch for every other finish. One press paints the weapon,
## whichever part is being changed.
func _build_swatches(root: Control) -> void:
	var box := PanelContainer.new()
	box.name = "Finishes"
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	box.offset_left = -SWATCH_EDGE - 20
	box.offset_right = -20
	box.offset_top = -FINISH_TALL - 18
	box.offset_bottom = -18
	box.add_theme_stylebox_override("panel", _panel(Color(UiKit.PLATE, 0.94), UiKit.LINE, 10, 12))
	root.add_child(box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	box.add_child(column)
	column.add_child(_label("WEAPON SKINS", 13, INK, 700))
	_skins = GridContainer.new()
	_skins.name = "Skins"
	_skins.columns = 2
	_skins.add_theme_constant_override("h_separation", 8)
	_skins.add_theme_constant_override("v_separation", 8)
	column.add_child(_skins)
	for skin in LIVE_SKINS:
		var pick := _button("", _pick_finish.bind(skin), 12, 4)
		pick.name = skin
		pick.custom_minimum_size = Vector2(168, 52)
		pick.clip_text = true
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pick.icon = Finish.chip(skin, Vector2i(30, 36))
		pick.add_theme_constant_override("h_separation", 8)
		_skins.add_child(pick)
	_finish_name = _label("", 13, ACCENT, 700)
	column.add_child(_finish_name)
	_swatches = GridContainer.new()
	_swatches.name = "Swatches"
	_swatches.columns = SWATCH_COLUMNS
	_swatches.add_theme_constant_override("h_separation", 8)
	_swatches.add_theme_constant_override("v_separation", 8)
	column.add_child(_swatches)
	for finish: String in SWATCHES:
		var chip := _button("", _pick_finish.bind(finish), 12, 3)
		chip.name = finish
		chip.tooltip_text = _finish_label(finish)
		chip.custom_minimum_size = Vector2(50, 38)
		chip.icon = Finish.chip(finish, Vector2i(36, 28))
		chip.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.add_theme_constant_override("h_separation", 0)
		if Career.is_mastery_finish(finish):
			chip.disabled = not Career.finish_unlocked(_kind, finish)
		_swatches.add_child(chip)


func _build_bar(root: Control) -> void:
	var bar := HBoxContainer.new()
	bar.name = "Bar"
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = LIST_EDGE
	bar.offset_right = -SIDE_EDGE
	bar.offset_top = -66
	bar.offset_bottom = -18
	bar.add_theme_constant_override("separation", 10)
	root.add_child(bar)
	_explode_button = _button("EXPLODE VIEW", _toggle_explode)
	_explode_button.name = "Explode"
	_fire_button = _button("TEST FIRE", Callable())
	_fire_button.name = "TestFire"
	_fire_button.button_down.connect(_pull.bind(true))
	_fire_button.button_up.connect(_pull.bind(false))
	_device_button = _button("LASER / LIGHT", _toggle_device)
	_device_button.name = "Device"
	_prev_button = _button("‹  PREV", _step_weapon.bind(-1))
	_prev_button.name = "PrevWeapon"
	_next_button = _button("NEXT  ›", _step_weapon.bind(1))
	_next_button.name = "NextWeapon"
	for button: Button in _bar_buttons():
		button.custom_minimum_size = Vector2(124 if button in [_prev_button, _next_button] else 190, 48)
		bar.add_child(button)
	_fire_button.add_theme_stylebox_override("normal", _panel(Color("4A2318"), Color("FF9A62"), 8, 8))
	_fire_button.add_theme_stylebox_override("hover", _panel(Color("6A3020"), Color("FFB88E"), 8, 8))
	_fire_button.add_theme_stylebox_override("pressed", _panel(Color("9A4322"), Color("FFD9C2"), 8, 8))


func _bar_buttons() -> Array[Button]:
	return [_prev_button, _explode_button, _fire_button, _device_button, _next_button]


func _build_stats(root: Control) -> void:
	var box := PanelContainer.new()
	box.name = "Stats"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	box.offset_left = 20
	box.offset_right = LIST_EDGE - 8
	box.offset_top = -STATS_TALL - 18
	box.offset_bottom = -18
	box.add_theme_stylebox_override("panel", _panel(Color(UiKit.PLATE, 0.86), UiKit.LINE, 10, 10))
	root.add_child(box)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 3)
	box.add_child(column)
	for stat: String in ["DAMAGE", "FIRE RATE", "MAGAZINE", "RANGE", "BULLET"] + LESS:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		var title := _label(stat, 12, MUTED, 650)
		title.custom_minimum_size.x = 74
		row.add_child(title)
		var track := ColorRect.new()
		track.color = UiKit.WELL
		track.custom_minimum_size = Vector2(TRACK, 4)
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(track)
		var bar := ColorRect.new()
		bar.color = ACCENT
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(bar)
		var value := _label("", 14, INK, 700)
		value.name = "Value"
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_stat_rows[stat] = [value, bar]
	for kind in WeaponBuild.weapons():
		var numbers := _stats_of(kind, WeaponBuild.defaults(kind))
		for stat: String in numbers:
			_best[stat] = maxf(float(_best.get(stat, 0.0)), numbers[stat][1])


## What the game's own numbers say about a weapon with this build: [words, amount] by stat.
func _stats_of(kind: String, build: Dictionary) -> Dictionary:
	var gun := Weapons.spec(kind)
	var damage := float(gun["damage"])
	var pellets := int(gun["pellets"])
	var rounds := WeaponBuild.size_with(String(build["magazine"]), int(gun["mag"]))
	# A weapon that holds one round is as fast as it is reloaded.
	var single := int(gun["mag"]) == 1
	var pace := 60.0 / (Weapons.cycle_time(kind) + (float(gun["reload"]) if single else 0.0))
	var kick := float(gun.get("recoil", 0.0)) * 1000.0 * WeaponBuild.effect(kind, "recoil", WeaponBuild.HANDLING, build)
	var spread := float(gun.get("spread", 0.0)) * 1000.0 * WeaponBuild.effect(kind, "spread", WeaponBuild.HANDLING, build)
	var raised := float(WeaponBuild.sight_def(kind, WeaponSights.DEFS.get(kind, {}), build).get("time", 0.0))
	var load_time := float(gun.get("reload", 0.0)) * WeaponBuild.effect(kind, "reload", ["magazine"], build)
	var noise := WeaponBuild.stimuli_scale(kind, build) * 100.0
	var far := Rounds.reach(kind) if Rounds.shoots(kind) else float(gun["range"])
	var fast := Rounds.muzzle_speed(Rounds.of(kind)) if Rounds.shoots(kind) else float(Rounds.STRUNG.get(kind, 0.0))
	return {
		"DAMAGE": [Weapons.damage_words(damage) if pellets == 1 else "%d × %s" % [pellets, Weapons.damage_words(damage)], damage * pellets],
		"FIRE RATE": ["SINGLE" if single else "%d RPM" % roundi(pace), pace],
		"MAGAZINE": [str(rounds), float(rounds)],
		"RANGE": ["%d M" % roundi(far), far],
		"BULLET": ["%d M/S" % roundi(fast) if fast > 0.0 else "—", fast],
		"KICK": [String.num(kick, 1), kick],
		"SPREAD": [String.num(spread, 1), spread],
		"AIM TIME": ["%.2f S" % raised, raised],
		"RELOAD": ["%.1f S" % load_time, load_time],
		"NOISE": ["%d%%" % roundi(noise), noise],
	}


## The numbers with this build. While another part is looked at, `tried` is the build with that
## one, and what it would change is green or red.
func _show_stats(build: Dictionary, tried: Dictionary = {}) -> void:
	var numbers := _stats_of(_kind, build)
	var next := numbers if tried.is_empty() else _stats_of(_kind, tried)
	for stat: String in numbers:
		var change := float(next[stat][1]) - float(numbers[stat][1])
		var tint := INK
		if next[stat][0] != numbers[stat][0]:
			tint = UiKit.GOOD if (change < 0.0) == (stat in LESS) else UiKit.BAD
		var words := _stat_rows[stat][0] as Label
		words.text = next[stat][0]
		words.add_theme_color_override("font_color", tint)
		var bar := _stat_rows[stat][1] as ColorRect
		bar.color = ACCENT if tint == INK else tint
		# The square root keeps the light weapons readable beside the heaviest.
		bar.size = Vector2(TRACK * sqrt(clampf(float(next[stat][1]) / maxf(float(_best[stat]), 0.0001), 0.0, 1.0)), 4.0)


func _look_at_part(part: String) -> void:
	var build := _build_of(_kind)
	var tried := build.duplicate()
	if part != "":
		tried[_category] = part
	_show_stats(build, tried)


func _finish_label(finish: String) -> String:
	for part: Dictionary in WeaponBuild.PARTS["finish"]:
		if part["id"] == finish:
			return "DEFAULT TACTICAL" if finish == "standard" else String(part["label"])
	return ""


func _step_weapon(way: int) -> void:
	var list := _weapons()
	_show_weapon(list[posmod(list.find(_kind) + way, list.size())])


func _show_weapon(kind: String) -> void:
	if kind == _kind:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var in_slots := focus != null and (_slots.is_ancestor_of(focus) or _shelf.is_ancestor_of(focus))
	_kind = kind
	_shoot = false
	_bench.clear()
	if pack == null:
		WeaponBuild.bench = kind
	_peek = ""
	_reset_view()
	var titles := {}
	for spec: Dictionary in WeaponBuild.CATEGORIES:
		titles[spec["id"]] = String(spec["label"])
	var rows: Array[Array] = []
	for row: Array in [ABOVE, BELOW]:
		rows.append(row.filter(func(place: String) -> bool: return place in WeaponBuild.slots(kind)).map(func(place: String) -> Array: return [place, titles[place]]))
	_slots.deal(rows[0], rows[1])
	_whole = true
	_shelf.visible = false
	_refresh_weapon()
	_fill_slots()
	_mark_choices()
	_look = _look_goal
	_reach = _reach_goal
	var tile := _slots.get_child(0) as Button if _slots.get_child_count() > 0 else null
	if in_slots and tile:
		tile.grab_focus()
	else:
		(_weapon_buttons[kind] as Button).grab_focus()
	_say("DRAG TO TURN     WHEEL TO ZOOM     Q / R CHANGE WEAPON" if not Controller.in_hand() else "RIGHT STICK TO TURN     LB / RB WEAPON     X EXPLODE     RT FIRE     Y LASER")


## Open the shelf for one place on the weapon. The same tile again puts it away.
func _select_category(category: String) -> void:
	if not _whole and category == _category:
		_close_shelf()
		return
	if _explode.open:
		_toggle_explode()
	_whole = false
	_category = category
	_refresh_weapon()
	_fill_shelf()
	_mark_choices()


func _close_shelf() -> void:
	var held := get_viewport().gui_get_focus_owner()
	var tile := _slots.tile(_category)
	if held and tile and _shelf.is_ancestor_of(held):
		tile.grab_focus()
	_whole = true
	_shelf.visible = false
	_refresh_weapon()
	_mark_choices()


## What there is to pick from for one place: all of it in the menu, and out in the world what is
## on the gun, what is in the pack, and nothing at all.
func _choices(category: String) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	var own := String(WeaponBuild.bare(_kind)[category])
	var on := String(_build_of(_kind)[category])
	for part in WeaponBuild.parts(_kind, category):
		var id := String(part["id"])
		var loose := 0 if pack == null or GunParts.place_of(id) == "" else int(pack.count(GunParts.item_of(id)))
		var price := _makes(id) if pack != null and id != on and id != own and loose == 0 else 0
		if pack != null and id != own and id != on and loose == 0 and price == 0:
			continue
		var blurb := String(part["blurb"])
		if blurb.contains("%d"):
			blurb = blurb % WeaponBuild.size_with(id, int(Weapons.spec(_kind)["mag"]))
		var does := GunParts.effect_words(id)
		if price > 0:
			does += "%sBuild one for %d scrap." % ["\n" if does != "" else "", price]
		made.append({
			"id": id, "label": "Build, %d scrap" % price if price > 0 else "Take off" if pack != null and id == own and on != own else Glass.calm(part["label"]),
			"about": blurb if does == "" else "%s\n%s" % [blurb, does],
			"picture": Glass.picture(GunParts.item_of(id)) if GunParts.place_of(id) != "" else null, "count": loose,
		})
	return made


## What a part costs in scrap for somebody who can build it at the bench, or 0.
func _makes(part: String) -> int:
	return SkillTrees.part_cost(CAN_SCRAP) if part == "suppressor" and SkillTrees.modifier("can_maker_bonus") > 0.0 else 0


func _build_part(part: String) -> bool:
	var world: Node = GunParts.world.get_ref() if GunParts.world else null
	var price := _makes(part)
	if world == null or price == 0:
		return false
	# It goes straight onto the gun, and what was there needs the room in the pack.
	if pack.room_for({"id": GunParts.item_of(part), "n": 1}) < 1:
		_say("NO ROOM IN YOUR PACK")
		return false
	if not world.trading.pay(0, price):
		_say("YOU NEED %d SCRAP" % price)
		return false
	pack.add(GunParts.item_of(part))
	SkillTrees.practise("craft")
	return true


func _fill_slots() -> void:
	for category: String in ABOVE + BELOW:
		if category not in WeaponBuild.slots(_kind):
			continue
		var on := String(_build_of(_kind)[category])
		var words := ""
		for part in WeaponBuild.parts(_kind, category):
			if String(part["id"]) == on:
				words = Glass.calm(part["label"])
		var badge := ""
		if pack != null:
			var spare := _choices(category).filter(func(row: Dictionary) -> bool: return int(row["count"]) > 0).size()
			badge = "%d in pack" % spare if spare > 0 else ""
			# A blueprint mod covers what is fitted under it.
			var over := WeaponBuild.Mods.holding(_kind, category)
			if over != "":
				badge = "mod on top"
		_slots.fill(category, words, Glass.picture(GunParts.item_of(on)) if GunParts.place_of(on) != "" else null, badge)


func _fill_shelf() -> void:
	var title := ""
	for spec: Dictionary in WeaponBuild.CATEGORIES:
		if spec["id"] == _category:
			title = String(spec["label"])
	var rows := _choices(_category)
	var note := ""
	if pack != null and rows.all(func(row: Dictionary) -> bool: return int(row["count"]) == 0):
		note = ("Nothing in your pack fits here." if rows.size() < 2 else "Nothing else in your pack fits here.") + " Parts turn up in crates, lockers and wrecks, and on guns you find."
	var build := _build_of(_kind)
	_shelf.deal(title, rows, String(build[_category]), note, WeaponBuild.side_slots(_kind) if _category == "side" else 1, int(build["side_slot"]))


func _pick_part(part: String) -> void:
	_whole = false
	_peek = ""
	var was := String(_build_of(_kind)[_category])
	if was == part:
		return
	if pack == null:
		WeaponBuild.set_draft(_kind, _category, part)
	elif part == String(WeaponBuild.bare(_kind)[_category]):
		if not GunParts.take_off(_kind, _category):
			return
	elif _makes(part) > 0 and int(pack.count(GunParts.item_of(part))) == 0 and not _build_part(part):
		return
	elif not GunParts.fit(_kind, part, pack):
		_say("THAT PART IS NOT IN YOUR PACK")
		return
	WorldSfx.play_2d("gunsmith_snap", -7.0)
	_refresh_weapon()
	_fill_slots()
	_fill_shelf()
	_mark_choices()
	for spec in WeaponBuild.parts(_kind, _category):
		if spec["id"] == part:
			_say("FITTED  %s" % spec["label"])


func _pick_finish(finish: String) -> void:
	if finish in LIVE_SKINS:
		_pick_skin(finish)
		return
	if Career.is_mastery_finish(finish) and not Career.finish_unlocked(_kind, finish):
		_say("LOCKED  %s" % _finish_label(finish))
		return
	_peek = ""
	if String(_build_of(_kind)["finish"]) != finish:
		WorldSfx.play_2d("gunsmith_snap", -7.0)
	if pack == null:
		WeaponBuild.set_draft(_kind, "finish", finish)
	else:
		WeaponBuild.apply_finish(_kind, finish)
	_refresh_weapon()
	_mark_choices()
	_say("FINISH  %s" % _finish_label(finish))


## Equip a live skin and save it at once, so the next hand to hold this weapon has it. A locked
## one is only shown.
func _pick_skin(finish: String) -> void:
	WorldSfx.play_2d("gunsmith_snap", -7.0)
	var words := ""
	if Career.finish_unlocked(_kind, finish):
		_peek = ""
		var done := WeaponBuild.equip_finish(_kind, finish)
		words = "EQUIPPED  %s" % _finish_label(finish) if done else "COULD NOT SAVE. NOTHING WAS CHANGED."
	else:
		_peek = finish
		words = "PREVIEW ONLY.  %s UNLOCKS AT %d KILLS WITH THIS WEAPON" % [_finish_label(finish), _kills_for(finish)]
	_refresh_weapon()
	_mark_choices()
	_say(words)


func _kills_for(finish: String) -> int:
	for tier: Dictionary in Career.TIERS:
		if tier["id"] == finish:
			return int(tier["kills"])
	return 0


func _mark_skins(fitted: String) -> void:
	var worn := WeaponBuild.finish_of(_kind)
	for pick: Button in _skins.get_children():
		var finish := String(pick.name)
		var locked := not Career.finish_unlocked(_kind, finish)
		var note := "EQUIPPED" if finish == worn else "EQUIP"
		if locked:
			note = "LOCKED  %d / %d" % [mini(Career.weapon_kills(_kind), _kills_for(finish)), _kills_for(finish)]
		pick.text = "%s\n%s" % [_finish_label(finish), note]
		_mark(pick, finish == fitted and _peek == "")
		if finish == _peek:
			pick.add_theme_stylebox_override("normal", _panel(Color("3A2C14"), AMBER, 8, 4))
		pick.add_theme_color_override("font_color", MUTED if locked and finish != _peek else INK)


func _pick_slot(slot: int) -> void:
	if int(_build_of(_kind)["side_slot"]) != slot:
		WorldSfx.play_2d("gunsmith_snap", -7.0)
	WeaponBuild.set_draft_slot(_kind, slot)
	if pack != null:
		WeaponBuild.save_drafts()
	_refresh_weapon()
	_fill_shelf()
	_mark_choices()
	_say("RAIL POSITION %d" % (slot + 1))


## Where a pad's D-pad goes from each panel. Left to itself, focus skips the tiles and jumps from
## the last card to the way out.
func _link_focus() -> void:
	var weapon := _weapon_buttons[_kind] as Button
	var over := _slots.row(false)
	var under := _slots.row(true)
	var first: Button = over[0] if not over.is_empty() else (under[0] if not under.is_empty() else _explode_button)
	var aside: Button = _skins.get_child(0)
	if _shelf.visible and not _shelf.cards().is_empty():
		aside = _shelf.card(String(_build_of(_kind)[_category]))
		if aside == null:
			aside = _shelf.cards()[0]
	var names := _weapon_buttons.values()
	for button: Button in names:
		_link(button, SIDE_RIGHT, first)
	_link(names[0], SIDE_TOP, _save_button)
	_link(names[-1], SIDE_BOTTOM, _explode_button)
	for button: Button in _save_button.get_parent().get_children():
		_link(button, SIDE_BOTTOM, aside)
	_link(_save_button, SIDE_LEFT, over[-1] if not over.is_empty() else weapon)
	for row: Array[Button] in [over, under]:
		var other := under if row == over else over
		for i in row.size():
			var across: Button = other[mini(i, other.size() - 1)] if not other.is_empty() else null
			_link(row[i], SIDE_LEFT, row[i - 1] if i > 0 else weapon)
			_link(row[i], SIDE_RIGHT, row[i + 1] if i + 1 < row.size() else aside)
			_link(row[i], SIDE_TOP, _save_button if row == over or across == null else across)
			_link(row[i], SIDE_BOTTOM, across if row == over and across else _bar_buttons()[clampi(i + 1, 0, 4)])
	var bar := _bar_buttons()
	for i in bar.size():
		_link(bar[i], SIDE_TOP, under[clampi(i - 1, 0, under.size() - 1)] if not under.is_empty() else first)
		_link(bar[i], SIDE_LEFT, bar[i - 1] if i > 0 else weapon)
		_link(bar[i], SIDE_RIGHT, bar[i + 1] if i + 1 < bar.size() else _skins.get_child(2))
	var active := _slots.tile(_category)
	if active == null:
		active = first
	var cards := _shelf.cards() if _shelf.visible else ([] as Array[Button])
	var turns := _shelf.turns() if _shelf.visible else ([] as Array[Button])
	for i in cards.size():
		if i % Shelf.COLUMNS == 0:
			_link(cards[i], SIDE_LEFT, active)
		if i < Shelf.COLUMNS:
			_link(cards[i], SIDE_TOP, turns[0] if not turns.is_empty() else _save_button)
		if i + Shelf.COLUMNS >= cards.size():
			_link(cards[i], SIDE_BOTTOM, _skins.get_child(mini(i % Shelf.COLUMNS, 1)))
	for turn in turns:
		_link(turn, SIDE_TOP, _save_button)
		_link(turn, SIDE_BOTTOM, aside)
	for i in _skins.get_child_count():
		var pick := _skins.get_child(i) as Button
		if i % 2 == 0:
			_link(pick, SIDE_LEFT, under[-1] if not under.is_empty() else _next_button)
		if i < 2:
			_link(pick, SIDE_TOP, cards[-1] if not cards.is_empty() else _save_button)
		else:
			_link(pick, SIDE_BOTTOM, _swatches.get_child(0 if i == 2 else SWATCH_COLUMNS / 2))
	for i in _swatches.get_child_count():
		var chip := _swatches.get_child(i) as Button
		if i % SWATCH_COLUMNS == 0:
			_link(chip, SIDE_LEFT, _next_button)
		if i < SWATCH_COLUMNS:
			_link(chip, SIDE_TOP, _skins.get_child(2 if i < SWATCH_COLUMNS / 2 else 3))


func _link(from: Control, side: Side, to: Control) -> void:
	from.set_focus_neighbor(side, from.get_path_to(to))


## Light up what is chosen, in place, so the button that was pressed keeps its focus.
func _mark_choices() -> void:
	var build := _build_of(_kind)
	_slots.mark("" if _whole else _category)
	for chip: Button in _swatches.get_children():
		if Career.is_mastery_finish(chip.name):
			chip.disabled = not Career.finish_unlocked(_kind, chip.name)
		_mark(chip, chip.name == String(build["finish"]))
	_mark_skins(String(build["finish"]))
	_finish_name.text = "FINISH   " + _finish_label(String(build["finish"]))
	for kind: String in _weapon_buttons:
		var button := _weapon_buttons[kind] as Button
		button.text = String(Weapons.spec(kind)["label"]) + ("  •" if pack == null and WeaponBuild.unsaved(kind) else "")
		_mark(button, kind == _kind)
	var changed := pack == null and WeaponBuild.unsaved(_kind)
	_title.text = "%s%s" % [Weapons.spec(_kind)["label"], "  /  PREVIEW ONLY" if _peek != "" else ("  /  NOT SAVED YET" if changed else "")]
	if pack == null:
		_save_button.text = "SAVE" if WeaponBuild.unsaved() else "SAVED"
		_mark(_save_button, WeaponBuild.unsaved())
	_link_focus()


func _save() -> void:
	if WeaponBuild.save_drafts():
		_say("SAVED")
	else:
		_say("COULD NOT SAVE. NOTHING WAS CHANGED.")
	_mark_choices()


func _leave() -> void:
	if pack != null:
		left.emit()
		return
	if WeaponBuild.unsaved() and not _leave_armed:
		_say("CHANGES ARE NOT SAVED. GO BACK AGAIN TO DROP THEM.")
		_leave_armed = true
		return
	WeaponBuild.reset_drafts()
	Boot.map_open = false
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _say(text: String) -> void:
	_status.text = text
	_leave_armed = false


func _mark(button: Button, on: bool) -> void:
	var margin := int((button.get_theme_stylebox("hover") as StyleBoxFlat).content_margin_top)
	button.add_theme_stylebox_override("normal", _panel(UiKit.AMBER_DEEP, ACCENT, 8, margin) if on else _panel(UiKit.WELL, UiKit.LINE, 8, margin))


func _button(text: String, action: Callable, size := 15, margin := 8) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 40
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font(700))
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_constant_override("h_separation", 10)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, INK)
	button.add_theme_stylebox_override("normal", _panel(UiKit.WELL, UiKit.LINE, 8, margin))
	button.add_theme_stylebox_override("hover", _panel(UiKit.CARD_HOT, AMBER, 8, margin))
	button.add_theme_stylebox_override("pressed", _panel(UiKit.AMBER_DEEP, AMBER, 8, margin))
	button.add_theme_stylebox_override("disabled", _panel(Color(UiKit.WELL, 0.5), Color(UiKit.LINE, 0.4), 8, margin))
	var ring := _panel(Color.TRANSPARENT, INK, 8, margin)
	ring.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", ring)
	if action.is_valid():
		button.pressed.connect(action)
	return button


func _label(text: String, size: int, color: Color, weight: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel(fill: Color, edge: Color, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	style.content_margin_left = margin + 4
	style.content_margin_right = margin + 4
	return style


func _font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	return _fonts[weight] as Font
