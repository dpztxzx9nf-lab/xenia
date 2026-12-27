class_name RoadFlare
extends Node3D
## A road flare: thrown, bounces, comes to rest and burns red for twenty seconds. Zombies come
## to look at it. Only a few burn at once; one more puts the oldest to use again.

const Fire := preload("res://scripts/fire_glow.gd")

const BURN := 20.0
const FADE := 1.6
const MOST := 4
const COOLDOWN := 3.0
const LURE_RADIUS := 60.0
const GLOW_RADIUS := 28.0
const THROW_SPEED := 13.0
const THROW_LIFT := 3.6

const LONG := 0.30
const THICK := 0.023
const GRAVITY := 14.0
const REST_SPEED := 1.1
const LONGEST_FLIGHT := 8.0
const LOOK_AGAIN := 0.5  # Seconds between two looks at whether it still lies on something.
const PUFFS := 14
const PUFF_LIFE := 2.8
const RED := Color("E3261F")
const DEEP_RED := Color("8E1512")
const BLACK := Color("17181C")
const STEEL := Color("B9BEC6")
const GLOW := Color("FF3A1C")  # Red, with the warmth of the burning tip in it.
const LIGHT_ENERGY := 8.4
const LIGHT_RANGE := 18.0
const POOL_WIDE := 7.2

var settled := false
var burn_left := BURN
var thrown_at := Vector3.ZERO
## Optional. Called with a scene position, returns the height of the ground under it. It catches
## a flare where the ground has no collision yet.
var ground: Callable

var _velocity := Vector3.ZERO
var _up := Vector3.UP
var _spin_axis := Vector3.RIGHT
var _flight := 0.0
var _look_wait := 0.0
var _clock := 0.0
var _calm := false
var _stick := MeshInstance3D.new()
var _ember := MeshInstance3D.new()
var _halo := MeshInstance3D.new()
var _pool := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _sparks: CPUParticles3D
var _may := true  # Among the few fires that may light things up just now.
var _share := 1.0
var _rank_wait := 0.0
var _seed := randf() * 20.0
var _smoke := MultiMeshInstance3D.new()
var _voice := AudioStreamPlayer3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _puff_at := PackedVector3Array()
var _puff_age := PackedFloat32Array()
var _puff_wait := 0.0
var _next_puff := 0

static var _lit: Array[RoadFlare] = []  # Oldest first.
# Made once by whoever carries flares, so a throw costs nothing.
static var _mesh: ArrayMesh
static var _soft: GradientTexture2D
static var _hiss: AudioStreamWAV


## Throws one. `skip` is the thrower's own body.
static func launch(host: Node, from: Vector3, velocity: Vector3, up := Vector3.UP, ground_at := Callable(), skip: Array[RID] = []) -> RoadFlare:
	var flare: RoadFlare = _lit.pop_front() if _lit.size() >= MOST else RoadFlare.new()
	if flare.get_parent() != host:
		if flare.get_parent():
			flare.get_parent().remove_child(flare)
		host.add_child(flare)
	_lit.erase(flare)
	_lit.append(flare)
	flare.ground = ground_at
	flare._ray.exclude = skip
	flare._fly(from, velocity, up)
	return flare


static func burning() -> Array[RoadFlare]:
	return _lit.duplicate()


static func warm() -> void:
	if _mesh == null:
		_mesh = _sculpt()
		_soft = _soft_disc()
		_hiss = _make_hiss()


static func let_go() -> void:
	_mesh = null
	_soft = null
	_hiss = null


func _init() -> void:
	name = "RoadFlare"
	_puff_at.resize(PUFFS)
	_puff_age.resize(PUFFS)
	_puff_age.fill(PUFF_LIFE)
	_ray.collision_mask = 1


