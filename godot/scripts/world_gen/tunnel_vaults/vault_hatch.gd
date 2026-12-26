extends Node3D
## One way down into the tunnel vaults, as it stands on the surface: a concrete headhouse with
## two steel doors that open for whoever climbs, and beside it a tall vent stack with an amber
## light that shows from kilometres away at night. All of them share their meshes and materials.

const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")

const CONCRETE := Color("A9A99F")
const CONCRETE_DARK := Color("85867F")
const STEEL := Color("5D6870")
const STEEL_DARK := Color("333B42")
const HAZARD := Color("E2A92A")
const KINDS: Dictionary[Color, int] = {
	CONCRETE: Surface.Kind.FORMED, CONCRETE_DARK: Surface.Kind.AGED, STEEL: Surface.Kind.STEEL, STEEL_DARK: Surface.Kind.STEEL,
}
const INK := Color("FFF4D6")
const AMBER := Color("FF9A2E")

const TOP := 9.6  # The middle of the light.
const STACK := Vector3(1.05, 0.0, -2.55)
const DOOR := Vector2(1.06, 2.2)
const FRONT := 1.3
const OPEN := deg_to_rad(112.0)
const SWING := 0.45
const HELD := 2.2

const SEEN := 900.0
const FINE := 220.0
const GLOW_SEEN := 2400.0
const LIT := 45.0

static var _meshes: Dictionary[StringName, Mesh] = {}
static var _coat: ShaderMaterial
static var _glass: ShaderMaterial
static var _glow: ShaderMaterial

var _leaves: Array[Node3D] = []
var _swing: Tween


static func clear() -> void:
	_meshes.clear()
	_coat = null
	Surface.clear()
	_glass = null
	_glow = null


## One switch for all of them, for players who asked for fewer flashes.
static func hold_steady(calm: bool) -> void:
	for paint: ShaderMaterial in [_glass, _glow]:
		if paint:
			paint.set_shader_parameter(&"calm", float(calm))


