extends "res://tools/qa_open_world.gd"
## Finds where somebody could be hiding in each furnished room of the map: under a roof, far from the
## way in, with a way out on foot. Prints rows for scripts/survivors/hiding_spots.gd, to pick from.
## godot --headless --path godot res://tools/find_hiding_spots.tscn -- --no-signin

const Room := preload("res://scripts/world_gen/poi_interiors/poi_room.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

const CELL := 0.5
const WIDTH := 0.3
const MOST := 14000

var _shape := CapsuleShape3D.new()
var _skip: Array[RID] = []


func _ready() -> void:
	Engine.max_fps = 0
	_shape.radius = WIDTH
	_shape.height = 1.2
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(24)
	for room: Room in p.get_node("PoiInteriors").rooms:
		await _look_in(room)
	print("DONE")
	get_tree().quit()


func _look_in(room: Room) -> void:
	put(p.zone.to_local(room.global_transform * Vector3(0, 0.3, 0)))
	await ticks(30)
	_skip = [p.player.get_rid(), p._footing.get_rid()]
	for door: Node in p.find_children("*", "", true, false):
		if door is Door and door is CollisionObject3D:
			_skip.append(door.get_rid())
	# From outdoors, on foot, to wherever that leads.
	var from := Vector3.INF
	for far: float in [9.0, 12.0, 16.0, 21.0, 28.0]:
		for k in 12:
			var way := Vector3.BACK.rotated(Vector3.UP, k * TAU / 12.0) * far
			var at := _floor(room.global_transform * (way + Vector3.UP * 3.0), 8.0)
			if at.is_finite() and not _roofed(at) and _free(at):
				from = at
				break
		if from.is_finite():
			break
	if not from.is_finite():
		print("NONE ", room.pad, " ", room.archetype)
		return
	var known := {}
	var queue: Array = [[from, 0.0, null, true]]
	known[_key(from)] = true
	var rows: Array = []
	var next := 0
	while next < queue.size() and next < MOST:
		var row: Array = queue[next]
		var at: Vector3 = row[0]
		if row[1] > 0.0:
			rows.append([row[1], next])
		for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var to := _floor(at + way * CELL + Vector3.UP * 0.5, 1.2)
			if not to.is_finite() or absf(to.y - at.y) > 0.42 or known.has(_key(to)) or room.to_local(to).slide(Vector3.UP).length() > 34.0:
				continue
			if not _free(to):
				continue
			known[_key(to)] = true
			var roof := _roofed(to)
			queue.append([to, row[1] + CELL if roof else 0.0, next, not roof])
		next += 1
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var told := 0
	var had: Array[Vector3] = []
	for pick: Array in rows:
		var at: Vector3 = queue[pick[1]][0]
		if had.any(func(other: Vector3) -> bool: return other.distance_to(at) < 5.0) or room.to_local(at).length() > 16.0:
			continue
		var back := _wall(at)
		if back == Vector3.ZERO:
			continue
		had.append(at)
		# The first step under the open sky on the way out.
		var k: Variant = pick[1]
		var beyond := 0
		while k != null and beyond < 6:
			if queue[k][3]:
				beyond += 1
			var up: Variant = queue[k][2]
			if up == null:
				break
			k = up
		var spot: Vector3 = p.zone.to_local(at)
		var out: Vector3 = p.zone.to_local(queue[k][0])
		var yaw := atan2(back.x, back.z)
		print("ROW [&\"%s\", Vector3(%.2f, %.2f, %.2f), %.2f, Vector3(%.2f, %.2f, %.2f)],  # %s, %.0f m in" % [room.pad, spot.x, spot.y, spot.z, yaw, out.x, out.y, out.z, room.archetype, pick[0]])
		told += 1
		if told >= 3:
			break
	if told == 0:
		print("NONE ", room.pad, " ", room.archetype, " steps ", queue.size())


func _key(at: Vector3) -> Vector3i:
	return Vector3i(roundi(at.x / CELL), roundi(at.y / 1.5), roundi(at.z / CELL))


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, _skip))


func _floor(from: Vector3, deep: float) -> Vector3:
	var hit := _ray(from, from + Vector3.DOWN * deep)
	return Vector3.INF if hit.is_empty() else hit["position"]


func _roofed(at: Vector3) -> bool:
	return not _ray(at + Vector3.UP * 0.6, at + Vector3.UP * 9.0).is_empty()


func _free(at: Vector3) -> bool:
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = _shape
	ask.collision_mask = 1
	ask.exclude = _skip
	ask.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.02)
	return p.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


## Away from the nearest wall behind, or nothing in the middle of a room.
func _wall(at: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var gap := 0.95
	for k in 8:
		var way := Vector3.BACK.rotated(Vector3.UP, k * TAU / 8.0)
		var hit := _ray(at + Vector3.UP * 0.9, at + Vector3.UP * 0.9 + way * gap)
		if not hit.is_empty():
			gap = (hit["position"] as Vector3).distance_to(at + Vector3.UP * 0.9)
			best = way
	return best
