extends SceneTree
## Refit the clothes and shoulders of the playable people, without touching the shared
## skeleton, the skin weights, the UVs or the textures.
##   godot --headless --path godot -s res://tools/tailor_people.gd [-- drift niko ...]
##
## Every step is a smooth change of shape in the rest pose. Layers that sit on top of each
## other (skin, shirt, jacket, collar) keep their order, so nothing starts to poke through.
## A fitted mesh is marked and refused the second time; restore the original file first.

const Crew := preload("res://scripts/crew_skin.gd")
const ART := "res://mockup_assets/range_character/"
const DONE := &"tailored"
const STEP := 0.0004  # How far the shape is sampled to turn a normal.

## Height, how much of the width is kept, how much of the depth is kept.
const TORSO_M: Array[Vector3] = [
	Vector3(0.82, 1.0, 1.0), Vector3(0.93, 0.955, 0.95), Vector3(1.04, 0.885, 0.88), Vector3(1.14, 0.865, 0.87),
	Vector3(1.25, 0.925, 0.93), Vector3(1.36, 0.985, 0.98), Vector3(1.46, 0.98, 1.0), Vector3(1.54, 1.0, 1.0)]
const TORSO_F: Array[Vector3] = [
	Vector3(0.80, 1.0, 1.0), Vector3(0.90, 0.96, 0.95), Vector3(1.00, 0.945, 0.92), Vector3(1.10, 0.95, 0.93),
	Vector3(1.22, 0.985, 0.97), Vector3(1.34, 1.0, 1.0), Vector3(1.54, 1.0, 1.0)]
## Height, centre of the leg across and in depth, and the leg inside the cloth.
const LEG: Array[Vector4] = [
	Vector4(0.10, 0.120, -0.070, 0.047), Vector4(0.20, 0.125, -0.084, 0.050), Vector4(0.30, 0.126, -0.084, 0.058),
	Vector4(0.42, 0.122, -0.068, 0.058), Vector4(0.52, 0.116, -0.044, 0.062), Vector4(0.64, 0.112, -0.034, 0.072),
	Vector4(0.80, 0.110, -0.030, 0.085)]


