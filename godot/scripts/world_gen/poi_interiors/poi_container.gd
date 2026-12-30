extends "res://scripts/world_gen/no_fake_props/loot_container.gd"
## What there is to search in a clinic, a diner, a station, a gas station or a warehouse. It
## works as the lockers and toolboxes of loot_container.gd do, once each, and everyone that
## knows those knows these: `kind` is the one of them it is most like. What it looks like, how
## it opens and what it is called go by its style.

const Shapes := preload("res://scripts/world_gen/poi_interiors/interior_meshes.gd")

## `mouth` is where things come out and `hinge` where the moving part hangs. It turns by `turn`
## or slides by `slide`. `hung` is one that is fixed to a wall.
const STYLES := {
	&"med_cabinet": {"title": "Medicine Cabinet", "size": Vector3(0.7, 0.82, 0.22), "mouth": Vector3(0, 0.4, 0.2),
		"hinge": Vector3(-0.35, 0, 0.115), "turn": Vector3(0, -1.9, 0), "cue": "locker", "like": Kind.TOOLBOX, "tint": Shapes.ENAMEL, "hung": true},
	&"med_cart": {"title": "Medical Cart", "size": Vector3(0.8, 0.98, 0.5), "mouth": Vector3(0, 0.95, 0.4),
		"hinge": Vector3(0, 0.71, 0.25), "slide": Vector3(0, 0, 0.32), "cue": "toolbox", "like": Kind.TOOLBOX, "tint": Shapes.ENAMEL},
	&"tool_chest": {"title": "Tool Chest", "size": Vector3(0.9, 1.0, 0.5), "mouth": Vector3(0, 0.95, 0.4),
		"hinge": Vector3(0, 0.73, 0.25), "slide": Vector3(0, 0, 0.32), "cue": "toolbox", "like": Kind.TOOLBOX, "tint": P.RED},
	&"pantry": {"title": "Pantry", "size": Vector3(1.0, 1.9, 0.5), "mouth": Vector3(-0.25, 1.0, 0.3),
		"hinge": Vector3(-0.49, 0.05, 0.23), "turn": Vector3(0, -1.95, 0), "cue": "locker", "like": Kind.LOCKER, "tint": P.CREAM},
	&"gear_locker": {"title": "Gear Locker", "size": Vector3(0.72, 1.95, 0.5), "mouth": Vector3(0, 1.0, 0.35),
		"hinge": Vector3(-0.35, 0.04, 0.265), "turn": Vector3(0, -1.95, 0), "cue": "locker", "like": Kind.LOCKER, "tint": P.NAVY},
	&"cooler": {"title": "Food Cooler", "size": Vector3(1.25, 0.88, 0.66), "mouth": Vector3(0, 0.95, 0),
		"hinge": Vector3(0, 0.74, -0.33), "turn": Vector3(-1.35, 0, 0), "cue": "dumpster", "like": Kind.TOOLBOX, "tint": P.SKY},
	&"armory_case": {"title": "Armory Case", "size": Vector3(1.3, 0.48, 0.5), "mouth": Vector3(0, 0.55, 0),
		"hinge": Vector3(0, 0.4, -0.25), "turn": Vector3(-1.35, 0, 0), "cue": "toolbox", "like": Kind.TOOLBOX, "tint": Shapes.OLIVE},
	&"parts_crate": {"title": "Parts Crate", "size": Vector3(0.9, 0.6, 0.62), "mouth": Vector3(0, 0.65, 0),
		"hinge": Vector3(0, 0.51, -0.31), "turn": Vector3(-1.2, 0, 0), "cue": "knock", "like": Kind.TOOLBOX, "tint": P.TIMBER},
	&"supply_crate": {"title": "Supply Crate", "size": Vector3(1.25, 0.8, 0.8), "mouth": Vector3(0, 0.85, 0),
		"hinge": Vector3(0, 0.68, -0.4), "turn": Vector3(-1.2, 0, 0), "cue": "dumpster", "like": Kind.TOOLBOX, "tint": P.TIMBER_LIGHT},
}
const OPEN_SECONDS := 0.45
const FAR := 80.0

var style := &"parts_crate"
var _fallen := false

var _plan: Dictionary


## A place and a turn in the parent's space. Nothing has to be looked for under it.
func furnish(what: StringName, place: StringName, at: Vector3, facing: float, tint: Variant = null) -> void:
	style = what
	_plan = STYLES[what]
	kind = _plan["like"]
	name = String(what).to_pascal_case()
	pad = place
	spot = at
	yaw = facing
	position = at
	rotation.y = facing
	var made_of_wood := what == &"parts_crate" or what == &"supply_crate"
	set_meta(&"surface", "wood" if made_of_wood else "metal")
	add_to_group("loot")
	var size: Vector3 = _plan["size"]
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position.y = size.y * 0.5
	add_child(shape)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = _plan["hinge"]
	add_child(_hinge)
	var paint: Color = _plan["tint"] if tint == null else tint
	var coat := Meshes.wood() if made_of_wood else Meshes.metal()
	_show(self, Shapes.body(what, size, paint), coat)
	_show(_hinge, Shapes.lid(what, size, paint), coat)
	ground(at)


func _show(into: Node3D, mesh: Mesh, coat: Material) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = coat
	shown.set_meta(&"lod", &"detail")
	shown.visibility_range_end = FAR
	into.add_child(shown)


func size_of() -> Vector3:
	return _plan["size"]


func hangs() -> bool:
	return _plan.get("hung", false) and not _fallen


## Its wall is gone. Down to that height, and so far to the side.
func drop(aside: float, to_height: float) -> void:
	_fallen = true
	var lands := transform * Vector3(aside, 0, 0)
	lands.y = to_height
	spot = lands
	var fall := create_tween()
	fall.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	fall.tween_property(self, ^"position", lands, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func lock_spot() -> Vector3:
	return Vector3(size_of().x - 0.1, 0.72, 0.055) if style == &"gear_locker" else Vector3.INF


func title() -> String:
	return _plan["title"]


func cue() -> String:
	return _plan["cue"]


func mouth() -> Vector3:
	return transform * (_plan["mouth"] as Vector3)


## How far it stands open: radians for a door or a lid, metres for a drawer.
func swung() -> float:
	return _hinge.rotation.length() + _hinge.position.distance_to(_plan["hinge"])


func search() -> bool:
	if looted or not grounded:
		return false
	looted = true
	var swing := create_tween()
	if _plan.has("slide"):
		swing.tween_property(_hinge, "position", (_plan["hinge"] as Vector3) + (_plan["slide"] as Vector3), OPEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		swing.tween_property(_hinge, "rotation", _plan["turn"], OPEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	searched.emit(self)
	return true


func shut() -> void:
	looted = false
	_hinge.rotation = Vector3.ZERO
	_hinge.position = _plan["hinge"]
