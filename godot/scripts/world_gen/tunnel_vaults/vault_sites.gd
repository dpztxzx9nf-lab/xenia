extends RefCounted
## Where the tunnel vaults are: one hub deep under empty country, and the hatches in the
## landmarks that lead down to it. The game, the dedicated server and the tests share this file.
##
## The hub is a bored tunnel along z with three gates on either side. Each gate is a short bore
## of its own that ends at the ladder of one station, so walking from one gate to another is
## the way across Xenia. Everything below is in metres from the middle of the hub's floor.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Bases := preload("res://scripts/world_gen/clan_base_sites.gd")

## Far from every road, pack, bunker and storm drain, and some forty metres down.
const HUB := Vector3(1750.0, 40.0, 0.0)

const LONG := 30.0  # From the middle to either end.
const RADIUS := 4.8
const RISE := 2.1  # The middle of the bore over the floor.
const HALF := 4.3162  # Half of the floor, where the bore meets it.
const PANEL := 4.2131  # Half the way across at a gate, where a flat wall closes the bore's side.
const PANEL_TALL := 4.4
const PANEL_HALF := 3.0

const GATE_RADIUS := 2.5
const GATE_RISE := 1.15
const GATE_HALF := 2.2199
const GATE_LONG := 12.0

const TERMINALS: Array[float] = [-9.0, 9.0]  # Along the hub.

# The fittings. Whatever sticks out from a wall is solid too: see vault_build.gd.

## Two rows of strip lights over the hub and one down every gate's bore, and an amber lamp on
## either post of every gate.
const STRIPS := 12  # In a row.
const STRIP_EVERY := 5.0
const STRIP_AT := Vector2(1.7, 6.2)  # From the middle, and over the floor.
const BORE_STRIPS := 3
const BORE_STRIP_FROM := 2.2
const BORE_STRIP_EVERY := 3.8
const BORE_STRIP_UP := 3.4
const BEACON_AT := Vector3(2.84, 3.12, -0.3)  # In a gate's own space, on its +x side.

## The map boards: where the middle of each is at the wall, and which way it looks.
const BOARDS: Array[Array] = [[Vector3(4.46, 2.05, -11.92), -90.0], [Vector3(0, 2.3, 29.9), 180.0]]
const BOARD := Vector2(5.2, 2.6)
## The rack with the starter weapons, from the middle of its foot.
const RACK := Vector3(4.5, 0.0, -6.2)
const RACK_YAW := -90.0
const RACK_WIDE := 1.9
const RACK_SHELF := 0.76  # The top of the shelf that the stocks stand on.
const RACK_TOP := 1.88  # Where the words begin.
const RACK_GUNS: Array[String] = ["mpx", "mossberg", "uzi"]
const RACK_EVERY := 0.56
const RACK_BORE := -0.06  # The barrel stands to this side of its place, and the grip to the other.
## How high the fork is that holds each barrel.
const RACK_FORKS: Array[float] = [1.27, 1.56, 1.25]
## The boxes with a lever for the lights: what it works, where it hangs and which way it looks.
## Overhead zones start ON. Warning lamps stay their own circuit.
const SWITCHES: Array[Array] = [
	[&"chamber", Vector3(4.5, 1.4, -4.0), -90.0], [&"beacons", Vector3(-4.5, 1.4, -4.0), 90.0],
	[&"bunks", Vector3(-4.5, 1.4, 22.2), 90.0], [&"exits", Vector3(4.5, 1.4, -22.2), -90.0],
]
## Hub strips at or beyond this |z| belong to the bunks or the exits. The rest is the chamber.
const ZONE_SPLIT := 12.0
const SWITCH_SIZE := Vector3(0.42, 0.62, 0.2)
## To be searched, once: [is it a toolbox, place, which way it looks]. Toolboxes stand on ledges.
const LEDGE := Vector3(0.96, 0.84, 0.62)
const CONTAINERS: Array[Array] = [
	[false, Vector3(-4.02, 0, -5.12), 90.0], [false, Vector3(-4.02, 0, -6.08), 90.0], [false, Vector3(-4.02, 0, -7.04), 90.0],
	[true, Vector3(-4.2, LEDGE.y, -8.12), 90.0],
	[false, Vector3(-4.02, 0, 23.4), 90.0], [false, Vector3(4.02, 0, 23.4), -90.0], [true, Vector3(4.2, LEDGE.y, 24.6), -90.0],
]

