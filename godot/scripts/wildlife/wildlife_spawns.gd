extends RefCounted
## Where the animals live, in world metres. Herds and packs come from a grid over the whole
## country, each square with its own dice, so a meadow has the same deer for everybody and
## nothing has to be kept in a list.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Roadside := preload("res://scripts/world_gen/world_roadside.gd")

const HERD_CELL := 260.0
const PACK_CELL := 620.0
const INFECTED_CELL := 480.0
const BEAR_CELL := 700.0
const BOAR_CELL := 380.0
const RABBIT_CELL := 190.0
const PERCH_CELL := 96.0  # As the tiles that draw the poles, the fences and the trees.
const SEED := 51817

## Stray dogs: [breed, pad, x, z, yaw in degrees, fur], by roadside camps, barns and the edges of town,
## each where such a dog would have had work. Saves know them by their number, so new ones go last.
## tools/qa_wildlife_dogs.gd checks that all of it is open, level ground off the roads.
const STRAYS: Array[Array] = [
	["shepherd", &"main_street", -108.0, 68.0, 60.0],
	["lab", &"camp", 14.0, 38.0, 200.0],
	["husky", &"timber_lodge", -22.0, -33.0, 140.0],
	["shepherd", &"desert_rose_motel", -47.0, -35.0, 20.0],
	["lab", &"main_street", 92.0, 121.0, 300.0],
	["husky", &"lighthouse", -40.0, 52.0, 90.0],
	["collie", &"millbrook", 106.0, -83.0, 30.0],
	["rottweiler", &"kelp_bay_port", 61.0, 62.0, 250.0],
	["bloodhound", &"cinder_ridge", 56.0, -31.0, 110.0],
	["pointer", &"fire_lookout", 15.0, -21.0, 320.0],
	["greyhound", &"silver_gulch", 48.0, -26.0, 200.0],
	["terrier", &"maple_heights", 31.0, 38.0, 70.0],
	["mutt", &"kelp_bay_city", 102.0, -104.0, 160.0],
	["shepherd", &"airfield", 103.0, -57.0, 280.0, "sable"],
	["lab", &"gull_cove", 59.0, 65.0, 20.0, "chocolate"],
	["collie", &"maple_heights", -73.0, 53.0, 190.0, "merle"],
	["mutt", &"desert_rose_motel", 46.0, -36.0, 240.0, "sandy"],
	["pointer", &"gull_cove", -75.0, -16.0, 80.0, "black"],
	["terrier", &"kelp_bay_port", 15.0, 11.0, 330.0, "black"],
	["husky", &"cinder_ridge", -67.0, 114.0, 100.0, "red"],
]
## Camps whose fire always burns: [pad, x, z]. The kits of those places draw it.
const FIRES: Array[Array] = [[&"camp", 4.0, 30.0], [&"timber_lodge", -14.0, -26.0]]


## Open country: dry, not steep, and well clear of roads, places and the river.
static func open_ground(x: float, z: float, off_road := 24.0, off_pad := 40.0, steepest := 0.38) -> bool:
	var field := Places.field()
	for pad in field.pads:
		if Vector2(x - pad["x"], z - pad["z"]).length() < float(pad["inner"]) + off_pad:
			return false
	if field.roads.gap_at(x, z) < off_road:
		return false
	if WorldField.has_river(z) and absf(x) < 1000.0 and absf(x - field.river_x(z)) < 42.0:
		return false
	return Places.height_at(x, z) > 2.4 and field.slope_at(x, z) < steepest


## The herds within reach: {key, spot, count, seed}.
static func herds_near(here: Vector2, reach: float) -> Array[Dictionary]:
	return _near(here, reach, HERD_CELL, 1, func(spot: Vector2, luck: float) -> bool:
		var share: float = [0.72, 0.5, 0.0, 0.34][Places.field().primary_biome(spot.x, spot.y)]
		return luck < share and open_ground(spot.x, spot.y))


