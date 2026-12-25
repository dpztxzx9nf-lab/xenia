extends Node3D
## The armoury along the back wall of the walkable range. Every weapon hangs in its own slot, in
## the finish and with the parts saved in the Gunsmith. Built facing +z with the wall at z = 0.

const Kit := preload("res://scripts/map_kit.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")
## Title, colour, columns, and the weapons from the top left across each row.
const RACKS: Array = [
	["RIFLES", Color("F0A021"), 2, ["m4", "ak", "scar", "rattler"]],
	["SMGS", Color("3FB4F0"), 1, ["mpx", "uzi"]],
	["SIDEARMS", Color("4FC98A"), 1, ["glock", "deagle", "revolver"]],
	["SHOTGUNS", Color("FF7A45"), 1, ["mossberg", "mac1014", "sawed_off"]],
	["PRECISION", Color("B58CF2"), 1, ["svch", "bolt", "cal50"]],
	["HEAVY", Color("E2553A"), 2, ["lmg_tan", "rpg", "crossbow", "chainsaw"]],
]
const BLADES := ["combat_knife", "camp_hatchet", "crowbar", "machete", "baseball_bat", "iron_club", "fire_axe"]
const BLADE_TINT := Color("2FB8A6")
const COLUMN := 1.50
const BLADE_COLUMN := 0.47
const LOW := 0.80
const HIGH := 2.30
const FACE := 0.20
const REACH := 2.7
## How squarely someone must look at a slot to use it.
const LOOK := 0.86
const NAVY := Color("172636")
const STEEL := Color("37536B")
const TIMBER := Color("B87440")
const WHITE := Color("FFF8E8")
const GOLD := Color("FFC23D")
const OLIVE := Color("5F7A3C")
const FAR := 26.0

var kinds: Array[String] = []
var _spots := PackedVector3Array()
var _sizes := PackedVector2Array()
var _frame: MeshInstance3D
var _picked := -1


func _ready() -> void:
	var wide := BLADES.size() * BLADE_COLUMN + 0.24
	for rack: Array in RACKS:
		wide += int(rack[2]) * COLUMN
	var kit := Kit.new()
	var x := -wide * 0.5
	kit.box(Vector3(0, 0.36, 0.30), Vector3(wide, 0.60, 0.52), STEEL, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.69, 0.31), Vector3(wide + 0.10, 0.07, 0.60), TIMBER, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.04, 0.27), Vector3(wide, 0.08, 0.42), NAVY, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.52, 0.06), Vector3(wide, 1.66, 0.12), NAVY, Basis.IDENTITY, 0.0)
	for rack: Array in RACKS:
		var columns: int = rack[2]
		var guns: Array = rack[3]
		_header(kit, x, x + columns * COLUMN, rack[0], rack[1])
		var rows := ceili(float(guns.size()) / columns)
		var tall := (HIGH - LOW) / rows
		for i in guns.size():
			var at := Vector3(x + (i % columns + 0.5) * COLUMN, HIGH - (i / columns + 0.5) * tall, FACE)
			_gun_slot(kit, guns[i], at, Vector2(COLUMN - 0.12, tall - 0.07), rack[1])
		x += columns * COLUMN
	_header(kit, x, wide * 0.5, "MELEE", BLADE_TINT)
	for i in BLADES.size():
		var at := Vector3(x + 0.12 + (i + 0.5) * BLADE_COLUMN, (LOW + HIGH) * 0.5, FACE)
		_blade_slot(kit, BLADES[i], at, Vector2(BLADE_COLUMN - 0.05, HIGH - LOW - 0.07))
	_supplies(kit, wide)
	var made := kit.commit(self, Kit.painted(), ["glow"])
	made["glow"].material_override = Kit.glowing()
	_build_frame()
	_solid(Vector3(0, 0.36, 0.30), Vector3(wide + 0.1, 0.72, 0.60))
	_solid(Vector3(0, 1.72, 0.12), Vector3(wide + 0.1, 2.0, 0.24))


func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "RangeSteel"
	body.collision_layer = 3
	body.collision_mask = 0
	body.position = at
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	add_child(body)


