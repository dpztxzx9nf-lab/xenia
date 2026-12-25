extends Node3D
## Something out of a loot crate: a weapon, ammo, an armor plate or a medkit. It jumps out in
## an arc, then hovers and turns over a ring of light until someone takes it.

const Kit := preload("res://scripts/map_kit.gd")
const Drops := preload("res://scripts/zrounds_drops.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")

enum Kind { WEAPON, AMMO, ARMOR, MEDKIT }

const POP_TIME := 0.62
## Nobody can take it until it has been seen.
const READY_AFTER := 0.85
const HOVER := 0.98
const SHOWN_AT := 1.3  # When it has turned to face whoever opened the crate.
const TINTS: Array[Color] = [Color("5FD36B"), Color("FFB72E"), Color("35B6FF"), Color("FF4557")]
## How rare a weapon is shows in its light: common green, rare violet, heavy orange.
const TIERS: Array[Color] = [Color("5FD36B"), Color("A96BFF"), Color("FF7A2E")]
const RARE: Array[String] = ["m4", "ak", "scar", "rattler", "mac1014", "deagle", "svch", "crossbow"]
const HEAVY: Array[String] = ["bolt", "cal50", "lmg_tan", "rpg"]

const BRASS := Color("F0A92E")
const COPPER := Color("D0662C")
const OLIVE := Color("5E7434")
const CREAM := Color("FFF1D0")
const WHITE := Color("F8F6F0")
const RED := Color("E02A3C")
const INK := Color("242C3A")

var kind := Kind.AMMO
var weapon := ""
var rarity := Rarity.Tier.COMMON
var age := 0.0
## Told once already that there is no use for it.
var refused := false

var _model: Node3D
var _ring: MeshInstance3D
var _beam: Node3D
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _facing := 0.0
var _leaving := false

static var _meshes: Dictionary[int, Mesh] = {}
static var _paints: Dictionary[int, StandardMaterial3D] = {}
static var _rings: Dictionary[Color, StandardMaterial3D] = {}


## Out of the crate at `from`, to hover at `to`. The ring lies `drop` metres under that.
## It lands with its broad side the way `facing` looks. All of it is in the parent's space.
func setup(what: Kind, gun: String, from: Vector3, to: Vector3, drop: float, facing: float, tier := -1) -> void:
	kind = what
	weapon = gun
	rarity = _tier_for(what, gun, tier)
	add_to_group("loot")
	_from = from
	_to = to
	_facing = facing
	position = from
	if kind == Kind.WEAPON:
		_model = _gun(gun)
	else:
		var shown := MeshInstance3D.new()
		shown.mesh = mesh_of(kind)
		shown.material_override = paint_of(kind)
		_model = shown
	add_child(_model)
	_ring = MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(1.15, 1.15)
	_ring.mesh = sheet
	_ring.material_override = ring_of(tint())
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position.y = -drop + 0.05
	_ring.scale = Vector3.ONE * 0.01
	add_child(_ring)
	_beam = Beam.new()
	_beam.setup(rarity)
	_beam.position.y = -drop
	add_child(_beam)
	_pose()


func tint() -> Color:
	return Rarity.color_of(rarity)


func rarity_name() -> String:
	return Rarity.tier_name(rarity)


func pickup_card() -> String:
	if kind == Kind.WEAPON:
		return "Pick Up %s [%s]" % [Weapons.spec(weapon).get("label", weapon), rarity_name()]
	return "Pick Up %s [%s]" % [["", "Ammo", "Armor Plate", "Medkit"][kind], rarity_name()]


static func _tier_for(what: Kind, gun: String, tier: int) -> int:
	if tier >= 0:
		return Rarity.clamp_tier(tier)
	if what == Kind.WEAPON:
		return Rarity.Tier.RARE if gun in HEAVY else (Rarity.Tier.UNCOMMON if gun in RARE else Rarity.Tier.COMMON)
	if what == Kind.AMMO:
		return Rarity.Tier.COMMON
	return Rarity.Tier.UNCOMMON


func is_ready() -> bool:
	return age >= READY_AFTER and not _leaving


