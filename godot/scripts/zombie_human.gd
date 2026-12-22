extends Node3D

# Playable zombie bodies. Same Superhero meshes as the player, zombie colors and shamble.
# Meshes and the animation library are loaded once and shared by the horde.

const UAL_PATH := "res://mockup_assets/ual/AnimationLibrary_Godot_Standard.gltf"
const MALE_PATH := "res://mockup_assets/quaternius_superhero_male.glb"
const FEMALE_PATH := "res://mockup_assets/quaternius_superhero_female.gltf"

const BONE_MAP := {
	"DEF-hips": "pelvis", "DEF-spine.001": "spine_01", "DEF-spine.002": "spine_02", "DEF-spine.003": "spine_03",
	"DEF-neck": "neck_01", "DEF-head": "Head",
	"DEF-shoulder.L": "clavicle_l", "DEF-upper_arm.L": "upperarm_l", "DEF-forearm.L": "lowerarm_l", "DEF-hand.L": "hand_l",
	"DEF-shoulder.R": "clavicle_r", "DEF-upper_arm.R": "upperarm_r", "DEF-forearm.R": "lowerarm_r", "DEF-hand.R": "hand_r",
	"DEF-thigh.L": "thigh_l", "DEF-shin.L": "calf_l", "DEF-foot.L": "foot_l", "DEF-toe.L": "ball_l",
	"DEF-thigh.R": "thigh_r", "DEF-shin.R": "calf_r", "DEF-foot.R": "foot_r", "DEF-toe.R": "ball_r",
	"DEF-thumb.01.L": "thumb_01_l", "DEF-thumb.02.L": "thumb_02_l", "DEF-thumb.03.L": "thumb_03_l",
	"DEF-f_index.01.L": "index_01_l", "DEF-f_index.02.L": "index_02_l", "DEF-f_index.03.L": "index_03_l",
	"DEF-f_middle.01.L": "middle_01_l", "DEF-f_middle.02.L": "middle_02_l", "DEF-f_middle.03.L": "middle_03_l",
	"DEF-f_ring.01.L": "ring_01_l", "DEF-f_ring.02.L": "ring_02_l", "DEF-f_ring.03.L": "ring_03_l",
	"DEF-f_pinky.01.L": "pinky_01_l", "DEF-f_pinky.02.L": "pinky_02_l", "DEF-f_pinky.03.L": "pinky_03_l",
	"DEF-thumb.01.R": "thumb_01_r", "DEF-thumb.02.R": "thumb_02_r", "DEF-thumb.03.R": "thumb_03_r",
	"DEF-f_index.01.R": "index_01_r", "DEF-f_index.02.R": "index_02_r", "DEF-f_index.03.R": "index_03_r",
	"DEF-f_middle.01.R": "middle_01_r", "DEF-f_middle.02.R": "middle_02_r", "DEF-f_middle.03.R": "middle_03_r",
	"DEF-f_ring.01.R": "ring_01_r", "DEF-f_ring.02.R": "ring_02_r", "DEF-f_ring.03.R": "ring_03_r",
	"DEF-f_pinky.01.R": "pinky_01_r", "DEF-f_pinky.02.R": "pinky_02_r", "DEF-f_pinky.03.R": "pinky_03_r",
}

# 1 and 2 are the regular male and female. 3 is the heavy dock worker, 4 the foreman.
const SHIRTS := {1: Color("3A4430"), 2: Color("6A403C"), 3: Color("A8561F"), 4: Color("2B3140")}

static var _anim_template: Node
static var _body_templates: Dictionary = {}

var option := 1
var _src: Skeleton3D
var _dst: Skeleton3D
var _anim: AnimationPlayer
var _pairs: Array = []
var _hip_scale := 1.0
var _clip := ""
var _hit_left := 0.0
var _flash_left := 0.0
var _flash_mats: Array = []
var crawling := false
var dead := false
var _attack_left := 0.0
var _crawl := 0.0
var _crawl_phase := 0.0
var _shamble_weight := 1.0
var _head_gone := false


