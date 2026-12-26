extends RefCounted
## What raiders wear over the shipped people: plate carriers, beanies, hoods, bandanas, packs and
## a headlamp. Every piece is made to measure from the body it goes on, in the directions of its
## skeleton at rest, and hangs from one bone. Nobody is scaled, so a raider stands as tall as the
## player does. One mesh is made for each kind of raider and shared by all who look alike.

const Kit := preload("res://scripts/map_kit.gd")
const Crew := preload("res://scripts/crew_skin.gd")

enum Role { SCOUT, RIFLEMAN, BREACHER }

const COAL := Color("23272E")
const BONE := Color("E9DFC6")
## Lens glow, over what the picture grade needs before something blooms.
const LENS_GLOW := 3.0
const LAMP := Color("FFF1D6")

## By role, the outfits there are. `skin` is one of Crew.CREW.
const OUTFITS := {
	Role.SCOUT: [
		{"skin": "june", "vest": Color("4A5340"), "cloth": Color("E2A32B"), "hat": Color("3A4238"), "pack": Color("6B5B3E"), "hood": false},
		{"skin": "suna", "vest": Color("7A5534"), "cloth": Color("C23A2E"), "hat": Color("7E2A25"), "pack": Color("3E4B3B"), "hood": false},
	],
	Role.RIFLEMAN: [
		{"skin": "field", "vest": Color("3C4630"), "cloth": Color("B8352B"), "hat": Color("2C3440"), "pack": Color("8A6B3C"), "hood": false},
		{"skin": "tomas", "vest": Color("A37A45"), "cloth": Color("2B3138"), "hat": Color("B2512A"), "pack": Color("4B5638"), "hood": true},
	],
	Role.BREACHER: [
		{"skin": "blackout", "vest": Color("8C3426"), "cloth": Color("E9DFC6"), "hat": Color("2A2D33"), "pack": Color("4A4F42"), "hood": false},
		{"skin": "felix", "vest": Color("394029"), "cloth": Color("D98A2B"), "hat": Color("23272E"), "pack": Color("5A4A36"), "hood": true},
	],
}

static var _made: Dictionary = {}
static var _paint: StandardMaterial3D
static var _lens: StandardMaterial3D


static func outfit(role: int, number: int) -> Dictionary:
	var choices: Array = OUTFITS[role]
	return choices[posmod(number, choices.size())]


## The look of every raider there is, held on to once it has been read. A squad coming over the
## hill must not wait for the disk.
static var _worn: Array[Resource] = []


## Builds each kind of raider once under `host`, out of sight, while the world loads.
static func warm_up(host: Node, at: Vector3) -> void:
	var human := preload("res://scripts/mockup_human.gd")
	for role: int in OUTFITS:
		for number in OUTFITS[role].size():
			var body := Node3D.new()
			body.set_script(human)
			host.add_child(body)
			body.global_position = at + Vector3(role * 1.4 + number * 0.7, 0, 0)
			body.setup(true, true, "drift", outfit(role, number)["skin"])
			dress(body, role, number)
			for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
				if part.is_in_group(Crew.GROUP) and _worn.size() < 12:
					_worn.append_array([part.mesh, part.get_surface_override_material(0)])


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = Kit.painted()
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _paint


static func lens() -> StandardMaterial3D:
	if _lens == null:
		_lens = StandardMaterial3D.new()
		_lens.albedo_color = LAMP
		_lens.emission_enabled = true
		_lens.emission = LAMP
		_lens.emission_energy_multiplier = LENS_GLOW
	return _lens


## Dresses a body that mockup_human.gd has set up. Returns the lens of the headlamp.
static func dress(humanoid: Node3D, role: int, number: int) -> MeshInstance3D:
	var skeleton: Skeleton3D = humanoid._dst
	var body: MeshInstance3D
	for part in humanoid.find_children("*", "MeshInstance3D", true, false):
		if part.is_in_group(Crew.GROUP):
			body = part
	if skeleton == null or body == null:
		return null
	var look := outfit(role, number)
	var key := "%d/%s" % [role, look["skin"]]
	if not _made.has(key):
		_made[key] = _tailor(body.mesh, skeleton, role, look)
	var pieces: Dictionary = _made[key]
	_hang(skeleton, "spine_03", pieces["chest"], paint(), "RaiderVest")
	var head := _hang(skeleton, "Head", pieces["head"], paint(), "RaiderHeadwear")
	var glass := MeshInstance3D.new()
	glass.name = "HeadlampLens"
	glass.mesh = pieces["lens"]
	glass.material_override = lens()
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.visible = false
	head.add_child(glass)
	return glass


