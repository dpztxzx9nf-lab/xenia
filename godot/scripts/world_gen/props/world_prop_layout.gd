class_name WorldPropLayout
extends RefCounted
## Where the dressing of the open world stands: signs where roads come into a place, lamps on
## the way in, and what people and the country leave beside a road. All of it comes from the
## WorldField with fixed dice, so everyone sees the same, and it is worked out once on a
## worker thread. Places are world metres.
##
## It works round what WorldRoadside, WorldWilderness and the landmark kits already put
## there, and nothing comes nearer to paving than the shoulder.

const Density := preload("res://scripts/world_gen/density/density_plan.gd")
const SEED := 90210
const SHOULDER := 1.6
const RAIL := &"rail"  # WorldShapes' own steel one.

## Metres down the road from the middle of a place to its sign.
const ENTER: Dictionary[StringName, float] = {
	&"main_street": 165.0, &"camp": 78.0, &"timber_lodge": 84.0, &"fire_lookout": 26.0,
	&"desert_rose_motel": 98.0, &"airfield": 330.0, &"kelp_bay_port": 135.0, &"lighthouse": 68.0,
	&"kelp_bay_city": 160.0,
}
## Lamps on the ways in: [kind, from, to, steps between them].
const WAYS_IN: Dictionary[StringName, Array] = {
	&"main_street": [&"lamp", 105.0, 330.0, 4], &"camp": [&"timber_lamp", 34.0, 125.0, 3], &"timber_lodge": [&"timber_lamp", 40.0, 150.0, 3],
	&"desert_rose_motel": [&"lamp", 40.0, 190.0, 4], &"airfield": [&"lamp", 60.0, 370.0, 5], &"kelp_bay_port": [&"lamp", 30.0, 200.0, 4],
	&"lighthouse": [&"timber_lamp", 30.0, 125.0, 3], &"kelp_bay_city": [&"lamp", 145.0, 350.0, 4],
}
## Main Town has lamps up its north side only, so the other three roads start further in.
const TOWN_FROM: Dictionary[StringName, float] = {&"scrubland_highway": 40.0, &"bay_highway": 66.0, &"camp_road": 46.0}

## More lamps, on the grounds: [pad, kind, x, z, yaw], in metres from the pad.
const HUB_LAMPS: Array[Array] = [
	[&"camp", &"timber_lamp", -4.0, 24.0, 60.0], [&"camp", &"timber_lamp", -25.0, -22.0, 90.0], [&"camp", &"timber_lamp", 27.0, 30.0, -120.0],
	[&"timber_lodge", &"timber_lamp", -23.0, 5.0, 90.0], [&"timber_lodge", &"timber_lamp", 36.0, 8.0, 60.0], [&"timber_lodge", &"timber_lamp", -4.0, -40.0, 180.0],
	[&"fire_lookout", &"timber_lamp", -9.0, -5.0, 60.0], [&"fire_lookout", &"timber_lamp", 13.0, 9.0, 180.0], [&"fire_lookout", &"timber_lamp", 17.0, -13.0, 0.0],
	[&"desert_rose_motel", &"lamp", 9.0, 13.0, 180.0], [&"desert_rose_motel", &"lamp", 38.0, 14.0, 180.0], [&"desert_rose_motel", &"lamp", -46.0, 12.0, 180.0],
	[&"airfield", &"lamp", 22.0, 14.0, 180.0], [&"airfield", &"lamp", 92.0, -52.0, -90.0], [&"airfield", &"lamp", 92.0, -110.0, -90.0],
	[&"kelp_bay_port", &"lamp", -13.0, 34.0, 90.0], [&"kelp_bay_port", &"lamp", 36.0, 47.0, 0.0],
	[&"lighthouse", &"timber_lamp", 26.0, 21.0, 0.0], [&"lighthouse", &"timber_lamp", 53.0, 31.0, 0.0], [&"lighthouse", &"timber_lamp", 74.0, 57.0, -90.0],
]
## The quay's own lamps glow but light nothing: [x, z] from the port and a height over the sea.
const QUAY_HEADS: Array[Vector3] = [Vector3(-50, 9.7, 312), Vector3(12, 9.7, 312), Vector3(56, 9.7, 312)]

