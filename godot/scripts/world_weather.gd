class_name WorldWeather
extends Node
## The passing weather of the whole open world: five states that ease into each other, wet
## roads, lightning with its thunder, and what all of that does to what zombies hear and see.
##
##   weather.force_state(WorldWeather.State.THUNDERSTORM)   # Dev Mode and checks
##   weather.release()                                      # back to the shared clock
##
## WorldAtmosphere owns one and moves it on. RegionalWeather mixes it into the weather of each
## region, so the sky, the haze and the rain have one source. The states and the lightning come
## from the shared clock alone, so everyone has the same storm without anything being sent.
## A forced state is only in the game that forced it.
##
## Without a display it does the same maths, which is what a server and the checks use.

const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

signal state_changed(state: State)
## A flash was just seen, this many metres off. Its thunder is still on the way.
signal lightning(distance: float)
## And now it is here.
signal thunder(distance: float)

enum State { CLEAR, OVERCAST, LIGHT_RAIN, THUNDERSTORM, MIST }
enum Part { CLOUD, GLOOM, RAIN, FOG, STORM, WIND, HAZE_BEGIN, HAZE_END }

const NAMES: Array[String] = ["Clear", "Overcast", "Light Rain", "Heavy Thunderstorm", "Mist / Fog"]
const PARTS := 8
## Haze is in metres and wind in metres a second. The rest is 0 to 1. Clear adds nothing: the
## haze of every region is nearer than this.
const PROFILES: Array[Array] = [
	# cloud gloom rain  fog  storm wind  begin  end
	[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 400.0, 12000.0],
	[0.95, 0.62, 0.0, 0.0, 0.0, 6.0, 180.0, 7000.0],
	[1.0, 0.78, 0.5, 0.12, 0.0, 7.0, 60.0, 3200.0],
	[1.0, 1.0, 1.0, 0.35, 1.0, 12.0, 10.0, 1300.0],
	[0.7, 0.55, 0.0, 1.0, 0.0, 1.5, 4.0, 240.0],
]

## What follows what, by the clock. A slot is three game hours, and the round is not a whole
## number of days, so a storm comes at another hour each time.
const SLOT := 360.0
const ROUND: Array[State] = [
	State.CLEAR, State.CLEAR, State.CLEAR, State.CLEAR, State.OVERCAST, State.LIGHT_RAIN, State.THUNDERSTORM,
	State.LIGHT_RAIN, State.CLEAR, State.CLEAR, State.MIST, State.OVERCAST, State.CLEAR,
]
const EASE := 40.0  # Seconds from one state to the next.
const FORCED_EASE := 6.0
const JUMP := 5.0  # A clock that moves further than this at once was set, and did not run.

const WET_TIME := 20.0  # Seconds for a downpour to soak a dry road.
const DRY_TIME := 75.0
const WET_FROM_RAIN := 1.5  # Rain of two thirds or more soaks it all the way.
const DRY_ROUGHNESS := 0.84
const WET_ROUGHNESS := 0.24
const DRY_SPECULAR := 0.12
const WET_SPECULAR := 0.55

const SOUND_SPEED := 343.0
const STRIKE_EVERY := 11.0
const STRIKE_WITHIN := 8.0  # Of the start of its turn, so two never come close together.
const NEAREST := 350.0
const FURTHEST := 2700.0
const STORM_ENOUGH := 0.6  # No lightning before the storm has built up this far.
const FLASH_TIME := 0.9
const FLASH_AGAIN := 0.17
const MASK_HOLD := 2.2  # Seconds that a clap drowns out everything, and then its last roll.
const MASK_FADE := 1.2
const MASK_FAR := 0.8  # What is left of that from the furthest strike.
const FLASH_TINT := Color(0.70, 0.80, 1.0)

const FOG_BLINDS := 0.35  # The share of their sight that zombies lose in the thickest fog.
const RAIN_BLINDS := 0.20
const FLURRY := 0.45

