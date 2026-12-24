class_name WorldField
extends RefCounted
## The shape of the open world as a pure function of (x, z), with north towards -z.
##
## Clients and the dedicated server each make their own and must agree on every height, so
## nothing here touches rendering, the clock or a random generator. Only fixed-seed noise,
## arithmetic and square roots shape the ground: unlike sin or pow, those give the same
## result on every platform. The core world is about 4 km across (-2000..+2000), but the
## field has a value everywhere, so it can be streamed further out at any time.
##
## Order of work: biome heights -> coastline -> river -> POI pads -> roads.
## Once set up it is read only, and safe to sample from worker threads.

const SEA_LEVEL := 0.0
const CHUNK := 96.0  # The side of a streamed chunk, shared by everything built per chunk.
const HALF_WORLD := 2000.0

const RURAL := &"rural_valley"
const MOUNTAIN := &"rocky_mountain"
const MESA := &"red_mesa"
const COAST := &"coastal_harbor"
## The order of the four weights in a Vector4.
const BIOMES: Array[StringName] = [RURAL, MOUNTAIN, MESA, COAST]

const TRANSITION := 165.0  # Half of a border between two biomes, before warping.
const WARP := 110.0
const MOUNTAIN_FROM := 570.0  # How far north, east and south the valley gives way.
const MESA_FROM := 570.0
const COAST_FROM := 690.0
const TREELINE := 235.0
const SNOWLINE := 285.0

const RIVER_HALF := 8.0
const RIVER_REACH := 110.0
const RIVER_STEP := 16.0
## From the foot of the mountains, round Main Town and into Kelp Bay.
const RIVER_COURSE: PackedVector2Array = [
	Vector2(-900, -760), Vector2(-840, -540), Vector2(-890, -300), Vector2(-820, -60), Vector2(-850, 170),
	Vector2(-740, 390), Vector2(-540, 500), Vector2(-330, 490), Vector2(-190, 620), Vector2(-70, 760),
	Vector2(20, 900), Vector2(120, 1010), Vector2(200, 1090),
]
## The road from the motel to the airfield runs through here.
const CANYON: PackedVector2Array = [Vector2(950, -70), Vector2(1080, 0), Vector2(1200, 95), Vector2(1280, 160)]
const COVE := Vector2(260, 1160)
const COVE_RADIUS := 220.0
const COVE_MOUTH := Vector2(330, 1900)
const COVE_MOUTH_HALF := 120.0
const AIRFIELD := Vector2(1480, 260)

## The places the world is built around. Each is at least 500 m from its neighbours.
const DEFAULT_POIS: Array[Dictionary] = [
	{"id": &"main_street", "name": "MAIN STREET", "center": Vector2(0, 0), "radius": 150.0, "blend": 130.0, "height": 13.0},
	{"id": &"camp", "name": "CAMP", "center": Vector2(-570, 150), "radius": 60.0, "blend": 80.0, "height": 15.0},
	{"id": &"timber_lodge", "name": "TIMBER LODGE", "center": Vector2(-140, -830), "radius": 65.0, "blend": 110.0, "height": 68.0},
	{"id": &"fire_lookout", "name": "FIRE LOOKOUT", "center": Vector2(310, -1110), "radius": 32.0, "blend": 80.0, "height": 168.0},
	{"id": &"desert_rose_motel", "name": "DESERT ROSE MOTEL", "center": Vector2(800, -70), "radius": 85.0, "blend": 100.0, "height": 38.0},
	{"id": &"airfield", "name": "AIRFIELD", "center": AIRFIELD, "radius": 210.0, "blend": 90.0, "height": 80.0},
	{"id": &"kelp_bay_port", "name": "KELP BAY PORT", "center": Vector2(190, 850), "radius": 95.0, "blend": 90.0, "height": 3.2},
	{"id": &"lighthouse", "name": "KELP HEAD LIGHT", "center": Vector2(-420, 1190), "radius": 42.0, "blend": 60.0, "height": 27.0},
]

