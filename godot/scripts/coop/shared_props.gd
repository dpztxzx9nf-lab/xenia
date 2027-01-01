extends Node
## Doors, glass, fences, furniture, thin walls, fuel drums and lamps are the same for everybody in a shared world. Each
## game has its own, see no_fake_props.gd, and says here what was done to one. What the others say is
## done to the one that stands in the same place, and kept for places that are not built yet.

const Desk := preload("res://scripts/coop/prop_desk.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

const SAME := 0.3  # Metres between where two games have one thing.
const SAME_UP := 0.8  # More, since each sets it down on its own ground.
const LOOK_EVERY := 1.0
const SHOWN := 110.0  # Splinters further away than this nobody sees fly.
const HEARD := 25.0  # And a light switch further than this nobody hears.
const ENOUGH := 1e6  # A blow that breaks anything.

var world: Node3D
var zone: Node3D
var desk := Desk.new()

var _hearing := false
var _wait := 0.0
var _count := -1
var _peers: Array = []


func setup(host: Node3D, ground: Node3D) -> void:
	name = "SharedProps"
	world = host
	zone = ground


func _ready() -> void:
	world.no_fake.told = say
	world.no_fake.held = is_held
	world.props.told = say
	world.props.held = is_held
	Net.message.connect(_hear)
	Net.peer_joined.connect(_on_peer_joined)
	Net.entered.connect(_on_entered)


func _exit_tree() -> void:
	Net.message.disconnect(_hear)
	Net.peer_joined.disconnect(_on_peer_joined)
	Net.entered.disconnect(_on_entered)


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


## Something was done to `thing` in this game.
func say(thing: Node3D, kind: int, state: int) -> void:
	if _hearing or not Net.is_online():
		return
	var at := spot_of(thing)
	if desk.note(kind, at, state, _now()):
		Net.send({"t": Desk.OP, "k": kind, "p": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "s": state})


## A world server says when something is whole again. Until then it stays broken here too, for others
## may stand beside it, however long ago it broke.
func is_held(thing: Node3D) -> bool:
	if not Net.using_dedicated:
		return false
	var spot := spot_of(thing)
	for kind: int in Desk.LASTS:
		var key := Desk.key_in(desk.rows, kind, spot)
		if desk.rows.has(key) and desk.rows[key][2] == Desk.State.BROKEN:
			return true
	return false


# After a lost connection the server tells all of it again, and what it leaves out is over.
func _on_entered(_online: bool) -> void:
	desk.rows.clear()
	_count = -1


func spot_of(thing: Node3D) -> Vector3:
	return Desk.spot_of(thing, zone)


func _hear(from: int, data: Dictionary) -> void:
	match data.get("t"):
		Desk.OP:
			if from == 0 and Net.using_dedicated and data.get("s") == Desk.KNOCK:
				_knock(data)
				return
			var row := Desk.checked(data, from == 0 and Net.using_dedicated)
			if row and (Net.using_dedicated or world.remotes.has(from)):
				desk.note(row[0], row[1], row[2], _now())
				_do(row[0], row[1], row[2], 0.0, false)
		Desk.ALL:
			if from == (0 if Net.using_dedicated else world._keeper):
				desk.take_all(data.get("rows"), _now())
				_count = -1


# Between players without a server, whoever runs the zombies tells it to those who come later.
func _on_peer_joined() -> void:
	var new := Net.peers.keys().any(func(id: int) -> bool: return not _peers.has(id)) if Net.peers is Dictionary else true
	_peers = Net.peers.keys() if Net.peers is Dictionary else []
	if new and world.is_keeper and not Net.using_dedicated:
		for packet in desk.packets(_now()):
			packet.erase("op")
			Net.send(packet)


## Places are built as somebody comes near, and then what is known of them is done to them.
func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	if desk.rows.is_empty():
		return
	if not Net.using_dedicated:
		desk.tidy(_now())
	var count := 0
	for list: Array in _lists():
		for thing: Variant in list:
			# Until it has been set down on the ground nothing breaks it.
			count += int(is_instance_valid(thing) and thing.get(&"grounded") != false)
	if count == _count:
		return
	_count = count
	for row: Array in desk.rows.values():
		_do(row[0], row[1], row[2], _now() - float(row[3]), true)


func _lists() -> Array:
	var lists: Array = []
	for kind: int in Desk.LASTS:
		lists.append_array(_of(kind))
	return lists


# Every list that has things of this kind.
func _of(kind: int) -> Array:
	var found: Array = []
	var inside: Node = world.get_node_or_null(^"PoiInteriors")
	match kind:
		Desk.Kind.DOOR:
			found.append(world.no_fake.doors)
			for building: Node3D in inside.buildings if inside else []:
				found.append(building.doors)
		Desk.Kind.BOARDED:
			found.append(world.no_fake.boarded)
		Desk.Kind.PANE:
			found.append(world.no_fake.panes)
			for building: Node3D in inside.buildings if inside else []:
				found.append(building.panes)
		Desk.Kind.FENCE:
			found.append(world.no_fake.fences)
			for room: Node3D in inside.rooms if inside else []:
				found.append(room.barriers)
		Desk.Kind.FURNITURE:
			found.append(world.no_fake.furniture)
		Desk.Kind.DRUM:
			found.append(world.props.barrels)
		Desk.Kind.LAMP:
			found.append(world.props.lamps)
		Desk.Kind.TANK:
			var propane: Node = world.get_node_or_null(^"PropaneTanks")
			if propane:
				found.append(propane.tanks)
		Desk.Kind.BULB:
			for room: Node3D in inside.rooms if inside else []:
				found.append(room.fixtures())
		Desk.Kind.SWITCH:
			for room: Node3D in inside.rooms if inside else []:
				found.append(room.circuits)
		Desk.Kind.WALL:
			var broken: Node = world.get_node_or_null(^"WorldDestruction")
			if broken and broken.walls:
				found.append(broken.walls.panels)
	return found


func _find(kind: int, at: Vector3) -> Node3D:
	var best: Node3D = null
	var gap := SAME
	for list: Array in _of(kind):
		for thing: Node3D in list:
			if not is_instance_valid(thing) or not thing.is_inside_tree():
				continue
			var spot := spot_of(thing)
			var off := Vector2(spot.x - at.x, spot.z - at.z).length()
			if off < gap and absf(spot.y - at.y) < SAME_UP:
				gap = off
				best = thing
	return best


# An infected beats at a door that the server has too. How long that holds is the server's to say.
func _knock(data: Dictionary) -> void:
	var row := Desk.checked(data.merged({"s": Desk.State.BROKEN}, true))
	var thing := _find(row[0], row[1]) if row else null
	if thing and thing.has_signal(&"bashed") and thing.global_position.distance_to(world.player.global_position) < SHOWN:
		thing.health = maxf(thing.health, 1.0) + 0.01
		thing.hurt(0.01)


## `ago` is how many seconds. `quiet` is for what happened before anybody here could see it.
func _do(kind: int, at: Vector3, state: int, ago: float, quiet: bool) -> void:
	if kind == Desk.Kind.TANK:  # It may stand where there was nothing before.
		_hearing = true
		world.get_node(^"PropaneTanks").hear(at, state, quiet or world.zone.to_global(at).distance_to(world.player.global_position) > SHOWN)
		_hearing = false
		return
	var thing := _find(kind, at)
	if thing == null:
		return
	if kind == Desk.Kind.SWITCH:
		var was: bool = thing.on
		thing.turn(state == Desk.ON if state != Desk.State.WHOLE else thing.at_first)
		if was != thing.on and state != Desk.State.WHOLE and not quiet and thing.middle().distance_to(world.player.global_position) < HEARD:
			world.no_fake._play("switch", thing.middle())
		return
	if state == Desk.State.WHOLE and (kind != Desk.Kind.DOOR or _is_broken(thing)):
		if not _is_broken(thing):
			return
		if "left" in thing:
			thing.left = 0.0  # no_fake_props.gd mends it as soon as nobody here can see that.
		else:
			thing.mend()
		return
	var fresh := not _is_broken(thing)
	_hearing = true
	world.no_fake.quiet = quiet or thing.global_position.distance_to(world.player.global_position) > SHOWN
	if kind == Desk.Kind.DOOR and state != Desk.State.BROKEN:
		_set_door(thing, state)
	elif thing is Door:
		if thing.state != Door.State.BROKEN:
			thing.close()
			thing.hurt(ENOUGH)
	elif kind == Desk.Kind.DRUM:
		if fresh:
			thing.burn_out()
			if not world.no_fake.quiet:
				world.props.show_blast(thing.aim_center())
	elif kind == Desk.Kind.LAMP:
		if world.no_fake.quiet and fresh:
			thing.go_dark()
		else:
			thing.take_hit(ENOUGH)
	elif kind == Desk.Kind.BULB and world.no_fake.quiet and fresh:
		thing.get_parent().lose(thing)
	elif thing.has_method(&"open"):
		thing.open()
	else:
		var middle: Vector3 = thing.aim_center()
		thing.strike(middle, Vector3.ZERO, ENOUGH, &"shot")
	# Only once: this comes again whenever more places are built.
	if fresh and ago > 0.0 and "left" in thing and thing.left > 0.0:
		thing.left = maxf(thing.left - ago, 1.0)
	world.no_fake.quiet = false
	_hearing = false


static func _is_broken(thing: Node3D) -> bool:
	if thing is Door:
		return thing.state == Door.State.BROKEN
	for word: StringName in [&"broken", &"breached", &"dead"]:
		if word in thing:
			return thing.get(word)
	return "sealed" in thing and not thing.sealed


func _set_door(door: Door, state: int) -> void:
	if door.state == Door.State.BROKEN:
		return
	if state == Desk.State.WHOLE:
		door.close()
	elif door.state == Door.State.SHUT:
		# It swings away from whoever opened it.
		door.open(door.global_transform * Vector3(0, 0, -1.0 if state == Desk.State.OPEN_OUT else 1.0))
