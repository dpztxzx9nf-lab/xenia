extends Control

# Full map. Drag pans, wheel zooms, a click sets the one waypoint, right click or a click on it
# clears it. With a controller the map moves under a mark in its middle: the sticks move it, the
# triggers zoom, A does there what a click does, X clears, and the D-pad goes through the places.
# The live open world shows its real country: on Planet Xenia in globe_map_3d.gd, or flat in
# world_map.gd, as the player likes. G or the switch at the top changes over. Both share the
# list of places. Other places are on the small globe below.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const WorldMap := preload("res://scripts/world_gen/world_map.gd")
const GlobeMap := preload("res://scripts/world_gen/globe_map_3d.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const MINI_RADIUS := 1.0
const MIN_ZOOM := 1.28
const MAX_ZOOM := 6.8
const DRAG_PX := 6.0
const SWITCH := Vector2(164, 36)
const STICK_DEAD := 0.18
const STICK_SPEED := 760.0  # Pixels a second with a stick all the way over.
const TRIGGER_ZOOM := 3.2  # How many times closer in a second.

var play_root: Node3D
var zone: Node3D
var buggies: Dictionary = {}
var _roads: Control
var _ways: Control
var _world: WorldMap  # Only in the live open world, as are the next three.
var _globe: GlobeMap
var _switch: Control
var _sides: Array[Button] = []
var _mark: Control  # What a controller points with.
var _axes: Dictionary[int, float] = {}
var _pivot: Node3D
var _cam: Camera3D
var _vp: SubViewport
var _player_mark: MeshInstance3D
var _place_marks: Array[MeshInstance3D] = []
var _zoom := 3.6
var _pressing := false
var _dragged := false
var _press_pos := Vector2.ZERO
var _grab_local := Vector3.ZERO
var _has_grab := false

static var _likes_flat := false  # Kept until the game closes.


func _add_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in 140:
		var star := ColorRect.new()
		var bright := 0.55 + rng.randf() * 0.45
		star.color = Color(bright, bright, 0.92 + rng.randf() * 0.08, 1.0)
		var s := 1.0 + rng.randf() * 2.0
		star.size = Vector2(s, s)
		star.position = Vector2(rng.randf() * 1600.0, rng.randf() * 900.0)
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(star)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if Boot.flat_world:
		_build_world_maps()
		return

	var space := ColorRect.new()
	space.color = Color(0.02, 0.02, 0.05, 1.0)
	space.set_anchors_preset(Control.PRESET_FULL_RECT)
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(space)
	_add_stars()

	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.size = Vector2i(1600, 900)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var view := TextureRect.new()
	view.name = "GlobeView"
	view.texture = _vp.get_texture()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(view)
	add_child(_vp)
	_fit_view()

	var world := Node3D.new()
	_vp.add_child(world)
	_pivot = Node3D.new()
	_pivot.rotation = Vector3(0.25, 0.3, 0.0)
	world.add_child(_pivot)

	var globe := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = MINI_RADIUS
	mesh.height = MINI_RADIUS * 2.0
	mesh.radial_segments = 48
	mesh.rings = 24
	globe.mesh = mesh
	globe.material_override = Boot.matte(Boot.GROUND)
	_pivot.add_child(globe)

	_player_mark = _dot(Color("1AA6B8"), 0.07)
	_pivot.add_child(_player_mark)

	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = 40.0
	_cam.near = 0.02
	world.add_child(_cam)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-28, 140, 0)
	world.add_child(light)
	_apply_cam()

	var hint := Label.new()
	hint.text = "DRAG  PAN    WHEEL  ZOOM    CLICK  WAYPOINT / TRAVEL    RIGHT CLICK  CLEAR    M / ESC  CLOSE"
	hint.position = Vector2(400, 860)
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color.WHITE)
	add_child(hint)
	_roads = Control.new()
	_roads.name = "RoadMap"
	_roads.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roads.set_script(load("res://scripts/vehicles/highway_map.gd"))
	add_child(_roads)
	_ways = Control.new()
	_ways.name = "WaypointMap"
	_ways.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ways.set_script(load("res://scripts/region_waypoint_map.gd"))
	add_child(_ways)


