extends Node
## Rebuild the range meshes from the shipped rigs without changing bone transforms.
## Run from the Godot project: godot --headless res://tools/bake_range_characters.tscn

const HUMANOID := preload("res://scripts/mockup_human.gd")
const DESTINATION := "res://mockup_assets/range_character/"

func _ready() -> void:
	var drift_only := "--drift" in OS.get_cmdline_user_args()
	for slim in [false, true]:
		if drift_only and not slim:
			continue
		var human := HUMANOID.new()
		add_child(human)
		human.setup(slim)
		var body := human._dst.get_parent()
		var src: ArrayMesh
		var skin: Skin
		for node in body.find_children("*", "MeshInstance3D", true, false):
			if String(node.name).to_lower().begins_with("superhero_"):
				src = node.mesh as ArrayMesh
				skin = node.skin
				break
		if src == null or skin == null or src.get_surface_count() == 0:
			push_error("Cannot find the source Quaternius mesh.")
			get_tree().quit(1)
			return
		var path := DESTINATION + ("drift.res" if drift_only else ("female.res" if slim else "male.res"))
		var result := _bake_drift(src, skin, human._dst) if drift_only else _bake(src, skin, human._dst, slim)
		if ResourceSaver.save(result, path, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("Could not save " + path)
			get_tree().quit(1)
			return
		print("Baked ", path, ": ", result.get_surface_count(), " surfaces")
		human.queue_free()
	get_tree().quit()


func _bake_drift(src: ArrayMesh, skin: Skin, skel: Skeleton3D) -> ArrayMesh:
	# The painted stock outfit partitions the same original vertex stream. Drift
	# uses a new opaque silhouette, without a second, masked clothing surface.
	var attrs := src.surface_get_arrays(0)
	var rest: PackedVector3Array = attrs[Mesh.ARRAY_VERTEX]
	var points := rest.duplicate()
	var indices := PackedInt32Array()
	for i in src.get_surface_count():
		var tris: PackedInt32Array = src.surface_get_arrays(i)[Mesh.ARRAY_INDEX]
		for j in range(0, tris.size(), 3):
			if maxf(rest[tris[j]].y, maxf(rest[tris[j + 1]].y, rest[tris[j + 2]].y)) >= .087:
				indices.append_array(PackedInt32Array([tris[j], tris[j + 1], tris[j + 2]]))
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for i in rest.size():
		var p := rest[i]
		points[i] = _drift_shape(p)
		uv.append(Vector2(p.z, 0.0))
		uv2.append(Vector2(p.x, p.y))
	attrs[Mesh.ARRAY_VERTEX] = points
	attrs[Mesh.ARRAY_INDEX] = indices
	attrs[Mesh.ARRAY_TEX_UV] = uv
	attrs[Mesh.ARRAY_TEX_UV2] = uv2
	_soften_shoulders(attrs, rest, _shoulder_bindings(skin, skel), true)
	var welded := {}
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var face := (points[c] - points[a]).cross(points[b] - points[a])
		for j in [a, b, c]:
			var key := Vector3i((rest[j] * 100000.0).round())
			welded[key] = (welded.get(key, Vector3.ZERO) as Vector3) + face
	var normals: PackedVector3Array = attrs[Mesh.ARRAY_NORMAL]
	for i in rest.size():
		var key := Vector3i((rest[i] * 100000.0).round())
		var sum: Vector3 = welded.get(key, Vector3.ZERO)
		if not sum.is_zero_approx():
			normals[i] = sum.normalized()
	attrs[Mesh.ARRAY_NORMAL] = normals
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _smooth_mesh(attrs))
	return result


func _drift_shape(p: Vector3) -> Vector3:
	var out := _natural(p, true)
	var x := absf(p.x)
	if p.y < .98:
		# Straight-cut trousers, with real volume around the ankle and knee.
		var leg := smoothstep(.09, .16, p.y) * (1.0 - smoothstep(.70, .92, p.y))
		var ankle := 1.0 - smoothstep(.18, .38, p.y)
		out.x += signf(p.x) * (x - .111) * leg * (.15 + .46 * ankle)
		out.z += (p.z + .04) * leg * (.17 + .35 * ankle)
		return out
	var sleeve := smoothstep(.178, .26, x) * (1.0 - smoothstep(.585, .633, x))
	sleeve *= 1.0 - smoothstep(1.48, 1.515, p.y)
	var elbow := exp(-pow((x - .407) / .11, 2.0))
	out.y += (out.y - 1.409) * sleeve * (.21 + .27 * elbow)
	out.z += (out.z + .058) * sleeve * (.25 + .21 * elbow)
	var jacket := smoothstep(.966, 1.03, p.y) * (1.0 - smoothstep(1.389, 1.50, p.y))
	jacket *= 1.0 - smoothstep(.154, .256, x)
	var waist := 1.0 - smoothstep(1.025, 1.19, p.y)
	out.x *= 1.0 + jacket * (.069 + .04 * waist)
	out.z += (p.z + .038) * jacket * .20
	var front := smoothstep(.017,.081,p.z) * jacket * smoothstep(1.14,1.27,p.y)
	var front_plane := .089 + .016 * (1.0 - smoothstep(.02,.145,x))
	out.z = lerpf(out.z, front_plane, front * .84)
	return out

