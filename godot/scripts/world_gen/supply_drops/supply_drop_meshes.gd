extends RefCounted
## The shapes of everything that comes down by parachute, and of the convoy. The crate, the canopy and
## the aircraft are each one mesh, built once. Only lamps and fire glow. No outlines.

const MapKit := preload("res://scripts/map_kit.gd")
const WorldStyle := preload("res://scripts/world_gen/surfaces/world_style.gd")

const STEEL := Color("8A939C")
const ARMOR := Color("4A5560")
const ARMOR_DARK := Color("2C333A")
const RUST := Color("8A4A28")
const CHAR := Color("2A2420")
const RUBBER := Color("1A1816")
const GREEN := Color("66713F")
const GREEN_DARK := Color("4C5530")
const CHARCOAL := Color("2B2E30")
const WEB := Color("DB6420")  # Straps, and every other panel of the canopy.
const CREAM := Color("E9DEC4")
const LINING := Color("C9B793")
const WOOD := Color("9A7449")
const FOAM := Color("3A3D42")
const FOAM_DEEP := Color("1E2023")
const PLANE := Color("7C868F")
const PLANE_DARK := Color("4A535C")
const SMOKE := Color("E5702A")
const BEACON := Color("FFB03A")
const FLARE := Color("FF3A1A")
const GLASS := Color("2C3844")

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


# The crate

const CRATE_SIZE := Vector3(1.56, 1.06, 1.1)  # What a body or a wall of it is as large as.
const HINGE := Vector3(0, 0.88, -0.5)
const OPEN_AT := deg_to_rad(-106.0)
const LAMP_AT := Vector3(0.6, 0.72, 0.585)

static var _shapes: Dictionary[StringName, Array] = {}  # name -> [mesh, coat]


## A hard case on a pallet, strapped down. "Lid" turns about its hinge. "BeaconLed" blinks.
static func crate() -> Node3D:
	var root := Node3D.new()
	root.name = "Crate"
	root.add_child(_shape(&"crate", _draw_crate))
	var lid := _shape(&"lid", _draw_lid)
	lid.name = "Lid"
	lid.position = HINGE
	root.add_child(lid)
	for side: float in [-1.0, 1.0]:
		var words := Label3D.new()
		words.text = "SUPPLY"
		words.font_size = 96
		words.pixel_size = 0.15 / 96.0
		words.modulate = CREAM
		words.outline_size = 0
		words.shaded = true
		words.double_sided = false
		words.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		words.position = Vector3(0, 0.53, side * 0.527)
		words.rotation.y = 0.0 if side > 0.0 else PI
		words.visibility_range_end = 60.0
		root.add_child(words)
	var lamp := box(Vector3(0.07, 0.07, 0.05), BEACON, true, GLOW_BEACON)
	lamp.name = "BeaconLed"
	lamp.position = LAMP_AT
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lamp)
	return root


