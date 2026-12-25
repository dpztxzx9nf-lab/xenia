extends RefCounted
## Bold, clean convoy and world-boss shapes in flat saturated paint. No outlines.
## Weak-point vents, floodlights and tracers sit above the AgX glow cut.

const WorldGrade := preload("res://scripts/world_grade.gd")

const OLIVE := Color("4E5A34")
const OLIVE_DARK := Color("2F3820")
const STEEL := Color("8A939C")
const ARMOR := Color("4A5560")
const ARMOR_DARK := Color("2C333A")
const PLATE := Color("6A7380")
const RUST := Color("8A4A28")
const CHAR := Color("2A2420")
const RUBBER := Color("1A1816")
const GLASS := Color("2C3844")
const CREAM := Color("E8E0C8")
const SKIN := Color("C48A62")
const VEST := Color("3A4248")
const SHIELD := Color("5A646E")
const CRATE := Color("3E4A38")
const CRATE_BAND := Color("C4A15A")
const FLOOD := Color("FFE7A8")
const VENT := Color("FF6A2A")
const ENGINE := Color("FF8A2A")
const TRACER := Color("FFD24A")
const FUEL := Color("E23A3A")
const SMOKE := Color("F08A32")
const FLARE := Color("FF3A1A")
const ROTOR := Color("3A424C")
const HULL := Color("4A5A62")

const GLOW_FLOOD := 2.8
const GLOW_VENT := 2.6
const GLOW_ENGINE := 2.7
const GLOW_TRACER := 3.0
const GLOW_SMOKE := 2.5
const GLOW_CRATE := 2.2
const GLOW_FIRE := 3.1

## Realistic scale caps, in metres. Nothing here is a giant.
const CAPTAIN_HEIGHT := 1.82
const BASTION_LENGTH := 7.4
const VALKYRIE_LENGTH := 9.6
const VALKYRIE_ROTOR := 11.2


static func matte(tint: Color) -> StandardMaterial3D:
	return Boot.matte(tint)