func _ready() -> void:
	warm()
	_calm = bool(Settings.get_value("reduced_flashes"))
	_stick.mesh = _mesh
	_stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stick)

	var disc := QuadMesh.new()
	disc.size = Vector2.ONE
	_ember.mesh = disc
	_halo.mesh = disc
	# The hot tip is small. Its glow hangs higher, so the ground does not cut it in half.
	for part: Array in [[_ember, Color(1.0, 0.62, 0.45)], [_halo, Color(0.92, 0.16, 0.08)]]:
		var shine := _paint(true)
		shine.albedo_color = WorldGrade.hot(part[1], 2.05) if part[0] == _ember else WorldGrade.hot(part[1], 1.35)
		part[0].material_override = shine
		part[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part[0])
	var blot := PlaneMesh.new()
	blot.size = Vector2.ONE * POOL_WIDE
	_pool.mesh = blot
	var pool_paint := _paint(true)
	pool_paint.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	pool_paint.albedo_color = WorldGrade.hot(Color(0.95, 0.18, 0.08), 1.25)
	_pool.material_override = pool_paint
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool.rotation.x = 0.0
	add_child(_pool)

	_light.light_color = GLOW
	_light.omni_range = LIGHT_RANGE
	_light.omni_attenuation = 0.78
	_light.light_specular = 0.28
	_light.shadow_enabled = false
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 90.0
	_light.distance_fade_length = 25.0
	add_child(_light)
	_sparks = Fire.embers(12, 0.9, 0.03, Color(1.0, 0.42, 0.16))
	_sparks.initial_velocity_max = 2.2
	_sparks.spread = 38.0
	add_child(_sparks)

	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.use_colors = true
	cloud.mesh = disc
	cloud.instance_count = PUFFS
	cloud.custom_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))
	_smoke.multimesh = cloud
	var haze := _paint(false)
	haze.vertex_color_use_as_albedo = true
	_smoke.material_override = haze
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)
	_draw_smoke()

	_voice.stream = _hiss
	_voice.volume_db = -13.0
	_voice.unit_size = 5.0
	_voice.max_distance = 38.0
	_voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	add_child(_voice)


func _enter_tree() -> void:
	Fire.enlist(_light)


func _exit_tree() -> void:
	Fire.dismiss(_light)
	_lit.erase(self)
	WorldStimuli.drop_lure(get_instance_id())
	WorldStimuli.silence(self)


func _fly(from: Vector3, velocity: Vector3, up: Vector3) -> void:
	global_position = from
	thrown_at = from
	_velocity = velocity
	_up = up
	settled = false
	burn_left = BURN
	_flight = 0.0
	_puff_age.fill(PUFF_LIFE)
	var side := velocity.cross(up)
	_spin_axis = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	_stick.basis = Basis(Quaternion(Vector3.UP, (velocity.normalized() + up * 0.4).normalized())) if velocity.length() > 0.1 else Basis.IDENTITY
	if not WorldSfx.silent:
		_voice.play()
	_call_out()


func _physics_process(delta: float) -> void:
	if burn_left <= -FADE:
		queue_free()
		return
	if settled:
		_look_wait -= delta
		if _look_wait <= 0.0:
			_look_wait = LOOK_AGAIN
			# Whatever it lay on, such as a car, may have driven off.
			settled = not _below(0.12).is_empty() or _under_ground(global_position - _up * 0.12)
		_call_out()
		return
	_flight += delta
	_velocity -= _up * GRAVITY * delta
	var way := _velocity * delta
	var before := global_position
	_ray.from = before
	_ray.to = before + way + way.normalized() * THICK
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty() and hit["normal"].length() > 0.5:
		global_position = hit["position"] + hit["normal"] * THICK
		_bounce(hit["normal"])
	elif _under_ground(before + way):
		var spot := before + way
		spot.y = float(ground.call(spot)) + THICK
		global_position = spot
		_bounce(_up)
	else:
		global_position = before + way
	# Smoke hangs where it was let out.
	var moved := global_position - before
	for i in PUFFS:
		_puff_at[i] -= moved
	if not settled:
		_stick.basis = Basis(_spin_axis, -9.0 * minf(1.0, _velocity.length() / 8.0) * delta) * _stick.basis.orthonormalized()
		if _flight > LONGEST_FLIGHT:
			settled = true
	_call_out()


func _below(reach: float) -> Dictionary:
	_ray.from = global_position + _up * 0.05
	_ray.to = global_position - _up * reach
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _under_ground(spot: Vector3) -> bool:
	return ground.is_valid() and spot.y < float(ground.call(spot)) + THICK


func _bounce(normal: Vector3) -> void:
	var into := _velocity.project(normal)
	if into.length() > 1.6:
		WorldSfx.play_3d("impact_steel", global_position, -20.0, 30.0)
	_velocity = (_velocity - into) * 0.62 - into * 0.34
	if _velocity.length() < REST_SPEED and normal.dot(_up) > 0.5:
		_lie_down(normal)


## Flat on the ground, with the burning end propped up a little.
func _lie_down(normal: Vector3) -> void:
	settled = true
	_look_wait = LOOK_AGAIN
	_velocity = Vector3.ZERO
	var along := _stick.basis.y.slide(normal)
	along = along.normalized() if along.length() > 0.05 else normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.BACK).normalized()
	var axis := (along + normal * 0.07).normalized()
	var side := axis.cross(normal).normalized()
	_stick.basis = Basis(side, axis, side.cross(axis))


