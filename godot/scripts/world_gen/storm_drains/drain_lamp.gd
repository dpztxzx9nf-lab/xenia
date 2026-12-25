extends StaticBody3D
## A caged bulkhead lamp on a tunnel wall. It burns warm and a little unsteadily until a shot,
## a blow or a blast breaks its glass, and then it stays dark.

signal broke(lamp: StaticBody3D)

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const WARM := Color("FFB45A")
## Over WorldGrade.GLOW_FROM even at the bottom of a flicker, so it always blooms.
const GLOW := 2.1
const GLOW_LEAST := 1.4
const ENERGY := 1.9
const REACH := 10.5
const LIT_FROM := 46.0
const LIT_FULL := 32.0
const HEARD := 24.0

var broken := false
## Some are worse than others, from 0 to 1.
var fault := 0.0

var _coat: StandardMaterial3D
var _glass: MeshInstance3D
var _light: OmniLight3D
var _shards: CPUParticles3D
var _age := 0.0

static var _iron: StandardMaterial3D
static var _dead: StandardMaterial3D
static var _shard: BoxMesh


## +z looks away from the wall.
func setup(at: Transform3D, how_bad: float) -> void:
	name = "BulkheadLamp"
	transform = at
	fault = how_bad
	_age = at.origin.length() * 3.7
	collision_layer = 1
	collision_mask = 0
	set_meta(&"surface", "metal")
	add_to_group(&"breakable")
	var block := BoxShape3D.new()
	block.size = Vector3(0.42, 0.28, 0.2)
	var shape := CollisionShape3D.new()
	shape.shape = block
	shape.position.z = 0.1
	add_child(shape)
	if _iron == null:
		_iron = _paint(Color("3A424A"))
		_dead = _paint(Color("2A2622"))
	_box(Vector3(0, 0, 0.03), Vector3(0.42, 0.28, 0.06), _iron)
	_coat = StandardMaterial3D.new()
	_coat.albedo_color = WARM
	_coat.emission_enabled = true
	_coat.emission = WARM
	_coat.emission_energy_multiplier = GLOW
	_glass = _box(Vector3(0, 0, 0.1), Vector3(0.32, 0.18, 0.1), _coat)
	for x: float in [-0.1, 0.0, 0.1]:
		_box(Vector3(x, 0, 0.165), Vector3(0.02, 0.24, 0.02), _iron)
	_box(Vector3(0, 0, 0.17), Vector3(0.38, 0.02, 0.02), _iron)
	_light = OmniLight3D.new()
	_light.light_color = WARM
	_light.omni_range = REACH
	_light.omni_attenuation = 1.1
	_light.shadow_enabled = false
	_light.position = Vector3(0, 0, 0.55)
	_light.light_energy = ENERGY
	add_child(_light)


static func _paint(tint: Color) -> StandardMaterial3D:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint
	coat.roughness = 0.6
	return coat


func _box(at: Vector3, size: Vector3, coat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.visibility_range_end = 95.0
	add_child(piece)
	return piece


## What the glass gives off now. 0 once it is broken.
func glow() -> float:
	return _coat.emission_energy_multiplier if _coat.emission_enabled else 0.0


func light_energy() -> float:
	return _light.light_energy if _light.visible else 0.0


## Every frame while anyone is down here. `gap` is how far off they are.
func present(delta: float, gap: float) -> void:
	if broken:
		return
	_age += delta
	var strength := 1.0
	if not HUD_PREFS.reduced_flashes():
		strength -= 0.07 * (0.5 + 0.5 * sin(_age * 7.3) * sin(_age * 3.1))
		# A bad contact drops out now and then.
		if fault > 0.0 and sin(_age * 1.3) + sin(_age * 0.47) > 1.75 - fault * 0.7 and fmod(_age * 9.0, 1.0) < 0.5:
			strength *= 0.35
	_coat.emission_energy_multiplier = maxf(GLOW * strength, GLOW_LEAST)
	var near := 1.0 - smoothstep(LIT_FULL, LIT_FROM, gap)
	_light.light_energy = ENERGY * strength * near
	_light.visible = near > 0.0


func aim_center() -> Vector3:
	return global_transform * Vector3(0, 0, 0.1)


## A shot, a blow or a blast. See player.gd's _strike_breakable().
func strike(_at: Vector3, _way: Vector3, amount: float, _blow: StringName) -> void:
	if broken or amount <= 0.0:
		return
	broken = true
	remove_from_group(&"breakable")
	_coat.emission_enabled = false
	_light.visible = false
	_light.light_energy = 0.0
	_glass.material_override = _dead
	_glass.scale = Vector3(0.7, 0.45, 0.5)
	_glass.position = Vector3(0.03, -0.05, 0.08)
	WorldStimuli.crash(aim_center(), HEARD, self)
	_scatter()
	broke.emit(self)


func _scatter() -> void:
	if _shard == null:
		_shard = BoxMesh.new()
		_shard.size = Vector3(0.035, 0.05, 0.008)
		_shard.material = _paint(Color("E9D6A8"))
	_shards = CPUParticles3D.new()
	_shards.mesh = _shard
	_shards.one_shot = true
	_shards.explosiveness = 1.0
	_shards.amount = 14
	_shards.lifetime = 0.8
	_shards.direction = Vector3(0, 0.2, 1)
	_shards.spread = 50.0
	_shards.initial_velocity_min = 1.2
	_shards.initial_velocity_max = 3.2
	_shards.angular_velocity_max = 500.0
	_shards.position.z = 0.15
	add_child(_shards)
	_shards.emitting = true
	_shards.finished.connect(_shards.queue_free)


## Let go of the shared paints.
static func clear() -> void:
	_iron = null
	_dead = null
	_shard = null
