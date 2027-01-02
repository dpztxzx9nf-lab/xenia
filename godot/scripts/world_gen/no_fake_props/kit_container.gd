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
	&"wheelie_bin": {"title": "Wheelie Bin", "size": Vector3(0.6, 1.1, 0.8), "mouth": Vector3(0, 0.95, 0.2), "cue": "dumpster", "like": Kind.DUMPSTER, "surface": "metal",
		"solid": [[Vector3(0.56, 1.0, 0.72), Vector3(0, 0.5, -0.05)]], "gives_way": false, "seen": 90.0,
		"body": "wheelie_bin", "leaves": [["bin_lid", Vector3(0, 1.0, -0.32), Vector3(-1.7, 0, 0)]]},
	&"rain_barrel": {"title": "Rain Barrel", "size": Vector3(0.7, 1.0, 0.7), "mouth": Vector3(0, 0.95, 0.1), "cue": "locker", "like": Kind.LOCKER, "surface": "wood",
		"solid": [[Vector3(0.62, 0.94, 0.62), Vector3(0, 0.47, 0)]], "gives_way": false, "seen": 90.0,
		"body": "rain_barrel", "leaves": [["barrel_lid", Vector3(0, 0.94, -0.22), Vector3(-1.55, 0, 0)]]},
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


func lock_spot() -> Vector3:
	return Vector3.INF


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
				_draw_ice_door(b)
			"flap_left":
				_draw_flap(b, 1.0)
			"flap_right":
				_draw_flap(b, -1.0)
			"mailbox":
				Shapes.draw_mailbox(b, false)
			"mail_door":
				Shapes.draw_mail_door(b, Vector3(0, 0, 0.01))
			"wheelie_bin":
				_draw_bin(b, tint)
			"bin_lid":
				_draw_bin_lid(b, tint)
			"rain_barrel":
				_draw_rain(b)
			"barrel_lid":
				_draw_rain_lid(b)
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
	var blue := P.SKY
	b.box(Vector3(0, 1.0, -0.4), Vector3(1.26, 1.8, 0.05), blue)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.605, 1.0, 0), Vector3(0.09, 1.8, 0.85), blue)
		b.box(Vector3(way * 0.553, 1.04, 0.03), Vector3(0.016, 1.24, 0.78), P.WHITE)
		# A white band down each side.
		b.box(Vector3(way * 0.652, 1.62, 0), Vector3(0.006, 0.1, 0.85), P.WHITE)
		for z: float in [-0.34, 0.34]:
			b.box(Vector3(way * 0.55, 0.05, z), Vector3(0.1, 0.1, 0.1), P.CHARCOAL)
	b.box(Vector3(0, 0.25, 0), Vector3(1.12, 0.3, 0.85), blue)
	b.box(Vector3(0, 1.72, 0), Vector3(1.12, 0.12, 0.85), blue)
	# The machinery breathes through a grille at the bottom.
	b.box(Vector3(0, 0.23, 0.428), Vector3(0.96, 0.18, 0.008), P.CHARCOAL)
	for k in 5:
		b.box(Vector3(0, 0.165 + k * 0.034, 0.436), Vector3(0.94, 0.016, 0.014), P.STEEL)
	# The sign on top stands a little proud of the box.
	b.box(Vector3(0, 1.84, 0.0), Vector3(1.3, 0.16, 0.9), P.WHITE)
	b.box(Vector3(0, 1.84, 0.452), Vector3(1.2, 0.11, 0.008), P.NAVY)
	b.letter("COLD", Vector3(0, 1.84, 0.46), 0.075, P.WHITE)
	# Inside: a frosted lining and a wire shelf, and what is left at the bottom has melted together.
	b.box(Vector3(0, 1.04, -0.36), Vector3(1.1, 1.24, 0.02), P.WHITE)
	b.box(Vector3(0, 0.415, 0), Vector3(1.1, 0.03, 0.8), P.WHITE)
	for k in 10:
		b.box(Vector3(-0.49 + k * 0.109, 1.05, -0.02), Vector3(0.012, 0.012, 0.66), P.STEEL)
	for z: float in [-0.34, 0.0, 0.31]:
		b.box(Vector3(0, 1.04, z), Vector3(1.1, 0.014, 0.014), P.STEEL)
	for lump: Array in [[-0.24, 0.12, -0.12, 0.5, 0.3], [0.2, 0.08, 0.02, 0.44, -0.2], [-0.02, 0.06, 0.14, 0.6, 0.1]]:
		b.box(Vector3(lump[0], 0.43 + lump[1] * 0.5, lump[2]), Vector3(lump[3], lump[1], 0.34), ICE, Basis(Vector3.UP, lump[4]))


