extends Control

# Full map. Drag pans, wheel zooms, click marks, right click or click a mark removes it.
# The live open world shows its real country, in world_map.gd. Other places are on the globe.

const WorldMap := preload("res://scripts/world_gen/world_map.gd")
const MINI_RADIUS := 1.0
const MIN_ZOOM := 1.28
const MAX_ZOOM := 6.8
const DRAG_PX := 6.0

var play_root: Node3D
var zone: Node3D
var buggies: Dictionary = {}
var _roads: Control
var _ways: Control
var _world: WorldMap  # Only in the live open world.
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
		_world = WorldMap.new()
		_world.name = "RoadMap"
		_world.play_root = play_root
		add_child(_world)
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
	hint.text = "DRAG  PAN    WHEEL  ZOOM    CLICK  MARK / WAYPOINT    M / ESC  CLOSE"
	hint.position = Vector2(520, 860)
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


func _process(_delta: float) -> void:
	if _world:
		_world.zone = zone
		_world.buggies = buggies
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
		_world.handle(event)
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
	var hit := _ray_globe(screen)
	if hit == Vector3.ZERO:
		return
	var dir := hit.normalized()
	var existing := _mark_near(dir)
	if existing >= 0:
		Boot.location_marks.remove_at(existing)
		return
	if remove_only:
		return
	Boot.location_marks.append(dir)


func _mark_near(dir: Vector3) -> int:
	for i in Boot.location_marks.size():
		if Boot.location_marks[i].angle_to(dir) < 0.045:
			return i
	return -1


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
		var mark := _dot(Color("F7B317"), 0.055)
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