const RED := Color(1.0, 0.16, 0.08)
const AMBER := Color(1.0, 0.55, 0.1)
## Warning lights: [pad, x, height over the pad, z, colour, does it need a fitting].
const BEACONS: Array[Array] = [
	[&"main_street", -58.0, 36.75, -62.0, RED, true],
	[&"camp", 44.0, 19.35, -34.0, RED, true],
	[&"timber_lodge", 52.0, 22.2, -8.0, RED, false],
	[&"fire_lookout", -17.0, 24.2, -20.0, RED, false],
	[&"desert_rose_motel", 34.0, 22.3, -50.0, RED, true],
	[&"airfield", 8.0, 25.65, -58.0, RED, false],
	[&"airfield", -104.0, 12.0, -58.0, AMBER, true], [&"airfield", -68.0, 12.0, -58.0, AMBER, true], [&"airfield", -32.0, 12.0, -58.0, AMBER, true],
]

## Yards and corners: [pad, kind, x, z, yaw].
const HUB_PROPS: Array[Array] = [
	[&"main_street", &"hay", 104.0, 72.0, 20.0], [&"main_street", &"hay", 111.0, 78.0, 70.0], [&"main_street", &"logs", -92.0, 40.0, 90.0],
	[&"main_street", &"crates", 46.0, -58.0, 10.0], [&"main_street", &"pallets", 49.5, -58.0, 0.0], [&"main_street", &"drums", -52.0, 47.0, 90.0],
	[&"camp", &"logs", -22.0, 6.0, 80.0], [&"camp", &"crates", 36.0, -8.0, 90.0], [&"camp", &"boulders", -40.0, 8.0, 0.0], [&"camp", &"boulders", 54.0, -14.0, 120.0],
	[&"timber_lodge", &"logs", 28.0, -34.0, 20.0], [&"timber_lodge", &"logs", 33.0, -35.5, 24.0], [&"timber_lodge", &"boulders", 67.0, 20.0, 40.0],
	[&"timber_lodge", &"boulders", -58.0, 2.0, 200.0], [&"timber_lodge", &"crates", -30.0, 26.0, 30.0],
	[&"timber_lodge", &"split_fence", 47.0, 33.0, 0.0], [&"timber_lodge", &"split_fence", 50.3, 33.0, 0.0], [&"timber_lodge", &"split_fence", 53.6, 33.0, 0.0], [&"timber_lodge", &"split_fence", 56.9, 33.0, 0.0],
	[&"fire_lookout", &"crates", 13.0, -22.0, 20.0], [&"fire_lookout", &"boulders", -22.0, -6.0, 60.0], [&"fire_lookout", &"boulders", 18.0, -27.0, 160.0],
	[&"desert_rose_motel", &"saguaros", 58.0, 13.0, 30.0], [&"desert_rose_motel", &"saguaros", -60.0, 4.0, 200.0], [&"desert_rose_motel", &"red_boulders", 60.0, -26.0, 0.0],
	[&"desert_rose_motel", &"red_boulders", -62.0, -26.0, 90.0], [&"desert_rose_motel", &"drums", -43.0, 36.0, 90.0], [&"desert_rose_motel", &"crates", 39.0, 40.0, 80.0],
	
	[&"airfield", &"drums", 104.0, -78.0, 0.0], [&"airfield", &"drums", 107.0, -78.6, 90.0], [&"airfield", &"crates", 104.0, -84.0, 30.0], [&"airfield", &"pallets", 107.4, -84.0, 15.0],
	[&"airfield", &"jersey", -22.0, -31.0, 0.0], [&"airfield", &"jersey", -25.3, -31.0, 0.0], [&"airfield", &"jersey", -2.0, -31.0, 0.0], [&"airfield", &"jersey", 1.3, -31.0, 0.0],
	[&"airfield", &"cone", -19.6, -31.0, 0.0], [&"airfield", &"cone", -4.4, -31.0, 0.0],
	[&"airfield", &"saguaros", -70.0, 40.0, 0.0], [&"airfield", &"saguaros", 90.0, 34.0, 80.0], [&"airfield", &"red_boulders", -120.0, 0.0, 30.0], [&"airfield", &"red_boulders", 146.0, 10.0, 190.0],
	[&"kelp_bay_port", &"buoys", 40.0, 16.0, 0.0], [&"kelp_bay_port", &"buoys", 40.0, 20.0, 60.0],
	[&"kelp_bay_port", &"crates", 40.0, 27.0, 90.0], [&"kelp_bay_port", &"drums", -14.0, 84.0, 90.0], [&"kelp_bay_port", &"pallets", -14.0, 80.0, 20.0],
	[&"kelp_bay_port", &"jersey", 11.0, -14.0, 0.0], [&"kelp_bay_port", &"jersey", 14.3, -14.0, 0.0], [&"kelp_bay_port", &"jersey", -13.0, -23.0, 0.0],
	[&"lighthouse", &"buoys", 18.0, 58.0, 30.0], [&"lighthouse", &"crates", 38.0, 64.0, 30.0], [&"lighthouse", &"boulders", 36.0, 6.0, 0.0], [&"lighthouse", &"boulders", -30.0, 30.0, 90.0],
	# The avenues that were closed, north and east.
	[&"kelp_bay_city", &"jersey", -6.6, -128.0, 0.0], [&"kelp_bay_city", &"jersey", -3.3, -128.4, 4.0], [&"kelp_bay_city", &"jersey", 0.0, -128.0, 0.0], [&"kelp_bay_city", &"jersey", 3.6, -127.4, -10.0], [&"kelp_bay_city", &"jersey", 7.0, -128.0, 0.0],
	[&"kelp_bay_city", &"jersey", 128.0, -6.8, 90.0], [&"kelp_bay_city", &"jersey", 128.4, -3.4, 86.0], [&"kelp_bay_city", &"jersey", 128.0, 0.0, 90.0], [&"kelp_bay_city", &"jersey", 127.2, 3.6, 100.0], [&"kelp_bay_city", &"jersey", 128.0, 7.0, 90.0],
	[&"kelp_bay_city", &"cone", -2.0, -124.6, 0.0], [&"kelp_bay_city", &"cone", 5.0, -124.0, 0.0], [&"kelp_bay_city", &"cone", 124.4, 2.0, 0.0], [&"kelp_bay_city", &"cone", 124.0, -5.0, 0.0],
]

