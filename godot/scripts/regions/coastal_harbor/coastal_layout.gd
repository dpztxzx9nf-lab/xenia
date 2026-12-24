extends RefCounted
## Where everything in the Coastal Harbor lies: the roads, the shoreline and the ground.
## It draws nothing, so the game, a headless server and the tests all read the same numbers.
##
## Region space is in metres. North is -Z, the ocean is to the west (-X) and the hills are to
## the east. The highway enters at the north edge and leaves at the south edge, both at y = 0.

const SEA := -18.0
const WADE := SEA - 1.25  # Nobody sinks deeper than this, so anyone who falls in can walk ashore.
const PORT := -13.2  # Top of the pier and of the road beside it.
const BLUFF := 9.0  # The lighthouse yard.
const LOOKOUT := 4.0  # The scenic overlook.

const HALF := 500.0
const WEST := -208.0
const EAST := 300.0
const GRID := 4.0

const HIGHWAY := 5.3  # Half the paved width, the same as the highway it joins.
const LANE := 3.4
const VERGE := 1.7
const DECK := 0.03  # Paving above the road's own line, the same as the highway it joins.
const LIGHTHOUSE := Vector2(-98, 292)

## The concrete pier, and the paved lots that are level with a road: area and height.
const PIER := Rect2(-74, -75, 136, 180)
const GATE_LOT := Rect2(61.5, 0, 42.5, 26)
const OVERLOOK_LOT := Rect2(-9, -352, 33, 50)  # Runs in under the highway's edge.
const YARD_LOT := Rect2(-78, 276, 24, 26)
const COTTAGE_YARD := Rect2(-92, 265, 12, 12)  # Level turf, so the porch meets the ground.

const HIGHWAY_LINE: Array[Vector2] = [
	Vector2(60, -500), Vector2(60, -470), Vector2(56, -425), Vector2(36, -375), Vector2(20, -325), Vector2(28, -272),
	Vector2(56, -225), Vector2(73, -175), Vector2(80, -125), Vector2(98, -70), Vector2(108, -20), Vector2(108, 40),
	Vector2(107, 90), Vector2(115, 140), Vector2(118, 190), Vector2(103, 240), Vector2(76, 290), Vector2(59, 340),
	Vector2(53, 390), Vector2(57, 435), Vector2(60, 470), Vector2(60, 500),
]
## Height of the highway at each place along Z. The corners are rounded off below.
const HIGHWAY_RISE: Array[Vector2] = [
	Vector2(-500, 0), Vector2(-428, 0), Vector2(-374, LOOKOUT), Vector2(-296, LOOKOUT), Vector2(-46, PORT), Vector2(76, PORT),
	Vector2(273, 1.8), Vector2(326, 1.8), Vector2(420, 0), Vector2(500, 0),
]
const SPUR_LINE: Array[Vector2] = [Vector2(73.3, 296), Vector2(44, 300), Vector2(8, 291), Vector2(-28, 285), Vector2(-56, 289)]
const SPUR_RISE: Array[Vector2] = [Vector2(-60, BLUFF), Vector2(-44, BLUFF), Vector2(48, 1.8), Vector2(80, 1.8)]

