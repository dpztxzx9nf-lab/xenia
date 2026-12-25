extends Control

# Local corner minimap. No interaction. Follows the player and shows a nearby radius.

const VIEW := 220.0
const LOCAL_SIZE := 90.0
const MARK_LAYER := 2

const Regions := preload("res://scripts/world_regions.gd")
const FullMap := preload("res://scripts/vehicles/highway_map.gd")
## Places within this many metres show at the rim, to say which way they are.
const SIGHT := 170.0

var play_root: Node3D
var zone: Node3D
var buggies: Dictionary = {}
var _cam: Camera3D
var _icons: Control
var _region: Label
var _mark_nodes: Array[MeshInstance3D] = []
var _player_pin: MeshInstance3D
var _zombie_pins: Array[MeshInstance3D] = []


func _ready() -> void:
	custom_minimum_size = Vector2(VIEW, VIEW)
	size = Vector2(VIEW, VIEW)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var frame := ColorRect.new()
	frame.color = Color(0.08, 0.05, 0.06, 0.72)
	frame.size = Vector2(VIEW, VIEW)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	var vp_box := SubViewportContainer.new()
	vp_box.stretch = true
	vp_box.size = Vector2(VIEW, VIEW)
	vp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vp_box)

	var vp := SubViewport.new()
	vp.own_world_3d = false
	vp.transparent_bg = false
	vp.size = Vector2i(int(VIEW), int(VIEW))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp_box.add_child(vp)

	_cam = Camera3D.new()
	_cam.current = true
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = LOCAL_SIZE
	_cam.near = 0.2
	_cam.far = 42.0
	_cam.cull_mask = 0xFFFFF
	vp.add_child(_cam)

	_player_pin = _pin(Color("1AA6B8"), 3.2)
	_icons = Control.new()
	_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icons.size = Vector2(VIEW, VIEW)
	_icons.draw.connect(_draw_icons)
	add_child(_icons)

	_region = Label.new()
	_region.position = Vector2(8, VIEW - 22)
	_region.size = Vector2(VIEW - 16, 18)
	_region.add_theme_font_size_override("font_size", 12)
	_region.add_theme_color_override("font_color", Color("FFF4D6"))
	_region.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_region)


func _process(_delta: float) -> void:
	if play_root == null or _cam == null:
		return
	var player := play_root.get("player") as Node3D
	if player == null:
		return
	var up := Boot.surface_up(player.global_position)
	var look_up := -player.global_transform.basis.z
	look_up = look_up - up * look_up.dot(up)
	if look_up.length() < 0.001:
		look_up = up.cross(Vector3.RIGHT)
	_cam.global_position = player.global_position + up * 28.0
	_cam.look_at(player.global_position, look_up.normalized())
	_player_pin.global_position = player.global_position + up * 4.0
	_sync_zombies(player)
	_sync_marks()
	if _region and zone:
		var local: Vector3 = zone.to_local(player.global_position)
		_region.text = String(Regions.region_at(Vector2(local.x, local.z))["name"]).to_upper()
	if _icons:
		_icons.queue_redraw()


