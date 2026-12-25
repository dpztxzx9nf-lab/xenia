extends RefCounted
## Flat, saturated V1 shapes for the clan-base fortifications. No outlines.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const TIMBER := Color("C4843A")
const TIMBER_DARK := Color("8A5A32")
const STEEL := Color("6E8A9A")
const STEEL_DARK := Color("3E5560")
const CONCRETE := Color("C8C2B4")
const CONCRETE_DARK := Color("8E887C")
const REBAR := Color("8A4030")
const WIRE := Color("4A4E52")
const BAG := Color("D4C48A")
const BAG_DARK := Color("A89462")
const CRACK := Color("2A2118")
const STAKE := Color("7A5A32")
const LOCK_RED := Color("D93A2F")
const LOCK_GREEN := Color("2FBF6A")
const WARM := Color("FFE3A3")
const DEAD := Color("2B2622")
## Over the 1.15 from which the picture grade lets things glow.
const GLOW := 1.7


static func glow_paint(tint: Color, on: bool) -> StandardMaterial3D:
	var skin := Boot.unshaded(tint if on else DEAD)
	if on:
		skin.emission_enabled = true
		skin.emission = tint
		skin.emission_energy_multiplier = GLOW
	return skin


static func stake_row(into: Node3D, long: float) -> void:
	var posts := maxi(roundi(long / 1.2), 2)
	for k in posts + 1:
		var x := lerpf(-long * 0.5, long * 0.5, float(k) / posts)
		Kit.box(into, Vector3(x, 0.28, 0), Vector3(0.1, 0.56, 0.1), STAKE)


static func wall(into: Node3D, long: float, tier: int, wear: int) -> void:
	## wear: 0 intact, 1 battered, 2 breached.
	if wear >= 2:
		_breach(into, long, tier)
		return
	match tier:
		1:
			_timber(into, long, wear)
		2:
			_steel(into, long, wear)
		_:
			_concrete(into, long, wear)
	if wear == 1:
		Kit.box(into, Vector3(-long * 0.18, 1.15, 0.12), Vector3(long * 0.28, 0.08, 0.04), CRACK)
		Kit.box(into, Vector3(long * 0.16, 0.72, -0.12), Vector3(long * 0.22, 0.07, 0.04), CRACK)


static func _timber(into: Node3D, long: float, wear: int) -> void:
	var tint := TIMBER.darkened(0.12 if wear else 0.0)
	Kit.box(into, Vector3(0, 1.15, 0), Vector3(long, 2.3, 0.22), tint)
	var posts := maxi(roundi(long / 1.15), 2)
	for k in posts + 1:
		var x := lerpf(-long * 0.5, long * 0.5, float(k) / posts)
		Kit.box(into, Vector3(x, 1.25, 0), Vector3(0.16, 2.5, 0.28), TIMBER_DARK)
	Kit.box(into, Vector3(0, 2.28, 0), Vector3(long + 0.1, 0.12, 0.3), TIMBER_DARK)


static func _steel(into: Node3D, long: float, wear: int) -> void:
	var tint := STEEL.darkened(0.1 if wear else 0.0)
	Kit.box(into, Vector3(0, 1.2, 0), Vector3(long, 2.4, 0.16), tint)
	var ribs := maxi(roundi(long / 0.38), 4)
	for k in ribs:
		var x := lerpf(-long * 0.46, long * 0.46, float(k) / maxi(ribs - 1, 1))
		Kit.box(into, Vector3(x, 1.2, 0.09), Vector3(0.06, 2.28, 0.05), STEEL_DARK)
	Kit.box(into, Vector3(0, 2.38, 0), Vector3(long + 0.08, 0.1, 0.26), STEEL_DARK)


static func _concrete(into: Node3D, long: float, wear: int) -> void:
	var tint := CONCRETE.darkened(0.08 if wear else 0.0)
	Kit.box(into, Vector3(0, 1.25, 0), Vector3(long, 2.5, 0.32), tint)
	Kit.box(into, Vector3(0, 2.52, 0), Vector3(long + 0.12, 0.14, 0.4), CONCRETE_DARK)
	for k in 3:
		var x := lerpf(-long * 0.32, long * 0.32, float(k) / 2.0)
		Kit.box(into, Vector3(x, 1.25, 0.18), Vector3(0.05, 2.2, 0.04), REBAR)


