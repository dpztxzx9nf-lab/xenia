extends Node3D
## Two stakes with a wire stretched between them, and a flare on one of them. The first zombie
## to walk through the wire snaps it, and the flare goes up and burns over the gap.

signal tripped(trap: Node3D, zombie: Node3D)

const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const WIRE_HEIGHT := 0.32
const WIRE_THICK := 0.006
const ARM_TIME := 0.6
const TOUCH := 0.32  # Half as wide as a zombie's legs.
const BURN := 14.0
const FADE := 1.6
const RISE := 3.4
const RISE_TIME := 0.55
const LIGHT_RANGE := 22.0
const LIGHT_ENERGY := 8.0
const LURE_RADIUS := 60.0
const POP_RADIUS := 65.0
const LIMP_TIME := 0.35

## A friend's. Their own game says when it is tripped, and tells the zombies.
var only_shown := false
var armed_in := ARM_TIME
var snapped_at := -1.0
var burn_left := BURN
var stakes: Array[StaticBody3D] = []
var wire := MeshInstance3D.new()
var light := OmniLight3D.new()
var ember := MeshInstance3D.new()

## Where the wire is tied, in its own space.
var _a := Vector3.ZERO
var _b := Vector3.ZERO
var _top := RISE
var _halves: Array[Node3D] = []
var _was: Dictionary[int, float] = {}  # By zombie: which side of the wire it was on.
var _halo := MeshInstance3D.new()
var _voice: AudioStreamPlayer3D
var _calm := false
var _puff_wait := 0.0


func _init() -> void:
	name = "TripwireFlare"


## Both feet are places on the ground, in the scene.
func stretch(from: Vector3, to: Vector3) -> void:
	global_position = (from + to) * 0.5
	_calm = HUD_PREFS.reduced_flashes()
	for foot: Vector3 in [from, to]:
		var stake := StaticBody3D.new()
		stake.name = "Stake%d" % (stakes.size() + 1)
		stake.set_meta(&"surface", "wood")
		var shape := CollisionShape3D.new()
		var post := CylinderShape3D.new()
		post.radius = 0.03
		post.height = Meshes.STAKE
		shape.shape = post
		shape.position.y = Meshes.STAKE * 0.5
		stake.add_child(shape)
		stake.add_child(Meshes.shown("stake"))
		add_child(stake)
		stake.global_position = foot
		stakes.append(stake)
	_a = to_local(from) + Vector3.UP * WIRE_HEIGHT
	_b = to_local(to) + Vector3.UP * WIRE_HEIGHT
	_string(wire, _a, _b)
	add_child(wire)
	var bead := SphereMesh.new()
	bead.radius = 0.07
	bead.height = 0.14
	bead.radial_segments = 12
	bead.rings = 6
	ember.mesh = bead
	ember.material_override = Meshes.hot(Color("FF6A4A"), Meshes.FLARE_GLOW)
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ember.visible = false
	add_child(ember)
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * 1.7
	_halo.mesh = disc
	_halo.material_override = Meshes.halo(Color("FF2E1C"), Meshes.FLAME_GLOW)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ember.add_child(_halo)
	light.light_color = Color("FF3B26")
	light.omni_range = LIGHT_RANGE
	light.omni_attenuation = 0.9
	light.light_energy = 0.0
	light.shadow_enabled = false
	light.visible = false
	ember.add_child(light)