## From the middle of a headhouse, along the way that its doors look.
const DOORSTEP := 2.0
const EXIT := 3.0
## Whoever comes up looks this far to the left of straight out: past the doors, so that the camera
## behind them is not inside the headhouse, and over the place instead of at the nearest wall.
const EXIT_TURN := 50.0

## `way` is the fast-travel point in live_places.gd that this is the hatch of. `at` is metres from
## the middle of the place, and the doors look along (sin yaw, cos yaw). `side` and `gate` say
## where its bore leaves the hub.
const STATIONS: Array[Dictionary] = [
	{"way": "town_hub", "name": "Highway Hub", "pad": &"main_street", "at": Vector2(48, 30), "yaw": -90.0, "side": -1.0, "gate": 0.0},
	{"way": "harbor_gate", "name": "Kelp Bay Harbor", "pad": &"kelp_bay_port", "at": Vector2(36, -30), "yaw": -90.0, "side": 1.0, "gate": 18.0},
	{"way": "pass_outpost", "name": "Timber Ridge", "pad": &"timber_lodge", "at": Vector2(-27, 15), "yaw": 90.0, "side": -1.0, "gate": -18.0},
	{"way": "desert_pad", "name": "Red Mesa Airfield", "pad": &"airfield", "at": Vector2(12, -24), "yaw": 0.0, "side": 1.0, "gate": 0.0},
	{"way": "trail_camp", "name": "Trail Camp", "pad": &"camp", "at": Vector2(-30, 0), "yaw": 90.0, "side": 1.0, "gate": -18.0},
	{"way": "lighthouse_point", "name": "Lighthouse Point", "pad": &"lighthouse", "at": Vector2(6, 30), "yaw": 0.0, "side": -1.0, "gate": 18.0},
]

## Where somebody stands who comes down here for the first time, or wakes up here. One for each
## of the eight places in a world, clear of the terminals.
const ARRIVALS: Array[Vector2] = [
	Vector2(-1.3, 2.4), Vector2(1.3, 2.4), Vector2(-1.3, 4.6), Vector2(1.3, 4.6),
	Vector2(-2.6, 3.5), Vector2(2.6, 3.5), Vector2(-2.6, 5.8), Vector2(2.6, 5.8),
]


static func tint_of(i: int) -> Color:
	return Places.PLACES[STATIONS[i]["pad"]]["tint"]


static func by_way(way: String) -> int:
	for i in STATIONS.size():
		if STATIONS[i]["way"] == way:
			return i
	return -1


## How far from the hub its hatch comes up, in metres as the crow flies, and which way that is.
static func distance_of(i: int) -> float:
	return _out_to(i).length()


static func bearing_of(i: int) -> String:
	var out := _out_to(i)
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][posmod(roundi(atan2(out.x, -out.y) / (PI * 0.25)), 8)]


## As the signs have it.
static func far_words(i: int) -> String:
	return "%.1f KM %s" % [distance_of(i) / 1000.0, bearing_of(i)]


static func _out_to(i: int) -> Vector2:
	var row := STATIONS[i]
	return Places.flat([row["pad"], row["at"].x, row["at"].y]) - Vector2(HUB.x, HUB.z)


# On the surface, in world metres

## The headhouse. Its doors look along +z.
static func hatch_of(i: int) -> Transform3D:
	var row := STATIONS[i]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(row["yaw"])), Places.stand([row["pad"], row["at"].x, row["at"].y]))


static func doorstep_of(i: int) -> Vector3:
	return hatch_of(i) * Vector3(0, 0, DOORSTEP)