## Half of each thing's depth towards the road, and half its length along it.
const SIZES: Dictionary[StringName, Vector2] = {
	&"jersey": Vector2(0.35, 1.5), &"sawhorse": Vector2(0.5, 1.2), &"cone": Vector2(0.25, 0.25), &"crates": Vector2(0.75, 1.3), &"pallets": Vector2(0.8, 0.8),
	&"drums": Vector2(1.2, 1.1), &"hay": Vector2(1.5, 2.1), &"mailbox": Vector2(0.45, 0.2), &"logs": Vector2(1.35, 1.8), &"split_fence": Vector2(0.2, 1.7),
	&"boulders": Vector2(2.1, 2.6), &"red_boulders": Vector2(2.1, 2.6), &"saguaros": Vector2(1.9, 2.8), &"buoys": Vector2(1.1, 1.5),
	&"limit": Vector2(0.2, 0.7), &"route": Vector2(0.2, 0.7), &"bend": Vector2(0.2, 0.9), &"bend_left": Vector2(0.2, 0.9), &"chevron": Vector2(0.6, 0.6),
}
## Little scenes on the verge, by WorldField.Biome: [kind, along, further out, yaw].
const WORKS: Array = [[&"cone", -4.6, -0.5, 0.0], [&"jersey", -2.6, 0.0, 0.0], [&"jersey", 0.7, 0.0, 0.0], [&"sawhorse", 3.8, 0.2, 0.0], [&"cone", 5.9, -0.5, 0.0]]
const FENCE_RUN: Array = [[&"split_fence", -4.95, 0.6, 0.0], [&"split_fence", -1.65, 0.6, 0.0], [&"split_fence", 1.65, 0.6, 0.0], [&"split_fence", 4.95, 0.6, 0.0]]
const SCENES: Dictionary[int, Array] = {
	WorldField.Biome.VALLEY: [WORKS, [[&"crates", 0.0, 0.0, 8.0], [&"pallets", 2.6, 0.2, 12.0]], [[&"mailbox", 0.0, -0.8, 0.0], [&"split_fence", 2.6, 0.4, 0.0], [&"split_fence", -2.6, 0.4, 0.0]], [[&"logs", 0.0, 0.3, 0.0]], FENCE_RUN],
	WorldField.Biome.ALPINE: [FENCE_RUN, [[&"logs", 0.0, 0.3, 0.0], [&"logs", 4.0, 0.3, 4.0]], [[&"boulders", 0.0, 0.0, 30.0]], WORKS, [[&"logs", 0.0, 0.3, 0.0], [&"crates", 3.5, 0.0, 10.0]]],
	WorldField.Biome.DESERT: [[[&"drums", 0.0, 0.0, 0.0], [&"crates", 2.9, 0.0, 14.0]], [[&"red_boulders", 0.0, 0.0, 60.0]], WORKS, [[&"jersey", -1.7, 0.0, 0.0], [&"jersey", 1.7, 0.0, 0.0], [&"drums", 4.6, 0.3, 20.0]], [[&"crates", 0.0, 0.0, 0.0], [&"pallets", 2.4, 0.0, 30.0]]],
	WorldField.Biome.COAST: [[[&"buoys", 0.0, 0.0, 0.0], [&"crates", 3.2, 0.0, 10.0]], FENCE_RUN, [[&"boulders", 0.0, 0.0, 10.0]], [[&"drums", 0.0, 0.0, 0.0], [&"buoys", 3.2, 0.0, 40.0]], WORKS],
}
## And what stands further out, against the sky.
const FAR_OUT: Dictionary[int, Array] = {
	WorldField.Biome.VALLEY: [&"hay", &"hay", &"boulders"], WorldField.Biome.ALPINE: [&"boulders", &"logs", &"boulders"],
	WorldField.Biome.DESERT: [&"saguaros", &"red_boulders", &"saguaros"], WorldField.Biome.COAST: [&"boulders", &"split_fence", &"boulders"],
}