var world_seed := 0
var _warp_x := FastNoiseLite.new()
var _warp_z := FastNoiseLite.new()
var _rolling := FastNoiseLite.new()  # Broad hills.
var _detail := FastNoiseLite.new()  # Lumps and hollows.
var _ridge := FastNoiseLite.new()
var _mesa := FastNoiseLite.new()
var _damp := FastNoiseLite.new()
var _stamps: Array[Dictionary] = []
# The same stamps, laid out for speed.
var _stamp_at := PackedVector2Array()
var _stamp_radius := PackedFloat32Array()
var _stamp_blend := PackedFloat32Array()
var _stamp_height := PackedFloat32Array()
var _river: WorldPolylineGrid
var _river_points := PackedVector2Array()
var _river_levels := PackedFloat32Array()
var _roads: WorldRoadSplines


## `offset` moves every noise seed at once. All games that share a world must use the same.
func _init(offset := 0, default_pois := true) -> void:
	world_seed = offset
	_noise(_warp_x, 11, 0.0011, 2, 0.35)
	_noise(_warp_z, 12, 0.0011, 2, 0.35)
	_noise(_rolling, 13, 0.0023, 3, 0.4)
	_noise(_detail, 14, 0.011, 3, 0.45)
	_noise(_ridge, 15, 0.0016, 4, 0.38)
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_noise(_mesa, 16, 0.0021, 3, 0.35)
	_noise(_damp, 17, 0.0046, 3, 0.5)
	_lay_river()
	if default_pois:
		for poi in DEFAULT_POIS:
			register_poi_stamp(poi["id"], poi["center"], poi["radius"], poi["blend"], poi["height"], poi["name"])


func _noise(noise: FastNoiseLite, number: int, frequency: float, octaves: int, gain: float) -> void:
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 7100 + number + world_seed
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	noise.fractal_gain = gain


# Biomes

## How much of each biome is here, in the order of BIOMES. They add up to 1.
func weights_at(x: float, z: float) -> Vector4:
	var wx := x + _warp_x.get_noise_2d(x, z) * WARP
	var wz := z + _warp_z.get_noise_2d(x, z) * WARP
	# Each biome's pull grows with distance into its side, and the strongest pulls win. Two
	# neighbours always meet along a curve this way, corners of the map included.
	var pull := Vector4(0.0, -wz - MOUNTAIN_FROM, wx - MESA_FROM, (wz - COAST_FROM) * 1.2)
	var top := maxf(maxf(0.0, pull.y), maxf(pull.z, pull.w))
	# In a corner two pulls change at once, so the border there is stretched to match.
	var second := maxf(minf(maxf(pull.y, pull.w), pull.z), 0.0)
	var wide := TRANSITION * (1.0 + 0.45 * smoothstep(60.0, 460.0, second))
	var w := Vector4(
		smoothstep(wide, 0.0, top), smoothstep(wide, 0.0, top - pull.y),
		smoothstep(wide, 0.0, top - pull.z), smoothstep(wide, 0.0, top - pull.w))
	return w / (w.x + w.y + w.z + w.w)


func biome_weights(x: float, z: float) -> Dictionary:
	var w := weights_at(x, z)
	return {RURAL: w.x, MOUNTAIN: w.y, MESA: w.z, COAST: w.w}


func dominant_biome(x: float, z: float) -> StringName:
	return BIOMES[weights_at(x, z).max_axis_index()]


# Ground

## The ground anyone stands on, roads included.
func height_at(x: float, z: float) -> float:
	var ground := ungraded_height_at(x, z)
	return _roads.grade(x, z, ground) if _roads else ground


## The ground before any road is cut into it.
func ungraded_height_at(x: float, z: float) -> float:
	var height := _carve_river(x, z, _land(x, z))
	for i in _stamp_at.size():
		var dx := x - _stamp_at[i].x
		var dz := z - _stamp_at[i].y
		var radius := _stamp_radius[i]
		var reach := radius + _stamp_blend[i] * 1.3
		var gap := dx * dx + dz * dz
		if gap >= reach * reach:
			continue
		# The skirt is a little wider in some places than others, so a pad is not a perfect disc.
		var blend := _stamp_blend[i] * (1.0 + 0.3 * _rolling.get_noise_2d(x * 3.0, z * 3.0))
		height = lerpf(_stamp_height[i], height, smoothstep(radius, radius + blend, sqrt(gap)))
	return height


## Rise per metre towards +x and +z.
func gradient_at(x: float, z: float, step := 1.5) -> Vector2:
	return Vector2(height_at(x + step, z) - height_at(x - step, z), height_at(x, z + step) - height_at(x, z - step)) / (step * 2.0)


