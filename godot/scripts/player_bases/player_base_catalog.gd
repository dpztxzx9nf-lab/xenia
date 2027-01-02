extends RefCounted
## Station kinds, bay pads, costs and tier stats for a drop-anywhere player compound.
## Layout is a yard around the Base Core with bays along the walls and a lot in each corner, not a
## voxel grid.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")

const RING := 8  # Bays along the walls, 0 to 7, for workshops.
const PLOTS := 12  # Before them the four corner lots, 8 to 11, for buildings that need more ground.
const BAYS := 16  # And from there on four low plots in the yard, 12 to 15, for what grows.
## Where the bays stand: with their backs along the walls, so the middle stays open as a yard. In the
## order they always had round the core, beginning at the gate, so a base from before keeps its own.
const SPOTS: Array[Vector2] = [
	Vector2(5.2, 10.6), Vector2(10.6, 2.9), Vector2(10.6, -2.9), Vector2(5.2, -10.6),
	Vector2(0, -10.6), Vector2(-5.2, -10.6), Vector2(-10.6, -2.9), Vector2(-10.6, 2.9),
]
const LOT := 10.4  # Each way from the core to the middle of a corner lot.
const LOT_SIZE := 4.9
const PLOT := 5.6  # Each way from the core to the middle of a plot.
const PLOT_SIZE := 2.8
const STATION_REACH := 2.2
const REACH_UP := 2.5  # The pads stand higher or lower than the core on a slope.
const CROWD := 5.0  # Metres that must be clear of infected before anybody repairs or rests.
const COMPOUND := 14.0
const MIN_GAP := 42.0
const BUNK := Vector3(2.4, 0.0, 2.4)
const PAD_UP := 0.12
const BED_SIDE := Vector3(-1.1, 0.0, -0.75)  # Beside the bed, from the middle of a home.
const BUNK_SIDE := Vector3(2.4, 0.1, 3.7)  # Where somebody stands who wakes up in it.
## What the rig holds before it stops, in minutes of running.
const RIG_MINUTES := 15.0
const SEA_CLEAR := 0.65
const SLOPE_MAX := 1.35

const KINDS: Array[String] = ["walls", "home", "generator", "vault", "gunsmith", "armory", "garage", "turret", "tower", "garden", "greenhouse", "water", "bunkhouse"]

