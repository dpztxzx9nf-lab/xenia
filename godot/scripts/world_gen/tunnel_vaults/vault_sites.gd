extends RefCounted
## Where the hub of the tunnels is: the terminal of the pod network, deep under empty country.
## The game, the dedicated server and the tests share this file.
##
## The hub is a bored tunnel along z with five gates on either side. Each gate is the mouth of a
## pod bay, and its pod runs to one station only: see tunnel_transit/transit_sites.gd for the
## bays, the stations and the pods. Everything below is in metres from the middle of the hub's
## floor.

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
const GATE_LONG := 60.0  # As much of its tunnel as is there while nobody rides.
const GATE_EVERY := 12.0  # Along the hub, from the middle of one to the next.
const GATE_ROWS := 5

# The fittings. Whatever sticks out from a wall is solid too: see vault_build.gd.

## Two rows of strip lights over the hub, and an amber lamp on either post of every gate.
const STRIPS := 12  # In a row.
const STRIP_EVERY := 5.0
const STRIP_AT := Vector2(1.7, 6.2)  # From the middle, and over the floor.
const BEACON_AT := Vector3(2.84, 3.12, -0.3)  # In a gate's own space, on its +x side.

## The map boards: where the middle of each is at the wall, and which way it looks.
const BOARDS: Array[Array] = [[Vector3(4.46, 2.05, -18.0), -90.0], [Vector3(0, 2.3, 29.9), 180.0]]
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
## The bank, from the middle of its foot: a strongroom door and, beside it, the counter with the
## screen that shows what is in it. It stands where people arrive, over from the stall.
const BANK := Vector3(-4.5, 0.0, 6.0)
const BANK_YAW := 90.0
const BANK_SIZE := Vector3(3.6, 2.5, 0.46)
const BANK_DOOR := Vector3(-0.78, 1.16, 0.0)
const BANK_DESK := Vector3(0.98, 1.0, 0.0)  # Its shelf.
const BANK_SCREEN := Vector2(0.86, 0.5)
## The boxes with a lever for the lights: what it works, where it hangs and which way it looks.
## Overhead zones start ON. Warning lamps stay their own circuit.
const SWITCHES: Array[Array] = [
	[&"chamber", Vector3(4.5, 1.4, -4.0), -90.0], [&"beacons", Vector3(-4.5, 1.4, -4.0), 90.0],
	[&"bunks", Vector3(-4.5, 1.4, 20.2), 90.0], [&"exits", Vector3(-4.5, 1.4, -15.5), 90.0],
]
## Hub strips at or beyond this |z| belong to the bunks or the exits. The rest is the chamber.
const ZONE_SPLIT := 12.0
const SWITCH_SIZE := Vector3(0.42, 0.62, 0.2)
## To be searched, once: [is it a toolbox, place, which way it looks]. Toolboxes stand on ledges.
const LEDGE := Vector3(0.96, 0.84, 0.62)
const CONTAINERS: Array[Array] = [
	[false, Vector3(-4.02, 0, -5.12), 90.0], [false, Vector3(-4.02, 0, -6.08), 90.0], [false, Vector3(-4.02, 0, -7.04), 90.0],
	[true, Vector3(-4.2, LEDGE.y, -8.12), 90.0],
	[false, Vector3(-4.02, 0, 16.4), 90.0], [false, Vector3(4.02, 0, 16.4), -90.0], [true, Vector3(4.2, LEDGE.y, 17.6), -90.0],
]