# Only a flare that burns draws anyone. The lure is the distraction; the glow is the light.
func _call_out() -> void:
	if burn_left > 0.0:
		WorldStimuli.lure(get_instance_id(), global_position, LURE_RADIUS, burn_left)
		WorldStimuli.sound(WorldStimuli.Kind.GLOW, global_position, GLOW_RADIUS, self)
	else:
		WorldStimuli.drop_lure(get_instance_id())
		WorldStimuli.silence(self)


func _process(delta: float) -> void:
	_clock += delta
	var was := burn_left
	burn_left -= delta
	if was > 0.0 and burn_left <= 0.0:
		_lit.erase(self)
		WorldStimuli.drop_lure(get_instance_id())
		WorldStimuli.silence(self)
	var strength := clampf(1.0 + burn_left / FADE, 0.0, 1.0) * clampf((BURN - burn_left) * 5.0, 0.0, 1.0)
	var flicker := Fire.waver(_clock * 1.6, _seed, _calm)
	_rank_wait -= delta
	if _rank_wait <= 0.0:
		_rank_wait = Fire.RANK_EVERY
		_may = Fire.may_shine(_light)
	_share = move_toward(_share, float(_may), delta / Fire.FADE_TIME)
	var tip := _stick.basis.y * (LONG * 0.5 + 0.012)
	_light.position = tip + _up * 0.45
	_light.light_energy = LIGHT_ENERGY * strength * flicker * _share
	_light.omni_range = LIGHT_RANGE * (0.7 + 0.3 * flicker)
	_light.visible = strength * _share > 0.01
	_sparks.position = tip
	_sparks.emitting = burn_left > 0.0
	_ember.position = tip
	_ember.scale = Vector3.ONE * maxf(0.001, 0.30 * strength * flicker)
	_halo.position = tip + _up * 0.34
	_halo.scale = Vector3.ONE * maxf(0.001, 1.85 * strength * flicker)
	_pool.position = _up * 0.04
	_pool.scale = Vector3.ONE * maxf(0.001, strength * flicker)
	_pool.visible = settled and strength > 0.02
	_voice.volume_db = -13.0 + linear_to_db(maxf(strength, 0.001))
	_tick_smoke(delta, tip)
	_call_out()


func _tick_smoke(delta: float, tip: Vector3) -> void:
	_puff_wait -= delta
	if _puff_wait <= 0.0 and burn_left > 0.0:
		_puff_wait = PUFF_LIFE / PUFFS
		_puff_at[_next_puff] = tip + _up * 0.08
		_puff_age[_next_puff] = 0.0
		_next_puff = (_next_puff + 1) % PUFFS
	for i in PUFFS:
		if _puff_age[i] < PUFF_LIFE:
			_puff_age[i] += delta
			var sway := Vector3(sin(_clock * 0.9 + i * 1.7), 0.0, cos(_clock * 0.7 + i * 2.3)) * 0.16
			_puff_at[i] += (_up * lerpf(1.15, 0.6, _puff_age[i] / PUFF_LIFE) + sway + Vector3(0.18, 0.0, 0.08)) * delta
	_draw_smoke()


func _draw_smoke() -> void:
	var cloud := _smoke.multimesh
	for i in PUFFS:
		var part := _puff_age[i] / PUFF_LIFE
		if part >= 1.0:
			cloud.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))
			continue
		cloud.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(0.30, 1.7, sqrt(part))), _puff_at[i]))
		# Lit red from below, and gray once it has risen out of the glow.
		var tint := Color(1.0, 0.30, 0.22).lerp(Color(0.56, 0.52, 0.55), smoothstep(0.05, 0.75, part))
		tint.a = 0.92 * smoothstep(0.0, 0.10, part) * (1.0 - part)
		cloud.set_instance_color(i, tint)


static func _paint(bright: bool) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if bright else BaseMaterial3D.BLEND_MODE_MIX
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.billboard_keep_scale = true
	paint.albedo_texture = _soft
	paint.disable_receive_shadows = true
	return paint


static func _soft_disc() -> GradientTexture2D:
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.12, 0.45, 1.0])
	fall.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fall
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.width = 64
	disc.height = 64
	return disc


