extends Node3D
## Makes what stands beside the roads real as someone comes near: crates and mailboxes to
## search, fuel drums that go up, and field fences that hold until they are shot, beaten or
## driven down. From further off world_field_props.gd draws them all, many at a time.
##
## They are handed to no_fake_props.gd. Whatever has been broken stays as it is; the rest is put
## away behind the player. What was emptied is empty again when it is next put up, see
## stock/stock_keeper.gd.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Shapes := preload("res://scripts/world_gen/props/world_prop_shapes.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const PAD := &"roadside"
const KINDS: Array[StringName] = [&"crates", &"drums", &"mailbox", &"split_fence", &"field_fence"]
const FENCES: Array[StringName] = [&"split_fence", &"field_fence"]
const CELL := 64.0
const NEAR := 58.0
const FAR := 80.0
const LOOK_EVERY := 0.2
const RAISES := 6  # Things a look, so that driving past never costs a slow frame.
const SPLIT_HALF := 1.65

## What stands just now: [kind, number] to its nodes.
var up: Dictionary[Array, Array] = {}

var _zone: Node3D
var _player: Node3D
var _no_fake: Node3D
var _props: Node3D
var _field: WorldFieldProps
var _cells: Dictionary[Vector2i, Array] = {}  # [kind, number, where]
var _drawn: Dictionary[Array, bool] = {}  # The fences that draw their own planks.
var _ready_yet := false
var _wait := 0.0


func setup(zone: Node3D, player: Node3D, no_fake: Node3D, props: Node3D) -> void:
	name = "RoadsideThings"
	_zone = zone
	_player = player
	_no_fake = no_fake
	_props = props
	_field = zone.get_node_or_null(^"Stage/Props") as WorldFieldProps


func _ready() -> void:
	global_transform = _zone.global_transform


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for things in up.values():
		for thing: Node3D in things:
			thing.force_update_transform()


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		look(RAISES)


## Put up what is near and put away what is not. True if nothing near is still to come.
func look(most: int) -> bool:
	if not _ready_yet and not _sort():
		return false
	var here := to_local(_player.global_position)
	for key: Array in up.keys():
		_mind(key, here)
	var due: Array[Array] = []
	var cell := cell_of(here)
	for j in range(-1, 2):
		for i in range(-1, 2):
			for row: Array in _cells.get(cell + Vector2i(i, j), []):
				var gap: float = (row[2] as Transform3D).origin.distance_to(here)
				if gap < NEAR and not up.has([row[0], row[1]]):
					due.append([gap, row])
	due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row in due.slice(0, most):
		_raise(row[1])
	return due.size() <= most


func _sort() -> bool:
	var plan := _field.layout() if _field else null
	if plan == null:
		return false
	for kind in KINDS:
		var places: Array = plan.near.get(kind, [])
		for number in places.size():
			var at: Vector3 = (places[number] as Transform3D).origin
			_cells.get_or_add(cell_of(at), []).append([kind, number, places[number]])
	_ready_yet = true
	return true


func _raise(row: Array) -> void:
	var kind: StringName = row[0]
	var place: Transform3D = row[2]
	var key := [kind, row[1]]
	var made: Array[Node3D] = []
	match kind:
		&"crates":
			for stand in Shapes.CRATES:
				made.append(_no_fake.put_at(PAD, &"crate", place * stand, P.RED, self))
		&"drums":
			for stand in Shapes.DRUMS:
				made.append(_no_fake.put_at(PAD, &"drum", place * stand, P.RED, self))
		&"mailbox":
			made.append(_no_fake.put_at(PAD, &"mailbox", place, P.RED, self))
		_:
			for part in lengths(kind, place):
				made.append(_fence(key, part[0], part[1], part[2], part[3]))
	up[key] = made
	for thing in made:
		if kind in [&"crates", &"mailbox"]:
			_no_fake.get_parent().stock.settle(thing)
	if made[0] is not Fence:
		_field.leave_out(kind, row[1], true)


static func cell_of(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


## What one fence is made of, as [style, paint, from, to]. The world server puts up the same.
static func lengths(kind: StringName, place: Transform3D) -> Array[Array]:
	if kind == &"split_fence":
		return [[&"split", P.TIMBER_LIGHT, place * Vector3(-SPLIT_HALF, 0, 0), place * Vector3(SPLIT_HALF, 0, 0)]]
	return [[&"field", P.CREAM, place * Vector3(0, 0, -0.5), place.origin], [&"field", P.CREAM, place.origin, place * Vector3(0, 0, 0.5)]]


## A length of fence is drawn by the field until some of it breaks.
func _fence(key: Array, style: StringName, paint: Color, from: Vector3, to: Vector3) -> Fence:
	var fence: Fence = _no_fake.put_fence(PAD, style, paint, from, to, false, self)
	fence.ground(from, to)
	fence.draw(false)
	fence.splintered.connect(func(_fence: Fence, _at: Vector3, _way: Vector3) -> void: _draw(key, true))
	return fence


func _draw(key: Array, on: bool) -> void:
	if _drawn.has(key) == on:
		return
	if on:
		_drawn[key] = true
	else:
		_drawn.erase(key)
	for fence: Fence in up[key]:
		fence.draw(on)
	_field.leave_out(key[0], key[1], on)


func _mind(key: Array, here: Vector3) -> void:
	var things: Array = up[key]
	if not things.all(_is_whole):
		return
	if _drawn.has(key):
		_draw(key, false)
	if (things[0] as Node3D).position.distance_to(here) < FAR:
		return
	for thing: Node3D in things:
		if thing is Fence:
			_no_fake.fences.erase(thing)
		elif thing is Barrel:
			_props.barrels.erase(thing)
		else:
			_no_fake.containers.erase(thing)
		thing.queue_free()
	up.erase(key)
	_field.leave_out(key[0], key[1], false)


static func _is_whole(thing: Node3D) -> bool:
	if thing is Fence:
		return not thing.broken
	if thing is Barrel:
		return not thing.dead and thing.fuse < 0.0
	return true
