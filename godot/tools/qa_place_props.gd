extends "res://tools/qa_open_world.gd"
## Everything PoiLife sets down, checked in the real world with all that stands there: on level
## ground, off the roads, clear of walls, doorways, containers, vehicles, drops and each other.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_place_props.tscn -- --no-signin

const DOOR_CLEAR := 1.5  # How far out from a door has to stay open.
const REACH_CLEAR := 1.0  # And in front of something that is searched.


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	clear_all()
	var areas: Dictionary[StringName, Array] = {}
	for row in PoiLife.THINGS:
		var home := PoiLife.frame(row)
		if not areas.has(home[0]):
			areas[home[0]] = []
		areas[home[0]].append(_area(row, home))
	for pad in areas:
		var doors := _doors(pad)
		for i in areas[pad].size():
			await _check(pad, areas[pad][i], areas[pad].slice(i + 1), doors)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Where one thing stands: its box about its own middle, and its place in the world.
func _area(row: Array, home: Array) -> Dictionary:
	var pad: Dictionary = p.zone.field.poi(home[0])
	var b := PoiBuilder.new(p.zone.field, pad)
	b.push(home[1], 0, home[2], home[3])
	b.push(row[2], 0, row[3], row[4])
	var back := b.at.affine_inverse()
	b.pop()
	PoiLife.put(b, row)
	var box := AABB()
	for bin: PoiBuilder.Bin in b.bins.values():
		for spot in bin.spots:
			box = AABB(back * spot, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(back * spot)
	var place := back.affine_inverse()
	place.origin += Vector3(pad["x"], pad["height"], pad["z"])
	return {"what": "%s's %s" % [row[0], row[1]], "box": box, "place": place, "paved": not is_nan(row[5]), "floor": p.zone.field.height_at(place.origin.x, place.origin.z) - place.origin.y if is_nan(row[5]) else row[5]}


## A spot this far out in front of every door of the place.
func _doors(pad: StringName) -> PackedVector2Array:
	var found := PackedVector2Array()
	var stand: Dictionary = p.zone.field.poi(pad)
	for made in PoiKits.build(p.zone.field, stand, 0).openings:
		if made["kind"] == &"door":
			var spot: Vector3 = (made["xf"] as Transform3D) * Vector3(0, 0, DOOR_CLEAR * 0.6)
			found.append(Vector2(spot.x + stand["x"], spot.z + stand["z"]))
	return found


static func _gap(area: Dictionary, spot: Vector2) -> float:
	var near: Vector3 = (area["place"] as Transform3D).affine_inverse() * Vector3(spot.x, (area["place"] as Transform3D).origin.y, spot.y)
	var box: AABB = area["box"]
	return Vector2(maxf(maxf(box.position.x - near.x, near.x - box.end.x), 0.0), maxf(maxf(box.position.z - near.z, near.z - box.end.z), 0.0)).length()


## Points all over the ground it covers.
static func _over(area: Dictionary) -> PackedVector2Array:
	var box: AABB = area["box"]
	var found := PackedVector2Array()
	for x in 5:
		for z in 5:
			var spot: Vector3 = (area["place"] as Transform3D) * Vector3(box.position.x + box.size.x * x / 4.0, 0, box.position.z + box.size.z * z / 4.0)
			found.append(Vector2(spot.x, spot.z))
	return found


func _check(pad: StringName, area: Dictionary, others: Array, doors: PackedVector2Array) -> void:
	var bad := PackedStringArray()
	var low := INF
	var high := -INF
	var road := INF
	for spot in _over(area):
		var y: float = p.zone.field.height_at(spot.x, spot.y)
		low = minf(low, y)
		high = maxf(high, y)
		road = minf(road, p.zone.field.roads.gap_at(spot.x, spot.y))
		for other: Dictionary in others:
			if _gap(other, spot) <= 0.0:
				bad.append("in the " + other["what"])
				break
	if not area["paved"] and high - low > 0.45:
		bad.append("%.2f m of slope" % (high - low))
	if road < 0.4:
		bad.append("%.1f m from a road" % road)
	for door in doors:
		if _gap(area, door) < 0.5:
			bad.append("in front of a door")
	for id: String in Places.VEHICLES:
		if _gap(area, Places.flat(Places.VEHICLES[id]["spot"])) < 2.4:
			bad.append("on the vehicle " + id)
	for drop in Places.DROPS:
		if _gap(area, Places.flat(drop["spot"])) < 3.0:
			bad.append("on the drop " + str(drop["cache"]))
	for id in Places.FIELD_SITES:
		if _gap(area, Places.flat(Places.FIELD_SITES[id])) < 3.0:
			bad.append("on the field site")
	for thing: Node3D in p.no_fake.containers:
		if _own_live(area, thing):
			continue
		var front: Vector3 = p.zone.to_local(thing.global_transform * Vector3(0, 0, REACH_CLEAR))
		if _gap(area, Vector2(front.x, front.z)) < 0.3:
			bad.append("in front of " + str(thing.name))
	# What the physics finds in its box, over the grass and short of its own edges.
	var middle: Vector3 = (area["place"] as Transform3D).origin
	put(middle + Vector3(0, 0.4, 0) + (area["place"] as Transform3D).basis.z * ((area["box"] as AABB).size.z * 0.5 + 2.0))
	await ticks(12)
	var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(middle + Vector3.UP * 1.0), p.zone.to_global(middle + Vector3.DOWN * 1.0), 1)
	for tries in 4:  # Through its own solids, down to what it stands on.
		var met: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
		if met.is_empty():
			break
		var hit: Node = met["collider"]
		if hit.name == &"Belongings" or hit is CharacterBody3D or _own_live(area, hit):
			ray.exclude = ray.exclude + [met["rid"]]
			continue
		var over: float = p.zone.to_local(met["position"]).y - middle.y - (area["floor"] as float)
		if absf(over) > 0.06:
			bad.append("%.2f m off what it stands on" % over)
		break
	var box: AABB = area["box"]
	var lift := 0.5 if not area["paved"] else 0.15
	var size := Vector3(maxf(box.size.x - 0.06, 0.05), maxf(box.end.y - lift, 0.1), maxf(box.size.z - 0.06, 0.05))
	var ask := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	ask.shape = shape
	ask.collision_mask = 0xFFFFFFFF
	ask.exclude = [p.player.get_rid()]
	ask.transform = p.zone.global_transform * (area["place"] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(box.get_center().x, lift + size.y * 0.5, box.get_center().z))
	var own := false
	for hit in p.get_world_3d().direct_space_state.intersect_shape(ask, 24):
		var thing: Node = hit["collider"]
		if thing.name == &"Belongings" or _own_live(area, thing):
			own = true
		elif not thing is CharacterBody3D and not thing is Area3D:
			var said := "hits %s/%s" % [thing.get_parent().name, thing.name]
			if said not in bad:
				bad.append(said)
	ok("%s: %s stands clear" % [pad, area["what"]], bad.is_empty(), "%s%s" % [", ".join(bad), "" if own else "  (nothing solid here)"])


## A live bin, barrel or crate that is this prop, or that sits inside it.
func _own_live(area: Dictionary, thing: Node) -> bool:
	var node: Node = thing
	while node != null and node != p.no_fake:
		if node.get_parent() == p.no_fake and node is Node3D:
			var local: Vector3 = (area["place"] as Transform3D).affine_inverse() * p.zone.to_local((node as Node3D).global_position)
			var box: AABB = (area["box"] as AABB).grow(0.8)
			return box.has_point(local) or box.has_point(Vector3(local.x, box.get_center().y, local.z))
		node = node.get_parent()
	return false
