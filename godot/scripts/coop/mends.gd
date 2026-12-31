extends RefCounted
## Healing and armor in the shared world. The server keeps everybody's health and armor, but what
## heals is found and used in each player's own game. So that game says what it did, at once and
## with a number on it, and shows it meanwhile. The server adds it up, within reason, and names the
## last number it has counted in all it says about health.

const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const EVERY := 0.1  # Seconds. What heals bit by bit is told in lumps.
const BLED := 0.8  # Health. A wound that is all there is to tell waits until it has cost this much.
const BLED_LATELY := 2.0
const BASE := 100.0
const MOST := 145.0  # With every skill and a hearty stew.
const PLATES := 100.0
## The most that counts at once, and what comes back every second.
const HEALS := [300.0, 12.0]
const ARMORS := [300.0, 10.0]

var player: CharacterBody3D
var send: Callable
var _n := 0
var _sent: Array[Array] = []  # [number, health, armor] not counted there yet
var _health := 0.0
var _armor := 0.0
var _bled := 0.0
var _most := BASE
var _wait := 0.0


func setup(of: CharacterBody3D, by: Callable) -> void:
	player = of
	send = by
	player.mended.connect(_note)
	player.bled.connect(_bleed)


## A server that has just let this player in knows nothing yet.
func start() -> void:
	forget()
	_most = BASE
	_armor = player.armor


## Whoever goes down loses it all.
func forget() -> void:
	_sent.clear()
	_health = 0.0
	_armor = 0.0
	_bled = 0.0


func _bleed(health: float) -> void:
	if not player.in_match:
		_bled += health


func _note(health: float, armor: float) -> void:
	if player.in_match:
		return  # A match has its own health and armor, and gives back what there was before.
	_health += health
	_armor += armor


func tick(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or player.in_match:
		return
	var most: float = clampf(player.max_health, BASE, MOST)
	if _health == 0.0 and _armor == 0.0 and most == _most and _bled < (BLED if player.health > 0.0 else 0.001):
		return
	_wait = EVERY
	_n += 1
	send.call({"op": "mend", "n": _n, "hp": _health, "ar": _armor, "most": most, "bled": _bled})
	# Room for more health comes filled, there as here.
	_sent.append([_n, _health + maxf(0.0, most - _most) - _bled, _armor])
	_most = most
	_health = 0.0
	_armor = 0.0
	_bled = 0.0


## Whether blood is still coming, going by what was told in the last moments.
static func is_bleeding(rec: Dictionary, clock: float) -> bool:
	return clock - float(rec.get("bled_at", -INF)) < BLED_LATELY


## What the server says of this player, with what it has not counted yet. {} from one that does not
## count at all.
func follow(told: Dictionary) -> Dictionary:
	if not told.has("mn"):
		return {}
	var known := int(told["mn"])
	_sent = _sent.filter(func(row: Array) -> bool: return row[0] > known)
	var health := _health - _bled + maxf(0.0, clampf(player.max_health, BASE, MOST) - _most)
	var armor := _armor
	for row in _sent:
		health += row[1]
		armor += row[2]
	return {"health": health, "armor": clampf(float(told.get("ar", 0.0)) + armor, 0.0, PLATES)}


# On the server

static func full(rec: Dictionary) -> float:
	return rec.get("most", BASE)


static func told_by(rec: Dictionary) -> Dictionary:
	return {"mn": rec.get("mends", 0), "ar": snappedf(rec.get("armor", 0.0), 0.1)}


static func count(rec: Dictionary, data: Dictionary, clock: float) -> void:
	for key: String in ["n", "hp", "ar", "most"]:
		if not ClanPass.number(data.get(key)):
			return
	if int(data["n"]) <= int(rec.get("mends", 0)):
		return
	rec["mends"] = int(data["n"])
	var most := clampf(float(data["most"]), BASE, MOST)
	var more := maxf(0.0, most - full(rec))
	rec["most"] = most
	if rec.get("downed", false):
		return
	# Growing room is healing as well, or it could be had again and again.
	var health := float(data["hp"])
	health = _allow(rec, "heals", maxf(health, 0.0) + more, HEALS, clock) + minf(health, 0.0)
	var armor := float(data["ar"])
	armor = _allow(rec, "armors", maxf(armor, 0.0), ARMORS, clock) + minf(armor, 0.0)
	var had := float(rec["health"])
	rec["health"] = clampf(had + health, minf(had, 1.0), most)
	# Blood is the one thing here that can put somebody down.
	if ClanPass.number(data.get("bled")):
		if float(data["bled"]) > 0.0:
			rec["bled_at"] = clock
		rec["health"] = maxf(0.0, float(rec["health"]) - maxf(0.0, float(data["bled"])))
	rec["armor"] = clampf(float(rec.get("armor", 0.0)) + armor, 0.0, PLATES)


static func _allow(rec: Dictionary, key: String, amount: float, plan: Array, clock: float) -> float:
	var had: Array = rec.get(key, [plan[0], clock])
	var left := minf(float(had[0]) + (clock - float(had[1])) * float(plan[1]), plan[0])
	var given := minf(amount, maxf(left, 0.0))
	rec[key] = [left - given, clock]
	return given
