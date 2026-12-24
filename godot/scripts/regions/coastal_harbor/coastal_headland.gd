extends RefCounted
## Kelp Head: the lighthouse and keeper's cottage on the bluff, and below them the freighter
## Brine Queen, aground in the cove with a salvage ramp up to her deck.

const Kit := preload("res://scripts/regions/coastal_harbor/coastal_kit.gd")
const Props := preload("res://scripts/regions/coastal_harbor/coastal_props.gd")
const Layout := preload("res://scripts/regions/coastal_harbor/coastal_layout.gd")

const WHITE := Color("d9d7cc")
const RED := Color("a2352b")
const ROOF := Color("96392e")
const HULL := Color("2f4250")
const BOTTOM := Color("83392c")
const HOUSE := Color("cfcbbb")
const DECKING := Color("6e4438")
const BEAM := 8.5  # Half the ship's width.
const DEEP := 9.5
## The hull from stern to bow: [x, half width at the deck, half width at the bilge, keel height].
const FRAMES: Array = [
	[-52.0, 5.6, 0.7, -4.6], [-49.0, 7.0, 2.4, -6.6], [-44.0, 8.1, 5.2, -9.0], [-36.0, 8.5, 7.4, -9.5], [-20.0, 8.5, 8.0, -9.5], [0.0, 8.5, 8.0, -9.5],
	[20.0, 8.5, 8.0, -9.5], [32.0, 8.3, 6.9, -9.5], [40.0, 7.0, 4.4, -9.5], [46.0, 4.8, 2.0, -9.3], [50.0, 2.6, 0.7, -8.6], [53.0, 0.5, 0.15, -6.4],
]
## Where the ramp meets the port rail, along the ship.
const GANGWAY := 34.0
## Flights up the outside of the house: where each starts and ends along the ship, which side
## it is on, and how long its landing is. No flight passes over another one's headroom.
const FLIGHTS: Array = [[-33.5, -37.1, -1.0, 1.5], [-38.9, -42.5, -1.0, 4.8], [-46.4, -42.8, 1.0, 2.0], [-40.4, -36.8, 1.0, 1.0]]
const STAIR_OUT := 1.05  # From the wall to the middle of the stairs.

var kit: Kit
var props: Props
var land: Layout
var ramp_foot := Vector3.ZERO
var ramp_head := Vector3.ZERO


func _init(with: Props, layout: Layout) -> void:
	props = with
	kit = with.kit
	land = layout


func build() -> void:
	var bluff := Vector3(Layout.LIGHTHOUSE.x, Layout.BLUFF - 0.05, Layout.LIGHTHOUSE.y)
	kit.ground = bluff.y
	kit.within(bluff, 0.0, _lighthouse)
	kit.within(Vector3(-87, bluff.y, 275), 0.0, _cottage)
	kit.within(Vector3(-115, bluff.y, 286), 78.0, _fog_shed)
	_grounds(bluff.y)
	kit.ground = NAN
	kit.inside(Layout.ship_place(), _freighter)
	_ramp()
	_wreckage()


# The light station

func _lighthouse() -> void:
	kit.footing = "paving"
	kit.wear = 0.34
	kit.lathe("concrete", Vector3.ZERO, [Vector2(5.0, -0.4), Vector2(5.0, 0.3), Vector2(4.85, 0.36), Vector2(0, 0.36)], Props.CONCRETE, 8)
	kit.column(Vector3(0, -0.4, 0), 4.75, 0.76)
	var steps: Array[Vector2] = [Vector2(3.75, 0.36), Vector2(3.75, 1.3), Vector2(3.5, 1.45), Vector2(3.24, 6.2), Vector2(3.0, 10.6), Vector2(2.76, 15.0), Vector2(2.52, 19.4), Vector2(2.42, 21.2), Vector2(2.55, 21.5), Vector2(3.3, 22.1), Vector2(3.45, 22.2), Vector2(3.45, 22.45), Vector2(0, 22.45)]
	kit.lathe("plaster", Vector3.ZERO, steps, WHITE, 24, [Props.CONCRETE, WHITE, WHITE, RED, WHITE, RED, WHITE, WHITE, WHITE, RED, RED, Color("6b6f70")])
	for part: Array in [[3.6, 0.0, 6.0], [3.1, 6.0, 7.0], [2.6, 13.0, 9.2]]:
		kit.column(Vector3(0, part[1], 0), part[0], part[2])
	# Door, with a hood and two steps, looking over the yard.
	kit.within(Vector3(3.62, 0.36, 0), 90.0, func() -> void:
		kit.box("concrete", Vector3(0, 1.25, -0.2), Vector3(1.7, 2.7, 0.7), WHITE)
		kit.box("boards", Vector3(0, 1.1, 0.16), Vector3(1.05, 2.15, 0.06), RED.darkened(0.15))
		kit.rod("steel", Vector3(0.38, 1.05, 0.18), Vector3(0.38, 1.05, 0.26), 0.05, 0.05, Props.SAFETY, 8)
		kit.bevel("concrete", Vector3(0, 2.68, 0.1), Vector3(2.0, 0.2, 1.0), WHITE, 0.05)
		kit.bevel("concrete", Vector3(0, -0.1, 1.5), Vector3(2.2, 0.2, 0.9), Props.CONCRETE, 0.04, true)
		kit.solid(Vector3(0, 1.3, -0.1), Vector3(1.7, 2.6, 0.6)))
	for i in 4:
		var turn := [90.0, 200.0, 320.0, 60.0][i] as float
		var y := 6.0 + i * 4.1
		var far := 3.26 - (y - 6.0) * 0.0545
		kit.within(Vector3(0, y, 0), turn, func() -> void:
			kit.box("plaster", Vector3(0, 0, far - 0.03), Vector3(1.0, 1.5, 0.24), WHITE)
			kit.box("glass", Vector3(0, 0, far + 0.08), Vector3(0.66, 1.12, 0.05), Color("2a3a42"))
			kit.box("boards", Vector3(0, 0, far + 0.1), Vector3(0.05, 1.12, 0.05), WHITE)
			kit.box("boards", Vector3(0, 0, far + 0.1), Vector3(0.66, 0.05, 0.05), WHITE))
	# Brackets, gallery rail and the lantern.
	for i in 12:
		kit.within(Vector3.ZERO, i * 30.0, func() -> void:
			kit.beam("steel", Vector3(0, 20.9, 2.45), Vector3(0, 22.1, 3.25), 0.14, 0.2, WHITE))
	for ring: float in [3.3, 2.0]:
		var rail := PackedVector3Array()
		for i in 17:
			rail.append(Vector3(sin(TAU * i / 16.0) * ring, 22.45, cos(TAU * i / 16.0) * ring))
		if ring > 3.0:
			props.railing(rail, Props.DARK, 1.1, false)
	kit.lathe("steel", Vector3(0, 22.45, 0), [Vector2(1.95, 0), Vector2(1.95, 0.9), Vector2(1.8, 1.0)], WHITE, 12)
	kit.lathe("glass", Vector3(0, 22.45, 0), [Vector2(1.72, 1.0), Vector2(1.72, 3.3)], Color("5d7177"), 12)
	for i in 12:
		var turn := TAU * i / 12.0
		var out := Vector3(sin(turn), 0, cos(turn)) * 1.76
		kit.rod("steel", out + Vector3(0, 23.4, 0), out + Vector3(0, 25.8, 0), 0.045, 0.045, WHITE, 5, false)
	kit.lathe("steel", Vector3(0, 24.55, 0), [Vector2(1.79, 0), Vector2(1.79, 0.07)], WHITE, 12)
	kit.lathe("glow", Vector3(0, 23.6, 0), [Vector2(0, 0), Vector2(0.5, 0.1), Vector2(0.72, 0.8), Vector2(0.5, 1.5), Vector2(0, 1.6)], Color("fff1c4"), 12)
	kit.lathe("steel", Vector3(0, 25.7, 0), [Vector2(1.75, 0), Vector2(2.2, 0.02), Vector2(2.2, 0.16), Vector2(1.7, 0.75), Vector2(0.95, 1.35), Vector2(0.3, 1.7), Vector2(0.24, 1.95), Vector2(0.36, 2.15), Vector2(0.24, 2.38), Vector2(0.05, 2.5), Vector2(0.03, 3.9), Vector2(0, 3.9)], RED, 16)


