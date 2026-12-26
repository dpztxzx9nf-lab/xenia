extends Node3D
## Fire light, shared by campfires and road flares: how it wavers, the sparks that rise out of
## it, and which of many fires may really light their surroundings. As a node of its own it is
## the lit campfire of a landmark, set in the ring of stones that the kit builds.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

## No more fires than this give real light at once, the nearest ones.
const LIGHTS_MOST := 6
const LIGHTS_REACH := 75.0
const RANK_EVERY := 0.25
const FADE_TIME := 0.4
## How far the light strays from its middle, and for those who asked for calm lights.
const DEPTH := 0.24
const CALM_DEPTH := 0.06
const DAY_ENERGY := 1.2
const NIGHT_ENERGY := 3.6
const REACH := 13.0
const SPARKS_SEEN := 55.0
const WARM := Color("FF9A48")

## Every burning light there is, for the budget and for whatever a fire shines on.
static var lights: Array[OmniLight3D] = []

var light := OmniLight3D.new()
var flames: Array[MeshInstance3D] = []
var sparks: CPUParticles3D
var _clock := 0.0
var _seed := 0.0
var _share := 1.0
var _may := true
var _rank_wait := 0.0
var _calm := false


# Shared

## How bright a fire is just now, as a share of its middle. Several slow waves that never line up
## and a little smooth noise: it breathes and gutters, and never blinks.
static func waver(clock: float, number: float, calm := false) -> float:
	var sway := 0.40 * sin(clock * 2.3 + number) + 0.26 * sin(clock * 5.9 + number * 2.7) + 0.12 * sin(clock * 12.7 + number * 4.1)
	sway += 0.22 * _drift(clock * 6.0 + number * 17.0)
	return 1.0 + (CALM_DEPTH if calm else DEPTH) * sway


# Smooth noise from -1 to 1.
static func _drift(at: float) -> float:
	var cell := floorf(at)
	var part := smoothstep(0.0, 1.0, at - cell)
	return lerpf(_grain(cell), _grain(cell + 1.0), part)


static func _grain(cell: float) -> float:
	return fposmod(sin(cell * 127.1) * 43758.5453, 1.0) * 2.0 - 1.0


static func enlist(fire: OmniLight3D) -> void:
	if fire not in lights:
		lights.append(fire)


static func dismiss(fire: OmniLight3D) -> void:
	lights.erase(fire)


## Whether this fire is among the nearest few that may light things up.
static func may_shine(fire: OmniLight3D) -> bool:
	var camera := fire.get_viewport().get_camera_3d() if fire.is_inside_tree() else null
	if camera == null:
		return true
	var eye := camera.global_position
	var gap := fire.global_position.distance_squared_to(eye)
	if gap > LIGHTS_REACH * LIGHTS_REACH:
		return false
	var nearer := 0
	for other in lights:
		if other != fire and other.is_inside_tree() and other.global_position.distance_squared_to(eye) < gap:
			nearer += 1
	return nearer < LIGHTS_MOST


## Small glowing sparks that rise, drift and go out.
static func embers(count: int, life: float, wide: float, tint := Color(1.0, 0.55, 0.18)) -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.name = "Embers"
	made.amount = count
	made.lifetime = life
	made.lifetime_randomness = 0.5
	made.local_coords = true
	made.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	made.emission_sphere_radius = wide
	made.direction = Vector3.UP
	made.spread = 24.0
	made.gravity = Vector3(0.12, 0.35, 0.05)
	made.initial_velocity_min = 0.5
	made.initial_velocity_max = 1.5
	made.scale_amount_min = 0.4
	made.scale_amount_max = 1.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 0.9, 0.6), tint, Color(tint.r * 0.4, tint.g * 0.15, 0.0, 0.0)])
	made.color_ramp = fade
	var bit := QuadMesh.new()
	bit.size = Vector2.ONE * 0.034
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.vertex_color_use_as_albedo = true
	paint.albedo_color = WorldGrade.hot(Color.WHITE, 1.5)
	bit.material = paint
	made.mesh = bit
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.visibility_range_end = SPARKS_SEEN
	return made


# A landmark's campfire

func _ready() -> void:
	name = "FireGlow"
	_seed = fposmod(position.x * 3.7 + position.z * 1.9, 20.0)
	_calm = HUD_PREFS.reduced_flashes()
	# The hot heart, and two tongues of flame round it.
	for row: Array in [[0.32, 1.15, Vector3(0, 0.1, 0), Color("ff7a24"), 1.25], [0.2, 0.8, Vector3(0.12, 0.1, 0.1), Color("ffb63e"), 1.45], [0.16, 0.42, Vector3(-0.04, 0.1, 0.02), Color("ffe9a8"), 1.8]]:
		var tongue := CylinderMesh.new()
		tongue.bottom_radius = row[0]
		tongue.top_radius = 0.0
		tongue.height = row[1]
		tongue.radial_segments = 7
		tongue.rings = 1
		var hot := StandardMaterial3D.new()
		hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hot.albedo_color = WorldGrade.hot(row[3], row[4])
		var piece := MeshInstance3D.new()
		piece.mesh = tongue
		piece.material_override = hot
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.position = row[2] + Vector3.UP * row[1] * 0.5
		piece.set_meta(&"foot", row[2])
		piece.set_meta(&"tall", row[1])
		add_child(piece)
		flames.append(piece)
	light.light_color = WARM
	light.omni_range = REACH
	light.omni_attenuation = 1.1
	light.light_specular = 0.2
	light.shadow_enabled = false
	light.position.y = 1.1
	add_child(light)
	enlist(light)
	sparks = embers(16, 1.8, 0.2)
	sparks.position.y = 0.5
	add_child(sparks)


func _exit_tree() -> void:
	dismiss(light)


func _process(delta: float) -> void:
	_clock += delta
	_rank_wait -= delta
	if _rank_wait <= 0.0:
		_rank_wait = RANK_EVERY
		_may = may_shine(light)
		_calm = HUD_PREFS.reduced_flashes()
	_share = move_toward(_share, float(_may), delta / FADE_TIME)
	light.visible = _share > 0.01
	if not light.visible:
		return
	var now := waver(_clock, _seed, _calm)
	light.light_energy = lerpf(DAY_ENERGY, NIGHT_ENERGY, WorldStimuli.gloom_at(light.global_position)) * now * _share
	light.omni_range = REACH * (0.6 + 0.4 * now)
	for i in flames.size():
		var lick := waver(_clock * 1.3, _seed + i * 5.0, _calm)
		var tongue := flames[i]
		tongue.scale = Vector3(0.75 + 0.25 * lick, lick, 0.75 + 0.25 * lick)
		tongue.position = tongue.get_meta(&"foot") + Vector3.UP * float(tongue.get_meta(&"tall")) * 0.5 * lick
