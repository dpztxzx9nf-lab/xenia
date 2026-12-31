extends RefCounted
## What the infected of a shared world hear and see of what players do there. Whoever runs them does
## not see a player's bottle land or their flare burn, so each game tells it, and it is a noise there
## like any other. Shots and footsteps are not in here: those are known from the players themselves.
##
## A game has one of these to send(), and whoever runs the zombies one to take(). Places are in
## world metres, as nearly everywhere in the messages.

const OP := "ow_noise"
## Kind of noise -> how far one may carry at most, whatever a game says.
const SHARED := {
	WorldStimuli.Kind.HORN: 90.0, WorldStimuli.Kind.CRASH: 170.0, WorldStimuli.Kind.DECOY: 60.0,
	WorldStimuli.Kind.FLARE: 60.0, WorldStimuli.Kind.BREAKER: 130.0, WorldStimuli.Kind.KLAXON: 110.0,
}
const NEAR := 85.0  # Metres. What is further from a player than this is not their doing.
const AGAIN := 0.4  # Seconds until the same kind of noise is told again, unless it is a louder one.
const BURNS_AGAIN := 1.5  # And something that burns.
const LONGEST := 45.0  # Seconds.
const MOST := 6  # Things of one player that burn at once.
const A_SECOND := 8.0  # Messages from one player.
const SPARE := 16.0

var zone: Node3D

var _told: Dictionary[int, Array] = {}  # What it was -> [when, how loud, where].
var _burning: Dictionary[int, Array] = {}  # Player -> what they have burning.
var _allowed: Dictionary[int, Array] = {}  # Player -> [messages left, when that was].


func _init(ground: Node3D) -> void:
	zone = ground


# In the game of whoever made it

## `id` is 0 for a noise, and otherwise the thing that burns, for `seconds` more.
func send(kind: int, at: Vector3, radius: float, seconds: float, id: int, me: Node3D) -> void:
	if not SHARED.has(kind) or me == null or me.global_position.distance_to(at) > NEAR:
		return
	var time := WorldStimuli.now()
	var key := id if id else kind
	var last: Array = _told.get(key, [-INF, 0.0, Vector3.INF])
	if time - float(last[0]) < (BURNS_AGAIN if id else AGAIN) and radius <= float(last[1]) + 1.0 and (id == 0 or at.distance_to(last[2]) < 2.0):
		return
	if _told.size() > 64:
		_told.clear()
	_told[key] = [time, radius, at]
	var spot := zone.to_local(at)
	Net.send({"t": OP, "k": kind, "p": [snappedf(spot.x, 0.1), snappedf(spot.y, 0.1), snappedf(spot.z, 0.1)], "r": snappedf(radius, 0.5), "s": snappedf(minf(seconds, LONGEST), 0.1), "n": posmod(id, 1 << 24)})


# Where the zombies are run

## `who` said it, and stands at `body`. False if it was refused.
func take(who: int, body: Node3D, data: Dictionary) -> bool:
	var row: Variant = data.get("p")
	if row is not Array or row.size() != 3 or not row.all(_is_number) or not ["k", "r", "s", "n"].all(func(key: String) -> bool: return _is_number(data.get(key))):
		return false
	var kind := int(data["k"])
	if not SHARED.has(kind) or not _may(who):
		return false
	var at := zone.to_global(Vector3(row[0], row[1], row[2]))
	if body == null or body.global_position.distance_to(at) > NEAR + 15.0:
		return false
	var radius := clampf(float(data["r"]), 0.0, SHARED[kind])
	if int(data["n"]) != 0:
		var seconds := clampf(float(data["s"]), 0.1, LONGEST)
		WorldStimuli.lure(-(who * MOST + _place_of(who, int(data["n"]), seconds) + 1), at, radius, seconds)
	else:
		WorldStimuli.sound(kind, at, radius)
	return true


# Which of a player's few places this one burns in. The one that has been told of least recently
# gives way, once all of them are taken.
func _place_of(who: int, id: int, seconds: float) -> int:
	var time := WorldStimuli.now()
	var burning: Array = _burning.get_or_add(who, [])
	if burning.is_empty():
		for i in MOST:
			burning.append([0, -INF, -INF])  # What burns there, until when, and when that was told.
	var best := 0
	for i in MOST:
		if burning[i][0] == id:
			best = i
			break
		var free: bool = burning[i][1] < time
		var best_free: bool = burning[best][1] < time
		if free and not best_free or free == best_free and burning[i][2] < burning[best][2]:
			best = i
	burning[best] = [id, time + seconds, time]
	return best


func forget(who: int) -> void:
	for i in (_burning.get(who, []) as Array).size():
		WorldStimuli.drop_lure(-(who * MOST + i + 1))
	_burning.erase(who)
	_allowed.erase(who)


func _may(who: int) -> bool:
	var time := WorldStimuli.now()
	var left: Array = _allowed.get(who, [SPARE, time])
	var now := minf(SPARE, float(left[0]) + (time - float(left[1])) * A_SECOND)
	_allowed[who] = [maxf(now - 1.0, 0.0), time]
	return now >= 1.0


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) < 1e8