## One room and a loft under a red roof. The front door looks along +X, over the yard.
func _cottage() -> void:
	kit.footing = "step_wood"
	kit.wear = 0.3
	var x := 3.7
	var z := 5.4
	var tall := 2.75
	var trim := Color("5d7a80")
	kit.bevel("concrete", Vector3(0, 0.02, 0), Vector3(x * 2.0 + 0.5, 0.62, z * 2.0 + 0.5), Props.CONCRETE.darkened(0.1), 0.05, true)
	kit.box("boards", Vector3(0, 0.345, 0), Vector3(x * 2.0, 0.04, z * 2.0), Props.TIMBER)
	var y := 0.33
	props.wall(Vector3(x, y, z), Vector3(x, y, -z), tall, 0.22, "plaster", WHITE, [[2.2, 1.3, 0.85, 2.1]], trim, true)
	# The doorway is cut out of the same wall, so the two halves meet at it.
	props.wall(Vector3(-x, y, -z), Vector3(-x, y, z), tall, 0.22, "plaster", WHITE, [[2.6, 1.3, 0.85, 2.1], [8.2, 1.3, 0.85, 2.1]], trim, true)
	props.wall(Vector3(-x, y, z), Vector3(x, y, z), tall, 0.22, "plaster", WHITE, [[3.7, 1.5, 0.85, 2.1]], trim, true)
	props.wall(Vector3(x, y, -z), Vector3(-x, y, -z), tall, 0.22, "plaster", WHITE, [[3.7, 1.0, 0.0, 2.1]], trim)
	var ridge := 3.1
	var eaves := y + tall
	for end: float in [-1.0, 1.0]:
		for face: float in [end, -end]:
			var at := end * z + face * 0.11
			kit.quad("plaster", Vector3(-x * face, eaves, at), Vector3(x * face, eaves, at), Vector3(0, eaves + ridge, at), Vector3(0, eaves + ridge, at), WHITE)
		kit.box("glass", Vector3(0, eaves + 1.1, end * (z + 0.12)), Vector3(0.8, 0.9, 0.05), Color("2e3f47"))
		kit.box("boards", Vector3(0, eaves + 0.62, end * (z + 0.13)), Vector3(1.05, 0.09, 0.14), trim)
	var slope := atan2(ridge, x)
	var long := x / cos(slope) + 0.55
	for side: float in [-1.0, 1.0]:
		var out := long * 0.5 - 0.02
		var mid := Vector3(side * cos(slope) * out, eaves + ridge - sin(slope) * out + 0.06, 0)
		var lean := -side * rad_to_deg(slope)
		kit.turned("sheet", mid, Vector3(long, 0.14, z * 2.0 + 0.9), Vector3(0, 0, lean), ROOF, true)
		for i in 9:
			# Shingle courses.
			var t := (i + 0.5) / 9.0 - 0.5
			var spot := mid + Vector3(side * cos(slope) * t * long, -sin(slope) * t * long + 0.09, 0)
			kit.turned("sheet", spot, Vector3(long / 9.0 + 0.05, 0.04, z * 2.0 + 0.94), Vector3(0, 0, lean + side * -2.5), ROOF.lightened(0.04 * (i % 2)))
		for end: float in [-1.0, 1.0]:
			kit.turned("boards", mid + Vector3(0, -0.06, end * (z + 0.46)), Vector3(long, 0.22, 0.06), Vector3(0, 0, lean), WHITE)
	kit.box("plaster", Vector3(0, eaves + 0.04, 0), Vector3(x * 2.0 - 0.2, 0.08, z * 2.0 - 0.2), HOUSE, true)
	kit.bevel("concrete", Vector3(-1.4, eaves + 2.7, -2.9), Vector3(0.75, 2.6, 0.75), Color("8a5a4b"), 0.05)
	kit.box("concrete", Vector3(-1.4, eaves + 4.05, -2.9), Vector3(0.95, 0.16, 0.95), Props.CONCRETE)
	# Porch on the north end, over the open door.
	kit.bevel("boards", Vector3(0, 0.16, -z - 1.15), Vector3(3.6, 0.32, 1.9), Props.TIMBER, 0.03, true)
	kit.bevel("concrete", Vector3(0, 0.02, -z - 2.4), Vector3(1.8, 0.2, 0.7), Props.CONCRETE, 0.03, true)
	kit.solid_beam(Vector3(0, -0.12, -z - 3.2), Vector3(0, 0.22, -z - 2.06), 1.8, 0.2)
	for side: float in [-1.6, 1.6]:
		kit.box("boards", Vector3(side, 1.45, -z - 1.95), Vector3(0.13, 2.4, 0.13), WHITE, true)
	kit.turned("sheet", Vector3(0, 2.86, -z - 1.05), Vector3(4.0, 0.12, 2.3), Vector3(-14, 0, 0), ROOF)
	# A table, a stove, a cot and a shelf.
	kit.bevel("boards", Vector3(1.6, y + 0.74, 1.6), Vector3(1.5, 0.08, 0.9), Props.TIMBER, 0.02)
	for leg: Vector2 in [Vector2(0.95, 1.25), Vector2(2.25, 1.25), Vector2(0.95, 1.95), Vector2(2.25, 1.95)]:
		kit.box("boards", Vector3(leg.x, y + 0.36, leg.y), Vector3(0.08, 0.72, 0.08), Props.TIMBER)
	kit.solid(Vector3(1.6, y + 0.4, 1.6), Vector3(1.5, 0.8, 0.9))
	kit.bevel("steel", Vector3(-1.4, y + 0.55, -2.9), Vector3(0.7, 0.9, 0.7), Props.DARK, 0.05, true)
	kit.rod("steel", Vector3(-1.4, y + 1.0, -2.9), Vector3(-1.4, eaves, -2.9), 0.09, 0.09, Props.DARK, 8)
	kit.bevel("boards", Vector3(-2.8, y + 0.3, 3.7), Vector3(1.1, 0.35, 2.2), Props.TIMBER, 0.03, true)
	kit.bevel("flat", Vector3(-2.8, y + 0.54, 3.7), Vector3(1.0, 0.18, 2.1), Color("5a6f78"), 0.06)
	kit.lamp(Vector3(0, y + 2.3, 0), Color("ffd9a0"), 0.7, 8.0)