## Swings the lid up and back, a little too far at first.
static func open_lid(of: Node3D) -> void:
	var lid := of.get_node_or_null("Lid") as Node3D if of else null
	if lid == null or not lid.is_inside_tree():
		return
	var swing := lid.create_tween()
	swing.tween_property(lid, "rotation:x", OPEN_AT, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func _draw_crate(kit: MapKit) -> void:
	# The pallet: three runners and the boards across them.
	for x: float in [-0.62, 0.0, 0.62]:
		kit.box(Vector3(x, 0.045, 0), Vector3(0.13, 0.11, 1.1), WOOD.darkened(0.12), Basis.IDENTITY, 0.0)
	for i in 6:
		kit.box(Vector3(-0.65 + i * 0.26, 0.12, 0), Vector3(0.22, 0.045, 1.1), WOOD.darkened(0.08 * (i % 2)), Basis.IDENTITY, 0.0)
	# The case is hollow: a floor and four walls.
	kit.box(Vector3(0, 0.18, 0), Vector3(1.4, 0.08, 0.96), GREEN_DARK)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0, 0.51, side * 0.475), Vector3(1.44, 0.72, 0.1), GREEN, Basis.IDENTITY, 0.02)
		kit.box(Vector3(side * 0.67, 0.51, 0), Vector3(0.1, 0.72, 0.9), GREEN, Basis.IDENTITY, 0.02)
		# Pressed ribs, above and below the words and across the ends.
		for y: float in [0.27, 0.77]:
			kit.box(Vector3(0, y, side * 0.535), Vector3(1.2, 0.06, 0.03), GREEN_DARK, Basis.IDENTITY, 0.0)
			kit.box(Vector3(side * 0.73, y, 0), Vector3(0.03, 0.06, 0.74), GREEN_DARK, Basis.IDENTITY, 0.0)
		for x: float in [-1.0, 1.0]:
			kit.box(Vector3(x * 0.685, 0.51, side * 0.49), Vector3(0.12, 0.74, 0.12), CHARCOAL, Basis.IDENTITY, 0.02)
		# A handle at each end.
		for z: float in [-0.17, 0.17]:
			kit.box(Vector3(side * 0.745, 0.53, z), Vector3(0.05, 0.09, 0.05), CHARCOAL, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(side * 0.775, 0.53, -0.19), Vector3(side * 0.775, 0.53, 0.19), 0.019, STEEL, 8)
		# Straps from the pallet to the rim, with a buckle in front.
		for x: float in [-0.42, 0.42]:
			kit.box(Vector3(x, 0.5, side * 0.548), Vector3(0.085, 0.72, 0.02), WEB, Basis.IDENTITY, 0.0)
	for x: float in [-0.42, 0.42]:
		kit.box(Vector3(x, 0.68, 0.565), Vector3(0.13, 0.09, 0.03), STEEL, Basis.IDENTITY, 0.0)
	# What the lamp sits in.
	kit.box(LAMP_AT - Vector3(0, 0, 0.03), Vector3(0.12, 0.12, 0.05), CHARCOAL, Basis.IDENTITY, 0.0)
	# Packing foam with the shapes of what it held.
	kit.box(Vector3(0, 0.44, 0), Vector3(1.24, 0.44, 0.85), FOAM_DEEP, Basis.IDENTITY, 0.0)
	for piece: Rect2 in [
			Rect2(-0.62, -0.425, 1.24, 0.08), Rect2(-0.62, 0.345, 1.24, 0.08), Rect2(-0.62, -0.345, 0.07, 0.69), Rect2(0.55, -0.345, 0.07, 0.69),
			Rect2(-0.55, -0.02, 1.1, 0.07), Rect2(-0.55, -0.345, 0.3, 0.1), Rect2(-0.12, -0.13, 0.5, 0.11), Rect2(-0.2, 0.05, 0.07, 0.295), Rect2(0.17, 0.05, 0.07, 0.295)]:
		var middle := piece.get_center()
		kit.box(Vector3(middle.x, 0.71, middle.y), Vector3(piece.size.x, 0.1, piece.size.y), FOAM, Basis.IDENTITY, 0.0)


## About its hinge, closed.
static func _draw_lid(kit: MapKit) -> void:
	kit.ground_shade = false
	kit.box(Vector3(0, 0.055, 0.5), Vector3(1.48, 0.11, 1.04), GREEN, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, -0.006, 0.5), Vector3(1.22, 0.03, 0.8), FOAM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.125, 0.5), Vector3(0.6, 0.035, 0.62), GREEN_DARK, Basis.IDENTITY, 0.0)
	for x: float in [-0.42, 0.42]:
		kit.box(Vector3(x, 0.117, 0.5), Vector3(0.085, 0.02, 1.08), WEB, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x, 0.045, 1.035), Vector3(0.085, 0.14, 0.02), WEB, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(x - 0.07, 0.0, -0.035), Vector3(x + 0.07, 0.0, -0.035), 0.022, STEEL, 8)
	for x: float in [-1.0, 1.0]:
		for z: float in [0.03, 0.97]:
			kit.box(Vector3(x * 0.685, 0.055, z), Vector3(0.13, 0.125, 0.13), CHARCOAL, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, -0.01, 1.045), Vector3(0.2, 0.17, 0.05), STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -0.03, 1.075), Vector3(0.09, 0.05, 0.02), CHARCOAL, Basis.IDENTITY, 0.0)


# The parachute

const CANOPY := 4.6  # From the middle of the cloth to its hem,
const CANOPY_HIGH := 2.5
const CANOPY_AT := 6.8  # and how far above the foot of the crate the hem hangs.
const GORES := 18