func _build_world_maps() -> void:
	_world = WorldMap.new()
	_world.name = "RoadMap"
	_world.play_root = play_root
	_globe = GlobeMap.new()
	_globe.name = "GlobeMap"
	_globe.map = _world
	_globe.place_picked.connect(_pick_place.bind(true))
	add_child(_globe)
	add_child(_world)
	_switch = Control.new()
	_switch.name = "MapSwitch"
	_switch.size = SWITCH
	_switch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_switch)
	var group := ButtonGroup.new()
	for i in 2:
		var side := Button.new()
		side.text = ["Globe", "Flat"][i]
		side.toggle_mode = true
		side.button_group = group
		side.focus_mode = Control.FOCUS_NONE
		side.tooltip_text = "G"
		side.position = Vector2(i * SWITCH.x * 0.5, 0)
		side.size = Vector2(SWITCH.x * 0.5, SWITCH.y)
		side.add_theme_font_size_override("font_size", 16)
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var on := state.ends_with("pressed")
			var box := StyleBoxFlat.new()
			box.bg_color = Pins.GOLD if on else (UiKit.CARD_HOT if state == "hover" else UiKit.CARD)
			box.corner_radius_top_left = 0 if i else 14
			box.corner_radius_bottom_left = 0 if i else 14
			box.corner_radius_top_right = 14 if i else 0
			box.corner_radius_bottom_right = 14 if i else 0
			side.add_theme_stylebox_override(state, box)
			side.add_theme_color_override("font_%s_color" % state if state != "normal" else "font_color", Pins.SLATE if on else Pins.INK)
		side.pressed.connect(show_flat.bind(i == 1))
		_switch.add_child(side)
		_sides.append(side)
	_mark = Control.new()
	_mark.name = "Mark"
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	add_child(_mark)
	visibility_changed.connect(_world.set.bind(&"selected", &""))
	visibility_changed.connect(func() -> void: _axes.clear())
	show_flat(_likes_flat)


## Change between Planet Xenia and the flat map.
func show_flat(on: bool) -> void:
	if _world == null:
		return
	_likes_flat = on
	_world.flat = on
	_globe.visible = not on
	_sides[int(on)].set_pressed_no_signal(true)
	_sides[int(not on)].set_pressed_no_signal(false)
	_arrange()


func _arrange() -> void:
	var room := get_viewport_rect().size
	_globe.position = Vector2.ZERO
	_globe.size = Vector2(room.x - WorldMap.SIDE_WIDE, room.y)
	_switch.position = Vector2(room.x - SWITCH.x - 20.0, _world._sheet.position.y - 4.0)


## A pin on the globe travels at once, as on the flat map. A row in the list, or a place that
## cannot be travelled to, is first brought into view; choosing the same row again travels.
func _pick_place(id: StringName, on_globe: bool) -> void:
	var way := WorldMap.waypoint_at(id)
	if way != "" and _world.is_open(way) and (on_globe or _world.selected == id):
		if play_root and play_root.has_method("fast_travel"):
			play_root.fast_travel(way)
		return
	_world.selected = id
	if _world.flat:
		_world.show_place(id)
	else:
		_globe.go_to_place(id)


func _handle_world(event: InputEvent) -> void:
	if event is InputEventMouse:
		var heat := (_globe.get_node_or_null("HeatmapToggles") if _globe and _globe.visible else null)
		if heat == null and _world:
			heat = _world.get_node_or_null("HeatmapToggles")
		if heat is Control and (heat as Control).visible and (heat as Control).get_global_rect().has_point(event.position):
			return
		_world.hovered_row = _world.row_at(event.position)
		if _world.hovered_row != &"" and event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_pick_place(_world.hovered_row, false)
				return
	if _world.flat:
		_world.handle(event)
	elif event is InputEventMouseButton and event.pressed and not _globe.get_rect().has_point(event.position):
		return
	else:
		_globe.handle(event)


## Where a controller points: the middle of the map.
func middle() -> Vector2:
	return _world._sheet.position + _world._sheet.size * 0.5 if _world.flat else _globe.position + _globe.size * 0.5


func _draw_mark() -> void:
	for look: Array in [[Color(0, 0, 0, 0.6), 5.0], [Color.WHITE, 2.0]]:
		_mark.draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 40, look[0], look[1], true)
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_mark.draw_line(way * 13.0, way * 21.0, look[0], look[1], true)


