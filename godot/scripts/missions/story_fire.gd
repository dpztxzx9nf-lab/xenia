extends Node3D
## The fire on the summit: taller than a man while it burns, with smoke that stands over the mountain,
## and a heap of embers afterwards. It is made when it is first lit.

const Flames := preload("res://scripts/throwables/throwables_meshes.gd")
const Glow := preload("res://scripts/fire_glow.gd")
const Box := preload("res://scripts/audio/sound_box.gd")
const Smoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")

const CATCHES := 3.0  # Seconds until it is as high as it gets.
const DIES := 6.0
const LOW := 0.16  # What is left of it in the end.
const REACH := 26.0

var _size := 0.0
var _goal := 0.0
var _clock := 0.0
var _rank := 0.0
var _may := true
var _tongues: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _sparks: CPUParticles3D
var _smoke: Smoke
var _voice: AudioStreamPlayer3D


func _ready() -> void:
	set_process(false)


func burn(on: bool) -> void:
	if not on and _goal <= LOW:
		return
	_goal = 1.0 if on else LOW
	_wake()


## It is over already for whoever comes back here.
func sink() -> void:
	if _goal == 0.0:
		_goal = LOW
		_size = LOW
		_wake()


func _wake() -> void:
	if _light == null:
		_build()
	set_process(true)


func _build() -> void:
	for row: Array in [[Vector3(0, 0.35, 0), Vector2(1.9, 3.4)], [Vector3(0.5, 0.25, 0.25), Vector2(1.2, 2.2)], [Vector3(-0.5, 0.25, 0.1), Vector2(1.25, 2.4)], [Vector3(0.1, 0.2, -0.5), Vector2(1.2, 2.0)], [Vector3(-0.1, 0.2, 0.55), Vector2(1.1, 1.7)]]:
		var tongue := MeshInstance3D.new()
		var sheet := QuadMesh.new()
		sheet.size = row[1]
		sheet.center_offset = Vector3(0, row[1].y * 0.5, 0)
		tongue.mesh = sheet
		tongue.material_override = Flames.flame()
		tongue.position = row[0]
		tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tongue)
		_tongues.append(tongue)
	_light = OmniLight3D.new()
	_light.light_color = Glow.WARM
	_light.omni_range = REACH
	_light.omni_attenuation = 1.1
	_light.shadow_enabled = false
	_light.position = Vector3(0, 2.2, 0)
	add_child(_light)
	Glow.enlist(_light)
	_sparks = Glow.embers(34, 2.6, 0.6)
	_sparks.position = Vector3(0, 1.2, 0)
	add_child(_sparks)
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = WorldSfx.effects_bus()
	_voice.stream = Box.loop("fire_loop")
	_voice.max_distance = 60.0
	_voice.unit_size = 10.0
	add_child(_voice)
	if not WorldSfx.silent:
		_voice.play()


func _exit_tree() -> void:
	if _light:
		Glow.dismiss(_light)


func _process(delta: float) -> void:
	_clock += delta
	_size = move_toward(_size, _goal, delta / (CATCHES if _goal > _size else DIES))
	_rank -= delta
	if _rank <= 0.0:
		_rank = Glow.RANK_EVERY
		_may = Glow.may_shine(_light)
	var calm := bool(Settings.get_value("reduced_flashes"))
	for i in _tongues.size():
		var waver := Glow.waver(_clock * (1.0 + 0.13 * i), 3.0 * i, calm)
		_tongues[i].scale = Vector3(0.8 + 0.25 * waver, 0.55 + 0.6 * waver, 1.0) * maxf(_size, 0.01)
		_tongues[i].visible = i == 0 or _size > LOW + 0.05
	_light.visible = _may
	_light.light_energy = lerpf(2.2, 6.0, WorldStimuli.gloom_at(global_position)) * _size * Glow.waver(_clock, 1.0, calm)
	if _goal == 1.0 and _smoke == null:
		_smoke = Smoke.new()
		_smoke.setup(Color("4A4441"), 90.0, 3.2, Vector3.ZERO, false)
		_smoke.position.y = 2.2
		add_child(_smoke)
	elif _goal < 1.0 and _smoke and _size <= LOW + 0.3:
		_smoke.queue_free()
		_smoke = null
	if _smoke:
		_smoke.tick(delta)
	_sparks.emitting = _size > 0.1
	_voice.volume_db = lerpf(-22.0, -2.0, _size)
