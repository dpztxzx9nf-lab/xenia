extends "res://tools/qa_open_world.gd"
## Finds standing room for a crowd in every building that one may fill, and writes it down in
## scripts/world_gen/hordes/packed_rooms.gd. Run it again after furniture, walls or stairs change:
## godot --headless --path godot --fixed-fps 60 res://tools/bake_packed_rooms.tscn -- --no-signin
## With --check it writes nothing and says where what is written down no longer fits.

const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")
const OUT := "res://scripts/world_gen/hordes/packed_rooms.gd"
const CELL := 0.4
const APART := 0.95
const MOST := 40
const NEXT: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var body := CapsuleShape3D.new()
var turn: Transform3D  # Of the building that is looked at, in the scene.


func _ready() -> void:
	Engine.max_fps = 0
	seed(3)
	body.radius = 0.3
	body.height = 1.5
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(24)
	clear_all()
	var check := "--check" in OS.get_cmdline_user_args()
	var found: Dictionary[StringName, Dictionary] = {}
	for row: Dictionary in Houses.every_building():
		if found.has(row["what"]):
			continue
		var stand: Transform3D = row["stand"]
		put(stand.origin + stand.basis * Vector3(0, 0.3, 30))
		await ticks(50)
		p.player.health = 100.0
		turn = p.zone.global_transform * stand
		if check:
			_compare(row)
			found[row["what"]] = {}
		else:
			var made := _look_over(row)
			if not made.is_empty():
				found[row["what"]] = made
	if not check:
		_write(found)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func space() -> PhysicsDirectSpaceState3D:
	return p.get_world_3d().direct_space_state


func _breaks(hit: Object) -> bool:
	return hit is CharacterBody3D or hit is RigidBody3D or hit is Node and (hit as Node).is_in_group(&"breakable")


## The floor under a place, no higher than one step over it, and with room to stand there. NAN if not.
func _floor(at: Vector3, up := 0.55, down := 0.7) -> float:
	var ray := PhysicsRayQueryParameters3D.create(turn * (at + Vector3.UP * up), turn * (at + Vector3.DOWN * down), 1)
	var skip: Array[RID] = []
	for attempt in 6:
		ray.exclude = skip
		var hit := space().intersect_ray(ray)
		if hit.is_empty():
			return NAN
		if _breaks(hit["collider"]):
			skip.append(hit["rid"])
			continue
		if hit["normal"].y < 0.6:
			return NAN
		var foot := (turn.affine_inverse() * (hit["position"] as Vector3)).y
		return foot if _free(Vector3(at.x, foot, at.z)) else NAN
	return NAN


func _free(at: Vector3, strict := false) -> bool:
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = body
	ask.transform = Transform3D(Basis.IDENTITY, turn * (at + Vector3.UP * 1.12))
	ask.collision_mask = 1
	return space().intersect_shape(ask, 8).all(func(hit: Dictionary) -> bool: return hit["collider"] is CharacterBody3D or not strict and _breaks(hit["collider"]))


func _zone_of(row: Dictionary) -> AABB:
	var all: AABB = row["zones"][0]
	for zone: AABB in row["zones"]:
		all = all.merge(zone)
	return all


func _doors(row: Dictionary) -> Array[Vector3]:
	var all := _zone_of(row)
	var found: Array[Vector3] = []
	var hung: Array = p.no_fake.doors + p.no_fake.boarded
	for building: Node3D in p.get_node("PoiInteriors").buildings:
		hung.append_array(building.doors)
	for door: Node3D in hung:
		var at: Vector3 = turn.affine_inverse() * door.global_position
		if at.y > 1.5 or at.y < -1.0 or not all.grow(1.0).has_point(at + Vector3.UP):
			continue
		var edge := minf(minf(at.x - all.position.x, all.end.x - at.x), minf(at.z - all.position.z, all.end.z - at.z))
		if edge < 1.3:
			found.append(at)
	return found


