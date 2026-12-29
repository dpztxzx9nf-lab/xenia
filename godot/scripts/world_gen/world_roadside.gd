class_name WorldRoadside
extends RefCounted
## What people leave beside a road. Signs and fences are thick near a settlement and thin out
## to nothing in the wilds; guardrails stand wherever the ground drops away. The power line
## along the highways is density/power_pole_network.gd's.
##
## These pieces stay cheap: vertex colour only, no texture files, and each kind has a cull
## distance. Nothing here is a parked car or any other fake vehicle.

const Density := preload("res://scripts/world_gen/density/density_plan.gd")

const POLE_EVERY := 6  # road points, about 48 m
const FENCE_REACH := 1000.0
const SIGN_EVERY := 100
const POLE_OFF := 8.6
const FENCE_OFF := 13.0
const RAIL_OFF := 0.75
const RAIL_FALL := 1.6
const WIRE := Color("2c2f36")
const TOWNS: Array[StringName] = [&"main_street", &"desert_rose_motel", &"airfield", &"kelp_bay_port", &"kelp_bay_city", &"maple_heights", &"millbrook", &"cinder_ridge", &"silver_gulch", &"gull_cove"]
## How far each roadside kind is drawn. Far tiles keep the land and drop these.
const SEEN := {&"rail": 420.0, &"fence": 280.0, &"sign": 520.0, &"wires": 640.0}
const KINDS: Array[StringName] = [&"rail", &"fence", &"sign", &"wires"]


## Transforms by mesh name, plus wire ends under `wires`, for the road stretches a tile
## owns. Safe on a worker thread.
static func furnish(field: WorldField, segments: PackedInt32Array, middle_x: float, middle_z: float) -> Dictionary[StringName, Array]:
	var found: Dictionary[StringName, Array] = {}
	var roads := field.roads
	for i in segments:
		var road: Dictionary = roads.lines[roads.road_of[i]]
		var kind: WorldRoadSplines.Kind = road["kind"]
		var step: int = i - road["first"]
		var last: int = road["count"] - 1
		var here := roads.point(i)
		for way: float in [-1.0, 1.0]:
			if kind != WorldRoadSplines.Kind.GRAVEL and roads.pullout_at(i) == 0.0 and _drops(field, i, way):
				_span(found, &"rail", field, i, way * (roads.half[i] + RAIL_OFF), middle_x, middle_z, false)
		if kind != WorldRoadSplines.Kind.HIGHWAY:
			continue
		if (step % SIGN_EVERY == 40) or step == last - 30:
			var out := roads.side(i)
			var x := here.x + out.x * (roads.half[i] + 3.4)
			var z := here.z + out.z * (roads.half[i] + 3.4)
			# It faces the traffic on its own side of the road.
			var front := Vector3(-out.z, 0, out.x)
			_add(found, &"sign", Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), Vector3(x - middle_x, field.soil_at(x, z), z - middle_z)))
	return found


## The field fences along every road, in world metres, for WorldPropLayout. They stop short of
## the town itself, and of wherever there is a guardrail.
static func fences(field: WorldField) -> Array:
	var found: Dictionary[StringName, Array] = {}
	var roads := field.roads
	for road in roads.lines:
		if road["kind"] == WorldRoadSplines.Kind.FIRE_ROAD:
			continue
		for step in range(0, road["count"] - 1):
			var i: int = road["first"] + step
			var here := roads.point(i)
			var away := _to_town(field, here)
			if away <= 210.0 or away >= FENCE_REACH or step % 40 >= 33 or not _farmland(field, here):
				continue
			for way: float in [-1.0, 1.0]:
				if road["kind"] == WorldRoadSplines.Kind.GRAVEL or roads.pullout_at(i) != 0.0 or not _drops(field, i, way):
					_span(found, &"fence", field, i, way * (roads.half[i] + FENCE_OFF), 0.0, 0.0, true)
	# Where another road comes in, it runs through the line of the fence.
	return found.get(&"fence", []).filter(func(one: Transform3D) -> bool:
		var half := one.basis.z * 0.5
		return [one.origin - half, one.origin, one.origin + half].all(func(at: Vector3) -> bool: return roads.gap_at(at.x, at.z) > 1.0))