const SPECS := {
	"walls": {
		"short": "Wall",
		"title": "PERIMETER WALLS & GATE",
		"blurb": "Locking gate and a solid ring. It takes the beating when infected attack. Thicker plate also muffles the generator.",
		"next": ["Ribbed steel sheets on concrete", "Bolted plate", "Heavy plate with bars and spikes"],
		"bay": false,
		"hardware": [8, 14, 22],
		"scrap": [18, 28, 42],
		"hp": [180.0, 320.0, 520.0],  # Of every section on its own.
	},
	"home": {
		"short": "Home",
		"title": "HOME",
		"blurb": "A house to walk into. Wake up in your own bed, and rest in it to heal.",
		"next": ["A cabin with a bed, a desk to run the base from and a pantry", "Adds a kitchen that cooks hot meals, a fridge and a larger pantry", "Adds an armor stand and a roof terrace to fight from"],
		"bay": true,
		"lot": true,
		"hardware": [15, 42, 90],
		"scrap": [30, 60, 110],
	},
	"generator": {
		"short": "Generator",
		"title": "POWER GENERATOR / TYCOON RIG",
		"blurb": "Powers turrets and lights, and fills with hardware and scrap while you play. Each tier is louder, and infected hear it from further off.",
		"next": ["Runs the lights and one turret", "Earns more and runs two turrets", "Earns the most and runs three turrets"],
		"bay": true,
		"hardware": [12, 20, 32],
		"scrap": [30, 44, 64],
		"hardware_min": [1.0, 2.0, 3.5],  # A minute.
		"scrap_min": [3, 6, 10],
	},
	"turret": {
		"short": "Turret",
		"title": "AUTO-TURRET NEST",
		"blurb": "Shoots infected that come near. Each tier of the generator runs one turret.",
		"next": ["A gun on a mast over the roofs", "Twin barrels that reach further", "Armored, with the longest reach"],
		"bay": true,
		"most": 3,
		"hardware": [15, 24, 36],
		"scrap": [24, 38, 56],
		"damage": [1.4, 2.2, 3.4],
		"range": [18.0, 24.0, 30.0],
		"period": [0.55, 0.42, 0.32],
	},
	"gunsmith": {
		"short": "Gunsmith Bay",
		"title": "GUNSMITH BAY",
		"blurb": "A physical bench at the compound for the gun in hand.",
		"next": ["A bench for the gun in your hand", "A closed workshop with a press", "The full workshop"],
		"bay": true,
		"hardware": [10, 17, 26],
		"scrap": [20, 32, 48],
	},
	"vault": {
		"short": "Vault",
		"title": "STORAGE VAULT",
		"blurb": "Keeps hardware, scrap and what you trade with at your base, so it is not on you when you die.",
		"next": ["A safe under a roof", "A bigger safe behind concrete", "The biggest safe in its own bunker"],
		"bay": true,
		"hardware": [9, 15, 23],
		"scrap": [22, 34, 50],
		"room": [800, 2000, 5000],  # Scrap.
		"shelf": [80, 200, 500],  # Hardware.
	},
	"garage": {
		"short": "Garage",
		"title": "VEHICLE GARAGE PAD",
		"blurb": "Repair and refuel a vehicle parked on the pad.",
		"next": ["A pad with fuel and tools", "Walls and faster repairs", "A full garage, fastest repairs"],
		"bay": true,
		"hardware": [11, 18, 28],
		"scrap": [28, 40, 60],
		"mend": [18.0, 28.0, 42.0],
		"fuel": [22.0, 34.0, 50.0],
	},
	"armory": {
		"short": "Ammo Bench",
		"title": "AMMO BENCH",
		"blurb": "Presses scrap into rounds for the gun in your hand.",
		"next": ["Two magazines at a time", "Three magazines at a time", "Four magazines at a time"],
		"bay": true,
		"hardware": [11, 18, 28],
		"scrap": [22, 34, 52],
		"mags": [2, 3, 4],
		"press": [10, 13, 16],  # Scrap for that many magazines.
	},
	"tower": {
		"short": "Watchtower",
		"title": "WATCHTOWER",
		"blurb": "Climb it and shoot over the wall.",
		"next": ["An open deck with a rail", "Higher, with a roof and a searchlight that follows infected", "The highest, with armor plate all round"],
		"bay": true,
		"lot": true,
		"most": 3,
		"hardware": [12, 22, 36],
		"scrap": [30, 46, 70],
		"deck": [3.4, 4.3, 5.2],  # Metres over its footing.
	},
	"garden": {
		"short": "Garden",
		"title": "GARDEN",
		"blurb": "Grow potatoes, corn, tomatoes, berries and greens. Every crop has its season. Cover the beds before the frost.",
		"next": ["Two beds", "Four beds", "Drip lines that water it from your rain barrels"],
		"bay": true,
		"plot": true,
		"most": 4,
		"hardware": [4, 9, 16],
		"scrap": [10, 18, 32],
	},
	"greenhouse": {
		"short": "Greenhouse",
		"title": "GREENHOUSE",
		"blurb": "Grows much faster and needs less water. With the generator on it is heated, so it grows all winter.",
		"next": ["Two beds under glass", "Four beds", "Drip lines that water it from your rain barrels"],
		"bay": true,
		"plot": true,
		"most": 2,
		"hardware": [12, 20, 30],
		"scrap": [24, 36, 52],
	},
	"water": {
		"short": "Rain Barrels",
		"title": "RAIN BARRELS",
		"blurb": "Water for you, your garden and your dogs. Dogs eat and drink from the bowls beside it.",
		"next": ["Catches rain, holds 12 drinks", "Holds 24 drinks", "A well pump, so it never stays empty"],
		"bay": true,
		"plot": true,
		"hardware": [5, 10, 18],
		"scrap": [14, 24, 40],
	},
	"bunkhouse": {
		"short": "Bunkhouse",
		"title": "BUNKHOUSE",
		"blurb": "Beds for the survivors you bring home. Without one there is only room for one, on a bedroll in the yard.",
		"next": ["Two beds", "Four beds", "Six beds"],
		"bay": true,
		"lot": true,
		"hardware": [14, 26, 42],
		"scrap": [40, 60, 90],
		"beds": [2, 4, 6],
	},
}