## The class name over each rack, with a lit strip under it and a post at each side.
func _header(kit: Kit, from: float, to: float, title: String, tint: Color) -> void:
	var middle := (from + to) * 0.5
	var wide := to - from
	kit.box(Vector3(middle, 2.54, 0.20), Vector3(wide - 0.04, 0.34, 0.36), tint, Basis.IDENTITY, 0.04)
	# This wall stands in shade, so the faces that must be read are drawn at full colour.
	kit.batch = "glow"
	kit.box(Vector3(middle, 2.54, 0.382), Vector3(wide - 0.14, 0.27, 0.012), tint.darkened(0.12), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	kit.box(Vector3(middle, 2.74, 0.21), Vector3(wide, 0.07, 0.42), NAVY, Basis.IDENTITY, 0.0)
	for x: float in [from, to]:
		kit.box(Vector3(x, 1.52, 0.15), Vector3(0.07, 1.64, 0.20), STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(middle, 0.40, 0.565), Vector3(wide - 0.10, 0.40, 0.02), tint, Basis.IDENTITY, 0.0)
	kit.box(Vector3(middle, 0.50, 0.585), Vector3(0.34, 0.05, 0.03), NAVY, Basis.IDENTITY, 0.0)
	kit.batch = "glow"
	kit.box(Vector3(middle, 2.355, 0.27), Vector3(wide - 0.24, 0.03, 0.10), Color("FFF6DC"), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	_words(title, Vector3(middle, 2.54, 0.394), 84, Color.WHITE)


func _gun_slot(kit: Kit, kind: String, at: Vector3, size: Vector2, tint: Color) -> void:
	_backing(kit, at, size, tint)
	var plate := 0.13
	var shown := _model(kind)
	var box := _bounds(shown)
	var fit := minf(minf((size.x - 0.12) / box.size.x, (size.y - plate - 0.06) / box.size.y), 1.35)
	var middle := box.get_center() * fit
	var rest := at + Vector3(0, plate * 0.5, 0.07)
	shown.scale = Vector3.ONE * fit
	shown.position = rest - middle
	# Two padded hooks hold it off the board.
	for s: float in [-0.27, 0.27]:
		var peg := Vector3(at.x + s * box.size.x * fit, rest.y - 0.02, 0.17)
		kit.box(peg, Vector3(0.045, 0.045, 0.14), STEEL, Basis.IDENTITY, 0.0)
	_name_plate(kit, kind, at, size, tint, 40)
	_keep(kind, at, size)


func _blade_slot(kit: Kit, kind: String, at: Vector3, size: Vector2) -> void:
	_backing(kit, at, size, BLADE_TINT)
	var shown := _model(kind)
	var box := _bounds(shown)
	var fit := minf((size.y - 0.40) / box.size.x, minf(1.5, (size.x - 0.04) / box.size.y))
	# Hung head up, the way a tool board holds them.
	shown.basis = Basis(Vector3.BACK, PI * 0.5).scaled(Vector3.ONE * fit)
	shown.position = at + Vector3(0, 0.08, 0.07) - shown.basis * box.get_center()
	kit.box(Vector3(at.x, at.y - 0.02, 0.17), Vector3(minf(0.22, size.x - 0.1), 0.045, 0.14), STEEL, Basis.IDENTITY, 0.0)
	_name_plate(kit, kind, at, size, BLADE_TINT, 24)
	_keep(kind, at, size)


func _backing(kit: Kit, at: Vector3, size: Vector2, tint: Color) -> void:
	kit.batch = "glow"
	kit.box(Vector3(at.x, at.y, 0.125), Vector3(size.x, size.y, 0.02), tint.lerp(WHITE, 0.58).darkened(0.08), Basis.IDENTITY, 0.0)
	kit.batch = "main"


func _name_plate(kit: Kit, kind: String, at: Vector3, size: Vector2, tint: Color, letters: int) -> void:
	var y := at.y - size.y * 0.5 + 0.065
	kit.box(Vector3(at.x, y, 0.145), Vector3(size.x, 0.13, 0.03), NAVY, Basis.IDENTITY, 0.0)
	kit.box(Vector3(at.x, y - 0.057, 0.15), Vector3(size.x, 0.016, 0.03), tint, Basis.IDENTITY, 0.0)
	var label := String(Weapons.spec(kind)["label"])
	if letters < 40:
		label = label.replace(" ", "\n")
	_words(label, Vector3(at.x, y + 0.008, 0.164), letters, WHITE)


func _keep(kind: String, at: Vector3, size: Vector2) -> void:
	kinds.append(kind)
	_spots.append(at)
	_sizes.append(size)


func _words(text: String, at: Vector3, size: int, color: Color) -> void:
	var words := Label3D.new()
	words.text = text
	words.font_size = size
	words.pixel_size = 0.0022
	words.line_spacing = -8.0
	words.modulate = color
	words.outline_size = 0
	words.double_sided = false
	words.position = at
	words.visibility_range_end = FAR
	add_child(words)


func _model(kind: String) -> Node3D:
	var shown := Node3D.new()
	shown.set_script(Rifle)
	add_child(shown)
	shown.use_saved_build = true
	shown.show_kind(kind)
	# A lamp or a laser left on would sweep the range from the rack.
	for part in shown.find_children("*", "Node3D", true, false):
		if part.name == &"Laser" or part.name == &"Flashlight":
			part.free()
	for part: MeshInstance3D in shown.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 9.0 if part.name.begins_with("Sculpt") else FAR
	return shown


static func _bounds(model: Node3D) -> AABB:
	var whole := AABB()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.visible:
			continue
		var place := Transform3D.IDENTITY
		var at: Node3D = part
		while at != model:
			place = at.transform * place
			at = at.get_parent()
		var box := place * part.mesh.get_aabb()
		whole = whole.merge(box) if whole.has_volume() else box
	return whole


## Ammo cans and boxes along the counter.
func _supplies(kit: Kit, wide: float) -> void:
	var n := floori(wide / COLUMN)
	for i in n:
		var x := -wide * 0.5 + (i + 0.5) * COLUMN
		if i % 2 == 0:
			kit.box(Vector3(x - 0.36, 0.80, 0.45), Vector3(0.32, 0.15, 0.17), OLIVE, Basis.IDENTITY, 0.02)
			kit.box(Vector3(x - 0.36, 0.885, 0.45), Vector3(0.34, 0.03, 0.19), OLIVE.lightened(0.14), Basis.IDENTITY, 0.0)
		else:
			for k in 3:
				kit.box(Vector3(x - 0.42 + k * 0.17, 0.765, 0.46), Vector3(0.14, 0.09, 0.12), WHITE if k % 2 else GOLD, Basis.IDENTITY, 0.0)


# --- Using it -------------------------------------------------------------------------------------

## A gold frame, one unit across, stretched over whichever slot is in reach.
func _build_frame() -> void:
	_frame = MeshInstance3D.new()
	_frame.mesh = QuadMesh.new()
	_frame.material_override = Boot.unshaded(GOLD)
	_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frame.hide()
	add_child(_frame)


## The slot someone at `feet` is looking at, or -1.
func pick(feet: Vector3, eye: Vector3, way: Vector3) -> int:
	var best := -1
	var stand := to_local(feet)
	if stand.z < REACH and stand.z > 0.0:
		var from := to_local(eye)
		var ahead := global_basis.inverse() * way
		var closest := LOOK
		for i in _spots.size():
			if absf(_spots[i].x - stand.x) > 1.7:
				continue
			var facing := ahead.dot((_spots[i] - from).normalized())
			if facing > closest:
				closest = facing
				best = i
	if best != _picked:
		_picked = best
		_frame.visible = best >= 0
		if best >= 0:
			# Just behind the pale backing, so only its edge shows.
			_frame.position = Vector3(_spots[best].x, _spots[best].y, 0.127)
			_frame.scale = Vector3(_sizes[best].x + 0.07, _sizes[best].y + 0.07, 1.0)
	return best