func _fog_shed() -> void:
	kit.footing = "step_metal"
	kit.wear = 0.4
	kit.bevel("concrete", Vector3(0, 0.1, 0), Vector3(5.6, 0.4, 4.6), Props.CONCRETE, 0.05, true)
	kit.box("plaster", Vector3(0, 1.7, 0), Vector3(5.0, 2.9, 4.0), WHITE, true)
	kit.hull("sheet", Kit.ring(Vector3(0, 3.15, 0), 5.6, 4.6), Kit.ring(Vector3(0, 4.5, 0), 2.6, 0.5), ROOF)
	kit.box("boards", Vector3(1.2, 1.35, 2.02), Vector3(1.0, 2.1, 0.08), RED.darkened(0.15))
	kit.box("glass", Vector3(-1.0, 1.9, 2.02), Vector3(1.1, 0.9, 0.06), Color("2e3f47"))
	for x: float in [-0.9, 0.9]:
		# The horns, pointed out to sea.
		kit.rod("steel", Vector3(x, 2.4, -1.9), Vector3(x, 2.4, -2.7), 0.14, 0.2, RED, 10)
		kit.lathe("steel", Vector3(x, 2.4, -2.7), [Vector2(0.2, 0)], RED, 10)
		kit.rod("steel", Vector3(x, 2.4, -2.7), Vector3(x, 2.4, -3.5), 0.2, 0.62, RED, 12)


