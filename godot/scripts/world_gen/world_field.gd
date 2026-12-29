class_name WorldField
extends RefCounted
## The shape of the open world: one deterministic function from a place to its ground.
## Client and dedicated server ask the same questions and get the same answers. It is pure
## math with fixed seeds, touches no scene or GPU, and is safe to read from worker threads.
##
## North is -z, the sea is y = 0, places are 64-bit metres. Inside CORE the layout is laid
## out by hand: a river valley, the Rocky Mountains north, Red Mesa east and Kelp Bay
## south. Past it the same biomes carry on without end from climate noise.
##
## height_at() is the finished ground, roads and pads included. Everything seen on the
## horizon is this ground.

enum Biome { VALLEY, ALPINE, DESERT, COAST }

const CORE := 8000.0
const CORE_FADE := 3000.0
const SEA := 0.0
const SEA_FLOOR := -45.0
const TREELINE := 300.0
const SNOWLINE := 345.0

## The river, from a mountain tarn to the bay: [z, x, water level], north to south.
const RIVER: Array[Vector3] = [
	Vector3(-6200, -520, 172), Vector3(-5000, -470, 140), Vector3(-3200, -420, 82),
	Vector3(-1400, -350, 45), Vector3(0, -330, 26), Vector3(2300, -320, 9), Vector3(3700, -150, 0),
	Vector3(4600, -100, 0),
]
const RIVER_HALF := 15.0
const RIVER_DEPTH := 3.6
## The mountain the fire road climbs: a summit ridge with a broad, even south face.
const MINE_REACH := 220.0
const LOOKOUT_WEST := 1300.0
const LOOKOUT_EAST := 1700.0
const LOOKOUT_Z := -4750.0
const LOOKOUT_TOP := 392.0
const LOOKOUT_GRADE := 0.36
const HOLLOW := Vector2(850, -3380)
## The canyon the desert highway follows, between these two places.
const CANYON_FROM := Vector2(3000, 350)
const CANYON_TO := Vector2(5450, -500)
const MESA_TIER := 48.0

var pads: Array[Dictionary] = []
## Where one road leaves another partway, by name. Shaped like a pad, but it moves no ground.
var junctions: Dictionary[StringName, Dictionary] = {}
var roads: WorldRoadSplines
var _mine := Vector2.INF

var _warp: FastNoiseLite
var _broad: FastNoiseLite
var _hills: FastNoiseLite
var _rough: FastNoiseLite
var _ridge: FastNoiseLite
var _climate: FastNoiseLite


func _init(with_roads := true) -> void:
	_warp = _noise(4101, 1.0 / 2600.0, 2)
	_broad = _noise(4102, 1.0 / 1900.0, 1)
	_hills = _noise(4103, 1.0 / 820.0, 2)
	_rough = _noise(4104, 1.0 / 210.0, 2)
	_ridge = _noise(4105, 1.0 / 3000.0, 1)
	_climate = _noise(4106, 1.0 / 8200.0, 2)
	register_poi_stamp(&"main_street", 0, 0, 170, 420)
	register_poi_stamp(&"camp", 1150, -1450, 70, 240)
	register_poi_stamp(&"timber_lodge", 350, -3150, 80, 280)
	register_poi_stamp(&"fire_lookout", 1500, LOOKOUT_Z, 24, 90, LOOKOUT_TOP)
	register_poi_stamp(&"desert_rose_motel", 3000, 350, 90, 320)
	register_poi_stamp(&"airfield", 5450, -500, 380, 760)
	register_poi_stamp(&"kelp_bay_port", 500, 3450, 130, 380)
	register_poi_stamp(&"lighthouse", 2500, 5150, 60, 220)
	# Later places go at the end. Whoever adds one adds its ground to new_ground.gd too, so that no
	# base that already stands there is caught under it.
	register_poi_stamp(&"kelp_bay_city", 950, 2550, 205, 480)
	register_poi_stamp(&"maple_heights", 850, 1750, 205, 440)
	register_poi_stamp(&"millbrook", -1250, 600, 205, 440)
	register_poi_stamp(&"cinder_ridge", -1250, -3050, 205, 440)
	register_poi_stamp(&"silver_gulch", 3420, 2080, 175, 275)
	register_poi_stamp(&"gull_cove", -262, 3720, 100, 170, 4.2)
	if with_roads:
		roads = WorldRoadSplines.new()
		roads.build(self)