func normal_at(x: float, z: float) -> Vector3:
	var rise := gradient_at(x, z)
	return Vector3(-rise.x, 1.0, -rise.y).normalized()


## In degrees from level.
func slope_at(x: float, z: float) -> float:
	return rad_to_deg(atan(gradient_at(x, z).length()))


## From 0 (bone dry) to 1 (waterlogged).
func moisture_at(x: float, z: float) -> float:
	return moisture_for(x, z, weights_at(x, z))


func moisture_for(x: float, z: float, w: Vector4) -> float:
	var damp := 0.5 + 0.42 * _damp.get_noise_2d(x, z) + 0.12 * w.y + 0.06 * w.w - 0.42 * w.z
	var hits := _river.query(x, z)
	if not hits.is_empty():
		damp += 0.3 * smoothstep(RIVER_REACH, RIVER_HALF, hits[3])
	return clampf(damp, 0.0, 1.0)


## Loose patches, from -1 to 1, for varying colour and cover.
func patch_at(x: float, z: float) -> float:
	return clampf(_detail.get_noise_2d(x * 1.6 - 900.0, z * 1.6) * 1.3, -1.0, 1.0)


## How wooded the ground is, from 0 to 1. Both the ground paint and the trees follow it.
func forest_at(x: float, z: float, height: float, w: Vector4) -> float:
	var groves := 0.5 + 0.5 * _damp.get_noise_2d(x * 1.7 + 4000.0, z * 1.7)
	var hills := smoothstep(16.0, 46.0, height)
	var valley := smoothstep(0.55, 0.72, groves + 0.17 * hills) * lerpf(0.6, 0.9, hills)
	var mountain := smoothstep(0.26, 0.5, groves) * 0.95
	var shore := smoothstep(0.52, 0.72, groves) * 0.5 * smoothstep(4.0, 12.0, height)
	var cover := w.x * valley + w.y * mountain + w.w * shore
	return cover * smoothstep(TREELINE + 20.0, TREELINE - 45.0, height + 40.0 * _detail.get_noise_2d(x, z))


func _land(x: float, z: float) -> float:
	var w := weights_at(x, z)
	var rolling := 0.5 + 0.5 * _rolling.get_noise_2d(x, z)
	var detail := _detail.get_noise_2d(x, z)
	var height := 0.0
	if w.x > 0.0:
		height += w.x * _valley(x, z, rolling, detail)
	if w.y > 0.0:
		height += w.y * _mountain(x, z, detail)
	if w.z > 0.0:
		height += w.z * _mesas(x, z, detail)
	if w.w > 0.0:
		height += w.w * (21.0 + 14.0 * rolling + 3.0 * detail)
	return _shore(x, z, height) if z > 700.0 else height


## A broad flat floor falling gently towards the sea, with wooded hills around it.
func _valley(x: float, z: float, rolling: float, detail: float) -> float:
	var bottom := 6.0 + 7.0 * smoothstep(900.0, -300.0, z)
	var aside := Vector2(maxf(absf(x + 200.0) - 480.0, 0.0), maxf(absf(z - 330.0) - 400.0, 0.0)).length()
	var hills := smoothstep(60.0, 760.0, aside)
	return bottom + hills * (18.0 + 74.0 * rolling) + detail * (1.3 + 6.0 * hills)


func _mountain(x: float, z: float, detail: float) -> float:
	var north := -z
	var base := 20.0 + 108.0 * smoothstep(480.0, 1420.0, north)
	# A gap in the range. It climbs to a saddle and drops away again on the far side.
	var gap_x := lerpf(-140.0, 50.0, smoothstep(820.0, 1400.0, north))
	var walls := smoothstep(70.0, 430.0, absf(x - gap_x))
	base -= 54.0 * smoothstep(1500.0, 2050.0, north) * (1.0 - walls)
	var ridge := 0.5 + 0.5 * _ridge.get_noise_2d(x, z)
	var height := base + ridge * ridge * 225.0 * smoothstep(600.0, 1350.0, north) * lerpf(0.1, 1.0, walls)
	height += _peak(x, z, Vector2(-480, -1540), 600.0, 215.0) + _peak(x, z, Vector2(840, -1700), 680.0, 260.0)
	height += _peak(x, z, Vector2(-1350, -1400), 640.0, 170.0)
	return height + detail * (3.0 + 7.0 * walls)