func setup(i: int, with_looks: bool) -> void:
	name = "Headhouse%d" % i
	transform = Sites.hatch_of(i)
	_make_solid()
	if not with_looks:
		return
	if _coat == null:
		_paint()
		_model()
	_show(&"house", _coat, SEEN)
	_show(&"glass", _glass, SEEN).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := _show(&"glow", _glow, GLOW_SEEN)
	glow.position = STACK + Vector3(0, TOP, 0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# It grows with distance, well past its own box.
	glow.extra_cull_margin = 60.0
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(side * DOOR.x, 0, FRONT - 0.12)
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		leaf.mesh = _meshes[&"left" if side < 0.0 else &"right"]
		leaf.material_override = _coat
		leaf.visibility_range_end = SEEN
		hinge.add_child(leaf)
		_leaves.append(hinge)
	var row := Sites.STATIONS[i]
	_write("TUNNEL VAULT %02d" % (i + 1), Vector3(0, 2.86, FRONT + 0.215), 64, INK)
	_write(String(row["name"]).to_upper(), Vector3(0, 2.58, FRONT + 0.215), 44, Sites.tint_of(i))
	var lamp := OmniLight3D.new()
	lamp.name = "Amber"
	lamp.position = Vector3(0, 3.1, FRONT + 1.3)
	lamp.light_color = AMBER
	lamp.light_energy = 1.7
	lamp.omni_range = 9.0
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = LIT - 10.0
	lamp.distance_fade_length = 10.0
	add_child(lamp)


## Open the doors, and let them fall shut a little later.
func swing() -> void:
	if _leaves.is_empty():
		return
	if _swing and _swing.is_valid():
		_swing.kill()
	_swing = create_tween()
	for k in 2:
		var out := -OPEN if k == 0 else OPEN
		var move := _swing.tween_property(_leaves[k], "rotation:y", out, SWING) if k == 0 else _swing.parallel().tween_property(_leaves[k], "rotation:y", out, SWING)
		move.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_swing.tween_interval(HELD)
	for k in 2:
		var move := _swing.tween_property(_leaves[k], "rotation:y", 0.0, SWING * 1.6) if k == 0 else _swing.parallel().tween_property(_leaves[k], "rotation:y", 0.0, SWING * 1.6)
		move.set_trans(Tween.TRANS_SINE)


func swung() -> float:
	return absf(_leaves[0].rotation.y) if not _leaves.is_empty() else 0.0


func _show(what: StringName, coat: Material, seen: float) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = String(what).capitalize()
	piece.mesh = _meshes[what]
	piece.material_override = coat
	piece.visibility_range_end = seen
	add_child(piece)
	return piece


func _write(words: String, at: Vector3, size: int, tint: Color) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = size
	label.pixel_size = 0.0045
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.visibility_range_end = 90.0
	label.position = at
	add_child(label)


func _make_solid() -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface", "stone")
	add_child(body)
	for part: Array in [[Vector3(0, 1.5, -0.3), Vector3(3.3, 3.2, 3.2)], [STACK + Vector3(0, 4.6, 0), Vector3(1.0, 9.4, 1.0)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		shape.shape = box
		shape.position = part[0]
		body.add_child(shape)


static func _paint() -> void:
	_coat = Surface.painted()
	_glass = ShaderMaterial.new()
	_glass.shader = load("res://scripts/world_gen/tunnel_vaults/vault_lamp.gdshader")
	_glow = ShaderMaterial.new()
	_glow.shader = load("res://scripts/world_gen/tunnel_vaults/vault_beacon.gdshader")
	hold_steady(bool(Settings.get_value("reduced_flashes")))


static func _model() -> void:
	var kit := Kit.new()
	kit.kinds = KINDS
	kit.batch = "house"
	var wide := 1.65
	var back := -1.9
	# The apron, flat enough to walk over.
	kit.box(Vector3(0, 0.0, 0.9), Vector3(4.4, 0.06, 6.0), CONCRETE_DARK, Basis.IDENTITY, 0.0)
	for k in 5:
		kit.box(Vector3(-1.6 + k * 0.8, 0.034, 3.6), Vector3(0.4, 0.01, 0.34), HAZARD, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * (wide - 0.15), 1.45, (FRONT + back) * 0.5), Vector3(0.3, 2.9, FRONT - back), CONCRETE)
		# Buttresses, and the jambs of the doors.
		for z: float in [-1.5, -0.3, 0.9]:
			kit.box(Vector3(side * (wide + 0.1), 1.1, z), Vector3(0.24, 2.2, 0.3), CONCRETE_DARK)
		kit.box(Vector3(side * (DOOR.x + 0.13), DOOR.y * 0.5, FRONT + 0.02), Vector3(0.26, DOOR.y, 0.3), CONCRETE_DARK)
		for k in 6:
			kit.box(Vector3(side * (DOOR.x + 0.13), 0.2 + k * 0.37, FRONT + 0.18), Vector3(0.24, 0.18, 0.02), HAZARD if k % 2 else STEEL_DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.45, back + 0.15), Vector3(wide * 2.0, 2.9, 0.3), CONCRETE)
	kit.box(Vector3(0, 2.72, FRONT + 0.05), Vector3(wide * 2.0, 0.86, 0.3), STEEL_DARK)
	kit.box(Vector3(0, 3.16, -0.2), Vector3(3.8, 0.24, 3.9), CONCRETE)
	kit.box(Vector3(0, 3.36, -0.5), Vector3(2.6, 0.2, 2.6), CONCRETE_DARK)
	# What the open doors show: a lit floor hatch with the head of its ladder.
	kit.box(Vector3(0, 0.05, -0.4), Vector3(2.7, 0.06, 2.7), STEEL_DARK, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0, 0.06, -0.3), Vector3(0, 0.34, -0.3), 0.78, HAZARD, 20)
	kit.tube(Vector3(0, 0.34, -0.3), Vector3(0, 0.36, -0.3), 0.66, Color("0B0E11"), 20)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.26, 0.3, -0.92), Vector3(side * 0.26, 1.45, -0.92), 0.035, STEEL, 8)
	for k in 4:
		kit.tube(Vector3(-0.26, 0.5 + k * 0.3, -0.92), Vector3(0.26, 0.5 + k * 0.3, -0.92), 0.025, STEEL, 6)
	# The stack: a concrete foot, a ribbed steel pipe, louvres and the cage of the light.
	var foot := STACK
	kit.box(foot + Vector3(0, 0.6, 0), Vector3(1.3, 1.2, 1.3), CONCRETE_DARK)
	kit.tube(foot + Vector3(0, 1.2, 0), foot + Vector3(0, 7.6, 0), 0.42, STEEL, 16, 0.36)
	for k in 5:
		kit.tube(foot + Vector3(0, 1.9 + k * 1.25, 0), foot + Vector3(0, 2.03 + k * 1.25, 0), 0.48, HAZARD if k % 2 == 0 else STEEL_DARK, 16)
	for k in 5:
		kit.tube(foot + Vector3(0, 7.6 + k * 0.24, 0), foot + Vector3(0, 7.7 + k * 0.24, 0), 0.62, STEEL_DARK, 16, 0.5)
	kit.tube(foot + Vector3(0, 7.6, 0), foot + Vector3(0, 8.9, 0), 0.34, Color("15191D"), 12)
	kit.tube(foot + Vector3(0, 8.85, 0), foot + Vector3(0, 9.0, 0), 0.6, STEEL_DARK, 16)
	for k in 6:
		var way := Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0)) * 0.47
		kit.tube(foot + way + Vector3(0, 9.0, 0), foot + way + Vector3(0, 10.15, 0), 0.03, STEEL_DARK, 6)
	kit.tube(foot + Vector3(0, 10.15, 0), foot + Vector3(0, 10.27, 0), 0.58, STEEL_DARK, 16, 0.3)
	kit.batch = "glass"
	kit.tube(foot + Vector3(0, 9.0, 0), foot + Vector3(0, 10.15, 0), 0.36, Color.WHITE, 16)
	kit.box(Vector3(0, 2.36, FRONT + 0.22), Vector3(1.9, 0.07, 0.05), Color.WHITE, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.26, 1.5, -1.0), Vector3(0.05, 1.5, 0.12), Color.WHITE, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		# Hung at x = 0, reaching in towards the middle.
		kit.batch = "left" if side < 0.0 else "right"
		var inward := -side
		kit.box(Vector3(inward * DOOR.x * 0.5, DOOR.y * 0.5, 0), Vector3(DOOR.x - 0.02, DOOR.y - 0.02, 0.1), STEEL)
		for y: float in [0.5, 1.6]:
			kit.box(Vector3(inward * DOOR.x * 0.5, y, 0.06), Vector3(DOOR.x - 0.2, 0.62, 0.03), STEEL.darkened(0.18), Basis.IDENTITY, 0.0)
		kit.box(Vector3(inward * DOOR.x * 0.5, 1.06, 0.06), Vector3(DOOR.x - 0.04, 0.2, 0.03), HAZARD, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(inward * (DOOR.x - 0.14), 0.95, 0.12), Vector3(inward * (DOOR.x - 0.14), 1.3, 0.12), 0.025, Color("C9CED2"), 8)
	var made := Node3D.new()
	var parts := kit.commit(made, _coat)
	for part: String in parts:
		_meshes[StringName(part)] = (parts[part] as MeshInstance3D).mesh
	made.free()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(3.0, 3.0)
	_meshes[&"glow"] = sheet