class Fit:
	var female := false
	var hero_tee := false  # The V-neck becomes a crew neck.
	var vest := false  # Its armholes stand off the sleeves and need to be tucked in.
	var bulk := 1.0  # Padded clothes keep more of their volume.
	var joint_x := 0.212
	var joint_y := 1.455
	var arm_y := 1.447
	var wrist := 0.706
	var neck_y := 1.505

	func _init(is_female: bool) -> void:
		female = is_female
		if female:
			joint_x = 0.152
			joint_y = 1.418
			arm_y = 1.411
			wrist = 0.641
			neck_y = 1.462

	## hand: this piece ends in fingers. neck: how far the collar step applies to this vertex.
	func shape(p: Vector3, hand: bool, neck: float, collar: bool, tee: bool) -> Vector3:
		var out := p
		if hero_tee:
			out = _crew_neck(out) if tee else _under_tee(out)
		if neck > 0.0:
			out = _collar(out, neck, collar)
		out = _torso(out)
		out = _shoulder(out)
		if not hand:
			out = _sleeve(out)
		return _trouser(out)

	func _torso(p: Vector3) -> Vector3:
		var keep := _curve(TORSO_F if female else TORSO_M, p.y)
		# In the rest pose the arms reach straight out from the upper chest.
		var arm := smoothstep(joint_x - 0.03, joint_x + 0.07, absf(p.x)) * smoothstep(1.20, 1.34, p.y)
		keep = Vector2.ONE.lerp(keep, bulk * (1.0 - arm))
		return Vector3(p.x * keep.x, p.y, -0.018 + (p.z + 0.018) * keep.y)

	func _shoulder(p: Vector3) -> Vector3:
		# Slope from the neck to the point of the shoulder instead of a square shelf.
		var over := p.y - joint_y
		if over <= 0.0:
			return p
		var x := absf(p.x)
		var cap := smoothstep(joint_x * 0.42, joint_x + 0.01, x) * (1.0 - smoothstep(joint_x + 0.08, joint_x + 0.22, x))
		p.y = joint_y + over * (1.0 - (0.16 if female else 0.30) * cap)
		return p

	func _sleeve(p: Vector3) -> Vector3:
		var x := absf(p.x)
		var on := smoothstep(joint_x - 0.01, joint_x + 0.06, x) * smoothstep(arm_y - 0.14, arm_y - 0.085, p.y)
		if on <= 0.0:
			return p
		var along := clampf((x - joint_x) / (wrist - joint_x), 0.0, 1.0)
		var core := lerpf(0.041 if female else 0.046, 0.033 if female else 0.037, along)
		var slack := lerpf(0.28, 0.46, along) * lerpf(0.55, 1.0, bulk)
		var axis := Vector2(arm_y, (-0.055 if female else -0.078) + 0.012 * smoothstep(0.75, 1.0, along))
		var off := Vector2(p.y, p.z) - axis
		off *= _tighten(off.length(), core, slack * on)
		if vest:
			off *= _tighten(off.length(), 0.056, 0.62 * smoothstep(joint_x - 0.03, joint_x + 0.02, x))
		return Vector3(p.x, axis.x + off.x, axis.y + off.y)

	func _trouser(p: Vector3) -> Vector3:
		var on := smoothstep(0.055, 0.10, p.y) * (1.0 - smoothstep(0.62, 0.82, p.y))
		if on <= 0.0:
			return p
		var leg := _leg(p.y)
		var side := signf(p.x)
		var off := Vector2(absf(p.x) - leg.x, p.z - leg.y)
		var slack := lerpf(0.66, 0.34, smoothstep(0.14, 0.66, p.y))
		# A little ease on the kneecap, so the leg has a knee and is not one long tube.
		slack -= 0.10 * smoothstep(0.42, 0.50, p.y) * (1.0 - smoothstep(0.54, 0.64, p.y)) * smoothstep(-0.01, 0.05, off.y)
		off *= _tighten(off.length(), leg.z, slack * on)
		return Vector3(side * (leg.x + off.x), p.y, leg.y + off.y)

	func _collar(p: Vector3, amount: float, collar: bool) -> Vector3:
		var up := p.y - neck_y
		if up <= -0.05:
			return p
		var on := smoothstep(-0.05, 0.02, up) * amount
		var axis := Vector2(0.0, lerpf(-0.040, -0.022, smoothstep(0.0, 0.10, up)))
		var off := Vector2(p.x, p.z) - axis
		var far := off.length()
		on *= 1.0 - smoothstep(0.13, 0.24, far)
		off *= _tighten(far, 0.056 if female else 0.066, 0.42 * on)
		if collar and up > 0.0:
			p.y = neck_y + up * (1.0 - 0.24 * amount)
		return Vector3(axis.x + off.x, p.y, axis.y + off.y)

	func _crew_neck(p: Vector3) -> Vector3:
		var x := absf(p.x)
		if p.z < -0.03 or x > 0.10:
			return p
		var cut := 1.416 + 0.30 * x + 3.2 * x * x
		var crew := 1.443 + 3.3 * x * x
		var lift := maxf(crew - cut, 0.0) * smoothstep(-0.12, 0.0, p.y - cut) * smoothstep(-0.03, 0.0, p.z)
		p.y += lift
		p.z -= lift * 0.76  # Follow the slope of the chest up to the neck.
		return p

	# The chest that the V used to show now lies under cloth. Sink it so a lean never shows it.
	func _under_tee(p: Vector3) -> Vector3:
		var below := 1.458 + 3.3 * p.x * p.x - p.y
		p.z -= 0.020 * smoothstep(-0.002, 0.030, below) * smoothstep(-0.03, 0.0, p.z) * (1.0 - smoothstep(0.09, 0.12, absf(p.x))) * smoothstep(1.30, 1.36, p.y)
		return p

	## Take up part of whatever lies beyond the body inside. It never changes which is outside.
	func _tighten(far: float, core: float, slack: float) -> float:
		return 1.0 if far <= core else (core + (far - core) * (1.0 - slack)) / far

	func _curve(table: Array[Vector3], y: float) -> Vector2:
		if y <= table[0].x:
			return Vector2(table[0].y, table[0].z)
		for i in table.size() - 1:
			var a := table[i]
			var b := table[i + 1]
			if y < b.x:
				var t := smoothstep(a.x, b.x, y)
				return Vector2(lerpf(a.y, b.y, t), lerpf(a.z, b.z, t))
		return Vector2(table[-1].y, table[-1].z)

	func _leg(y: float) -> Vector3:
		for i in LEG.size() - 1:
			var a := LEG[i]
			var b := LEG[i + 1]
			if y < b.x:
				var t := clampf((y - a.x) / (b.x - a.x), 0.0, 1.0)
				return Vector3(lerpf(a.y, b.y, t), lerpf(a.z, b.z, t), lerpf(a.w, b.w, t))
		return Vector3(LEG[-1].y, LEG[-1].z, LEG[-1].w)