func setup(which: int) -> void:
	option = which
	process_priority = 80
	_ensure_templates()
	if _anim_template == null or not _body_templates.has(option):
		push_error("Zombie body failed to load")
		return
	var anim_root := _anim_template.duplicate()
	var body: Node = _body_templates[option].duplicate()
	add_child(anim_root)
	add_child(body)
	body.rotation.y = PI
	_src = _find_skel(anim_root)
	_dst = _find_skel(body)
	_anim = _find_anim(anim_root)
	for mesh in anim_root.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = false
	_pairs.clear()
	for src_name in BONE_MAP:
		var s := _src.find_bone(src_name)
		var d := _dst.find_bone(BONE_MAP[src_name])
		if s >= 0 and d >= 0:
			_pairs.append([s, d])
	var src_hip := _global_rest(_src, _src.find_bone("DEF-hips")).origin.y
	var dst_hip := _global_rest(_dst, _dst.find_bone("pelvis")).origin.y
	_hip_scale = dst_hip / maxf(src_hip, 0.001)
	if option == 4:
		_add_hard_hat()
	_play_clip("Idle_Loop")
	if _anim and _anim.has_animation("Idle_Loop"):
		var idle := _anim.get_animation("Idle_Loop")
		_anim.seek(fmod(float(get_instance_id()) * 0.17, idle.length), true)
	_apply_pose()


func react_hit(head: bool = false) -> bool:
	if dead or crawling or _attack_left > 0.0:
		return true
	var clip := _first_clip(["Hit_Head", "Hit_Chest"] if head else ["Hit_Chest", "Hit_Head"])
	if clip.is_empty():
		return false
	_hit_left = minf(_clip_hold(clip, 0.42), 0.34)
	_play_clip(clip, false)
	return true


func animate(delta: float, speed: float, sprinting: bool, _on_floor: bool) -> void:
	if dead:
		return
	_hit_left = maxf(_hit_left - delta, 0.0)
	_attack_left = maxf(_attack_left - delta, 0.0)
	_crawl = move_toward(_crawl, 1.0 if crawling else 0.0, delta / 0.45)
	_crawl_phase = fmod(_crawl_phase + delta * (1.2 + speed * 3.4), TAU)
	if _hit_left > 0.0 or _attack_left > 0.0:
		return
	var want := "Idle_Loop"
	var pace := 1.0
	if speed > 0.15 and not crawling:
		want = "Sprint_Loop" if sprinting else "Walk_Loop"
		# Match the feet to the ground speed so faster zombies do not slide.
		pace = clampf(speed / (5.6 if sprinting else 1.9), 0.65, 1.9)
	if want != _clip:
		_play_clip(want)
	if _anim:
		_anim.speed_scale = pace


func attack() -> void:
	if dead:
		return
	_hit_left = 0.0
	_attack_left = 0.62
	if not crawling:
		_play_clip("Punch_Cross", false)


## Play a death and hold the last frame. Crawlers simply go limp where they are.
func die() -> void:
	dead = true
	_hit_left = 0.0
	if not crawling:
		_play_clip("Death01", false)
		if _anim:
			_anim.speed_scale = randf_range(1.25, 1.6)


func lose_head() -> void:
	_head_gone = true


func head_position() -> Vector3:
	if _dst == null:
		return global_position + global_basis.y * 1.6
	var bone := _dst.find_bone("Head")
	var pose := _dst.get_bone_global_pose(bone)
	return _dst.global_transform * (pose.origin + pose.basis.y.normalized() * 0.09)


func flash(seconds: float) -> void:
	if _flash_left > 0.0:
		_flash_left = seconds
		return
	_flash_left = seconds
	_flash_mats.clear()
	var glow := Boot.matte(Color("FFF4D6"))
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not mesh.visible:
			continue
		_flash_mats.append([mesh, mesh.material_override])
		mesh.material_override = glow