## Transforms by kind. `near` things only show close by; `tall` ones from further away.
var near: Dictionary[StringName, Array] = {}
var tall: Dictionary[StringName, Array] = {}
var wires: Array[Array] = []
var signs: Dictionary[StringName, Array] = {}
## Where light comes from, which of those are lamps with a glow round them, and where it falls.
var heads := PackedVector3Array()
var halos: Array[Transform3D] = []
var pools: Array[Transform3D] = []
var beacons: Array[Dictionary] = []

var _field: WorldField
var _roads: WorldRoadSplines
var _taken: Dictionary[Vector2i, Array] = {}


func _init(field: WorldField) -> void:
	_field = field
	_roads = field.roads


func work_out() -> void:
	for road in _roads.lines:
		_claim_what_stands(road)
	for road in _roads.lines:
		_sign(road, true)
		_sign(road, false)
	for road in _roads.lines:
		_lamps_in(road, true)
		_lamps_in(road, false)
	_hubs()
	for road in _roads.lines:
		_bends(road)
		_road_signs(road)
	_camp_line()
	for road in _roads.lines:
		_beside(road)
	near[&"field_fence"] = WorldRoadside.fences(_field)


# Room

func _claim(x: float, z: float, radius: float) -> void:
	var cell := Vector2i(floori(x / 32.0), floori(z / 32.0))
	if not _taken.has(cell):
		_taken[cell] = []
	_taken[cell].append(Vector3(x, radius, z))


func _is_taken(x: float, z: float, radius: float) -> bool:
	if Density.clears(_field, x, z, radius):
		return true
	var cell := Vector2i(floori(x / 32.0), floori(z / 32.0))
	for j in range(-1, 2):
		for i in range(-1, 2):
			for spot: Vector3 in _taken.get(cell + Vector2i(i, j), []):
				if Vector2(spot.x - x, spot.z - z).length() < spot.y + radius:
					return true
	return false


## The poles and green signs that WorldRoadside puts beside this road.
func _claim_what_stands(road: Dictionary) -> void:
	if road["kind"] != WorldRoadSplines.Kind.HIGHWAY:
		return
	var last: int = road["count"] - 1
	for step in range(1, last):
		var i: int = road["first"] + step
		if step % WorldRoadside.POLE_EVERY == 0:
			var pole := _roads.point(i) - _roads.side(i) * (_roads.half[i] + WorldRoadside.POLE_OFF)
			_claim(pole.x, pole.z, 0.5)
		if step % WorldRoadside.SIGN_EVERY == 40 or step == last - 30:
			var sign := _roads.point(i) + _roads.side(i) * (_roads.half[i] + 3.4)
			_claim(sign.x, sign.z, 1.9)