func _look_over(row: Dictionary) -> Dictionary:
	var doors := _doors(row)
	if doors.is_empty():
		print("none: ", row["what"], " has no door")
		return {}
	# Out from the doors over every floor that can be walked on.
	var way: Dictionary[Vector3i, float] = {}
	var at_height: Dictionary[Vector3i, float] = {}
	var turns: Array[Vector3i] = []
	var all := _zone_of(row)
	for door in doors:
		for i in range(-2, 3):
			for k in range(-4, 5):
				var spot := Vector3(snappedf(door.x, CELL) + i * CELL, door.y + 0.1, snappedf(door.z, CELL) + k * CELL)
				if not _inside(row, spot):
					continue
				var foot := _floor(spot)
				if not is_nan(foot):
					var cell := Vector3i(roundi(spot.x / CELL), roundi(foot / 1.5), roundi(spot.z / CELL))
					if not way.has(cell):
						way[cell] = 0.0
						at_height[cell] = foot
						turns.append(cell)
	var n := 0
	while n < turns.size() and n < 20000:
		var cell := turns[n]
		n += 1
		for step in NEXT:
			var spot := Vector3((cell.x + step.x) * CELL, at_height[cell], (cell.z + step.y) * CELL)
			if not all.grow(-0.2).has_point(Vector3(spot.x, all.get_center().y, spot.z)):
				continue
			var foot := _floor(spot)
			if is_nan(foot):
				continue
			var next := Vector3i(cell.x + step.x, roundi(foot / 1.5), cell.z + step.y)
			if way.has(next):
				continue
			way[next] = way[cell] + CELL
			at_height[next] = foot
			turns.append(next)
	var ground: float = doors[0].y
	# The height that most of a storey has is its floor. The rest are beds, counters and steps.
	var floors: Array = row["zones"].map(func(zone: AABB) -> float:
		var heights: Dictionary[float, int] = {}
		for cell in at_height:
			if zone.has_point(Vector3(cell.x * CELL, at_height[cell] + 0.8, cell.z * CELL)):
				heights[snappedf(at_height[cell], 0.02)] = heights.get(snappedf(at_height[cell], 0.02), 0) + 1
		return heights.keys().reduce(func(best: float, high: float) -> float: return high if heights[high] > heights.get(best, 0) else best, -99.0))
	var level: Array[Vector3i] = way.keys().filter(func(cell: Vector3i) -> bool:
		var spot := Vector3(cell.x * CELL, at_height[cell], cell.z * CELL)
		if not _inside(row, spot) or not _free(spot, true):
			return false
		# Not on the stairs, and not on top of a bed.
		for step in NEXT:
			var beside := _floor(spot + Vector3(step.x, 0, step.y) * 0.3)
			if not is_nan(beside) and absf(beside - spot.y) > 0.06:
				return false
		return floors.any(func(high: float) -> bool: return absf(spot.y - high) < 0.06))
	if level.size() < 20:
		print("none: ", row["what"], " has room for ", level.size(), " cells of ", way.size(), " doors ", doors)
		return {}
	# The pack of whoever hid here lies at the far end, as far up as it goes.
	level.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return way[a] > way[b])
	var spot_of := func(cell: Vector3i) -> Vector3: return Vector3(cell.x * CELL, at_height[cell], cell.z * CELL)
	var bag: Vector3 = spot_of.call(level[0])
	var far: float = way[level[0]]
	for cell in level:
		if NEXT.any(func(step: Vector2i) -> bool: return not _free(spot_of.call(cell) + Vector3(step.x, 0, step.y) * 0.45)):
			bag = spot_of.call(cell)
			break
	var spots: Array[Vector3] = []
	level.shuffle()
	for gap: float in [APART * 1.6, APART * 1.25, APART]:
		for cell in level:
			var spot: Vector3 = spot_of.call(cell)
			if spots.size() < MOST and spot.distance_to(bag) > 0.9 and spots.all(func(other: Vector3) -> bool: return other.distance_to(spot) >= gap):
				spots.append(spot)
	if spots.size() < 14:
		print("none: ", row["what"], " holds only ", spots.size())
		return {}
	var upper := spots.filter(func(spot: Vector3) -> bool: return spot.y - ground > 2.0).size()
	print("%s: %d places, %d of them upstairs, %d doors, pack %.1f m from a door" % [row["what"], spots.size(), upper, doors.size(), far])
	return {"doors": doors, "bag": bag, "spots": spots}


func _inside(row: Dictionary, spot: Vector3) -> bool:
	return row["zones"].any(func(zone: AABB) -> bool: return zone.grow(-0.35).has_point(spot + Vector3.UP * 0.8))


func _write(found: Dictionary[StringName, Dictionary]) -> void:
	var out := "extends RefCounted\n## Written by tools/bake_packed_rooms.gd, so do not change it by hand. For every building that a\n## crowd may fill: its doors to the street, where the pack of whoever hid there lies, and where\n## there is room to stand, in the building's own space.\n\nconst ROOMS := {\n"
	for what in found:
		var row := found[what]
		out += "\t&\"%s\": {\"doors\": [%s], \"bag\": %s, \"spots\": [%s]},\n" % [what, ", ".join(row["doors"].map(_said)), _said(row["bag"]), ", ".join(row["spots"].map(_said))]
	out += "}\n"
	FileAccess.open(OUT, FileAccess.WRITE).store_string(out)
	ok("written down", found.size() > 20, found.size())


static func _said(at: Vector3) -> String:
	return "Vector3(%s, %s, %s)" % [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]


func _compare(row: Dictionary) -> void:
	var known: Dictionary = Houses.Rooms.ROOMS.get(row["what"], {})
	if known.is_empty():
		return
	var bad: Array = known["spots"].filter(func(spot: Vector3) -> bool: return is_nan(_floor(spot, 0.4, 0.2)))
	ok("%s: everybody has room where they stand" % row["what"], bad.is_empty(), bad)
	ok("%s: the pack lies on the floor" % row["what"], not is_nan(_floor(known["bag"], 0.4, 0.2)), known["bag"])
	var doors := _doors(row)
	ok("%s: its doors are where they were" % row["what"], known["doors"].all(func(at: Vector3) -> bool: return doors.any(func(door: Vector3) -> bool: return door.distance_to(at) < 0.1)), doors)