## What goes round the base instead of into a bay. Nobody sells it: it takes nights that were held to
## know how, `nights` says how many for each tier. See base_siege.gd.
const WORKS := {
	"wire": {
		"short": "Wire",
		"title": "RAZOR WIRE",
		"blurb": "Coils of wire outside the wall. They slow the infected down and cut them. The way to the gate stays clear.",
		"next": ["One row of coils", "Two rows, one on top of the other"],
		"nights": [1, 4],
		"hardware": [14, 26],
		"scrap": [60, 110],
	},
	"siren": {
		"short": "Siren",
		"title": "SIREN MAST",
		"blurb": "Gives the warning two minutes sooner, and wails across the land when they come.",
		"next": ["A horn on a mast at the back wall"],
		"nights": [2],
		"hardware": [22],
		"scrap": [80],
	},
	"walk": {
		"short": "Walkway",
		"title": "WALKWAY",
		"blurb": "Planks along the inside of the wall, with ladders up. Shoot over the edge standing, and duck behind it. Where the wall goes down, they go with it.",
		"next": ["All the way round, but for the gate"],
		"nights": [1],
		"hardware": [18],
		"scrap": [70],
	},
	"gun": {
		"short": "Wall Gun",
		"title": "WALL GUN",
		"blurb": "A heavy machine gun over the wall. It covers one side only, and whoever works it cannot see behind. When its belts are used up it takes scrap.",
		"next": ["Beside the gate. Needs the walkway", "A second one over the back wall"],
		"nights": [4, 8],
		"hardware": [38, 56],
		"scrap": [160, 240],
	},
	"floods": {
		"short": "Floodlights",
		"title": "FLOODLIGHTS",
		"blurb": "A light on a pole on each side. One shines at a time, and those of a horde who hang back come to where it shines. So you choose where to fight them.",
		"next": ["Switch one on at its pole. Needs power"],
		"nights": [3],
		"hardware": [24],
		"scrap": [90],
	},
	"trench": {
		"short": "Fire Trench",
		"title": "FIRE TRENCH",
		"blurb": "A trench of fuel outside the wire. Light one side of it from the lever inside the wall, and whoever comes through burns.",
		"next": ["Burns for 18 seconds, then has to fill up again"],
		"nights": [5],
		"hardware": [32],
		"scrap": [140],
	},
}
const WIRE_GAP := 4.1  # Metres to either side of the gate that stay clear.
const WIRE_OUT := 2.4  # Metres from the middle of the wall to the middle of the wire.
const MAST := Vector3(2.6, 0.0, -12.7)

## What a station takes before it stops working, by tier. It never takes more than that: nothing
## that was built is ever lost, only out of order until somebody repairs it.
const STATION_HP: Array[float] = [140.0, 220.0, 320.0]
## How much of a bite that is meant for a person a wall or a machine feels.
const BITE := 0.3
## What repairs cost, against the price of the tier that stands there.
const MEND := 0.5
## Shoring up a section from inside while they are at it: how much of its wear that takes away, and what
## it costs in scrap.
const BRACES := 22.0
const BRACE_SCRAP := 5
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
	if i >= PLOTS:
		return Vector3(-PLOT if i % 2 else PLOT, 0.0, PLOT if i < PLOTS + 2 else -PLOT)
	if i >= RING:
		return Vector3(LOT if i % 2 else -LOT, 0.0, -LOT if i < RING + 2 else LOT)
	return Vector3(SPOTS[i].x, 0.0, SPOTS[i].y)


## Everything looks into the yard, square to the wall behind it, but for the guns, which look out.
static func bay_turn(i: int) -> float:
	if i >= PLOTS:
		return PI if i < PLOTS + 2 else 0.0
	if i >= RING:
		return 0.0 if i < RING + 2 else PI
	if absf(SPOTS[i].x) > absf(SPOTS[i].y):
		return -signf(SPOTS[i].x) * PI * 0.5
	return PI if SPOTS[i].y > 0.0 else 0.0


## Which stations a bay has room for.
static func fits(kind: String, i: int) -> bool:
	if i < 0 or i >= BAYS or not bool(spec(kind).get("bay", false)):
		return false
	return bool(spec(kind).get("plot", false)) if i >= PLOTS else is_lot(i) == bool(spec(kind).get("lot", false))


## Whether a bay is one of the corners.
static func is_lot(i: int) -> bool:
	return i >= RING and i < PLOTS


