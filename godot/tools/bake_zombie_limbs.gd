extends SceneTree
## Prepares every zombie body for losing limbs, and coats and vests with it. Run it after
## bake_zombies.gd and whatever makes the gear. `-- --gear` leaves the bodies alone, and
## `-- clerk hunter` does only those.
## godot --headless --path godot -s res://tools/bake_zombie_limbs.gd
##
## Each body gets two more things for every point: where it is in the resting body (CUSTOM0), so
## a wound stays where it was made, and how far along each limb it lies (CUSTOM1), so a limb can be
## left out from there on. The severed pieces and the stumps go to <body>_limbs.res.

const FOLDER := "res://mockup_assets/zombies/v1/"
const GEAR := "res://mockup_assets/zombies/gear/"
const LimbSet := preload("res://scripts/zombie_limb_set.gd")
const SPOKES := 24
const RED := Color(0.30, 0.022, 0.018)
const MEAT := Color(0.46, 0.060, 0.045)
const DEEP := Color(0.085, 0.008, 0.008)
const FAT := Color(0.60, 0.36, 0.22)
const BONE := Color(0.80, 0.72, 0.56)
const MARROW := Color(0.28, 0.055, 0.035)

var _grain := FastNoiseLite.new()


func _initialize() -> void:
	_grain.frequency = 26.0
	_grain.seed = 5
	var only := Array(OS.get_cmdline_user_args()).filter(func(word: String) -> bool: return not word.begins_with("--"))
	for title: String in ["shambler", "runner", "brute", "boss", "woman", "office", "jogger",
			"pensioner", "mechanic", "student", "hunter", "mother", "clerk", "camper", "drifter"]:
		if not only.is_empty() and not title in only:
			continue
		if not "--gear" in OS.get_cmdline_user_args():
			_bake(title)
		for file in DirAccess.get_files_at(GEAR):
			if file.ends_with("_%s_vest.scn" % title):
				_dress(title, GEAR + file)
	quit()


# Sleeves and forearm guards end where the arm under them does.
func _dress(title: String, path: String) -> void:
	var root := (load(FOLDER + title + ".scn") as PackedScene).instantiate()
	var joints := {}
	var skin := (root.get_node("Skeleton/Body") as MeshInstance3D).skin
	for i in skin.get_bind_count():
		joints[String(skin.get_bind_name(i))] = skin.get_bind_pose(i).affine_inverse()
	root.free()
	var piece := (load(path) as PackedScene).instantiate() as MeshInstance3D
	var slots := {}
	for i in piece.skin.get_bind_count():
		slots[String(piece.skin.get_bind_name(i))] = i
	var old := ImporterMesh.from_mesh(piece.mesh)
	var arrays := old.get_surface_arrays(0)
	var chains: Array[PackedVector3Array] = []
	var longs := _chains(joints, chains)
	arrays[Mesh.ARRAY_CUSTOM1] = _marks(_along(arrays, slots, chains, longs))
	var lods := {}
	for level in old.get_surface_lod_count(0):
		lods[old.get_surface_lod_size(0, level)] = old.get_surface_lod_indices(0, level)
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, null, "", Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	piece.mesh = made.get_mesh()
	var scene := PackedScene.new()
	scene.pack(piece)
	ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
	print(path.get_file())
	piece.free()


# The joints of all four limbs, and how long each limb is.
func _chains(joints: Dictionary, chains: Array[PackedVector3Array]) -> PackedFloat32Array:
	var longs := PackedFloat32Array()
	for limb in 4:
		var chain := PackedVector3Array()
		for bone: String in LimbSet.CHAINS[limb]:
			chain.append((joints[bone] as Transform3D).origin)
		chains.append(chain)
		longs.append(chain[0].distance_to(chain[1]) + chain[1].distance_to(chain[2]) + (0.24 if limb < 2 else 0.16))
	return longs


func _marks(along: Array[Vector4]) -> PackedByteArray:
	var marks := PackedByteArray()
	marks.resize(along.size() * 4)
	for i in along.size():
		for limb in 4:
			marks[i * 4 + limb] = clampi(roundi(along[i][limb] * 255.0), 0, 255)
	return marks