func _bake(src: ArrayMesh, skin: Skin, skel: Skeleton3D, slim: bool) -> ArrayMesh:
	# The source dress preserves the original vertex stream on every material surface.
	# Collapse its index partitions before building the skin and the tailored outer shell.
	var template := src.surface_get_arrays(0)
	var all_triangles := PackedInt32Array()
	for i in src.get_surface_count():
		all_triangles.append_array(src.surface_get_arrays(i)[Mesh.ARRAY_INDEX])
	var original: PackedVector3Array = template[Mesh.ARRAY_VERTEX]
	var result := ArrayMesh.new()
	var shoulder_bindings := _shoulder_bindings(skin, skel)
	assert(shoulder_bindings.size() == 5, "Range mesh is missing shoulder skin binds")
	for slot in range(2):
		var surface := template.duplicate(true)
		var vertices := original.duplicate()
		var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
		var uv0 := PackedVector2Array()
		var uv1 := PackedVector2Array()
		var shell := slot == 1
		for k in original.size():
			var p := original[k]
			uv0.append(Vector2(p.z, 0.0))
			uv1.append(Vector2(p.x, p.y))
			var shaped := _tailor(p, slim) if shell else p
			var fitted := _natural(shaped, slim)
			if shell:
				fitted = _fit_sleeve_cap(fitted, p, slim)
			vertices[k] = fitted
			if shell:
				var chest := smoothstep(1.01, 1.16, p.y) * (1.0 - smoothstep(1.42, 1.53, p.y))
				var spread := 1.0 - smoothstep(.071, .168, absf(p.x))
				var depth := smoothstep(.031, .082, absf(p.z + .026))
				var rounded := Vector3(p.x * 2.3, (p.y - 1.25) * .12, signf(p.z + .026)).normalized()
				normals[k] = normals[k].lerp(rounded, .54 * chest * spread * depth).normalized()
		surface[Mesh.ARRAY_VERTEX] = vertices
		surface[Mesh.ARRAY_NORMAL] = normals
		surface[Mesh.ARRAY_TEX_UV] = uv0
		surface[Mesh.ARRAY_TEX_UV2] = uv1
		surface[Mesh.ARRAY_INDEX] = _visible_triangles(all_triangles, original, slim, shell)
		_soften_shoulders(surface, original, shoulder_bindings, slim)
		surface = _smooth_mesh(surface)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	return result

func _fit_sleeve_cap(fitted: Vector3, rest: Vector3, slim: bool) -> Vector3:
	var upper := .1516 if slim else .2120
	var shoulder_y := 1.4181 if slim else 1.4555
	var shoulder_z := -.0543 if slim else -.0654
	var cuff := .340 if slim else .420
	var x := absf(rest.x)
	# Ease the exaggerated deltoid into the straight sleeve. Stop short of
	# the cuff so the seam still meets the arm without any visible gap.
	var cap := smoothstep(upper - .026, upper + .054, x)
	cap *= 1.0 - smoothstep(cuff - .070, cuff - .018, x)
	cap *= smoothstep(shoulder_y - .135, shoulder_y - .066, rest.y)
	cap *= 1.0 - smoothstep(shoulder_y + .075, shoulder_y + .109, rest.y)
	fitted.y = lerpf(fitted.y, shoulder_y, .16 * cap)
	fitted.z = lerpf(fitted.z, shoulder_z, .20 * cap)
	return fitted

func _shoulder_bindings(skin: Skin, skel: Skeleton3D) -> Dictionary:
	var result := {}
	for id in skin.get_bind_count():
		var name := skin.get_bind_name(id)
		if name == &"":
			var index := skin.get_bind_bone(id)
			if index < 0 or index >= skel.get_bone_count():
				continue
			name = skel.get_bone_name(index)
		if name in [&"spine_03", &"clavicle_l", &"clavicle_r", &"upperarm_l", &"upperarm_r"]:
			result[name] = id
	return result


