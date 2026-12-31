extends "res://scripts/world_gen/no_fake_props/loot_container.gd"
## A SimReady locker, cabinet, trash can or crate to search. It works as the lockers and
## toolboxes of loot_container.gd do, once each: `kind` is the one of them it is most like, and
## says what turns up in it. Its own doors, drawers or lid open and stay open.

const Models := preload("res://scripts/world_gen/simready/simready_models.gd")

## `solid` is [size, middle] of each box. `moves` is [what the part's name begins with, how it
## turns in radians, how far it slides, seconds before it starts].
const STYLES: Dictionary[StringName, Dictionary] = {
	&"locker": {"title": "Bench Locker", "size": Vector3(0.64, 2.09, 0.83), "mouth": Vector3(0, 1.0, 0.45), "cue": "locker", "like": Kind.LOCKER, "surface": "metal",
		"solid": [[Vector3(0.64, 2.09, 0.5), Vector3(0, 1.045, -0.16)], [Vector3(0.64, 0.46, 0.83), Vector3(0, 0.23, 0)]],
		"moves": [["sm_door1", Vector3(0, 1.9, 0), Vector3.ZERO, 0.0], ["sm_door2", Vector3(0, 1.7, 0), Vector3.ZERO, 0.08],
			["sm_door3", Vector3(0, 1.6, 0), Vector3.ZERO, 0.14], ["sm_door4", Vector3(0, 2.0, 0), Vector3.ZERO, 0.2]]},
	&"cabinet": {"title": "Cabinet", "size": Vector3(0.76, 0.93, 0.66), "mouth": Vector3(0, 0.98, 0.45), "cue": "toolbox", "like": Kind.TOOLBOX, "surface": "wood",
		"solid": [[Vector3(0.76, 0.93, 0.66), Vector3(0, 0.465, 0)]],
		"moves": [["part_01", Vector3.ZERO, Vector3(0, 0, 0.24), 0.0], ["part_02", Vector3.ZERO, Vector3(0, 0, 0.42), 0.12]]},
	&"trash_can": {"title": "Trash Can", "size": Vector3(0.8, 1.12, 0.86), "mouth": Vector3(0, 1.2, 0.1), "cue": "dumpster", "like": Kind.DUMPSTER, "surface": "wood",
		"solid": [[Vector3(0.76, 1.12, 0.84), Vector3(0, 0.56, 0)]],
		"moves": [["sm_lid", Vector3(-1.95, 0, 0), Vector3.ZERO, 0.0]]},
	&"crate": {"title": "Plywood Crate", "size": Vector3(1.0, 1.02, 1.0), "mouth": Vector3(0, 1.1, 0), "cue": "splinter", "like": Kind.TOOLBOX, "surface": "wood",
		"solid": [[Vector3(1.0, 1.02, 1.0), Vector3(0, 0.51, 0)]], "moves": []},
}
const OPEN_SECONDS := 0.45
const LID_AT := Vector3(0, 0.96, 0)
const LID_OVER := Vector3(0.35, 1.3, 0)
const LID_LEANS := Vector3(0.7, 0.49, 0)
const LID_TURN := -1.31

var style := &"crate"

var _plan: Dictionary
var _movers: Array[Node3D] = []
var _whole: Dictionary[MeshInstance3D, Mesh] = {}  # What a crate looked like before it was pried open.
static var _dark: StandardMaterial3D


