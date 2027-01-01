extends Node3D
## Popped tyres: a flattened carcass, sparks off the rim, and the scrape of steel on the road.
## The vehicle keeps the hit points; this only shows and sounds what those points mean.

const Sounds := preload("res://scripts/vehicles/logistics_sounds.gd")
const Dust := preload("res://scripts/vehicles/vehicle_dust.gd")

const TIRE_HP := 16.0
const TAPED_HP := 5.0  # What duct tape over a hole stands.
const SHOT := 1.0  # Of a bullet's damage, spent on the tyre it struck.
const BLAST := 22.0  # A close explosion finishes a tyre.
const CRASH := 12.0  # Metres a second into something solid.
const FLAT := 0.58  # How far a blown tyre squashes.
const GRIP := 0.34  # Share of grip left on the rim.
const PULL := 0.22  # Steering toward a blown side, from -1 to 1.
const SLOW := 0.16  # Top speed lost for each blown tyre.
const SPARK := Color("FFB648")
const FAR := 90.0

var popped: Array[bool] = []
var tough := 0.0  # Run-flat tires, from 0 to 1: how much of the harm of a flat they spare.
var sparked := 0

var _sparks: Array[CPUParticles3D] = []
var _voice: AudioStreamPlayer3D
var _scrape := 0.0
static var _speck: BoxMesh


func setup(count: int) -> void:
	name = "VehicleTires"
	popped.resize(count)
	popped.fill(false)
	for spark in _sparks:
		if is_instance_valid(spark):
			spark.queue_free()
	_sparks.clear()


func mask() -> int:
	var bits := 0
	for i in popped.size():
		if popped[i]:
			bits |= 1 << i
	return bits


func apply_mask(bits: int) -> void:
	for i in popped.size():
		var blown := (bits & (1 << i)) != 0
		if blown != popped[i]:
			popped[i] = blown
			if blown:
				burst(i)


func blown() -> int:
	var n := 0
	for flag in popped:
		n += int(flag)
	return n


func any() -> bool:
	return blown() > 0


func grip_of(i: int) -> float:
	return lerpf(GRIP, 1.0, tough) if i < popped.size() and popped[i] else 1.0


func speed_share() -> float:
	return maxf(0.42, 1.0 - SLOW * (1.0 - tough) * float(blown()))


## Positive pulls to the right, the same sign as steer.
func pull(wheels: Array) -> float:
	var lean := 0.0
	for i in mini(popped.size(), wheels.size()):
		if popped[i]:
			lean += signf((wheels[i] as Vector3).x) * PULL * (1.0 - tough)
	return clampf(lean, -0.55, 0.55)


func flatten(i: int) -> float:
	return lerpf(FLAT, 1.0, tough) if i < popped.size() and popped[i] else 1.0


func burst(i: int) -> void:
	sparked += 1
	_ensure()
	if i >= 0 and i < _sparks.size():
		_sparks[i].restart()
		_sparks[i].emitting = true
	_play("pop")


func follow(wheels: Array[Node3D], pace: float, delta: float) -> void:
	_ensure()
	var scraping := false
	for i in mini(popped.size(), wheels.size()):
		if i < _sparks.size() and is_instance_valid(wheels[i]):
			_sparks[i].global_position = wheels[i].global_position
		if popped[i] and absf(pace) > 2.4 and tough < 0.5:
			scraping = true
			if i < _sparks.size() and not _sparks[i].emitting:
				_sparks[i].emitting = true
		elif i < _sparks.size() and _sparks[i].emitting and _sparks[i].one_shot:
			pass
		elif i < _sparks.size() and (not popped[i] or tough >= 0.5):
			_sparks[i].emitting = false
	if scraping:
		_scrape -= delta
		if _scrape <= 0.0:
			_scrape = 0.28
			_play("rim")
			sparked += 1
	else:
		_scrape = 0.0


func mend() -> void:
	for i in popped.size():
		popped[i] = false
	for spark in _sparks:
		spark.emitting = false


func _ensure() -> void:
	if _sparks.size() == popped.size() and (_voice != null or WorldSfx.silent):
		return
	if Dust._puff == null:
		Dust._make_meshes()
	if _speck == null:
		_speck = BoxMesh.new()
		_speck.size = Vector3(0.018, 0.018, 0.04)
		var hot := StandardMaterial3D.new()
		hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hot.albedo_color = WorldGrade.hot(SPARK, 1.25)
		_speck.material = hot
	while _sparks.size() < popped.size():
		var sparks := CPUParticles3D.new()
		sparks.mesh = _speck
		sparks.amount = 10
		sparks.lifetime = 0.38
		sparks.one_shot = false
		sparks.explosiveness = 0.15
		sparks.direction = Vector3.UP
		sparks.spread = 70.0
		sparks.initial_velocity_min = 1.6
		sparks.initial_velocity_max = 3.8
		sparks.emitting = false
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sparks)
		_sparks.append(sparks)
	if _voice == null and not WorldSfx.silent:
		_voice = AudioStreamPlayer3D.new()
		_voice.bus = WorldSfx.effects_bus()
		_voice.unit_size = 8.0
		_voice.max_distance = FAR
		_voice.volume_db = -3.0
		add_child(_voice)


func _play(cue: String) -> void:
	if WorldSfx.silent or not is_inside_tree():
		return
	_ensure()
	if _voice == null:
		return
	_voice.stream = Sounds.cue(cue)
	_voice.pitch_scale = 0.92 + 0.12 * absf(sin(sparked * 1.7))
	_voice.play()