## Where the land ends, as X for each Z.
const COAST: Array[Vector2] = [
	Vector2(-520, 34), Vector2(-465, 32), Vector2(-425, 31), Vector2(-375, 12), Vector2(-325, -22), Vector2(-272, 6),
	Vector2(-225, 34), Vector2(-175, 53), Vector2(-125, 58), Vector2(-90, 57), Vector2(0, 56), Vector2(108, 57),
	Vector2(130, 68), Vector2(160, 76), Vector2(190, 72), Vector2(215, 46), Vector2(234, -8), Vector2(250, -86),
	Vector2(272, -134), Vector2(300, -140), Vector2(322, -122), Vector2(340, -52), Vector2(355, 4), Vector2(378, 24),
	Vector2(410, 29), Vector2(465, 32), Vector2(520, 34),
]
## Rocks standing in the water: x, z, how wide and how tall above the sea.
const STACKS: Array[Vector4] = [
	Vector4(-96, -372, 15, 31), Vector4(-122, -348, 8, 17), Vector4(-74, -402, 6, 10), Vector4(-60, -232, 9, 15),
	Vector4(-172, 262, 9, 14), Vector4(-181, 318, 13, 22), Vector4(-158, 338, 6, 9), Vector4(-44, 408, 11, 19), Vector4(-68, 432, 6, 9),
]
## Where the highway's rail is left open for a track down to the beach, from north to south.
const BEACH_GAP := Vector2(126, 137)
## The dirt track from that gap down to the sand, as x, height and z.
const TRACK: Array[Vector3] = [Vector3(105.5, -9.1, 130.5), Vector3(103.2, -9.3, 133.0), Vector3(98.0, -10.7, 140.5), Vector3(93.0, -12.8, 152.0), Vector3(89.5, -15.2, 165.0), Vector3(87.5, -16.7, 174.0)]
## The freighter: the middle of its deck, and which way the bow points.
const SHIP_AT := Vector3(24, SEA + 6.4, 184)
const SHIP_YAW := 9.0
const SHIP_HEEL := 8.0
const SHIP_PITCH := 3.2


## A road as a line of points two metres apart.
class Route:
	const STEP := 2.0
	var label := ""
	var half := 0.0
	var verge := 0.0
	var points := PackedVector3Array()
	var ways := PackedVector2Array()  # Heading at each point, as (x, z).
	var length := 0.0

	func _init(named: String, corners: Array[Vector2], rise: Array[Vector2], along_z: bool, width: float, side: float) -> void:
		label = named
		half = width
		verge = side
		var curve := Curve2D.new()
		curve.bake_interval = 0.5
		for i in corners.size():
			var before := corners[maxi(i - 1, 0)]
			var after := corners[mini(i + 1, corners.size() - 1)]
			var way := (after - before).normalized()
			curve.add_point(corners[i], -way * corners[i].distance_to(before) / 3.0, way * corners[i].distance_to(after) / 3.0)
		length = curve.get_baked_length()
		var count := roundi(length / STEP) + 1
		var raw := PackedFloat32Array()
		for i in count:
			var spot := curve.sample_baked(length * i / (count - 1), true)
			points.append(Vector3(spot.x, 0, spot.y))
			raw.append(_between(rise, spot.y if along_z else spot.x))
		for turn in 2:
			raw = _ease(raw, 11)
		for i in count:
			points[i].y = raw[i]
			var step := points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]
			ways.append(Vector2(step.x, step.z).normalized())
		# The ends point exactly along the grid, so the next region's road meets them square.
		if along_z:
			ways[0] = Vector2(0, 1)
			ways[-1] = Vector2(0, 1)

	static func _between(line: Array[Vector2], at: float) -> float:
		for i in line.size() - 1:
			if at <= line[i + 1].x:
				return lerpf(line[i].y, line[i + 1].y, clampf(inverse_lerp(line[i].x, line[i + 1].x, at), 0.0, 1.0))
		return line[-1].y

	static func _ease(from: PackedFloat32Array, reach: int) -> PackedFloat32Array:
		var to := PackedFloat32Array()
		for i in from.size():
			var near := mini(reach, mini(i, from.size() - 1 - i))
			var sum := 0.0
			for k in range(-near, near + 1):
				sum += from[i + k]
			to.append(sum / (near * 2 + 1))
		return to

	func spacing() -> float:
		return length / (points.size() - 1)

	## Middle of the paving this far along. -Z is the way ahead and +X the right-hand side.
	func at(s: float) -> Transform3D:
		var where := clampf(s / spacing(), 0.0, points.size() - 1.001)
		var i := int(where)
		var way := ways[i].lerp(ways[i + 1], where - i).normalized()
		var spot := points[i].lerp(points[i + 1], where - i)
		var climb := (points[i + 1].y - points[i].y) / spacing()
		var ahead := Vector3(way.x, climb, way.y).normalized()
		var right := ahead.cross(Vector3.UP).normalized()
		return Transform3D(Basis(right, right.cross(ahead), -ahead), spot + Vector3(0, DECK, 0))

	## [how far along, metres right of the middle, height of the road there], starting the
	## search from a point that is known to be near.
	func locate(spot: Vector2, hint: int) -> Vector3:
		var best := INF
		var found := Vector3.ZERO
		for i in range(maxi(hint - 4, 0), mini(hint + 4, points.size() - 1)):
			var a := Vector2(points[i].x, points[i].z)
			var b := Vector2(points[i + 1].x, points[i + 1].z)
			var t := clampf((spot - a).dot(b - a) / a.distance_squared_to(b), 0.0, 1.0)
			var off := spot - a.lerp(b, t)
			var gap := off.length_squared()
			if gap < best:
				best = gap
				var side := 1.0 if (b - a).cross(off) > 0.0 else -1.0
				found = Vector3((i + t) * spacing(), side * sqrt(gap), lerpf(points[i].y, points[i + 1].y, t))
		return found

	## The point on the road closest to a spot anywhere in the region.
	func nearest(spot: Vector2) -> int:
		var best := INF
		var found := 0
		for i in range(0, points.size(), 4):
			var gap := spot.distance_squared_to(Vector2(points[i].x, points[i].z))
			if gap < best:
				best = gap
				found = i
		return found


