extends RefCounted
## Bold, clean supply-drop and convoy shapes in flat saturated paint, with AgX glow on
## smoke, beacons and fire. No outlines.

const OLIVE := Color("5F6A3A")
const OLIVE_DARK := Color("3E4628")
const CRATE := Color("C4A15A")
const CRATE_DARK := Color("8A6A32")
const STEEL := Color("8A939C")
const ARMOR := Color("4A5560")
const ARMOR_DARK := Color("2C333A")
const RUST := Color("8A4A28")
const CHAR := Color("2A2420")
const RUBBER := Color("1A1816")
const CHUTE := Color("E8E0C8")
const CHUTE_BAND := Color("E36A1F")
const SMOKE := Color("F08A32")
const BEACON := Color("FFB03A")
const FLARE := Color("FF3A1A")
const PLANE := Color("6A7380")
const PLANE_DARK := Color("3A424C")
const GLASS := Color("2C3844")

const GLOW_SMOKE := 2.6
const GLOW_BEACON := 2.8
const GLOW_FIRE := 3.1
const GLOW_SKY := 3.4
const NIGHT_FLARE := Color("FF3A1A")
const SKY_AMBER := Color("FFB03A")


static func matte(tint: Color) -> StandardMaterial3D:
	return Boot.matte(tint)


