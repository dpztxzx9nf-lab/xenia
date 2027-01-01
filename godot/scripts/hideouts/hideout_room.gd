extends Node3D
## What the rooms of all hideouts have in common: a door of the world's own that is made fast from the
## inside, a bed and a stash. How somebody finds out to make it fast is each room's own affair, see
## lookout_hideout.gd and vault_hideout.gd. This node lies on the floor, turned as the building is.

const Kit := preload("res://scripts/map_kit.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/hideouts/hideout_sites.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

const SEEN_FROM := 45.0

var index := 0

var _hideouts: Node3D
var _kept: Dictionary
var _watch := 0.0


func setup(hideouts: Node3D, i: int, kept: Dictionary) -> void:
	name = String(Sites.SITES[i]["id"]).to_pascal_case()
	_hideouts = hideouts
	index = i
	_kept = kept


## Whether the door is made fast now.
func fast() -> bool:
	return false


## Somebody has opened it all the same, or it was beaten down.
func _on_forced() -> void:
	pass


func _process(delta: float) -> void:
	_watch -= delta
	if _watch > 0.0 or not fast():
		return
	_watch = 0.2
	var hung := door()
	if hung and hung.state != Door.State.SHUT:
		_on_forced()


func door() -> Door:
	return _hideouts.door_of(index)


func shut_inside() -> bool:
	var hung := door()
	return hung != null and hung.state == Door.State.SHUT and _hideouts.is_inside(index)


## A number of this player's own, for what differs from one to the next.
func luck(salt: String) -> int:
	return (salt + String(_hideouts.who)).hash()


## Why the door cannot be made fast now, or "".
func why_open() -> String:
	var hung := door()
	if hung == null or hung.state == Door.State.BROKEN:
		return "The door is broken down"
	if hung.state != Door.State.SHUT:
		return "Shut the door first"
	if not _hideouts.is_inside(index):
		return "Only from the inside"
	return "Not with infected in here" if _hideouts.infected_in(index) > 0 else ""


## Why nobody can sleep here now, or "". `first` is what has to be done to the door.
func why_awake(first: String) -> String:
	if not _hideouts.mine(index):
		return "Not safe to sleep here yet"
	if not fast():
		return first
	return "Infected too close to sleep" if _hideouts.infected_in(index, _hideouts.QUIET) > 0 else ""


func _piece(draw: Callable, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	kit.commit(root, Kit.painted())
	for piece: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		piece.visibility_range_end = SEEN_FROM
	return root


## A sheet of paper with writing on it, face up, or on a wall behind it once turned.
func _paper(at: Vector3, size := Vector2(0.24, 0.31)) -> Node3D:
	return _piece(func(kit: Kit) -> void:
		kit.box(Vector3.ZERO, Vector3(size.x, size.y, 0.004), Color("e8dfc6"))
		for k in int(size.y / 0.044):
			kit.box(Vector3(-0.012 * (k % 3), size.y * 0.5 - 0.055 - k * 0.032, -0.003), Vector3(size.x * 0.7 - 0.02 * (k % 3), 0.006, 0.001), Color("55555c")), at)