static func _hang(skeleton: Skeleton3D, bone: String, mesh: Mesh, coat: Material, title: String) -> MeshInstance3D:
	var mount := BoneAttachment3D.new()
	mount.bone_name = bone
	skeleton.add_child(mount)
	var shown := MeshInstance3D.new()
	shown.name = title
	shown.mesh = mesh
	shown.material_override = coat
	shown.transform = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).affine_inverse()
	mount.add_child(shown)
	return shown


# Tailoring. x is to the wearer's left, y up and z ahead.

static func _tailor(body: Mesh, skeleton: Skeleton3D, role: int, look: Dictionary) -> Dictionary:
	var skin := body.generate_triangle_mesh()
	var chest := skeleton.get_bone_global_rest(skeleton.find_bone("spine_03")).origin
	var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
	return {
		"chest": _chest(skin, chest, role, look),
		"head": _head(skin, head, look),
		"lens": _lamp_glass(skin, head),
	}


static func _box(kit: Kit, at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, bevel := 0.012) -> void:
	kit.box(at, size, tint, turn, bevel)


## How far out from `middle` the body reaches that way, or `none`.
static func _reach(skin: TriangleMesh, middle: Vector3, way: Vector3, far: float, none: float) -> float:
	var hit := skin.intersect_segment(middle + way * far, middle)
	return none if hit.is_empty() else (hit["position"] as Vector3).distance_to(middle)


## A sheet of cloth over the body between two angles, `off` metres clear of it. Angles run from
## straight ahead towards the left. `rows` are heights from the bottom up.
static func _sheet(tool: SurfaceTool, skin: TriangleMesh, middle: Vector3, rows: Array, from: float, to: float, steps: int, off: float, far: float, tint: Color) -> void:
	var grid: Array[PackedVector3Array] = []
	for y: float in rows:
		var line := PackedVector3Array()
		var last := minf(far * 0.7, 0.078 if far < 0.15 else INF)
		for i in steps + 1:
			var turn := lerpf(from, to, float(i) / steps)
			var way := Vector3(sin(turn), 0, cos(turn))
			var core := Vector3(middle.x, y, middle.z)
			last = _reach(skin, core, way, far, last)
			line.append(core + way * (last + off))
		# Cloth hangs across small hollows.
		var smooth := line.duplicate()
		for i in range(1, steps):
			smooth[i] = (line[i - 1] + line[i] * 2.0 + line[i + 1]) * 0.25
		grid.append(smooth)
	tool.set_smooth_group(0)
	tool.set_color(tint)
	for r in grid.size() - 1:
		for i in steps:
			for p: Vector3 in [grid[r][i], grid[r + 1][i], grid[r][i + 1], grid[r][i + 1], grid[r + 1][i], grid[r + 1][i + 1]]:
				tool.add_vertex(p)
	# A turned-over edge, so the cloth has thickness.
	for row: int in [0, grid.size() - 1]:
		for i in steps:
			var a := grid[row][i]
			var b := grid[row][i + 1]
			var core := Vector3(middle.x, a.y, middle.z)
			var a_in := a.move_toward(core, off)
			var b_in := b.move_toward(core, off)
			for p: Vector3 in [a, a_in, b, b, a_in, b_in]:
				tool.add_vertex(p)


static func _merge(tool: SurfaceTool, kit: Kit) -> Mesh:
	tool.index()
	tool.generate_normals()
	var holder := Node3D.new()
	var parts: Dictionary = kit.commit(holder, null)
	var mesh := tool.commit()
	if parts.has("main"):
		var hard: ArrayMesh = parts["main"].mesh
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, hard.surface_get_arrays(0))
	holder.free()
	return mesh