func _process(delta: float) -> void:
	_apply_pose()
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	if _flash_left <= 0.0:
		for pair in _flash_mats:
			var mesh: MeshInstance3D = pair[0]
			if is_instance_valid(mesh):
				mesh.material_override = pair[1]
		_flash_mats.clear()


func _add_hard_hat() -> void:
	var mount := BoneAttachment3D.new()
	mount.bone_name = "Head"
	_dst.add_child(mount)
	var paint := Boot.matte(Color("D9A21B"))
	var dome := MeshInstance3D.new()
	var half := SphereMesh.new()
	half.radius = 0.125
	half.height = 0.125
	half.is_hemisphere = true
	dome.mesh = half
	dome.material_override = paint
	dome.position = Vector3(0.0, 0.13, 0.01)
	mount.add_child(dome)
	var brim := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.15
	disc.bottom_radius = 0.155
	disc.height = 0.016
	brim.mesh = disc
	brim.material_override = paint
	brim.position = Vector3(0.0, 0.13, 0.03)
	mount.add_child(brim)


func _first_clip(names: Array) -> String:
	if _anim == null:
		return ""
	for clip in names:
		if _anim.has_animation(String(clip)):
			return String(clip)
	return ""


func _clip_hold(clip: String, fallback: float) -> float:
	if _anim and _anim.has_animation(clip):
		var animation := _anim.get_animation(clip)
		if animation:
			return maxf(animation.length, 0.2)
	return fallback


func _play_clip(clip: String, loop: bool = true) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	_clip = clip
	var animation := _anim.get_animation(clip)
	if animation:
		animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	_anim.speed_scale = 1.0
	_anim.play(clip, 0.12)


func _apply_pose() -> void:
	if _src == null or _dst == null:
		return
	for pair in _pairs:
		var s: int = pair[0]
		var d: int = pair[1]
		var src_rest := _global_rest(_src, s)
		var dst_rest := _global_rest(_dst, d)
		var src_pose := _src.get_bone_global_pose(s)
		var delta := src_pose.basis.get_rotation_quaternion() * src_rest.basis.get_rotation_quaternion().inverse()
		var want_global := Basis(delta) * dst_rest.basis
		var parent := _dst.get_bone_parent(d)
		var local_basis := want_global
		if parent >= 0:
			local_basis = _dst.get_bone_global_pose(parent).basis.inverse() * want_global
		_dst.set_bone_pose_rotation(d, local_basis.get_rotation_quaternion())
		if _dst.get_bone_name(d) == "pelvis":
			var want_origin := dst_rest.origin + (src_pose.origin - src_rest.origin) * _hip_scale
			var local_origin := want_origin
			if parent >= 0:
				local_origin = _dst.get_bone_global_pose(parent).affine_inverse() * want_origin
			_dst.set_bone_pose_position(d, local_origin)
	if _head_gone:
		_dst.set_bone_pose_scale(_dst.find_bone("Head"), Vector3.ONE * 0.001)
	if dead:
		_shamble_weight = move_toward(_shamble_weight, 0.0, get_process_delta_time() / 0.25)
	if _crawl > 0.001:
		_crawl_pose()
	else:
		_shamble()