func _steer(delta: float) -> void:
	_mark.visible = Controller.in_hand()
	_mark.position = middle()
	_globe.pad = _mark.visible
	if not _mark.visible:
		return
	var push := Vector2.ZERO
	for stick: Array in [[JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]]:
		var way := Vector2(_axes.get(stick[0], 0.0), _axes.get(stick[1], 0.0))
		if way.length() > STICK_DEAD:
			push += way.normalized() * pow((minf(way.length(), 1.0) - STICK_DEAD) / (1.0 - STICK_DEAD), 1.6)
	if push != Vector2.ZERO:
		push = push.limit_length() * STICK_SPEED * delta
		_world.selected = &""
		if _world.flat:
			_world.push(push)
		else:
			_globe.push(push)
	var closer: float = _axes.get(JOY_AXIS_TRIGGER_RIGHT, 0.0) - _axes.get(JOY_AXIS_TRIGGER_LEFT, 0.0)
	if absf(closer) > STICK_DEAD:
		var by := pow(TRIGGER_ZOOM, closer * delta)
		if _world.flat:
			_world._zoom_at(middle(), by)
		else:
			_globe.zoom(1.0 / by)


## The next or the one before in the list of places.
func _step_place(by: int) -> void:
	var all: Array = WorldMap.Places.PLACES.keys()
	var at := all.find(_world.selected)
	_world.selected = all[posmod(at + by, all.size()) if at >= 0 else (0 if by > 0 else all.size() - 1)]
	if _world.flat:
		_world.show_place(_world.selected)
	else:
		_globe.go_to_place(_world.selected)


## As a click under the mark. A place out of the list is taken at its word, also while the map is
## still on its way there.
func _press_mark() -> void:
	var id := _world.selected
	if id == &"":
		if _world.flat:
			_world._click(middle(), false)
		else:
			_globe._click(middle())
		return
	var way := WorldMap.waypoint_at(id)
	var spot := WorldMap.Places.flat([id, 0.0, 0.0])
	if way != "" and _world.is_open(way):
		_pick_place(id, false)
	elif Pins.has_waypoint() and Vector2(Pins.waypoint().x, Pins.waypoint().z).distance_to(spot) < 1.0:
		Pins.clear_waypoint()
	else:
		Pins.set_waypoint(Vector3(spot.x, WorldMap.Places.height_at(spot.x, spot.y), spot.y))


func _input(event: InputEvent) -> void:
	if _world == null or not is_visible_in_tree() or not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if event is InputEventJoypadMotion:
		_axes[event.axis] = event.axis_value
		return
	match event.button_index:
		JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			pass
		_:
			return
	# None of them may reach the game behind the map.
	Controller.consume_gameplay_button(event)
	get_viewport().set_input_as_handled()
	if not event.pressed:
		return
	match event.button_index:
		JOY_BUTTON_A:
			_press_mark()
		JOY_BUTTON_X:
			Pins.clear_waypoint()
		JOY_BUTTON_LEFT_SHOULDER:
			_world.toggle_drains()
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT:
			_step_place(-1)
		_:
			_step_place(1)


func _unhandled_input(event: InputEvent) -> void:
	if _world == null or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z:
		_world.toggle_drains()
		get_viewport().set_input_as_handled()
		return
	var asked: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G \
		and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed)
	if asked or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y):
		show_flat(not _world.flat)
		get_viewport().set_input_as_handled()


func _fit_view() -> void:
	var sz := get_viewport_rect().size
	if sz.x < 2.0 or sz.y < 2.0:
		sz = Vector2(1600, 900)
	_vp.size = Vector2i(sz)
	var view := get_node_or_null("GlobeView") as TextureRect
	if view:
		view.set_anchors_preset(Control.PRESET_FULL_RECT)
		view.offset_right = 0.0
		view.offset_bottom = 0.0


func _process(delta: float) -> void:
	if _world:
		if is_visible_in_tree():
			_steer(delta)
		_world.zone = zone
		_world.buggies = buggies
		_arrange()
		return
	_fit_view()
	if play_root == null:
		return
	var player := play_root.find_child("Player", true, false) as Node3D
	if player:
		_player_mark.position = player.global_position.normalized() * (MINI_RADIUS + 0.08)
	_sync_places()
	if _roads:
		_roads.zone = zone
		_roads.buggies = buggies
		_roads.play_root = play_root
		_roads.queue_redraw()
	if _ways:
		_ways.zone = zone
		if play_root and play_root.get("_waypoints"):
			_ways.unlocked = play_root._waypoints.unlocked
		_ways.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _world:
		_handle_world(event)
		accept_event()
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom = clamp(_zoom - 0.28, MIN_ZOOM, MAX_ZOOM)
			_apply_cam()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom = clamp(_zoom + 0.28, MIN_ZOOM, MAX_ZOOM)
			_apply_cam()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_dragged = false
				_press_pos = event.position
				_begin_grab(event.position)
			else:
				if _pressing and not _dragged:
					_click_mark(event.position, false)
				_pressing = false
				_has_grab = false
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_click_mark(event.position, true)
			accept_event()
	elif event is InputEventMouseMotion and _pressing:
		if event.position.distance_to(_press_pos) > DRAG_PX:
			_dragged = true
		if _dragged:
			_follow_grab(event.position)
		accept_event()