func _initialize() -> void:
	var wanted := OS.get_cmdline_user_args()
	var jobs: Array[Dictionary] = []
	for id: String in Crew.CREW:
		var who: Dictionary = Crew.CREW[id]
		jobs.append({"file": who["file"], "female": who["female"]})
	jobs.append({"file": "pace", "female": true})
	jobs = jobs.filter(func(job: Dictionary) -> bool: return wanted.is_empty() or wanted.has(job["file"]))
	for job in jobs:
		job["mesh"] = load(ART + String(job["file"]) + ".res")
		job["binds"] = _binds(bool(job["female"]))
	var ok := not jobs.is_empty()
	for job in jobs:
		if (job["mesh"] as ArrayMesh).has_meta(DONE):
			push_error("%s is already fitted" % job["file"])
			ok = false
	if ok:
		# Meshes talk to the renderer, so only the geometry work leaves the main thread.
		for job in jobs:
			job["arrays"] = (job["mesh"] as ArrayMesh).surface_get_arrays(0)
		var group := WorkerThreadPool.add_group_task(func(i: int) -> void: _tailor(jobs[i]), jobs.size(), 4)
		WorkerThreadPool.wait_for_group_task_completion(group)
		for job in jobs:
			var mesh := _finish(job["arrays"])
			mesh.set_meta(DONE, 1)
			print(job["file"], ": moved up to %.3f m, %d pieces" % [job["moved"], job["pieces"]])
			ok = ResourceSaver.save(mesh, ART + String(job["file"]) + ".res", ResourceSaver.FLAG_COMPRESS) == OK and ok
	quit(0 if ok else 1)


## The skin bind of every bone.
func _binds(female: bool) -> Dictionary:
	var rig := (load("res://mockup_assets/quaternius_superhero_%s" % ("female.gltf" if female else "male.glb")) as PackedScene).instantiate()
	var skeleton := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var found := {}
	for mesh: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if String(mesh.name).to_lower().begins_with("superhero_"):
			for i in mesh.skin.get_bind_count():
				var bone := String(mesh.skin.get_bind_name(i))
				found[bone if not bone.is_empty() else skeleton.get_bone_name(mesh.skin.get_bind_bone(i))] = i
	rig.free()
	return found


