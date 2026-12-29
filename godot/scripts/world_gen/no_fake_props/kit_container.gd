extends "res://scripts/world_gen/no_fake_props/loot_container.gd"
## What the building kits leave for the live world to put doors on: a shipping container's end,
## the ice chest outside a food mart, a tent's flaps and a mailbox. Searched once, like the
## lockers and toolboxes of loot_container.gd, and left standing open. Drawn with the kits' own
## shapes and coats, so each looks like the place around it.

const Shapes := preload("res://scripts/world_gen/props/world_prop_shapes.gd")

## `solid` is [size, middle] of each box; `gives_way` says that opening it clears the way.
## `leaves` are [mesh, hinge, how it turns in radians].
const STYLES: Dictionary[StringName, Dictionary] = {
	&"shipping": {"title": "Shipping Container", "size": Vector3(2.2, 2.28, 0.16), "mouth": Vector3(0, 1.2, 0.35), "cue": "dumpster", "like": Kind.DUMPSTER, "surface": "metal",
		"solid": [[Vector3(2.2, 2.28, 0.12), Vector3(0, 1.14, 0)]], "gives_way": true, "seen": 900.0,
		"leaves": [["shipping_left", Vector3(-1.08, 0, 0), Vector3(0, -1.9, 0)], ["shipping_right", Vector3(1.08, 0, 0), Vector3(0, 1.9, 0)]]},
	&"ice_chest": {"title": "Ice Chest", "size": Vector3(1.3, 1.9, 0.85), "mouth": Vector3(0, 1.0, 0.55), "cue": "locker", "like": Kind.DUMPSTER, "surface": "metal",
		"solid": [[Vector3(1.3, 1.9, 0.85), Vector3(0, 0.95, 0)]], "gives_way": false, "seen": 240.0,
		"body": "ice_chest", "leaves": [["ice_door", Vector3(-0.55, 0.42, 0.43), Vector3(0, -1.9, 0)]]},
	&"tent": {"title": "Tent", "size": Vector3(1.5, 1.6, 0.4), "mouth": Vector3(0, 0.5, 0.3), "cue": "flap", "like": Kind.LOCKER, "surface": "wood",
		"solid": [[Vector3(0.9, 1.2, 0.06), Vector3(0, 0.6, 0)]], "gives_way": true, "seen": 240.0,
		"leaves": [["flap_left", Vector3(-0.75, 0, 0), Vector3(0, -2.1, 0)], ["flap_right", Vector3(0.75, 0, 0), Vector3(0, 2.1, 0)]]},
	&"mailbox": {"title": "Mailbox", "size": Vector3(0.36, 1.55, 0.7), "mouth": Vector3(0, 1.25, 0.45), "cue": "toolbox", "like": Kind.TOOLBOX, "surface": "metal",
		"solid": [[Vector3(0.36, 1.55, 0.6), Vector3(0, 0.775, 0.05)]], "gives_way": false, "seen": 110.0,
		"body": "mailbox", "leaves": [["mail_door", Vector3(0, 1.1, 0.39), Vector3(1.8, 0, 0)]]},
}
const OPEN_SECONDS := 0.6
const ICE := Color("bfe3f2")

var style := &"shipping"

var _plan: Dictionary
var _leaves: Array[Node3D] = []
static var _drawn: Dictionary[String, Mesh] = {}


func furnish(what: StringName, place: StringName, stand: Transform3D, tint := P.TEAL) -> void:
	style = what
	_plan = STYLES[what]
	kind = _plan["like"]
	name = String(what).to_pascal_case()
	pad = place
	spot = stand.origin
	yaw = stand.basis.get_euler().y
	transform = stand
	collision_layer = 0
	visible = false
	add_to_group("loot")
	set_meta(&"surface", _plan["surface"])
	for row: Array in _plan["solid"]:
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = row[0]
		shape.shape = block
		shape.position = row[1]
		add_child(shape)
	if _plan.has("body"):
		_show(self, _plan["body"], tint)
	for row: Array in _plan["leaves"]:
		var leaf := Node3D.new()
		leaf.name = "Hinge"
		leaf.position = row[1]
		add_child(leaf)
		_show(leaf, row[0], tint)
		_leaves.append(leaf)


func _show(into: Node3D, what: String, tint: Color) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh_of(what, tint)
	shown.visibility_range_end = _plan["seen"]
	if _plan["seen"] > 500.0:
		shown.set_meta(&"lod", &"shell")  # The end of a container is a wall, and is seen as far.
	into.add_child(shown)