static func _part(dice: int, shift: int) -> float:
	return ((dice >> shift) & 63) / 63.0


static func _put(into: Dictionary[StringName, Array], kind: StringName, place: Transform3D) -> void:
	if not into.has(kind):
		into[kind] = []
	into[kind].append(place)


## Upright at a world place, with its front looking this way.
static func _facing(front: Vector3, spot: Vector3) -> Transform3D:
	front = Vector3(front.x, 0, front.z).normalized()
	return Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), spot)


## [lowest, highest] ground under something this large, turned this way.
func _ground(place: Transform3D, size: Vector2) -> Vector2:
	var low := INF
	var high := -INF
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			var at := place * Vector3(x * size.y, 0, z * size.x)
			var h := _field.height_at(at.x, at.z)
			low = minf(low, h)
			high = maxf(high, h)
	return Vector2(low, high)


# The ways in

## Step number `k` from one end of a road.
func _step(road: Dictionary, k: int, outward: bool) -> int:
	return road["first"] + (k if outward else road["count"] - 1 - k)


func _sign(road: Dictionary, outward: bool) -> void:
	var id: StringName = road["from"] if outward else road["to"]
	var pad := _field.poi(id)
	if not ENTER.has(id):
		return
	var k := 1
	while Vector2(_roads.px[_step(road, k, outward)] - pad["x"], _roads.pz[_step(road, k, outward)] - pad["z"]).length() < ENTER[id]:
		k += 1
	# Midway between two poles, if it is on their side.
	while outward and road["kind"] == WorldRoadSplines.Kind.HIGHWAY and k % WorldRoadside.POLE_EVERY != 3:
		k += 1
	# Further in where the ground beside the road falls away.
	var wide := WorldPropSigns.HALF_WIDE[id]
	var place := _sign_place(road, k, outward, wide)
	for nearer in range(1, floori(k * 0.4) + 1 if not outward or road["kind"] != WorldRoadSplines.Kind.HIGHWAY else 1):
		var under := _ground(place, Vector2(1.0, wide))
		if under.y - under.x < 0.6:
			break
		var other := _sign_place(road, k - nearer, outward, wide)
		var there := _ground(other, Vector2(1.0, wide))
		if there.y - there.x < under.y - under.x:
			place = other
	place.origin.y = maxf(place.origin.y, _ground(place, Vector2(1.0, wide)).y - 0.6)
	if not signs.has(id):
		signs[id] = []
	signs[id].append(place)
	heads.append(place * Vector3(0, 2.6, 3.4))
	for part: float in [-0.7, 0.0, 0.7]:
		var claim := place * Vector3(part * wide, 0, 0.6)
		_claim(claim.x, claim.z, 2.4)
	# Nothing may stand between it and the road for a way back either.
	for n in range(1, 5):
		var clear := place * Vector3(-wide * 0.6, 0, n * WorldRoadSplines.STEP)
		_claim(clear.x, clear.z, 2.4)


## To the right of whoever is arriving, and turned a little towards them.
func _sign_place(road: Dictionary, k: int, outward: bool, wide: float) -> Transform3D:
	var i := _step(road, k, outward)
	var right := _roads.side(i) * (-1.0 if outward else 1.0)
	var spot := _roads.point(i) + right * (_roads.half[i] + 2.6 + wide)
	spot.y = _field.height_at(spot.x, spot.z)
	return _facing(Vector3.UP.cross(right) * -1.0 - right * 0.17, spot)


func _lamps_in(road: Dictionary, outward: bool) -> void:
	var id: StringName = road["from"] if outward else road["to"]
	if not WAYS_IN.has(id):
		return
	var way := WAYS_IN[id]
	var from: float = TOWN_FROM.get(road["id"], way[1]) if id == &"main_street" else way[1]
	var side := 1.0
	for k in range(ceili(from / WorldRoadSplines.STEP), floori(way[2] / WorldRoadSplines.STEP) + 1, way[3]):
		var i := _step(road, k, outward)
		side = -side
		if _roads.pullout_at(i) > 0.0:
			continue
		var out := _roads.side(i) * side
		var spot := _roads.point(i) + out * (_roads.half[i] + 1.95)
		if not _is_taken(spot.x, spot.z, 0.5) and _roads.gap_at(spot.x, spot.z) >= SHOULDER:
			_lamp(way[0], _facing(-out, spot), _roads.point(i + 1) - _roads.point(i - 1))