static func _new_kit() -> Kit:
	var kit := Kit.new()
	kit.ground_shade = false
	return kit


static func _new_tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _chest(skin: TriangleMesh, chest: Vector3, role: int, look: Dictionary) -> Mesh:
	var tool := _new_tool()
	var kit := _new_kit()
	var cloth: Color = look["vest"]
	var dark := cloth.darkened(0.30)
	var light := cloth.lightened(0.10)
	var heavy := role == Role.BREACHER
	var low := chest.y - (0.23 if heavy else 0.19)
	var top := chest.y + 0.125
	var under := chest.y + 0.015
	var off := 0.026 if heavy else 0.018
	# The band round the ribs, then a panel up the chest and one up the back.
	_sheet(tool, skin, chest, [low, lerpf(low, under, 0.5), under], -PI, PI, 36, off, 0.215, cloth)
	for side: float in [0.0, PI]:
		_sheet(tool, skin, chest, [low + 0.02, under, lerpf(under, top, 0.5), top], side - 0.72, side + 0.72, 12, off + 0.008, 0.24, light)
	var front := chest.z + _reach(skin, Vector3(0, chest.y - 0.02, chest.z), Vector3.BACK, 0.24, 0.12) + off + 0.008
	var back := chest.z - _reach(skin, Vector3(0, chest.y - 0.02, chest.z), Vector3.FORWARD, 0.24, 0.15) - off - 0.008
	for side: float in [-1.0, 1.0]:
		_strap(kit, skin, chest, side, dark, off, heavy)
	# Pouches: three magazines for a rifle, slimmer ones for a scout, shells for a breacher.
	var pouch_y := chest.y - 0.115
	match role:
		Role.SCOUT:
			for i in 2:
				_box(kit, Vector3((i - 0.5) * 0.085, pouch_y, front + 0.012), Vector3(0.07, 0.115, 0.036), dark)
		Role.RIFLEMAN:
			for i in 3:
				_box(kit, Vector3((i - 1) * 0.078, pouch_y, front + 0.016), Vector3(0.070, 0.135, 0.042), dark)
				_box(kit, Vector3((i - 1) * 0.078, pouch_y + 0.055, front + 0.020), Vector3(0.072, 0.045, 0.044), cloth.darkened(0.15))
		Role.BREACHER:
			_box(kit, Vector3(0, chest.y + 0.005, front + 0.006), Vector3(0.25, 0.225, 0.034), dark, Basis.IDENTITY, 0.02)
			for i in 6:
				_box(kit, Vector3((i - 2.5) * 0.036, pouch_y - 0.045, front + 0.030), Vector3(0.024, 0.066, 0.026), Color("C8372B"))
				_box(kit, Vector3((i - 2.5) * 0.036, pouch_y - 0.073, front + 0.031), Vector3(0.025, 0.014, 0.027), Color("D8A640"))
			# Plates on the shoulders' edge and a collar, close to the neck.
			for side: float in [-1.0, 1.0]:
				_box(kit, Vector3(side * 0.125, chest.y + 0.150, chest.z - 0.02), Vector3(0.085, 0.030, 0.17), dark, Basis(Vector3.FORWARD, side * 0.30), 0.012)
	# A radio high on the left, whatever else they carry.
	_box(kit, Vector3(0.092, chest.y + 0.055, front + 0.004), Vector3(0.050, 0.088, 0.034), COAL)
	_box(kit, Vector3(0.108, chest.y + 0.125, front + 0.002), Vector3(0.009, 0.075, 0.009), COAL, Basis.IDENTITY, 0.0)
	# The pack: a flat one, a day pack, or none but a plate and a roll.
	var bag: Color = look["pack"]
	match role:
		Role.SCOUT:
			_box(kit, Vector3(0, chest.y - 0.02, back - 0.022), Vector3(0.23, 0.30, 0.095), bag, Basis.IDENTITY, 0.035)
			_box(kit, Vector3(0, chest.y - 0.07, back - 0.075), Vector3(0.17, 0.13, 0.03), bag.darkened(0.2))
		Role.RIFLEMAN:
			_box(kit, Vector3(0, chest.y - 0.035, back - 0.040), Vector3(0.28, 0.37, 0.135), bag, Basis.IDENTITY, 0.045)
			_box(kit, Vector3(0, chest.y + 0.135, back - 0.045), Vector3(0.26, 0.085, 0.15), bag.darkened(0.14), Basis.IDENTITY, 0.035)
			_box(kit, Vector3(0, chest.y - 0.085, back - 0.117), Vector3(0.20, 0.16, 0.04), bag.darkened(0.14))
			_box(kit, Vector3(0, chest.y - 0.265, back - 0.045), Vector3(0.33, 0.085, 0.09), look["cloth"], Basis.IDENTITY, 0.035)
		Role.BREACHER:
			_box(kit, Vector3(0, chest.y - 0.01, back - 0.012), Vector3(0.27, 0.27, 0.034), dark, Basis.IDENTITY, 0.02)
			_box(kit, Vector3(0, chest.y - 0.145, back - 0.055), Vector3(0.29, 0.13, 0.085), bag, Basis.IDENTITY, 0.03)
	return _merge(tool, kit)