func _crawl_pose() -> void:
	# Face down with dead legs, dragging along on alternating arms.
	var w := smoothstep(0.0, 1.0, _crawl)
	var hips := _dst.find_bone("pelvis")
	var rest := _global_rest(_dst, hips)
	var parent := _dst.get_bone_parent(hips)
	var into := _dst.get_bone_global_pose(parent).affine_inverse() if parent >= 0 else Transform3D.IDENTITY
	var now := _dst.get_bone_global_pose(hips)
	var sway := 0.0 if dead else sin(_crawl_phase)
	var flat := Transform3D(Basis(Vector3.UP, sway * 0.10) * Basis(Vector3.RIGHT, 1.45) * rest.basis, Vector3(0.0, 0.17, -0.55))
	var pelvis := into * now.interpolate_with(flat, w)
	_dst.set_bone_pose_position(hips, pelvis.origin)
	_dst.set_bone_pose_rotation(hips, pelvis.basis.get_rotation_quaternion())
	var lift := 0.0 if dead else 0.32
	_point("spine_02", Vector3(0.0, lift * 0.55, 1.0), w)
	_point("spine_03", Vector3(0.0, lift, 1.0), w)
	_point("neck_01", Vector3(0.0, lift * 1.5, 1.0), w)
	_point("Head", Vector3(0.0, 0.12 if dead else 1.0, 1.0), w)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var pull := 0.4 if dead else sin(_crawl_phase + (0.0 if side < 0.0 else PI))
		var strike := 1.0 if _attack_left > 0.25 and side < 0.0 else 0.0
		_point("upperarm" + tag, Vector3(side * lerpf(0.75, 0.28, pull * 0.5 + 0.5), 0.08 + strike * 0.7, lerpf(0.15, 1.0, pull * 0.5 + 0.5)), w)
		_point("lowerarm" + tag, Vector3(-side * 0.10, -0.22 + strike * 0.7, 1.0), w)
		_point("thigh" + tag, Vector3(side * 0.16 + sway * 0.05, -0.05, -1.0), w)
		_point("calf" + tag, Vector3(side * 0.05 - sway * 0.05, -0.02, -1.0), w)
		_point("foot" + tag, Vector3(side * 0.35, -0.12, -1.0), w)


# Aim a bone along a direction in skeleton space (+Z is where the zombie faces).
func _point(bone_name: String, want: Vector3, weight: float) -> void:
	var idx := _dst.find_bone(bone_name)
	if idx < 0:
		return
	var pose := _dst.get_bone_global_pose(idx).basis.orthonormalized()
	var turn := Quaternion(pose.y.normalized(), want.normalized())
	var parent := _dst.get_bone_parent(idx)
	var parent_basis := _dst.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var goal := (parent_basis.inverse() * Basis(turn) * pose).get_rotation_quaternion()
	_dst.set_bone_pose_rotation(idx, _dst.get_bone_pose_rotation(idx).slerp(goal, weight))


func _shamble() -> void:
	if _shamble_weight <= 0.0:
		return
	# Applied after the retargeted pose, so the bend does not stack across frames.
	var female := option == 2
	var up := Vector3.UP
	var forward := Vector3.FORWARD
	var right := Vector3.RIGHT
	if _dst:
		up = _dst.global_transform.basis.y.normalized()
		forward = -_dst.global_transform.basis.z.normalized()
		right = _dst.global_transform.basis.x.normalized()
	_bend_world("spine_01", right, 0.36 if not female else 0.30)
	_bend_world("spine_02", right, 0.26 if not female else 0.22)
	_bend_world("spine_03", right, 0.16)
	_bend_world("neck_01", right, 0.18)
	_bend_world("Head", right, 0.04)
	_bend_world("Head", forward, 0.08 if not female else -0.08)
	_bend_world("upperarm_l", up, -1.25 if not female else -1.10)
	_bend_world("upperarm_r", up, 1.25 if not female else 1.35)
	_bend_world("upperarm_l", right, -0.55)
	_bend_world("upperarm_r", right, -0.55)
	_bend_world("lowerarm_l", right, -0.55)
	_bend_world("lowerarm_r", right, -0.45)
	_bend_world("thigh_l", right, 0.06)
	_bend_world("thigh_r", right, 0.04)


func _bend_world(bone_name: String, world_axis: Vector3, angle: float) -> void:
	var idx := _dst.find_bone(bone_name)
	if idx < 0 or world_axis.length() < 0.001:
		return
	var bone_basis := _dst.global_transform.basis * _dst.get_bone_global_pose(idx).basis
	var local_axis := bone_basis.inverse() * world_axis
	if local_axis.length() < 0.001:
		return
	_bend(bone_name, local_axis.normalized(), angle)