## Wolves keep to the deeper country, a long way from anywhere people live.
static func packs_near(here: Vector2, reach: float) -> Array[Dictionary]:
	return _near(here, reach, PACK_CELL, 2, func(spot: Vector2, luck: float) -> bool:
		var share: float = [0.5, 0.75, 0.0, 0.3][Places.field().primary_biome(spot.x, spot.y)]
		return luck < share and open_ground(spot.x, spot.y, 40.0, 300.0))


## Infected predators keep to forested edges: nearer the roads and the rural places than wolves,
## still off the asphalt and the town pads.
static func infected_near(here: Vector2, reach: float) -> Array[Dictionary]:
	return _near(here, reach, INFECTED_CELL, 3, func(spot: Vector2, luck: float) -> bool:
		var share: float = [0.62, 0.7, 0.0, 0.28][Places.field().primary_biome(spot.x, spot.y)]
		return luck < share and open_ground(spot.x, spot.y, 18.0, 70.0))


## A bear has a piece of the woods to itself, well away from people.
static func bears_near(here: Vector2, reach: float) -> Array[Dictionary]:
	return _near(here, reach, BEAR_CELL, 4, func(spot: Vector2, luck: float) -> bool:
		var share: float = [0.45, 0.8, 0.0, 0.18][Places.field().primary_biome(spot.x, spot.y)]
		return luck < share and open_ground(spot.x, spot.y, 36.0, 130.0), 1, 1)


## Boars root about in the brush, not far from the roads.
static func sounders_near(here: Vector2, reach: float) -> Array[Dictionary]:
	return _near(here, reach, BOAR_CELL, 5, func(spot: Vector2, luck: float) -> bool:
		var share: float = [0.6, 0.45, 0.2, 0.3][Places.field().primary_biome(spot.x, spot.y)]
		return luck < share and open_ground(spot.x, spot.y, 20.0, 60.0))


static func rabbits_near(here: Vector2, reach: float) -> Array[Dictionary]:
	return _near(here, reach, RABBIT_CELL, 6, func(spot: Vector2, luck: float) -> bool:
		var share: float = [0.75, 0.5, 0.55, 0.5][Places.field().primary_biome(spot.x, spot.y)]
		return luck < share and open_ground(spot.x, spot.y, 10.0, 16.0))