## 1.1 m wide from the hinge, with a seal round it, a panel with the word and a long handle.
static func _draw_ice_door(b: PoiBuilder) -> void:
	b.box(Vector3(0.55, 0.62, 0.005), Vector3(1.08, 1.22, 0.02), P.CHARCOAL)
	b.box(Vector3(0.55, 0.62, 0.035), Vector3(1.1, 1.24, 0.045), P.WHITE)
	b.box(Vector3(0.5, 0.62, 0.062), Vector3(0.86, 1.08, 0.012), P.SKY.lightened(0.25))
	b.letter("ICE", Vector3(0.5, 0.74, 0.084), 0.42, P.NAVY)
	b.box(Vector3(0.5, 0.36, 0.071), Vector3(0.7, 0.035, 0.008), P.RED)
	for y: float in [0.16, 1.08]:
		b.box(Vector3(0.02, y, 0.05), Vector3(0.07, 0.12, 0.05), P.STEEL)
	for y: float in [0.38, 0.86]:
		b.box(Vector3(1.02, y, 0.08), Vector3(0.05, 0.06, 0.05), P.STEEL_DARK)
	b.box(Vector3(1.02, 0.62, 0.11), Vector3(0.036, 0.6, 0.03), P.STEEL)


static func _draw_flap(b: PoiBuilder, way: float) -> void:
	b.face([Vector3(0, 0, 0), Vector3(way * 0.77, 0, 0), Vector3(way * 0.75, 1.6, 0)] as Array[Vector3], Vector3(0, 0, -1), P.CREAM)
	b.face([Vector3(0, 0, -0.01), Vector3(way * 0.77, 0, -0.01), Vector3(way * 0.75, 1.6, -0.01)] as Array[Vector3], Vector3(0, 0, 1), P.CREAM.darkened(0.12))
	b.box(Vector3(way * 0.76, 0.7, 0.01), Vector3(0.03, 1.4, 0.02), P.CHARCOAL)


static func _draw_bin(b: PoiBuilder, tint: Color) -> void:
	var deep := tint.darkened(0.55)
	b.hull(PoiBuilder.corners_of(Rect2(-0.22, -0.24, 0.44, 0.46), 0.06, Rect2(-0.28, -0.32, 0.56, 0.62), 0.98), tint, false, deep)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.28, 0.98, -0.01), Vector3(0.05, 0.07, 0.68), tint.darkened(0.1))
		b.box(Vector3(0, 0.98, way * 0.31 - 0.01), Vector3(0.6, 0.07, 0.05), tint.darkened(0.1))
		b.pipe(Vector3(way * 0.25 - 0.03, 0.1, -0.26), Vector3(way * 0.25 + 0.03, 0.1, -0.26), 0.1, P.STEEL_DARK, 8)
	b.pipe(Vector3(-0.24, 0.98, -0.4), Vector3(0.24, 0.98, -0.4), 0.018, tint.darkened(0.25))


static func _draw_bin_lid(b: PoiBuilder, tint: Color) -> void:
	b.box(Vector3(0, 0.015, 0.34), Vector3(0.58, 0.03, 0.68), tint.darkened(0.18))


static func _draw_rain(b: PoiBuilder) -> void:
	var wood := P.TIMBER
	b.turned([Vector2(0.27, 0), Vector2(0.33, 0.22), Vector2(0.355, 0.46), Vector2(0.33, 0.72), Vector2(0.285, 0.94), Vector2(0.255, 0.94), Vector2(0.275, 0.8), Vector2(0, 0.8)], 16, [wood, wood, wood, wood, P.TIMBER_LIGHT, P.TIMBER_DARK, Color("4c7f93")])
	for hoop: Array in [[0.1, 0.302], [0.3, 0.345], [0.62, 0.347], [0.84, 0.31]]:
		b.turned([Vector2(hoop[1], -0.028), Vector2((hoop[1] as float) + 0.008, 0), Vector2(hoop[1], 0.028)], 16, [P.STEEL_DARK], Vector3(0, hoop[0], 0))
	b.tap(Vector3(0, 0.7, 0), 0.34)


static func _draw_rain_lid(b: PoiBuilder) -> void:
	b.turned([Vector2(0.27, 0), Vector2(0.27, 0.03), Vector2(0, 0.03)], 16, [P.TIMBER_DARK], Vector3(0, 0, 0.22))