## A storm over frozen land. Nobody sees further than HAZE_END by day, and lit windows a little further.
const BLIZZARD_WIND := 23.0
const BLIZZARD_BEGIN := 1.0
const BLIZZARD_END := 40.0
const BLIZZARD_END_INDOORS := 110.0  # Nothing blows about in a room.
const BLIZZARD_GLOOM := 0.7  # Less than under black cloud: the snow throws the light about.
const GUSTS := 0.4  # How much further and nearer than that it is between two gusts and in one.
const HOWLS := 0.55  # The share of a clap of thunder's hush that its wind has all the time.

var state: State = State.CLEAR
var target_state: State = State.CLEAR
## From 0, when the change began, to 1.
var transition := 1.0
var forced := false

## Each from 0 to 1. The rain is what falls where the player is, a coastal shower included.
var wetness := 0.0
var rain_intensity := 0.0
var fog_intensity := 0.0
## The storm where the player is, if that is cold enough for snow.
var blizzard_intensity := 0.0
var storm_intensity := 0.0
var flash_intensity := 0.0
var thunder_mask_strength := 0.0
var thunder_mask_active: bool:
	get:
		return thunder_mask_strength > 0.0
## How far zombies still see, as a share of clear weather.
var sight_scale := 1.0
## Where the last flash was, from the player. Level.
var flash_way := Vector3.FORWARD
var strikes := 0
## Storm-hazard lifts mixed in before measurement and painting. Zero leaves the clock alone.
var hazard_rain := 0.0
var hazard_fog := 0.0
var hazard_storm := 0.0
var hazard_wind := 0.0
var hazard_haze_end := 12000.0

var _now := PackedFloat32Array()
var _from := PackedFloat32Array()
var _to := PackedFloat32Array()
var _ease_time := EASE
var _clock := 0.0
var _placed := false
var _last_turn := -1
var _flash_age := INF
var _flash_power := 0.0
var _coming: Array[Vector2] = []  # Seconds until the thunder of a flash is heard, and how far off it was.
var _mask_age := INF
var _mask_power := 0.0
var _roads: Array[ShaderMaterial] = []

static var _speaker: WeakRef  # Whoever told WorldStimuli last.


func _init() -> void:
	_to = _profile(State.CLEAR)
	_from = _to.duplicate()
	_now = _to.duplicate()


func _exit_tree() -> void:
	# Whatever comes next starts dry and quiet. One that was never heard has nothing to undo.
	if _speaker and _speaker.get_ref() == self:
		_speaker = null
		WorldStimuli.clear_weather()


# Choosing

## Hold this state until release(). It takes `seconds` to arrive; 0 is at once.
func force_state(wanted: State, seconds := FORCED_EASE) -> void:
	forced = true
	_placed = true
	_head_for(wanted, seconds)


## Follow the clock again.
func release() -> void:
	forced = false


## Force the state after the one it is heading for.
func force_next(seconds := FORCED_EASE) -> State:
	force_state(((target_state + 1) % State.size()) as State, seconds)
	return target_state


## A flash this far off, now, in any weather.
func strike(distance := 900.0) -> void:
	_strike(clampf(distance, 0.0, 10000.0), 0.0, randf() * TAU)


static func state_name(which: State) -> String:
	return NAMES[which]


# Pure answers, the same on every machine

static func state_at(seconds: float) -> State:
	var slot: float = SLOT * Weekly.storm_slot_scale()
	var state: State = ROUND[posmod(floori(seconds / slot), ROUND.size())]
	if Weekly.storm_boost() and state == State.OVERCAST:
		return State.THUNDERSTORM
	if Weekly.storm_boost() and state == State.CLEAR and posmod(floori(seconds / slot), 5) == 0:
		return State.LIGHT_RAIN
	return state


## Seconds until the next storm begins to build up, or 0 while one is here.
static func storm_in(seconds: float) -> float:
	var slot: float = SLOT * Weekly.storm_slot_scale()
	for ahead in ROUND.size() + 1:
		if state_at(seconds + ahead * slot) == State.THUNDERSTORM:
			return maxf(0.0, (floorf(seconds / slot) + ahead) * slot - seconds)
	return INF


