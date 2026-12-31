extends Node3D
## The five clan outposts of a shared world, for the server that runs its infected. Each player's own
## game keeps what they hold there, see clan_bases.gd, and says it here. The others are told, and
## the infected hear the engine and see the lights as they do in a game of one's own. The generator
## they beat down here is the one that everybody has.
##
## Several may hold the same outpost, each in their own game. It has power as long as one of them
## has thrown its breaker.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Terminal := preload("res://scripts/world_gen/clan_base_terminal.gd")
const Generator := preload("res://scripts/world_gen/clan_base_generator.gd")
const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Foundry := preload("res://scripts/world_gen/base_foundry.gd")
const Kind := WorldStimuli.Kind

const HELD := "ow_bases"  # What somebody holds: [outpost, tag, colour, power, quiet].
const FIRES := "ow_foundry"  # What their foundries look like: [outpost, tier, burning].
const FLIP := "ow_base_flip"  # A breaker of somebody else is thrown.
const REACH := Bases.REACH + 3.0
const AGAIN := 0.5  # Seconds between two throws of one breaker.

var zone: Node3D
var tell: Callable  # Takes a message, and whom it is for: 0 is everybody.
var engines: Array[Generator] = []

var _held: Dictionary[int, Array] = {}  # Player -> rows.
var _fires: Dictionary[int, Array] = {}
var _frames: Array[Transform3D] = []
var _lamps: Array[Array] = []  # The floodlights of each,
var _hearths: Array[Node3D] = []  # and where its foundry burns.
var _thrown: Array[float] = []
var _pulse := 0.0


func setup(ground: Node3D, frames: Array[Transform3D], say: Callable) -> void:
	name = "OutpostDesk"
	zone = ground
	tell = say
	_frames = frames


func _ready() -> void:
	global_transform = zone.global_transform
	for i in _frames.size():
		var engine := Generator.new()
		engine.transform = _frames[i] * Transform3D(Basis(Vector3.UP, PI * 0.5), Sites.GENERATOR)
		add_child(engine)
		engine.tripped.connect(_trip.bind(i))
		engines.append(engine)
		_lamps.append(Sites.FLOODS.map(func(spot: Vector2) -> Node3D: return _mark(_frames[i] * Vector3(spot.x, 0, spot.y))))
		_hearths.append(_mark(_frames[i] * (Foundry.SPOT + Vector3.UP)))
		_thrown.append(-INF)


func _mark(at: Vector3) -> Node3D:
	var mark := Node3D.new()
	mark.position = at
	add_child(mark)
	return mark


## Only what makes sense of what somebody says they hold, or null if none of it does.
static func holdings(said: Variant) -> Variant:
	if said is not Array:
		return null
	var rows := []
	for row: Variant in (said as Array).slice(0, Sites.SITES.size()):
		if row is not Array or row.size() < 4 or row[1] is not String or not [row[0], row[2], row[3]].all(_is_number):
			continue
		var i := int(row[0])
		var tag := Terminal.clean_tag(row[1])
		if i < 0 or i >= Sites.SITES.size() or tag == "" or rows.any(func(other: Array) -> bool: return other[0] == i):
			continue
		rows.append([i, tag, clampi(int(row[2]), 0, 63), int(int(row[3]) == 1), int(row.size() > 4 and _is_number(row[4]) and int(row[4]) == 1)])
	return rows


static func fires(said: Variant) -> Variant:
	if said is not Array:
		return null
	var rows := []
	for row: Variant in (said as Array).slice(0, Sites.SITES.size()):
		if row is Array and row.size() >= 3 and row.slice(0, 3).all(_is_number) and int(row[0]) >= 0 and int(row[0]) < Sites.SITES.size():
			rows.append([int(row[0]), clampi(int(row[1]), 1, Foundry.TIERS.size()), int(int(row[2]) == 1)])
	return rows