## Over the shoulder, from the top of the back panel to the top of the front one.
static func _strap(kit: Kit, skin: TriangleMesh, chest: Vector3, side: float, tint: Color, off: float, heavy: bool) -> void:
	var middle := chest + Vector3(side * 0.098, 0.045, -0.01)
	var last := Vector3.INF
	var last_out := Vector3.ZERO
	for turn: float in [168, 150, 132, 114, 96, 78, 60, 42, 24]:
		var out := Vector3(0, sin(deg_to_rad(turn)), cos(deg_to_rad(turn)))
		var at := middle + out * (_reach(skin, middle, out, 0.30, 0.13) + off * 0.6)
		if last.is_finite():
			var along := (at - last).normalized()
			var lean := (out + last_out).slide(along).normalized()
			_box(kit, (at + last) * 0.5, Vector3(0.062 if heavy else 0.046, at.distance_to(last) + 0.012, 0.018), tint, Basis(along.cross(lean), along, lean), 0.0)
		last = at
		last_out = out


static func _brow(head: Vector3) -> float:
	return head.y + 0.118


static func _head(skin: TriangleMesh, head: Vector3, look: Dictionary) -> Mesh:
	var tool := _new_tool()
	var kit := _new_kit()
	var middle := Vector3(0, 0, head.z + 0.018)
	var brow := _brow(head)
	var hat: Color = look["hat"]
	# The bandana covers nose and mouth, and is knotted behind the neck.
	var cloth: Color = look["cloth"]
	_sheet(tool, skin, middle, [head.y - 0.012, head.y + 0.008, head.y + 0.030, head.y + 0.052, head.y + 0.068], -1.85, 1.85, 24, 0.006, 0.122, cloth)
	# A beanie: a cuff, and a dome that closes over the hair. It does not sit higher than hair would.
	var wide := Vector3.ZERO
	for i in 24:
		var turn := TAU * i / 24.0
		var way := Vector3(sin(turn), 0, cos(turn))
		var gone := 0.09
		for up: float in [0.0, 0.025, 0.05]:
			gone = maxf(gone, _reach(skin, Vector3(0, brow + up, middle.z), way, 0.16, 0.09))
		wide.x = maxf(wide.x, absf(way.x) * gone)
		wide.z = maxf(wide.z, absf(way.z) * gone)
	wide.x = clampf(wide.x + 0.010, 0.090, 0.112)
	wide.z = clampf(wide.z + 0.010, 0.110, 0.136)
	var tall := 0.10
	for spot: Vector2 in [Vector2.ZERO, Vector2(0.03, 0), Vector2(-0.03, 0), Vector2(0, 0.04), Vector2(0, -0.04)]:
		tall = maxf(tall, _reach(skin, Vector3(spot.x, head.y + 0.1, middle.z + spot.y), Vector3.UP, 0.22, 0.10))
	var roof := head.y + clampf(tall + 0.108, 0.205, 0.264)
	_dome(tool, Vector3(0, brow, middle.z), wide, roof - brow, hat)
	_ring(tool, Vector3(0, brow - 0.008, middle.z), wide + Vector3.ONE * 0.007, 0.036, hat.darkened(0.22))
	if look["hood"]:
		_hood(tool, Vector3(0, brow, middle.z - 0.012), wide + Vector3.ONE * 0.020, roof - brow + 0.012, head.y - 0.075, look["pack"].lerp(COAL, 0.25))
	# The headlamp on its band.
	_ring(tool, Vector3(0, brow + 0.030, middle.z), wide + Vector3.ONE * (0.004 if not look["hood"] else 0.022), 0.014, COAL)
	var lamp := _lamp_at(head, look["hood"])
	_box(kit, lamp, Vector3(0.050, 0.034, 0.030), COAL)
	return _merge(tool, kit)


