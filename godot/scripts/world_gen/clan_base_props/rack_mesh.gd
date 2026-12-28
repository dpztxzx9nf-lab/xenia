extends RefCounted
## Wooden and steel gun racks for a clan base, as floor stands or wall boards.
## Each rack has four slots. The live system asks this only for the look, then hangs a real
## weapon model on a filled slot.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const WOOD := Color("A8713F")
const WOOD_DARK := Color("714A2E")
const STEEL := Color("AAB4BC")
const STEEL_DARK := Color("4B5868")
const PAD := Color("2A2D33")
const CREAM := Color("E9E4D6")

const KINDS: Array[String] = ["wood_floor", "wood_wall", "steel_floor", "steel_wall"]
const LABELS := {
	"wood_floor": "Wooden Floor Rack",
	"wood_wall": "Wooden Wall Rack",
	"steel_floor": "Steel Floor Rack",
	"steel_wall": "Steel Wall Rack",
}
const COST := {
	"wood_floor": 0,
	"wood_wall": 12,
	"steel_floor": 24,
	"steel_wall": 36,
}
const SLOTS := 4


static func known(kind: String) -> bool:
	return kind in KINDS


static func label_of(kind: String) -> String:
	return String(LABELS.get(kind, "Gun Rack"))


static func cost_of(kind: String) -> int:
	return int(COST.get(kind, 0))


static func next_kind(kind: String) -> String:
	var at := KINDS.find(kind)
	return KINDS[(at + 1) % KINDS.size()] if at >= 0 else KINDS[0]


static func wooden(kind: String) -> bool:
	return kind.begins_with("wood")


static func wall(kind: String) -> bool:
	return kind.ends_with("wall")


## The peg of each slot in the rack's own space: a weapon hangs from it by its top end, so long
## and short ones line up. Floor racks stand on y = 0; wall racks hang on z = 0.
static func slot_at(kind: String, slot: int) -> Vector3:
	var i := clampi(slot, 0, SLOTS - 1)
	if wall(kind):
		return Vector3(-0.8 + float(i) * 0.48, 1.86, 0.16)
	return Vector3(-0.8 + float(i) * 0.48, 1.44, 0.12)


static func rack(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "GunRack"
	root.set_meta("kind", kind)
	var timber := wooden(kind)
	var frame := WOOD if timber else STEEL
	var dark := WOOD_DARK if timber else STEEL_DARK
	if wall(kind):
		_wall(root, frame, dark)
	else:
		_floor(root, frame, dark)
	for i in SLOTS:
		var peg := Node3D.new()
		peg.name = "Slot%d" % i
		peg.position = slot_at(kind, i)
		root.add_child(peg)
		Kit.box(peg, Vector3.ZERO, Vector3(0.08, 0.05, 0.14), dark)
	Kit.solid(root, Vector3(0, 1.05 if wall(kind) else 0.85, 0.08), Vector3(2.05, 2.1 if wall(kind) else 1.7, 0.42))
	_words(root, "GUN RACK", Vector3(0, 2.18 if wall(kind) else 1.92, 0.12))
	return root


static func _floor(root: Node3D, frame: Color, dark: Color) -> void:
	Kit.box(root, Vector3(0, 0.05, 0), Vector3(2.1, 0.1, 0.52), dark)
	for x: float in [-0.92, 0.92]:
		Kit.box(root, Vector3(x, 0.88, 0), Vector3(0.1, 1.66, 0.1), frame)
	Kit.box(root, Vector3(0, 1.68, 0), Vector3(2.0, 0.1, 0.12), frame)
	Kit.box(root, Vector3(0, 0.72, 0.02), Vector3(1.92, 0.08, 0.1), dark)
	Kit.box(root, Vector3(0, 1.44, 0.04), Vector3(1.92, 0.06, 0.16), PAD)


static func _wall(root: Node3D, frame: Color, dark: Color) -> void:
	Kit.box(root, Vector3(0, 1.42, 0.04), Vector3(2.08, 1.55, 0.08), dark)
	Kit.box(root, Vector3(0, 2.16, 0.06), Vector3(2.16, 0.1, 0.12), frame)
	Kit.box(root, Vector3(0, 0.68, 0.06), Vector3(2.16, 0.1, 0.12), frame)
	for x: float in [-0.98, 0.98]:
		Kit.box(root, Vector3(x, 1.42, 0.06), Vector3(0.1, 1.58, 0.12), frame)
	Kit.box(root, Vector3(0, 1.86, 0.1), Vector3(1.92, 0.08, 0.14), PAD)


static func kit_crate() -> Node3D:
	var root := Node3D.new()
	root.name = "RackKit"
	Kit.box(root, Vector3(0, 0.28, 0), Vector3(0.72, 0.56, 0.52), WOOD)
	Kit.box(root, Vector3(0, 0.58, 0), Vector3(0.76, 0.08, 0.56), WOOD_DARK)
	Kit.solid(root, Vector3(0, 0.3, 0), Vector3(0.76, 0.6, 0.56))
	_words(root, "RACK KIT", Vector3(0, 0.92, 0.1))
	return root


static func _words(root: Node3D, text: String, at: Vector3) -> void:
	Kit.words(root, text, at, CREAM)
	var label := root.get_child(-1) as Label3D
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.8)
