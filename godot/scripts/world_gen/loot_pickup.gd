extends Node3D
## Something that came out of whatever was opened: a weapon, ammo, armor, a medkit, hardware, food and
## so on. It jumps out in an arc. A weapon then hovers and turns in the light of its condition, and
## everything else drops to the ground and lies there until someone takes it.

const Kit := preload("res://scripts/map_kit.gd")
const Drops := preload("res://scripts/zrounds_drops.gd")
const Display := preload("res://scripts/weapon_display.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")
const Wear := preload("res://scripts/gun_wear.gd")
const Glow := preload("res://scripts/world_gen/rarity_glow.gd")

const Goods := preload("res://scripts/trade/goods.gd")
const Materials := preload("res://scripts/trade/materials.gd")
const Small := preload("res://scripts/world_gen/loot_small_meshes.gd")
const PropaneMeshes := preload("res://scripts/flamethrower/propane_meshes.gd")

enum Kind { WEAPON, AMMO, ARMOR, MEDKIT, HARDWARE, SCRAP, BANDAGE, FOOD, SKIN, ANTIBIOTICS, GOODS }
const NAMES: Array[String] = ["", "Ammo", "Armor Plate", "Medkit", "Hardware", "Scrap", "Field Bandage", "Food", "Weapon Skin", "Antibiotics", "Goods"]

const POP_TIME := 0.62
## Nobody can take it until it has been seen.
const READY_AFTER := 0.85
const A_STEP := 0.35
const HOVER := 0.98
## The plate and the medkit are drawn large. This makes them life size: a plate that fits a
## chest and a first aid case that fits a hand.
const LIFE := {Kind.ARMOR: Vector3(0.54, 0.54, 0.36), Kind.MEDKIT: Vector3(0.62, 0.62, 0.62)}
## Ammunition that only its own guns take: the gun it goes by, what one is called that takes it, and the name.
const OWN_KIND := {"40mm": ["m79", "a launcher", "40mm Grenades"], "propane": ["flamethrower", "a flamethrower", "Propane Bottles"]}
const RING := 0.9
const POOL := 0.75
## How high the middle of each lies when it is on the ground, and how it is turned there.
const LIES := {Kind.AMMO: 0.107, Kind.ARMOR: 0.045, Kind.MEDKIT: 0.118}
const FLAT := {Kind.ARMOR: -PI * 0.5}
const BOUNCE := 0.13  # Metres that it comes up again,
const BOUNCE_TIME := 0.26  # and seconds that it takes.
const CLEAR := 0.32  # From the middle of it to the foot of its light.
const SHOWN_AT := 1.3  # When it has turned to face whoever opened the crate.
const TINTS: Array[Color] = [Color("5FD36B"), Color("FFB72E"), Color("35B6FF"), Color("FF4557"), Color("9DB7C9"), Color("D4A054"), Color("F2EFE6"), Color("E0A860"), Color("E86BFF"), Color("FF9A4A"), Color("E9C98F")]
## How rare a weapon is shows in its light: common green, rare violet, heavy orange.
const TIERS: Array[Color] = [Color("5FD36B"), Color("A96BFF"), Color("FF7A2E")]
const RARE: Array[String] = ["m4", "ak", "scar", "rattler", "aug", "tavor", "mac1014", "spas12", "deagle", "honeybadger", "galil", "mcx_spear", "vss", "ksg", "staccato", "mini14", "lever3030", "svch", "crossbow", "bow"]
const HEAVY: Array[String] = ["bolt", "cal50", "lmg_tan", "rpg", "m79", "mgl", "flamethrower"]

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
## The rounds in a weapon that a player put down, and the spare ones with it. -1 is a fresh one.
var rounds := Vector2i(-1, -1)
var dirt := 0.0  # How dirty that one is, see gun_wear.gd.
## How much of it there is: hardware, scrap, points of armor, rounds. 0 is the usual amount.
var count := 0
var which := ""  # Of food and goods.
var fitted := []  # The Gunsmith parts that are on a gun.
var why := "Loot"  # What the wallet writes down.
var passing := false  # Out of something that was opened. It is tidied away after a while.
## In a shared world a thing goes to one player only, so whoever wants it has to ask first. This asks.
var ask: Callable
## Where the player stood when it came down within their reach, see walked_up().
var waits_for := Vector3.INF
var met := false

var _model: Node3D
var _shown: Node3D  # The weapon itself.
var _ring: MeshInstance3D
var _beam: Node3D
var _light: Node3D  # Behind a weapon, in the colour of its condition.
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _facing := 0.0
var _leaving := false

