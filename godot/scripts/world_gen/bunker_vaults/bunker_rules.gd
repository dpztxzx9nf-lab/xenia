extends RefCounted
## What state each bunker vault is in and what may be done to it. No scene and no player in
## here: whichever game runs the world, or the dedicated server, keeps one of these and sends
## it round, and every other game follows it.

const Sites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")

enum Phase { DARK, POWERED, BREACHING, OPEN, COOLDOWN }

const BREACH := 30.0
const OPEN_FOR := 90.0
const COOLDOWN := 300.0
## A breach gives up once nobody has been inside for this long.
const DESERTED := 8.0
const REACH := 2.3
## Extra reach for someone else's place, which arrives a little late.
const SLACK := 1.6

const HATCH := Vector3(0.0, 1.1, -0.45)
const PANEL := Vector3(2.3, -Sites.DEPTH + 1.3, 34.88)
## [where, facing] of up to three breakers.
const BREAKERS: Array[Array] = [
	[Vector3(3.6, -Sites.DEPTH + 1.4, 16.0), Vector3(0, 0, 1)],
	[Vector3(-5.0, -Sites.DEPTH + 1.4, 31.0), Vector3(1, 0, 0)],
	[Vector3(5.0, -Sites.DEPTH + 1.4, 31.0), Vector3(-1, 0, 0)],
]

signal changed(i: int, what: String, part: int)

## Seconds, so that a check need not wait.
var breach_time := BREACH
var open_time := OPEN_FOR
var cooldown_time := COOLDOWN
var rows: Array[Dictionary] = []


func _init() -> void:
	for site in Sites.SITES:
		rows.append({"phase": Phase.DARK, "left": 0.0, "mask": 0, "hatch": false, "cycle": 0, "infected": int(site["sleepers"]), "empty": 0.0})


static func breaker_count(i: int) -> int:
	return int(Sites.SITES[i]["breakers"])


func flipped(i: int, b: int) -> bool:
	return bool(int(rows[i]["mask"]) >> b & 1)


func flipped_count(i: int) -> int:
	var count := 0
	for b in breaker_count(i):
		count += int(flipped(i, b))
	return count


func powered(i: int) -> bool:
	return int(rows[i]["phase"]) in [Phase.POWERED, Phase.BREACHING, Phase.OPEN]


## The hatch is held open while the vault is being opened, so nobody can shut the infected out.
func hatch_open(i: int) -> bool:
	return bool(rows[i]["hatch"])


# What people do. `at` is in the bunker's own space.

func use(i: int, what: String, part: int, at: Vector3, reach := REACH) -> bool:
	if i < 0 or i >= rows.size() or not at.is_finite():
		return false
	match what:
		"hatch": return at.distance_to(HATCH) <= reach + 0.9 and _use_hatch(i, at)
		"breaker":
			return part >= 0 and part < breaker_count(i) and at.distance_to(BREAKERS[part][0] - Vector3.UP * 1.4) <= reach and _flip(i, part)
		"panel": return at.distance_to(PANEL - Vector3.UP * 1.3) <= reach and _breach(i)
	return false


func _use_hatch(i: int, at: Vector3) -> bool:
	var row := rows[i]
	if row["phase"] == Phase.BREACHING or row["phase"] == Phase.OPEN:
		return false
	# Sealed from the outside only, so that nobody can ever be shut in.
	if row["phase"] == Phase.COOLDOWN and at.z < HATCH.z:
		return false
	row["hatch"] = not row["hatch"]
	changed.emit(i, "hatch", int(row["hatch"]))
	return true


func _flip(i: int, b: int) -> bool:
	var row := rows[i]
	if row["phase"] != Phase.DARK or flipped(i, b):
		return false
	row["mask"] = int(row["mask"]) | 1 << b
	changed.emit(i, "breaker", b)
	if flipped_count(i) >= breaker_count(i):
		_enter(i, Phase.POWERED, 0.0)
	return true


func _breach(i: int) -> bool:
	if rows[i]["phase"] != Phase.POWERED:
		return false
	rows[i]["empty"] = 0.0
	_enter(i, Phase.BREACHING, breach_time)
	return true