func _grounds(y: float) -> void:
	kit.footing = "paving"
	kit.wear = 0.3
	# Slab paths from the yard to the tower and the cottage.
	for i in 11:
		var spot := Vector3(-79.2 - i * 1.26, y + 0.03, 290.5 + sin(i * 0.7) * 0.25)
		kit.within(spot, sin(i * 5.0) * 6.0, kit.bevel.bind("concrete", Vector3.ZERO, Vector3(1.1, 0.12, 1.5), Props.CONCRETE.lightened(0.05), 0.03))
	for i in 15:
		var t := i / 14.0
		var from := Vector3(-79.0, y + 0.03, 287.0).bezier_interpolate(Vector3(-81, y + 0.03, 284), Vector3(-81.0, y + 0.03, 266), Vector3(-86.4, y + 0.03, 266.0), t)
		kit.within(from, 40.0 + i * 11.0, kit.bevel.bind("concrete", Vector3.ZERO, Vector3(0.8, 0.12, 1.0), Props.CONCRETE, 0.03))
	# A white picket fence along the seaward side of the bluff.
	kit.footing = "step_wood"
	var line := PackedVector3Array()
	for i in 19:
		var turn := deg_to_rad(148.0 + i * 11.4)
		var spot := Layout.LIGHTHOUSE + Vector2(sin(turn), -cos(turn)) * Vector2(23.0, 23.0)
		spot.x = Layout.LIGHTHOUSE.x - absf(sin(deg_to_rad(148.0 + i * 11.4 - 58.0))) * 22.0
		spot.y = Layout.LIGHTHOUSE.y - cos(deg_to_rad(i * 10.0)) * 23.5
		line.append(Vector3(spot.x, land.soil_at(spot.x, spot.y), spot.y))
	for i in line.size() - 1:
		var from := line[i]
		var to := line[i + 1]
		var yaw := atan2(to.x - from.x, to.z - from.z)
		kit.box("boards", from + Vector3(0, 0.5, 0), Vector3(0.12, 1.25, 0.12), WHITE)
		for h: float in [0.3, 0.85]:
			kit.beam("boards", from + Vector3(0, h, 0), to + Vector3(0, h, 0), 0.05, 0.09, WHITE)
		var count := int(from.distance_to(to) / 0.24)
		for k in count:
			kit.within(from.lerp(to, (k + 0.5) / count), rad_to_deg(yaw), kit.box.bind("boards", Vector3(0.05, 0.55, 0), Vector3(0.025, 1.0, 0.09), WHITE))
		kit.solid_beam(from + Vector3(0, 0.55, 0), to + Vector3(0, 0.55, 0), 0.1, 1.1)
	kit.footing = "step_metal"
	# Flagpole, propane tank, sign and the keeper's woodpile.
	var pole := Vector3(-88.5, y, 300)
	kit.lathe("concrete", pole, [Vector2(0.6, 0), Vector2(0.6, 0.25), Vector2(0, 0.25)], Props.CONCRETE, 10)
	kit.rod("steel", pole, pole + Vector3(0, 11.0, 0), 0.09, 0.045, WHITE, 8)
	kit.column(pole, 0.1, 11.0)
	var rows: Array[PackedVector3Array] = []
	for j in 2:
		var row := PackedVector3Array()
		for i in 9:
			row.append(pole + Vector3(0.05 + i * 0.27, 9.2 + j * 1.5 - i * 0.03, sin(i * 0.9) * 0.05 * i))
		rows.append(row)
	kit.skin("flat", rows, [Color("23506b"), Color("23506b"), Color("d9d7cc"), Color("d9d7cc"), Color("23506b"), Color("23506b"), Color("23506b"), Color("23506b")])
	rows.reverse()
	kit.skin("flat", rows, [Color("23506b"), Color("23506b"), Color("d9d7cc"), Color("d9d7cc"), Color("23506b"), Color("23506b"), Color("23506b"), Color("23506b")])
	kit.within(Vector3(-93.2, y, 272), 0.0, func() -> void:
		kit.rod("steel", Vector3(0, 0.75, -1.2), Vector3(0, 0.75, 1.2), 0.5, 0.5, WHITE, 14)
		for z: float in [-0.8, 0.8]:
			kit.box("concrete", Vector3(0, 0.15, z), Vector3(0.9, 0.35, 0.3), Props.CONCRETE)
		kit.solid(Vector3(0, 0.65, 0), Vector3(1.0, 1.3, 2.6)))
	kit.footing = "step_wood"
	for i in 15:
		var layer := 0 if i < 6 else (1 if i < 11 else 2)
		var k: int = i - [0, 6, 11][layer]
		kit.rod("boards", Vector3(-81.6 + layer * 0.12 + k * 0.24, y + 0.13 + layer * 0.21, 282.6), Vector3(-81.6 + layer * 0.12 + k * 0.24, y + 0.13 + layer * 0.21, 283.7), 0.12, 0.115, Props.TIMBER.lightened(0.1 * (i % 3)), 7)
	kit.solid(Vector3(-81.0, y + 0.35, 283.15), Vector3(1.5, 0.7, 1.1))
	props.road_sign(Vector3(-52.6, Layout.BLUFF, 281.4), 80.0, "KELP HEAD LIGHT\nEST. 1894", Color("2f5d47"), 0.9, 0.26)
	props.bench(Vector3(-101.0, y, 279.5), 180.0)
	props.bench(Vector3(-106.5, y, 281.5), 195.0)


# The freighter

## A point on the hull's side. `down` runs from 0 at the deck to 1 at the keel's edge.
static func _side(frame: Array, down: float, side: float) -> Vector3:
	var deck: float = frame[1]
	var bilge: float = frame[2]
	var keel: float = frame[3]
	var t := pow(down, 1.8)
	return Vector3(frame[0] + (down * -2.2 if frame[0] > 45.0 else 0.0), keel * down, side * lerpf(deck, bilge, t))


func _freighter() -> void:
	kit.wear = 0.72
	kit.footing = "step_metal"
	var levels := [0.0, 0.14, 0.28, 0.42, 0.52, 0.56, 0.7, 0.85, 0.95, 1.0]
	var tones: Array = [HULL, HULL.lightened(0.03), HULL, HULL.darkened(0.05), Color("b9b5a6"), BOTTOM, BOTTOM, BOTTOM.darkened(0.12), BOTTOM.darkened(0.25)]
	var fine: Array = _fine_frames()
	for side: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = []
		for down: float in levels:
			var row := PackedVector3Array()
			for frame: Array in fine:
				row.append(_side(frame, down, side))
			rows.append(row)
		if side > 0.0:
			rows.reverse()
			var flipped := tones.duplicate()
			flipped.reverse()
			kit.skin("steel", rows, flipped, true)
		else:
			kit.skin("steel", rows, tones, true)
	# Flat transom and bottom.
	for i in fine.size() - 1:
		var a: Array = fine[i]
		var b: Array = fine[i + 1]
		kit.quad("steel", _side(a, 1.0, -1.0), _side(b, 1.0, -1.0), _side(b, 1.0, 1.0), _side(a, 1.0, 1.0), BOTTOM.darkened(0.3))
		kit.quad("steel", _side(a, 0.0, 1.0), _side(b, 0.0, 1.0), _side(b, 0.0, -1.0), _side(a, 0.0, -1.0), DECKING)
	for k in levels.size() - 1:
		kit.quad("steel", _side(fine[0], levels[k + 1], -1.0), _side(fine[0], levels[k + 1], 1.0), _side(fine[0], levels[k], 1.0), _side(fine[0], levels[k], -1.0), tones[k])
	# The stem closes the sharp end the same way.
	for k in levels.size() - 1:
		kit.quad("steel", _side(fine[-1], levels[k + 1], 1.0), _side(fine[-1], levels[k + 1], -1.0), _side(fine[-1], levels[k], -1.0), _side(fine[-1], levels[k], 1.0), tones[k])
	for i in FRAMES.size() - 1:
		var corners := PackedVector3Array()
		for frame: Array in [FRAMES[i], FRAMES[i + 1]]:
			for side: float in [-1.0, 1.0]:
				for down: float in [0.0, 0.56, 1.0]:
					corners.append(_side(frame, down, side))
		kit.convex(corners)
	# A rubbing strake and draught marks, then her name.
	for side: float in [-1.0, 1.0]:
		for i in fine.size() - 1:
			kit.beam("steel", _side(fine[i], 0.06, side), _side(fine[i + 1], 0.06, side), 0.16, 0.22, HULL.darkened(0.2))
	kit.words("BRINE QUEEN", Vector3(36.4, -2.0, -8.02), 1.35, Color("d8d4c6"), 169.5, -4.0, 300.0)
	kit.words("BRINE QUEEN", Vector3(36.4, -2.0, 8.02), 1.35, Color("d8d4c6"), 10.5, -4.0, 300.0)
	kit.words("BRINE QUEEN\nPORT OF KELP BAY", Vector3(-52.05, -1.6, 0), 0.8, Color("d8d4c6"), -90.0, 0.0, 200.0)
	_breach()
	_deck()
	_house()