static var _meshes: Dictionary[int, Mesh] = {}
static var _paints: Dictionary[int, StandardMaterial3D] = {}
static var _rings: Dictionary[Color, StandardMaterial3D] = {}
static var _pools: Dictionary[Color, StandardMaterial3D] = {}


## Out of the crate at `from`, to hover at `to`. The ring lies `drop` metres under that.
## It lands with its broad side the way `facing` looks. All of it is in the parent's space.
func setup(what: Kind, gun: String, from: Vector3, to: Vector3, drop: float, facing: float, tier := -1, parts := []) -> void:
	kind = what
	weapon = gun
	fitted = GunParts.clean(gun, parts)
	rarity = _tier_for(what, gun, tier)
	add_to_group("loot")
	_from = from
	_to = to
	_facing = facing
	position = from
	if kind == Kind.WEAPON:
		_model = _gun(gun, fitted)
		_shown.worn = Wear.look(rarity, 0.0)
		Glow.dress(_model, rarity)
		var size := Display.bounds(_model, Transform3D.IDENTITY).size
		_light = Glow.light(rarity, maxf(size.x, size.y))
		add_child(_light)
	else:
		var shown := MeshInstance3D.new()
		var caliber := String(Weapons.spec(which).get("caliber", "")) if kind == Kind.AMMO else ""
		shown.mesh = _grenades() if caliber == "40mm" else _bottles(count > 1) if caliber == "propane" else mesh_of(kind) if kind < Kind.HARDWARE else Small.mesh_of(which if kind == Kind.GOODS else Kind.keys()[kind].to_lower(), which, count)
		shown.material_override = paint_of(kind)
		shown.scale = LIFE.get(kind, Vector3.ONE)
		shown.rotation.x = FLAT.get(kind, 0.0)
		_model = Node3D.new()
		_model.add_child(shown)
		_to += Vector3.UP * (float(LIES.get(kind, 0.0)) - drop)
		drop = LIES.get(kind, 0.0)
	add_child(_model)
	if kind >= Kind.HARDWARE:
		_ring = MeshInstance3D.new()
		var pool := PlaneMesh.new()
		pool.size = Vector2.ONE * POOL
		_ring.mesh = pool
		_ring.material_override = _pool_of(tint())
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.visibility_range_end = Beam.CULL
		_ring.position.y = 0.03
		add_child(_ring)
		_pose()
		return
	_ring = MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * RING
	_ring.mesh = sheet
	_ring.material_override = ring_of(tint())
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position.y = -drop + 0.05
	_ring.scale = Vector3.ONE * 0.01
	_ring.visible = kind != Kind.WEAPON  # The light of its rarity lies there.
	add_child(_ring)
	_beam = Beam.new()
	_beam.setup(rarity, drop + (0.0 if kind == Kind.WEAPON else CLEAR), kind != Kind.WEAPON)
	_beam.position.y = -drop
	add_child(_beam)
	_pose()


func tint() -> Color:
	return TINTS[kind] if kind >= Kind.HARDWARE else Beam.colour_of(rarity, kind != Kind.WEAPON)


func rarity_name() -> String:
	return Rarity.tier_name(rarity)


func pickup_card() -> String:
	if kind == Kind.WEAPON:
		return "Pick Up %s [%s]" % [Weapons.spec(weapon).get("label", weapon), rarity_name()]
	return "Pick Up " + label()


func label() -> String:
	match kind:
		Kind.HARDWARE: return "%d Hardware" % count
		Kind.GOODS: return Goods.label(which) + ("  ×%d" % count if count > 1 else "")
		Kind.SCRAP: return Materials.words(Materials.from_scrap(count)).capitalize()
		Kind.FOOD: return Small.Food.label(which) + ("  ×%d" % count if count > 1 else "")
		Kind.BANDAGE, Kind.ANTIBIOTICS: return NAMES[kind] + ("  ×%d" % count if count > 1 else "")
	return NAMES[kind]


static func _tier_for(what: Kind, gun: String, tier: int) -> int:
	if tier >= 0:
		return Rarity.clamp_tier(tier)
	if what == Kind.WEAPON:
		return Rarity.Tier.RARE if gun in HEAVY else (Rarity.Tier.UNCOMMON if gun in RARE else Rarity.Tier.COMMON)
	if what == Kind.AMMO or what >= Kind.HARDWARE:
		return Rarity.Tier.COMMON
	return Rarity.Tier.UNCOMMON


