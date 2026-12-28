extends RefCounted
## Where The Pit stands and what is where in it. The kit that draws it, the referee and the
## player's own game all measure from here. Places are metres from the middle of its floor.

const Places := preload("res://scripts/world_gen/live_places.gd")

const PAD: StringName = Places.PIT[0]
const AT := Vector2(Places.PIT[1], Places.PIT[2])  # From the pad.
const FLOOR := 0.1  # Over the pad.
const WIDE := 34.0
const DEEP := 26.0
const TALL := 8.0  # The walls, up to the roof.

## The fight floor, in x and z.
const RING := Rect2(-13.4, -9.4, 26.8, 17.2)
const STANDS := 3.2  # How high the stands are.
const GATE_WIDE := 3.0
const GATE_TALL := 2.6

## The ringside board hangs in the lobby, to the right of the gate, and looks at the door.
const BOARD := Vector3(4.6, 1.62, 8.42)
const BOARD_SIZE := Vector2(3.4, 1.9)
const BOARD_REACH := 2.6
## The two scoreboards over the stands: [middle, which way it looks].
const SCORES: Array[Array] = [[Vector3(0, 6.05, -12.62), 0.0], [Vector3(0, 6.05, 12.62), 180.0]]
const SCORE_SIZE := Vector2(7.6, 2.3)

const STAYS := 34.0  # Whoever goes further from the middle than this has left the board.

## Where the two sides start, and where everybody does when there are none. Whoever stands here and
## looks at the middle has room behind them for the camera, or they would not see themselves.
## The hunted all start at HOME, up to seven of them.
const HOME: Array[Vector2] = [
	Vector2(-10.2, -0.8), Vector2(-10.2, -4.2), Vector2(-10.2, 2.6), Vector2(-10.2, -6.4),
	Vector2(-10.2, 5.0), Vector2(-10.2, -2.5), Vector2(-10.2, 0.9),
]
const AWAY: Array[Vector2] = [Vector2(10.2, -0.8), Vector2(10.2, 2.6), Vector2(10.2, -4.2), Vector2(10.2, -6.4)]
const ALL: Array[Vector2] = [
	Vector2(-10.2, -6.4), Vector2(10.2, 5.0), Vector2(10.2, -6.4), Vector2(-10.2, 5.0),
	Vector2(-2.2, -6.2), Vector2(2.2, 4.6), Vector2(10.2, -0.8), Vector2(-10.2, -0.8),
]
## Where those are put who stand on the floor when a match begins: the front stand, by the rail.
const SEATS: Array[Vector2] = [
	Vector2(-5.0, 8.8), Vector2(5.0, 8.8), Vector2(-2.5, 8.8), Vector2(2.5, 8.8),
	Vector2(-7.5, 8.8), Vector2(7.5, 8.8), Vector2(0.0, 8.8), Vector2(-9.0, 9.8),
]


## The middle of the floor, in world metres.
static func middle() -> Vector3:
	var pad := Places.field().poi(PAD)
	return Vector3(pad["x"] + AT.x, pad["height"] + FLOOR, pad["z"] + AT.y)


static func spot(at: Vector2, up := 0.0) -> Vector3:
	return middle() + Vector3(at.x, up, at.y)


## Whether a place in world metres is on the fight floor, `more` metres of slack around it.
static func on_floor(at: Vector3, more := 0.0) -> bool:
	var from := at - middle()
	return RING.grow(more).has_point(Vector2(from.x, from.z)) and from.y > -1.5 and from.y < STANDS - 0.4


## Whether it is anywhere in the building.
static func inside(at: Vector3) -> bool:
	var from := at - middle()
	return absf(from.x) < WIDE * 0.5 and absf(from.z) < DEEP * 0.5 and from.y > -1.5 and from.y < TALL + 4.0


static func near(at: Vector3) -> bool:
	return at.distance_to(middle()) < STAYS
