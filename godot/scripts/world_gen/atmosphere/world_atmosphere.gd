class_name WorldAtmosphere
extends Node3D
## The open world's day and night: one clock that places the sun and the moon and paints the
## sky, the light and the distance haze, with the RegionalWeather mixed in.
##
##   var atmosphere := WorldAtmosphere.new()
##   add_child(atmosphere)
##   atmosphere.setup(field)
##   atmosphere.sync_clock(server_seconds)      # now and then
##   atmosphere.set_focus(world_x, world_z)     # every frame
##
## Everyone with the same server clock has the same hour. A dedicated server can run it too:
## without a display it keeps the time and the weather and makes no light, sky or particle.
##
## Lamps can follow get_light_trigger_factor(), or switch on phase_changed / night_changed.

const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")

signal phase_changed(phase: Phase)
## True when full night begins, false at the first light of dawn.
signal night_changed(night: bool)

enum Phase { NIGHT, DAWN, MIDDAY, GOLDEN_HOUR, DUSK }

const DAY_HOURS := 24.0
const SUNRISE := 6.0
## How far the orbit leans south, so noon is 55 degrees high and still has shadows.
const LEAN := deg_to_rad(35.0)
## The orbit is turned so the sun goes down behind the Rocky Mountains, not beside them.
const TURN := deg_to_rad(-28.0)

## Elevations in degrees that divide the day.
const LOW_SUN := 18.0
const NIGHT_SUN := -12.0
const LAMPS_FROM := 2.0
## The land takes on its full daylight colours here, starting where the lamps go out.
const FULL_DAY := 14.0

## Each split draws every caster in it once more, so the sun's shadows are the dearest thing in
## the world. They end where they could no longer be made out, and near and far share two splits.
const SHADOW_REACH := 96.0
const NEAR_SPLIT := 0.27  # Shadows within 26 metres are the fine ones.
## The lowest the light may lie, as the height of its direction: 7.5 degrees. Any lower and
## long shadows are cut off where they leave a shadow split.
const LOWEST_LIGHT := 0.13

## The day's paint by the hour. Between two rows everything is mixed.
## hour, zenith, middle, horizon, glow, light, light energy, ambient, ambient energy
## From the 17.4 to the 6.2 row is dusk, night and dawn. Retouch the day only between those two.
## Night stays moonlit and blue, with a darker zenith so sodium lamps and flares read as pools.
const PAINT: Array[Array] = [
	[0.0, Color("070d38"), Color("122458"), Color("2c549c"), Color("3e68b4"), Color("a8c6ff"), 0.46, Color("6e90ea"), 0.40],
	[4.5, Color("091240"), Color("16285c"), Color("345898"), Color("4a62a8"), Color("a8c6ff"), 0.44, Color("6e90ea"), 0.40],
	[5.3, Color("24409a"), Color("7a68c0"), Color("ee8fa0"), Color("ff8f70"), Color("cdb4ea"), 0.26, Color("9f9ce0"), 0.47],
	[6.2, Color("2f68c8"), Color("c79cd0"), Color("ffb08c"), Color("ffa84e"), Color("ffa672"), 0.80, Color("b0a4e0"), 0.44],
	[7.4, Color("1a68d2"), Color("6cacf0"), Color("ffd2a0"), Color("ffd07a"), Color("ffd294"), 0.92, Color("b2bee6"), 0.44],
	[9.0, Color("105cd0"), Color("3c98f0"), Color("a6dcfa"), Color("fff0c0"), Color("ffeac2"), 0.90, Color("bccce4"), 0.44],
	[12.0, Color("0a54cc"), Color("2c8cee"), Color("98d6fb"), Color("fff2cc"), Color("fff0d0"), 0.88, Color("bccde4"), 0.44],
	[15.2, Color("105cd0"), Color("3c96ee"), Color("aedcf6"), Color("ffe8b0"), Color("ffe6b6"), 0.91, Color("bccce4"), 0.44],
	[16.6, Color("2468cc"), Color("8caee8"), Color("ffd08e"), Color("ffc04e"), Color("ffc26c"), 1.00, Color("b6b2e0"), 0.45],
	[17.4, Color("2c55b8"), Color("d088b4"), Color("ff9f62"), Color("ffa030"), Color("ff983e"), 1.08, Color("ac9ee2"), 0.50],
	[18.1, Color("2c3f98"), Color("a25ca8"), Color("ff7862"), Color("ff6a3c"), Color("ff7c4c"), 0.56, Color("a296e0"), 0.50],
	[18.8, Color("121c62"), Color("3c3488"), Color("9a5494"), Color("e05862"), Color("9aa4f2"), 0.32, Color("8490e0"), 0.42],
	[19.6, Color("091240"), Color("16285c"), Color("345898"), Color("4a62a8"), Color("a8c6ff"), 0.44, Color("6e90ea"), 0.40],
	[24.0, Color("070d38"), Color("122458"), Color("2c549c"), Color("3e68b4"), Color("a8c6ff"), 0.46, Color("6e90ea"), 0.40],
]
## How the haze thickens with distance. Lower comes on sooner.
const HAZE_CURVE := 1.1
const DAY_HAZE_CURVE := 0.88
const OVERCAST_DAY := Color("6c8cae")
const OVERCAST_NIGHT := Color("1a325c")


