extends Node3D
## Sparks and a ratchet while someone works a field wrench on a hurt vehicle.

const Sounds := preload("res://scripts/vehicles/logistics_sounds.gd")
const SPARK := Color("FFD27A")

var working := false
var ticks := 0

var _sparks: CPUParticles3D
var _voice: AudioStreamPlayer3D
var _wait := 0.0
static var _speck: BoxMesh


func _ready() -> void:
	name = "VehicleWrench"


func follow(on: bool, at: Vector3, delta: float) -> void:
	working = on
	global_position = at
	if not on:
		if _sparks:
			_sparks.emitting = false
		_wait = 0.0
		return
	_ensure()
	_sparks.emitting = true
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.22
		ticks += 1
		_sparks.restart()
		if _voice and not WorldSfx.silent:
			_voice.stream = Sounds.cue("wrench")
			_voice.pitch_scale = 0.94 + 0.1 * absf(sin(ticks * 2.1))
			_voice.play()


func _ensure() -> void:
	if _sparks:
		return
	if _speck == null:
		_speck = BoxMesh.new()
		_speck.size = Vector3(0.016, 0.016, 0.036)
		var hot := StandardMaterial3D.new()
		hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hot.albedo_color = WorldGrade.hot(SPARK, 1.3)
		_speck.material = hot
	_sparks = CPUParticles3D.new()
	_sparks.mesh = _speck
	_sparks.amount = 12
	_sparks.lifetime = 0.32
	_sparks.one_shot = true
	_sparks.explosiveness = 0.85
	_sparks.direction = Vector3.UP
	_sparks.spread = 58.0
	_sparks.initial_velocity_min = 1.2
	_sparks.initial_velocity_max = 2.8
	_sparks.emitting = false
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sparks)
	if not WorldSfx.silent:
		_voice = AudioStreamPlayer3D.new()
		_voice.bus = WorldSfx.effects_bus()
		_voice.unit_size = 6.0
		_voice.max_distance = 28.0
		_voice.volume_db = -6.0
		add_child(_voice)
