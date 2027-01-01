extends RefCounted
## Which doors stand open in a shared world, and which glass, fences, walls, fuel drums and lamps are
## broken, where tanks of propane stand, and in which rooms somebody has seen to the lights. The world
## server has one of these for whoever comes later, and every game has one for the places that it has
## not built yet. Only what is not as it was built is in here. Places are in world metres.

const OP := "ow_prop"
const ALL := "ow_props"

enum Kind { DOOR, BOARDED, PANE, FENCE, FURNITURE, WALL, DRUM, LAMP, BULB, SWITCH, TANK }
enum State { WHOLE, OPEN_OUT, OPEN_IN, BROKEN }
const ON := State.OPEN_OUT  # A room's lights are on or off, whatever they were when it was built.
const OFF := State.OPEN_IN
const KNOCK := 4  # Not a state: an infected beats at it. Only a world server says so.

const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")

## Seconds that it is remembered. Broken things are whole again after five minutes, see
## no_fake_props.gd, but a wall is not. Drums and lamps take as long as in world_interactive_props.gd.
const LASTS := {Kind.DOOR: 295.0, Kind.BOARDED: 295.0, Kind.PANE: 295.0, Kind.FENCE: 295.0, Kind.FURNITURE: 295.0, Kind.WALL: 7200.0, Kind.DRUM: 118.0, Kind.LAMP: 178.0, Kind.BULB: 295.0, Kind.SWITCH: 295.0, Kind.TANK: 1200.0}
const OPEN_LASTS := 1800.0
const REACH := 95.0  # Metres that somebody can be from what they break: a rocket flies far.
const DOOR_REACH := 45.0  # And from a door that opens.
const A_SECOND := 25.0  # Messages from one player.
const SPARE := 90.0  # A blast in a street of shops takes that many at once.
const MOST := 4000
const A_PACKET := 60

var rows: Dictionary[String, Array] = {}  # Key -> [kind, place, state, when].

var _allowed: Dictionary[int, Array] = {}


## The same for everybody, though each game measures a hair differently.
static func key_of(kind: int, at: Vector3) -> String:
	return "%d %d %d %d" % [kind, floori(at.x * 10.0 + 0.237), floori(at.y + 0.37), floori(at.z * 10.0 + 0.237)]


## The key under which `kept` has it. Two games that are a hair apart may lie on both sides of an edge.
static func key_in(kept: Dictionary, kind: int, at: Vector3) -> String:
	var own := key_of(kind, at)
	if kept.has(own):
		return own
	for x: float in [-0.02, 0.0, 0.02]:
		for z: float in [-0.02, 0.0, 0.02]:
			for y: float in [0.0, -0.05, 0.05]:
				var key := key_of(kind, at + Vector3(x, y, z))
				if kept.has(key):
					return key
	return own


## Where it is, in world metres. Slanted panes all have their place's own middle.
static func spot_of(thing: Node3D, zone: Node3D) -> Vector3:
	if thing.has_method(&"middle"):
		return zone.to_local(thing.middle())
	var at := thing.global_position
	if thing is Pane and thing._shape.shape is ConvexPolygonShape3D:
		var middle := Vector3.ZERO
		for corner: Vector3 in thing._shape.shape.points:
			middle += corner
		at = thing.global_transform * (middle / thing._shape.shape.points.size())
	return zone.to_local(at)


## [kind, place, state] out of a message, or nothing. Only a world server says that something broken
## is whole again, and only then is `mended` set.
static func checked(data: Dictionary, mended := false) -> Array:
	var at: Variant = data.get("p")
	if at is not Array or at.size() != 3 or not at.all(_is_number) or not _is_number(data.get("k")) or not _is_number(data.get("s")):
		return []
	var kind := int(data["k"])
	var state := int(data["s"])
	if not LASTS.has(kind) or state < State.WHOLE or state > State.BROKEN or not _fits(kind, state) and not (mended and state == State.WHOLE):
		return []
	return [kind, Vector3(at[0], at[1], at[2]), state]


static func _fits(kind: int, state: int) -> bool:
	match kind:
		Kind.DOOR, Kind.TANK:  # One that is set down and picked up again leaves nothing.
			return true
		Kind.SWITCH:
			return state == ON or state == OFF
	return state == State.BROKEN


## True if that is news.
func note(kind: int, at: Vector3, state: int, now: float) -> bool:
	var key := key_in(rows, kind, at)
	var was: int = rows[key][2] if rows.has(key) else State.WHOLE
	if was == state:
		return false
	# In the order in which it happened, so that the last word is the last one told.
	rows.erase(key)
	if state != State.WHOLE:
		if rows.size() >= MOST:
			rows.erase(rows.keys()[0])
		rows[key] = [kind, at, state, now]
	return true


## `who` says it, and stands at `here`. True if the others have to hear of it.
func hear(who: int, here: Vector3, data: Dictionary, now: float) -> bool:
	var row := checked(data)
	if row.is_empty() or not _may(who, now):
		return false
	if here.distance_to(row[1]) > (REACH if row[2] == State.BROKEN else DOOR_REACH):
		return false
	return note(row[0], row[1], row[2], now)


func forget(who: int) -> void:
	_allowed.erase(who)


static func is_old(row: Array, now: float) -> bool:
	return now - float(row[3]) > (LASTS[row[0]] if row[2] == State.BROKEN else OPEN_LASTS)


func tidy(now: float) -> void:
	for key: String in rows.keys():
		if is_old(rows[key], now):
			rows.erase(key)


## All of it, for somebody who has just come: [kind, x, y, z, state, seconds ago].
func packets(now: float) -> Array[Dictionary]:
	var told: Array[Dictionary] = []
	for row: Array in rows.values():
		if told.is_empty() or told[-1]["rows"].size() >= A_PACKET:
			told.append({"op": ALL, "t": ALL, "rows": []})
		var at: Vector3 = row[1]
		told[-1]["rows"].append([row[0], snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), row[2], roundi(now - float(row[3]))])
	return told


## The other end of packets().
func take_all(told: Variant, now: float) -> void:
	if told is not Array:
		return
	for row: Variant in (told as Array).slice(0, A_PACKET):
		if row is not Array or row.size() != 6 or not row.all(_is_number):
			continue
		var what := checked({"k": row[0], "p": row.slice(1, 4), "s": row[4]})
		if what:
			note(what[0], what[1], what[2], now - clampf(row[5], 0.0, 1e5))


func _may(who: int, now: float) -> bool:
	var left: Array = _allowed.get(who, [SPARE, now])
	var has := minf(SPARE, float(left[0]) + (now - float(left[1])) * A_SECOND)
	_allowed[who] = [maxf(has - 1.0, 0.0), now]
	return has >= 1.0


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) < 1e8