## `who` stands at `here`, in world metres.
func hear(who: int, here: Vector3, data: Dictionary) -> void:
	match data.get("op"):
		HELD:
			var rows: Variant = holdings(data.get("b"))
			if rows == null or rows == _held.get(who, []):
				return
			_held[who] = rows
			_settle()
			tell.call(_held_by(who), 0)
		FIRES:
			var rows: Variant = fires(data.get("f"))
			if rows == null or rows == _fires.get(who, []):
				return
			_fires[who] = rows
			tell.call(_fires_of(who), 0)
		FLIP:
			if _is_number(data.get("i")) and data.get("on") is bool and not _flip(int(data["i"]), data["on"], here):
				# So that it does not stay thrown for them alone.
				for other in _held:
					if other != who:
						tell.call(_held_by(other), who)


# Somebody throws a breaker that is not theirs. Whoever holds it is told, as their game keeps it.
func _flip(i: int, on: bool, here: Vector3) -> bool:
	if i < 0 or i >= _frames.size():
		return false
	# Or their car has gone into the generator.
	var rammed := not on and here.distance_to(_frames[i] * Sites.GENERATOR) < REACH
	var now := WorldStimuli.now()
	if not rammed and here.distance_to(_frames[i] * Sites.BREAKER) > REACH or now - _thrown[i] < AGAIN:
		return false
	_thrown[i] = now
	_throw(i, on, "trip" if rammed and here.distance_to(_frames[i] * Sites.BREAKER) > REACH else "")
	return true


func _trip(i: int) -> void:
	_throw(i, false, "trip")


func _throw(i: int, on: bool, why: String) -> void:
	for who: int in _held:
		for row: Array in _held[who]:
			if row[0] != i or bool(row[3]) == on:
				continue
			row[3] = int(on)
			tell.call({"op": FLIP, "id": 0, "i": i, "on": on, "why": why}, who)
			tell.call(_held_by(who), 0)
			if on:
				break  # One is enough for light.
		if on and powered(i):
			break
	_settle()


func powered(i: int) -> bool:
	return _any(i, func(row: Array) -> bool: return row[3] == 1)


func _any(i: int, what: Callable) -> bool:
	return _held.values().any(func(rows: Array) -> bool: return rows.any(func(row: Array) -> bool: return row[0] == i and what.call(row)))


func _settle() -> void:
	for i in engines.size():
		var on := _any(i, func(row: Array) -> bool: return row[3] == 1 and row[4] == 0)
		if engines[i].running != on:  # Or it would be mended each time.
			engines[i].run(on)


func _held_by(who: int) -> Dictionary:
	return {"op": HELD, "id": who, "b": _held[who]}


func _fires_of(who: int) -> Dictionary:
	return {"op": FIRES, "id": who, "f": _fires[who]}


## All of it, for somebody who has just come.
func packets(but: int) -> Array[Dictionary]:
	var told: Array[Dictionary] = []
	for who in _held:
		if who != but:
			told.append(_held_by(who))
	for who in _fires:
		if who != but:
			told.append(_fires_of(who))
	return told


## The games drop what somebody holds as they hear that they are gone.
func forget(who: int) -> void:
	_held.erase(who)
	_fires.erase(who)
	_settle()


## What each outpost gives off, as clan_bases.gd has it. `people` are places in world metres.
func tick(people: Array) -> void:
	if WorldStimuli.now() < _pulse:
		return
	_pulse = WorldStimuli.now() + Bases.PULSE
	for i in _frames.size():
		if not powered(i) or not people.any(func(spot: Vector3) -> bool: return spot.distance_to(_frames[i].origin) < Bases.HEEDED):
			continue
		var engine := engines[i]
		var middle := engine.global_position
		for lamp: Node3D in _lamps[i]:
			var glow := WorldStimuli.sound(Kind.GLOW, lamp.global_position, Bases.FLOOD_GLOW, lamp)
			if glow and engine.running and lamp.global_position.distance_to(middle) < Bases.BESIDE_POWER:
				glow.goal = middle
		if engine.running:
			WorldStimuli.sound(Kind.HUM, middle, Bases.GENERATOR_HUM, engine)
		for rows: Array in _fires.values():
			for row: Array in rows:
				if row[0] == i and row[2] == 1:
					var hearth := _hearths[i]
					WorldStimuli.sound(Kind.HUM, hearth.global_position, Foundry.TIERS[row[1] - 1]["hum"], hearth)
					WorldStimuli.sound(Kind.GLOW, hearth.global_position, Foundry.TIERS[row[1] - 1]["glow"], hearth)


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) < 1e8