static func _fine_frames() -> Array:
	var made := []
	for i in FRAMES.size() - 1:
		var steps := ceili((FRAMES[i + 1][0] - FRAMES[i][0]) / 4.0)
		for k in steps:
			var t := float(k) / steps
			var frame := []
			for n in 4:
				frame.append(lerpf(FRAMES[i][n], FRAMES[i + 1][n], t))
			made.append(frame)
	made.append(FRAMES[-1])
	return made


## The plates the rocks tore open under the port bow.
func _breach() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 6
	var spots := PackedVector3Array()
	var inner := PackedVector3Array()
	for i in 16:
		var turn := TAU * i / 16.0
		var wide := luck.randf_range(0.65, 1.1)
		var x := 24.5 + cos(turn) * 4.6 * wide
		var down := 0.55 + sin(turn) * 0.2 * wide
		var side := _side([x, 8.46, 7.7, -9.5], down, -1.0)
		spots.append(side + Vector3(0, 0, -0.05))
		inner.append(side + Vector3(0, 0, 0.5))
	kit.fan("flat", spots, Color("0e1112"))
	for i in spots.size():
		var j := (i + 1) % spots.size()
		var out := (spots[i] - Vector3(24.5, -5.2, -8.2)).normalized()
		var tip := spots[i].lerp(spots[j], 0.5) + out * luck.randf_range(0.2, 0.7) + Vector3(0, 0, -luck.randf_range(0.25, 0.95))
		kit.quad("steel", spots[i], spots[j], tip, tip, Props.RUST)
		kit.quad("steel", spots[j], spots[i], tip, tip, Props.RUST.darkened(0.3))


func _edge(from: float, to: float, side: float, y := 0.0) -> PackedVector3Array:
	var line := PackedVector3Array()
	var marks: Array[float] = [from]
	for frame: Array in FRAMES:
		if frame[0] > from + 0.5 and frame[0] < to - 0.5:
			marks.append(frame[0])
	marks.append(to)
	for x in marks:
		line.append(Vector3(x, y, side * (_half_at(x) - 0.12)))
	return line


static func _half_at(x: float) -> float:
	for i in FRAMES.size() - 1:
		if x <= FRAMES[i + 1][0]:
			return lerpf(FRAMES[i][1], FRAMES[i + 1][1], clampf(inverse_lerp(FRAMES[i][0], FRAMES[i + 1][0], x), 0.0, 1.0))
	return FRAMES[-1][1]


