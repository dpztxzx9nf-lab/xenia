extends Node3D
## The doors, boarded doors and panes of a shared world, for the server that runs its infected. In
## the games they stand there to be looked at, see no_fake_props.gd. Here they only stop whoever has
## to beat them down first, and stand as open or broken as the players have left them.

const Desk := preload("res://scripts/coop/prop_desk.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Boarded := preload("res://scripts/world_gen/no_fake_props/boarded_door.gd")
const Pane := preload("res://scripts/world_gen/no_fake_props/glass_pane.gd")
const Props := preload("res://scripts/world_gen/no_fake_props/no_fake_props.gd")

const EVERY := 0.1
const BUILD_EACH := 4  # In one go, so that a new place never costs the server a slow tick.
const CLEAR := 62.0  # Metres. A bit more than in the games, so that none is whole here first.
const KNOCK_EVERY := 0.25  # Seconds between two blows that the games are told of, for one door.

var zone: Node3D
var desk: Desk
var tell: Callable  # Takes a message for everybody.
var spots_of: Callable  # Where everybody is, in world metres.
var things: Dictionary[String, Node3D] = {}  # Key, as in prop_desk.gd -> what stands there.

var _built: Dictionary[StringName, int] = {}
var _wanted: Array[Array] = []
var _wait := 0.0
var _look := 0.0
var _knocked: Dictionary[Node3D, float] = {}


func setup(ground: Node3D, props: Desk, say: Callable, people: Callable) -> void:
	name = "ServerDoors"
	zone = ground
	desk = props
	tell = say
	spots_of = people


func _ready() -> void:
	global_transform = zone.global_transform


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	_build(BUILD_EACH)
	for i in mini(BUILD_EACH, _wanted.size()):
		var row: Array = _wanted.pop_back()
		_fit(row[0], row[1], row[2], row[3])
	_look -= EVERY
	if _look <= 0.0:
		_look = 1.0
		_mend(_now())


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _build(most: int) -> void:
	for id: StringName in zone.pois.openings:
		var rows: Array = zone.pois.openings[id]
		var done: int = _built.get(id, 0)
		if done >= rows.size():
			continue
		var pad: Dictionary = zone.field.poi(id)
		var base := Transform3D(Basis.IDENTITY, Vector3(pad["x"], pad["height"], pad["z"]))
		while done < rows.size() and most > 0:
			var row: Dictionary = rows[done]
			done += 1
			if row["kind"] == &"ajar" or row["kind"] == &"sealed" and not row.get("live", false):
				continue
			most -= 1
			_fit(id, row, base * (row["xf"] as Transform3D), done)
		_built[id] = done


## One more to hang, of a place that is not among the towns.
func want(id: StringName, row: Dictionary, at: Transform3D, number: int) -> void:
	_wanted.append([id, row, at, number])


func _fit(id: StringName, row: Dictionary, at: Transform3D, number: int) -> void:
	var thing: StaticBody3D
	var kind := Desk.Kind.PANE
	if row["kind"] == &"door":
		kind = Desk.Kind.DOOR
		thing = Door.new()
		thing.setup(id, row, id in Props.STEEL_PADS)
	elif row["kind"] == &"sealed":
		kind = Desk.Kind.BOARDED
		thing = Boarded.new()
		thing.setup(id, row)
	else:
		thing = Pane.new()
		thing.setup(id, row, number)
	thing.transform = at
	add_child(thing)
	adopt(thing, kind)


## This one stands already. From now on it is what the players make of it.
func adopt(thing: Node3D, kind: Desk.Kind) -> void:
	if thing.has_signal(&"bashed"):
		thing.bashed.connect(_on_bashed.bind(kind))
	if thing.has_signal(&"burst"):
		thing.burst.connect(func(_door: Node3D, _way: Vector3) -> void: _on_broken(thing, kind))
	elif thing.has_signal(&"shattered"):
		thing.shattered.connect(func(_pane: Node3D, _at: Vector3, _way: Vector3) -> void: _on_broken(thing, kind))
	elif kind == Desk.Kind.WALL:
		thing.opened.connect(func(_panel: Node3D) -> void: _on_broken(thing, kind))
	var spot := Desk.spot_of(thing, zone)
	things[Desk.key_of(kind, spot)] = thing
	var said := Desk.key_in(desk.rows, kind, spot)
	if desk.rows.has(said):
		_put(thing, desk.rows[said][2])


## A game said this, and the desk has taken it.
func follow(data: Dictionary) -> void:
	var row := Desk.checked(data)
	var thing: Node3D = things.get(Desk.key_in(things, row[0], row[1])) if row else null
	if thing:
		_put(thing, row[2])


# The desk knows already, so nothing that comes of this is told.
func _put(thing: Node3D, state: int) -> void:
	thing.set_block_signals(true)
	if state == Desk.State.BROKEN:
		if thing is Door:
			thing.close()
		thing.hurt(1e6)
	elif thing is Door:
		if state == Desk.State.WHOLE:
			thing.close()
		else:
			thing.open(thing.global_transform * Vector3(0, 0, -1.0 if state == Desk.State.OPEN_OUT else 1.0))
	thing.set_block_signals(false)


func _on_bashed(thing: Node3D, _at: Vector3, kind: int) -> void:
	WorldStimuli.crash(thing.aim_center(), Props.NOISE["door_bash"], thing)
	var now := _now()
	if now - _knocked.get(thing, -INF) >= KNOCK_EVERY:
		_knocked[thing] = now
		_say(thing, kind, Desk.KNOCK)


func _on_broken(thing: Node3D, kind: int) -> void:
	WorldStimuli.crash(thing.aim_center(), Props.NOISE["glass" if kind == Desk.Kind.PANE else "door_burst"], thing)
	_knocked.erase(thing)
	desk.note(kind, Desk.spot_of(thing, zone), Desk.State.BROKEN, _now())
	_say(thing, kind, Desk.State.BROKEN)


func _say(thing: Node3D, kind: int, state: int) -> void:
	var at := Desk.spot_of(thing, zone)
	tell.call({"op": Desk.OP, "id": 0, "k": kind, "p": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "s": state})


## What is old is as it was built again, once nobody is near enough to see that.
func _mend(now: float) -> void:
	var people: Array = spots_of.call()
	for key: String in desk.rows.keys():
		var row: Array = desk.rows[key]
		if not desk.is_old(row, now) or people.any(func(spot: Vector3) -> bool: return spot.distance_to(row[1]) < CLEAR):
			continue
		desk.rows.erase(key)
		var thing: Node3D = things.get(Desk.key_in(things, row[0], row[1]))
		tell.call({"op": Desk.OP, "id": 0, "k": row[0], "p": [row[1].x, row[1].y, row[1].z], "s": Desk.State.WHOLE})
		if thing:
			if row[2] == Desk.State.BROKEN:
				thing.mend()
			else:
				_put(thing, Desk.State.WHOLE)
