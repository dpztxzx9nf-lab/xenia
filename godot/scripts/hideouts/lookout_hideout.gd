extends Node3D
## The cab on the fire lookout. The ranger who held out up here left a note by the door: the bar for it
## is in the footlocker, and the padlock opens at the bearing of some place that they looked at every day.
## The firefinder in the middle of the room tells bearings, as it always has. With the bar across the
## door the room is safe, and whoever put it there has a hideout.
##
## The room itself is built by PoiLodges.lookout() and PoiKitMountain._cab(). Only what moves is here.
## This node lies on the floor in the middle of the room, and the door is in its +z wall.

const Kit := preload("res://scripts/map_kit.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/hideouts/hideout_sites.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")

enum Bar { IN_CHEST, IN_HAND, BY_DOOR, ACROSS }

const NOTE := Vector3(-1.95, 1.52, 2.225)
const RING := Vector3(0.2, 1.1, -0.3)
const CHEST := Vector3(1.98, 0.42, 0.62)
const CHEST_SIZE := Vector3(0.48, 0.1, 1.22)
const BED := AABB(Vector3(1.22, 0.3, -2.12), Vector3(0.96, 0.35, 1.95))
const ACROSS := AABB(Vector3(-1.5, 0.66, 2.02), Vector3(1.1, 0.42, 0.16))
const LEANS := AABB(Vector3(-2.26, 0.0, 1.98), Vector3(0.2, 1.4, 0.22))
const LID_OPEN := deg_to_rad(-104.0)
const SEEN_FROM := 45.0
const OFF_BY := 1  # Degrees. A ring is read by eye.

## [place, how the note speaks of it]. Which of them it is differs from player to player.
const SIGHTS: Array[Array] = [
	[&"timber_lodge", ["the lodge where the", "fire road starts. First light in the valley."]],
	[&"camp", ["the trail camp. I used", "to count their fires at night."]],
	[&"cinder_ridge", ["the big mine out west.", "Blasting at noon, you could set a clock."]],
	[&"main_street", ["Main Town. My sister's", "street was the last one with lights on."]],
]

var index := 0
var bar := Bar.IN_CHEST
var opened := false  # The footlocker.

var _hideouts: Node3D
var _kept: Dictionary
var _sight: Array
var _lid: Node3D
var _lock: Node3D
var _rod: Node3D
var _roll: Node3D
var _moving: Tween
var _look := 0.0


func setup(hideouts: Node3D, i: int, kept: Dictionary) -> void:
	name = "LookoutCab"
	_hideouts = hideouts
	index = i
	_kept = kept
	opened = kept.get("open", false) == true
	if opened:
		bar = Bar.BY_DOOR
	_sight = SIGHTS[String(hideouts.who).hash() % SIGHTS.size()]


