class_name RegionalWeather
extends Node3D
## The weather where the player is. It asks WorldField for the biome shares and the ground's
## altitude there, blends one profile per region by those shares, and eases towards the
## result, so walking, driving or changing the weather never makes a hard cut.
##
## What comes and goes by itself (a passing overcast in the valley, showers on the coast) is
## a function of the shared clock, so everyone in a region has the same weather.
## WorldAtmosphere owns one of these and moves it on. Without a display it only does maths.

## One number for each thing a profile decides. Haze is in metres; the rest is 0 to 1,
## except wind in metres a second.
enum Part { CLOUD, GLOOM, RAIN, SNOW, DUST, WARMTH, MIST, WIND, HAZE_BEGIN, HAZE_END }
enum Shower { AUTO, OFF, ON }

const PARTS := 10
#                          cloud gloom rain snow dust warm mist wind begin   end
const VALLEY: Array[float] = [0.36, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 3.0, 260.0, 10000.0]
const VALLEY_BREEZE: Array[float] = [0.74, 0.34, 0.0, 0.0, 0.0, 0.0, 0.1, 6.0, 220.0, 10000.0]
const FOOTHILL: Array[float] = [0.34, 0.04, 0.0, 0.0, 0.0, 0.0, 0.0, 3.5, 260.0, 10000.0]
const PASS: Array[float] = [0.86, 0.62, 0.0, 0.9, 0.0, 0.0, 0.2, 4.5, 150.0, 8600.0]
const DESERT: Array[float] = [0.14, 0.0, 0.0, 0.0, 0.8, 1.0, 0.0, 5.0, 240.0, 10000.0]
const COAST: Array[float] = [0.46, 0.12, 0.0, 0.0, 0.0, 0.0, 0.45, 5.0, 200.0, 9500.0]
const COAST_SHOWER: Array[float] = [1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 9.0, 0.0, 1500.0]

## Snow flurries start on ground this high and are full by the second number.
const PASS_FROM := 110.0
const PASS_FULL := 230.0
## Seconds for most of a change to arrive.
const EASE := 3.5
const LOOK_EVERY := 0.25
const ROOF_WITHIN := 25.0
const WIND_WAY := Vector3(0.86, 0.0, 0.51)

## Showers in Kelp Bay: by the clock, never, or now.
var shower_mode := Shower.AUTO
var field: WorldField
## The weather that passes over every region alike. It is mixed in wherever a part is read.
var climate: WorldWeather

var _now := PackedFloat32Array()
var _target := PackedFloat32Array()
var _x := 0.0
var _z := 0.0
var _placed := false
var _frost := 0.0  # 1 where whatever falls is snow.
var _frost_target := 0.0
var _wait := 0.0
var _falling: Array[WeatherParticles] = []
var _cover: WeatherCover  # What stands over the ground around the camera.
var open := 1.0  # 0 deep under the ground, where none of it falls. world_atmosphere.gd sets it.
var _roof := 0.0  # 1 when there is something overhead.
var _roof_target := 0.0
var _roof_wait := 0.0


func setup(world: WorldField, draws: bool) -> void:
	field = world
	_now = PackedFloat32Array(VALLEY)
	_target = _now.duplicate()
	if draws:
		_cover = WeatherCover.new()
		for kind: WeatherParticles.Kind in [WeatherParticles.Kind.SNOW, WeatherParticles.Kind.RAIN, WeatherParticles.Kind.DUST, WeatherParticles.Kind.SPINDRIFT]:
			var some := WeatherParticles.new(kind)
			_falling.append(some)
			add_child(some)


## The player's world place (WorldOrigin's 64-bit metres, not the scene's).
func set_focus(x: float, z: float) -> void:
	_x = x
	_z = z


## Take on the weather here at once: a spawn, a long jump behind a loading screen, a photo.
func snap(seconds: float) -> void:
	_target = profile_at(_x, _z, seconds)
	_now = _target.duplicate()
	_frost = _frost_at(_x, _z)
	_frost_target = _frost
	_placed = true
	_wait = LOOK_EVERY