var highway: Route
var spur: Route
var routes: Array[Route] = []
var shore := PackedVector2Array()  # The coastline, a point about every two metres.
var columns := int((EAST - WEST) / GRID) + 1
var rows := int(HALF * 2.0 / GRID) + 1
var heights := PackedFloat32Array()
## For each ground point, how far inland it is. Negative is out at sea.
var inland := PackedFloat32Array()
var road_gap := PackedFloat32Array()

var _on_highway := PackedInt32Array()
var _on_spur := PackedInt32Array()
var _rough := FastNoiseLite.new()


func _init() -> void:
	_rough.seed = 23
	_rough.frequency = 0.02
	_rough.fractal_octaves = 3
	highway = Route.new("COAST HIGHWAY", HIGHWAY_LINE, HIGHWAY_RISE, true, HIGHWAY, VERGE)
	spur = Route.new("LIGHTHOUSE ROAD", SPUR_LINE, SPUR_RISE, false, LANE, 1.2)
	routes = [highway, spur]
	var line := Curve2D.new()
	for i in COAST.size():
		var spot := Vector2(COAST[i].y, COAST[i].x)
		var before := COAST[maxi(i - 1, 0)]
		var after := COAST[mini(i + 1, COAST.size() - 1)]
		var way := Vector2(after.y - before.y, after.x - before.x) / 6.0
		line.add_point(spot, -way, way)
	for i in int(line.get_baked_length() / 2.0) + 1:
		shore.append(line.sample_baked(i * 2.0, true))
	_raise_ground()


# Ground

## Which of these points is closest to each place on the grid. Two sweeps pass the answer
## from neighbour to neighbour, which is far quicker than trying every point everywhere.
func _spread(points: PackedVector2Array) -> PackedInt32Array:
	var near := PackedInt32Array()
	near.resize(columns * rows)
	near.fill(-1)
	var gaps := PackedFloat32Array()
	gaps.resize(columns * rows)
	gaps.fill(INF)
	for i in points.size():
		var column := clampi(roundi((points[i].x - WEST) / GRID), 0, columns - 1)
		var row := clampi(roundi((points[i].y + HALF) / GRID), 0, rows - 1)
		var cell := row * columns + column
		var gap := points[i].distance_squared_to(_spot(column, row))
		if gap < gaps[cell]:
			gaps[cell] = gap
			near[cell] = i
	for sweep: int in [1, -1, 1, -1]:
		for row_step in rows:
			var row := row_step if sweep > 0 else rows - 1 - row_step
			for column_step in columns:
				var column := column_step if sweep > 0 else columns - 1 - column_step
				var cell := row * columns + column
				var here := _spot(column, row)
				for step: Vector2i in [Vector2i(-sweep, 0), Vector2i(0, -sweep), Vector2i(-sweep, -sweep), Vector2i(sweep, -sweep)]:
					var c := column + step.x
					var r := row + step.y
					if c < 0 or r < 0 or c >= columns or r >= rows:
						continue
					var from := near[r * columns + c]
					if from < 0 or from == near[cell]:
						continue
					var gap := points[from].distance_squared_to(here)
					if gap < gaps[cell]:
						gaps[cell] = gap
						near[cell] = from
	return near