func _deck() -> void:
	var rail := Color("b9b6a9")
	var gear := Color("b9984a")
	props.railing(_edge(-50.0, 38.4, 1.0), rail)
	props.railing(_edge(-50.0, GANGWAY - 1.5, -1.0), rail)
	props.railing(_edge(GANGWAY + 1.5, 38.4, -1.0), rail)
	props.railing([Vector3(-50.6, 0, -6.2), Vector3(-51.8, 0, -5.4), Vector3(-51.8, 0, 5.4), Vector3(-50.6, 0, 6.2)], rail)
	# Raised forecastle with a solid bulwark.
	var bow := PackedVector3Array()
	for side: float in [1.0, -1.0]:
		var edge := _edge(38.5, 53.0, side)
		if side < 0.0:
			edge.reverse()
		bow.append_array(edge)
	var high := 2.5
	for i in bow.size():
		var a := bow[i]
		var b := bow[(i + 1) % bow.size()]
		var up := Vector3(0, high, 0)
		kit.quad("steel", a, b, b + up, a + up, HULL if i != bow.size() - 1 else HOUSE)
		if i == bow.size() - 1:
			continue
		var wall := Vector3(0, 1.0, 0)
		kit.quad("steel", a + up, b + up, b + up + wall, a + up + wall, HULL)
		kit.quad("steel", b + up, a + up, a + up + wall, b + up + wall, HULL.lightened(0.12))
		kit.beam("steel", a + up + wall, b + up + wall, 0.14, 0.1, rail)
		kit.solid_beam(a + up + wall * 0.5, b + up + wall * 0.5, 0.16, 1.0)
	for i in 4:
		var a := bow[i]
		var b := bow[i + 1]
		var c := Vector3(b.x, b.y, -b.z)
		var d := Vector3(a.x, a.y, -a.z)
		if a.x >= b.x:
			break
		var up := Vector3(0, high, 0)
		kit.quad("steel", a + up, b + up, c + up, d + up, DECKING)
		kit.convex([a, b, c, d, a + up, b + up, c + up, d + up])
	kit.within(Vector3(35.2, 0, 4.2), -90.0, props.stairs.bind(high, 3.3, 1.1, gear))
	props.railing([Vector3(38.7, high, 3.4), Vector3(38.7, high, -6.8)], rail)
	kit.box("steel", Vector3(38.42, 1.1, -2.6), Vector3(0.1, 1.9, 0.9), Color("6c4a34"))
	kit.bevel("steel", Vector3(43.0, high + 0.55, 0), Vector3(1.6, 0.9, 3.0), Color("4b5a55"), 0.1, true)
	for side: float in [-1.0, 1.0]:
		kit.rod("steel", Vector3(43.0, high + 0.8, side * 1.6), Vector3(43.0, high + 0.8, side * 2.4), 0.55, 0.55, Props.RUST, 14)
		kit.cable(Vector3(43.4, high + 1.2, side * 2.0), Vector3(48.0, high + 0.1, side * 1.5), 0.1, 0.07, Props.RUST, 3)
		# An anchor still hangs from each bow.
		var hawse := Vector3(46.4, -1.6, side * (_half_at(46.8) - 0.05))
		kit.rod("steel", hawse, hawse + Vector3(0, -2.0, side * 0.35), 0.13, 0.13, Props.DARK, 8)
		kit.turned("steel", hawse + Vector3(0, -2.1, side * 0.4), Vector3(1.9, 0.35, 0.35), Vector3(0, -side * 24.0, 0), Props.DARK)
	kit.rod("steel", Vector3(46.5, high, 0), Vector3(46.5, high + 9.0, 0), 0.24, 0.13, gear, 10)
	kit.column(Vector3(46.5, high, 0), 0.24, 8.0)
	kit.box("steel", Vector3(46.5, high + 6.6, 0), Vector3(0.12, 0.12, 2.2), gear)
	# Four holds. One hatch has slid off its coaming.
	for i in 4:
		var x := 25.0 - i * 16.0
		kit.within(Vector3(x, 0, 0), 0.0, func() -> void:
			for side: float in [-1.0, 1.0]:
				kit.box("steel", Vector3(0, 0.6, side * 4.9), Vector3(11.0, 1.2, 0.18), HOUSE.darkened(0.25))
				kit.box("steel", Vector3(side * 5.4, 0.6, 0), Vector3(0.18, 1.2, 9.8), HOUSE.darkened(0.25))
				for k in 5:
					kit.box("steel", Vector3(-4.4 + k * 2.2, 0.55, side * 5.06), Vector3(0.1, 1.1, 0.2), HOUSE.darkened(0.35))
			if i == 1:
				kit.box("flat", Vector3(0, 0.9, 0), Vector3(10.8, 0.1, 9.7), Color("101416"))
				for k in 4:
					kit.box("steel", Vector3(-4.0 + k * 2.6, 0.96, 0), Vector3(0.14, 0.12, 9.6), Props.RUST)
				kit.turned("steel", Vector3(2.4, 1.5, 1.4), Vector3(5.6, 0.32, 10.0), Vector3(6, 9, 0), Color("5c6a5f"))
				kit.solid(Vector3(0, 0.62, 0), Vector3(11.0, 1.24, 9.9))
			else:
				for k in 2:
					kit.bevel("steel", Vector3(-2.75 + k * 5.5, 1.36, 0), Vector3(5.4, 0.36, 10.3), Color("5c6a5f"), 0.06)
					for n in 4:
						kit.box("steel", Vector3(-2.75 + k * 5.5, 1.58, -3.8 + n * 2.5), Vector3(5.2, 0.08, 0.14), Color("4d5a50"))
				kit.solid(Vector3(0, 0.77, 0), Vector3(11.0, 1.54, 10.3)))
	# King posts and their derricks between the holds.
	for i in 3:
		var x := 17.0 - i * 16.0
		for side: float in [-1.0, 1.0]:
			kit.rod("steel", Vector3(x, 0, side * 5.2), Vector3(x, 13.0, side * 5.2), 0.42, 0.3, gear, 12)
			kit.column(Vector3(x, 0, side * 5.2), 0.42, 12.0)
			for way: float in [-1.0, 1.0]:
				var end := Vector3(x + way * 10.6, 6.2 + (i + int(way)) % 2 * 3.0, side * (3.4 if i != 1 else 1.6))
				kit.rod("steel", Vector3(x + way * 0.5, 2.2, side * 5.2), end, 0.17, 0.11, gear, 8)
				kit.rod("flat", Vector3(x, 12.7, side * 5.2), end, 0.03, 0.03, Props.DARK, 4, false)
		kit.bevel("steel", Vector3(x, 12.4, 0), Vector3(0.6, 0.6, 10.4), gear, 0.06)
		kit.bevel("steel", Vector3(x, 0.6, 0), Vector3(1.6, 1.2, 3.4), Color("4b5a55"), 0.08, true)
		kit.rod("steel", Vector3(x, 1.2, -2.2), Vector3(x, 1.2, 2.2), 0.4, 0.4, Props.RUST, 12)
	# Deck cargo that broke loose and slid to the low side.
	props.container(Vector3(9.0, 1.56, -1.4), 82.0, Props.PAINTS[7], 0.85, true)
	props.container(Vector3(-25.8, 1.56, 1.2), 96.0, Props.PAINTS[2], 0.8, true)
	props.container(Vector3(-22.0, 1.56, 0.6), 91.0, Props.PAINTS[5], 0.9, true)
	for i in 6:
		props.drum(Vector3(29.4 + i % 3 * 0.8, 0, -6.6 + i / 3 * 0.66), Props.PAINTS[i])
	props.cargo(Vector3(-32.5 + 1.2, 0, 6.6), 8.0, Color("7f6d50"), 1.0)
	props.rope(Vector3(35.8, 0, -2.0))


