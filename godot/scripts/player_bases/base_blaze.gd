extends Node3D
## One side of the trench round a base while it burns. Only what is seen and heard of it: whoever runs
## the infected says whom it hurts, see base_attack.gd.

const Works := preload("res://scripts/player_bases/base_works.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const HudPrefs := preload("res://scripts/hud_preferences.gd")

const STEP := 0.4  # Metres between two tongues of it.
const RUNS := 1.6  # Seconds that the fire takes from the lever to the far end.
const DIES := 3.0  # And in which it burns down.
const DRAWN_EVERY := 0.04
const LIGHTS: Array[float] = [-9.5, 9.5]  # Along the side.

var side := 0
var age := 0.0
var _spots := PackedVector3Array()
var _sizes := PackedFloat32Array()
var _starts := PackedFloat32Array()
var _many := MultiMesh.new()
var _lights: Array[OmniLight3D] = []
var _voice: AudioStreamPlayer3D
var _wait := 0.0
var _puff := 0.0
var _calm := false


func setup(ground: Ground, which: int) -> void:
	name = "Blaze"
	side = which
	_calm = HudPrefs.reduced_flashes()
	var dice := RandomNumberGenerator.new()
	dice.seed = which + 3
	var pole := Works.turned(which) * Vector3(Works.POLES[which], 0.0, Works.DITCH)
	for spot in Works.ditch_spots(ground, which, STEP):
		_spots.append(spot.origin + Works.turned(which).z * dice.randf_range(-0.45, 0.45))
		_sizes.append(lerpf(0.45, 1.4, pow(dice.randf(), 1.6)))
		_starts.append(spot.origin.distance_to(pole) / (Works.DITCH * 1.4) * RUNS)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(0.95, 1.5)
	sheet.center_offset = Vector3(0, 0.68, 0)
	_many.transform_format = MultiMesh.TRANSFORM_3D
	_many.mesh = sheet
	_many.instance_count = _spots.size()
	_many.custom_aabb = AABB(Vector3(-24, -14, -24), Vector3(48, 30, 48))
	var flames := MultiMeshInstance3D.new()
	flames.multimesh = _many
	flames.material_override = Meshes.flame()
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flames)
	for x in LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = Color("FF8E36")
		light.omni_range = 15.0
		light.omni_attenuation = 1.0
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.position = Works.turned(which) * Vector3(x, 0.0, Works.DITCH)
		light.position.y = ground.height(light.position.x, light.position.z) + 1.3
		add_child(light)
		_lights.append(light)
	_voice = Sounds.burning("crackle", 0.0, 80.0)
	if _voice:
		_voice.position = Works.turned(which) * Vector3(0, 1, Works.DITCH)
		add_child(_voice)
	_draw()


## 0 to 1: how high it burns.
func strength() -> float:
	return clampf((Works.BURNS + 0.5 - age) / DIES, 0.0, 1.0)


## Its time is over, also if it was only seen from the middle of it on.
func die_down() -> void:
	age = maxf(age, Works.BURNS + 0.5 - DIES)


func _process(delta: float) -> void:
	age += delta
	var high := strength()
	if high <= 0.0:
		queue_free()
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = DRAWN_EVERY
		_draw()
	_puff -= delta
	if _puff <= 0.0:
		_puff = 0.12
		var pool := Pool.of(self)
		if pool and not _spots.is_empty():
			pool.smoke(to_global(_spots[randi() % _spots.size()]) + Vector3.UP * 1.3, Vector3(randf_range(-0.2, 0.2), randf_range(1.4, 2.2), randf_range(-0.2, 0.2)), Color("2B2624"), randf_range(0.4, 0.7), 1.6, 0.3)


func _draw() -> void:
	var high := strength()
	for i in _spots.size():
		var lick := 1.0 + 0.24 * sin(age * (8.0 + i % 5) + i * 1.9) + 0.12 * sin(age * 21.0 + i * 3.1)
		var size := maxf(_sizes[i] * high * clampf((age - _starts[i]) / 0.5, 0.0, 1.0), 0.001)
		_many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size * (1.15 - 0.15 * lick), size * lick, size)), _spots[i]))
	var waver := 0.05 if _calm else 0.15
	for n in _lights.size():
		_lights[n].light_energy = 3.4 * high * clampf(age / RUNS, 0.0, 1.0) * (1.0 + waver * (0.6 * sin(age * 17.0 + n) + 0.4 * sin(age * 31.0 + n * 2.1)))
	if _voice:
		_voice.volume_db = linear_to_db(maxf(high, 0.01))