static func _string(into: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var span := to - from
	var thread := CylinderMesh.new()
	thread.top_radius = WIRE_THICK
	thread.bottom_radius = WIRE_THICK
	thread.height = span.length()
	thread.radial_segments = 5
	thread.rings = 0
	into.mesh = thread
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("C9CED3")
	steel.metallic = 0.7
	steel.roughness = 0.3
	into.material_override = steel
	into.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.transform = Transform3D(Basis(Quaternion(Vector3.UP, span.normalized())), (from + to) * 0.5)


func is_armed() -> bool:
	return snapped_at < 0.0 and armed_in <= 0.0


func is_lit() -> bool:
	return snapped_at >= 0.0 and burn_left > 0.0


func span() -> float:
	return _a.distance_to(_b)


## Whether someone whose feet are here touches the wire, or has stepped over it since the last look.
func _crosses(id: int, feet: Vector3) -> bool:
	var at := to_local(feet)
	var along := Vector2(_b.x - _a.x, _b.z - _a.z)
	var out := Vector2(at.x - _a.x, at.z - _a.z)
	var long := along.length()
	var part := out.dot(along) / (long * long)
	var high := at.y - lerpf(_a.y, _b.y, clampf(part, 0.0, 1.0))
	if part < 0.0 or part > 1.0 or high > 0.4 or high < -1.4:
		_was.erase(id)
		return false
	var side := along.normalized().cross(out)
	var before: float = _was.get(id, side)
	_was[id] = side
	return absf(side) <= TOUCH or side * before < 0.0


func _physics_process(delta: float) -> void:
	if snapped_at >= 0.0:
		snapped_at += delta
		burn_left -= delta
		if burn_left <= -FADE:
			queue_free()
		return
	if armed_in > 0.0:
		armed_in -= delta
		return
	if only_shown:
		return
	for zombie in get_tree().get_nodes_in_group("zombies"):
		if zombie is not Node3D or zombie.get("dead") == true or zombie.get("asleep") == true:
			continue
		var feet: Vector3 = (zombie as Node3D).global_position
		if feet.distance_squared_to(global_position) < 40.0 and _crosses(zombie.get_instance_id(), feet):
			trip(zombie)
			return


func trip(by: Node3D = null) -> void:
	if snapped_at >= 0.0:
		return
	snapped_at = 0.0
	wire.visible = false
	var middle := (_a + _b) * 0.5
	for tie: Vector3 in [_a, _b]:
		# Each half hangs from its own stake.
		var half := Node3D.new()
		half.position = tie
		var thread := MeshInstance3D.new()
		_string(thread, Vector3.ZERO, middle - tie)
		half.add_child(thread)
		add_child(half)
		_halves.append(half)
		# Its loose end comes to lie on the ground.
		var way := middle - tie
		var flat := Vector3(way.x, 0.0, way.z).normalized()
		var fallen := (flat * sqrt(maxf(way.length_squared() - WIRE_HEIGHT * WIRE_HEIGHT, 0.0)) + Vector3.DOWN * WIRE_HEIGHT).normalized()
		half.create_tween().tween_property(half, "quaternion", Quaternion(way.normalized(), fallen), LIMP_TIME).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var up := PhysicsRayQueryParameters3D.create(to_global(_a), to_global(_a) + Vector3.UP * (RISE + 0.4), 1)
	var roof := get_world_3d().direct_space_state.intersect_ray(up)
	_top = RISE if roof.is_empty() else maxf(0.3, float(roof["position"].y) - to_global(_a).y - 0.35)
	ember.position = _a
	ember.visible = true
	light.visible = true
	_voice = Sounds.burning("hiss", -6.0, 60.0)
	if _voice:
		ember.add_child(_voice)
	_shine()
	if not only_shown:
		WorldStimuli.crash(global_position, POP_RADIUS, self)
		WorldStimuli.lure(get_instance_id(), global_position + Vector3.UP, LURE_RADIUS, burn_left)
	tripped.emit(self, by)


func _exit_tree() -> void:
	WorldStimuli.drop_lure(get_instance_id())


func _process(delta: float) -> void:
	if snapped_at < 0.0:
		return
	_shine()
	_puff_wait -= delta
	if _puff_wait <= 0.0 and burn_left > 0.0:
		_puff_wait = 0.07
		var pool := Pool.of(get_parent())
		if pool:
			pool.smoke(ember.global_position, Vector3(randf_range(-0.3, 0.3), 0.7, randf_range(-0.3, 0.3)), Color("C98A80"), 0.22, 1.2, 0.3)
			pool.piece(Pool.Kind.SPARK, ember.global_position, Vector3(randf_range(-1.6, 1.6), randf_range(-1.0, 1.4), randf_range(-1.6, 1.6)), Color("FFC09A"), 0.014, 0.5, 8.0, 1.0)


## Up on its charge, then it hangs over the gap, swaying a little.
func _shine() -> void:
	var up := clampf(snapped_at / RISE_TIME, 0.0, 1.0)
	var middle := (_a + _b) * 0.5
	var sway := Vector3(sin(snapped_at * 1.3), 0.0, cos(snapped_at * 0.9)) * 0.12 * up
	ember.position = _a.lerp(middle, smoothstep(0.0, 1.0, up)) + Vector3.UP * _top * (1.0 - pow(1.0 - up, 2.0)) + sway
	var power := clampf(1.0 + burn_left / FADE, 0.0, 1.0)
	var flicker := 1.0 + (0.04 if _calm else 0.14) * (0.6 * sin(snapped_at * 27.0) + 0.4 * sin(snapped_at * 43.0))
	light.light_energy = LIGHT_ENERGY * power * flicker
	ember.scale = Vector3.ONE * maxf(power * flicker, 0.01)
	if _voice:
		_voice.volume_db = -6.0 + linear_to_db(maxf(power, 0.01))