func _bake(title: String) -> void:
	var root := (load(FOLDER + title + ".scn") as PackedScene).instantiate()
	var body := root.get_node("Skeleton/Body") as MeshInstance3D
	var joints := {}
	var slots := {}
	for i in body.skin.get_bind_count():
		slots[String(body.skin.get_bind_name(i))] = i
		joints[String(body.skin.get_bind_name(i))] = body.skin.get_bind_pose(i).affine_inverse()
	var old := ImporterMesh.from_mesh(body.mesh)
	var arrays := old.get_surface_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var chains: Array[PackedVector3Array] = []
	var longs := _chains(joints, chains)
	var along := _along(arrays, slots, chains, longs)
	var rest := PackedByteArray()
	rest.resize(points.size() * 8)
	for i in points.size():
		for axis in 3:
			rest.encode_half(i * 8 + axis * 2, points[i][axis])
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	arrays[Mesh.ARRAY_CUSTOM1] = _marks(along)
	var lods := {}
	for level in old.get_surface_lod_count(0):
		lods[old.get_surface_lod_size(0, level)] = old.get_surface_lod_indices(0, level)
	var flags := Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, null, "", flags)
	var before := body.mesh.get_aabb()
	body.mesh = made.get_mesh()
	assert(body.mesh.get_aabb().is_equal_approx(before))
	body.extra_cull_margin = 1.0

	var kit := LimbSet.new()
	for limb in 4:
		for depth in range(1, 4):
			_cut(kit, limb, depth, arrays, along, chains[limb], longs[limb], joints, flags)
	var scene := PackedScene.new()
	scene.pack(root)
	ResourceSaver.save(scene, FOLDER + title + ".scn", ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(kit, FOLDER + title + "_limbs.res", ResourceSaver.FLAG_COMPRESS)
	print(title, " cuts ", kit.at)
	root.free()


# How far along each of its limbs every point lies, from 0 at the shoulder or hip.
func _along(arrays: Array, slots: Dictionary, chains: Array[PackedVector3Array], longs: PackedFloat32Array) -> Array[Vector4]:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / points.size()
	var owner := {}
	for bone: String in slots:
		for limb in 4:
			var tag := "_l" if limb % 2 == 0 else "_r"
			var mine := ["upperarm", "lowerarm", "hand", "index", "middle", "ring", "pinky", "thumb"] if limb < 2 else ["thigh", "calf", "foot", "ball"]
			if bone.ends_with(tag) and mine.any(func(start: String) -> bool: return bone.begins_with(start)):
				owner[slots[bone]] = limb
	var made: Array[Vector4] = []
	made.resize(points.size())
	for i in points.size():
		var share := Vector4.ZERO
		for k in range(i * stride, (i + 1) * stride):
			if owner.has(bones[k]):
				share[owner[bones[k]]] += weights[k]
		for limb in 4:
			if share[limb] > 0.35:
				made[i][limb] = _place(points[i], chains[limb]) / longs[limb]
	return made


func _place(at: Vector3, chain: PackedVector3Array) -> float:
	var first := chain[1] - chain[0]
	var second := chain[2] - chain[1]
	var on_first := (at - chain[0]).dot(first.normalized())
	var on_second := (at - chain[1]).dot(second.normalized())
	# Past the joint it counts along the next bone.
	return maxf(on_first, 0.001) if on_second <= 0.0 or on_first < first.length() * 0.9 else first.length() + on_second


func _cut(kit: LimbSet, limb: int, depth: int, arrays: Array, along: Array[Vector4], chain: PackedVector3Array, long: float, joints: Dictionary, flags: int) -> void:
	var place: Array = LimbSet.PLACES[limb / 2][depth - 1]  # [segment, share of it]
	var segment: int = place[0]
	var a := chain[segment]
	var b := chain[segment + 1]
	var middle := a.lerp(b, place[1])
	var way := (b - a).normalized()
	var share := ((chain[0].distance_to(chain[1]) if segment == 1 else 0.0) + a.distance_to(middle)) / long
	kit.at.append(share)
	var held: String = LimbSet.CHAINS[limb][segment]
	kit.stump_bones.append(held)
	var loose: String = LimbSet.CHAINS[limb][1]
	kit.piece_bones.append(loose)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# How thick it is there, all the way round.
	var side := way.cross(Vector3.FORWARD if absf(way.z) < 0.9 else Vector3.UP).normalized()
	var other := way.cross(side)
	var reach := PackedFloat32Array()
	reach.resize(SPOKES)
	var kept := PackedInt32Array()
	for t in range(0, order.size(), 3):
		var most := 0.0
		var least := 1.0
		for k in 3:
			most = maxf(most, along[order[t + k]][limb])
			least = minf(least, along[order[t + k]][limb])
		if most > share - 0.03:
			kept.append_array(order.slice(t, t + 3))
		if most < share or least > share or least <= 0.0:
			continue
		for k in 3:
			var p := order[t + k]
			var q := order[t + (k + 1) % 3]
			var from := along[p][limb]
			var to := along[q][limb]
			if (from < share) == (to < share):
				continue
			var spot := points[p].lerp(points[q], (share - from) / (to - from)) - middle
			var turn := posmod(roundi(atan2(spot.dot(other), spot.dot(side)) / TAU * SPOKES), SPOKES)
			reach[turn] = maxf(reach[turn], spot.slide(way).length())
	var round_ := PackedFloat32Array()
	for k in SPOKES:
		var total := 0.0
		var count := 0.0
		for n in range(-2, 3):
			var near := reach[posmod(k + n, SPOKES)]
			if near > 0.0:
				var weight := 3.0 - absf(n)
				total += near * weight
				count += weight
		round_.append(total / count if count > 0.0 else 0.04)
	var mean := 0.0
	for r in round_:
		mean += r / SPOKES
	print("  cut ", limb, ".", depth, " at %.3f, %.1f cm thick, %d triangles" % [share, mean * 200.0, kept.size() / 3])
	kit.stumps.append(_flesh((joints[held] as Transform3D).affine_inverse(), middle, way, side, other, round_, limb, depth, false, null))
	var frame := (joints[loose] as Transform3D).affine_inverse()
	var piece := _piece(arrays, kept, frame, flags)
	var box := piece.get_aabb()
	kit.middles.append(box.get_center())
	kit.halves.append(box.size * 0.5)
	kit.mouths.append(frame * middle)
	kit.mouth_ways.append(frame.basis * -way)
	kit.pieces.append(_flesh(frame, middle, -way, side, -other, _mirrored(round_), limb, depth, true, piece))


func _mirrored(round_: PackedFloat32Array) -> PackedFloat32Array:
	var made := PackedFloat32Array()
	for k in SPOKES:
		made.append(round_[posmod(-k, SPOKES)])
	return made


func _piece(arrays: Array, kept: PackedInt32Array, frame: Transform3D, flags: int) -> ArrayMesh:
	var slot := {}
	var mine := PackedInt32Array()
	var order := PackedInt32Array()
	for v in kept:
		if not slot.has(v):
			slot[v] = mine.size()
			mine.append(v)
		order.append(slot[v])
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	var rest := PackedByteArray()
	var marks := PackedByteArray()
	for v in mine:
		points.append(frame * arrays[Mesh.ARRAY_VERTEX][v])
		normals.append((frame.basis * arrays[Mesh.ARRAY_NORMAL][v]).normalized())
		var t := v * 4
		var tangent: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var turned := (frame.basis * Vector3(tangent[t], tangent[t + 1], tangent[t + 2])).normalized()
		tangents.append_array([turned.x, turned.y, turned.z, tangent[t + 3]])
		uv.append(arrays[Mesh.ARRAY_TEX_UV][v])
		rest.append_array((arrays[Mesh.ARRAY_CUSTOM0] as PackedByteArray).slice(v * 8, v * 8 + 8))
		marks.append_array((arrays[Mesh.ARRAY_CUSTOM1] as PackedByteArray).slice(v * 4, v * 4 + 4))
	made[Mesh.ARRAY_VERTEX] = points
	made[Mesh.ARRAY_NORMAL] = normals
	made[Mesh.ARRAY_TANGENT] = tangents
	made[Mesh.ARRAY_TEX_UV] = uv
	made[Mesh.ARRAY_CUSTOM0] = rest
	made[Mesh.ARRAY_CUSTOM1] = marks
	made[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [], {}, flags)
	return mesh


# Torn meat over the open end, with the bone broken off in the middle of it and shreds that hang
# from the rim. It faces along `way`.
func _flesh(frame: Transform3D, middle: Vector3, way: Vector3, side: Vector3, other: Vector3, round_: PackedFloat32Array, limb: int, depth: int, short: bool, onto: ArrayMesh) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seed_ := float(limb * 7 + depth * 3 + int(short) * 11)
	var spot := func(k: int, share: float, out: float) -> Vector3:
		var turn := TAU * k / SPOKES
		return middle + (side * cos(turn) + other * sin(turn)) * round_[k % SPOKES] * share + way * out
	var rough := func(at: Vector3, by: float) -> float:
		return _grain.get_noise_3dv(at + Vector3.ONE * seed_) * by
	# Rings from under the skin to the bone: [share of the width, how far out, how rough, color].
	var rings: Array[Array] = [[0.90, -0.030, 0.0, DEEP], [0.93, -0.004, 0.010, FAT.lerp(RED, 0.55)], [0.80, 0.006, 0.016, MEAT], [0.62, 0.012, 0.020, RED], [0.44, 0.002, 0.018, MEAT], [0.26, -0.006, 0.010, DEEP], [0.0, -0.008, 0.0, DEEP]]
	var rows: Array[PackedVector3Array] = []
	for ring in rings:
		var row := PackedVector3Array()
		for k in SPOKES:
			var at: Vector3 = spot.call(k, ring[0], ring[1])
			row.append(at + way * float(rough.call(at, ring[2] * 1.6)) + (at - middle).slide(way) * float(rough.call(at * 1.7, 0.22 if ring[2] > 0.0 else 0.0)))
		rows.append(row)
	var put := func(at: Vector3, color: Color) -> void:
		tool.set_color(color.lerp(DEEP, clampf(0.35 + _grain.get_noise_3dv(at * 2.3) * 0.9, 0.0, 0.75)))
		tool.add_vertex(frame * at)
	for r in rows.size() - 1:
		for k in SPOKES:
			var n := (k + 1) % SPOKES
			for corner: Array in [[r, k], [r + 1, k], [r + 1, n], [r, k], [r + 1, n], [r, n]]:
				put.call(rows[corner[0]][corner[1]], rings[corner[0]][3])
	# The bone: two in a forearm and a shin, one above.
	var dice := RandomNumberGenerator.new()
	dice.seed = int(seed_)
	var thick := 0.0
	for r in round_:
		thick += r / SPOKES
	var bones: Array[Vector2] = [Vector2.ZERO]
	if (limb < 2 and depth == 1) or (limb >= 2 and depth == 1):
		bones = [Vector2(-0.30, 0.05) * thick, Vector2(0.34, -0.04) * thick]
	for n in bones.size():
		var wide: float = thick * (0.27 if bones.size() == 1 else [0.21, 0.15][n])
		var tall := (0.020 if short else 0.034) * dice.randf_range(0.8, 1.25)
		var root := middle + side * bones[n].x + other * bones[n].y
		const FACES := 9
		var tips := PackedFloat32Array()
		for k in FACES:
			tips.append(tall * (0.55 + 0.55 * dice.randf()))
		for k in FACES:
			var next := (k + 1) % FACES
			var one := side * cos(TAU * k / FACES) + other * sin(TAU * k / FACES)
			var two := side * cos(TAU * next / FACES) + other * sin(TAU * next / FACES)
			var low_a := root + one * wide - way * 0.012
			var low_b := root + two * wide - way * 0.012
			var top_a := root + one * wide * 0.92 + way * tips[k]
			var top_b := root + two * wide * 0.92 + way * tips[next]
			var pit := root + way * tall * 0.25
			for corner: Array in [[low_a, BONE.lerp(RED, 0.75)], [top_a, BONE], [top_b, BONE], [low_a, BONE.lerp(RED, 0.75)], [top_b, BONE], [low_b, BONE.lerp(RED, 0.75)], [top_a, BONE], [pit, MARROW], [top_b, BONE]]:
				tool.set_color(corner[1])
				tool.add_vertex(frame * (corner[0] as Vector3))
	# Shreds of skin and sinew.
	for n in (7 if thick > 0.05 else 5):
		var k := dice.randi() % SPOKES
		var turn := TAU * k / SPOKES
		var out := side * cos(turn) + other * sin(turn)
		var across := way.cross(out) * thick * dice.randf_range(0.08, 0.18)
		var from: Vector3 = middle + out * round_[k] * dice.randf_range(0.62, 0.93) - way * 0.006
		var tip: Vector3 = from + way * dice.randf_range(0.020, 0.055) + out * dice.randf_range(-0.012, 0.010)
		var color: Color = [RED, MEAT, FAT.lerp(RED, 0.4)][n % 3]
		var bulge := out * 0.004
		for corner: Vector3 in [from - across, from + bulge, tip, from + bulge, from + across, tip, from + across, from - across, tip]:
			tool.set_color(color)
			tool.add_vertex(frame * corner)
	tool.generate_normals()
	return tool.commit(onto)