static func seen_from(id: StringName) -> float:
	return float(SEEN.get(id, 0.0))


static func roadside_kind(id: StringName) -> bool:
	return id in KINDS


static func _add(found: Dictionary[StringName, Array], id: StringName, what: Variant) -> void:
	if not roadside_kind(id):
		return
	if not found.has(id):
		found[id] = []
	found[id].append(what)


static func _to_town(field: WorldField, at: Vector3) -> float:
	var best := INF
	for id in TOWNS:
		var pad := field.poi(id)
		best = minf(best, Vector2(at.x - pad["x"], at.z - pad["z"]).length())
	return best


static func _farmland(field: WorldField, at: Vector3) -> bool:
	return field.primary_biome(at.x, at.z) == WorldField.Biome.VALLEY


## True where a car leaving the road here would fall.
static func _drops(field: WorldField, i: int, way: float) -> bool:
	var roads := field.roads
	var out := roads.side(i) * way * (roads.half[i] + 9.5)
	return roads.py[i] - field.soil_at(roads.px[i] + out.x, roads.pz[i] + out.z) > RAIL_FALL


static func _pole(field: WorldField, i: int, middle_x: float, middle_z: float) -> Transform3D:
	var out := field.roads.side(i)
	var off := field.roads.half[i] + POLE_OFF
	var x := field.roads.px[i] - out.x * off
	var z := field.roads.pz[i] - out.z * off
	return Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), Vector3(x - middle_x, field.soil_at(x, z), z - middle_z))


## One road step of something that runs alongside, stretched to meet its neighbours.
static func _span(found: Dictionary[StringName, Array], id: StringName, field: WorldField, i: int, off: float, middle_x: float, middle_z: float, on_soil: bool) -> void:
	var roads := field.roads
	var a := roads.point(i) + roads.side(i) * off
	var b := roads.point(i + 1) + roads.side(i + 1) * off
	if Density.clears(field, (a.x + b.x) * 0.5, (a.z + b.z) * 0.5):
		return
	if on_soil:
		a.y = field.soil_at(a.x, a.z)
		b.y = field.soil_at(b.x, b.z)
	# Run it so that its own +x is the side away from the road.
	var along := a - b if off > 0.0 else b - a
	var flat := Vector3(along.x, 0, along.z)
	if flat.length() < 0.3:
		return
	var right := Vector3.UP.cross(flat.normalized())
	var spot := (a + b) * 0.5
	_add(found, id, Transform3D(Basis(right, Vector3.UP, along), Vector3(spot.x - middle_x, spot.y, spot.z - middle_z)))


## Three sagging wires for each pair of poles, as thin crossed strips.
static func wire_mesh(pairs: Array) -> ArrayMesh:
	var spots := PackedVector3Array()
	var tints := PackedColorArray()
	var normals := PackedVector3Array()
	for pair: Array in pairs:
		for x: float in [-1.05, 0.0, 1.05]:
			var from: Vector3 = pair[0] * Vector3(x, 8.62, 0)
			var to: Vector3 = pair[1] * Vector3(x, 8.62, 0)
			for k in 6:
				var a := _sag(from, to, k / 6.0)
				var b := _sag(from, to, (k + 1) / 6.0)
				var wide := Vector3.UP * 0.035
				for spot: Vector3 in [a - wide, a + wide, b + wide, a - wide, b + wide, b - wide]:
					spots.append(spot)
					tints.append(WIRE)
					normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _sag(from: Vector3, to: Vector3, part: float) -> Vector3:
	return from.lerp(to, part) + Vector3.DOWN * 4.4 * part * (1.0 - part)