## `along` is the way the road under it climbs, for its pool of light to lie on.
func _lamp(kind: StringName, place: Transform3D, along: Vector3) -> void:
	place.origin.y = _field.height_at(place.origin.x, place.origin.z)
	_claim(place.origin.x, place.origin.z, 0.5)
	_put(tall, kind, place)
	var head := place * WorldPropShapes.HEADS[kind]
	heads.append(head)
	halos.append(Transform3D(Basis.IDENTITY, head))
	var floor_at := _field.height_at(head.x, head.z) + 0.16
	var x := along.normalized()
	var z := x.cross(Vector3.UP).normalized()
	var wide := 1.0 if kind == &"lamp" else 0.7
	pools.append(Transform3D(Basis(x * wide, z.cross(x), z * wide), Vector3(head.x, floor_at, head.z)))


func _hubs() -> void:
	for row in HUB_LAMPS:
		var pad := _field.poi(row[0])
		var turn := Basis(Vector3.UP, deg_to_rad(row[4]))
		_lamp(row[1], Transform3D(turn, Vector3(pad["x"] + row[2], 0, pad["z"] + row[3])), Vector3.RIGHT)
	var port := _field.poi(&"kelp_bay_port")
	for spot in QUAY_HEADS:
		var head := Vector3(port["x"] + spot.x, spot.y, port["z"] + spot.z)
		heads.append(head)
		halos.append(Transform3D(Basis.IDENTITY, head))
		pools.append(Transform3D(Basis.IDENTITY, Vector3(head.x, 3.5 + 0.16, head.z)))
	for row in BEACONS:
		var pad := _field.poi(row[0])
		beacons.append({"pad": row[0], "at": Vector3(pad["x"] + row[1], pad["height"] + row[2], pad["z"] + row[3]), "tint": row[4], "fitting": row[5]})
	for row in HUB_PROPS:
		var pad := _field.poi(row[0])
		var place := Transform3D(Basis(Vector3.UP, deg_to_rad(row[4])), Vector3(pad["x"] + row[2], 0, pad["z"] + row[3]))
		var size: Vector2 = SIZES[row[1]]
		var under := _ground(place, size)
		place.origin.y = under.x - 0.03 if under.y - under.x < 0.3 else (under.x + under.y) * 0.5
		_claim(place.origin.x, place.origin.z, size.y)
		_put(near, row[1], place)


# Bends and drops

## How the road turns at a step: 1 over its radius, positive to the right.
func _curve(road: Dictionary, i: int, reach := 3) -> float:
	var a := maxi(i - reach, road["first"])
	var c := mini(i + reach, road["first"] + road["count"] - 1)
	if a == i or c == i:
		return 0.0
	var into := Vector2(_roads.px[i] - _roads.px[a], _roads.pz[i] - _roads.pz[a])
	var on := Vector2(_roads.px[c] - _roads.px[i], _roads.pz[c] - _roads.pz[i])
	return into.angle_to(on) / ((into.length() + on.length()) * 0.5)