## Seconds between the flash and its thunder.
static func thunder_delay(distance: float) -> float:
	return distance / SOUND_SPEED


static func road_roughness(wet: float) -> float:
	return lerpf(DRY_ROUGHNESS, WET_ROUGHNESS, clampf(wet, 0.0, 1.0))


static func road_specular(wet: float) -> float:
	return lerpf(DRY_SPECULAR, WET_SPECULAR, clampf(wet, 0.0, 1.0))


static func sight_in(fog: float, rain: float) -> float:
	return minf(1.0 - FOG_BLINDS * clampf(fog, 0.0, 1.0), 1.0 - RAIN_BLINDS * smoothstep(0.5, 1.0, rain))


## The clock second of the flash of this turn.
static func strike_time(turn: int) -> float:
	return turn * STRIKE_EVERY + _dice(turn, 3) * STRIKE_WITHIN


static func strike_distance(turn: int) -> float:
	return lerpf(NEAREST, FURTHEST, _dice(turn, 11))


static func _dice(turn: int, which: int) -> float:
	return posmod(hash(turn * 2713 + which), 10000) / 10000.0


# Moving on

func part(which: Part) -> float:
	return _now[which]


## Hold extra rain, fog, storm, wind and a nearer haze until the next call. Used by storm hazards
## so a squall still paints when the shared clock is clear.
func set_hazard_weather(rain: float, fog: float, storm: float, wind: float, haze_end: float) -> void:
	hazard_rain = clampf(rain, 0.0, 1.0)
	hazard_fog = clampf(fog, 0.0, 1.0)
	hazard_storm = clampf(storm, 0.0, 1.0)
	hazard_wind = maxf(wind, 0.0)
	hazard_haze_end = maxf(haze_end, 8.0)


## `region` is the weather this one is mixed into, if any.
func advance(delta: float, seconds: float, region: RegionalWeather = null) -> void:
	if not _placed:
		snap(seconds, region)
		_last_turn = floori(seconds / STRIKE_EVERY)
	var passed := seconds - _clock
	_clock = seconds
	if not forced:
		var wanted := state_at(seconds)
		if wanted != target_state:
			_head_for(wanted, EASE)
	if transition < 1.0:
		transition = minf(transition + delta / maxf(_ease_time, 0.001), 1.0)
		_mix()
	_measure(region)
	var soaked := minf(rain_intensity * WET_FROM_RAIN, 1.0)
	wetness = move_toward(wetness, soaked, delta / (WET_TIME if soaked > wetness else DRY_TIME))
	_tick_strikes(delta, seconds, passed)
	_tell()


## Finish every change now: an arrival, a long jump or a photo. A wet road stays wet.
func snap(seconds: float, region: RegionalWeather = null) -> void:
	_placed = true
	_clock = seconds
	if not forced:
		target_state = state_at(seconds)
		_to = _profile(target_state)
	transition = 1.0
	_mix()
	_measure(region)
	wetness = maxf(wetness, minf(rain_intensity * WET_FROM_RAIN, 1.0))
	_paint_roads(Color.BLACK)


func _head_for(wanted: State, seconds: float) -> void:
	target_state = wanted
	_from = _now.duplicate()
	_to = _profile(wanted)
	_ease_time = seconds
	transition = 0.0
	if seconds <= 0.0:
		transition = 1.0
		_mix()


static func _profile(of: State) -> PackedFloat32Array:
	var made := PackedFloat32Array(PROFILES[of])
	# Haze closes in evenly to the eye when each second takes the same share of the view.
	made[Part.HAZE_END] = log(made[Part.HAZE_END])
	return made


func _mix() -> void:
	var share := smoothstep(0.0, 1.0, transition)
	for i in PARTS:
		_now[i] = lerpf(_from[i], _to[i], share)
	if transition >= 1.0:
		_now = _to.duplicate()
		if state != target_state:
			state = target_state
			state_changed.emit(state)