static func _lamp_at(head: Vector3, hooded := false) -> Vector3:
	return Vector3(0, _brow(head) + 0.030, head.z + 0.018 + (0.156 if hooded else 0.140))


static func _lamp_glass(_skin: TriangleMesh, head: Vector3) -> Mesh:
	var kit := _new_kit()
	kit.tube(_lamp_at(head) + Vector3(0, 0, 0.012), _lamp_at(head, true) + Vector3(0, 0, 0.0185), 0.0125, LAMP, 12)
	var holder := Node3D.new()
	var mesh: Mesh = kit.commit(holder, null)["main"].mesh
	holder.free()
	return mesh


static func _dome(tool: SurfaceTool, at: Vector3, wide: Vector3, tall: float, tint: Color) -> void:
	tool.set_smooth_group(0)
	tool.set_color(tint)
	var rows := 7
	for r in rows:
		for i in 28:
			var corners: Array[Vector3] = []
			for step: Array in [[r, i], [r + 1, i], [r, i + 1], [r + 1, i + 1]]:
				var rise: float = PI * 0.5 * step[0] / rows
				var turn: float = TAU * step[1] / 28.0
				var pull := pow(maxf(cos(rise), 0.0), 0.55)
				corners.append(at + Vector3(sin(turn) * wide.x * pull, sin(rise) * tall, cos(turn) * wide.z * pull))
			for n: int in [0, 1, 2, 2, 1, 3]:
				tool.add_vertex(corners[n])


static func _ring(tool: SurfaceTool, at: Vector3, wide: Vector3, tall: float, tint: Color) -> void:
	tool.set_smooth_group(0)
	tool.set_color(tint)
	for i in 28:
		var rim: Array[Vector3] = []
		for turn: float in [TAU * i / 28.0, TAU * (i + 1) / 28.0]:
			var way := Vector3(sin(turn) * wide.x, 0, cos(turn) * wide.z)
			rim.append_array([at + way * 0.93 - Vector3.UP * tall * 0.5, at + way - Vector3.UP * tall * 0.32, at + way + Vector3.UP * tall * 0.32, at + way * 0.93 + Vector3.UP * tall * 0.5])
		for k in 3:
			for n: int in [k, k + 1, k + 4, k + 4, k + 1, k + 5]:
				tool.add_vertex(rim[n])


## A hood drawn up: open at the face, and down to the collar behind.
static func _hood(tool: SurfaceTool, at: Vector3, wide: Vector3, tall: float, collar: float, tint: Color) -> void:
	tool.set_smooth_group(0)
	tool.set_color(tint)
	var open := deg_to_rad(52.0)
	for r in 9:
		for i in 24:
			var corners: Array[Vector3] = []
			for step: Array in [[r, i], [r + 1, i], [r, i + 1], [r + 1, i + 1]]:
				var turn := lerpf(open, TAU - open, step[1] / 24.0)
				var way := Vector3(sin(turn) * wide.x, 0, cos(turn) * wide.z)
				if step[0] <= 4:
					var down: float = step[0] / 4.0
					corners.append(Vector3(at.x, lerpf(collar, at.y, down), at.z) + way * lerpf(0.96, 1.0, down))
				else:
					var rise: float = PI * 0.5 * (step[0] - 4) / 5.0
					corners.append(at + way * pow(maxf(cos(rise), 0.0), 0.55) + Vector3.UP * sin(rise) * tall)
			for n: int in [0, 1, 2, 2, 1, 3]:
				tool.add_vertex(corners[n])