func _ready() -> void:
	_piece(func(kit: Kit) -> void:
		kit.box(Vector3.ZERO, Vector3(0.24, 0.31, 0.004), Color("e8dfc6"))
		for k in 7:
			kit.box(Vector3(-0.01 - 0.012 * (k % 3), 0.1 - k * 0.032, -0.003), Vector3(0.17 - 0.02 * (k % 3), 0.006, 0.001), Color("55555c"))
		kit.box(Vector3(0, 0.14, -0.006), Vector3(0.016, 0.016, 0.01), Color("9c3b2a")), NOTE).rotation.z = 0.05
	var paint := Color("33513c")
	_lid = _piece(func(kit: Kit) -> void:
		kit.box(Vector3(-0.24, 0.03, 0), Vector3(0.49, 0.05, 1.23), paint)
		kit.box(Vector3(-0.485, 0.0, 0), Vector3(0.012, 0.09, 1.23), paint.darkened(0.2))
		for z: float in [-0.42, 0.42]:
			kit.box(Vector3(-0.24, 0.058, z), Vector3(0.49, 0.008, 0.05), Color("4a4f52"))
		for k in 3:
			kit.box(Vector3(-0.24, 0.0585, -0.06 + k * 0.06), Vector3(0.16 - k * 0.03, 0.003, 0.025), Color("d8d2bd")), Vector3(2.22, 0.42, 0.62))
	_lock = _piece(func(kit: Kit) -> void:
		kit.box(Vector3(-0.02, 0.0, 0), Vector3(0.03, 0.065, 0.065), Color("b8924a"))
		kit.tube(Vector3(-0.02, 0.03, -0.022), Vector3(-0.02, 0.075, -0.022), 0.006, Color("9aa3ab"))
		kit.tube(Vector3(-0.02, 0.03, 0.022), Vector3(-0.02, 0.075, 0.022), 0.006, Color("9aa3ab"))
		kit.tube(Vector3(-0.02, 0.075, -0.022), Vector3(-0.02, 0.075, 0.022), 0.006, Color("9aa3ab")), Vector3(1.735, 0.32, 0.62))
	_roll = _piece(func(kit: Kit) -> void:
		kit.tube(Vector3(0, 0.12, -0.28), Vector3(0, 0.12, 0.28), 0.11, Color("8c3b30"), 12)
		for z: float in [-0.16, 0.16]:
			kit.tube(Vector3(0, 0.12, z - 0.02), Vector3(0, 0.12, z + 0.02), 0.115, Color("4a3a28"), 12), Vector3(2.02, 0.07, 0.8))
	# The bar: a length of scaffold pole, along x.
	_rod = _piece(func(kit: Kit) -> void:
		kit.tube(Vector3(-0.72, 0, 0), Vector3(0.72, 0, 0), 0.024, Color("8f979e"), 10)
		for x: float in [-0.5, 0.5]:
			kit.tube(Vector3(x - 0.06, 0, 0), Vector3(x + 0.06, 0, 0), 0.027, Color("a8462f"), 10), Vector3.ZERO)
	_lid.rotation.z = LID_OPEN if opened else 0.0
	_show()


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


func _show() -> void:
	_lock.visible = not opened
	_rod.visible = bar != Bar.IN_HAND and (opened or bar != Bar.IN_CHEST)
	match bar:
		Bar.IN_CHEST:
			_rod.transform = Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3(0.78, 0.78, 0.78)), Vector3(1.84, 0.36, 0.62))
		Bar.BY_DOOR:
			_rod.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, -0.08), Vector3(-2.16, 0.74, 2.1))
		Bar.ACROSS:
			_rod.transform = Transform3D(Basis.IDENTITY, Vector3(-0.95, 0.84, 2.165))


# A door that somebody else opens, or that is beaten down, throws the bar off.
func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0 or bar != Bar.ACROSS:
		return
	_look = 0.2
	var door: Door = _hideouts.door_of(index)
	if door and door.state != Door.State.SHUT:
		bar = Bar.BY_DOOR
		_show()
		_hideouts.sound("clang", to_global(Vector3(-0.95, 0.2, 1.9)))


## What the padlock opens at: the bearing of the place in the note.
func number() -> int:
	var here := Sites.frame_of(index) * RING
	var pad: Dictionary = Places.field().poi(_sight[0])
	return roundi(fposmod(rad_to_deg(atan2(pad["x"] - here.x, here.z - pad["z"])), 360.0)) % 360


func note() -> PackedStringArray:
	return PackedStringArray([
		"Four of them at the door and it held, once the",
		"bar was across. The bar and the good blankets are",
		"in the footlocker, where looters won't get them.",
		"The lock is three numbers I can't forget: what the",
		"ring reads with the sight on %s" % _sight[1][0],
		_sight[1][1],
		"Sleep with the bar on.     R. Hale",
	])


# Aim and use