## Everything needed to paint one moment.
class Look:
	var zenith: Color
	var middle: Color
	var horizon: Color
	var glow: Color
	var light: Color
	var light_energy: float
	var ambient: Color
	var ambient_energy: float
	var cloud_lit: Color
	var cloud_shade: Color
	## What the air between here and the mountains turns them.
	var haze: Color
	## How much light grazes the sides that face the sun or moon, even in a long shadow.
	var rim_energy: float
	## From the ground towards whichever of the sun and the moon is up.
	var light_way: Vector3


## Real seconds in one game day.
var day_length_seconds := 2880.0:
	set(value):
		var hour := time_of_day
		day_length_seconds = maxf(value, 1.0)
		_seconds = _seconds_for(hour)
## Hold the clock still. The weather keeps moving.
var paused := false
var time_of_day: float:
	get:
		return compute_time_of_day_from_clock(_seconds, day_length_seconds)
	set(value):
		set_time_of_day(value)
var weather: RegionalWeather
## The passing weather over all of it: rain, storms and fog. See world_weather.gd.
var climate: WorldWeather
## The scene's own light and environment; null without a display.
var key_light: DirectionalLight3D
## A faint, shadowless second light that lies flat, for a tinted edge at low sun and by moon.
var rim_light: DirectionalLight3D
var environment: Environment

var _seconds := 0.0
var _spell_seconds := 0.0  # The weather's clock, which a changed hour does not touch.
var _phase := Phase.NIGHT
var _sky: ShaderMaterial
var _cloud_drift := Vector2.ZERO
var _daylit: Array[ShaderMaterial] = []
## From 0 in the open to 1 deep underground, where no daylight reaches.
var shade := 0.0


func _init() -> void:
	set_time_of_day(9.0)


func setup(field: WorldField, state_only := false) -> void:
	var draws := not state_only and DisplayServer.get_name() != "headless"
	weather = RegionalWeather.new()
	weather.name = "RegionalWeather"
	add_child(weather)
	weather.setup(field, draws)
	climate = WorldWeather.new()
	climate.name = "WorldWeather"
	add_child(climate)
	weather.climate = climate
	if draws:
		add_child(StormAudio.new(climate, weather))
		_make_light()
		_paint(0.0)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if not paused:
		_seconds += delta
	_spell_seconds += delta
	_announce()
	if weather:
		weather.advance(delta, _spell_seconds)
		climate.advance(delta, _spell_seconds, weather)
	if key_light:
		_paint(delta)


## Keep the `day` of a material with the sun: the land and what grows on it.
func add_daylit(paint: ShaderMaterial) -> void:
	if paint and paint not in _daylit:
		_daylit.append(paint)