func _bends(road: Dictionary) -> void:
	var kind: WorldRoadSplines.Kind = road["kind"]
	var first: int = road["first"]
	var last: int = first + road["count"] - 1
	var tight := 1.0 / 420.0 if kind == WorldRoadSplines.Kind.HIGHWAY else 1.0 / 130.0
	var reach := 1 if kind == WorldRoadSplines.Kind.FIRE_ROAD else 3
	var warned := -100
	for i in range(first + 12, last - 12):
		if _near_pad(_roads.px[i], _roads.pz[i], 30.0):
			continue
		var curve := _curve(road, i, reach)
		for way: float in [-1.0, 1.0]:
			var outer := absf(curve) > tight and curve * way < 0.0
			if kind == WorldRoadSplines.Kind.HIGHWAY:
				if outer and not WorldRoadside._drops(_field, i, way) and _roads.pullout_at(i) + _roads.pullout_at(i + 1) == 0.0:
					WorldRoadside._span(near, RAIL, _field, i, way * (_roads.half[i] + WorldRoadside.RAIL_OFF), 0.0, 0.0, false)
			elif kind == WorldRoadSplines.Kind.GRAVEL and (outer or WorldRoadside._drops(_field, i, way)):
				WorldRoadside._span(near, &"log_rail", _field, i, way * (_roads.half[i] + WorldRoadside.RAIL_OFF), 0.0, 0.0, false)
		if absf(curve) <= tight:
			continue
		if i - warned > 14:
			for back: int in [-1, 1]:
				var turn := curve * -back
				_road_sign(road, i + (back * 9 if back < 0 else 9 + _bend_length(road, i, tight, reach)), back < 0, &"bend" if turn > 0.0 else &"bend_left")
		warned = i
		if (i - first) % (2 if kind == WorldRoadSplines.Kind.FIRE_ROAD else 3) == 0 and _roads.pullout_at(i) == 0.0:
			var out := _roads.side(i) * -signf(curve)
			var spot := _roads.point(i) + out * (_roads.half[i] + 2.2)
			var ahead := Vector3.UP.cross(_roads.side(i))
			# The arrow is cut right through, so it points into the bend from both ways.
			var place := _facing(-ahead if curve > 0.0 else ahead, spot)
			_stand(near, &"chevron", place)


func _bend_length(road: Dictionary, i: int, tight: float, reach: int) -> int:
	var count := 0
	while i + count < road["first"] + road["count"] - 2 and absf(_curve(road, i + count, reach)) > tight:
		count += 1
	return count


func _near_pad(x: float, z: float, more: float) -> bool:
	for pad in _field.pads:
		if Vector2(x - pad["x"], z - pad["z"]).length() < pad["inner"] + more:
			return true
	return false


## A small sign for the traffic that goes up the numbers, or down them.
func _road_sign(road: Dictionary, i: int, upward: bool, kind: StringName) -> void:
	if i <= road["first"] + 2 or i >= road["first"] + road["count"] - 3 or _roads.pullout_at(i) > 0.0:
		return
	var right := _roads.side(i) * (1.0 if upward else -1.0)
	_stand(near, kind, _facing(right.cross(Vector3.DOWN), _roads.point(i) + right * (_roads.half[i] + 2.7)))


func _road_signs(road: Dictionary) -> void:
	if road["kind"] != WorldRoadSplines.Kind.HIGHWAY:
		return
	for outward: bool in [true, false]:
		var pad := _field.poi(road["from"] if outward else road["to"])
		var k := ceili((pad["inner"] + 90.0) / WorldRoadSplines.STEP)
		_road_sign(road, _step(road, k + 2, outward), outward, &"route")
		_road_sign(road, _step(road, k + 7, outward), outward, &"limit")
		for far in range(k + 70, floori(road["count"] * 0.5), 90):
			_road_sign(road, _step(road, far, outward), outward, &"route")
			_road_sign(road, _step(road, far + 20, outward), outward, &"limit")


## Power for the camp, from town up the gravel road.
func _camp_line() -> void:
	var road := _roads.line(&"camp_road")
	var before := Transform3D.IDENTITY
	for step in range(30, road["count"] - 10, WorldRoadside.POLE_EVERY):
		var pole := WorldRoadside._pole(_field, road["first"] + step, 0.0, 0.0)
		_claim(pole.origin.x, pole.origin.z, 0.5)
		_put(tall, &"pole", pole)
		if step > 30:
			wires.append([before, pole])
		before = pole


# Beside the road

## Set something down if there is room and level ground for it.
func _stand(into: Dictionary[StringName, Array], kind: StringName, place: Transform3D, steepest := 0.45) -> bool:
	var size := SIZES[kind]
	var spot: Vector3 = place.origin
	if _is_taken(spot.x, spot.z, minf(size.x, size.y)):
		return false
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := place * Vector3(x * size.y, 0, z * size.x)
			if _roads.gap_at(corner.x, corner.z) < SHOULDER - 0.05:
				return false
	var under := _ground(place, size)
	if under.x < 2.6 or under.y - under.x > steepest:
		return false
	place.origin.y = lerpf(under.x, _field.height_at(spot.x, spot.z), 0.4) - 0.03
	_claim(spot.x, spot.z, size.y)
	_put(into, kind, place)
	return true