func _tailor(job: Dictionary) -> void:
	var arrays: Array = job["arrays"]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var fit := Fit.new(job["female"])
	fit.hero_tee = job["file"] == "pace"
	fit.vest = job["file"] == "rowan"
	fit.bulk = {"bone": 0.7, "rowan": 0.8}.get(job["file"], 1.0)
	var piece := _pieces(points, arrays[Mesh.ARRAY_INDEX])
	var bounds := {}
	for i in points.size():
		var box: AABB = bounds.get(piece[i], AABB(points[i], Vector3.ZERO))
		bounds[piece[i]] = box.expand(points[i])
	var kinds := {}
	for id: int in bounds:
		var box: AABB = bounds[id]
		var wide := maxf(absf(box.position.x), absf(box.end.x))
		kinds[id] = {
			"hand": wide > fit.wrist + 0.06,
			"collar": box.position.y > fit.neck_y - 0.09 and box.end.y < fit.neck_y + 0.14 and box.size.x > 0.12 and wide < 0.2,
			"chest": box.size.x > 0.2 and box.size.x < 0.3 and box.position.y > 1.3 and box.end.y > 1.7,
			"tee": fit.hero_tee and box.size.x > 0.5 and box.size.y > 0.5,
		}
	var binds: Dictionary = job["binds"]
	var per := bones.size() / points.size()
	var moved := 0.0
	var rest := points.duplicate()
	for i in points.size():
		var p := points[i]
		var kind: Dictionary = kinds[piece[i]]
		var held := 0.0
		for k in per:
			if bones[i * per + k] == binds["Head"]:
				held += weights[i * per + k]
		var neck := 1.0 - smoothstep(0.05, 0.5, held)
		var hand: bool = kind["hand"]
		var collar: bool = kind["collar"]
		var tee: bool = kind["tee"]
		var n := normals[i]
		var a := n.cross(Vector3.UP if absf(n.y) < 0.8 else Vector3.RIGHT).normalized()
		var b := n.cross(a)
		var at := fit.shape(p, hand, neck, collar, tee)
		var along := fit.shape(p + a * STEP, hand, neck, collar, tee) - at
		var across := fit.shape(p + b * STEP, hand, neck, collar, tee) - at
		var turned := along.cross(across).normalized()
		points[i] = at
		normals[i] = turned if turned.dot(n) > 0.0 else n
		moved = maxf(moved, at.distance_to(p))
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	if fit.hero_tee:
		_drop_covered(arrays, rest, piece, kinds)
	arrays[Mesh.ARRAY_TANGENT] = null
	job["moved"] = moved
	job["pieces"] = bounds.size()


## The chest under the crew neck and the lining behind its lower edge are always covered.
## Without them nothing can push out through the cloth when the shoulders twist.
func _drop_covered(arrays: Array, rest: PackedVector3Array, piece: PackedInt32Array, kinds: Dictionary) -> void:
	var kept := PackedInt32Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for t in range(0, indices.size(), 3):
		var chest := true
		var lining := true
		var at_edge := false
		for k in 3:
			var i := indices[t + k]
			var p := rest[i]
			var kind: Dictionary = kinds[piece[i]]
			var x := absf(p.x)
			chest = chest and kind["chest"] and p.z > -0.02 and x < 0.055 and p.y < 1.450 + 3.3 * x * x
			lining = lining and kind["tee"] and p.z > 0.0 and x < 0.075 and p.y > 1.40 and normals[i].z < -0.2
			at_edge = at_edge or p.y < 1.422 + 0.30 * x + 3.2 * x * x
		if not (chest or (lining and at_edge)):
			kept.append_array(indices.slice(t, t + 3))
	arrays[Mesh.ARRAY_INDEX] = kept


func _finish(arrays: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
	importer.generate_lods(60.0, 25.0, [])
	return importer.get_mesh()


## Number the separate pieces of the outfit. Seams in the UVs do not split a piece.
func _pieces(points: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	var first := {}
	var parent := PackedInt32Array()
	parent.resize(points.size())
	for i in points.size():
		var key := Vector3i((points[i] * 100000.0).round())
		parent[i] = first.get_or_add(key, i)
	for t in range(0, indices.size(), 3):
		var a := _root(parent, indices[t])
		for k in [1, 2]:
			var b := _root(parent, indices[t + k])
			if a != b:
				parent[maxi(a, b)] = mini(a, b)
				a = mini(a, b)
	for i in points.size():
		parent[i] = _root(parent, i)
	return parent


func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i