func _spot(column: int, row: int) -> Vector2:
	return Vector2(WEST + column * GRID, row * GRID - HALF)


static func _flat(points: PackedVector3Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p in points:
		line.append(Vector2(p.x, p.z))
	return line


func _raise_ground() -> void:
	_on_highway = _spread(_flat(highway.points))
	_on_spur = _spread(_flat(spur.points))
	var by_shore := _spread(shore)
	heights.resize(columns * rows)
	inland.resize(columns * rows)
	road_gap.resize(columns * rows)
	for row in rows:
		var edge := Route._between(COAST, row * GRID - HALF)
		for column in columns:
			var i := row * columns + column
			var spot := _spot(column, row)
			var near := by_shore[i]
			var gap := spot.distance_to(shore[near])
			# Which side of the water it is on, from the shoreline's own direction.
			var a := shore[maxi(near - 1, 0)]
			var b := shore[mini(near + 1, shore.size() - 1)]
			var landward := (b - a).cross(spot - shore[near]) < 0.0 if gap < 60.0 else spot.x > edge
			var in_by := gap if landward else -gap
			var road := highway.locate(spot, _on_highway[i])
			var lane := spur.locate(spot, _on_spur[i])
			inland[i] = in_by
			road_gap[i] = minf(absf(road.y) - highway.half, absf(lane.y) - spur.half)
			heights[i] = _shape(spot, in_by, road, lane)


func _shape(spot: Vector2, in_by: float, road: Vector3, lane: Vector3) -> float:
	var z := spot.y
	var bumps := _rough.get_noise_2dv(spot)
	var broad := _rough.get_noise_2d(spot.x * 0.35 + 400.0, z * 0.35)
	var cove := smoothstep(110.0, 134.0, z) * (1.0 - smoothstep(212.0, 236.0, z))
	var port := smoothstep(-110.0, -72.0, z) * (1.0 - smoothstep(100.0, 128.0, z))
	var head := smoothstep(230.0, 252.0, z) * (1.0 - smoothstep(330.0, 350.0, z))
	var gap := absf(road.y)
	var top := road.z
	if road.y > 0.0:
		# Between the road and the sea.
		top += bumps * 1.3 * smoothstep(12.0, 24.0, gap) * (1.0 - port)
		top = lerpf(top, BLUFF - 1.4 + bumps * 2.6, head * smoothstep(16.0, 70.0, gap))
	else:
		var open_end := smoothstep(500.0, 440.0, absf(z))
		# A wall of rock cut back for the road, then wooded hills.
		var cut := smoothstep(9.0, 15.5, gap + bumps * 1.6) * (12.0 + 7.0 * broad) * open_end
		var bank := smoothstep(16.0, 70.0, gap) * (9.0 + 5.0 * broad)
		top += lerpf(cut, bank, port)
		top += smoothstep(24.0, 150.0, gap) * (20.0 + 16.0 * broad) + bumps * 2.4 * smoothstep(14.0, 30.0, gap)
	# The last ridge is too steep to climb and closes off the inland side.
	top += smoothstep(226.0, 236.0, spot.x + broad * 14.0) * 17.0
	var y := top
	if in_by < 70.0:
		var jagged := in_by + (bumps * 5.0 + _rough.get_noise_2d(spot.x * 3.0, z * 3.0 + 90.0) * 2.4) * (1.0 - cove) * (1.0 - port)
		var bed := SEA + 0.75 + minf(jagged + 2.0, 0.0) * 0.105 + bumps * 0.35
		if jagged < -18.0:
			bed = SEA - 0.95 + (jagged + 18.0) * 0.2 + bumps * 0.4
		var face := lerpf(bed, top, clampf(pow(clampf(jagged / 7.5, 0.0, 1.0), 0.8), 0.0, 1.0))
		var beach := SEA + 0.35 + in_by * (0.075 if in_by > 0.0 else 0.06) + bumps * 0.3
		if in_by < -26.0:
			beach = SEA - 1.2 + (in_by + 26.0) * 0.2
		beach = lerpf(beach, top, smoothstep(20.0, 44.0, in_by))
		y = lerpf(face, beach, cove)
	# Level strips under the roads and lots. The paving lies just above them.
	for lot: Array in [[GATE_LOT, PORT], [OVERLOOK_LOT, LOOKOUT], [YARD_LOT, BLUFF], [COTTAGE_YARD, BLUFF], [Rect2(62, -78, 40, 186), PORT]]:
		y = lerpf(y, lot[1] - 0.05, 1.0 - smoothstep(1.0, 9.0, _outside(lot[0], spot)))
	y = lerpf(y, BLUFF - 0.05, 1.0 - smoothstep(25.0, 34.0, spot.distance_to(LIGHTHOUSE)))
	var track := track_at(spot)
	y = lerpf(y, track.y, 1.0 - smoothstep(3.4, 9.0, track.x))
	y = lerpf(y, lane.z - 0.28, 1.0 - smoothstep(spur.half + 4.4, spur.half + 12.0, absf(lane.y)))
	y = lerpf(y, road.z - 0.28, 1.0 - smoothstep(highway.half + 4.4, highway.half + 9.4, gap))
	for lot: Array in [[GATE_LOT, PORT], [OVERLOOK_LOT, LOOKOUT]]:
		if _outside(lot[0], spot) < 3.0 and gap > highway.half:
			y = minf(y, lot[1] - 0.05)
	if _outside(PIER, spot) < -1.5:
		y = minf(y, PORT - 1.6)
	return y


## [distance from the middle of the beach track, height of the track there].
static func track_at(spot: Vector2) -> Vector2:
	var best := Vector2(INF, 0.0)
	for i in TRACK.size() - 1:
		var a := Vector2(TRACK[i].x, TRACK[i].z)
		var b := Vector2(TRACK[i + 1].x, TRACK[i + 1].z)
		var t := clampf((spot - a).dot(b - a) / a.distance_squared_to(b), 0.0, 1.0)
		var gap := spot.distance_to(a.lerp(b, t))
		if gap < best.x:
			best = Vector2(gap, lerpf(TRACK[i].y, TRACK[i + 1].y, t))
	return best


static func _outside(area: Rect2, spot: Vector2) -> float:
	var off := (spot - area.get_center()).abs() - area.size * 0.5
	return Vector2(maxf(off.x, 0.0), maxf(off.y, 0.0)).length() + minf(maxf(off.x, off.y), 0.0)


func point(column: int, row: int) -> Vector3:
	var spot := _spot(column, row)
	return Vector3(spot.x, heights[row * columns + column], spot.y)


## The same place as something standing there feels it, which is never deeper than WADE.
func footing(column: int, row: int) -> Vector3:
	var spot := point(column, row)
	return Vector3(spot.x, maxf(spot.y, WADE), spot.z)


func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x - WEST) / GRID), 0, columns - 2), clampi(int((z + HALF) / GRID), 0, rows - 2))