func _click_mark(screen: Vector2, remove_only: bool) -> void:
	if not remove_only and _ways and _ways.has_method("hit_id"):
		var way_id := String(_ways.hit_id(screen))
		if way_id != "":
			if play_root and play_root.has_method("fast_travel"):
				play_root.fast_travel(way_id)
			return
	if remove_only:
		Pins.clear_waypoint()
		return
	var hit := _ray_globe(screen)
	if hit == Vector3.ZERO:
		return
	var dir := hit.normalized()
	if Pins.has_waypoint() and Pins.waypoint().angle_to(dir) < 0.045:
		Pins.clear_waypoint()
	else:
		Pins.set_waypoint(dir)


func _begin_grab(screen: Vector2) -> void:
	var hit := _world_hit(screen)
	_has_grab = hit != Vector3.ZERO
	if _has_grab:
		_grab_local = _pivot.to_local(hit).normalized()


func _follow_grab(screen: Vector2) -> void:
	if not _has_grab:
		_begin_grab(screen)
		return
	var target := _world_hit(screen)
	if target == Vector3.ZERO:
		target = _rim_point(screen)
	if target == Vector3.ZERO:
		return
	var current := _pivot.to_global(_grab_local * MINI_RADIUS)
	var from_dir := current.normalized()
	var to_dir := target.normalized()
	var axis := from_dir.cross(to_dir)
	if axis.length_squared() < 0.0000001:
		return
	_pivot.global_rotate(axis.normalized(), from_dir.angle_to(to_dir))


func _in_view(screen: Vector2) -> bool:
	var sz := Vector2(_vp.size)
	return screen.x >= 0.0 and screen.y >= 0.0 and screen.x <= sz.x and screen.y <= sz.y


func _world_hit(screen: Vector2) -> Vector3:
	if not _in_view(screen):
		return Vector3.ZERO
	var from := _cam.project_ray_origin(screen)
	var dir := _cam.project_ray_normal(screen)
	var hit = _intersect_sphere(from, dir, MINI_RADIUS)
	if hit == null:
		return Vector3.ZERO
	return hit


func _rim_point(screen: Vector2) -> Vector3:
	var from := _cam.project_ray_origin(screen)
	var dir := _cam.project_ray_normal(screen)
	var closest := from + dir * (-from.dot(dir))
	if closest.length() < 0.0001:
		return Vector3.ZERO
	return closest.normalized() * MINI_RADIUS


func _ray_globe(screen: Vector2) -> Vector3:
	var hit := _world_hit(screen)
	if hit == Vector3.ZERO:
		return Vector3.ZERO
	return _pivot.to_local(hit).normalized()


func _intersect_sphere(from: Vector3, dir: Vector3, radius: float):
	var b := from.dot(dir)
	var c := from.dot(from) - radius * radius
	var disc := b * b - c
	if disc < 0.0:
		return null
	var t := -b - sqrt(disc)
	if t < 0.0:
		t = -b + sqrt(disc)
	if t < 0.0:
		return null
	return from + dir * t


func _sync_places() -> void:
	while _place_marks.size() < Boot.location_marks.size():
		var mark := _dot(UiKit.AMBER, 0.055)
		_pivot.add_child(mark)
		_place_marks.append(mark)
	for i in _place_marks.size():
		if i < Boot.location_marks.size():
			_place_marks[i].visible = true
			_place_marks[i].position = Boot.location_marks[i] * (MINI_RADIUS + 0.07)
		else:
			_place_marks[i].visible = false


func _apply_cam() -> void:
	_cam.position = Vector3(0.0, 0.1, _zoom)
	_cam.look_at(Vector3.ZERO, Vector3.UP)


func _dot(color: Color, radius: float) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	inst.mesh = mesh
	inst.material_override = Boot.unshaded(color)
	return inst
