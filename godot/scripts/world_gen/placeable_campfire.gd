extends Node3D
## A placed campfire: stone ring, crossed logs, warm flicker, sparks, and a crackle nearby.
## Standing close after a short rest slowly puts health back.

const Box := preload("res://scripts/audio/sound_box.gd")
const Camp := preload("res://scripts/world_gen/props/camp_shapes.gd")
const Flames := preload("res://scripts/throwables/throwables_meshes.gd")
const Fire := preload("res://scripts/fire_glow.gd")

const HEAL_RANGE := 5.5
const DAY_ENERGY := 1.55
const NIGHT_ENERGY := 3.8
const REACH := 12.0

var owner_id := 0
var fort_id := 0
var ghost := false
var lit := true

var _light: OmniLight3D
var _flame: MeshInstance3D
var _core: MeshInstance3D
var _sparks: CPUParticles3D
var _calm := false
var _may := true  # Among the few fires that may light things up just now.
var _share := 1.0
var _rank_wait := 0.0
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
	_rank_wait -= delta
	if _rank_wait <= 0.0 and _light:
		_rank_wait = Fire.RANK_EVERY
		_may = Fire.may_shine(_light)
		_calm = bool(Settings.get_value("reduced_flashes"))
	_share = move_toward(_share, float(_may), delta / Fire.FADE_TIME)
	var flicker := Fire.waver(_phase, float(fort_id), _calm)
	if _light:
		_light.light_energy = lerpf(DAY_ENERGY, NIGHT_ENERGY, WorldStimuli.gloom_at(global_position)) * flicker * _share
		_light.omni_range = REACH * (0.6 + 0.4 * flicker)
		_light.visible = _share > 0.01
	if _core:
		_core.scale = Vector3.ONE * (0.85 + 0.25 * Fire.waver(_phase * 0.6, float(fort_id) + 9.0, _calm))
	if _flame:
		_flame.scale = Vector3(0.88 + flicker * 0.14, 0.4 + flicker * 0.75, 0.88 + flicker * 0.14)
		_flame.rotation.y += delta * 1.4
	if _voice and not _voice.playing:
		_voice.play()


func _exit_tree() -> void:
	if _light:
		Fire.dismiss(_light)


func _enter_tree() -> void:
	if _light:
		Fire.enlist(_light)


func _build() -> void:
	var pile := Camp.campfire()
	add_child(pile)
	if ghost:
		pile.material_override = _paint()
		return
	# Tongues of fire that turn to whoever looks, a tall one among three small.
	_flame = _tongue(self, Vector3(0, 0.12, 0), Vector2(0.5, 0.95))
	for i in 3:
		var turn := TAU * i / 3.0
		_tongue(_flame, Vector3(cos(turn) * 0.13, -0.02, sin(turn) * 0.13), Vector2(0.34, 0.5 + 0.1 * i))
	# The heart of it is a bed of embers.
	_core = MeshInstance3D.new()
	var bed := SphereMesh.new()
	bed.radius = 0.15
	bed.height = 0.09
	bed.radial_segments = 12
	bed.rings = 4
	_core.mesh = bed
	_core.position = Vector3(0, 0.06, 0)
	var heart := StandardMaterial3D.new()
	heart.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	heart.albedo_color = WorldGrade.hot(Color("FF9A3C"), 1.6)
	_core.material_override = heart
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)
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
	_light.light_color = Fire.WARM
	_light.light_energy = DAY_ENERGY
	_light.omni_range = REACH
	_light.omni_attenuation = 1.1
	_light.shadow_enabled = false
	_light.position = Vector3(0, 0.55, 0)
	add_child(_light)
	if is_inside_tree():
		Fire.enlist(_light)
	_sparks = Fire.embers(18, 1.6, 0.12)
	_sparks.position = Vector3(0, 0.28, 0)
	add_child(_sparks)
	_voice = AudioStreamPlayer3D.new()
	_voice.stream = Box.loop("fire_loop")
	_voice.max_distance = 18.0
	_voice.unit_size = 6.0
	_voice.volume_db = -10.0
	_voice.autoplay = true
	add_child(_voice)


func _tongue(into: Node3D, foot: Vector3, size: Vector2) -> MeshInstance3D:
	var tongue := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = size
	sheet.center_offset = Vector3(0, size.y * 0.5, 0)
	tongue.mesh = sheet
	tongue.material_override = Flames.flame()
	tongue.position = foot
	tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(tongue)
	return tongue


func _paint() -> StandardMaterial3D:
	var mat := Boot.matte(Color.WHITE)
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