## The bare ground's triangle under a spot.
func soil_plane(x: float, z: float) -> Plane:
	var cell := _cell(x, z)
	var near := (x - WEST) / GRID - cell.x + (z + HALF) / GRID - cell.y < 1.0
	var a := footing(cell.x + 1, cell.y)
	var b := footing(cell.x, cell.y + 1)
	var c := footing(cell.x, cell.y) if near else footing(cell.x + 1, cell.y + 1)
	var under := Plane(a, b, c)
	return under if under.normal.y > 0.0 else -under


static func on_plane(under: Plane, x: float, z: float) -> float:
	return (under.d - under.normal.x * x - under.normal.z * z) / under.normal.y


func soil_at(x: float, z: float) -> float:
	return on_plane(soil_plane(x, z), x, z)


## How far inland a spot is. Negative is out at sea.
func shore_at(x: float, z: float) -> float:
	var cell := _cell(x, z)
	var part := Vector2((x - WEST) / GRID - cell.x, (z + HALF) / GRID - cell.y).clamp(Vector2.ZERO, Vector2.ONE)
	var i := cell.y * columns + cell.x
	return lerpf(lerpf(inland[i], inland[i + 1], part.x), lerpf(inland[i + columns], inland[i + columns + 1], part.x), part.y)


## Metres from the edge of the nearest road, negative on it. Rough beyond about 40 m.
func road_gap_at(x: float, z: float) -> float:
	var spot := Vector2(x, z)
	var cell := _cell(x, z)
	var i := cell.y * columns + cell.x
	return minf(absf(highway.locate(spot, _on_highway[i]).y) - highway.half, absf(spur.locate(spot, _on_spur[i]).y) - spur.half)