## Every other sort of animal: which list of the manager's it goes on, how large a piece of country each
## herd has to itself, how likely one is there in the valley, the mountains, the desert and by the coast,
## how far it keeps from roads and places, and how many there are. The first number is the sort, and
## part of the name that everybody's game knows a herd by, so it never changes.
## "small" ones are only raised close by, "steep" is [least, most], "by" a place that they keep to and how
## far out from its edge, "wet" is on the water, and "night" ones only come out after dark.
const SORTS: Dictionary[int, Dictionary] = {
	7: {"kind": &"elk", "herd": &"grazers", "cell": 640.0, "share": [0.34, 0.62, 0.0, 0.14], "road": 36.0, "pad": 70.0, "count": [5, 9]},
	8: {"kind": &"pronghorn", "herd": &"grazers", "cell": 560.0, "share": [0.20, 0.0, 0.60, 0.0], "road": 26.0, "pad": 60.0, "count": [5, 9]},
	9: {"kind": &"bighorn", "herd": &"grazers", "cell": 520.0, "share": [0.0, 0.5, 0.22, 0.0], "road": 24.0, "pad": 60.0, "count": [4, 7], "steep": [0.10, 0.72]},
	10: {"kind": &"horses", "herd": &"grazers", "cell": 900.0, "share": [0.40, 0.0, 0.40, 0.12], "road": 24.0, "pad": 50.0, "count": [4, 6]},
	11: {"kind": &"bison", "herd": &"grazers", "cell": 1150.0, "share": [0.55, 0.10, 0.0, 0.0], "road": 40.0, "pad": 120.0, "count": [7, 11], "steep": [0.0, 0.24]},
	12: {"kind": &"moose", "herd": &"grazers", "cell": 760.0, "share": [0.10, 0.42, 0.0, 0.18], "road": 22.0, "pad": 60.0, "count": [1, 2]},
	13: {"kind": &"cattle", "herd": &"grazers", "cell": 190.0, "share": [0.55, 0.0, 0.0, 0.0], "road": 12.0, "pad": 14.0, "count": [4, 7], "by": [[&"millbrook"], 420.0], "steep": [0.0, 0.28]},
	14: {"kind": &"coyotes", "herd": &"hunters", "cell": 580.0, "share": [0.36, 0.12, 0.62, 0.26], "road": 16.0, "pad": 40.0, "count": [2, 3]},
	15: {"kind": &"fox", "herd": &"hunters", "cell": 460.0, "share": [0.34, 0.28, 0.16, 0.34], "road": 14.0, "pad": 24.0, "count": [1, 1]},
	16: {"kind": &"cougar", "herd": &"hunters", "cell": 980.0, "share": [0.14, 0.45, 0.42, 0.14], "road": 40.0, "pad": 160.0, "count": [1, 1], "steep": [0.05, 0.6]},
	17: {"kind": &"jackrabbits", "herd": &"rabbits", "cell": 200.0, "share": [0.08, 0.0, 0.62, 0.0], "road": 9.0, "pad": 14.0, "count": [1, 3], "small": true},
	18: {"kind": &"raccoons", "herd": &"rabbits", "cell": 110.0, "share": [0.55, 0.25, 0.0, 0.55], "road": 5.0, "pad": -30.0, "count": [1, 2], "small": true, "night": true, "by": [[&"maple_heights", &"millbrook", &"main_street", &"kelp_bay_city", &"gull_cove"], 60.0]},
	19: {"kind": &"turkeys", "herd": &"fowl", "cell": 420.0, "share": [0.42, 0.22, 0.0, 0.30], "road": 14.0, "pad": 24.0, "count": [4, 7], "small": true},
	20: {"kind": &"quail", "herd": &"fowl", "cell": 240.0, "share": [0.22, 0.0, 0.50, 0.10], "road": 7.0, "pad": 12.0, "count": [5, 8], "small": true},
	21: {"kind": &"pheasants", "herd": &"fowl", "cell": 270.0, "share": [0.46, 0.0, 0.0, 0.16], "road": 8.0, "pad": 14.0, "count": [1, 3], "small": true},
	22: {"kind": &"ducks", "herd": &"fowl", "cell": 210.0, "share": [0.72, 0.45, 0.3, 0.55], "road": 8.0, "pad": -400.0, "count": [3, 6], "wet": true},
	23: {"kind": &"geese", "herd": &"fowl", "cell": 640.0, "share": [0.30, 0.0, 0.0, 0.36], "road": 20.0, "pad": 24.0, "count": [5, 8], "steep": [0.0, 0.16]},
	24: {"kind": &"blight_stag", "herd": &"infected", "cell": 520.0, "share": [0.42, 0.46, 0.10, 0.26], "road": 16.0, "pad": 55.0, "count": [1, 2]},
	25: {"kind": &"blight_boar", "herd": &"infected", "cell": 680.0, "share": [0.34, 0.20, 0.12, 0.14], "road": 16.0, "pad": 60.0, "count": [1, 2]},
	26: {"kind": &"blight_bear", "herd": &"infected", "cell": 1250.0, "share": [0.20, 0.50, 0.0, 0.14], "road": 40.0, "pad": 150.0, "count": [1, 1]},
	27: {"kind": &"blight_coyote", "herd": &"infected", "cell": 620.0, "share": [0.14, 0.0, 0.55, 0.12], "road": 16.0, "pad": 60.0, "count": [3, 4]},
	28: {"kind": &"garden_deer", "herd": &"deer", "cell": 150.0, "share": [0.5, 0.3, 0.0, 0.5], "road": 9.0, "pad": -45.0, "count": [2, 3], "by": [[&"maple_heights", &"millbrook", &"timber_lodge"], 60.0]},
	29: {"kind": &"grizzly", "herd": &"bears", "cell": 1300.0, "share": [0.10, 0.75, 0.0, 0.0], "road": 50.0, "pad": 200.0, "count": [1, 1], "steep": [0.0, 0.5]},
}