## Open, over a crate that stands at its foot.
static func parachute() -> Node3D:
	var root := Node3D.new()
	root.name = "Parachute"
	var cloth := _shape(&"canopy", _draw_canopy)
	cloth.name = "Canopy"
	root.add_child(cloth)
	return root


static func _draw_canopy(kit: MapKit) -> void:
	kit.ground_shade = false
	for gore in GORES:
		var tint := WEB if gore % 2 == 0 else CREAM
		for half in 2:
			for row in 6:
				var a := _cloth(gore * 2 + half, row)
				var b := _cloth(gore * 2 + half + 1, row)
				var c := _cloth(gore * 2 + half + 1, row + 1)
				var d := _cloth(gore * 2 + half, row + 1)
				var out := (a + c) * 0.5 - Vector3(0, CANOPY_AT - 1.5, 0)
				kit.quad(a, b, c, d, out, tint)
				var gap := out.normalized() * 0.03
				kit.quad(a - gap, b - gap, c - gap, d - gap, -out, LINING if gore % 2 == 0 else LINING.lightened(0.12))
		# Every third seam carries a line to one of the four corners of the load.
		if gore % 3 == 0 or gore % 3 == 1 and gore % 2 == 0:
			var hem := _cloth(gore * 2, 6)
			var hook := Vector3(0.6 * (1.0 if hem.x > 0.0 else -1.0), 1.0, 0.42 * (1.0 if hem.z > 0.0 else -1.0))
			kit.tube(hem, hook, 0.016, CREAM, 4, -1.0, false)


## Rows run from the vent down to the hem. The cloth bulges between its seams.
static func _cloth(half_gore: int, row: int) -> Vector3:
	var bulge := 1.0 if half_gore % 2 else 0.0
	var part := lerpf(0.07, 1.0, row / 6.0)
	var turn := TAU * half_gore / (GORES * 2.0)
	var out := CANOPY * sin(part * PI * 0.54) * (1.0 + 0.035 * bulge * part)
	return Vector3(cos(turn) * out, CANOPY_AT + CANOPY_HIGH * cos(part * PI * 0.5) + (0.16 * bulge if row == 6 else 0.05 * bulge), sin(turn) * out)


# The aircraft

## A high-winged freighter with four propellers. Its nose is at +z.
static func aircraft() -> Node3D:
	var root := Node3D.new()
	root.name = "Aircraft"
	root.add_child(_shape(&"aircraft", _draw_aircraft))
	for x: float in [-7.2, -3.7, 3.7, 7.2]:
		var blades := _shape(&"blades", _draw_blades)
		blades.name = "Blades"
		blades.position = Vector3(x, 1.35, 3.55)
		root.add_child(blades)
	return root


static func spin(plane: Node3D, by: float) -> void:
	for blades in plane.get_children():
		if blades.name.begins_with("Blades") or blades.name.contains("Blades"):
			(blades as Node3D).rotation.z += by


static func _draw_aircraft(kit: MapKit) -> void:
	kit.ground_shade = false
	var sections: Array[Vector3] = [Vector3(0.45, 0.2, 9.4), Vector3(1.25, 0.05, 8.2), Vector3(1.75, 0.0, 6.2), Vector3(1.75, 0.0, -2.4), Vector3(1.2, 0.55, -6.4), Vector3(0.35, 1.15, -10.4)]  # Radius, height, place.
	for i in sections.size() - 1:
		var a := sections[i]
		var b := sections[i + 1]
		kit.tube(Vector3(0, a.y, a.z), Vector3(0, b.y, b.z), a.x, PLANE, 16, b.x, i == 0 or i == sections.size() - 2)
	kit.box(Vector3(0, 0.75, 7.55), Vector3(1.7, 0.6, 1.3), GLASS, Basis(Vector3.RIGHT, 0.45))
	for side: float in [-1.0, 1.0]:
		var wing: Array[Vector3] = [Vector3(side * 0.4, 1.75, 2.9), Vector3(side * 13.5, 2.0, 2.0), Vector3(side * 13.5, 2.0, 0.6), Vector3(side * 0.4, 1.75, -0.5)]
		_slab(kit, wing, 0.32, PLANE_DARK)
		var tail: Array[Vector3] = [Vector3(side * 0.1, 1.5, -8.0), Vector3(side * 5.0, 1.6, -8.9), Vector3(side * 5.0, 1.6, -9.9), Vector3(side * 0.1, 1.5, -10.2)]
		_slab(kit, tail, 0.2, PLANE_DARK)
		for x: float in [3.7, 7.2]:
			kit.tube(Vector3(side * x, 1.35, -0.4), Vector3(side * x, 1.35, 3.4), 0.3, PLANE_DARK, 12, 0.48)
		kit.box(Vector3(side * 1.75, -1.25, 0.2), Vector3(0.8, 0.9, 4.6), PLANE_DARK)
	var fin: Array[Vector3] = [Vector3(0, 1.4, -6.6), Vector3(0, 5.6, -9.4), Vector3(0, 5.6, -10.7), Vector3(0, 1.4, -10.3)]
	_slab(kit, fin, 0.22, PLANE_DARK, Vector3.RIGHT)
	# The ramp is down.
	kit.box(Vector3(0, -1.75, -4.6), Vector3(2.3, 0.14, 3.4), CHARCOAL, Basis(Vector3.RIGHT, -0.42), 0.0)