func _soften_shoulders(surface: Array, rest: PackedVector3Array, binds: Dictionary, slim: bool) -> void:
	var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = surface[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = surface[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	if binds.size() != 5 or bones.size() != rest.size() * 4 or weights.size() != bones.size():
		return
	var shoulder_x := .1516 if slim else .2120
	var shoulder_y := 1.4181 if slim else 1.4555
	var zone := PackedFloat32Array()
	zone.resize(rest.size())
	var chest_id: int = binds[&"spine_03"]
	for i in rest.size():
		var p := rest[i]
		var rel := absf(p.x) - shoulder_x
		var y := p.y - shoulder_y
		# Keep the neck, chest center, elbow and cuffs on their authored weights.
		var influence := smoothstep(-.085, -.045, rel) * (1.0 - smoothstep(.091, .141, rel))
		influence *= smoothstep(-.174, -.103, y) * (1.0 - smoothstep(.061, .102, y))
		zone[i] = influence
		if influence <= .001:
			continue
		var clavicle: int = binds[&"clavicle_l" if p.x > 0 else &"clavicle_r"]
		var upper: int = binds[&"upperarm_l" if p.x > 0 else &"upperarm_r"]
		var arm_share := smoothstep(-.049, .103, rel + minf(0.0, y + .019) * .20)
		var collar_share := (1.0 - arm_share) * lerpf(.30, .79, smoothstep(-.097, .039, y))
		var goal := {upper: arm_share, clavicle: collar_share, chest_id: 1.0 - arm_share - collar_share}
		var blended := {}
		var mix := .84 * influence
		for j in 4:
			var id := bones[i * 4 + j]
			var w := weights[i * 4 + j] * (1.0 - mix)
			if w > .0001:
				blended[id] = float(blended.get(id, 0.0)) + w
		for id in goal:
			blended[id] = float(blended.get(id, 0.0)) + goal[id] * mix
		var ids := blended.keys()
		ids.sort_custom(func(a, b): return blended[a] > blended[b] if blended[a] != blended[b] else a < b)
		var total := 0.0
		for j in mini(ids.size(), 4):
			total += blended[ids[j]]
		for j in 4:
			bones[i * 4 + j] = ids[j] if j < ids.size() else 0
			weights[i * 4 + j] = blended[ids[j]] / total if j < ids.size() else 0.0

	# The old shoulder normals came from the unshaped base mesh. Accumulate face
	# normals on the tailored surface and weld coincident corners at UV seams.
	var welded := {}
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if maxf(zone[a], maxf(zone[b], zone[c])) <= .001:
			continue
		var face := (points[c] - points[a]).cross(points[b] - points[a])
		for id in [a, b, c]:
			var key := Vector3i((points[id] * 10000.0).round())
			welded[key] = (welded.get(key, Vector3.ZERO) as Vector3) + face
	for i in points.size():
		if zone[i] <= .001:
			continue
		var key := Vector3i((points[i] * 10000.0).round())
		var face_normal: Vector3 = welded.get(key, Vector3.ZERO)
		if not face_normal.is_zero_approx():
			normals[i] = normals[i].lerp(face_normal.normalized(), .70 * zone[i]).normalized()
	surface[Mesh.ARRAY_BONES] = bones
	surface[Mesh.ARRAY_WEIGHTS] = weights
	surface[Mesh.ARRAY_NORMAL] = normals


func _visible_triangles(indices: PackedInt32Array, original: PackedVector3Array, slim: bool, shell: bool) -> PackedInt32Array:
	var keep := PackedInt32Array()
	var cuff := .340 if slim else .420
	var neck := 1.448 if slim else 1.486
	for i in range(0, indices.size(), 3):
		var a := original[indices[i]]
		var b := original[indices[i + 1]]
		var c := original[indices[i + 2]]
		if maxf(a.y, maxf(b.y,c.y)) < .113:
			continue
		var in_skin := 0
		var in_clothes := 0
		for p: Vector3 in [a,b,c]:
			var x := absf(p.x)
			var collar := neck + x * .51 + maxf(p.z,0.0) * .16
			if x > cuff + .012 or (x < .133 and p.y > collar + .012):
				in_skin += 1
			if x < cuff - .012 and (x > .156 or p.y < collar - .012):
				in_clothes += 1
		# Preserve any faces crossing a material edge so the shared shader can trim them.
		if (shell and in_skin == 3) or (not shell and in_clothes == 3):
			continue
		keep.append(indices[i])
		keep.append(indices[i + 1])
		keep.append(indices[i + 2])
	return keep

func _tailor(v: Vector3, slim: bool) -> Vector3:
	var x := absf(v.x)
	var y := v.y
	var z := v.z
	var waist := .949 if slim else .972
	var upper := .1516 if slim else .2120
	var cuff := .340 if slim else .420
	var arm_y := 1.418 if slim else 1.456
	if y < waist+.012:
		var hip := .111 if slim else .114
		var pants := smoothstep(.11,.21,y) * (1.0 - .66*smoothstep(.81,waist,y))
		# Carry a straighter line from the knee toward the ankle.
		var leg := smoothstep(.112,.29,y) * (1.0-smoothstep(.56,.68,y))
		v.x += signf(v.x) * ((x-hip) * (.12*pants + .18*leg) + .007*pants)
		v.z = lerpf(z, (z+.038)*1.18-.038, pants) + .009 * smoothstep(.00,.055,z) * pants
	else:
		var arm_mix := smoothstep(upper + .019, upper + .090, x)
		var neck_fade := 1.0 - smoothstep(arm_y+.014,arm_y+.086,y) * (1.0-smoothstep(.093,.147,x))
		var hem := 1.0 - smoothstep(waist+.043,waist+.235,y)
		var chest := smoothstep(waist+.078,waist+.30,y)
		var drape := z + (z+.035)*(.087 + hem*.095) + .012*hem*(1.0-smoothstep(-.088,-.033,z))
		var broad_front := (.106 if slim else .103) + .016 * chest
		drape = lerpf(drape,broad_front,.53*smoothstep(.029,.085,z)*neck_fade)
		var body_w := 1.060 + .102*hem
		var sleeve_hem := smoothstep(cuff-.069,cuff-.017,x)
		var sleeve_z := z + (z+.055)*(.055+.09*sleeve_hem)
		var sleeve_y := y + (y-arm_y)*(.045+.115*sleeve_hem)
		v.x = lerpf(v.x,v.x*body_w,(1.0-arm_mix)*neck_fade)
		v.y = lerpf(y-.008*hem,sleeve_y,arm_mix)
		v.z = lerpf(drape,sleeve_z,arm_mix)
		# Match the exposed body exactly at the collar and sleeve edges.
		# Separate shell vertices otherwise pull away from the neck when it turns.
		var collar := (1.448 if slim else 1.486) + x * .51 + maxf(z,0.0) * .16
		var collar_blend := lerpf(smoothstep(.0,.063,collar-y), 1.0, smoothstep(.091,.149,x))
		var cuff_blend := smoothstep(.0,.047,cuff-x)
		v = Vector3(signf(v.x)*x,y,z).lerp(v,collar_blend*cuff_blend)
	return v

func _natural(p: Vector3, slim: bool) -> Vector3:
	var x := absf(p.x)
	var y := p.y
	var z := p.z
	var hip_joint := .1114 if slim else .1143
	var shoulder := .1516 if slim else .2120
	var neck_level := 1.465 if slim else 1.504
	var arm_level := 1.418 if slim else 1.456
	var elbow := .3919 if slim else .4630
	var wrist := .6411 if slim else .7065
	var out := p
	if y < 1.015:
		var thigh := smoothstep(.506,.790,y) * (1.0 - smoothstep(.870,1.015,y))
		var calf := smoothstep(.136,.329,y) * (1.0-smoothstep(.418,.550,y))
		var lower := smoothstep(.124,.267,y)
		var leg_center := hip_joint * (1.0-(.014 if slim else .030)*lower)
		var thigh_scale := 1.0 - (.23 if slim else .25)*thigh - .17*calf
		var width := lerpf(x,leg_center + (x-hip_joint)*thigh_scale,smoothstep(.007,.044,x))
		out.x = signf(p.x) * width
		out.z = -.039 + (z + .039) * (1.0 - .18*thigh - .15*calf)
		out.y = y - .012 * smoothstep(.18,.49,y) * (1.0-smoothstep(.52,.84,y))
	else:
		var at_arm := smoothstep(shoulder*.87,shoulder+.102,x) * (1.0-smoothstep(arm_level+.054,arm_level+.114,y))
		var arm_far := smoothstep(shoulder+.048,shoulder+.124,x)
		var neck := smoothstep(neck_level-.059,neck_level+.042,y) * (1.0-smoothstep(.071,.150,x))
		var shoulder_band := smoothstep(1.185,arm_level+.022,y) * (1.0-neck)
		var middle := smoothstep(1.018,1.110,y)*(1.0-smoothstep(1.17,1.30,y))
		var torso_width := 1.0 - (.070 if slim else .145)*shoulder_band + (.065 if slim else .087)*middle
		var torso_depth := 1.0 - (.132 if slim else .146)*shoulder_band + .070*middle
		var torso_x := x*torso_width
		# Keep the wrist, hands, and finger silhouettes aligned to the original grip rig.
		var hand_guard := 1.0 - smoothstep(wrist - .080, wrist - .013, x)
		var arm_x := x - (.012 if slim else .019)*arm_far*hand_guard
		var biceps := smoothstep(shoulder+.025,shoulder+.104,x) * (1.0-smoothstep(elbow-.046,elbow+.018,x))
		var forearm := smoothstep(elbow-.013,elbow+.039,x) * (1.0-smoothstep(wrist-.050,wrist+.018,x))
		var volume := 1.0 - ((.27 if slim else .31)*biceps + .24*forearm)*hand_guard
		var arm_z := -.058 + (z + .058)*volume
		var arm_shaped_y := arm_level + (y-arm_level)*volume
		var shoulder_drop := -.016*shoulder_band*smoothstep(.086,shoulder+.063,x)
		out.y = lerpf(y + shoulder_drop ,arm_shaped_y-.013*arm_far*hand_guard,at_arm)
		out.x = signf(p.x)*lerpf(torso_x,arm_x,at_arm)
		out.z = lerpf(-.031+(z+.031)*torso_depth,arm_z,at_arm)
	return out

func _smooth_mesh(attrs: Array) -> Array:
	var p: PackedVector3Array = attrs[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = attrs[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = attrs[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = attrs[Mesh.ARRAY_TEX_UV2]
	var bones: PackedInt32Array = attrs[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = attrs[Mesh.ARRAY_WEIGHTS]
	var tris: PackedInt32Array = attrs[Mesh.ARRAY_INDEX]
	if p.is_empty() or n.size() != p.size() or bones.size() != p.size()*4 or uv.size() != p.size() or uv2.size() != p.size():
		return attrs
	var original_count := p.size()
	var edges := {}
	var out := PackedInt32Array()
	for i in range(0,tris.size(),3):
		var tri := [tris[i],tris[i+1],tris[i+2]]
		var midpoints: Array[int] = []
		for e in range(3):
			var a: int = mini(tri[e],tri[(e+1)%3])
			var b: int = maxi(tri[e],tri[(e+1)%3])
			var key := Vector2i(a,b)
			if not edges.has(key):
				var idx := p.size()
				edges[key] = idx
				var delta := p[b] - p[a]
				# Curve the edge using its endpoint normals, but keep the authored form.
				var lift := (n[b]*delta.dot(n[b])-n[a]*delta.dot(n[a]))*.095
				var cap := minf(.0045,delta.length()*.20)
				p.append((p[a]+p[b])*.5+lift.limit_length(cap))
				n.append((n[a]+n[b]).normalized())
				uv.append((uv[a]+uv[b])*.5)
				uv2.append((uv2[a]+uv2[b])*.5)
				var influence := {}
				for v in [a,b]:
					for j in range(4):
						var weight: float = weights[v*4+j]
						if weight > .0001:
							var bone_id: int = bones[v*4+j]
							influence[bone_id] = float(influence.get(bone_id,0.0))+weight
				var ids := influence.keys()
				ids.sort_custom(func(l,r): return influence[l] > influence[r])
				var sum := 0.0
				for j in range(mini(4,ids.size())):
					sum += influence[ids[j]]
				for j in range(4):
					if j < ids.size():
						bones.append(ids[j])
						weights.append(influence[ids[j]]/maxf(sum,.0001))
					else:
						bones.append(0)
						weights.append(0.0)
			midpoints.append(edges[key])
		var a: int = tri[0]
		var b: int = tri[1]
		var c: int = tri[2]
		var ab: int = midpoints[0]
		var bc: int = midpoints[1]
		var ca: int = midpoints[2]
		out.append_array(PackedInt32Array([a,ab,ca, ab,b,bc, ca,bc,c, ab,bc,ca]))
	print("Refined surface ", tris.size()/3, " to ", out.size()/3, " triangles; added ", p.size()-original_count, " welded midpoints")
	attrs[Mesh.ARRAY_VERTEX] = p
	attrs[Mesh.ARRAY_NORMAL] = n
	attrs[Mesh.ARRAY_TEX_UV] = uv
	attrs[Mesh.ARRAY_TEX_UV2] = uv2
	attrs[Mesh.ARRAY_BONES] = bones
	attrs[Mesh.ARRAY_WEIGHTS] = weights
	attrs[Mesh.ARRAY_INDEX] = out
	attrs[Mesh.ARRAY_TANGENT] = null
	return attrs
