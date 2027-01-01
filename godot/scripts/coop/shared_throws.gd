extends RefCounted
## What a player throws and sets alight, told to everybody nearby, so that they see and hear it too.
## The thrower's own game reckons what it does to infected, walls and vehicles. The others only show
## it (see throwables/friends_throws.gd). Only a grass fire burns whoever stands in it, everywhere.
##
## A throw is told when it leaves the hand, and again where it broke, stuck or went off. Its path in
## between is worked out by each game for itself. BOLT is lightning, which no hand throws: of those who
## stand together one game says where it strikes, see storm_hazards/storm_hazard_manager.gd. Places are world metres of WorldNet.

const OP := "ow_throw"
const FIRES := "ow_fires"
enum What { FRAG, BOTTLE, CHARGE, WIRE, BURST, BROKE, STUCK, BLAST, TRIPPED, ROCK, CAN, NOISEMAKER, SMOKE, SMOKED, BOLT, KINDLED }
## Those that leave a hand. The rest happens where the thing has got to.
const FROM_HAND: Array[int] = [What.FRAG, What.BOTTLE, What.CHARGE, What.WIRE, What.ROCK, What.CAN, What.NOISEMAKER, What.SMOKE]
## What is thrown to draw the infected away, by the names of stealth_decoy_body.gd. That they hear it comes as a noise.
const DECOYS: Dictionary[int, String] = { What.ROCK: "rock", What.CAN: "can", What.NOISEMAKER: "noisemaker" }

const ARM := 8.0  # Metres from the thrower's middle to where a throw may begin.
const FASTEST := 34.0
const FAR := 400.0  # C4 goes off however far away its owner is by then.
const FIRE_FAR := 160.0
const SHOWN := 240.0  # Whoever is further from it than this is not told.
const MOST_CELLS := 12  # Squares of grass in one message.
const LONGEST := 40.0  # Seconds that one of them burns.
const A_SECOND := 8.0  # Messages from one player.
const SPARE := 16.0

var _allowed: Dictionary[int, Array] = {}  # Player -> [messages left, when that was].


## What `data` says in clean words, or nothing if it cannot be. `body` is where the thrower stands.
static func checked(data: Dictionary, body: Vector3) -> Dictionary:
	if not ["w", "n"].all(func(key: String) -> bool: return _is_number(data.get(key))) or not _is_place(data.get("p")) or not _is_place(data.get("v")):
		return {}
	var what := int(data["w"])
	if what < 0 or what >= What.size():
		return {}
	var at := WorldNet.vec3(data["p"])
	if at.distance_to(body) > (ARM if what in FROM_HAND else FAR):
		return {}
	return {"w": what, "n": posmod(int(data["n"]), 1 << 24), "p": WorldNet.pack_vec3(at), "v": WorldNet.pack_vec3(WorldNet.vec3(data["v"]).limit_length(FASTEST))}


## The squares of grass that caught fire: [across, along, height, seconds, how strongly] each, in the
## squares of fire_grid/fire_spread_manager.gd. `body` is a place in the zone here.
static func checked_fires(rows: Variant, body: Vector3, size: float) -> Array:
	var good: Array = []
	if rows is not Array:
		return good
	for row: Variant in rows.slice(0, MOST_CELLS):
		if row is not Array or row.size() != 5 or not row.all(_is_number):
			continue
		var at := Vector3(float(row[0]) * size, row[2], float(row[1]) * size)
		if at.distance_to(body) <= FIRE_FAR:
			good.append([int(row[0]), int(row[1]), snappedf(row[2], 0.01), clampf(row[3], 0.5, LONGEST), clampf(row[4], 0.05, 1.5)])
	return good


## Whether this player may say one more thing now.
func may(who: int) -> bool:
	var time := Time.get_ticks_msec() * 0.001
	var left: Array = _allowed.get(who, [SPARE, time])
	var now := minf(SPARE, float(left[0]) + (time - float(left[1])) * A_SECOND)
	_allowed[who] = [maxf(now - 1.0, 0.0), time]
	return now >= 1.0


func forget(who: int) -> void:
	_allowed.erase(who)


static func _is_place(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(_is_number)


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)