func _draw_icons() -> void:
	if play_root == null or _icons == null:
		return
	var player := play_root.get("player") as Node3D
	if player == null:
		return
	var origin := player.global_position
	var up := Boot.surface_up(origin)
	var look := -player.global_transform.basis.z
	look = look - up * look.dot(up)
	if look.length() < 0.001:
		look = up.cross(Vector3.RIGHT)
	look = look.normalized()
	var right := look.cross(up).normalized()
	var mid := Vector2(VIEW, VIEW) * 0.5
	var scale := VIEW / LOCAL_SIZE
	if zone:
		for region in Regions.all():
			for poi: Dictionary in region["pois"]:
				var place: Vector2 = poi["at"]
				var here := zone.to_local(origin)
				if place.distance_to(Vector2(here.x, here.z)) > SIGHT:
					continue
				var gap: Vector3 = zone.to_global(Vector3(place.x, here.y, place.y)) - origin
				var spot := (Vector2(gap.dot(right), -gap.dot(look)) * scale).limit_length(VIEW * 0.5 - 14.0)
				FullMap.badge(_icons, poi["icon"], mid + spot, poi["tint"])
	if play_root and play_root.get("_drop_view"):
		var drop: Vector2 = play_root._drop_view.drop_map_spot()
		if drop.is_finite() and zone:
			var here := zone.to_local(origin)
			var gap: Vector3 = zone.to_global(Vector3(drop.x, here.y, drop.y)) - origin
			var mark := (Vector2(gap.dot(right), -gap.dot(look)) * scale).limit_length(VIEW * 0.5 - 12.0)
			_icons.draw_circle(mid + mark, 6.0, Color("FF8A2A"))
			_icons.draw_circle(mid + mark, 6.0, Color("FFF4D6"), false, 1.4)
	for id: Variant in buggies:
		var buggy: Node3D = buggies[id]
		if not is_instance_valid(buggy):
			continue
		var delta: Vector3 = buggy.global_position - origin
		var flat := Vector2(delta.dot(right), -delta.dot(look))
		var at := mid + (flat * scale).limit_length(VIEW * 0.5 - 10.0)
		var nose := -buggy.global_transform.basis.z
		var heading := Vector2(nose.dot(right), -nose.dot(look))
		if heading.length() < 0.001:
			heading = Vector2.UP
		heading = heading.normalized()
		var side := Vector2(-heading.y, heading.x)
		var tip := at + heading * 7.0
		var left := at - heading * 5.0 + side * 4.0
		var back := at - heading * 5.0 - side * 4.0
		_icons.draw_colored_polygon(PackedVector2Array([tip, left, back]), Color("F56B1A"))
		_icons.draw_polyline(PackedVector2Array([tip, left, back, tip]), Color("FFF4D6"), 1.2)


func _pin(color: Color, radius: float) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	inst.mesh = mesh
	inst.material_override = Boot.unshaded(color)
	inst.layers = MARK_LAYER
	play_root.add_child(inst)
	return inst


func _sync_zombies(player: Node3D) -> void:
	var zombies := get_tree().get_nodes_in_group("zombies")
	while _zombie_pins.size() < zombies.size():
		_zombie_pins.append(_pin(Color("8FA36A"), 2.2))
	for i in _zombie_pins.size():
		if i < zombies.size() and is_instance_valid(zombies[i]):
			var near: bool = player.global_position.distance_to(zombies[i].global_position) < LOCAL_SIZE
			_zombie_pins[i].visible = near and zombies[i].get("asleep") != true  # Nobody can tell it from a body.
			_zombie_pins[i].global_position = zombies[i].global_position + Boot.surface_up(zombies[i].global_position) * 3.0
		else:
			_zombie_pins[i].visible = false


func _sync_marks() -> void:
	while _mark_nodes.size() < Boot.location_marks.size():
		var inst := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 2.4
		mesh.height = 4.8
		inst.mesh = mesh
		inst.material_override = Boot.unshaded(Color("F7B317"))
		inst.layers = MARK_LAYER
		play_root.add_child(inst)
		_mark_nodes.append(inst)
	var player := play_root.get("player") as Node3D
	for i in _mark_nodes.size():
		if i >= Boot.location_marks.size():
			_mark_nodes[i].visible = false
			continue
		var mark: Vector3 = Boot.location_marks[i]
		if Boot.flat_world:
			_mark_nodes[i].visible = false
			if zone and player:
				_mark_nodes[i].global_position = zone.to_global(Vector3(mark.x, zone.to_local(player.global_position).y + 4.0, mark.z))
		else:
			_mark_nodes[i].global_position = mark * (Boot.PLANET_RADIUS + 2.0)
		var near := player != null and player.global_position.distance_to(_mark_nodes[i].global_position) < LOCAL_SIZE
		_mark_nodes[i].visible = near