## Whether somebody who stands at `here` has walked up to `thing`, which lies in the same space.
## What comes down right where they stand stays there until they take a step.
static func walked_up(thing: Node3D, here: Vector3, near: bool) -> bool:
	if not near:
		thing.met = true
		return false
	if not thing.met:
		if not thing.waits_for.is_finite():
			thing.waits_for = here
		thing.met = thing.waits_for.distance_to(here) > A_STEP
	return thing.met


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
	if _light:
		going.tween_property(_light, "scale", Vector3.ONE * 0.01, 0.16)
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
	if _light:
		_light.position.y = _model.position.y
	_model.rotation.y = _facing + (age - SHOWN_AT) * 1.1 - (1.0 - part) * 5.0
	if kind != Kind.WEAPON:
		_lie(part)
	_model.scale = Vector3.ONE * lerpf(0.3, 1.0, minf(part * 1.6, 1.0))
	_ring.scale = Vector3.ONE * maxf(settled * (1.0 + 0.05 * sin(age * 3.1)), 0.01)


## It tumbles through the air, comes up once more from the ground and then keeps still.
func _lie(part: float) -> void:
	var up := clampf((age - POP_TIME) / BOUNCE_TIME, 0.0, 1.0)
	_model.position.y = sin(up * PI) * BOUNCE
	_model.rotation = Vector3((1.0 - part) * 4.6, _facing - (1.0 - up) * 0.7 - (1.0 - part) * 3.0, sin(up * PI) * 0.35)


# Models, all of them life size and centred

## The real weapon, as big as it is in the hand.
func _gun(gun: String, parts := []) -> Node3D:
	var pivot := Node3D.new()
	var shown := Display.model(gun, false, parts)
	pivot.add_child(shown)
	_shown = shown
	var box := Display.bounds(shown, Transform3D.IDENTITY)
	# Tipped up a little, like something on show.
	shown.basis = Basis(Vector3.BACK, 0.2).scaled(shown.scale)
	shown.position = -(shown.basis * box.get_center())
	return pivot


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


## A bandolier's worth of 40 mm rounds standing in their tray.
static func _grenades() -> Mesh:
	if not _meshes.has(-1):
		var kit := Kit.new()
		kit.ground_shade = false
		kit.box(Vector3(0, -0.075, 0), Vector3(0.20, 0.05, 0.14), OLIVE.darkened(0.15), Basis.IDENTITY, 0.010)
		kit.box(Vector3(0, -0.045, 0), Vector3(0.205, 0.012, 0.145), INK, Basis.IDENTITY, 0.0)
		for x: float in [-0.058, 0.0, 0.058]:
			for z: float in [-0.030, 0.030]:
				var foot := Vector3(x, -0.050, z)
				kit.tube(foot, foot + Vector3(0, 0.052, 0), 0.0215, WHITE.darkened(0.30), 12)
				kit.tube(foot + Vector3(0, 0.052, 0), foot + Vector3(0, 0.072, 0), 0.0205, OLIVE, 12)
				kit.tube(foot + Vector3(0, 0.072, 0), foot + Vector3(0, 0.106, 0), 0.0200, BRASS, 12, 0.008)
		var holder := Node3D.new()
		_meshes[-1] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[-1]


## Green camping gas, one or two of them.
static func _bottles(two: bool) -> Mesh:
	var key := -3 if two else -2
	if not _meshes.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		for x: float in [-0.056, 0.056] if two else [0.0]:
			PropaneMeshes.small_bottle(kit, Vector3(x, -0.1, 0.0))
		var holder := Node3D.new()
		_meshes[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[key]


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


static func _pool_of(colour: Color) -> StandardMaterial3D:
	if not _pools.has(colour):
		_pools[colour] = Beam._coat(Beam.soft_disc(), Color(colour, 0.5))
	return _pools[colour]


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


## A steel ammunition can, open, with three rows of rifle rounds standing in it.
static func _ammo(kit: Kit) -> void:
	kit.box(Vector3(0, -0.02, 0), Vector3(0.30, 0.16, 0.16), OLIVE, Basis.IDENTITY, 0.014)
	kit.box(Vector3(0, -0.02, 0), Vector3(0.07, 0.168, 0.168), BRASS, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -0.095, 0), Vector3(0.31, 0.02, 0.17), INK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.055, 0), Vector3(0.31, 0.016, 0.17), OLIVE.darkened(0.25), Basis.IDENTITY, 0.0)
	for i in 9:
		for z: float in [-0.046, 0.0, 0.046]:
			var foot := Vector3(-0.12 + i * 0.03, 0.055, z)
			kit.tube(foot, foot + Vector3(0, 0.042, 0), 0.011, BRASS, 8)
			kit.tube(foot + Vector3(0, 0.042, 0), foot + Vector3(0, 0.072, 0), 0.009, COPPER, 8, 0.002)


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
	_pools.clear()
	Small.clear()