func _measure(region: RegionalWeather) -> void:
	rain_intensity = region.part(RegionalWeather.Part.RAIN) if region else _now[Part.RAIN]
	var frost := region._frost if region else 0.0
	rain_intensity = maxf(rain_intensity, hazard_rain * (1.0 - frost))
	blizzard_intensity = _now[Part.STORM] * frost
	fog_intensity = maxf(_now[Part.FOG], hazard_fog)
	storm_intensity = maxf(_now[Part.STORM], hazard_storm)
	# Snow on the high pass hides as much as the rain it replaces.
	sight_scale = sight_in(fog_intensity, maxf(rain_intensity, maxf(_now[Part.RAIN], hazard_rain)))


## What one number of a region's weather becomes under this sky.
## `cold` is 1 where it freezes, so that what falls is snow. For SNOW, `here` is all that falls.
func over(which: RegionalWeather.Part, here: float, cold: float) -> float:
	var blizzard := _now[Part.STORM] * cold
	match which:
		RegionalWeather.Part.CLOUD:
			return maxf(here, maxf(_now[Part.CLOUD], hazard_storm))
		RegionalWeather.Part.GLOOM:
			return lerpf(maxf(here, maxf(_now[Part.GLOOM], hazard_storm * 0.85)), BLIZZARD_GLOOM, blizzard)
		RegionalWeather.Part.RAIN:
			return maxf(here, maxf(_now[Part.RAIN], hazard_rain)) * (1.0 - cold)
		RegionalWeather.Part.SNOW:
			# A closed winter sky lets a little fall even when it would be dry in summer.
			var flurry := FLURRY * smoothstep(0.8, 0.95, _now[Part.CLOUD])
			return maxf(maxf(here, flurry), maxf(_now[Part.RAIN], hazard_rain)) * cold
		RegionalWeather.Part.DUST:
			return here * (1.0 - maxf(maxf(_now[Part.RAIN], hazard_rain), maxf(_now[Part.FOG], hazard_fog)))
		RegionalWeather.Part.WARMTH:
			return here * (1.0 - 0.7 * maxf(_now[Part.GLOOM], hazard_storm * 0.85))
		RegionalWeather.Part.MIST:
			return maxf(maxf(here, maxf(_now[Part.FOG], hazard_fog)), blizzard)
		RegionalWeather.Part.WIND:
			return lerpf(maxf(here, maxf(_now[Part.WIND], hazard_wind)), BLIZZARD_WIND, blizzard)
		RegionalWeather.Part.HAZE_BEGIN:
			return lerpf(minf(here, _now[Part.HAZE_BEGIN]), BLIZZARD_BEGIN, blizzard)
		RegionalWeather.Part.HAZE_END:
			var far := minf(here, minf(exp(_now[Part.HAZE_END]), hazard_haze_end))
			return exp(lerpf(log(far), log(BLIZZARD_END), blizzard)) if blizzard > 0.0 else far
	return here


# Lightning and thunder

func _tick_strikes(delta: float, seconds: float, passed: float) -> void:
	_flash_age += delta
	_mask_age += delta
	for i in range(_coming.size() - 1, -1, -1):
		_coming[i].x -= delta
		if _coming[i].x <= 0.0:
			var far := _coming[i].y
			_coming.remove_at(i)
			_clap(far)
	var turn := floori(seconds / STRIKE_EVERY)
	if passed < -JUMP or passed > JUMP:
		_coming.clear()
		_last_turn = turn if seconds >= strike_time(turn) else turn - 1
	elif turn > _last_turn and seconds >= strike_time(turn):
		_last_turn = turn
		if storm_intensity >= STORM_ENOUGH and blizzard_intensity < 0.5:
			_strike(strike_distance(turn), minf(seconds - strike_time(turn), delta), _dice(turn, 23) * TAU)
	flash_intensity = _flash_power * _flicker(_flash_age)
	thunder_mask_strength = _mask_power * (1.0 - smoothstep(MASK_HOLD, MASK_HOLD + MASK_FADE, _mask_age))