func _enter(i: int, phase: Phase, left: float) -> void:
	rows[i]["phase"] = phase
	rows[i]["left"] = left
	if phase == Phase.BREACHING or phase == Phase.OPEN:
		rows[i]["hatch"] = true
	elif phase == Phase.COOLDOWN:
		rows[i]["hatch"] = false
	changed.emit(i, "phase", phase)


## Only where the world is run. `inside` is how many people are in each bunker, and `alive`
## how many of those are on their feet.
func tick(delta: float, inside: PackedInt32Array, alive: PackedInt32Array) -> void:
	for i in rows.size():
		var row := rows[i]
		row["left"] = maxf(0.0, float(row["left"]) - delta)
		match int(row["phase"]):
			Phase.BREACHING:
				row["empty"] = 0.0 if alive[i] > 0 else float(row["empty"]) + delta
				if float(row["empty"]) >= DESERTED:
					changed.emit(i, "deserted", 0)
					_enter(i, Phase.POWERED, 0.0)
				elif float(row["left"]) <= 0.0:
					_enter(i, Phase.OPEN, open_time)
			Phase.OPEN:
				if float(row["left"]) <= 0.0 and inside[i] == 0:
					_enter(i, Phase.COOLDOWN, cooldown_time)
			Phase.COOLDOWN:
				if float(row["left"]) <= 0.0 and inside[i] == 0:
					row["mask"] = 0
					row["cycle"] = int(row["cycle"]) + 1
					row["infected"] = int(Sites.SITES[i]["sleepers"])
					row["hatch"] = false
					_enter(i, Phase.DARK, 0.0)


# Sharing it

func pack() -> Array:
	var sent: Array = []
	for row in rows:
		sent.append([row["phase"], snappedf(row["left"], 0.1), row["mask"], int(row["hatch"]), row["cycle"], row["infected"]])
	return sent


## Take over what somebody else says, and tell of whatever is new in it.
func follow(sent: Variant) -> void:
	if typeof(sent) != TYPE_ARRAY or sent.size() != rows.size():
		return
	for data: Variant in sent:
		if typeof(data) != TYPE_ARRAY or data.size() < 6 or data.any(func(part: Variant) -> bool: return typeof(part) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(part)):
			return
	for i in rows.size():
		var data: Array = sent[i]
		var row := rows[i]
		var phase := clampi(int(data[0]), 0, Phase.COOLDOWN)
		var before := int(row["mask"])
		var hatch := int(data[3]) == 1
		var moved: bool = hatch != row["hatch"]
		row["mask"] = int(data[2]) & (1 << breaker_count(i)) - 1
		row["left"] = clampf(float(data[1]), 0.0, 3600.0)
		row["hatch"] = hatch
		row["cycle"] = int(data[4])
		row["infected"] = clampi(int(data[5]), 0, int(Sites.SITES[i]["sleepers"]))
		for b in breaker_count(i):
			if flipped(i, b) and not bool(before >> b & 1):
				changed.emit(i, "breaker", b)
		if phase != int(row["phase"]):
			row["phase"] = phase
			changed.emit(i, "phase", phase)
		elif moved:
			changed.emit(i, "hatch", int(hatch))


## Between two messages the clocks run on by themselves.
func coast(delta: float) -> void:
	for row in rows:
		row["left"] = maxf(0.0, float(row["left"]) - delta)


# What it is called

func status(i: int) -> String:
	var row := rows[i]
	var left := ceili(float(row["left"]))
	match int(row["phase"]):
		Phase.POWERED: return "VAULT READY"
		Phase.BREACHING: return "BREACHING %ds" % left
		Phase.OPEN: return "VAULT OPEN"
		Phase.COOLDOWN: return "RESETS IN %d:%02d" % [left / 60, left % 60]
	var on := flipped_count(i)
	return "UNPOWERED" if on == 0 else "POWERING %d/%d" % [on, breaker_count(i)]


func tint(i: int) -> Color:
	match int(rows[i]["phase"]):
		Phase.POWERED: return Color("FFC247")
		Phase.BREACHING: return Color("FF6A3D")
		Phase.OPEN: return Color("6BE07F")
		Phase.COOLDOWN: return Color("8FA0B2")
	return Color("F2776B") if flipped_count(i) == 0 else Color("FFA04D")