static func _noise(noise_seed: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = noise_seed
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	noise.fractal_octaves = octaves
	return noise


## Level the ground for a place: flat to `inner` metres out, back to the land by `outer`.
## Without a height it settles at the ground already there. Register before streaming
## starts; the roads are surveyed again to meet the new ground.
func register_poi_stamp(id: StringName, x: float, z: float, inner: float, outer: float, height := NAN) -> void:
	var level := height
	if is_nan(level):
		# The mean of the land under the pad, so the cut and the fill are about equal.
		level = 0.0
		for i in 9:
			level += natural_at(x + (i % 3 - 1) * inner * 0.7, z + (floori(i / 3.0) - 1) * inner * 0.7) / 9.0
		level = maxf(level, 4.0)
	pads.append({"id": id, "x": x, "z": z, "inner": inner, "outer": outer, "height": level})
	if id == &"cinder_ridge":
		_mine = Vector2(x, z)
	if roads:
		var again := WorldRoadSplines.new()
		again.build(self)
		roads = again


func poi(id: StringName) -> Dictionary:
	for pad in pads:
		if pad["id"] == id:
			return pad
	return junctions.get(id, {})


# Questions

## The finished surface: what a foot or a tyre touches.
func height_at(x: float, z: float) -> float:
	var land := graded_at(x, z)
	if absf(x - _mine.x) < MINE_REACH and absf(z - _mine.y) < MINE_REACH:
		land += MinePit.depth_at(x - _mine.x, z - _mine.y)
	return roads.shape(x, z, land, true) if roads else land


## The soil: the same, but dug out a little under paving and the rock of the pit, which are
## meshes of their own. `reach` is how far apart the corners of the asking grid are.
func soil_at(x: float, z: float, reach := 4.35) -> float:
	var land := graded_at(x, z)
	if absf(x - _mine.x) < MINE_REACH and absf(z - _mine.y) < MINE_REACH:
		land += MinePit.soil_at(x - _mine.x, z - _mine.y, reach)
	return roads.shape(x, z, land, false) if roads else land


func normal_at(x: float, z: float, reach := 1.5) -> Vector3:
	return Vector3(height_at(x - reach, z) - height_at(x + reach, z), reach * 2.0,
		height_at(x, z - reach) - height_at(x, z + reach)).normalized()


## Rise over run: 0 is flat, 1 is 45 degrees.
func slope_at(x: float, z: float) -> float:
	var up := normal_at(x, z)
	return sqrt(maxf(1.0 - up.y * up.y, 0.0)) / maxf(up.y, 0.0001)


## 0 is bone dry, 1 is a river bank.
func moisture_at(x: float, z: float) -> float:
	return moisture_from(x, z, biome_weights(x, z))


func moisture_from(x: float, z: float, weights: Vector4) -> float:
	var damp := weights.x * 0.55 + weights.y * 0.62 + weights.z * 0.08 + weights.w * 0.5
	damp += _hills.get_noise_2d(x + 5000.0, z) * 0.3 * (1.0 - weights.z * 0.7)
	if absf(x) < 1500.0 and z > RIVER[0].x and z < RIVER[-1].x:
		damp += 0.35 * (1.0 - smoothstep(20.0, 260.0, absf(x - river_x(z))))
	return clampf(damp, 0.0, 1.0)


## Shares of (valley, alpine, desert, coast). They always add up to 1.
func biome_weights(x: float, z: float) -> Vector4:
	var core := core_at(x, z)
	var alpine := 0.0
	var coast := 0.0
	var desert := 0.0
	if core > 0.0:
		var wx := x + _warp.get_noise_2d(x, z) * 1500.0
		var wz := z + _warp.get_noise_2d(x + 9000.0, z - 9000.0) * 1300.0
		alpine = 1.0 - smoothstep(-3800.0, -2600.0, wz)
		coast = smoothstep(2400.0, 3600.0, wz)
		desert = smoothstep(1900.0, 3100.0, wx)
	if core < 1.0:
		var cold := _climate.get_noise_2d(x, z)
		var dry := _climate.get_noise_2d(x - 40000.0, z + 40000.0)
		if x > 6000.0 and x < 18000.0:
			# Red Mesa runs on for some way before the climate changes.
			var east := smoothstep(6000.0, 8000.0, x) * smoothstep(18000.0, 13000.0, x) * smoothstep(5500.0, 3000.0, absf(z))
			cold *= 1.0 - east
			dry = lerpf(dry, 0.25, east)
		alpine = lerpf(smoothstep(0.1, 0.3, cold), alpine, core)
		coast = lerpf(smoothstep(0.1, 0.3, -cold), coast, core)
		desert = lerpf(smoothstep(0.02, 0.2, dry), desert, core)
	var rest := 1.0 - alpine
	coast *= rest
	rest -= coast
	desert *= rest
	return Vector4(rest - desert, alpine, desert, coast)


func primary_biome(x: float, z: float) -> Biome:
	var weights := biome_weights(x, z)
	return weights.max_axis_index() as Biome


## 1 in the laid-out core, 0 where the endless country has taken over.
func core_at(x: float, z: float) -> float:
	var out := maxf(absf(x), absf(z))
	if out <= CORE:
		return 1.0
	# An uneven fade, so the core never reads as a square from the air.
	var fade := CORE_FADE * (1.0 + 0.9 * _broad.get_noise_2d(x * 0.6, z * 0.6 + 30000.0))
	return 1.0 - smoothstep(CORE, CORE + fade, out)


# The river

func river_x(z: float) -> float:
	return _river(z).y + _hills.get_noise_2d(z * 1.3, 7700.0) * 170.0 * smoothstep(4300.0, 3300.0, z)


func river_level(z: float) -> float:
	return _river(z).z


static func _river(z: float) -> Vector3:
	if z <= RIVER[0].x:
		return RIVER[0]
	for i in range(1, RIVER.size()):
		if z < RIVER[i].x:
			return RIVER[i - 1].lerp(RIVER[i], (z - RIVER[i - 1].x) / (RIVER[i].x - RIVER[i - 1].x))
	return RIVER[-1]


## True where there is a river to draw or to swim in.
static func has_river(z: float) -> bool:
	return z > RIVER[0].x + 150.0 and z < 3760.0


# The land

## The canyon floor's middle, from the motel to the airfield and on east.
func canyon_z(x: float) -> float:
	var along := clampf((x - CANYON_FROM.x) / (CANYON_TO.x - CANYON_FROM.x), 0.0, 1.0)
	var bend := along * (1.0 - along) * 4.0
	return lerpf(CANYON_FROM.y, CANYON_TO.y, smoothstep(0.0, 1.0, along)) + _hills.get_noise_2d(x, 3300.0) * 260.0 * bend


## The land with its pads levelled and the river cut, but no roads yet.
func graded_at(x: float, z: float) -> float:
	var h := natural_at(x, z)
	for pad in pads:
		var outer: float = pad["outer"]
		var dx: float = x - pad["x"]
		var dz: float = z - pad["z"]
		if absf(dx) < outer and absf(dz) < outer:
			h = lerpf(pad["height"], h, smoothstep(pad["inner"], outer, sqrt(dx * dx + dz * dz)))
	if absf(x) < 1000.0 and has_river(z):
		var bank := absf(x - river_x(z))
		if bank < 40.0:
			var bed := river_level(z) - RIVER_DEPTH * smoothstep(RIVER[0].x + 150.0, RIVER[0].x + 500.0, z)
			h = lerpf(bed, h, smoothstep(RIVER_HALF - 3.0, 40.0, bank))
	return h


## The untouched land.
func natural_at(x: float, z: float) -> float:
	var weights := biome_weights(x, z)
	var core := core_at(x, z)
	var run := 9000.0  # metres from the river
	var level := 26.0
	if core > 0.0:
		run = lerpf(run, absf(x - river_x(z)), core)
		level = lerpf(level, river_level(z), core)
	var hills := _hills.get_noise_2d(x, z)
	var rough := _rough.get_noise_2d(x, z)
	var h := 0.0
	if weights.x > 0.0:
		h += weights.x * _valley(x, z, run, level, hills, rough)
	if weights.y > 0.0:
		h += weights.y * _alpine(x, z, run, level, hills, rough)
	if weights.z > 0.0:
		h += weights.z * _desert(x, z, hills, rough)
	if weights.w > 0.0:
		h += weights.w * _coast(x, z, core, hills, rough)
	# The river has worn a broad flat floor, narrow in the mountains and wide at the town.
	if run < 1700.0 and z < 4400.0:
		var open := smoothstep(-4200.0, -1500.0, z)
		var near := lerpf(50.0, 330.0, open)
		var far := lerpf(850.0, 1650.0, open)
		var worn := (1.0 - smoothstep(near, far, run)) * (1.0 - smoothstep(3200.0, 4300.0, z))
		h = lerpf(h, level + 4.5 + rough * 1.2, worn)
	return h


func _valley(x: float, z: float, run: float, level: float, hills: float, rough: float) -> float:
	var broad := _broad.get_noise_2d(x, z)
	return level + 14.0 + hills * 13.0 + rough * 2.5 + smoothstep(700.0, 3000.0, run) * (38.0 + 42.0 * broad)


## Ridged noise: long connected spines with saddles between, never a lone spike.
func _alpine(x: float, z: float, run: float, level: float, hills: float, rough: float) -> float:
	var spine := 1.0 - absf(_ridge.get_noise_2d(x, z))
	spine *= spine
	var spur := 1.0 - absf(_ridge.get_noise_2d(x * 2.7 + 5000.0, z * 2.7))
	spur *= spur
	var rib := 1.0 - absf(_ridge.get_noise_2d(x * 6.2, z * 6.2 + 5000.0))
	var tall := spine * (205.0 + 165.0 * spur + 68.0 * rib * spur)
	var h := maxf(level * 0.5, 40.0) + 28.0 + tall + hills * 18.0 + rough * 7.0
	# A high meadow between the lodge and the foot of the climb.
	var hollow := sqrt((x - HOLLOW.x) * (x - HOLLOW.x) + (z - HOLLOW.y) * (z - HOLLOW.y))
	if hollow < 1400.0:
		h = lerpf(level + 16.0 + hills * 9.0 + rough * 2.0, h, smoothstep(550.0, 1400.0, hollow))
	# The lookout's own mountain.
	var dx := maxf(maxf(LOOKOUT_WEST - x, x - LOOKOUT_EAST), 0.0)
	var dz := z - LOOKOUT_Z
	if dx < 1300.0 and absf(dz) < 1300.0:
		var away := sqrt(dx * dx + dz * dz)
		var steep := LOOKOUT_GRADE if dz > 0.0 else LOOKOUT_GRADE + 0.2 * smoothstep(0.0, 200.0, -dz)
		var face := maxf(LOOKOUT_TOP - steep * maxf(away - 24.0, 0.0), level - 30.0)
		# The summit ridge falls away to both sides of the top.
		face -= 0.1 * absf(x - 1500.0) * (1.0 - smoothstep(0.0, 280.0, away))
		face += (rib - 0.7) * 34.0 * smoothstep(40.0, 320.0, away) + rough * 5.0 * smoothstep(30.0, 90.0, away)
		h = lerpf(face, h, smoothstep(760.0, 1250.0, away))
	return h


## Flat-topped mesas in tiers. Each wall is sheer in places and a long ramp in others, so
## there is always a way up.
func _desert(x: float, z: float, hills: float, rough: float) -> float:
	var mass := _broad.get_noise_2d(x + 21000.0, z) + hills * 0.32 + rough * 0.05 + 0.22
	if x > 1500.0 and x < 9500.0:
		mass -= 1.3 * (1.0 - smoothstep(70.0, 430.0, absf(z - canyon_z(x)))) * smoothstep(9500.0, 8000.0, x)
	var ramp := smoothstep(0.1, 0.5, _hills.get_noise_2d(x * 0.8 - 7000.0, z * 0.8))
	var wide := lerpf(0.055, 0.2, ramp)
	var h := 60.0 + hills * 9.0 + rough * 2.0
	h += MESA_TIER * smoothstep(0.08, 0.08 + wide, mass)
	h += MESA_TIER * smoothstep(0.3, 0.3 + wide, mass)
	h += MESA_TIER * smoothstep(0.52, 0.52 + wide, mass)
	return h


## Metres inland of the shoreline; below zero is sea.
func shore_at(x: float, z: float, core: float) -> float:
	var inland := 9000.0
	if core < 1.0:
		inland = (0.32 + _climate.get_noise_2d(x, z)) * 7000.0
	if core > 0.0:
		var line := 5450.0 + _broad.get_noise_2d(x, 1200.0) * 420.0
		line += _hills.get_noise_2d(x * 1.6, z * 1.6 + 6000.0) * 190.0 + _rough.get_noise_2d(x, z + 900.0) * 34.0
		line -= 1800.0 * (1.0 - smoothstep(550.0, 1650.0, absf(x - 450.0 + _hills.get_noise_2d(z * 1.4, 12000.0) * 420.0)))
		inland = lerpf(inland, line - z, core)
	return inland


func _coast(x: float, z: float, core: float, hills: float, rough: float) -> float:
	var inland := shore_at(x, z, core)
	if inland < 0.0:
		return maxf(-2.5 * minf(-inland / 45.0, 1.0) + inland * 0.03, SEA_FLOOR)
	# Low sand around the head of the bay, sheer bluffs out on the headlands.
	var sheer := smoothstep(-0.6, 0.0, _hills.get_noise_2d(x * 0.9 + 3000.0, z * 0.9))
	if core > 0.0:
		sheer *= lerpf(1.0, smoothstep(700.0, 1300.0, absf(x - 450.0) + maxf(z - 3700.0, 0.0) * 0.4), core)
	var h := 2.6 * minf(inland / 40.0, 1.0)
	h += (12.0 + 40.0 * sheer) * smoothstep(34.0, lerpf(520.0, 105.0, sheer), inland)
	return h + smoothstep(100.0, 900.0, inland) * (12.0 + hills * 14.0 + rough * 3.0)