## Crew quarters, bridge and funnel over the stern. Every roof is a deck you can reach.
func _house() -> void:
	var rail := Color("b9b6a9")
	var gear := Color("b9984a")
	const TALL := 2.75
	var tiers: Array = [[-49.0, -33.0, 6.6], [-48.0, -33.8, 5.9], [-46.6, -34.6, 5.3], [-45.0, -35.4, 4.9]]
	kit.wear = 0.55
	for i in tiers.size():
		var back: float = tiers[i][0]
		var front: float = tiers[i][1]
		var half: float = tiers[i][2]
		var y := i * TALL
		var middle := Vector3((back + front) * 0.5, y + TALL * 0.5, 0)
		kit.box("steel", middle, Vector3(front - back, TALL, half * 2.0), HOUSE, true)
		# Each roof hangs out past the walls below it, which leaves a walkway all round. It is
		# cut back on the side where its stairs need the headroom.
		var arrives: float = FLIGHTS[i][2]
		var over := Vector3(front - back + 1.0, 0.16, half * 2.0 + 1.2)
		kit.bevel("steel", Vector3(middle.x, y + TALL - 0.08, arrives * -0.2), over, HOUSE.darkened(0.12), 0.04, true)
		for side: float in [-1.0, 1.0]:
			for k in int((front - back) / 2.4) - 1:
				var x := back + 2.2 + k * 2.4
				kit.rod("steel", Vector3(x, y + 1.65, side * (half - 0.02)), Vector3(x, y + 1.65, side * (half + 0.05)), 0.3, 0.27, gear.darkened(0.2), 12)
				kit.rod("glass", Vector3(x, y + 1.65, side * half), Vector3(x, y + 1.65, side * (half + 0.065)), 0.2, 0.2, Color("1c282e"), 12)
		for k in 4:
			var z := -half * 0.72 + k * half * 0.48
			if i < 3:
				kit.box("glass", Vector3(front + 0.03, y + 1.6, z), Vector3(0.05, 0.75, 0.95), Color("1c282e"))
				kit.box("steel", Vector3(front + 0.02, y + 1.18, z), Vector3(0.1, 0.08, 1.1), HOUSE.darkened(0.2))
		if i == 3:
			kit.box("glass", Vector3(front + 0.03, y + 1.62, 0), Vector3(0.06, 0.95, half * 2.0 - 0.7), Color("18242a"))
			for k in 8:
				kit.box("steel", Vector3(front + 0.06, y + 1.62, -half + 0.35 + k * (half * 2.0 - 0.7) / 7.0), Vector3(0.08, 1.0, 0.12), HOUSE)
		var top := y + TALL
		var x0 := middle.x - over.x * 0.5 + 0.1
		var x1 := middle.x + over.x * 0.5 - 0.1
		# Rails, with gaps for the stairs that arrive here and the ones that go on up.
		var corners := PackedVector3Array()
		for side: float in [-1.0, 1.0]:
			var z := side * (half + (0.3 if side == arrives else 0.7))
			var from := x1
			var to := x1
			for k in [i, i + 1]:
				if k < 4 and FLIGHTS[k][2] == side:
					var ends: Array = [FLIGHTS[k][0], FLIGHTS[k][1]]
					if k == i:
						ends.append(FLIGHTS[k][1] + signf(FLIGHTS[k][1] - FLIGHTS[k][0]) * FLIGHTS[k][3])
					else:
						ends.append(FLIGHTS[k][0] - signf(FLIGHTS[k][1] - FLIGHTS[k][0]) * 0.9)
					from = maxf(ends.max(), from) if to < x1 else ends.max()
					to = minf(ends.min(), to)
			corners.append_array([Vector3(x1, top, z), Vector3(x0, top, z)])
			if to >= x1:
				props.railing([Vector3(x1, top, z), Vector3(x0, top, z)], rail)
				continue
			if x1 - from > 0.4:
				props.railing([Vector3(x1, top, z), Vector3(from, top, z)], rail)
			if to - x0 > 0.4:
				props.railing([Vector3(to, top, z), Vector3(x0, top, z)], rail)
		props.railing([corners[0], corners[2]], rail)
		props.railing([corners[1], corners[3]], rail)
	for side: float in [-1.0, 1.0]:
		kit.box("steel", Vector3(-45.5, 1.05, side * 6.62), Vector3(0.95, 1.95, 0.08), Color("6c4a34"))
		# Bridge wings and lifeboats.
		var wing := Vector3(-37.2, TALL * 3.0 + 0.01, side * 7.2)
		kit.bevel("steel", wing - Vector3(0, 0.08, 0), Vector3(2.4, 0.16, 2.6), HOUSE.darkened(0.12), 0.04, true)
		props.railing([wing + Vector3(-1.1, 0, side * -0.5), wing + Vector3(-1.1, 0, side * 1.2), wing + Vector3(1.1, 0, side * 1.2), wing + Vector3(1.1, 0, side * -0.5)], rail)
		var boat := Vector3(-37.8, TALL * 2.0 + 1.1, side * 7.2)
		if side > 0.0:
			kit.hull("steel", Kit.ring(boat + Vector3(0, -0.8, 0), 4.6, 0.7), Kit.ring(boat, 6.6, 2.0), Color("c4632c"))
			kit.hull("steel", Kit.ring(boat, 6.6, 2.0), Kit.ring(boat + Vector3(0, 0.75, 0), 4.6, 1.1), Color("c4632c").lightened(0.1))
		for k: float in [-2.3, 2.3]:
			if side < 0.0:
				continue  # The stairs pass here, and that boat got away.
			kit.beam("steel", Vector3(-37.8 + k, TALL * 2.0, side * 6.0), Vector3(-37.8 + k, TALL * 2.0 + 2.9, side * 6.6), 0.16, 0.2, rail)
			kit.beam("steel", Vector3(-37.8 + k, TALL * 2.0 + 2.9, side * 6.6), Vector3(-37.8 + k, TALL * 2.0 + 2.7, side * 7.6), 0.14, 0.18, rail)
	# Outside stairs, one flight to each roof.
	for i in 4:
		var foot: float = FLIGHTS[i][0]
		var head: float = FLIGHTS[i][1]
		var side: float = FLIGHTS[i][2]
		var way := signf(head - foot)
		var far: float = head + way * FLIGHTS[i][3]
		var edge := side * (float(tiers[i][2]) + STAIR_OUT)
		var top := (i + 1) * TALL
		kit.within(Vector3(foot, i * TALL, edge), -90.0 * way, props.stairs.bind(TALL + 0.01, absf(head - foot), 1.2, gear))
		props.platform(Vector3((head + far) * 0.5, top + 0.01, edge - side * 0.1), Vector2(absf(far - head), 1.4), gear)
		var guard := PackedVector3Array([Vector3(head, top, edge + side * 0.57), Vector3(far, top, edge + side * 0.57)])
		if i % 2 == 1:
			guard.append(Vector3(far, top, edge - side * 0.75))
		props.railing(guard, gear)
	# Funnel, radar mast and vents above the bridge deck.
	var roof := TALL * 4.0
	kit.hull("steel", Kit.ring(Vector3(-46.6, TALL * 3.0, 0), 3.0, 3.4), Kit.ring(Vector3(-47.0, roof + 3.4, 0), 2.6, 3.0), Color("39474c"))
	kit.hull("steel", Kit.ring(Vector3(-46.86, roof + 1.1, 0), 2.78, 3.2), Kit.ring(Vector3(-46.95, roof + 2.4, 0), 2.7, 3.1), Color("b5552c"))
	kit.solid(Vector3(-46.7, roof + 0.6, 0), Vector3(2.8, 5.6, 3.2))
	kit.rod("steel", Vector3(-47.0, roof + 3.3, 0), Vector3(-47.2, roof + 4.3, 0), 0.5, 0.5, Props.DARK, 10)
	kit.rod("steel", Vector3(-38.6, roof, 0), Vector3(-38.6, roof + 6.5, 0), 0.2, 0.1, rail, 8)
	kit.column(Vector3(-38.6, roof, 0), 0.2, 6.0)
	kit.bevel("steel", Vector3(-38.4, roof + 4.4, 0), Vector3(0.3, 0.3, 3.0), rail, 0.05)
	kit.bevel("steel", Vector3(-38.2, roof + 5.3, 0), Vector3(0.25, 0.4, 2.2), Color("8d8f88"), 0.05)
	for z: float in [-3.0, 3.0]:
		kit.rod("steel", Vector3(-41.5, roof, z), Vector3(-41.5, roof + 1.3, z), 0.22, 0.22, HOUSE, 10)
		kit.rod("steel", Vector3(-41.5, roof + 1.2, z), Vector3(-41.0, roof + 1.5, z), 0.25, 0.42, HOUSE, 10)


## The salvage crew's ramp: from the beach to the low rail near the bow.
func _ramp() -> void:
	var ship := Layout.ship_place()
	ramp_head = ship * Vector3(GANGWAY, 0.02, -(_half_at(GANGWAY) - 0.05))
	var way := ship.basis * Vector3(0.62, 0, -1.0)
	way = Vector3(way.x, 0, way.z).normalized()
	# Walk out from the rail until a one-in-four slope meets the sand.
	ramp_foot = ramp_head
	for i in 200:
		ramp_foot = ramp_head + way * (i * 0.25) - Vector3(0, i * 0.25 * 0.27, 0)
		if ramp_foot.y <= land.soil_at(ramp_foot.x, ramp_foot.z) + 0.02:
			break
	kit.wear = 0.5
	kit.footing = "step_wood"
	var steel := Props.SAFETY.darkened(0.05)
	var long := ramp_foot.distance_to(ramp_head)
	var place := Transform3D(Kit._along(ramp_head, ramp_foot).basis, (ramp_head + ramp_foot) * 0.5)
	const WIDE := 2.4
	kit.inside(place, func() -> void:
		kit.solid(Vector3(0, -0.1, 0), Vector3(WIDE, 0.2, long + 0.1))
		for i in int(long / 0.3):
			kit.box("boards", Vector3(0, -0.03, -long * 0.5 + 0.15 + i * 0.3), Vector3(WIDE, 0.06, 0.27), Props.TIMBER.lightened(0.05 * (i % 3)))
		for x: float in [-1.0, 1.0]:
			kit.box("steel", Vector3(x * WIDE * 0.5, -0.14, 0), Vector3(0.09, 0.22, long), steel))
	var side := place.basis.x * WIDE * 0.5
	for x: float in [-1.0, 1.0]:
		props.railing([ramp_head + side * x, ramp_foot + side * x], steel)
	# Scaffold legs down to the sand.
	for i in range(1, int(long / 3.0) + 1):
		var spot := ramp_head.lerp(ramp_foot, clampf(i * 3.0 / long - 0.06, 0.0, 1.0))
		for x: float in [-1.0, 1.0]:
			var top := spot + side * x - Vector3(0, 0.2, 0)
			var foot := Vector3(top.x, land.soil_at(top.x, top.z) - 0.2, top.z)
			if top.y - foot.y < 0.4:
				continue
			kit.rod("steel", foot, top, 0.05, 0.05, Props.GALVANISED, 6)
			kit.rod("steel", Vector3(top.x, lerpf(foot.y, top.y, 0.15), top.z), top - side * x * 2.0 - Vector3(0, (top.y - foot.y) * 0.2, 0), 0.03, 0.03, Props.GALVANISED, 5)
			kit.bevel("boards", foot + Vector3(0, 0.24, 0), Vector3(0.5, 0.08, 0.5), Props.TIMBER, 0.02)


func _wreckage() -> void:
	kit.footing = "step_metal"
	# Boxes that went over the side, a salvage camp above the tide and a rope to the shore.
	for box: Array in [[Vector3(64, Layout.SEA - 0.9, 138), 24.0, 0, 0.95, Vector3(6, 0, -9)], [Vector3(45, Layout.SEA - 1.3, 152), 110.0, 3, 0.9, Vector3(-10, 0, 6)], [Vector3(79, Layout.SEA - 0.4, 206), 62.0, 5, 1.0, Vector3(4, 0, 12)]]:
		kit.inside(Transform3D(Basis.from_euler(box[4] * (PI / 180.0)), box[0]), props.container.bind(Vector3.ZERO, box[1], Props.PAINTS[box[2]], box[3], box[2] == 5, -1))
	var camp := Vector3(82.5, 0, 158)
	camp.y = land.soil_at(camp.x, camp.z)
	for i in 5:
		var spot := camp + Vector3(i % 3 * 0.8, 0, i / 3 * 0.8)
		props.drum(Vector3(spot.x, land.soil_at(spot.x, spot.z) - 0.03, spot.z), Props.PAINTS[i])
	for spot: Vector2 in [Vector2(81.4, 154.6), Vector2(83.2, 153.9), Vector2(80.6, 162.5)]:
		props.cargo(Vector3(spot.x, land.soil_at(spot.x, spot.y) - 0.05, spot.y), spot.x * 7.0, Color("8d7b58"), 1.0)
	var light := Vector3(84.6, 0, 166.0)
	light.y = land.soil_at(light.x, light.z)
	for i in 3:
		kit.rod("steel", light + Vector3(sin(i * TAU / 3.0) * 0.9, 0, cos(i * TAU / 3.0) * 0.9), light + Vector3(0, 2.2, 0), 0.03, 0.03, Props.SAFETY, 5)
	kit.rod("steel", light + Vector3(0, 2.0, 0), light + Vector3(0, 4.0, 0), 0.04, 0.04, Props.SAFETY, 6)
	kit.turned("steel", light + Vector3(0, 4.0, 0), Vector3(1.0, 0.4, 0.2), Vector3(15, 70, 0), Props.DARK)
	var bollard := Vector3(101.0, 0, 184.0)
	bollard.y = land.soil_at(bollard.x, bollard.z)
	kit.bevel("concrete", bollard + Vector3(0, 0.3, 0), Vector3(1.6, 1.2, 1.6), Props.CONCRETE, 0.1, true)
	for z: float in [-1.0, 1.0]:
		kit.cable(bollard + Vector3(0, 0.9, z * 0.4), Layout.ship_place() * Vector3(48.5, 2.9, z * 2.6), 1.4, 0.045, Color("8b7c58"), 10)