# The clock

## Follow the server: its clock alone decides the hour and the passing weather.
func sync_clock(server_seconds: float) -> void:
	_seconds = server_seconds
	_spell_seconds = server_seconds
	_announce()


## Jump to an hour. The next sync_clock() goes back to the server's.
func set_time_of_day(hour: float) -> void:
	_seconds = _seconds_for(hour)
	_announce()


func set_focus(world_x: float, world_z: float) -> void:
	weather.set_focus(world_x, world_z)


## Finish every ease now: a spawn, a long jump or a photo.
func snap() -> void:
	weather.snap(_spell_seconds)
	climate.snap(_spell_seconds, weather)
	if key_light:
		_paint(0.0)


## Full night, from about an hour after sunset to an hour before sunrise.
func is_night() -> bool:
	return _phase == Phase.NIGHT


func get_phase() -> Phase:
	return _phase


## 0 by day, 1 at full night, and a smooth ramp through dusk and dawn.
func get_light_trigger_factor() -> float:
	return light_trigger_at(time_of_day)


func get_time_string() -> String:
	return time_string_at(time_of_day)


# Pure answers, the same on every machine

static func compute_time_of_day_from_clock(server_seconds: float, day_length_seconds: float) -> float:
	if day_length_seconds <= 0.0 or not is_finite(server_seconds):
		return 0.0
	var hour := fposmod(server_seconds, day_length_seconds) / day_length_seconds * DAY_HOURS
	return hour if hour < DAY_HOURS else 0.0


static func time_string_at(hour: float) -> String:
	# The nudge keeps 06:30 from reading 06:29 after a trip through the clock.
	var minutes := floori(fposmod(hour, DAY_HOURS) * 60.0 + 0.0001) % 1440
	return "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]


## From the ground towards the sun. North is -z.
static func sun_direction(hour: float) -> Vector3:
	return _orbit((hour - SUNRISE) / DAY_HOURS * TAU)


## The moon is always full and half a day behind the sun, so exactly one of them is up.
static func moon_direction(hour: float) -> Vector3:
	return _orbit((hour - SUNRISE) / DAY_HOURS * TAU + PI)


static func _orbit(angle: float) -> Vector3:
	var up := sin(angle)
	# Below the horizon the lean is mirrored, so both of them always cross the south.
	return Vector3(cos(angle), up * cos(LEAN), absf(up) * sin(LEAN)).rotated(Vector3.UP, TURN)


## Degrees above the horizon.
static func sun_elevation(hour: float) -> float:
	return rad_to_deg(asin(clampf(sin((hour - SUNRISE) / DAY_HOURS * TAU) * cos(LEAN), -1.0, 1.0)))


static func phase_at(hour: float) -> Phase:
	var elevation := sun_elevation(hour)
	var night_sun: float = Weekly.night_sun_limit(NIGHT_SUN)
	if elevation <= night_sun:
		return Phase.NIGHT
	if elevation >= LOW_SUN:
		return Phase.MIDDAY
	if fposmod(hour, DAY_HOURS) < 12.0:
		return Phase.DAWN
	return Phase.GOLDEN_HOUR if elevation > 0.0 else Phase.DUSK


static func light_trigger_at(hour: float) -> float:
	return 1.0 - smoothstep(NIGHT_SUN, LAMPS_FROM, sun_elevation(hour))


## 0 from sunset to sunrise, 1 once the sun is well up. Never above 0 while any lamp is on.
static func daylight_at(hour: float) -> float:
	return smoothstep(LAMPS_FROM, FULL_DAY, sun_elevation(hour))


## The paint for an hour under a sky this grey and air this warm, each 0 to 1.
static func look_at_hour(hour: float, gloom := 0.0, warmth := 0.0) -> Look:
	hour = fposmod(hour, DAY_HOURS)
	var row := 1
	while row < PAINT.size() - 1 and PAINT[row][0] <= hour:
		row += 1
	var a := PAINT[row - 1]
	var b := PAINT[row]
	var part := smoothstep(0.0, 1.0, inverse_lerp(a[0], b[0], hour))
	var look := Look.new()
	look.zenith = (a[1] as Color).lerp(b[1], part)
	look.middle = (a[2] as Color).lerp(b[2], part)
	look.horizon = (a[3] as Color).lerp(b[3], part)
	look.glow = (a[4] as Color).lerp(b[4], part)
	look.light = (a[5] as Color).lerp(b[5], part)
	look.light_energy = lerpf(a[6], b[6], part)
	look.ambient = (a[7] as Color).lerp(b[7], part)
	look.ambient_energy = lerpf(a[8], b[8], part)
	var dark := light_trigger_at(hour)
	# The sun hands over to the moon right at the horizon, while neither gives any light.
	var elevation := sun_elevation(hour)
	look.light_energy *= smoothstep(0.0, 5.0, absf(elevation))
	look.light_way = sun_direction(hour) if elevation >= 0.0 else moon_direction(hour)
	var low := 1.0 - smoothstep(9.0, 24.0, elevation)
	# Dry desert air: a golden horizon under the same blue, and plain moonlight at night.
	warmth *= 1.0 - 0.85 * dark
	look.horizon = look.horizon.lerp(look.horizon * Color(1.06, 0.89, 0.70), warmth)
	look.middle = look.middle.lerp(look.middle * Color(1.05, 0.97, 0.90), warmth)
	look.light = look.light.lerp(look.light * Color(1.0, 0.95, 0.85), warmth)
	look.cloud_lit = Color.WHITE.lerp(look.light, 0.55).lerp(look.middle.lightened(0.26), dark)
	# Undersides see the sky instead of the sun, so they are cool while the edges are warm.
	look.cloud_shade = look.ambient.lerp(look.middle, 0.35).lerp(look.cloud_lit, 0.22).lerp(look.middle.lightened(0.10), dark)
	look.rim_energy = look.light_energy * low * lerpf(0.20, 0.28, dark)
	# Overcast pulls the whole sky together and takes the sun away, not the visibility.
	var grey := OVERCAST_DAY.lerp(OVERCAST_NIGHT, dark)
	grey = grey.lerp(look.horizon, 0.18)
	# A low sun turns the cloud violet, because grey over amber is only mud.
	grey = grey.lerp(look.ambient, 0.6 * low * (1.0 - dark))
	look.zenith = look.zenith.lerp(grey.darkened(0.22), gloom)
	look.middle = look.middle.lerp(grey.darkened(0.08), gloom)
	look.horizon = look.horizon.lerp(grey.lightened(0.14), gloom)
	look.cloud_lit = look.cloud_lit.lerp(grey.lightened(0.10), gloom)
	look.cloud_shade = look.cloud_shade.lerp(grey.darkened(0.20), gloom)
	look.light = look.light.lerp(grey.lightened(0.5), gloom * 0.7)
	look.light_energy *= 1.0 - 0.72 * gloom
	look.ambient = look.ambient.lerp(grey.lightened(0.25), gloom * 0.6)
	look.ambient_energy *= 1.0 - 0.10 * gloom
	look.rim_energy *= 1.0 - gloom
	# A little bluer than the horizon, so a far ridge still stands out against the sky.
	# At night the haze leans further into the middle band, keeping moonlit silhouettes.
	look.haze = look.horizon.lerp(look.middle, lerpf(0.22, 0.34, dark))
	var night_dark: float = Weekly.night_dark_scale()
	if night_dark < 0.999 and dark > 0.55:
		look.light_energy *= night_dark
		look.ambient_energy *= night_dark
		look.rim_energy *= night_dark
	return look


func _seconds_for(hour: float) -> float:
	return fposmod(hour, DAY_HOURS) / DAY_HOURS * day_length_seconds


func _announce() -> void:
	var next := phase_at(time_of_day)
	if next == _phase:
		return
	var was_night := is_night()
	_phase = next
	phase_changed.emit(next)
	if is_night() != was_night:
		night_changed.emit(is_night())