static func _peak(x: float, z: float, at: Vector2, radius: float, tall: float) -> float:
	var near := 1.0 - Vector2(x, z).distance_to(at) / radius
	return tall * near * sqrt(near) if near > 0.0 else 0.0


## High desert that steps up into plateaus, with one canyon and one very wide flat top.
func _mesas(x: float, z: float, detail: float) -> float:
	var level := 0.5 + 0.5 * _mesa.get_noise_2d(x, z)
	var spot := Vector2(x, z)
	level = lerpf(level, 0.565, smoothstep(470.0, 300.0, spot.distance_to(AIRFIELD)))
	level = lerpf(0.4, level, smoothstep(640.0, 930.0, x))
	var steps := 19.0 * smoothstep(0.5, 0.54, level) + 21.0 * smoothstep(0.595, 0.635, level) + 25.0 * smoothstep(0.7, 0.74, level)
	if x > 550.0 and x < 1700.0 and absf(z) < 600.0:
		var gap := INF
		for i in CANYON.size() - 1:
			gap = minf(gap, spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, CANYON[i], CANYON[i + 1])))
		var near := smoothstep(330.0, 170.0, gap) * smoothstep(1390.0, 1230.0, x) * smoothstep(780.0, 960.0, x)
		if near > 0.0:
			# Redwall Canyon: a floor climbing to the airfield, with cliffs in three steps.
			gap += detail * 20.0
			var walls := 20.0 * smoothstep(33.0, 45.0, gap) + 21.0 * smoothstep(58.0, 71.0, gap) + 17.0 * smoothstep(94.0, 105.0, gap)
			steps = lerpf(steps, walls + 16.0 * smoothstep(980.0, 1290.0, x) * smoothstep(58.0, 30.0, gap), near)
	return 22.0 + 34.0 * smoothstep(560.0, 1250.0, x) + steps + 7.0 * level + detail * 1.6


## How far inland a spot is. Negative out at sea.
func inland_at(x: float, z: float) -> float:
	return _coastline(x, z).x


## x: how far inland, y: how sheltered by the cove.
func _coastline(x: float, z: float) -> Vector2:
	var shore := 1255.0 + 95.0 * _rolling.get_noise_2d(x * 0.8, 5000.0) + 16.0 * _detail.get_noise_2d(x, z)
	# Kelp Head to the west of the bay and another headland to the east.
	shore += 150.0 * smoothstep(230.0, 40.0, absf(x + 420.0)) + 130.0 * smoothstep(300.0, 60.0, absf(x - 760.0))
	var spot := Vector2(x, z)
	var cove := spot.distance_to(COVE) - COVE_RADIUS + 14.0 * _detail.get_noise_2d(x, z)
	var mouth := spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, COVE, COVE_MOUTH)) - COVE_MOUTH_HALF
	return Vector2(minf(shore - z, minf(cove, mouth)), smoothstep(340.0, 70.0, cove))


func _shore(x: float, z: float, land: float) -> float:
	var coast := _coastline(x, z)
	var inland := coast.x
	if inland <= 0.0:
		return SEA_LEVEL + maxf(inland * 0.07, -5.0) - 22.0 * smoothstep(-20.0, -330.0, inland)
	# A strip of beach, then a gentle rise inside the bay and bluffs along the open coast.
	var rise := lerpf(28.0 + 0.8 * land, 185.0, coast.y)
	return SEA_LEVEL + lerpf(minf(inland * 0.11, 1.8), land, smoothstep(9.0, 9.0 + rise, inland))


# River

func _lay_river() -> void:
	_river = WorldPolylineGrid.new(RIVER_REACH)
	for spot in WorldPolylineGrid.smooth(RIVER_COURSE, RIVER_STEP):
		if inland_at(spot.x, spot.y) < 0.0:
			break
		_river_points.append(spot)
	var level := INF
	for i in _river_points.size():
		var spot := _river_points[i]
		level = maxf(minf(level - 0.01, _land(spot.x, spot.y) - 1.5), SEA_LEVEL + 0.12)
		_river_levels.append(level)
	_river.add_line(_river_points)