## The herds of one of the SORTS within reach, as with the others.
static func sort_near(sort: int, here: Vector2, reach: float) -> Array[Dictionary]:
	var row: Dictionary = SORTS[sort]
	return _near(here, reach, row["cell"], sort, func(spot: Vector2, luck: float) -> bool:
		var share: float = row["share"][Places.field().primary_biome(spot.x, spot.y)]
		if luck >= share:
			return false
		if row.has("by") and not _by_place(spot, row["by"][0], row["by"][1]):
			return false
		if row.has("wet"):
			return is_finite(water_at(spot.x, spot.y))
		var steep: Array = row.get("steep", [0.0, 0.38])
		return open_ground(spot.x, spot.y, row["road"], row["pad"], steep[1]) and (steep[0] <= 0.0 or Places.field().slope_at(spot.x, spot.y) >= steep[0]), row["count"][0], row["count"][1])


static func _by_place(spot: Vector2, places: Array, out: float) -> bool:
	for id: StringName in places:
		var pad := Places.field().poi(id)
		if not pad.is_empty() and spot.distance_to(Vector2(pad["x"], pad["z"])) < float(pad["inner"]) + out:
			return true
	return false


## The top of the river or the sea there, or INF on land.
static func water_at(x: float, z: float) -> float:
	var ground := Places.height_at(x, z)
	if ground < -0.3:
		return 0.0
	var field := Places.field()
	if WorldField.has_river(z) and absf(x - field.river_x(z)) < 22.0 and ground < field.river_level(z) - 0.25:
		return field.river_level(z)
	return INF


## What each of a herd looks like, the leader first, with the same dice for everybody.
static func looks_of(kind: StringName, count: int, dice: RandomNumberGenerator) -> Array[String]:
	var made: Array[String] = []
	var pick := func(of: Array) -> String: return of[dice.randi() % of.size()]
	for i in count:
		match kind:
			&"elk":
				made.append("elk_bull" if i == 0 else ("elk_calf" if i % 4 == 3 else "elk_cow"))
			&"bighorn":
				made.append("ram" if i == 0 or i == 3 and dice.randf() < 0.5 else "ewe")
			&"horses":
				made.append(pick.call(["bay", "bay", "buckskin", "pinto", "grey"]))
			&"bison":
				made.append("bison_bull" if i % 5 == 0 else ("bison_calf" if i % 4 == 3 else "bison_cow"))
			&"moose":
				made.append(pick.call(["moose_bull", "moose_cow"]) if count == 1 else ["moose_cow", "moose_bull"][i])
			&"cattle":
				made.append(pick.call(["hereford", "hereford", "angus", "holstein"]))
			&"coyotes":
				made.append("coyote")
			&"jackrabbits":
				made.append("jackrabbit")
			&"raccoons":
				made.append("raccoon")
			&"turkeys":
				made.append("turkey" if i == 0 else "turkey_hen")
			&"pheasants":
				made.append("pheasant")
			&"ducks":
				made.append("mallard" if i % 2 == 0 else "mallard_hen")
			&"geese":
				made.append("goose")
			&"garden_deer":
				made.append("fawn" if i == 2 else "doe")
			_:
				made.append(String(kind))
	return made


## Whether a piece of country has a herd does not change, so it is only asked once.
static var _known: Dictionary[Vector3i, Dictionary] = {}