func lot_at(spot: Vector2) -> float:
	if PIER.has_point(spot):
		return PORT
	if GATE_LOT.has_point(spot):
		return PORT + DECK - 0.01
	if OVERLOOK_LOT.has_point(spot):
		return LOOKOUT + DECK - 0.01
	if YARD_LOT.has_point(spot):
		return BLUFF + DECK - 0.01
	return NAN


func on_deck(spot: Vector2) -> bool:
	return road_gap_at(spot.x, spot.y) < 0.0 or not is_nan(lot_at(spot))


## The surface under a spot as a plane: a road, a lot or the ground.
func ground_plane(x: float, z: float) -> Plane:
	var spot := Vector2(x, z)
	var cell := _cell(x, z)
	var i := cell.y * columns + cell.x
	for route in routes:
		var on := route.locate(spot, (_on_highway if route == highway else _on_spur)[i])
		if absf(on.y) < route.half:
			var up := route.at(on.x).basis.y
			return Plane(up, Vector3(x, on.z + DECK, z))
	var lot := lot_at(spot)
	if not is_nan(lot):
		return Plane(Vector3.UP, lot)
	return soil_plane(x, z)


func height_at(x: float, z: float) -> float:
	return on_plane(ground_plane(x, z), x, z)


## The line in the water that nobody can cross: a little way out from the shore, then round the
## pier and the freighter. North to south.
func sea_wall() -> PackedVector2Array:
	const OUT := 15.0
	var line := PackedVector2Array()
	var round_works := false
	for i in range(0, shore.size(), 5):
		var way := (shore[mini(i + 1, shore.size() - 1)] - shore[maxi(i - 1, 0)]).normalized()
		var spot := shore[i] + Vector2(-way.y, way.x) * OUT
		if absf(spot.y) > HALF + 8.0:
			continue
		if shore[i].y > -100.0 and shore[i].y < 246.0:
			if not round_works:
				line.append_array([Vector2(-88, -90), Vector2(-88, 120), Vector2(-46, 130), Vector2(-46, 218)])
			round_works = true
			continue
		line.append(spot)
	return line


static func ship_place() -> Transform3D:
	var turn := Basis(Vector3.UP, deg_to_rad(SHIP_YAW)) * Basis(Vector3.BACK, deg_to_rad(SHIP_PITCH)) * Basis(Vector3.RIGHT, deg_to_rad(-SHIP_HEEL))
	return Transform3D(turn, SHIP_AT)