func weigh(look: RefCounted) -> void:
	look.area("note", global_transform * Transform3D(Basis.IDENTITY, NOTE), AABB(Vector3(-0.14, -0.18, -0.03), Vector3(0.28, 0.36, 0.05)), look.REACH)
	look.place("ring", global_transform * RING, 0.42)
	look.area("chest", global_transform, AABB(CHEST - CHEST_SIZE * 0.5 - Vector3(0, 0.3, 0), CHEST_SIZE + Vector3(0, 0.3, 0)), look.REACH)
	look.area("bed", global_transform, BED, look.REACH)
	if bar == Bar.BY_DOOR:
		look.area("bar", global_transform, LEANS, look.REACH)
	var door: Door = _hideouts.door_of(index)
	if bar != Bar.IN_CHEST and _hideouts.is_inside(index) and door and door.state == Door.State.SHUT:
		look.area("across", global_transform, ACROSS, look.REACH)


func offer(what: String) -> Dictionary:
	match what:
		"note":
			return {"line": "Read Note"}
		"ring":
			return {"line": "Use Firefinder"}
		"chest":
			if not opened:
				return {"line": "Try the Padlock"}
			if bar == Bar.IN_CHEST:
				return {"line": "Take the Door Bar"}
			if not _hideouts.mine(index):
				return {"no": true, "line": "Bar the door before you settle in"}
			return {"line": "Open Hideout Stash"}
		"bed":
			var why := _why_awake()
			return {"no": true, "line": why} if why != "" else {"line": "Sleep", "hold": true}
		"bar", "across":
			if bar == Bar.ACROSS:
				return {"line": "Lift the Bar"}
			var why := _why_open()
			return {"no": true, "line": why} if why != "" else {"line": "Bar the Door", "hold": true}
	return {}


## Why the door cannot be barred now, or "".
func _why_open() -> String:
	var door: Door = _hideouts.door_of(index)
	if door == null or door.state == Door.State.BROKEN:
		return "The door is broken down"
	if door.state != Door.State.SHUT:
		return "Shut the door first"
	if not _hideouts.is_inside(index):
		return "The bar goes on from the inside"
	return "Not with infected in here" if _hideouts.infected_in(index) > 0 else ""


func _why_awake() -> String:
	if not _hideouts.mine(index):
		return "Not safe to sleep here yet"
	if bar != Bar.ACROSS:
		return "Bar the door before you sleep"
	return "Infected too close to sleep" if _hideouts.infected_in(index, _hideouts.QUIET) > 0 else ""


func use(what: String) -> void:
	match what:
		"note":
			_hideouts.panel.show_note("To whoever climbs up next", note())
		"ring":
			var at := Sites.frame_of(index) * RING
			_hideouts.panel.show_ring(Vector2(at.x, at.z))
		"chest":
			if not opened:
				if not _hideouts.panel.tried.is_connected(_on_tried):
					_hideouts.panel.tried.connect(_on_tried)
					_hideouts.panel.closed.connect(_on_let_go, CONNECT_ONE_SHOT)
				_hideouts.panel.show_dial()
			elif bar == Bar.IN_CHEST:
				bar = Bar.IN_HAND
				_show()
				_hideouts.sound("steel", _rod.global_position)
				_hideouts.hud.toast("Got the door bar", _hideouts.UiKit.AMBER)
			else:
				_hideouts.sound("rummage", _lid.global_position)
				_hideouts.open_stash(index)
		"bed":
			_hideouts.sleep(index)
		"bar", "across":
			if bar == Bar.ACROSS:
				bar = Bar.BY_DOOR
				_hideouts.sound("steel", _rod.global_position)
			elif _why_open() == "":
				bar = Bar.ACROSS
				_hideouts.sound("latch", to_global(Vector3(-0.95, 0.84, 2.1)))
				_hideouts.claim(index)
			_show()


func _on_let_go() -> void:
	_hideouts.panel.tried.disconnect(_on_tried)


func _on_tried(said: int) -> void:
	if absf(wrapf(said - number(), -180.0, 180.0)) > OFF_BY:
		return
	_hideouts.panel.close()
	opened = true
	_kept["open"] = true
	_hideouts.save()
	_show()
	_hideouts.sound("crate_open", _lid.global_position)
	if _moving:
		_moving.kill()
	_moving = create_tween()
	_moving.tween_property(_lid, "rotation:z", LID_OPEN, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