func _beside(road: Dictionary) -> void:
	var first: int = road["first"]
	var count: int = road["count"]
	var fire: bool = road["kind"] == WorldRoadSplines.Kind.FIRE_ROAD
	for block in range(1, floori(count / 13.0)):
		var dice := hash(Vector3i(first, block, SEED))
		var i := first + block * 13 + roundi(_part(dice, 0) * 6.0)
		var way := 1.0 if _part(dice, 6) < 0.5 else -1.0
		if _part(dice, 12) < 0.85 and not fire:
			_scene(i, way, _part(dice, 18))
	if fire:
		return
	for block in range(1, floori(count / 7.0)):
		var dice := hash(Vector3i(first, block, SEED + 1))
		var i := first + block * 7 + roundi(_part(dice, 0) * 5.0)
		var way := 1.0 if _part(dice, 6) < 0.5 else -1.0
		_silhouette(i, way, 10.0 + 24.0 * _part(dice, 12), _part(dice, 18), TAU * _part(dice, 24))


func _scene(i: int, way: float, which: float) -> void:
	var at := _roads.point(i)
	if _near_pad(at.x, at.z, 24.0):
		return
	for n in range(-1, 2):
		if _roads.pullout_at(i + n) > 0.0 or WorldRoadside._drops(_field, i + n, way):
			return
	var out := _roads.side(i) * way
	var along := out.cross(Vector3.UP)
	var choices := SCENES[_field.primary_biome(at.x, at.z)]
	var scene: Array = choices[mini(floori(which * choices.size()), choices.size() - 1)]
	for row: Array in scene:
		var size: Vector2 = SIZES[row[0]]
		# On a bend, `along` leaves the road, so ask how far out this one really is.
		var spot: Vector3 = at + along * row[1] + out * (_roads.half[i] + SHOULDER + 0.25 + size.x + maxf(row[2], 0.0))
		if row[3] != 0.0:
			spot += out * size.y * sin(deg_to_rad(row[3])) * 0.8
		var short := SHOULDER + size.x - _roads.gap_at(spot.x, spot.z)
		if short > 0.0:
			spot += out * (short + 0.05)
		_stand(near, row[0], _facing(-out, spot) * Transform3D(Basis(Vector3.UP, deg_to_rad(row[3])), Vector3.ZERO), 0.35)


func _silhouette(i: int, way: float, off: float, which: float, yaw: float) -> void:
	var spot := _roads.point(i) + _roads.side(i) * way * (_roads.half[i] + off)
	if _near_pad(spot.x, spot.z, 16.0):
		return
	if WorldField.has_river(spot.z) and absf(spot.x - _field.river_x(spot.z)) < 45.0:
		return
	var biome := _field.primary_biome(spot.x, spot.z)
	var choices := FAR_OUT[biome]
	var kind: StringName = choices[mini(floori(which * choices.size()), choices.size() - 1)]
	var size := SIZES[kind]
	# Clear of the field fences that run beside the road.
	if biome == WorldField.Biome.VALLEY and absf(off - WorldRoadside.FENCE_OFF) < size.y + 0.6:
		return
	if _grown_over(spot, size.y + 0.9):
		return
	_stand(tall if kind == &"saguaros" else near, kind, Transform3D(Basis(Vector3.UP, yaw), spot), 1.3 if kind != &"hay" and kind != &"logs" else 0.5)


## Whether WorldWilderness has a tree, a cactus or a rock here already.
func _grown_over(spot: Vector3, radius: float) -> bool:
	var cell := WorldWilderness.CELL
	var from := Vector2(floorf((spot.x - radius) / cell), floorf((spot.z - radius) / cell)) * cell
	var size := ceilf((radius * 2.0 + cell) / cell) * cell
	var ground := func(x: float, z: float) -> Vector2: return Vector2(_field.soil_at(x, z), _field.slope_at(x, z))
	var found := WorldWilderness.scatter(_field, from.x, from.y, size, ground, false)
	for kind in found:
		if kind == &"tuft":
			continue
		for place: Transform3D in found[kind]:
			var gap := Vector2(from.x + size * 0.5 + place.origin.x - spot.x, from.y + size * 0.5 + place.origin.z - spot.z)
			if gap.length() < radius + (2.2 if kind in [&"pine", &"oak"] else 0.9):
				return true
	return false