static func _breach(into: Node3D, long: float, tier: int) -> void:
	var tint := TIMBER_DARK if tier <= 1 else (STEEL_DARK if tier == 2 else CONCRETE_DARK)
	var stub := long * 0.28
	Kit.box(into, Vector3(-long * 0.36, 0.7, 0), Vector3(stub, 1.4, 0.22), tint)
	Kit.box(into, Vector3(long * 0.36, 0.55, 0), Vector3(stub, 1.1, 0.22), tint)
	Kit.box(into, Vector3(-long * 0.12, 0.18, 0.2), Vector3(0.7, 0.28, 0.4), tint.darkened(0.1))
	Kit.box(into, Vector3(long * 0.18, 0.14, -0.15), Vector3(0.55, 0.22, 0.35), CRACK)


static func gate_leaf(into: Node3D, wide: float, tall: float, steel: bool) -> void:
	var tint := STEEL if steel else TIMBER
	var dark := STEEL_DARK if steel else TIMBER_DARK
	Kit.box(into, Vector3(0, tall * 0.5, 0), Vector3(wide, tall, 0.12), tint)
	Kit.box(into, Vector3(0, tall * 0.5, 0.07), Vector3(wide * 0.86, 0.1, 0.04), dark)
	Kit.box(into, Vector3(0, tall * 0.22, 0.07), Vector3(wide * 0.86, 0.1, 0.04), dark)


static func wire_strip(into: Node3D, long: float) -> void:
	Kit.box(into, Vector3(0, 0.42, 0), Vector3(long, 0.08, 0.08), WIRE)
	Kit.box(into, Vector3(0, 0.72, 0), Vector3(long, 0.08, 0.08), WIRE)
	var posts := maxi(roundi(long / 1.1), 2)
	for k in posts + 1:
		var x := lerpf(-long * 0.5, long * 0.5, float(k) / posts)
		Kit.box(into, Vector3(x, 0.5, 0), Vector3(0.08, 1.0, 0.08), STEEL_DARK)
		Kit.box(into, Vector3(x, 0.92, 0.08), Vector3(0.18, 0.06, 0.18), WIRE)


static func sandbags(into: Node3D) -> void:
	## Two stacks with a firing slit between them.
	for side: float in [-1.0, 1.0]:
		for row in 3:
			for k in 3:
				var tint := BAG.darkened(0.08 * ((k + row) % 3))
				Kit.box(into, Vector3(side * (0.72 + k * 0.42), 0.16 + row * 0.28, 0), Vector3(0.4, 0.26, 0.5), tint if row < 2 else BAG_DARK)


static func tower(into: Node3D, tall: float) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			Kit.box(into, Vector3(x * 1.15, tall * 0.5, z * 1.15), Vector3(0.18, tall, 0.18), TIMBER_DARK)
	Kit.box(into, Vector3(0, tall, 0), Vector3(2.7, 0.16, 2.7), TIMBER)
	for way: float in [-1.0, 1.0]:
		Kit.box(into, Vector3(way * 1.28, tall + 0.55, 0), Vector3(0.1, 0.95, 2.5), TIMBER)
		Kit.box(into, Vector3(0, tall + 0.55, way * 1.28), Vector3(2.5, 0.95, 0.1), TIMBER)
	Kit.box(into, Vector3(0, tall + 1.55, 0), Vector3(2.9, 0.12, 2.9), TIMBER_DARK)


static func flood_head(into: Node3D) -> MeshInstance3D:
	Kit.box(into, Vector3(0, 0.55, 0), Vector3(0.12, 1.1, 0.12), STEEL_DARK)
	Kit.box(into, Vector3(0, 1.15, -0.08), Vector3(0.55, 0.32, 0.22), Color("E2B02A"))
	var lens := Kit.box(into, Vector3(0, 1.15, -0.2), Vector3(0.42, 0.24, 0.05), DEAD)
	lens.name = "Lens"
	return lens
