class_name MinePit
extends RefCounted
## The open pit of Cinder Ridge: three benches, five metres apart, and one haul road that winds
## down over them to the floor. The ground is dug to this shape in world_field.gd, and
## poi_kit_mine.gd draws the same corners in rock over it.
##
## It is a polygon of 36 sides, so that a foot stands exactly on what is drawn.

const SIDES := 36
const MIDDLE := Vector2(104, -34)  # From the middle of the pad.
## Where the shape bends on the way in from the rim.
const RINGS: Array[float] = [88.0, 80.0, 77.0, 63.0, 60.0, 46.0, 43.0, 29.0, 26.0, 0.0]
const RIM := 88.0
const FLOOR := -15.0
const DROP := 5.0
## Each bench: the corner its landing starts at, how many sides the landing and the ramp take.
const RAMPS: Array[Vector3i] = [Vector3i(17, 2, 4), Vector3i(24, 1, 5), Vector3i(31, 1, 6)]


## How high corner `side` of ring `ring` lies.
static func corner(ring: int, side: int) -> float:
	if ring < 2:
		return 0.0
	var bench := (ring - 2) >> 1
	if bench > 2:
		return FLOOR
	var ramp := RAMPS[bench]
	var along := posmod(side - ramp.x, SIDES)
	return -DROP * bench - DROP * clampf(float(along - ramp.y) / ramp.z, 0.0, 1.0)


static func spot(ring: int, side: int) -> Vector3:
	var turn := TAU * side / SIDES
	return Vector3(MIDDLE.x + cos(turn) * RINGS[ring], corner(ring, side), MIDDLE.y + sin(turn) * RINGS[ring])


## How deep the pit is here, from the middle of the pad. Nothing or less.
static func depth_at(x: float, z: float) -> float:
	var out := Vector2(x, z) - MIDDLE
	if out.length_squared() >= RINGS[1] * RINGS[1]:
		return 0.0
	var half := PI / SIDES
	var turn := fposmod(out.angle(), TAU) / (half * 2.0)
	var side := int(turn)
	var lean := (turn - side - 0.5) * half * 2.0
	var r := out.length() * cos(lean) / cos(half)
	var part := (tan(lean) / tan(half) + 1.0) * 0.5
	var ring := 0
	while ring < RINGS.size() - 2 and RINGS[ring + 1] >= r:
		ring += 1
	var in_part := clampf((RINGS[ring] - r) / (RINGS[ring] - RINGS[ring + 1]), 0.0, 1.0)
	return lerpf(lerpf(corner(ring, side), corner(ring, side + 1), part), lerpf(corner(ring + 1, side), corner(ring + 1, side + 1), part), in_part)


## How deep to dig so that no triangle of a grid with corners `reach` apart rises through the rock.
static func soil_at(x: float, z: float, reach: float) -> float:
	if Vector2(x, z).distance_squared_to(MIDDLE) >= pow(RINGS[1] + reach, 2.0):
		return 0.0
	var least := depth_at(x, z)
	for k in 12:
		var way := Vector2.from_angle(TAU * k / 12.0) * reach
		least = minf(least, minf(depth_at(x + way.x, z + way.y), depth_at(x + way.x * 0.5, z + way.y * 0.5)))
	return least - (0.8 if least < -0.05 else 0.0)