func _strike(distance: float, late: float, bearing: float) -> void:
	strikes += 1
	_flash_age = late
	_flash_power = lerpf(1.0, 0.6, smoothstep(NEAREST, FURTHEST, distance))
	flash_way = Vector3(sin(bearing), 0.0, cos(bearing))
	flash_intensity = _flash_power * _flicker(late)
	_coming.append(Vector2(maxf(thunder_delay(distance) - late, 0.0), distance))
	lightning.emit(distance)


func _clap(distance: float) -> void:
	_mask_age = 0.0
	_mask_power = lerpf(1.0, MASK_FAR, smoothstep(NEAREST, FURTHEST, distance))
	thunder.emit(distance)


## Two strokes and an afterglow. With reduced flashes it is one soft swell instead.
static func _flicker(age: float) -> float:
	if age < 0.0 or age >= FLASH_TIME:
		return 0.0
	if bool(Settings.get_value("reduced_flashes")):
		return 0.25 * sin(age / FLASH_TIME * PI)
	var glow := exp(-age * 13.0)
	if age >= FLASH_AGAIN:
		glow = maxf(glow, 0.75 * exp(-(age - FLASH_AGAIN) * 6.0))
	return glow * (1.0 - smoothstep(FLASH_TIME * 0.6, FLASH_TIME, age))


## Tell the zombies' ears and eyes.
func _tell() -> void:
	if not is_inside_tree():
		return
	if _speaker == null or _speaker.get_ref() != self:
		_speaker = weakref(self)
	WorldStimuli.rain = maxf(rain_intensity, blizzard_intensity)
	WorldStimuli.thunder = maxf(thunder_mask_strength, HOWLS * blizzard_intensity)
	WorldStimuli.sight = sight_scale


# Roads, and the light

## A material with the uniforms of road_wet.gdshaderinc, to be kept as wet as the weather.
func add_road(paint: ShaderMaterial) -> void:
	if paint and paint not in _roads:
		_roads.append(paint)
		_paint_roads(Color.BLACK)


## Every frame that is drawn. `sky` is what a wet road mirrors at a low angle.
func _paint_roads(sky: Color) -> void:
	for paint in _roads:
		paint.set_shader_parameter("wet", wetness)
		paint.set_shader_parameter("tarmac_roughness", road_roughness(wetness))
		paint.set_shader_parameter("tarmac_specular", road_specular(wetness))
		paint.set_shader_parameter("wet_sky", sky)


## Storm cloud is darker and greyer than a passing overcast. At night the light on the ground is
## nearly kept, because that is dark enough already.
func tint(look: WorldAtmosphere.Look, dark: float) -> void:
	var heavy := storm_intensity * (1.0 - 0.15 * dark) * (1.0 - 0.75 * blizzard_intensity)
	if heavy <= 0.0:
		return
	var shade := 1.0 - 0.42 * heavy
	look.zenith = _drab(look.zenith, shade, heavy)
	look.middle = _drab(look.middle, shade, heavy)
	look.horizon = _drab(look.horizon, shade, heavy)
	look.haze = _drab(look.haze, shade, heavy)
	look.cloud_lit = _drab(look.cloud_lit, shade, heavy)
	look.cloud_shade = _drab(look.cloud_shade, shade * 0.94, heavy)
	var dim := storm_intensity * (1.0 - 0.7 * dark) * (1.0 - 0.5 * blizzard_intensity)
	look.ambient_energy *= 1.0 - 0.22 * dim
	look.light_energy *= 1.0 - 0.4 * dim


static func _drab(paint: Color, shade: float, heavy: float) -> Color:
	var grey := paint.get_luminance()
	return Color(paint.r * shade, paint.g * shade, paint.b * shade).lerp(Color(grey, grey, grey) * shade, 0.3 * heavy)
