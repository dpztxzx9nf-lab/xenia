extends Node3D
## A placed campfire: stone ring, crossed logs, warm flicker, sparks, and a crackle nearby.
## Standing close after a short rest slowly puts health back.

const STONE := Color("6A6560")
const STONE_DARK := Color("4A4642")
const LOG := Color("6B4226")
const LOG_DARK := Color("3E2616")
const EMBER := Color("FF7A2A")
const FLAME := Color("FFC15A")
const HEAL_RANGE := 5.5

var owner_id := 0
var fort_id := 0
var ghost := false
var lit := true

var _light: OmniLight3D
var _flame: MeshInstance3D
var _sparks: CPUParticles3D
var _voice: AudioStreamPlayer3D
var _phase := 0.0
var _cover: StaticBody3D


func setup(id: int, who: int, as_ghost := false) -> void:
	fort_id = id
	owner_id = who
	ghost = as_ghost
	name = "Campfire%d" % id if not ghost else "GhostCampfire"
	add_to_group("fortifications")
	if not ghost:
		add_to_group("campfires")
	_build()


func footprint() -> Vector3:
	return Vector3(1.15, 0.55, 1.15)


func covers(at: Vector3) -> bool:
	return lit and not ghost and global_position.distance_to(at) <= HEAL_RANGE


func paint_ghost(ok: bool) -> void:
	if not ghost:
		return
	var tint := Color(0.28, 0.86, 0.38, 0.42) if ok else Color(0.9, 0.22, 0.18, 0.42)
	_paint_tree(self, tint)


func hush() -> void:
	if _voice:
		_voice.stop()


func _process(delta: float) -> void:
	if ghost or not lit:
		return
	_phase += delta
	var flicker := 0.82 + 0.18 * sin(_phase * 11.0) + 0.08 * sin(_phase * 23.0)
	if _light:
		_light.light_energy = 1.55 * flicker
		_light.omni_range = 8.4 + flicker * 0.6
	if _flame:
		_flame.scale = Vector3(0.9 + flicker * 0.12, 0.85 + flicker * 0.28, 0.9 + flicker * 0.12)
		_flame.rotation.y += delta * 1.4
	if _voice and not _voice.playing:
		_voice.play()


func _build() -> void:
	for i in 8:
		var turn := TAU * float(i) / 8.0
		_box(Vector3(cos(turn) * 0.42, 0.08, sin(turn) * 0.42), Vector3(0.22, 0.16, 0.18), STONE if i % 2 == 0 else STONE_DARK)
	_log(Vector3(-0.18, 0.14, 0.0), Vector3(0.22, 0.14, 0.16), LOG)
	_log(Vector3(0.16, 0.16, -0.04), Vector3(-0.2, 0.18, 0.18), LOG_DARK)
	_log(Vector3(0.0, 0.2, -0.18), Vector3(0.04, 0.2, 0.2), LOG)
	_flame = MeshInstance3D.new()
	var cone := SphereMesh.new()
	cone.radius = 0.16
	cone.height = 0.42
	_flame.mesh = cone
	_flame.position = Vector3(0, 0.38, 0)
	var glow := Boot.matte(FLAME)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.emission_enabled = true
	glow.emission = EMBER
	glow.emission_energy_multiplier = 2.4
	if ghost:
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_color = Color(0.28, 0.86, 0.38, 0.42)
	_flame.material_override = glow
	add_child(_flame)
	var core := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.08
	ball.height = 0.16
	core.mesh = ball
	core.position = Vector3(0, 0.22, 0)
	core.material_override = glow
	add_child(core)
	if ghost:
		return
	_cover = StaticBody3D.new()
	_cover.collision_layer = 1
	_cover.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.95, 0.28, 0.95)
	shape.shape = box
	shape.position.y = 0.14
	_cover.add_child(shape)
	add_child(_cover)
	_light = OmniLight3D.new()
	_light.light_color = Color("FFB15A")
	_light.light_energy = 1.6
	_light.omni_range = 8.8
	_light.omni_attenuation = 1.4
	_light.shadow_enabled = false
	_light.position = Vector3(0, 0.55, 0)
	add_child(_light)
	_sparks = CPUParticles3D.new()
	_sparks.amount = 14
	_sparks.lifetime = 0.9
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 0.12
	_sparks.direction = Vector3.UP
	_sparks.spread = 18.0
	_sparks.gravity = Vector3(0, 0.6, 0)
	_sparks.initial_velocity_min = 0.35
	_sparks.initial_velocity_max = 0.9
	_sparks.scale_amount_min = 0.4
	_sparks.scale_amount_max = 0.9
	var puff := QuadMesh.new()
	puff.size = Vector2(0.05, 0.05)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.vertex_color_use_as_albedo = true
	paint.albedo_color = Color(1.0, 0.62, 0.22, 0.85)
	puff.material = paint
	_sparks.mesh = puff
	_sparks.position = Vector3(0, 0.28, 0)
	add_child(_sparks)
	_voice = AudioStreamPlayer3D.new()
	_voice.stream = _crackle()
	_voice.max_distance = 18.0
	_voice.unit_size = 6.0
	_voice.volume_db = -10.0
	_voice.autoplay = true
	add_child(_voice)


func _log(from: Vector3, to: Vector3, tint: Color) -> void:
	var piece := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	var span := to - from
	mesh.top_radius = 0.055
	mesh.bottom_radius = 0.06
	mesh.height = maxf(span.length(), 0.2)
	mesh.radial_segments = 8
	piece.mesh = mesh
	piece.position = (from + to) * 0.5
	piece.material_override = _paint(tint)
	add_child(piece)
	if span.length() > 0.001:
		var axis := span.normalized()
		var side := axis.cross(Vector3.UP)
		if side.length() < 0.05:
			side = axis.cross(Vector3.RIGHT)
		side = side.normalized()
		piece.basis = Basis(side, axis, side.cross(axis).normalized())


func _box(at: Vector3, size: Vector3, tint: Color) -> void:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = _paint(tint)
	add_child(piece)


func _paint(tint: Color) -> StandardMaterial3D:
	var mat := Boot.matte(tint)
	if ghost:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.28, 0.86, 0.38, 0.42)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _paint_tree(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mat := (node as MeshInstance3D).material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = tint
	for child in node.get_children():
		_paint_tree(child, tint)


func _crackle() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	var frames := 22050
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17 + fort_id
	var hold := 0.0
	for i in frames:
		hold = hold * 0.86 + rng.randf_range(-1.0, 1.0) * 0.14
		var pop := 0.0
		if rng.randf() < 0.012:
			pop = rng.randf_range(-0.7, 0.9)
		var sample := clampf(hold * 0.22 + pop, -1.0, 1.0)
		var packed := int(sample * 28000.0)
		data[i * 2] = packed & 255
		data[i * 2 + 1] = (packed >> 8) & 255
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream
