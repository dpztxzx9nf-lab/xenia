class_name Climate
extends RefCounted
## The season, and how warm it is anywhere in the open world. Ask here and nowhere else:
##
##   Climate.season()                    # Climate.Season.WINTER
##   Climate.temperature(x, z)           # degrees Celsius of the open air now, at a world place
##   Climate.snow_at(x, z)               # 0 bare ground to 1 deep snow
##   Climate.words(-4.0)                 # "25°F", or "-4°C" where people count in Celsius
##
## Places are world metres, as in WorldField. It is the same on every machine: the season comes from
## the real calendar, as the weekly modifiers do, and the rest from the shared clock and weather. A
## server tells everybody its calendar, so a PC with a wrong date has the right season too.
##
## What the air does to a body, with wind, wet clothes, roofs and fires, is survival/body_heat.gd.

enum Season { SPRING, SUMMER, AUTUMN, WINTER }

const NAMES: Array[String] = ["Spring", "Summer", "Autumn", "Winter"]
## Six game days, 4.8 hours. So a year is 19.2, and whoever plays at the same hour every day comes
## back to the next season each time.
const SEASON_SECONDS := 2880.0 * 6.0
const TURN_FROM := 0.75  # The last quarter of a season already leans into the next.

## Degrees by land, in the order of WorldField.biome_weights(): valley, alpine, desert, coast.
const MEAN: Array[float] = [12.0, 4.0, 24.0, 14.0]
const DAY_SWING: Array[float] = [6.0, 6.0, 10.0, 3.5]  # Above the mean at three, below it at night.
const BY_SEASON: Array[Array] = [
	[1.0, -1.0, 0.0, 0.0],
	[13.0, 11.0, 12.0, 9.0],
	[-2.0, -5.0, -2.0, -1.0],
	[-17.0, -20.0, -15.0, -4.0],
]
const WARMEST_HOUR := 15.0
## Colder with height. More than in life, because the mountains here are lower than in life.
const HIGH_FROM := 60.0
const PER_METRE := 0.02
const CLOUDY_DAY := 5.0  # Cloud keeps the warmth of the sun out, and that of the night in.
const CLOUDY_NIGHT := 2.5
const RAINY := 3.0

## Snow lies where the season's own mean is under the first, and is deep under the second.
const SNOW_BELOW := 0.0
const SNOW_DEEP := -5.0
const STIFF_FROM := -4.0
const STIFF_FULL := -18.0
const FREEZES := 1.0  # At or under this, what falls is snow.
const BLIZZARD_BLINDS := 0.6

static var _air: WeakRef  # The WorldAtmosphere of the world that is being played.
static var _zone: WeakRef  # The LiveZone it is all in, if any.
static var _field: WorldField
static var _ahead := 0.0  # How far the server's calendar is ahead of this machine's.
static var _held := _asked()  # A held time of year, for Dev Mode and checks.


## WorldAtmosphere does this.
static func host(air: WorldAtmosphere, field: WorldField) -> void:
	_air = weakref(air)
	_field = field


const FRESH := 8.0  # Degrees: enough for the towns by the sea, where winter storms freeze and the season does not.
const LAID := 170.0  # Seconds until all of it is down,
const MELTS := 900.0  # and until it has gone again.
static var _fresh := 0.0
static var _fresh_at := -10.0


static func leave(air: WorldAtmosphere) -> void:
	if _air and _air.get_ref() == air:
		_air = null
		_field = null
		_ahead = 0.0


## LiveZone does this.
static func stand_in(zone: Node3D) -> void:
	_zone = weakref(zone)


# The calendar

## What a server sends along, and what a game does with it.
static func calendar() -> int:
	return roundi(Time.get_unix_time_from_system() + _ahead)


static func follow(told: Variant) -> void:
	if (told is int or told is float) and is_finite(float(told)) and float(told) > 0.0:
		var ahead := float(told) - Time.get_unix_time_from_system()
		if absf(ahead - _ahead) > 5.0:
			_ahead = ahead


## Hold a time of year (0 is the first day of spring, 3.5 midwinter) in this game only.
static func hold(year: float) -> void:
	_held = fposmod(year, 4.0)


static func release() -> void:
	_held = -1.0


## `-- --year=3.4` runs a check, or a debug build, in midwinter.
static func _asked() -> float:
	if OS.is_debug_build():
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--year="):
				return fposmod(float(arg.trim_prefix("--year=")), 4.0)
	return -1.0


static func held() -> bool:
	return _held >= 0.0


## From 0, the first of spring, to 4.
static func year() -> float:
	return _held if _held >= 0.0 else year_at(Time.get_unix_time_from_system() + _ahead)


static func year_at(unix: float) -> float:
	return fposmod(unix / SEASON_SECONDS, 4.0)


static func season() -> Season:
	return (floori(year()) % 4) as Season


static func season_name() -> String:
	return NAMES[season()]


## Real seconds until the next one begins.
static func season_left() -> float:
	return (1.0 - fposmod(year(), 1.0)) * SEASON_SECONDS


## How much of each season is in the air: x spring, y summer, z autumn, w winter. They add up to 1.
static func shares(at := -1.0) -> Vector4:
	var when := year() if at < 0.0 else at
	var now := floori(when) % 4
	var turned := smoothstep(TURN_FROM, 1.0, fposmod(when, 1.0))
	var made := Vector4.ZERO
	made[now] = 1.0 - turned
	made[(now + 1) % 4] += turned
	return made


# The air

## Degrees Celsius of the open air at a world place, now. In the shade of no roof and out of the wind.
static func temperature(x: float, z: float) -> float:
	var air: WorldAtmosphere = _air.get_ref() if _air else null
	if air == null or _field == null:
		return 14.0
	var cloud := 0.0
	var rain := 0.0
	if air.climate:
		cloud = air.climate.part(WorldWeather.Part.GLOOM)
		rain = air.climate.part(WorldWeather.Part.RAIN)
	return reckon(_field.biome_weights(x, z), _field.height_at(x, z), air.time_of_day, shares(), cloud, rain)


## The same from numbers alone.
static func reckon(land: Vector4, height: float, hour: float, seasons: Vector4, cloud := 0.0, rain := 0.0) -> float:
	var swing := 0.0
	for i in 4:
		swing += land[i] * DAY_SWING[i]
	var sun := cos((hour - WARMEST_HOUR) / 24.0 * TAU)
	var made := _mean(land, height, seasons) + swing * sun * (1.0 - 0.4 * cloud)
	made += cloud * lerpf(CLOUDY_NIGHT, -CLOUDY_DAY, smoothstep(-0.4, 0.4, sun))
	return made - rain * RAINY


## The mean of the day at sea level for each kind of land.
static func land_means(seasons: Vector4) -> Vector4:
	var made := Vector4.ZERO
	for i in 4:
		made[i] = MEAN[i]
		for s in 4:
			made[i] += seasons[s] * float(BY_SEASON[s][i])
	return made


static func _mean(land: Vector4, height: float, seasons: Vector4) -> float:
	return land.dot(land_means(seasons)) - maxf(height - HIGH_FROM, 0.0) * PER_METRE


## The two that day_mean() asks for, or nothing where there is no open world.
static func place(x: float, z: float) -> Dictionary:
	return {"land": _field.biome_weights(x, z), "tall": _field.height_at(x, z)} if _field else {}


## What plants and soil go by: the mean of the day at a place, so many real seconds from now, or
## before now if negative. `land` is WorldField.biome_weights() and `height` its height there.
static func day_mean(land: Vector4, height: float, ahead := 0.0) -> float:
	return _mean(land, height, shares(year_in(ahead)))


## For how many seconds from then on that mean stays as it is, or close enough.
static func steady_for(ahead: float) -> float:
	if held():
		return INF
	var into := fposmod(year_in(ahead), 1.0)
	return maxf((TURN_FROM - into) * SEASON_SECONDS, 1.0) if into < TURN_FROM else maxf(minf(1.0 - into, (1.0 - TURN_FROM) / 16.0) * SEASON_SECONDS, 1.0)


static func year_in(ahead: float) -> float:
	return fposmod(year() + (0.0 if held() else ahead / SEASON_SECONDS), 4.0)


## Which season since the calendar began it is so many seconds from now, for what is another one each time.
static func season_number(ahead := 0.0) -> int:
	return floori(_held) if held() else floori((Time.get_unix_time_from_system() + _ahead + ahead) / SEASON_SECONDS)


## The weather's clock, which everybody shares.
static func clock() -> float:
	var air: WorldAtmosphere = _air.get_ref() if _air else null
	return air._spell_seconds if air else 0.0


static func day_mean_of(land: Vector4, height: float, seasons: Vector4) -> float:
	return _mean(land, height, seasons)


## How much snow lies at a world place, 0 to 1. The peaks above the snow line always have some.
static func snow_at(x: float, z: float) -> float:
	if _field == null:
		return 0.0
	var land := _field.biome_weights(x, z)
	var height := _field.height_at(x, z)
	return maxf(snow_from(land, height, shares()), land.y * smoothstep(WorldField.SNOWLINE - 10.0, WorldField.SNOWLINE + 10.0, height))


static func snow_from(land: Vector4, height: float, seasons: Vector4) -> float:
	return smoothstep(SNOW_BELOW, SNOW_DEEP, _mean(land, height, seasons) - fresh_snow()) * (1.0 - land.z)


## What the last storm has left: so many degrees more than the season has, snow lies as if it were colder.
## It comes down in the first minutes of a storm and melts in the quarter of an hour after it.
static func fresh_snow() -> float:
	var time := clock()
	if absf(time - _fresh_at) < 0.5:
		return _fresh
	_fresh_at = time
	_fresh = 0.0
	var slot: float = WorldWeather.SLOT * WeeklyModifiers.storm_slot_scale()
	var now := floori(time / slot)
	for back in ceili(MELTS / slot) + 1:
		if now - back < 0 or WorldWeather.state_at((now - back + 0.5) * slot) != WorldWeather.State.THUNDERSTORM:
			continue
		var into := time - (now - back) * slot
		_fresh = FRESH * (smoothstep(0.0, LAID, into) if back == 0 else smoothstep(1.0, 0.0, (into - slot) / MELTS))
		break
	return _fresh


## How stiff the infected are with frost at a place in the scene, 0 to 1. Nothing keeps them warm, but
## the frost does not reach under the ground.
static func stiffness(at: Vector3) -> float:
	var zone: Node3D = _zone.get_ref() if _zone else null
	if zone == null or not zone.is_inside_tree():
		return 0.0
	var spot := zone.to_local(at)
	var air := temperature(spot.x, spot.z)
	return smoothstep(STIFF_FROM, STIFF_FULL, air) if air < STIFF_FROM and not zone.is_underground(spot) else 0.0


## How much of whatever falls at this temperature is snow, 0 to 1.
static func frost_from(celsius: float) -> float:
	return smoothstep(FREEZES + 1.5, FREEZES - 1.5, celsius)


## A storm where it freezes is a blizzard: 0 to 1 at a world place, now.
static func blizzard_at(x: float, z: float) -> float:
	var air: WorldAtmosphere = _air.get_ref() if _air else null
	if air == null or air.climate == null:
		return 0.0
	var storm := air.climate.part(WorldWeather.Part.STORM)
	return storm * frost_from(temperature(x, z)) if storm > 0.01 else 0.0


## The share of their sight that a blizzard leaves the infected and the raiders at a place in the scene.
static func sight_left(at: Vector3) -> float:
	var air: WorldAtmosphere = _air.get_ref() if _air else null
	var zone: Node3D = _zone.get_ref() if _zone else null
	if zone == null or air == null or air.climate == null or air.climate.part(WorldWeather.Part.STORM) <= 0.01 or not zone.is_inside_tree():
		return 1.0
	var spot := zone.to_local(at)
	return 1.0 - BLIZZARD_BLINDS * blizzard_at(spot.x, spot.z)


# Words

static func fahrenheit() -> bool:
	return OS.get_locale().get_slice(".", 0).ends_with("_US")


static func words(celsius: float) -> String:
	return "%d°F" % roundi(celsius * 1.8 + 32.0) if fahrenheit() else "%d°C" % roundi(celsius)
