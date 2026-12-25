extends RefCounted
## What settlers wear and use: a work apron or a vest in the colour of their job, a hat, a tool in
## the hand, the bunks they sleep in and the shortwave set they answered. The clothes are made to
## measure with the raiders' tailor, so they fit the same bodies, and nobody is scaled.

const Kit := preload("res://scripts/map_kit.gd")
const Crew := preload("res://scripts/crew_skin.gd")
const Tailor := preload("res://scripts/raiders/raider_mesh.gd")

const STEEL := Color("8C97A3")
const DARK := Color("2B3440")
const TIMBER := Color("9A6236")
const TIMBER_DARK := Color("6E4425")
const LINEN := Color("EFE3C8")
const BLANKETS: Array[Color] = [Color("C8483A"), Color("2F7FA8"), Color("D99A2B"), Color("3F8F5C"), Color("7C5AA8"), Color("C46A34")]
const RED := Color("E3392B")

static var _made: Dictionary = {}
static var _tools: Dictionary = {}
static var _skins: Dictionary = {}


## Dresses a body that mockup_human.gd has set up. What it wore before comes off.
static func dress(humanoid: Node3D, skin_id: String, role_key: String, tint: Color) -> void:
	var skeleton: Skeleton3D = humanoid._dst
	if skeleton == null:
		return
	for old in skeleton.get_children():
		if old.has_meta(&"settler_kit"):
			skeleton.remove_child(old)
			old.queue_free()
	var body: MeshInstance3D
	for part in humanoid.find_children("*", "MeshInstance3D", true, false):
		if part.is_in_group(Crew.GROUP):
			body = part
	if body == null:
		return
	var key := skin_id + "/" + role_key
	if not _made.has(key):
		if not _skins.has(skin_id):
			_skins[skin_id] = body.mesh.generate_triangle_mesh()
		var skin: TriangleMesh = _skins[skin_id]
		var chest := skeleton.get_bone_global_rest(skeleton.find_bone("spine_03")).origin
		var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
		var waist := skeleton.get_bone_global_rest(skeleton.find_bone("spine_01")).origin
		_made[key] = [_chest(skin, chest, role_key, tint), _head(skin, head, role_key, tint), null if role_key in ["guard", "none"] else _waist(skin, waist, tint)]
	_hang(skeleton, "spine_03", _made[key][0], "SettlerWear")
	_hang(skeleton, "Head", _made[key][1], "SettlerHat")
	if _made[key][2]:
		_hang(skeleton, "spine_01", _made[key][2], "SettlerApron")
	var tool := _tool(role_key)
	if tool:
		var mount := BoneAttachment3D.new()
		mount.bone_name = "hand_r"
		mount.set_meta(&"settler_kit", true)
		skeleton.add_child(mount)
		var shown := MeshInstance3D.new()
		shown.name = "SettlerTool"
		shown.mesh = tool
		shown.material_override = Tailor.paint()
		# The hand bone runs along +y to the fingers; the grip lies in the palm.
		shown.position = Vector3(0, 0.085, 0.02)
		mount.add_child(shown)


static func _hang(skeleton: Skeleton3D, bone: String, mesh: Mesh, title: String) -> void:
	Tailor._hang(skeleton, bone, mesh, Tailor.paint(), title).get_parent().set_meta(&"settler_kit", true)