func _carve_river(x: float, z: float, land: float) -> float:
	var hits := _river.query(x, z)
	if hits.is_empty():
		return land
	var level := lerpf(_river_levels[int(hits[1])], _river_levels[int(hits[1]) + 1], hits[2])
	var gap := hits[3]
	var bank := RIVER_HALF + 3.0
	var blend := minf(24.0 + 2.4 * absf(land - level), RIVER_REACH - bank - 1.0)
	var height := lerpf(level + 0.7, land, smoothstep(bank, bank + blend, gap))
	return lerpf(level - 1.5, height, smoothstep(RIVER_HALF - 4.0, bank, gap))


## The surface of the water at a spot, or -INF where there is none.
func water_level_at(x: float, z: float) -> float:
	var hits := _river.query(x, z)
	if not hits.is_empty() and hits[3] < RIVER_HALF + 1.0:
		return lerpf(_river_levels[int(hits[1])], _river_levels[int(hits[1]) + 1], hits[2])
	return SEA_LEVEL if z > 700.0 and inland_at(x, z) < 0.0 else -INF


## The river from the mountains to the bay, as points in world space at the water's surface.
func river_line() -> PackedVector3Array:
	var line := PackedVector3Array()
	for i in _river_points.size():
		line.append(Vector3(_river_points[i].x, _river_levels[i], _river_points[i].y))
	return line


# Places

## Level a round pad for a place and grade the land around it. Do this before the roads are
## built, since they are laid from pad to pad. An id already in use is replaced.
func register_poi_stamp(id: StringName, center: Vector2, radius: float, blend_width: float, target_height: float, label := "") -> void:
	var stamp := {
		"id": id, "name": label if label else String(id).capitalize().to_upper(), "center": center,
		"radius": radius, "blend_width": maxf(blend_width, 1.0), "target_height": target_height,
	}
	var found := _stamps.find_custom(func(other: Dictionary) -> bool: return other["id"] == id)
	if found < 0:
		_stamps.append(stamp)
	else:
		_stamps[found] = stamp
	_stamp_at.clear()
	_stamp_radius.clear()
	_stamp_blend.clear()
	_stamp_height.clear()
	for each in _stamps:
		_stamp_at.append(each["center"])
		_stamp_radius.append(each["radius"])
		_stamp_blend.append(each["blend_width"])
		_stamp_height.append(each["target_height"])


func get_poi_stamps() -> Array[Dictionary]:
	return _stamps.duplicate(true)


func poi_stamp(id: StringName) -> Dictionary:
	for stamp in _stamps:
		if stamp["id"] == id:
			return stamp.duplicate()
	return {}


## 0 on a place's pad, rising to 1 where its graded skirt meets open country.
func poi_clearance_factor(x: float, z: float) -> float:
	var clear := 1.0
	for i in _stamp_at.size():
		var gap := Vector2(x, z).distance_to(_stamp_at[i])
		clear = minf(clear, smoothstep(_stamp_radius[i], _stamp_radius[i] + _stamp_blend[i], gap))
	return clear


## The height of the pad a spot is on, or NAN off every pad.
func pad_height_at(x: float, z: float) -> float:
	for i in _stamp_at.size():
		if Vector2(x, z).distance_to(_stamp_at[i]) < _stamp_radius[i] + _stamp_blend[i] * 0.12:
			return _stamp_height[i]
	return NAN


## How settled a spot is: 1 in the middle of a place, 0 from about 750 m away.
func civilization_at(x: float, z: float) -> float:
	var near := INF
	for i in _stamp_at.size():
		near = minf(near, Vector2(x, z).distance_squared_to(_stamp_at[i]))
	return clampf(1.0 - sqrt(near) / 750.0, 0.0, 1.0)


# Roads

## Cut a finished road network into the ground. See WorldRoadSplines.build().
func set_roads(roads: WorldRoadSplines) -> void:
	_roads = roads


func get_roads() -> WorldRoadSplines:
	return _roads


## The whole world, set up the same way everywhere.
static func create_default() -> WorldField:
	var field := WorldField.new()
	var roads := WorldRoadSplines.new()
	roads.build(field)
	field.set_roads(roads)
	return field


static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CHUNK), floori(z / CHUNK))