static func _near(here: Vector2, reach: float, cell: float, sort: int, good: Callable, least := 2, most := 3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var low := Vector2i(floori((here.x - reach) / cell), floori((here.y - reach) / cell))
	var high := Vector2i(floori((here.x + reach) / cell), floori((here.y + reach) / cell))
	for cz in range(low.y, high.y + 1):
		for cx in range(low.x, high.x + 1):
			var key := Vector3i(cx, cz, sort)
			if not _known.has(key):
				if _known.size() > 24000:
					_known.clear()
				_known[key] = _look_in(key, cell, good, least, most)
			var row := _known[key]
			if not row.is_empty() and (row["spot"] as Vector2).distance_to(here) <= reach:
				found.append(row)
	return found


static func _look_in(key: Vector3i, cell: float, good: Callable, least: int, most: int) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(Vector4i(key.x, key.y, key.z, SEED))
	var luck := dice.randf()
	var spot := Vector2((key.x + dice.randf_range(0.12, 0.88)) * cell, (key.y + dice.randf_range(0.12, 0.88)) * cell)
	if SORTS.has(key.z) and SORTS[key.z].has("wet") and WorldField.has_river(spot.y) and absf(spot.x - Places.field().river_x(spot.y)) < cell * 0.5:
		spot.x = Places.field().river_x(spot.y)
	if not good.call(spot, luck):
		return {}
	return {"key": key, "spot": spot, "count": dice.randi_range(least, most), "seed": dice.randi()}


## Tops of what a crow would sit on beside the roads and in the woods, in one square of
## PERCH_CELL: {key, tops, seed}, or nothing. Each is the very top of the post, the pole or the tree
## that is drawn there.
static func perches_in(cell: Vector2i) -> Dictionary:
	var field := Places.field()
	var size := PERCH_CELL
	var middle := Vector2((cell.x + 0.5) * size, (cell.y + 0.5) * size)
	var luck := hash(Vector3i(cell.x, cell.y, SEED + 9))
	var along := Roadside.furnish(field, field.roads.owned_by(cell.x * size, cell.y * size, size), 0.0, 0.0)
	var tops: Array[Vector3] = []
	for pole: Transform3D in along.get(&"pole", []):
		for x: float in [-0.7, 0.45]:
			tops.append(pole * Vector3(x, 8.38, 0.0))
	if tops.is_empty() and along.has(&"fence"):
		var rails: Array = along[&"fence"]
		for k in 3:
			# The post in the middle of a length is the highest thing on it.
			tops.append((rails[(luck + k) % rails.size()] as Transform3D) * Vector3(0.0, 1.3, 0.0))
	if tops.is_empty() and luck % 3 == 0:
		tops = _treetops(field, middle, size)
	return {} if tops.is_empty() else {"key": cell, "tops": tops.slice(0, 4), "seed": luck}


static func _treetops(field: WorldField, middle: Vector2, size: float) -> Array[Vector3]:
	var tops: Array[Vector3] = []
	var ground := func(x: float, z: float) -> Vector2: return Vector2(field.height_at(x, z), field.slope_at(x, z))
	var grown := WorldWilderness.scatter(field, middle.x - size * 0.25, middle.y - size * 0.25, size * 0.5, ground, false)
	for kind: StringName in [&"pine", &"oak"]:
		for tree: Transform3D in grown.get(kind, []):
			if tops.size() < 3:
				var variant := PlantShapes.variant_at(kind, PlantShapes.dice_at(middle.x + tree.origin.x, middle.y + tree.origin.z))
				tops.append(tree * PlantShapes.perch(kind, variant) + Vector3(middle.x, 0, middle.y))
	return tops


static func fires() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for row in FIRES:
		spots.append(Places.stand(row))
	return spots


static func stray_spot(i: int) -> Vector3:
	return Places.stand([STRAYS[i][1], STRAYS[i][2], STRAYS[i][3]])