## Where somebody comes out, looking away from the doors.
static func exit_of(i: int) -> Vector3:
	var at := hatch_of(i) * Vector3(0, 0, EXIT)
	return Vector3(at.x, Places.height_at(at.x, at.z) + 0.05, at.z)


## The way that somebody looks who comes out.
static func look_of(i: int) -> Vector3:
	return hatch_of(i).basis.z.rotated(Vector3.UP, deg_to_rad(EXIT_TURN))


# In the tunnels

## The mouth of a gate, from the middle of the hub. +z leads into its bore.
static func gate_of(i: int) -> Transform3D:
	var side: float = STATIONS[i]["side"]
	return Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * PANEL, 0, STATIONS[i]["gate"]))


static func ladder_of(i: int) -> Vector3:
	return HUB + gate_of(i) * Vector3(0, 0, GATE_LONG)


## Where somebody stands who has just climbed down.
static func landing_of(i: int) -> Vector3:
	return HUB + gate_of(i) * Vector3(0, 0.03, GATE_LONG - 1.9)


static func arrival(slot: int) -> Vector3:
	var at := ARRIVALS[posmod(slot, ARRIVALS.size())]
	return HUB + Vector3(at.x, 0.03, at.y)


## Whether a place in world metres is in the tunnels.
static func inside(spot: Vector3) -> bool:
	var here := spot - HUB
	if here.y < -3.0 or here.y > RADIUS + RISE + 0.5:
		return false
	if absf(here.x) <= RADIUS + 0.3 and absf(here.z) <= LONG + 0.3:
		return true
	if absf(here.x) > PANEL + GATE_LONG + 0.5:
		return false
	for row in STATIONS:
		if here.x * float(row["side"]) > 0.0 and absf(here.z - float(row["gate"])) <= GATE_RADIUS + 0.3:
			return true
	return false


## The floor under a place in world metres. Its normal is zero where there is only the land.
static func footing(spot: Vector3) -> Plane:
	return Plane(Vector3.UP, HUB) if inside(spot) else Plane()


# Fittings, from the middle of the hub's floor

## Something that hangs or stands at a wall: +z looks away from it.
static func rack_x(k: int) -> float:
	return (k - (RACK_GUNS.size() - 1) * 0.5) * RACK_EVERY


static func stood(at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at)


## Every strip light: the hub's rows first, +x before -x, then the gates by [z, side].
static func strips() -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for side: float in [1.0, -1.0]:
		for k in STRIPS:
			all.append(Transform3D(Basis.IDENTITY, Vector3(side * STRIP_AT.x, STRIP_AT.y, (k + 0.5) * STRIP_EVERY - LONG)))
	for g in 3:
		for side: float in [1.0, -1.0]:
			for k in BORE_STRIPS:
				all.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(side * (PANEL + BORE_STRIP_FROM + k * BORE_STRIP_EVERY), BORE_STRIP_UP, (g - 1) * 18.0)))
	return all


## Every amber lamp, by [z of the gate, side, north or south post]. +z looks into the hub.
static func beacons() -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for g in 3:
		for side: float in [1.0, -1.0]:
			for post: float in [-1.0, 1.0]:
				all.append(stood(Vector3(side * (PANEL + BEACON_AT.z), BEACON_AT.y, (g - 1) * 18.0 + post * BEACON_AT.x), -90.0 * side))
	return all


# Waking up again

## In the yard of a clan base, looking at its house: a place in world metres.
static func yard_of(i: int, slot := 0) -> Vector3:
	var row := Bases.SITES[i]
	var frame := Transform3D(Basis(Vector3.UP, deg_to_rad(row["yaw"])), Places.stand([row["pad"], row["at"].x, row["at"].y]))
	var at := frame * Vector3((posmod(slot, 4) - 1.5) * 1.1, 0, 8.4)
	return Vector3(at.x, Places.height_at(at.x, at.z) + 0.05, at.z)