# Painting. Never reached without a display.

func _make_light() -> void:
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://scripts/world_gen/atmosphere/dynamic_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky
	# Nothing is lit by the sky's cube map, so keep it tiny and spread over frames.
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	WorldGrade.apply(environment)
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_energy = 1.0
	environment.fog_sky_affect = 0.0
	environment.fog_density = 1.0
	environment.fog_depth_curve = HAZE_CURVE
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	# One light with shadows is enough: the sun and the moon are never up together.
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = SHADOW_REACH
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key_light.directional_shadow_split_1 = NEAR_SPLIT
	add_child(key_light)
	rim_light = DirectionalLight3D.new()
	rim_light.name = "RimLight"
	rim_light.shadow_enabled = false
	rim_light.light_specular = 0.0
	add_child(rim_light)


func _paint(delta: float) -> void:
	var hour := time_of_day
	var gloom := weather.part(RegionalWeather.Part.GLOOM)
	var look := look_at_hour(hour, gloom, weather.part(RegionalWeather.Part.WARMTH))
	var dark := light_trigger_at(hour)
	# Under a grey sky the land keeps more of its paler colours, because the light is gone already.
	var day := daylight_at(hour) * (1.0 - 0.6 * gloom)
	for paint in _daylit:
		paint.set_shader_parameter("day", day)
	climate.tint(look, dark)
	# Shadows stop growing just above the horizon, where the light is almost gone anyway.
	var way := look.light_way
	way.y = maxf(way.y, LOWEST_LIGHT)
	key_light.basis = Basis.looking_at(-way, Vector3.UP)
	key_light.light_color = look.light
	key_light.light_energy = look.light_energy
	way.y = LOWEST_LIGHT
	rim_light.basis = Basis.looking_at(-way, Vector3.UP)
	rim_light.light_color = look.light
	rim_light.light_energy = look.rim_energy
	rim_light.light_specular = 0.0
	rim_light.visible = look.rim_energy > 0.004
	environment.ambient_light_color = look.ambient
	environment.ambient_light_energy = look.ambient_energy
	environment.fog_light_color = look.haze
	# By day the air already shows at middle distance, so the land steps back towards the horizon.
	environment.fog_depth_curve = lerpf(HAZE_CURVE, DAY_HAZE_CURVE, daylight_at(hour))
	# Only thick fog and storms cover the sky as well. Elsewhere the haze stops at the horizon.
	environment.fog_sky_affect = 0.9 * climate.fog_intensity
	environment.tonemap_exposure = lerpf(WorldGrade.EXPOSURE, WorldGrade.NIGHT_EXPOSURE, dark)
	environment.tonemap_agx_contrast = lerpf(WorldGrade.CONTRAST, WorldGrade.NIGHT_CONTRAST, dark)
	var rich := lerpf(WorldGrade.LOW_SUN_SATURATION, WorldGrade.DAY_SATURATION, daylight_at(hour))
	environment.adjustment_saturation = lerpf(rich, WorldGrade.NIGHT_SATURATION, dark) \
		* (1.0 - 0.12 * maxf(climate.storm_intensity, climate.fog_intensity))
	# The haze takes the light's own colour towards the sun, most of all when it is low.
	# Moonlight keeps a faint scatter so distant shapes stay in the air instead of vanishing.
	var scatter := lerpf(0.05, 0.22, 1.0 - smoothstep(6.0, 24.0, absf(sun_elevation(hour))))
	environment.fog_sun_scatter = maxf(scatter, 0.08 * dark) * (1.0 - gloom)
	environment.fog_depth_begin = weather.part(RegionalWeather.Part.HAZE_BEGIN)
	environment.fog_depth_end = weather.part(RegionalWeather.Part.HAZE_END)
	var wind := weather.wind()
	_cloud_drift += Vector2(wind.x, wind.z) * delta * -0.0011
	_sky.set_shader_parameter("zenith", WorldGrade.hot(look.zenith, 0.92))
	_sky.set_shader_parameter("middle", look.middle)
	_sky.set_shader_parameter("horizon", look.horizon)
	_sky.set_shader_parameter("ground", look.horizon.darkened(0.25))
	_sky.set_shader_parameter("glow", look.glow)
	_sky.set_shader_parameter("sun_paint", Color.WHITE.lerp(look.light, 0.18))
	# The tone mapper takes a little off plain white, so sunlit cloud starts above it.
	_sky.set_shader_parameter("cloud_lit", WorldGrade.hot(look.cloud_lit, lerpf(1.12, 1.0, dark) + 0.05 * day))
	_sky.set_shader_parameter("cloud_shade", look.cloud_shade)
	_sky.set_shader_parameter("sun_way", sun_direction(hour))
	_sky.set_shader_parameter("moon_way", moon_direction(hour))
	_sky.set_shader_parameter("glow_power", 1.0 - smoothstep(0.0, 1.0, dark))
	_sky.set_shader_parameter("low_sun", 1.0 - smoothstep(6.0, 26.0, absf(sun_elevation(hour))))
	# Which side of the clouds is lit. The sun and moon are opposite, so this goes through
	# nothing at dusk instead of jumping.
	var lit_from := sun_direction(hour).lerp(moon_direction(hour), dark)
	_sky.set_shader_parameter("cloud_light", Vector2(lit_from.x, lit_from.z) * 0.17)
	_sky.set_shader_parameter("stars", smoothstep(0.35, 1.0, dark))
	_sky.set_shader_parameter("star_turn", Basis(Vector3(0.0, sin(LEAN), -cos(LEAN)), hour / DAY_HOURS * TAU))
	_sky.set_shader_parameter("cover", weather.part(RegionalWeather.Part.CLOUD))
	_sky.set_shader_parameter("gloom", gloom)
	_sky.set_shader_parameter("mist", weather.part(RegionalWeather.Part.MIST))
	_sky.set_shader_parameter("cloud_drift", _cloud_drift)
	var flash := _paint_flash(look, dark)
	climate._paint_roads(look.horizon.lerp(WorldWeather.FLASH_TINT, 0.6 * flash))
	_paint_shade()
	weather.paint(delta, look.horizon.lerp(Color.WHITE, maxf(lerpf(0.7, 0.35, dark), 0.8 * flash)))