func _bend(bone_name: String, axis: Vector3, angle: float) -> void:
	var idx := _dst.find_bone(bone_name)
	if idx < 0:
		return
	var pose := _dst.get_bone_pose_rotation(idx)
	_dst.set_bone_pose_rotation(idx, pose * Quaternion(axis.normalized(), angle * _shamble_weight))


func _ensure_templates() -> void:
	if not _body_templates.has(option):
		_body_templates[option] = _make_body(option)
	if _anim_template != null:
		return
	_anim_template = _load_gltf(UAL_PATH)
	if _anim_template:
		for mesh in _anim_template.find_children("*", "MeshInstance3D", true, false):
			mesh.visible = false


func _make_body(which: int) -> Node:
	var body := _load_gltf(FEMALE_PATH if which == 2 else MALE_PATH)
	if body == null:
		return null
	var previous := option
	option = which
	_dst = _find_skel(body)
	_dress(body)
	_dst = null
	option = previous
	return body


func _dress(body: Node) -> void:
	var female := option == 2
	var hair := Color("2A3024") if not female else Color("3A3428")
	var eyes := Color("C8C070")
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := node as MeshInstance3D
		var label := String(mesh_inst.name).to_lower()
		if label.contains("eye") and not label.contains("brow"):
			mesh_inst.material_override = _matte(eyes)
			continue
		if label.contains("brow") or label.contains("face") or label.contains("hair"):
			mesh_inst.material_override = _matte(hair)
			continue
		_split_outfit(mesh_inst)


