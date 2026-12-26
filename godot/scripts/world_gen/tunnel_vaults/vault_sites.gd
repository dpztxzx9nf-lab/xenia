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

## From the middle of a headhouse, along the way that its doors look.
const DOORSTEP := 2.0
const EXIT := 3.0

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


# Waking up again

## In the yard of a clan base, looking at its house: a place in world metres.
static func yard_of(i: int, slot := 0) -> Vector3:
	var row := Bases.SITES[i]
	var frame := Transform3D(Basis(Vector3.UP, deg_to_rad(row["yaw"])), Places.stand([row["pad"], row["at"].x, row["at"].y]))
	var at := frame * Vector3((posmod(slot, 4) - 1.5) * 1.1, 0, 8.4)
	return Vector3(at.x, Places.height_at(at.x, at.z) + 0.05, at.z)