## The body, turned on a lathe: black cap, ribbed red tube, steel striker collar and ember.
static func _sculpt() -> ArrayMesh:
	var h := LONG * 0.5
	# Each band is [from height, to height, radius at the bottom, radius at the top, color].
	var bands: Array[Array] = [
		[-h, -h, 0.0, THICK * 1.06, BLACK],
		[-h, -h + 0.006, THICK * 1.06, THICK * 1.20, BLACK],
		[-h + 0.006, -h + 0.036, THICK * 1.20, THICK * 1.20, BLACK],
		[-h + 0.036, -h + 0.040, THICK * 1.20, THICK, BLACK],
	]
	var y := -h + 0.040
	var top := h - 0.050
	var ribs := 9
	var step := (top - y) / ribs
	for i in ribs:
		# A raised rib and the groove after it.
		bands.append([y, y + step * 0.14, THICK * 0.90, THICK, RED])
		bands.append([y + step * 0.14, y + step * 0.66, THICK, THICK, RED])
		bands.append([y + step * 0.66, y + step * 0.80, THICK, THICK * 0.90, RED])
		bands.append([y + step * 0.80, y + step, THICK * 0.90, THICK * 0.90, DEEP_RED])
		y += step
	bands.append_array([
		[top, top, THICK * 0.90, THICK * 1.10, STEEL],
		[top, top + 0.018, THICK * 1.10, THICK * 1.10, STEEL],
		[top + 0.018, top + 0.026, THICK * 1.10, THICK * 0.72, STEEL],
		[top + 0.026, h - 0.008, THICK * 0.72, THICK * 0.66, STEEL],
		[h - 0.008, h + 0.006, THICK * 0.60, THICK * 0.40, Color("FFB38A")],
		[h + 0.006, h + 0.010, THICK * 0.40, 0.0, Color("FFF1DC")],
	])
	var body := SurfaceTool.new()
	var core := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	core.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in bands.size():
		_turn(core if i >= bands.size() - 2 else body, bands[i], 18)
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.55
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.vertex_color_use_as_albedo = true
	hot.vertex_color_is_srgb = true
	hot.albedo_color = WorldGrade.hot(Color.WHITE)
	body.set_material(skin)
	core.set_material(hot)
	return core.commit(body.commit())


static func _turn(into: SurfaceTool, band: Array, sides: int) -> void:
	var low: float = band[0]
	var high: float = band[1]
	var r0: float = band[2]
	var r1: float = band[3]
	into.set_color(band[4])
	for i in sides:
		var a := Vector2.from_angle(TAU * i / sides)
		var b := Vector2.from_angle(TAU * (i + 1) / sides)
		var slope := Vector2(high - low, r0 - r1).normalized()  # Outward and up.
		if is_equal_approx(high, low):
			slope = Vector2(0.0, -1.0 if low < 0.0 else 1.0)
		var na := Vector3(a.x * slope.x, slope.y, a.y * slope.x)
		var nb := Vector3(b.x * slope.x, slope.y, b.y * slope.x)
		var corners: Array[Array] = [
			[na, Vector3(a.x * r0, low, a.y * r0)], [na, Vector3(a.x * r1, high, a.y * r1)], [nb, Vector3(b.x * r1, high, b.y * r1)],
			[na, Vector3(a.x * r0, low, a.y * r0)], [nb, Vector3(b.x * r1, high, b.y * r1)], [nb, Vector3(b.x * r0, low, b.y * r0)],
		]
		# The flat ring round the steel collar and the foot face opposite ways.
		var first: Vector3 = corners[1][1] - corners[0][1]
		var second: Vector3 = corners[2][1] - corners[0][1]
		var way := first.cross(second)
		if way.length() < 1e-12:
			way = (corners[4][1] - corners[3][1]).cross(corners[5][1] - corners[3][1])
		if way.dot(na + nb) > 0.0:
			corners.reverse()
		for corner in corners:
			into.set_normal(corner[0])
			into.add_vertex(corner[1])


## A second of soft, uneven hiss that loops without a seam.
static func _make_hiss() -> AudioStreamWAV:
	var mix := 22050
	var count := mix
	var lap := 1800
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	var raw := PackedFloat32Array()
	raw.resize(count + lap)
	var low := 0.0
	var soft := 0.0
	for i in raw.size():
		var noise := dice.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.18
		soft += (noise - low - soft) * 0.62
		raw[i] = soft * (0.40 + 0.10 * sin(i * TAU * 7.0 / count)) + (dice.randf_range(-0.5, 0.5) if dice.randf() < 0.0012 else 0.0)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var value := raw[i]
		if i < lap:
			value = lerpf(raw[count + i], raw[i], float(i) / lap)
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	return wav
