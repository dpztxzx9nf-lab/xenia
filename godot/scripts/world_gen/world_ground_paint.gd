class_name WorldGroundPaint
extends RefCounted
## The flat colour of the bare ground: which biome, how steep, how high, how wet.

const MEADOW := Color("86B23F")
const GRASS := Color("5E9A38")
const DEEP_GRASS := Color("47842F")
const FOREST_FLOOR := Color("3C6B30")
const CANOPY := Color("2B6136")  # Woods too far away to show single trees.
const ALPINE := Color("7C9A4E")
const HEATH := Color("6F9A50")
const SCRUB := Color("D3A057")
const SAND := Color("E2B267")
const TERRACOTTA := Color("CF7542")
const RED_BANDS: Array[Color] = [Color("B5472B"), Color("CF6236"), Color("A23C28"), Color("DD8248"), Color("BF5230")]
## Where each layer of RED_BANDS starts, repeating every STRATA_TALL metres of height.
const STRATA: Array[float] = [0.0, 6.0, 9.0, 14.5, 17.5]
const STRATA_TALL := 22.0
const GREY_ROCK := Color("8B9099")
const DARK_ROCK := Color("71767F")
const BLUFF_ROCK := Color("A89A80")
const SNOW := Color("F1F6FA")
const BEACH := Color("EBD59C")
const SEABED := Color("4E9C92")
const DEEP_SEABED := Color("1F5E70")
const PEBBLES := Color("A3A08E")
const YARD := Color("BFA36B")
const VERGE := Color("9FA35A")


## Which layer of red rock a height is in, counted up from sea level.
static func layer_at(height: float) -> int:
	var turn := floori(height / STRATA_TALL)
	var rest := height - turn * STRATA_TALL
	var layer := STRATA.size() - 1
	while STRATA[layer] > rest:
		layer -= 1
	return turn * STRATA.size() + layer


## The height a layer starts at.
static func layer_floor(layer: int) -> float:
	return floorf(float(layer) / STRATA.size()) * STRATA_TALL + STRATA[posmod(layer, STRATA.size())]


## `up` is the y of the ground's normal. `far` is for the coarse horizon, which has no trees.
static func color_at(field: WorldField, roads: WorldRoadSplines, x: float, z: float, height: float, up: float, far := false) -> Color:
	var w := field.weights_at(x, z)
	var damp := field.moisture_for(x, z, w)
	var patch := 0.5 + 0.5 * field.patch_at(x, z)
	var color := Color(0, 0, 0)
	if w.x > 0.0:
		color += MEADOW.lerp(GRASS, smoothstep(0.36, 0.56, damp)).lerp(DEEP_GRASS, smoothstep(0.55, 0.85, damp)) * w.x
	if w.y > 0.0:
		color += GRASS.lerp(ALPINE, smoothstep(80.0, 190.0, height)).lerp(GREY_ROCK, smoothstep(215.0, 285.0, height + patch * 40.0)) * w.y
	if w.z > 0.0:
		color += SCRUB.lerp(SAND, smoothstep(0.4, 0.62, patch)).lerp(TERRACOTTA, smoothstep(50.0, 78.0, height) * 0.75) * w.z
	if w.w > 0.0:
		color += HEATH.lerp(GRASS, smoothstep(0.45, 0.65, patch)) * w.w
	var woods := field.forest_at(x, z, height, w)
	color = color.lerp(CANOPY if far else FOREST_FLOOR, woods * (0.95 if far else 0.8))
	# Snow settles on the high ground, but not on anything steep.
	color = color.lerp(SNOW, smoothstep(WorldField.SNOWLINE - 22.0, WorldField.SNOWLINE + 14.0, height + (patch - 0.5) * 70.0) * smoothstep(0.56, 0.72, up))
	# 28 degrees and steeper is bare rock.
	var bare := smoothstep(0.905, 0.865, up)
	if bare > 0.0:
		var rock := GREY_ROCK.lerp(DARK_ROCK, smoothstep(0.45, 0.6, patch)) * (w.x + w.y) + BLUFF_ROCK * w.w
		if w.z > 0.0:
			rock += RED_BANDS[posmod(layer_at(height), RED_BANDS.size())] * w.z
		color = color.lerp(rock, bare)
	if height < 3.4 and z > 700.0:
		var inland := field.inland_at(x, z)
		if inland < 45.0:
			color = color.lerp(BEACH, smoothstep(3.4, 1.9, height) * smoothstep(45.0, 30.0, inland))
		if height < 0.0:
			color = SEABED.lerp(DEEP_SEABED, smoothstep(-2.0, -18.0, height)) if height < -0.8 else BEACH.lerp(SEABED, -height / 0.8)
	var water := field.water_level_at(x, z)
	if water > WorldField.SEA_LEVEL and height < water + 0.5:
		color = PEBBLES
	color = color.lerp(YARD, 0.55 * (1.0 - smoothstep(0.0, 0.12, field.poi_clearance_factor(x, z))))
	if roads:
		var gap := roads.edge_gap(x, z)
		if gap < 5.0:
			color = color.lerp(VERGE, 0.6 * smoothstep(5.0, 1.0, gap))
	color.a = 1.0
	return color