func title() -> String:
	return _plan["title"]


func cue() -> String:
	return _plan["cue"]


func size_of() -> Vector3:
	return _plan["size"]


func mouth() -> Vector3:
	return transform * (_plan["mouth"] as Vector3)


func swung() -> float:
	var most := 0.0
	for leaf in _leaves:
		most = maxf(most, leaf.rotation.length())
	return most


func search() -> bool:
	if looted or not grounded:
		return false
	looted = true
	if _plan["gives_way"]:
		collision_layer = 0
	for i in _leaves.size():
		var swing := create_tween()
		swing.tween_property(_leaves[i], ^"rotation", _plan["leaves"][i][2], OPEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	searched.emit(self)
	return true


func shut() -> void:
	looted = false
	if _plan["gives_way"]:
		collision_layer = 1
	for leaf in _leaves:
		leaf.rotation = Vector3.ZERO


# Shapes, each round its own hinge

static func mesh_of(what: String, tint: Color) -> Mesh:
	var key := what + tint.to_html()
	if not _drawn.has(key):
		var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0}, Shapes.DRAWN)
		match what:
			"shipping_left":
				_draw_leaf(b, 1.0, tint)
			"shipping_right":
				_draw_leaf(b, -1.0, tint)
			"ice_chest":
				_draw_chest(b)
			"ice_door":
				b.box(Vector3(0.55, 0.62, 0.03), Vector3(1.1, 1.24, 0.06), P.WHITE)
				b.letter("ICE", Vector3(0.55, 0.78, 0.07), 0.42, P.NAVY)
				b.box(Vector3(1.0, 0.5, 0.09), Vector3(0.05, 0.4, 0.06), P.STEEL_DARK)
			"flap_left":
				_draw_flap(b, 1.0)
			"flap_right":
				_draw_flap(b, -1.0)
			"mailbox":
				Shapes.draw_mailbox(b, false)
			"mail_door":
				Shapes.draw_mail_door(b, Vector3(0, 0, 0.01))
		_drawn[key] = Shapes.mesh_of(b)
	return _drawn[key]


## Half of a container's end, reaching from its hinge to the middle, with its locking bars.
static func _draw_leaf(b: PoiBuilder, way: float, tint: Color) -> void:
	b.box(Vector3(way * 0.535, 1.14, 0), Vector3(1.05, 2.26, 0.06), tint)
	for y: float in [0.3, 1.14, 1.98]:
		b.box(Vector3(way * 0.535, y, 0.035), Vector3(0.96, 0.1, 0.03), tint.lightened(0.07))
	b.box(Vector3(way * 1.045, 1.14, 0.03), Vector3(0.04, 2.26, 0.05), tint.darkened(0.35))
	for x: float in [0.3, 0.82]:
		b.box(Vector3(way * x, 1.14, 0.075), Vector3(0.05, 2.2, 0.05), P.STEEL)
		b.box(Vector3(way * (x + 0.08), 1.0, 0.1), Vector3(0.24, 0.05, 0.04), P.STEEL_DARK)


static func _draw_chest(b: PoiBuilder) -> void:
	b.box(Vector3(0, 0.95, -0.4), Vector3(1.3, 1.9, 0.05), P.SKY)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.6, 0.95, 0), Vector3(0.1, 1.9, 0.85), P.SKY)
	b.box(Vector3(0, 0.21, 0), Vector3(1.12, 0.42, 0.85), P.SKY)
	b.box(Vector3(0, 1.78, 0), Vector3(1.12, 0.24, 0.85), P.SKY)
	b.box(Vector3(0, 1.04, -0.36), Vector3(1.1, 1.24, 0.02), ICE)
	# What is left at the bottom has melted into one lump.
	b.box(Vector3(-0.1, 0.52, -0.05), Vector3(0.8, 0.2, 0.55), P.WHITE, Basis(Vector3.UP, 0.12))


static func _draw_flap(b: PoiBuilder, way: float) -> void:
	b.face([Vector3(0, 0, 0), Vector3(way * 0.77, 0, 0), Vector3(way * 0.75, 1.6, 0)] as Array[Vector3], Vector3(0, 0, -1), P.CREAM)
	b.face([Vector3(0, 0, -0.01), Vector3(way * 0.77, 0, -0.01), Vector3(way * 0.75, 1.6, -0.01)] as Array[Vector3], Vector3(0, 0, 1), P.CREAM.darkened(0.12))
	b.box(Vector3(way * 0.76, 0.7, 0.01), Vector3(0.03, 1.4, 0.02), P.CHARCOAL)