func _split_outfit(mesh_inst: MeshInstance3D) -> void:
	var src_mesh := mesh_inst.mesh as ArrayMesh
	if src_mesh == null or mesh_inst.skin == null:
		mesh_inst.material_override = _matte(_skin_color())
		return
	var arrays := src_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices.resize(verts.size())
		for i in verts.size():
			indices[i] = i
	var influences := 4
	if verts.size() > 0 and bones.size() >= verts.size() * 8:
		influences = 8
	var bind_region: PackedStringArray = []
	for bind in mesh_inst.skin.get_bind_count():
		var bone_name := String(mesh_inst.skin.get_bind_name(bind))
		if bone_name.is_empty():
			var bone_idx := mesh_inst.skin.get_bind_bone(bind)
			if _dst and bone_idx >= 0 and bone_idx < _dst.get_bone_count():
				bone_name = _dst.get_bone_name(bone_idx)
		bind_region.append(_region_for(bone_name))
	var vert_region: PackedStringArray = []
	vert_region.resize(verts.size())
	for v in verts.size():
		var best := 0.0
		var chosen := "shirt"
		var bone_name := ""
		for k in influences:
			var slot := v * influences + k
			if slot >= weights.size() or slot >= bones.size():
				break
			var w := weights[slot]
			if w > best:
				best = w
				var bone_i := bones[slot]
				if bone_i >= 0 and bone_i < bind_region.size():
					chosen = bind_region[bone_i]
					if mesh_inst.skin:
						bone_name = String(mesh_inst.skin.get_bind_name(bone_i))
						if bone_name.is_empty() and _dst:
							var skel_i := mesh_inst.skin.get_bind_bone(bone_i)
							if skel_i >= 0 and skel_i < _dst.get_bone_count():
								bone_name = _dst.get_bone_name(skel_i)
		if bone_name.to_lower() == "head":
			if verts[v].y > 1.70 or (verts[v].y > 1.58 and verts[v].z < 0.01):
				chosen = "hair"
		if chosen == "shirt" and _torn_shirt(verts[v]):
			chosen = "skin"
		elif chosen == "shirt" and _dirty_shirt(verts[v]):
			chosen = "dirt"
		elif chosen == "pants" and _dirty_pants(verts[v]):
			chosen = "dirt"
		vert_region[v] = chosen
	var buckets := {
		"shirt": PackedInt32Array(), "pants": PackedInt32Array(), "skin": PackedInt32Array(),
		"boots": PackedInt32Array(), "hair": PackedInt32Array(), "dirt": PackedInt32Array(),
	}
	var t := 0
	while t + 2 < indices.size():
		var a := indices[t]
		var b := indices[t + 1]
		var c := indices[t + 2]
		var region := vert_region[a]
		if vert_region[b] == vert_region[c]:
			region = vert_region[b]
		if not buckets.has(region):
			region = "shirt"
		buckets[region].append(a)
		buckets[region].append(b)
		buckets[region].append(c)
		t += 3
	var dressed := ArrayMesh.new()
	var female := option == 2
	var colors := {
		"shirt": SHIRTS.get(option, Color("3A4430")),
		"pants": Color("24261E") if not female else Color("2C2426"),
		"skin": _skin_color(),
		"boots": Color("2E2822"),
		"hair": Color("2A3024") if not female else Color("3A3428"),
		"dirt": Color("3A3428") if not female else Color("3A302C"),
	}
	for region in ["shirt", "pants", "skin", "boots", "hair", "dirt"]:
		var region_indices: PackedInt32Array = buckets[region]
		if region_indices.is_empty():
			continue
		var surface := []
		surface.resize(Mesh.ARRAY_MAX)
		surface[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
		surface[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
		if arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
			surface[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		surface[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV]
		surface[Mesh.ARRAY_BONES] = arrays[Mesh.ARRAY_BONES]
		surface[Mesh.ARRAY_WEIGHTS] = arrays[Mesh.ARRAY_WEIGHTS]
		surface[Mesh.ARRAY_INDEX] = region_indices
		var before := dressed.get_surface_count()
		dressed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
		if dressed.get_surface_count() > before:
			dressed.surface_set_material(before, _matte(colors[region]))
	if dressed.get_surface_count() == 0:
		mesh_inst.material_override = _matte(_skin_color())
		return
	mesh_inst.mesh = dressed
	mesh_inst.material_override = null


func _skin_color() -> Color:
	return Color("248C34") if option != 2 else Color("3E8A48")


func _torn_shirt(p: Vector3) -> bool:
	var female := option == 2
	if not female and p.x > 0.22 and p.y > 1.18 and p.y < 1.42:
		return true
	if female and p.x < -0.20 and p.y > 1.16 and p.y < 1.40:
		return true
	if p.y > 1.02 and p.y < 1.14 and p.x > -0.04 and p.x < 0.10 and p.z > 0.02:
		return true
	return false


func _dirty_shirt(p: Vector3) -> bool:
	return p.y > 1.20 and p.y < 1.34 and p.x < -0.08 and p.z > 0.0


func _dirty_pants(p: Vector3) -> bool:
	return p.y > 0.42 and p.y < 0.62 and absf(p.x) < 0.16


func _region_for(bone_name: String) -> String:
	var n := bone_name.to_lower()
	if n.begins_with("foot") or n.begins_with("ball"):
		return "boots"
	if n == "pelvis" or n.begins_with("thigh") or n.begins_with("calf"):
		return "pants"
	if n.begins_with("neck") or n == "head" or n.begins_with("lowerarm") or n.begins_with("hand"):
		return "skin"
	if n.contains("thumb") or n.contains("index") or n.contains("middle") or n.contains("ring") or n.contains("pinky"):
		return "skin"
	return "shirt"


func _matte(color: Color) -> StandardMaterial3D:
	var m := Boot.matte(color)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _load_gltf(path: String) -> Node:
	# Exports keep Godot's imported scene, not the original glTF file.
	if not FileAccess.file_exists(path):
		var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
		return packed.instantiate() if packed != null else null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("Could not load %s (%s)" % [path, err])
		return null
	return doc.generate_scene(state)


func _find_skel(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skel(child)
		if found:
			return found
	return null


func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim(child)
		if found:
			return found
	return null


func _global_rest(skel: Skeleton3D, idx: int) -> Transform3D:
	var xf := skel.get_bone_rest(idx)
	var parent := skel.get_bone_parent(idx)
	while parent >= 0:
		xf = skel.get_bone_rest(parent) * xf
		parent = skel.get_bone_parent(parent)
	return xf