## Whether what stands elsewhere leaves no room here: nothing grows where a garage lets vehicles in.
## `bays` is as it is saved and told.
static func hindered(kind: String, i: int, bays: Dictionary) -> bool:
	for pair: Array in [[0, 12], [3, 14], [5, 15]]:
		if i == pair[1] and String((bays.get(str(pair[0]), {}) as Dictionary).get("kind", "")) == "garage":
			return true
		if i == pair[0] and kind == "garage" and bays.has(str(pair[1])):
			return true
	return false


## The bays to try for a kind, best first.
static func order_for(kind: String) -> Array:
	return range(PLOTS, BAYS) + range(RING) if spec(kind).get("plot", false) else range(BAYS)


## How many of a kind one base may have.
static func most_of(kind: String) -> int:
	return int(spec(kind).get("most", 1))


## Half of the ground that a station covers, for telling who stands in the way of it.
static func footprint(kind: String) -> Vector2:
	match kind:
		"home", "bunkhouse":
			return Vector2.ONE * LOT_SIZE * 0.5
		"tower":
			return Vector2(1.8, 1.8)
		"garage":
			return Vector2(2.4, 2.8)
		"turret":
			return Vector2(1.3, 1.3)
		"garden", "greenhouse", "water":
			return Vector2.ONE * PLOT_SIZE * 0.5
	return Vector2(1.8, 1.8)


## Where the ground carries a pad: what a bay is measured by.
static func pad_half(kind: String, i: int) -> Vector2:
	if kind == "garage":
		return Vector2(2.2, 2.6)
	return Vector2.ONE * (PLOT_SIZE * 0.5 if i >= PLOTS else LOT_SIZE * 0.5 if i >= RING else 1.6)


## The bay that has the home, or -1. `bays` is as it is saved and told: "0" -> {kind, tier}.
static func home_of(bays: Dictionary) -> int:
	for i in range(RING, PLOTS):
		if String((bays.get(str(i), {}) as Dictionary).get("kind", "")) == "home":
			return i
	return -1


## Where somebody stands who wakes up in the base at `at`: beside the bed in its home, or else
## beside the cot in the yard.
static func bunk_stand(at: Vector3, yaw: float, bays := {}) -> Vector3:
	var home := home_of(bays)
	if home >= 0:
		var inside := bay_offset(home) + BED_SIDE.rotated(Vector3.UP, bay_turn(home))
		inside.y = Ground.new(Places.field(), at, yaw).span(bay_offset(home), pad_half("home", home), bay_turn(home)).y + PAD_UP + 0.1
		return at + inside.rotated(Vector3.UP, yaw)
	var spot := at + BUNK_SIDE.rotated(Vector3.UP, yaw)
	spot.y = Places.height_at(spot.x, spot.z) + BUNK_SIDE.y
	return spot


static func spec(kind: String) -> Dictionary:
	return SPECS.get(kind, WORKS.get(kind, {}))


static func max_tier(kind: String) -> int:
	var row: Dictionary = spec(kind)
	var hardware: Array = row.get("hardware", [])
	return hardware.size()


static func cost_hardware(kind: String, tier: int) -> int:
	var row: Dictionary = spec(kind)
	var hardware: Array = row.get("hardware", [])
	if tier < 1 or tier > hardware.size():
		return 0
	return int(hardware[tier - 1])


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
# raise_walls counts them, and "b0" to "b15" what stands in the bays.

static func is_part(told: Variant) -> bool:
	if told is not String or (told as String).length() < 2 or not (told as String).substr(1).is_valid_int():
		return false
	var i := int((told as String).substr(1))
	return told == "w%d" % i and i >= 0 and i < SECTIONS or told == "b%d" % i and i >= 0 and i < BAYS or told == "y%d" % i and i >= 0 and i < 36


## Where a section of the wall is, on the flat, from the core.
static func section_offset(i: int) -> Vector3:
	return Vector3(-COMPOUND + (i % 7 + 0.5) * COMPOUND * 2.0 / 7.0, 0.0, COMPOUND).rotated(Vector3.UP, i / 7 * PI * 0.5)


## Which way is out there.
static func section_out(i: int) -> Vector3:
	return Vector3.BACK.rotated(Vector3.UP, i / 7 * PI * 0.5)