## The stops, in the order of their bays. `at` is where the stairs come up, in metres from the
## middle of the place, and whoever comes out of them looks along (sin yaw, cos yaw). `side` and
## `gate` say where its bay is in the hub, and `market` marks the Black Market's own station.
const STATIONS: Array[Dictionary] = [
	{"id": "fire_lookout", "name": "Fire Lookout", "pad": &"fire_lookout", "at": Vector2(28, -14), "yaw": 90.0, "side": -1.0, "gate": -24.0},
	{"id": "trail_camp", "name": "Trail Camp", "pad": &"camp", "at": Vector2(17, -40), "yaw": 0.0, "side": -1.0, "gate": -12.0},
	{"id": "main_town", "name": "Main Town", "pad": &"main_street", "at": Vector2(46, 30), "yaw": -90.0, "side": -1.0, "gate": 0.0},
	{"id": "timber_lodge", "name": "Timber Lodge", "pad": &"timber_lodge", "at": Vector2(-25, 15), "yaw": 90.0, "side": -1.0, "gate": 12.0},
	{"id": "canyon_outpost", "name": "Canyon Outpost", "pad": &"airfield", "at": Vector2(-208, 26), "yaw": 90.0, "side": -1.0, "gate": 24.0, "tint": Color("C9D66B")},
	{"id": "black_market", "name": "Black Market", "pad": &"desert_rose_motel", "at": Vector2(-1252, -86), "yaw": -90.0, "side": 1.0, "gate": -24.0, "tint": Color("B48CF0"), "market": true},
	{"id": "desert_rose_motel", "name": "Desert Rose Motel", "pad": &"desert_rose_motel", "at": Vector2(10, 18), "yaw": 90.0, "side": 1.0, "gate": -12.0},
	{"id": "red_mesa_airfield", "name": "Red Mesa Airfield", "pad": &"airfield", "at": Vector2(12, -22), "yaw": 0.0, "side": 1.0, "gate": 0.0},
	{"id": "kelp_bay_harbor", "name": "Kelp Bay Harbor", "pad": &"kelp_bay_port", "at": Vector2(34, -30), "yaw": -90.0, "side": 1.0, "gate": 12.0},
	{"id": "kelp_bay_lighthouse", "name": "Kelp Bay Lighthouse", "pad": &"lighthouse", "at": Vector2(6, 32), "yaw": 0.0, "side": 1.0, "gate": 24.0, "tint": Color("7FB2E8")},
]

## Where somebody stands who comes down here for the first time, or wakes up here. One for each
## of the eight places in a world.
const ARRIVALS: Array[Vector2] = [
	Vector2(-1.3, 2.4), Vector2(1.3, 2.4), Vector2(-1.3, 4.6), Vector2(1.3, 4.6),
	Vector2(-2.6, 3.5), Vector2(2.6, 3.5), Vector2(-2.6, 5.8), Vector2(2.6, 5.8),
]


static func tint_of(i: int) -> Color:
	return STATIONS[i].get("tint", Places.PLACES[STATIONS[i]["pad"]]["tint"])


## How far from the hub its stairs come up, in metres as the crow flies, and which way that is.
static func distance_of(i: int) -> float:
	return _out_to(i).length()


static func bearing_of(i: int, back := false) -> String:
	var out := _out_to(i) * (-1.0 if back else 1.0)
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][posmod(roundi(atan2(out.x, -out.y) / (PI * 0.25)), 8)]


## As the signs have it, from the hub or from the other end.
static func far_words(i: int, back := false) -> String:
	return "%.1f KM %s" % [distance_of(i) / 1000.0, bearing_of(i, back)]


static func _out_to(i: int) -> Vector2:
	var row := STATIONS[i]
	return Places.flat([row["pad"], row["at"].x, row["at"].y]) - Vector2(HUB.x, HUB.z)


# In the tunnels

## The mouth of a gate, from the middle of the hub. +z leads into its tunnel.
static func gate_of(i: int) -> Transform3D:
	var side: float = STATIONS[i]["side"]
	return Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * PANEL, 0, STATIONS[i]["gate"]))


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

static func rack_x(k: int) -> float:
	return (k - (RACK_GUNS.size() - 1) * 0.5) * RACK_EVERY


## Something that hangs or stands at a wall: +z looks away from it.
static func stood(at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at)


## Every strip light: +x before -x.
static func strips() -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for side: float in [1.0, -1.0]:
		for k in STRIPS:
			all.append(Transform3D(Basis.IDENTITY, Vector3(side * STRIP_AT.x, STRIP_AT.y, (k + 0.5) * STRIP_EVERY - LONG)))
	return all


## Every amber lamp, by [z of the gate, side, north or south post]. +z looks into the hub.
static func beacons() -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for g in GATE_ROWS:
		for side: float in [1.0, -1.0]:
			for post: float in [-1.0, 1.0]:
				all.append(stood(Vector3(side * (PANEL + BEACON_AT.z), BEACON_AT.y, (g - 2) * GATE_EVERY + post * BEACON_AT.x), -90.0 * side))
	return all


# Waking up again

## In the yard of a clan base, looking at its house: a place in world metres.
static func yard_of(i: int, slot := 0) -> Vector3:
	var row := Bases.SITES[i]
	var frame := Transform3D(Basis(Vector3.UP, deg_to_rad(row["yaw"])), Places.stand([row["pad"], row["at"].x, row["at"].y]))
	var at := frame * Vector3((posmod(slot, 4) - 1.5) * 1.1, 0, 8.4)
	return Vector3(at.x, Places.height_at(at.x, at.z) + 0.05, at.z)