static func glow(tint: Color, energy: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.emission_enabled = true
	paint.emission = WorldGrade.hot(tint)
	paint.emission_energy_multiplier = energy
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.roughness = 0.4
	return paint


static func box(size: Vector3, tint: Color, lit := false, energy := GLOW_FLOOD) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _piece(mesh, glow(tint, energy) if lit else matte(tint))


static func cyl(radius: float, height: float, tint: Color, lit := false, energy := GLOW_FLOOD) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return _piece(mesh, glow(tint, energy) if lit else matte(tint))


static func _piece(mesh: Mesh, coat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	return piece


static func mesh_bounds(root: Node3D) -> AABB:
	var box := AABB()
	var started := false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D:
			var piece := node as MeshInstance3D
			if piece.mesh == null:
				continue
			var local := piece.mesh.get_aabb()
			var xf := piece.global_transform if piece.is_inside_tree() else piece.transform
			if root.is_inside_tree() and piece.is_inside_tree():
				xf = root.global_transform.affine_inverse() * piece.global_transform
			else:
				xf = _local_to(root, piece)
			var world := xf * local
			if not started:
				box = world
				started = true
			else:
				box = box.merge(world)
	return box


static func _local_to(root: Node3D, piece: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var walk: Node = piece
	while walk != null and walk != root:
		if walk is Node3D:
			xf = (walk as Node3D).transform * xf
		walk = walk.get_parent()
	return xf


static func gun_truck() -> Node3D:
	var root := Node3D.new()
	root.name = "GunTruck"
	var hull := box(Vector3(2.55, 1.45, 6.6), ARMOR)
	hull.position.y = 1.12
	root.add_child(hull)
	var cab := box(Vector3(2.4, 1.15, 1.85), ARMOR_DARK)
	cab.position = Vector3(0, 2.05, 2.05)
	root.add_child(cab)
	var glass := box(Vector3(2.05, 0.52, 0.08), GLASS)
	glass.position = Vector3(0, 2.18, 2.96)
	root.add_child(glass)
	var stripe := box(Vector3(2.58, 0.14, 6.65), CRATE_BAND)
	stripe.position.y = 1.22
	root.add_child(stripe)
	var grille := box(Vector3(1.7, 0.55, 0.1), VENT, true, GLOW_VENT)
	grille.name = "Radiator"
	grille.position = Vector3(0, 1.15, 3.32)
	root.add_child(grille)
	var turret := cyl(0.42, 0.38, STEEL)
	turret.position = Vector3(0, 2.55, -0.4)
	root.add_child(turret)
	var barrel := box(Vector3(0.1, 0.1, 1.35), CHAR)
	barrel.position = Vector3(0, 2.58, 0.45)
	root.add_child(barrel)
	var lamp_l := box(Vector3(0.22, 0.16, 0.12), FLOOD, true, GLOW_FLOOD)
	lamp_l.name = "FloodL"
	lamp_l.position = Vector3(-0.85, 2.35, 2.95)
	root.add_child(lamp_l)
	var lamp_r := box(Vector3(0.22, 0.16, 0.12), FLOOD, true, GLOW_FLOOD)
	lamp_r.name = "FloodR"
	lamp_r.position = Vector3(0.85, 2.35, 2.95)
	root.add_child(lamp_r)
	_axles(root, 1.22, [2.15, 0.15, -2.05], 0.48)
	var door_l := box(Vector3(1.12, 1.28, 0.1), ARMOR_DARK)
	door_l.name = "DoorL"
	door_l.position = Vector3(-0.58, 1.12, -3.32)
	root.add_child(door_l)
	var door_r := box(Vector3(1.12, 1.28, 0.1), ARMOR_DARK)
	door_r.name = "DoorR"
	door_r.position = Vector3(0.58, 1.12, -3.32)
	root.add_child(door_r)
	return root


static func escort_truck() -> Node3D:
	var root := Node3D.new()
	root.name = "EscortTruck"
	var hull := box(Vector3(2.15, 1.05, 5.15), OLIVE)
	hull.position.y = 0.92
	root.add_child(hull)
	var cab := box(Vector3(2.05, 0.95, 1.7), OLIVE_DARK)
	cab.position = Vector3(0, 1.72, 1.45)
	root.add_child(cab)
	var glass := box(Vector3(1.75, 0.42, 0.07), GLASS)
	glass.position = Vector3(0, 1.82, 2.28)
	root.add_child(glass)
	var lamp := box(Vector3(0.18, 0.12, 0.1), FLOOD, true, GLOW_FLOOD)
	lamp.position = Vector3(0, 1.55, 2.55)
	root.add_child(lamp)
	_axles(root, 1.02, [1.55, -1.45], 0.4)
	return root


static func _axles(root: Node3D, half_w: float, zs: Array, radius: float) -> void:
	for side in [-1.0, 1.0]:
		for z in zs:
			var wheel := cyl(radius, 0.28, RUBBER)
			wheel.rotation_degrees = Vector3(0, 0, 90)
			wheel.position = Vector3(side * half_w, radius, z)
			root.add_child(wheel)


static func captain() -> Node3D:
	var root := Node3D.new()
	root.name = "IroncladCaptain"
	var hips := box(Vector3(0.38, 0.22, 0.24), VEST)
	hips.position.y = 0.92
	root.add_child(hips)
	var torso := box(Vector3(0.46, 0.58, 0.28), ARMOR)
	torso.position.y = 1.28
	root.add_child(torso)
	var plate := box(Vector3(0.5, 0.42, 0.08), PLATE)
	plate.position = Vector3(0, 1.32, 0.16)
	root.add_child(plate)
	var head := box(Vector3(0.22, 0.24, 0.22), SKIN)
	head.position.y = 1.7
	root.add_child(head)
	var helm := box(Vector3(0.26, 0.14, 0.26), ARMOR_DARK)
	helm.position.y = 1.82
	root.add_child(helm)
	for side in [-1.0, 1.0]:
		var leg := box(Vector3(0.14, 0.82, 0.16), VEST)
		leg.position = Vector3(side * 0.12, 0.41, 0)
		root.add_child(leg)
		var arm := box(Vector3(0.12, 0.52, 0.12), ARMOR)
		arm.position = Vector3(side * 0.32, 1.22, 0.02)
		root.add_child(arm)
	var shield := box(Vector3(0.72, 1.22, 0.08), SHIELD)
	shield.name = "Shield"
	shield.position = Vector3(-0.28, 1.05, 0.38)
	root.add_child(shield)
	var rifle := box(Vector3(0.08, 0.1, 0.72), CHAR)
	rifle.position = Vector3(0.28, 1.22, 0.28)
	root.add_child(rifle)
	var pack := box(Vector3(0.32, 0.38, 0.16), ARMOR_DARK)
	pack.position = Vector3(0, 1.32, -0.22)
	root.add_child(pack)
	var vent_l := box(Vector3(0.08, 0.16, 0.06), VENT, true, GLOW_VENT)
	vent_l.name = "VentL"
	vent_l.position = Vector3(-0.08, 1.38, -0.32)
	root.add_child(vent_l)
	var vent_r := box(Vector3(0.08, 0.16, 0.06), VENT, true, GLOW_VENT)
	vent_r.name = "VentR"
	vent_r.position = Vector3(0.08, 1.38, -0.32)
	root.add_child(vent_r)
	return root


static func bastion_rig() -> Node3D:
	var root := Node3D.new()
	root.name = "BastionRig"
	var hull := box(Vector3(2.7, 1.7, 7.2), ARMOR)
	hull.position.y = 1.25
	root.add_child(hull)
	var cab := box(Vector3(2.5, 1.2, 1.9), ARMOR_DARK)
	cab.position = Vector3(0, 2.25, 2.25)
	root.add_child(cab)
	var glass := box(Vector3(2.1, 0.5, 0.08), GLASS)
	glass.position = Vector3(0, 2.38, 3.18)
	root.add_child(glass)
	var skirt_l := box(Vector3(0.12, 0.85, 5.4), PLATE)
	skirt_l.name = "PlateL"
	skirt_l.position = Vector3(-1.42, 1.05, -0.2)
	root.add_child(skirt_l)
	var skirt_r := box(Vector3(0.12, 0.85, 5.4), PLATE)
	skirt_r.name = "PlateR"
	skirt_r.position = Vector3(1.42, 1.05, -0.2)
	root.add_child(skirt_r)
	var manifold := box(Vector3(0.18, 0.28, 1.4), FUEL, true, GLOW_VENT)
	manifold.name = "Manifold"
	manifold.position = Vector3(1.28, 1.15, -1.6)
	root.add_child(manifold)
	var turret := cyl(0.55, 0.42, STEEL)
	turret.position = Vector3(0, 2.85, -0.3)
	root.add_child(turret)
	var spot := box(Vector3(0.28, 0.22, 0.28), FLOOD, true, GLOW_FLOOD)
	spot.name = "Spotlight"
	spot.position = Vector3(0, 3.12, -0.3)
	root.add_child(spot)
	var barrel := box(Vector3(0.12, 0.12, 1.6), CHAR)
	barrel.position = Vector3(0, 2.88, 0.7)
	root.add_child(barrel)
	_axles(root, 1.28, [2.3, 0.4, -2.2], 0.52)
	return root


static func valkyrie() -> Node3D:
	var root := Node3D.new()
	root.name = "Valkyrie"
	var fuselage := cyl(0.72, 7.4, HULL)
	fuselage.rotation_degrees = Vector3(90, 0, 0)
	fuselage.position.y = 1.55
	root.add_child(fuselage)
	var nose := cyl(0.42, 1.6, ARMOR_DARK)
	nose.rotation_degrees = Vector3(90, 0, 0)
	nose.position = Vector3(0, 1.5, 4.2)
	root.add_child(nose)
	var glass := box(Vector3(0.9, 0.42, 0.7), GLASS)
	glass.position = Vector3(0, 1.85, 3.3)
	root.add_child(glass)
	var tail := box(Vector3(0.18, 0.18, 2.4), HULL)
	tail.position = Vector3(0, 1.7, -4.4)
	root.add_child(tail)
	var fin := box(Vector3(0.1, 1.15, 0.7), ARMOR_DARK)
	fin.position = Vector3(0, 2.25, -5.3)
	root.add_child(fin)
	var mast := cyl(0.12, 0.7, STEEL)
	mast.position = Vector3(0, 2.45, 0.2)
	root.add_child(mast)
	var rotor := box(Vector3(VALKYRIE_ROTOR, 0.06, 0.28), ROTOR)
	rotor.name = "Rotor"
	rotor.position = Vector3(0, 2.82, 0.2)
	root.add_child(rotor)
	var rotor_b := box(Vector3(0.28, 0.06, VALKYRIE_ROTOR * 0.92), ROTOR)
	rotor_b.position = Vector3(0, 2.82, 0.2)
	root.add_child(rotor_b)
	for side in [-1.0, 1.0]:
		var pod := cyl(0.28, 1.35, ARMOR)
		pod.rotation_degrees = Vector3(90, 0, 0)
		pod.position = Vector3(side * 1.15, 1.85, -0.4)
		root.add_child(pod)
		var glow_pod := box(Vector3(0.18, 0.18, 0.22), ENGINE, true, GLOW_ENGINE)
		glow_pod.name = "EngineL" if side < 0.0 else "EngineR"
		glow_pod.position = Vector3(side * 1.15, 1.85, -1.15)
		root.add_child(glow_pod)
		var skid := box(Vector3(0.08, 0.08, 3.4), STEEL)
		skid.position = Vector3(side * 0.85, 0.18, 0.2)
		root.add_child(skid)
	var lamp := box(Vector3(0.22, 0.16, 0.22), FLOOD, true, GLOW_FLOOD)
	lamp.name = "SearchLamp"
	lamp.position = Vector3(0, 1.05, 2.4)
	root.add_child(lamp)
	return root


static func vault_crate() -> Node3D:
	var root := Node3D.new()
	root.name = "VaultCrate"
	var body := box(Vector3(1.25, 0.82, 0.95), CRATE)
	body.position.y = 0.41
	root.add_child(body)
	var band := box(Vector3(1.3, 0.1, 1.0), CRATE_BAND)
	band.position.y = 0.41
	root.add_child(band)
	var lid := box(Vector3(1.28, 0.1, 0.98), OLIVE)
	lid.name = "Lid"
	lid.position.y = 0.86
	root.add_child(lid)
	var lamp := box(Vector3(0.16, 0.12, 0.16), FLOOD, true, GLOW_CRATE)
	lamp.name = "Beacon"
	lamp.position = Vector3(0, 0.98, 0)
	root.add_child(lamp)
	return root


static func smoke_puff() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.55
	mesh.bottom_radius = 0.22
	mesh.height = 2.4
	mesh.radial_segments = 8
	var piece := MeshInstance3D.new()
	piece.name = "Smoke"
	piece.mesh = mesh
	piece.position.y = 1.4
	var paint := glow(SMOKE, GLOW_SMOKE)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(SMOKE, 0.42)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	piece.material_override = paint
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


static func tracer() -> MeshInstance3D:
	var shot := box(Vector3(0.06, 0.06, 1.4), TRACER, true, GLOW_TRACER)
	shot.name = "Tracer"
	shot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shot