## Under the ground neither the sky nor the haze gives any light.
func _paint_shade() -> void:
	var open := 1.0 - clampf(shade, 0.0, 1.0)
	environment.fog_light_energy = open
	weather.open = open
	if shade <= 0.0:
		return
	environment.ambient_light_energy *= lerpf(0.045, 1.0, open)
	key_light.light_energy *= open
	rim_light.light_energy *= open


## Lightning borrows the rim light, which a storm has no other use for. By day there is less to
## light up. Returns how bright it is.
func _paint_flash(look: Look, dark: float) -> float:
	var flash := climate.flash_intensity * lerpf(0.4, 1.0, dark)
	_sky.set_shader_parameter("flash", flash)
	if flash <= 0.002:
		return 0.0
	_sky.set_shader_parameter("flash_way", climate.flash_way)
	_sky.set_shader_parameter("flash_seed", float(climate.strikes % 97))
	rim_light.basis = Basis.looking_at(-(climate.flash_way + Vector3.UP * 0.5), Vector3.UP)
	rim_light.light_color = look.light.lerp(WorldWeather.FLASH_TINT, clampf(flash * 4.0, 0.0, 1.0))
	rim_light.light_energy = look.rim_energy + 1.5 * flash
	rim_light.light_specular = 1.0
	rim_light.visible = true
	environment.ambient_light_color = look.ambient.lerp(WorldWeather.FLASH_TINT, 0.6 * flash)
	environment.ambient_light_energy = look.ambient_energy + 0.35 * flash
	environment.fog_light_color = look.haze.lerp(WorldWeather.FLASH_TINT, 0.35 * flash)
	return flash
