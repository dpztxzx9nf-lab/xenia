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


static func _near(here: Vector2, reach: float, cell: float, sort: int, good: Callable, least := 2, most := 3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var low := Vector2i(floori((here.x - reach) / cell), floori((here.y - reach) / cell))
	var high := Vector2i(floori((here.x + reach) / cell), floori((here.y + reach) / cell))
	for cz in range(low.y, high.y + 1):
		for cx in range(low.x, high.x + 1):
			var dice := RandomNumberGenerator.new()
			dice.seed = hash(Vector4i(cx, cz, sort, SEED))
			var luck := dice.randf()
			var spot := Vector2((cx + dice.randf_range(0.12, 0.88)) * cell, (cz + dice.randf_range(0.12, 0.88)) * cell)
			if spot.distance_to(here) > reach or not good.call(spot, luck):
				continue
			found.append({"key": Vector3i(cx, cz, sort), "spot": spot, "count": dice.randi_range(least, most), "seed": dice.randi()})
	return found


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