func advance(delta: float, seconds: float) -> void:
	if not _placed:
		snap(seconds)
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		_target = profile_at(_x, _z, seconds)
		_frost_target = _frost_at(_x, _z)
	var share := 1.0 - exp(-delta / EASE)
	for i in PARTS:
		_now[i] = lerpf(_now[i], _target[i], share)
	_frost = lerpf(_frost, _frost_target, share)


## Show what falls or drifts, in this light.
func paint(delta: float, light: Color) -> void:
	if _falling.is_empty():
		return
	var blow := wind()
	_look_up(delta)
	var amounts: Array[float] = [part(Part.SNOW) * open, part(Part.RAIN) * open, part(Part.DUST) * open, blizzard() * open]
	var camera := get_viewport().get_camera_3d()
	if camera and amounts.max() > WeatherParticles.HIDDEN:
		_cover.follow(camera.global_position, camera.get_world_3d().direct_space_state)
	for k in _falling.size():
		_falling[k].advance(delta, amounts[k], blow, light * Color(1.0, 0.80, 0.52) if k == 2 else light, _cover.map)


## The eased weather now.
func part(which: Part) -> float:
	if climate == null:
		return _now[which]
	return climate.over(which, maxf(_now[Part.SNOW], _now[Part.RAIN]) if which == Part.SNOW else _now[which], _frost)


## 0 to 1: how much of a snowstorm there is here.
func blizzard() -> float:
	return climate.part(WorldWeather.Part.STORM) * _frost if climate else 0.0


func wind() -> Vector3:
	return WIND_WAY * part(Part.WIND)


## From 0 under the open sky to 1 with a roof over the camera.
func shelter() -> float:
	return _roof


# Whether the camera has a roof over it, for how the storm sounds.
func _look_up(delta: float) -> void:
	_roof = move_toward(_roof, _roof_target, delta * 3.0)
	_roof_wait -= delta
	if _roof_wait > 0.0:
		return
	_roof_wait = LOOK_EVERY
	var camera := get_viewport().get_camera_3d()
	if camera == null or part(Part.RAIN) + part(Part.SNOW) <= WeatherParticles.HIDDEN:
		_roof_target = 0.0
		return
	var eye := camera.global_position
	var up := PhysicsRayQueryParameters3D.create(eye, eye + Vector3.UP * ROOF_WITHIN, 1)
	_roof_target = float(not camera.get_world_3d().direct_space_state.intersect_ray(up).is_empty())


## Rain turns to snow within a few degrees. The high passes always have their flurries in the cold.
static func _frost_at(x: float, z: float) -> float:
	return Climate.frost_from(Climate.temperature(x, z))


# Pure answers, the same on every machine

func profile_at(x: float, z: float, seconds: float) -> PackedFloat32Array:
	return blend(field.biome_weights(x, z), field.height_at(x, z), seconds)


## Shares are (valley, alpine, desert, coast) and add up to 1.
func blend(shares: Vector4, altitude: float, seconds: float) -> PackedFloat32Array:
	var breeze := breeze_at(seconds)
	var high := smoothstep(PASS_FROM, PASS_FULL, altitude)
	var shower := shower_at(seconds)
	match shower_mode:
		Shower.OFF:
			shower = 0.0
		Shower.ON:
			shower = 1.0
	var mixed := PackedFloat32Array()
	mixed.resize(PARTS)
	for i in PARTS:
		mixed[i] = shares.x * lerpf(VALLEY[i], VALLEY_BREEZE[i], breeze) \
			+ shares.y * lerpf(FOOTHILL[i], PASS[i], high) \
			+ shares.z * DESERT[i] \
			+ shares.w * lerpf(COAST[i], COAST_SHOWER[i], shower)
	return mixed


## 0 is a crisp sunny valley, 1 the grey middle of a passing overcast.
static func breeze_at(seconds: float) -> float:
	return _spell(seconds, 1130.0, 470.0, 0.7)


## 0 is dry, 1 the middle of a coastal shower.
static func shower_at(seconds: float) -> float:
	return _spell(seconds, 1370.0, 610.0, 2.1)


## Two slow waves that only now and then rise together.
static func _spell(seconds: float, long: float, short: float, start: float) -> float:
	var wave := sin(fposmod(seconds / long, 1.0) * TAU + start) + 0.6 * sin(fposmod(seconds / short, 1.0) * TAU)
	return smoothstep(0.75, 1.2, wave)
