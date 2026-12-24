extends Node3D

## Fast-travel landmarks for the four open-world regions: the posts in the world, the
## unlocks saved on this computer, and a safe place to stand after a jump.

const Regions := preload("res://scripts/world_regions.gd")
const SAVE := "user://world_progress.cfg"
const POST := Color("7BD6FF")
const LOCKED := Color("8A9094")
const RING := 1.15

var zone: Node3D
var unlocked: Dictionary = {}  # id -> true
var _posts: Dictionary = {}  # id -> Node3D


func _ready() -> void:
	load_unlocks()


func load_unlocks() -> void:
	unlocked.clear()
	for point in Regions.waypoints():
		if point.get("start", false):
			unlocked[String(point["id"])] = true
	var file := ConfigFile.new()
	if file.load(SAVE) != OK:
		return
	var saved: Variant = file.get_value("waypoints", "unlocked", PackedStringArray())
	if saved is PackedStringArray:
		for id in saved:
			if not Regions.waypoint_by_id(String(id)).is_empty():
				unlocked[String(id)] = true
	elif saved is Array:
		for id in saved:
			if not Regions.waypoint_by_id(String(id)).is_empty():
				unlocked[String(id)] = true


func save_unlocks() -> void:
	var file := ConfigFile.new()
	file.load(SAVE)
	var ids := PackedStringArray()
	for point in Regions.waypoints():
		var id := String(point["id"])
		if unlocked.get(id, false):
			ids.append(id)
	file.set_value("waypoints", "unlocked", ids)
	if file.save(SAVE) != OK:
		push_warning("Could not save fast-travel waypoints")


func is_unlocked(id: String) -> bool:
	return unlocked.get(id, false) == true


## True when this visit unlocked a new waypoint.
func discover(spot: Vector3) -> String:
	var here := Vector2(spot.x, spot.z)
	var found := ""
	var region: Dictionary = Regions.region_at(here)
	var by_region: Dictionary = Regions.waypoint_for_region(String(region.get("id", "")))
	if not by_region.is_empty() and _unlock(String(by_region["id"])):
		found = String(by_region["id"])
	for point in Regions.waypoints():
		var at: Vector2 = point["at"]
		if here.distance_to(at) <= Regions.WAYPOINT_RANGE and _unlock(String(point["id"])):
			found = String(point["id"])
	if found != "":
		save_unlocks()
		_paint()
	return found


func stand_at(id: String) -> Vector3:
	var point: Dictionary = Regions.waypoint_by_id(id)
	if point.is_empty() or zone == null:
		return Vector3.ZERO
	var at: Vector2 = point["at"]
	var y: float = zone.height_at(at.x, at.y)
	var from: Vector3 = zone.to_global(Vector3(at.x, y + 8.0, at.y))
	var to: Vector3 = zone.to_global(Vector3(at.x, y - 8.0, at.y))
	var space := zone.get_world_3d().direct_space_state if zone.get_world_3d() else null
	if space:
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
		if not hit.is_empty():
			y = zone.to_local(hit["position"]).y
	return Vector3(at.x, y + 0.12, at.y)


func build() -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_posts.clear()
	if zone == null:
		return
	for point in Regions.waypoints():
		_posts[String(point["id"])] = _make_post(point)
	_paint()


func _unlock(id: String) -> bool:
	if id == "" or unlocked.get(id, false):
		return false
	unlocked[id] = true
	return true


func _make_post(point: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = String(point["id"])
	add_child(root)
	var stand := stand_at(String(point["id"]))
	root.global_position = zone.to_global(stand)
	root.rotation.y = float(point.get("yaw", 0.0))
	var shaft := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.12
	tube.bottom_radius = 0.16
	tube.height = 3.4
	tube.radial_segments = 10
	shaft.mesh = tube
	shaft.position.y = 1.7
	shaft.material_override = Boot.unshaded(POST)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shaft)
	var cap := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.38
	ball.height = 0.76
	cap.mesh = ball
	cap.position.y = 3.55
	cap.material_override = Boot.unshaded(POST)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(cap)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RING - 0.12
	torus.outer_radius = RING
	torus.rings = 16
	torus.ring_segments = 12
	ring.mesh = torus
	ring.position.y = 0.06
	ring.material_override = Boot.unshaded(POST)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var tag := Label3D.new()
	tag.text = String(point["name"])
	tag.font_size = 48
	tag.pixel_size = 0.012
	tag.position = Vector3(0, 4.15, 0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color("FFF4D6")
	tag.outline_modulate = Color(0, 0, 0, 0.8)
	tag.outline_size = 8
	root.add_child(tag)
	return root


func _paint() -> void:
	for point in Regions.waypoints():
		var id := String(point["id"])
		var root: Node3D = _posts.get(id)
		if root == null:
			continue
		var tint := POST if is_unlocked(id) else LOCKED
		for child in root.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).material_override = Boot.unshaded(tint)