static func _chest(skin: TriangleMesh, chest: Vector3, role_key: String, tint: Color) -> Mesh:
	var tool := Tailor._new_tool()
	var kit := Tailor._new_kit()
	var low := chest.y - 0.20
	var under := chest.y + 0.015
	var top := chest.y + 0.125
	var off := 0.017
	var dark := tint.darkened(0.28)
	var front := chest.z + Tailor._reach(skin, Vector3(0, chest.y - 0.02, chest.z), Vector3.BACK, 0.24, 0.12) + off
	if role_key == "guard":
		Tailor._sheet(tool, skin, chest, [low, lerpf(low, under, 0.5), under], -PI, PI, 36, off, 0.215, tint)
		for side: float in [0.0, PI]:
			Tailor._sheet(tool, skin, chest, [low + 0.02, under, lerpf(under, top, 0.5), top], side - 0.72, side + 0.72, 12, off + 0.008, 0.24, tint.lightened(0.1))
		for i in 3:
			kit.box(Vector3((i - 1) * 0.078, chest.y - 0.115, front + 0.022), Vector3(0.07, 0.13, 0.04), dark, Basis.IDENTITY, 0.012)
		kit.box(Vector3(0, chest.y + 0.045, front + 0.012), Vector3(0.17, 0.05, 0.012), LINEN, Basis.IDENTITY, 0.0)
	else:
		# An apron: a wide bib down to the hips, and a band round the waist that is tied behind.
		Tailor._sheet(tool, skin, chest, [chest.y - 0.16, chest.y - 0.05, under, lerpf(under, top, 0.5), top], -0.70, 0.70, 14, off + 0.004, 0.24, tint)
		kit.box(Vector3(0, chest.y - 0.08, front + 0.010), Vector3(0.17, 0.10, 0.02), dark, Basis.IDENTITY, 0.01)
		match role_key:
			"botanist":
				kit.box(Vector3(0.05, chest.y - 0.03, front + 0.014), Vector3(0.018, 0.09, 0.014), Color("7BC96F"), Basis.IDENTITY, 0.0)
				kit.box(Vector3(0.025, chest.y - 0.02, front + 0.014), Vector3(0.03, 0.05, 0.012), Color("4F9E57"), Basis(Vector3.BACK, 0.5), 0.0)
			"machinist", "mechanic":
				kit.box(Vector3(-0.05, chest.y - 0.03, front + 0.016), Vector3(0.016, 0.11, 0.014), STEEL, Basis.IDENTITY, 0.0)
				kit.box(Vector3(-0.02, chest.y - 0.035, front + 0.016), Vector3(0.022, 0.09, 0.014), RED, Basis.IDENTITY, 0.0)
			"quartermaster":
				kit.box(Vector3(0.06, chest.y + 0.05, front + 0.010), Vector3(0.06, 0.035, 0.010), LINEN, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		_strap(kit, skin, chest, side, dark, off)
	return Tailor._merge(tool, kit)


## The skirt of the apron and its band. It bends with the waist and not with the ribs.
static func _waist(skin: TriangleMesh, waist: Vector3, tint: Color) -> Mesh:
	var tool := Tailor._new_tool()
	var kit := Tailor._new_kit()
	Tailor._sheet(tool, skin, waist, [waist.y - 0.20, waist.y - 0.12, waist.y - 0.04, waist.y + 0.05, waist.y + 0.12], -1.15, 1.15, 20, 0.024, 0.32, tint)
	Tailor._sheet(tool, skin, waist, [waist.y + 0.015, waist.y + 0.035, waist.y + 0.055], -PI, PI, 36, 0.030, 0.32, tint.darkened(0.28))
	var back := waist.z - Tailor._reach(skin, waist + Vector3.UP * 0.035, Vector3.FORWARD, 0.32, 0.14) - 0.034
	kit.box(Vector3(0, waist.y + 0.035, back), Vector3(0.10, 0.05, 0.03), LINEN, Basis.IDENTITY, 0.01)
	return Tailor._merge(tool, kit)


## Over the shoulder and close to it, whatever hair hangs down there.
static func _strap(kit: Kit, skin: TriangleMesh, chest: Vector3, side: float, tint: Color, off: float) -> void:
	var middle := chest + Vector3(side * 0.098, 0.045, -0.01)
	var last := Vector3.INF
	var last_out := Vector3.ZERO
	for turn: float in [168, 150, 132, 114, 96, 78, 60, 42, 24]:
		var out := Vector3(0, sin(deg_to_rad(turn)), cos(deg_to_rad(turn)))
		var at := middle + out * (minf(Tailor._reach(skin, middle, out, 0.17, 0.12), 0.15) + off * 0.6)
		if last.is_finite():
			var along := (at - last).normalized()
			var lean := (out + last_out).slide(along).normalized()
			kit.box((at + last) * 0.5, Vector3(0.046, at.distance_to(last) + 0.012, 0.018), tint, Basis(along.cross(lean), along, lean), 0.0)
		last = at
		last_out = out


static func _head(skin: TriangleMesh, head: Vector3, role_key: String, tint: Color) -> Mesh:
	var tool := Tailor._new_tool()
	var kit := Tailor._new_kit()
	var brow := Tailor._brow(head) + 0.030  # Clear of the eyes.
	var middle := Vector3(0, brow, head.z + 0.018)
	var wide := Vector3.ZERO
	for i in 24:
		var turn := TAU * i / 24.0
		var way := Vector3(sin(turn), 0, cos(turn))
		var gone := 0.09
		for up: float in [0.0, 0.025, 0.05]:
			gone = maxf(gone, Tailor._reach(skin, middle + Vector3.UP * up, way, 0.16, 0.09))
		wide.x = maxf(wide.x, absf(way.x) * gone)
		wide.z = maxf(wide.z, absf(way.z) * gone)
	wide.x = clampf(wide.x + 0.010, 0.090, 0.124)
	wide.z = clampf(wide.z + 0.010, 0.110, 0.146)
	var top := 0.10
	for spot: Vector2 in [Vector2.ZERO, Vector2(0.04, 0), Vector2(-0.04, 0), Vector2(0, 0.05), Vector2(0, -0.05)]:
		top = maxf(top, Tailor._reach(skin, Vector3(spot.x, head.y + 0.1, middle.z + spot.y), Vector3.UP, 0.24, 0.10))
	var tall := clampf(top + 0.112, 0.205, 0.31) + head.y - brow
	Tailor._dome(tool, middle, wide, tall, tint)
	Tailor._ring(tool, middle - Vector3.UP * 0.006, wide + Vector3.ONE * 0.006, 0.030, tint.darkened(0.25))
	match role_key:
		"botanist":
			# A straw brim all the way round.
			Tailor._ring(tool, middle, wide + Vector3(0.075, 0, 0.075), 0.010, tint.lightened(0.08))
			Tailor._ring(tool, middle, wide + Vector3(0.040, 0, 0.040), 0.012, tint)
		"none":
			pass
		_:
			kit.box(middle + Vector3(0, -0.004, wide.z + 0.030), Vector3(0.15, 0.012, 0.085), tint.darkened(0.2), Basis(Vector3.RIGHT, 0.14), 0.005)
	return Tailor._merge(tool, kit)


static func _tool(role_key: String) -> Mesh:
	if role_key in ["none", "guard"]:
		return null
	if not _tools.has(role_key):
		var kit := Tailor._new_kit()
		match role_key:
			"botanist":
				kit.tube(Vector3(0, -0.10, 0.06), Vector3(0, 0.09, 0.06), 0.075, Color("3E9A8B"), 12)
				kit.tube(Vector3(0, -0.04, 0.12), Vector3(0, 0.12, 0.27), 0.014, Color("3E9A8B"), 8)
				kit.tube(Vector3(0, 0.12, 0.27), Vector3(0, 0.135, 0.285), 0.032, Color("2F7A6E"), 10)
				kit.box(Vector3(0, 0.0, -0.035), Vector3(0.02, 0.16, 0.02), Color("2F7A6E"))
			"machinist":
				kit.tube(Vector3(0, 0, -0.12), Vector3(0, 0, 0.17), 0.015, TIMBER, 8)
				kit.box(Vector3(0, 0, 0.18), Vector3(0.045, 0.12, 0.05), STEEL)
			"mechanic":
				kit.box(Vector3(0, 0, 0.03), Vector3(0.024, 0.012, 0.24), STEEL)
				kit.box(Vector3(0.018, 0, 0.165), Vector3(0.018, 0.014, 0.05), STEEL, Basis(Vector3.UP, 0.3))
				kit.box(Vector3(-0.018, 0, 0.165), Vector3(0.018, 0.014, 0.05), STEEL, Basis(Vector3.UP, -0.3))
			"quartermaster":
				kit.box(Vector3(0, 0.02, 0.08), Vector3(0.21, 0.29, 0.014), TIMBER)
				kit.box(Vector3(0, 0.01, 0.089), Vector3(0.18, 0.24, 0.006), LINEN, Basis.IDENTITY, 0.0)
				kit.box(Vector3(0, 0.145, 0.092), Vector3(0.08, 0.025, 0.014), STEEL, Basis.IDENTITY, 0.0)
		var holder := Node3D.new()
		_tools[role_key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _tools[role_key]


# Furniture

static func _solid(into: Node3D, at: Vector3, size: Vector3, surface: StringName) -> void:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", String(surface))
	body.position = at
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	body.add_child(shape)
	into.add_child(body)


static func _lantern(into: Node3D, at: Vector3, tint: Color, energy: float, reach: float) -> void:
	var glass := MeshInstance3D.new()
	glass.name = "Lamp"
	var ball := SphereMesh.new()
	ball.radius = 0.055
	ball.height = 0.12
	ball.radial_segments = 12
	ball.rings = 6
	glass.mesh = ball
	glass.position = at
	glass.material_override = StandardMaterial3D.new()
	into.add_child(glass)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.position = at
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 45.0
	light.distance_fade_length = 15.0
	into.add_child(light)


static func set_lamp(prop: Node3D, on: bool, tint: Color) -> void:
	var paint: StandardMaterial3D = (prop.get_node(^"Lamp") as MeshInstance3D).material_override
	paint.albedo_color = tint if on else DARK
	paint.emission_enabled = on
	paint.emission = tint
	paint.emission_energy_multiplier = 2.4
	(prop.get_node(^"Light") as OmniLight3D).visible = on


## A double bunk, 2.0 metres long down its own z, with a lantern on the post.
static func bunk(number: int) -> Node3D:
	var made := Node3D.new()
	made.name = "Bunk%d" % number
	var kit := Tailor._new_kit()
	for x: float in [-0.46, 0.46]:
		for z: float in [-0.98, 0.98]:
			kit.box(Vector3(x, 0.86, z), Vector3(0.08, 1.72, 0.08), TIMBER_DARK)
		for y: float in [0.40, 1.22]:
			kit.box(Vector3(x, y, 0), Vector3(0.06, 0.12, 1.96), TIMBER)
	for deck in 2:
		var y := 0.44 + deck * 0.82
		kit.box(Vector3(0, y, 0), Vector3(0.88, 0.05, 1.94), TIMBER)
		kit.box(Vector3(0, y + 0.09, 0), Vector3(0.84, 0.13, 1.88), LINEN, Basis.IDENTITY, 0.04)
		kit.box(Vector3(0, y + 0.13, 0.28), Vector3(0.88, 0.11, 1.28), BLANKETS[(number * 2 + deck) % BLANKETS.size()], Basis.IDENTITY, 0.04)
		kit.box(Vector3(0, y + 0.19, -0.70), Vector3(0.56, 0.12, 0.34), LINEN.lightened(0.3), Basis.IDENTITY, 0.05)
		kit.box(Vector3(0, y + 0.06, -0.98), Vector3(0.88, 0.30, 0.04), TIMBER)
	for i in 4:
		kit.box(Vector3(0.52, 0.36 + i * 0.28, 0.72), Vector3(0.03, 0.04, 0.42), TIMBER_DARK)
	kit.commit(made, Tailor.paint())
	_solid(made, Vector3(0, 0.75, 0), Vector3(1.0, 1.5, 2.04), &"wood")
	_lantern(made, Vector3(0.46, 1.80, -0.98), Color("FFCF7A"), 1.5, 5.0)
	return made


## The shortwave set on its crate, with a whip antenna. Its front is +z.
static func radio_set() -> Node3D:
	var made := Node3D.new()
	made.name = "ShortwaveSet"
	var kit := Tailor._new_kit()
	kit.box(Vector3(0, 0.42, 0), Vector3(0.96, 0.84, 0.56), TIMBER)
	for y: float in [0.12, 0.42, 0.72]:
		kit.box(Vector3(0, y, 0.285), Vector3(0.98, 0.05, 0.02), TIMBER_DARK)
	kit.box(Vector3(-0.12, 1.05, -0.02), Vector3(0.62, 0.40, 0.36), Color("4C6B57"), Basis.IDENTITY, 0.03)
	kit.box(Vector3(-0.12, 1.13, 0.165), Vector3(0.52, 0.12, 0.012), Color("F0D9A0"), Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.02, 1.13, 0.174), Vector3(0.012, 0.11, 0.006), RED, Basis.IDENTITY, 0.0)
	for x: float in [-0.32, -0.12, 0.08]:
		kit.tube(Vector3(x, 0.96, 0.15), Vector3(x, 0.96, 0.19), 0.035, DARK, 12)
	kit.box(Vector3(0.33, 0.93, 0.05), Vector3(0.16, 0.18, 0.24), DARK, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0.33, 1.02, 0.05), Vector3(0.33, 1.14, 0.08), 0.022, STEEL, 10)
	kit.tube(Vector3(-0.38, 1.2, -0.14), Vector3(-0.38, 3.55, -0.14), 0.016, STEEL, 8, 0.007)
	for y: float in [2.2, 2.7, 3.2]:
		kit.box(Vector3(-0.38, y, -0.14), Vector3(0.52 - (y - 2.2) * 0.22, 0.014, 0.014), STEEL, Basis.IDENTITY, 0.0)
	kit.commit(made, Tailor.paint())
	_solid(made, Vector3(0, 0.62, 0), Vector3(0.98, 1.24, 0.58), &"wood")
	_lantern(made, Vector3(-0.38, 3.6, -0.14), RED, 1.2, 7.0)
	return made