static func _slab(kit: MapKit, outline: Array[Vector3], thick: float, tint: Color, up := Vector3.UP) -> void:
	var lift := up * thick * 0.5
	kit.quad(outline[0] + lift, outline[1] + lift, outline[2] + lift, outline[3] + lift, up, tint)
	kit.quad(outline[0] - lift, outline[1] - lift, outline[2] - lift, outline[3] - lift, -up, tint)
	var middle := (outline[0] + outline[2]) * 0.5
	for i in 4:
		var a := outline[i]
		var b := outline[(i + 1) % 4]
		kit.quad(a - lift, b - lift, b + lift, a + lift, (a + b) * 0.5 - middle, tint)


static func _draw_blades(kit: MapKit) -> void:
	kit.ground_shade = false
	kit.tube(Vector3(0, 0, -0.1), Vector3(0, 0, 0.45), 0.26, CHARCOAL, 10, 0.05)
	for i in 4:
		var turn := Basis(Vector3.BACK, TAU * i / 4.0)
		kit.box(turn * Vector3(0, 0.95, 0.1), Vector3(0.22, 1.7, 0.05), CHARCOAL, turn, 0.0)


# Signals

static func canister() -> Node3D:
	return _shape(&"canister", func(kit: MapKit) -> void:
		kit.tube(Vector3.ZERO, Vector3(0, 0.2, 0), 0.05, GREEN, 12)
		kit.tube(Vector3(0, 0.06, 0), Vector3(0, 0.11, 0), 0.053, WEB, 12)
		kit.tube(Vector3(0, 0.2, 0), Vector3(0, 0.235, 0), 0.034, STEEL, 10))


## A parachute flare high up: a small burning star with a wide, soft glow, under its own canopy.
static func sky_star(tint: Color) -> MeshInstance3D:
	var core := SphereMesh.new()
	core.radius = 0.45
	core.height = 0.9
	core.radial_segments = 12
	core.rings = 6
	var star := _piece(core, glow(tint, GLOW_SKY))
	star.name = "SkyFlare"
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE
	halo.mesh = sheet
	var coat := ShaderMaterial.new()
	coat.shader = preload("res://shaders/flare_star.gdshader")
	coat.set_shader_parameter(&"tint", tint)
	halo.material_override = coat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.extra_cull_margin = 200.0
	star.add_child(halo)
	var cloth := _shape(&"canopy", _draw_canopy)
	cloth.scale = Vector3.ONE * 0.4
	star.add_child(cloth)
	return star


## One of the shapes above. It is drawn the first time it is asked for.
static func _shape(named: StringName, draw: Callable) -> MeshInstance3D:
	if not _shapes.has(named):
		var kit := MapKit.new()
		draw.call(kit)
		var holder := Node3D.new()
		var made: MeshInstance3D = kit.commit(holder, null)["main"]
		_shapes[named] = [made.mesh, WorldStyle.loose(0.72)]
		holder.free()
	var piece := MeshInstance3D.new()
	piece.name = String(named).capitalize()
	piece.mesh = _shapes[named][0]
	piece.material_override = _shapes[named][1]
	return piece


# The convoy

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