## Taken, or tidied away: it shrinks to nothing and goes.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	var going := create_tween().set_parallel()
	going.tween_property(_model, "scale", Vector3.ONE * 0.01, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	going.tween_property(_ring, "scale", Vector3.ONE * 0.01, 0.16)
	if _beam:
		going.tween_property(_beam, "scale", Vector3.ONE * 0.01, 0.16)
	going.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	age += delta
	_pose()


func _pose() -> void:
	var part := clampf(age / POP_TIME, 0.0, 1.0)
	var along := 1.0 - pow(1.0 - part, 2.0)
	position = _from.lerp(_to, along) + Vector3.UP * sin(part * PI) * 0.55
	if _leaving:
		return
	var settled := smoothstep(POP_TIME, POP_TIME + 0.4, age)
	_model.position.y = 0.055 * sin(age * 2.3) * settled
	_model.rotation.y = _facing + (age - SHOWN_AT) * 1.1 - (1.0 - part) * 5.0
	_model.scale = Vector3.ONE * lerpf(0.3, 1.0, minf(part * 1.6, 1.0))
	_ring.scale = Vector3.ONE * maxf(settled * (1.0 + 0.05 * sin(age * 3.1)), 0.01)


# Models, each about half a metre across and centred

## The real weapon, small enough to turn over a crate and big enough to know at a glance.
static func _gun(gun: String) -> Node3D:
	var pivot := Node3D.new()
	var shown := Node3D.new()
	shown.set_script(Rifle)
	pivot.add_child(shown)
	shown.show_kind(gun)
	var box := _bounds(shown, Transform3D.IDENTITY)
	var fit := clampf(0.86 / maxf(box.get_longest_axis_size(), 0.05), 0.75, 1.7)
	# Tipped up a little, like something on show.
	shown.transform = Transform3D(Basis(Vector3.BACK, 0.2).scaled(Vector3.ONE * fit), Vector3.ZERO)
	shown.position = -(shown.basis * box.get_center())
	return pivot


static func _bounds(node: Node, pose: Transform3D) -> AABB:
	var found := AABB()
	for child in node.get_children():
		if child is not Node3D:
			continue
		var there: Transform3D = pose * (child as Node3D).transform
		var part := _bounds(child, there)
		if child is MeshInstance3D and (child as MeshInstance3D).mesh and (child as MeshInstance3D).visible:
			var own: AABB = there * (child as MeshInstance3D).mesh.get_aabb()
			part = part.merge(own) if part.has_surface() else own
		if part.has_surface():
			found = found.merge(part) if found.has_surface() else part
	return found


static func mesh_of(what: Kind) -> Mesh:
	if not _meshes.has(what):
		var kit := Kit.new()
		kit.ground_shade = false
		match what:
			Kind.AMMO: _ammo(kit)
			Kind.ARMOR: _armor(kit)
			_: _medkit(kit)
		var holder := Node3D.new()
		_meshes[what] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[what]


## Lit a little from within, so it reads in the shade of a hangar.
static func paint_of(what: Kind) -> StandardMaterial3D:
	if not _paints.has(what):
		var paint := Kit.painted()
		paint.roughness = 0.55
		paint.metallic_specular = 0.4
		paint.emission_enabled = true
		paint.emission = TINTS[what]
		paint.emission_energy_multiplier = 0.14
		_paints[what] = paint
	return _paints[what]


## A soft disc with one bright band.
static func ring_of(colour: Color) -> StandardMaterial3D:
	if not _rings.has(colour):
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.62, 0.7, 0.74, 0.82, 0.86, 1.0])
		fade.colors = PackedColorArray([Color(colour, 0.4), Color(colour, 0.12), Color(colour, 0.2), Color(colour, 0.95), Color(colour, 0.95), Color(colour, 0.14), Color(colour, 0.0)])
		var spread := GradientTexture2D.new()
		spread.width = 128
		spread.height = 128
		spread.gradient = fade
		spread.fill = GradientTexture2D.FILL_RADIAL
		spread.fill_from = Vector2(0.5, 0.5)
		spread.fill_to = Vector2(1.0, 0.5)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_texture = spread
		_rings[colour] = glow
	return _rings[colour]


static func _ammo(kit: Kit) -> void:
	kit.box(Vector3(0, -0.09, 0), Vector3(0.5, 0.2, 0.26), OLIVE, Basis.IDENTITY, 0.028)
	kit.box(Vector3(0, -0.09, 0), Vector3(0.12, 0.215, 0.275), BRASS, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -0.18, 0), Vector3(0.52, 0.035, 0.28), INK, Basis.IDENTITY, 0.0)
	for i in 5:
		for z: float in [-0.062, 0.062]:
			var foot := Vector3(-0.18 + i * 0.09, -0.01, z)
			kit.tube(foot, foot + Vector3(0, 0.13, 0), 0.036, BRASS, 10)
			kit.tube(foot + Vector3(0, 0.13, 0), foot + Vector3(0, 0.225, 0), 0.031, COPPER, 10, 0.006)


## The plate the zombie rounds use, so armor is one thing everywhere, with a bright edge.
static func _armor(kit: Kit) -> void:
	Drops._plate(kit)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.243, 0.075, 0), Vector3(0.03, 0.38, 0.12), Color("4FE0FF"), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.303, 0), Vector3(0.4, 0.03, 0.12), Color("4FE0FF"), Basis.IDENTITY, 0.0)


static func _medkit(kit: Kit) -> void:
	kit.box(Vector3(0, -0.02, 0), Vector3(0.48, 0.34, 0.2), WHITE, Basis.IDENTITY, 0.045)
	kit.box(Vector3(0, 0.055, 0), Vector3(0.49, 0.024, 0.21), INK.lightened(0.45), Basis.IDENTITY, 0.0)
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * 0.2, -0.02, 0), Vector3(0.1, 0.35, 0.215), RED, Basis.IDENTITY, 0.03)
		kit.tube(Vector3(x * 0.09, 0.14, 0), Vector3(x * 0.075, 0.205, 0), 0.016, INK, 8)
	kit.tube(Vector3(-0.085, 0.205, 0), Vector3(0.085, 0.205, 0), 0.02, INK, 8)
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(0, -0.03, way * 0.104), Vector3(0.2, 0.068, 0.022), RED, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, -0.03, way * 0.104), Vector3(0.068, 0.2, 0.022), RED, Basis.IDENTITY, 0.0)


static func clear() -> void:
	_meshes.clear()
	_paints.clear()
	_rings.clear()
