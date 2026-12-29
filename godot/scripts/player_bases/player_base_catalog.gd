extends RefCounted
## Station kinds, bay pads, costs and tier stats for a drop-anywhere player compound.
## Layout is a ring of bays around the Base Core, not a voxel grid.

const Places := preload("res://scripts/world_gen/live_places.gd")

const BAYS := 8
const BAY_RADIUS := 7.6
const CORE_REACH := 2.4
const STATION_REACH := 2.2
const REACH_UP := 2.5  # The pads stand higher or lower than the core on a slope.
const GATE_REACH := 2.6
const COMPOUND := 14.0
const MIN_GAP := 42.0
const BUNK := Vector3(2.4, 0.0, 2.4)
const BUNK_SIDE := Vector3(2.4, 0.1, 3.7)  # Where somebody stands who wakes up in it.
## What the rig holds before it stops, in minutes of running.
const RIG_MINUTES := 15.0
const SEA_CLEAR := 0.65
const SLOPE_MAX := 1.35

const KINDS: Array[String] = ["walls", "generator", "turret", "gunsmith", "vault", "garage"]

const SPECS := {
	"walls": {
		"short": "Wall",
		"title": "PERIMETER WALLS & GATE",
		"blurb": "Locking gate and a solid ring. It takes the beating when infected attack. Tier up for thicker plate.",
		"bay": false,
		"cash": [80, 140, 220],
		"scrap": [18, 28, 42],
		"hp": [180.0, 320.0, 520.0],  # Of every section on its own.
	},
	"generator": {
		"short": "Generator",
		"title": "POWER GENERATOR / TYCOON RIG",
		"blurb": "Powers turrets and lights, and fills with cash and scrap while you play. Infected hear it running, so shut it down to stay hidden.",
		"bay": true,
		"cash": [120, 200, 320],
		"scrap": [30, 44, 64],
		"cash_min": [10, 20, 35],  # A minute.
		"scrap_min": [3, 6, 10],
	},
	"turret": {
		"short": "Turret",
		"title": "AUTO-TURRET NEST",
		"blurb": "Tracks approaching infected and hostiles while the rig has power.",
		"bay": true,
		"cash": [150, 240, 360],
		"scrap": [24, 38, 56],
		"damage": [1.4, 2.2, 3.4],
		"range": [18.0, 24.0, 30.0],
		"period": [0.55, 0.42, 0.32],
	},
	"gunsmith": {
		"short": "Gunsmith Bay",
		"title": "GUNSMITH BAY",
		"blurb": "A physical bench at the compound for the gun in hand.",
		"bay": true,
		"cash": [100, 170, 260],
		"scrap": [20, 32, 48],
	},
	"vault": {
		"short": "Vault",
		"title": "STORAGE VAULT",
		"blurb": "Keeps cash and scrap at your base, so it is not on you when you die.",
		"bay": true,
		"cash": [90, 150, 230],
		"scrap": [22, 34, 50],
		"room": [800, 2000, 5000],
	},
	"garage": {
		"short": "Garage",
		"title": "VEHICLE GARAGE PAD",
		"blurb": "Repair and refuel a vehicle parked on the pad.",
		"bay": true,
		"cash": [110, 180, 280],
		"scrap": [28, 40, 60],
		"mend": [18.0, 28.0, 42.0],
		"fuel": [22.0, 34.0, 50.0],
	},
}

## What a station takes before it stops working, by tier. It never takes more than that: nothing
## that was built is ever lost, only out of order until somebody repairs it.
const STATION_HP: Array[float] = [140.0, 220.0, 320.0]
## How much of a bite that is meant for a person a wall or a machine feels.
const BITE := 0.3
## What repairs cost, against the price of the tier that stands there.
const MEND := 0.5
const SECTIONS := 28  # Of the wall, seven to a side. The gate is one of them.
const GATE := 3
const BATTERED := 45  # Percent worn from which it shows.

const TRIM: Array[Color] = [
	Color("C4B49A"), Color("3DDC97"), Color("4C8DFF"), Color("E2B02A"), Color("D93A2F"), Color("8B95A2"),
]
const ACCENT: Array[Color] = [
	Color("FFBA73"), Color("3FD6C2"), Color("65F3FF"), Color("FF84DA"), Color("9CFA63"), Color("FFF4D6"),
]


static func bay_offset(i: int) -> Vector3:
	var a := float(i) / float(BAYS) * TAU
	return Vector3(sin(a) * BAY_RADIUS, 0.0, cos(a) * BAY_RADIUS)


## Everything on a pad looks at the core, but for the guns, which look out.
static func bay_turn(i: int) -> float:
	return float(i) / float(BAYS) * TAU + PI


## Where somebody stands who wakes up in the bunk of a base at `at`.
static func bunk_stand(at: Vector3, yaw: float) -> Vector3:
	var spot := at + BUNK_SIDE.rotated(Vector3.UP, yaw)
	spot.y = Places.height_at(spot.x, spot.z) + BUNK_SIDE.y
	return spot


static func spec(kind: String) -> Dictionary:
	return SPECS.get(kind, {})


static func max_tier(kind: String) -> int:
	var row: Dictionary = spec(kind)
	var cash: Array = row.get("cash", [])
	return cash.size()


static func cost_cash(kind: String, tier: int) -> int:
	var row: Dictionary = spec(kind)
	var cash: Array = row.get("cash", [])
	if tier < 1 or tier > cash.size():
		return 0
	return int(cash[tier - 1])


static func cost_scrap(kind: String, tier: int) -> int:
	var row: Dictionary = spec(kind)
	var scrap: Array = row.get("scrap", [])
	if tier < 1 or tier > scrap.size():
		return 0
	return int(scrap[tier - 1])


static func tier_stat(kind: String, key: String, tier: int, fallback: float = 0.0) -> float:
	var row: Dictionary = spec(kind)
	var list: Array = row.get(key, [])
	if tier < 1 or tier > list.size():
		return fallback
	return float(list[tier - 1])


# The parts of a base that can be broken. "w0" to "w27" are the sections of the wall, as
# raise_walls counts them, and "b0" to "b7" what stands in the bays.

static func is_part(told: Variant) -> bool:
	if told is not String or (told as String).length() < 2 or not (told as String).substr(1).is_valid_int():
		return false
	var i := int((told as String).substr(1))
	return told == "w%d" % i and i >= 0 and i < SECTIONS or told == "b%d" % i and i >= 0 and i < BAYS


## Where a section of the wall is, on the flat, from the core.
static func section_offset(i: int) -> Vector3:
	return Vector3(-COMPOUND + (i % 7 + 0.5) * COMPOUND * 2.0 / 7.0, 0.0, COMPOUND).rotated(Vector3.UP, i / 7 * PI * 0.5)


## Which way is out there.
static func section_out(i: int) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, i / 7 * PI * 0.5)