static func glow(tint: Color, energy: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.emission_enabled = true
	paint.emission = Color(tint.r, tint.g, tint.b)
	paint.emission_energy_multiplier = energy
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.roughness = 0.4
	return paint


static func smoke_paint() -> StandardMaterial3D:
	var paint := glow(SMOKE, GLOW_SMOKE)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(SMOKE, 0.42)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint


static func box(size: Vector3, tint: Color, lit := false, energy := GLOW_BEACON) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _piece(mesh, glow(tint, energy) if lit else matte(tint))


static func cyl(radius: float, height: float, tint: Color, lit := false, energy := GLOW_BEACON) -> MeshInstance3D:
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


static func crate() -> Node3D:
	var root := Node3D.new()
	root.name = "Crate"
	var body := box(Vector3(1.35, 0.92, 1.05), CRATE)
	body.position.y = 0.46
	root.add_child(body)
	var band := box(Vector3(1.4, 0.1, 1.1), CRATE_DARK)
	band.position.y = 0.46
	root.add_child(band)
	var lid := box(Vector3(1.38, 0.1, 1.08), OLIVE)
	lid.name = "Lid"
	lid.position.y = 0.96
	root.add_child(lid)
	var latch := box(Vector3(0.18, 0.16, 0.08), STEEL)
	latch.position = Vector3(0, 0.78, 0.54)
	root.add_child(latch)
	return root


static func parachute() -> Node3D:
	var root := Node3D.new()
	root.name = "Parachute"
	var canopy := cyl(2.35, 0.18, CHUTE)
	canopy.position.y = 4.6
	root.add_child(canopy)
	var band := cyl(2.4, 0.08, CHUTE_BAND)
	band.position.y = 4.48
	root.add_child(band)
	for i in 6:
		var angle := float(i) * TAU / 6.0
		var line := box(Vector3(0.035, 3.5, 0.035), Color("D8D0B8"))
		line.position = Vector3(cos(angle) * 1.15, 2.7, sin(angle) * 1.15)
		line.rotation = Vector3(sin(angle) * 0.28, 0.0, -cos(angle) * 0.28)
		root.add_child(line)
	return root


static func aircraft() -> Node3D:
	var root := Node3D.new()
	root.name = "Aircraft"
	var fuselage := cyl(1.15, 11.5, PLANE)
	fuselage.rotation_degrees = Vector3(90, 0, 0)
	root.add_child(fuselage)
	var nose := cyl(0.72, 2.2, PLANE_DARK)
	nose.rotation_degrees = Vector3(90, 0, 0)
	nose.position.z = 6.4
	root.add_child(nose)
	var wing := box(Vector3(16.5, 0.22, 2.6), PLANE_DARK)
	wing.position = Vector3(0, 0.15, 0.4)
	root.add_child(wing)
	var tail := box(Vector3(5.4, 0.16, 1.5), PLANE)
	tail.position = Vector3(0, 0.2, -5.2)
	root.add_child(tail)
	var fin := box(Vector3(0.16, 2.4, 1.6), PLANE_DARK)
	fin.position = Vector3(0, 1.3, -5.3)
	root.add_child(fin)
	var glass := box(Vector3(1.3, 0.55, 1.4), GLASS)
	glass.position = Vector3(0, 0.7, 3.6)
	root.add_child(glass)
	return root


static func smoke_column(tall := 86.0, wide := 2.15) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = wide * 0.62
	mesh.bottom_radius = wide * 0.22
	mesh.height = tall
	mesh.radial_segments = 10
	var piece := MeshInstance3D.new()
	piece.name = "Smoke"
	piece.mesh = mesh
	piece.position.y = tall * 0.5
	piece.material_override = smoke_paint()
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


static func beacon_lamp() -> MeshInstance3D:
	var lamp := box(Vector3(0.22, 0.22, 0.22), BEACON, true, GLOW_BEACON)
	lamp.name = "BeaconLed"
	return lamp


static func night_flare() -> MeshInstance3D:
	var lamp := cyl(0.16, 0.42, NIGHT_FLARE, true, GLOW_FIRE)
	lamp.name = "NightFlare"
	return lamp


## A tall unshaded streak that reads from the far side of a valley. No textures.
static func sky_flare(tall := 118.0, tint := SKY_AMBER) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.55
	mesh.bottom_radius = 1.35
	mesh.height = tall
	mesh.radial_segments = 8
	var piece := MeshInstance3D.new()
	piece.name = "SkyFlare"
	piece.mesh = mesh
	piece.position.y = tall * 0.5 + 2.4
	piece.material_override = glow(tint, GLOW_SKY)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


static func armored_truck() -> Node3D:
	var root := Node3D.new()
	root.name = "ArmoredTruck"
	var hull := box(Vector3(2.35, 1.55, 5.6), ARMOR)
	hull.position.y = 1.05
	root.add_child(hull)
	var cab := box(Vector3(2.2, 1.15, 1.7), ARMOR_DARK)
	cab.position = Vector3(0, 1.85, 1.7)
	root.add_child(cab)
	var glass := box(Vector3(1.9, 0.55, 0.08), GLASS)
	glass.position = Vector3(0, 2.05, 2.52)
	root.add_child(glass)
	var stripe := box(Vector3(2.4, 0.16, 5.65), Color("C4A15A"))
	stripe.position.y = 1.15
	root.add_child(stripe)
	for side in [-1.0, 1.0]:
		for z in [1.7, -1.6]:
			var wheel := cyl(0.42, 0.28, RUBBER)
			wheel.rotation_degrees = Vector3(0, 0, 90)
			wheel.position = Vector3(side * 1.15, 0.42, z)
			root.add_child(wheel)
	var door_l := box(Vector3(1.05, 1.35, 0.1), ARMOR_DARK)
	door_l.name = "DoorL"
	door_l.position = Vector3(-0.55, 1.05, -2.82)
	root.add_child(door_l)
	var door_r := box(Vector3(1.05, 1.35, 0.1), ARMOR_DARK)
	door_r.name = "DoorR"
	door_r.position = Vector3(0.55, 1.05, -2.82)
	root.add_child(door_r)
	return root


static func escort_wreck() -> Node3D:
	var root := Node3D.new()
	root.name = "EscortWreck"
	root.rotation_degrees = Vector3(0, 18, 78)
	var hull := box(Vector3(1.85, 0.7, 4.2), RUST)
	hull.position.y = 0.55
	root.add_child(hull)
	var cabin := box(Vector3(1.6, 0.7, 1.7), CHAR)
	cabin.position = Vector3(0, 1.15, -0.2)
	root.add_child(cabin)
	var hood := box(Vector3(1.7, 0.12, 1.2), RUST)
	hood.position = Vector3(0.15, 0.95, 1.45)
	hood.rotation_degrees = Vector3(-32, 0, 8)
	root.add_child(hood)
	var wheel := cyl(0.34, 0.22, RUBBER)
	wheel.rotation_degrees = Vector3(0, 0, 90)
	wheel.position = Vector3(1.15, 0.18, 1.2)
	root.add_child(wheel)
	var lost := cyl(0.34, 0.22, RUBBER)
	lost.position = Vector3(-1.35, 0.12, -1.4)
	root.add_child(lost)
	return root


static func road_flare() -> Node3D:
	var root := Node3D.new()
	root.name = "RoadFlare"
	var stick := cyl(0.035, 0.42, Color("2A2A2E"))
	stick.position.y = 0.21
	root.add_child(stick)
	var ember := cyl(0.05, 0.12, FLARE, true, GLOW_FIRE)
	ember.name = "Ember"
	ember.position.y = 0.46
	root.add_child(ember)
	return root