func furnish(what: StringName, place: StringName, at: Vector3, facing: float) -> void:
	style = what
	_plan = STYLES[what]
	kind = _plan["like"]
	name = "SimReady" + String(what).to_pascal_case()
	pad = place
	spot = at
	yaw = facing
	position = at
	rotation.y = facing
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
	var hung: Array[Dictionary] = []
	for move: Array in _plan["moves"]:
		for part: Dictionary in Models.parts(what):
			if String(part["name"]).begins_with(move[0]):
				var hinge := Node3D.new()
				hinge.name = "Hinge"
				hinge.position = part["pivot"]
				add_child(hinge)
				_movers.append(hinge)
				Models.show_part(hinge, what, part, part["pivot"])
				hung.append(part)
				# A lock goes with its door.
				for lock: Dictionary in Models.parts(what):
					if lock["name"] == String(part["name"]).replace("door", "lock") and lock != part:
						Models.show_part(hinge, what, lock, part["pivot"])
						hung.append(lock)
	for part: Dictionary in Models.parts(what):
		if part not in hung:
			Models.show_part(self, what, part)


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


## How far it stands open: radians for doors and lids, metres for drawers.
func swung() -> float:
	var most := 0.0
	for i in _movers.size():
		var shut: Vector3 = LID_AT if style == &"crate" else _shut_at(i)
		most = maxf(most, _movers[i].rotation.length() + _movers[i].position.distance_to(shut))
	return most


func _shut_at(i: int) -> Vector3:
	for part: Dictionary in Models.parts(style):
		if String(part["name"]).begins_with(_plan["moves"][i][0]):
			return part["pivot"]
	return Vector3.ZERO


func search() -> bool:
	if looted or not grounded:
		return false
	looted = true
	if style == &"crate":
		_pry_open()
	for i in _movers.size():
		if style == &"crate":
			break
		var move: Array = _plan["moves"][i]
		var swing := create_tween()
		if move[3] > 0.0:
			swing.tween_interval(move[3])
		swing.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if (move[1] as Vector3).is_zero_approx():
			swing.tween_property(_movers[i], ^"position", _movers[i].position + (move[2] as Vector3), OPEN_SECONDS)
		else:
			swing.tween_property(_movers[i], ^"rotation", move[1], OPEN_SECONDS)
	searched.emit(self)
	return true


func shut() -> void:
	looted = false
	if style == &"crate":
		# Somebody has nailed the lid on again.
		for piece: MeshInstance3D in _whole:
			piece.mesh = _whole[piece]
		_whole.clear()
		for made: StringName in [&"Hollow", &"Lid"]:
			var part := get_node_or_null(NodePath(made))
			if part:
				remove_child(part)
				part.queue_free()
		_movers.clear()
		return
	for i in _movers.size():
		_movers[i].rotation = Vector3.ZERO
		_movers[i].position = _shut_at(i)


## The lid comes off and leans on the side, and one looks down into an empty box.
func _pry_open() -> void:
	var halves := Models.cut_crate()
	for piece in get_children():
		if piece is MeshInstance3D:
			_whole[piece as MeshInstance3D] = (piece as MeshInstance3D).mesh
			(piece as MeshInstance3D).mesh = halves[0]
	if _dark == null:
		_dark = StandardMaterial3D.new()
		_dark.albedo_color = Color("5a4127")
		_dark.roughness = 0.9
	var inside := BoxMesh.new()
	inside.size = Vector3(0.93, 0.86, 0.93)
	inside.flip_faces = true
	var hollow := MeshInstance3D.new()
	hollow.name = "Hollow"
	hollow.mesh = inside
	hollow.material_override = _dark
	hollow.position.y = 0.53
	hollow.visibility_range_end = Models.MODELS[&"crate"]["sight"]
	hollow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hollow)
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = LID_AT
	add_child(lid)
	_movers.append(lid)
	Models.show_part(lid, &"crate", {"mesh": halves[1], "at": Models.parts(&"crate")[0]["at"]}, LID_AT)
	var lift := create_tween()
	lift.tween_property(lid, ^"position", LID_OVER, 0.22).set_ease(Tween.EASE_OUT)
	lift.tween_property(lid, ^"position", LID_LEANS, 0.3).set_ease(Tween.EASE_IN)
	lift.parallel().tween_property(lid, ^"rotation:z", LID_TURN, 0.3).set_ease(Tween.EASE_IN)
