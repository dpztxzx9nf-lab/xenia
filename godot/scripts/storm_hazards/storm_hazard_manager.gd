class_name StormHazardManager
extends Node3D
## Extreme storm hazards for the open world: rolling coastal fog, squalls, and physical
## lightning with a fair warning.
##
## It has no timetable of its own. What passes over is WorldWeather's, the same for everybody: its
## thunderstorm brings the lightning, its mist rolls the banks in from the sea, and a shower on the
## coast is a squall. Over frozen land that storm is a blizzard, and none of this is in it.
##
##   add_child(StormHazardManager.boot(world, zone, player))

signal state_changed(state: State)
signal lightning_struck(world_pos: Vector3, hit_node: Node)

enum State { CLEAR, COASTAL_FOG, RAIN_SQUALL, EXTREME_STORM }

const NAMES: Array[String] = ["Clear", "Coastal Fog", "Rain Squall", "Extreme Storm"]
const EASE := 6.0
const LOOK_EVERY := 1.0
const BANK_COUNT := 3
const BANK_RADIUS := 260.0
const BANK_DRIFT := 12.0
const COAST_Z := 5200.0
const INLAND_Z := -1800.0
const STRIKE_EVERY := 7.5
const STRIKE_FRONT := 4.2  # Storm Front shortens the wait.
const HIT_SCAN := 90.0
const TOGETHER := 140.0  # Players this near to each other have the same lightning.
const FOG_CLEAR_END := 9000.0
const FOG_BANK_END := 34.0  # Headlights reach 46–78 m, so lamps still cut a lane.
const THUNDER_HOLD := 2.4

## Wind gusts in metres a second, fog 0 to 1, rain 0 to 1, storm 0 to 1.
const WIND: Array[float] = [2.4, 5.2, 11.0, 18.5]
const FOG: Array[float] = [0.04, 0.62, 0.28, 0.44]
const RAIN: Array[float] = [0.0, 0.08, 0.72, 1.0]
const STORM: Array[float] = [0.0, 0.05, 0.35, 1.0]
const HAZE_END: Array[float] = [9000.0, 180.0, 420.0, 260.0]

## Other systems can pin this, e.g. "Storm Front". Empty follows the live lookup.
static var weekly_modifier := ""

var host: Node
var zone: Node3D
var player: Node3D
var draws := true
var state: State = State.CLEAR
var target_state: State = State.CLEAR
var transition := 1.0
var forced := false
var wind_gust := WIND[0]
var fog_density := FOG[0]
var rain_amount := 0.0
var storm_amount := 0.0
var visibility_radius := HAZE_END[0]
var fog_factor := 0.0
var banks: Array[CoastalFogBank] = []
var live_strike: LightningStrike
var strikes := 0
var audio: StormHazardAudio
var environment: Environment

var _from_wind := WIND[0]
var _from_fog := FOG[0]
var _from_rain := 0.0
var _from_storm := 0.0
var _from_haze := HAZE_END[0]
var _ease_time := EASE
var _clock := 0.0
var _look := 0.0
var _strike_wait := STRIKE_EVERY
var _thunder_left := 0.0
var _gust_age := 0.0
var _climate: WorldWeather
var _atmosphere: WorldAtmosphere
var _saved_fog_end := -1.0
var _saved_fog_begin := -1.0
var _saved_fog_density := -1.0
var _saved_sky := -1.0


static func boot(world: Node, ground: Node3D, who: Node3D) -> StormHazardManager:
	var made := StormHazardManager.new()
	made.setup(world, ground, who)
	return made


func setup(world: Node, ground: Node3D, who: Node3D) -> void:
	name = "StormHazards"
	host = world
	zone = ground
	player = who
	draws = DisplayServer.get_name() != "headless"
	# Mix and lift the climate before WorldAtmosphere measures and paints.
	process_priority = -20


func _ready() -> void:
	add_to_group(&"storm_hazards")
	audio = StormHazardAudio.new()
	add_child(audio)
	_bind_world()
	_spawn_banks()
	_apply_profile(true)


func _exit_tree() -> void:
	_restore_fog()
	_clear_climate()
	if _thunder_left > 0.0:
		WorldStimuli.thunder = 0.0


func _process(delta: float) -> void:
	_step(delta)
	# Fog banks close the view after the atmosphere has painted this frame.
	call_deferred("_after_weather", delta)


func advance(delta: float) -> void:
	_step(delta)
	_after_weather(delta)


## The floating origin moved. Cached strike and bank places have to follow.
func shift_world(by: Vector3) -> void:
	global_position += by
	if live_strike and is_instance_valid(live_strike):
		live_strike.shift_world(by)


func force_state(wanted: State, seconds := EASE) -> void:
	forced = true
	_head_for(wanted, seconds)


func release() -> void:
	forced = false


func state_name(which: State = state) -> String:
	return NAMES[which]


func fog_factor_at(at: Vector3) -> float:
	var thick := 0.0
	for bank in banks:
		if is_instance_valid(bank):
			thick = maxf(thick, bank.fog_factor_at(at))
	return clampf(thick, 0.0, 1.0)


func spawn_bank(at: Vector3, reach := BANK_RADIUS, thick := 1.0) -> CoastalFogBank:
	var bank := CoastalFogBank.new()
	add_child(bank)
	bank.setup(at, reach, thick, BANK_DRIFT, draws)
	banks.append(bank)
	return bank


## Lightning that the game of somebody beside this player has chosen the place of. That game also
## sees to what it sets alight.
func strike_too(at: Vector3) -> void:
	if storm_amount < 0.3 or is_instance_valid(live_strike) and live_strike.phase != LightningStrike.Phase.DONE:
		return
	strike_at(at, null, false)


## Of players who stand together, the one with the lowest number has the say.
func _follows_another() -> bool:
	var friends: Variant = host.get("remotes") if host else null
	if player == null or not friends is Dictionary or not Net.is_online():
		return false
	for id: int in friends:
		var friend: Variant = friends[id]
		if id < Net.local_id and is_instance_valid(friend) and friend.got_state and friend.global_position.distance_to(player.global_position) < TOGETHER:
			return true
	return false


func strike_at(at: Vector3, extra: Node3D = null, own := true) -> LightningStrike:
	if live_strike and is_instance_valid(live_strike) and live_strike.phase != LightningStrike.Phase.DONE:
		live_strike.queue_free()
	var bolt := LightningStrike.new()
	add_child(bolt)
	var hear := player.global_position if player else at
	bolt.setup(at, draws, audio, hear)
	if player:
		bolt.watch(player)
	if extra:
		bolt.watch(extra)
	bolt.lightning_struck.connect(_on_struck.bind(own))
	bolt.begin()
	live_strike = bolt
	strikes += 1
	_strike_wait = _strike_gap()
	return bolt


func weekly_name() -> String:
	if weekly_modifier != "":
		return weekly_modifier
	if WeeklyModifiers.storm_boost():
		return "Storm Front"
	if host:
		var pinned: Variant = host.get("weekly_modifier")
		if pinned is String and String(pinned) != "":
			return String(pinned)
	return String(WeeklyModifiers.title_now()).capitalize()


func storm_front() -> bool:
	return weekly_modifier == "Storm Front" or weekly_modifier == "storm_front" or WeeklyModifiers.storm_boost()


func _step(delta: float) -> void:
	_clock += delta
	_gust_age += delta
	_look -= delta
	if not forced and _look <= 0.0:
		_look = LOOK_EVERY
		var wanted := _by_the_weather()
		if wanted != target_state:
			_head_for(wanted, EASE)
	if transition < 1.0:
		transition = minf(transition + delta / maxf(_ease_time, 0.001), 1.0)
	_mix()
	_tick_banks(delta)
	_tick_strikes(delta)
	_sample_fog()
	_feed_climate()


func _after_weather(delta: float = 0.0) -> void:
	# Climate measurement replaces WorldStimuli.thunder, so the physical clap is published after it.
	_tick_thunder(delta)
	_overlay_world()


func _bind_world() -> void:
	if zone and zone.get("atmosphere"):
		_atmosphere = zone.atmosphere
		_climate = _atmosphere.climate if _atmosphere else null
		if _atmosphere:
			environment = _atmosphere.environment
	if environment == null and is_inside_tree():
		var world := get_viewport().world_3d if get_viewport() else null
		if world:
			environment = world.environment


func _spawn_banks() -> void:
	if not banks.is_empty():
		return
	for i in BANK_COUNT:
		var at := Vector3(-400.0 + float(i) * 420.0, 2.0, COAST_Z - float(i) * 80.0)
		if zone:
			at.y = _ground_y(at.x, at.z) + 2.0
			at = _to_scene(at)
		spawn_bank(at, BANK_RADIUS, 0.95)


func _head_for(wanted: State, seconds: float) -> void:
	target_state = wanted
	_from_wind = wind_gust
	_from_fog = fog_density
	_from_rain = rain_amount
	_from_storm = storm_amount
	_from_haze = visibility_radius
	_ease_time = seconds
	transition = 0.0 if seconds > 0.0 else 1.0
	if seconds <= 0.0:
		_mix()


func _mix() -> void:
	var share := smoothstep(0.0, 1.0, transition)
	var surge := 1.0
	if target_state == State.EXTREME_STORM or state == State.EXTREME_STORM:
		surge = 1.0 + 0.22 * absf(sin(_gust_age * 1.7))
	wind_gust = lerpf(_from_wind, WIND[target_state], share) * surge
	fog_density = lerpf(_from_fog, FOG[target_state], share)
	rain_amount = lerpf(_from_rain, RAIN[target_state], share)
	storm_amount = lerpf(_from_storm, STORM[target_state], share)
	visibility_radius = lerpf(_from_haze, HAZE_END[target_state], share)
	if transition >= 1.0 and state != target_state:
		state = target_state
		state_changed.emit(state)
	elif transition >= 1.0:
		state = target_state


func _apply_profile(now: bool) -> void:
	_head_for(state, 0.0 if now else EASE)


func _by_the_weather() -> State:
	_bind_world()
	if _climate == null or _climate.blizzard_intensity > 0.1:
		return State.CLEAR
	match _climate.target_state:
		WorldWeather.State.THUNDERSTORM:
			return State.EXTREME_STORM
		WorldWeather.State.MIST:
			return State.COASTAL_FOG if _on_coast() else State.CLEAR
	if _atmosphere and _atmosphere.weather and _on_coast() \
			and _atmosphere.weather._now[RegionalWeather.Part.RAIN] > 0.5 and _atmosphere.weather._frost < 0.5:
		return State.RAIN_SQUALL
	return State.CLEAR


func _tick_banks(delta: float) -> void:
	var want := state == State.COASTAL_FOG or target_state == State.COASTAL_FOG \
		or state == State.EXTREME_STORM or fog_density > 0.3
	for i in range(banks.size() - 1, -1, -1):
		var bank := banks[i]
		if not is_instance_valid(bank):
			banks.remove_at(i)
			continue
		bank.set_process(false)
		if want:
			bank.advance(delta * (1.15 if storm_front() else 1.0))
		var inland := INLAND_Z
		if zone:
			inland = _to_scene(Vector3(0.0, 0.0, INLAND_Z)).z
		if bank.spent(inland):
			var recycled := Vector3(bank.global_position.x, bank.global_position.y, COAST_Z)
			if zone:
				var world := _world_of(bank.global_position)
				recycled = _to_scene(Vector3(world.x, world.y, COAST_Z))
			bank.global_position = recycled
	if want and banks.size() < BANK_COUNT:
		_spawn_banks()


func _tick_strikes(delta: float) -> void:
	if live_strike and is_instance_valid(live_strike):
		live_strike.set_physics_process(false)
		live_strike.listener = player.global_position if player else live_strike.world_pos
		live_strike.advance(delta)
	if state != State.EXTREME_STORM and target_state != State.EXTREME_STORM:
		return
	if storm_amount < 0.55:
		return
	_strike_wait -= delta
	if _strike_wait > 0.0:
		return
	if live_strike and is_instance_valid(live_strike) and live_strike.phase != LightningStrike.Phase.DONE:
		return
	# If nothing is heard from them for long, this game goes on by itself.
	if _strike_wait > -_strike_gap() and _follows_another():
		return
	var at := _pick_strike()
	strike_at(at)
	if host and host.get("throwables") and host.throwables.has_method("tell_of_bolt"):
		host.throwables.tell_of_bolt(at)


func _tick_thunder(delta: float) -> void:
	if live_strike and is_instance_valid(live_strike) and live_strike.thunder_fired:
		_thunder_left = THUNDER_HOLD
	if _thunder_left > 0.0:
		_thunder_left = maxf(_thunder_left - delta, 0.0)
		WorldStimuli.thunder = maxf(WorldStimuli.thunder, 0.85 * (_thunder_left / THUNDER_HOLD))


func _sample_fog() -> void:
	var at := player.global_position if player else global_position
	fog_factor = fog_factor_at(at)
	if fog_factor > 0.0:
		visibility_radius = lerpf(visibility_radius, FOG_BANK_END, fog_factor)


func _feed_climate() -> void:
	_bind_world()
	if _climate == null:
		return
	var thick := maxf(fog_density, fog_factor)
	var haze := visibility_radius
	if fog_factor > 0.0:
		haze = lerpf(haze, FOG_BANK_END, fog_factor)
	_climate.set_hazard_weather(rain_amount, thick, storm_amount, wind_gust, haze)


func _clear_climate() -> void:
	if _climate:
		_climate.set_hazard_weather(0.0, 0.0, 0.0, 0.0, FOG_CLEAR_END)


func _overlay_world() -> void:
	_bind_world()
	if _climate:
		_climate.rain_intensity = maxf(_climate.rain_intensity, rain_amount)
		_climate.storm_intensity = maxf(_climate.storm_intensity, storm_amount)
		_climate.fog_intensity = maxf(_climate.fog_intensity, fog_density * 0.85 + fog_factor * 0.15)
		_climate.sight_scale = minf(_climate.sight_scale, lerpf(1.0, 0.42, fog_factor))
	if environment == null:
		return
	if _saved_fog_end < 0.0:
		_saved_fog_end = environment.fog_depth_end
		_saved_fog_begin = environment.fog_depth_begin
		_saved_fog_density = environment.fog_density
		_saved_sky = environment.fog_sky_affect
	var thick := fog_factor
	if fog_density > 0.2:
		thick = maxf(thick, fog_density * 0.28)
	if storm_amount > 0.4:
		thick = maxf(thick, 0.22 * storm_amount)
	if thick <= 0.04 and storm_amount < 0.2:
		_restore_fog()
		return
	environment.fog_enabled = true
	environment.fog_density = lerpf(maxf(_saved_fog_density, 0.001), 1.0, thick)
	var open_end := environment.fog_depth_end if _saved_fog_end < 0.0 else maxf(environment.fog_depth_end, _saved_fog_end)
	environment.fog_depth_end = lerpf(open_end, FOG_BANK_END, thick)
	environment.fog_depth_begin = minf(environment.fog_depth_begin, lerpf(open_end * 0.12, 4.0, thick))
	environment.fog_sky_affect = maxf(environment.fog_sky_affect, 0.55 * thick + 0.25 * storm_amount)
	if storm_amount > 0.2:
		environment.ambient_light_energy *= 1.0 - 0.18 * storm_amount


func _restore_fog() -> void:
	if environment == null or _saved_fog_end < 0.0:
		return
	environment.fog_depth_end = _saved_fog_end
	environment.fog_depth_begin = _saved_fog_begin
	environment.fog_density = _saved_fog_density
	environment.fog_sky_affect = _saved_sky
	_saved_fog_end = -1.0


func _pick_strike() -> Vector3:
	var origin := player.global_position if player else global_position
	var best := origin + Vector3(randf_range(-28.0, 28.0), 0.0, randf_range(-28.0, 28.0))
	var best_score := -INF
	var poles := _poles()
	for pole in poles:
		var at: Vector3 = pole.global_position
		if at.distance_to(origin) > HIT_SCAN:
			continue
		var score := 40.0 + at.y
		if score > best_score:
			best_score = score
			best = at + Vector3(0.0, 0.0, 0.0)
	if zone:
		for i in 8:
			var guess := origin + Vector3(randf_range(-HIT_SCAN, HIT_SCAN), 0.0, randf_range(-HIT_SCAN, HIT_SCAN))
			var world := _world_of(guess)
			var high := _ground_y(world.x, world.z)
			var score := high + (8.0 if _open_field(world) else 0.0)
			if score > best_score:
				best_score = score
				best = Vector3(guess.x, high, guess.z) if zone == null else _to_scene(Vector3(world.x, high, world.z))
	if zone:
		var world := _world_of(best)
		best = _to_scene(Vector3(world.x, _ground_y(world.x, world.z), world.z))
	return best


func _poles() -> Array[Node3D]:
	var found: Array[Node3D] = []
	if host == null:
		return found
	var density: Node = host.get_node_or_null("WorldDensity")
	if density == null:
		return found
	var poles: Variant = density.get("poles")
	if poles is Node:
		for child in (poles as Node).get_children():
			if child is Node3D and String(child.name).begins_with("Pole"):
				found.append(child)
	return found


func _open_field(world: Vector3) -> bool:
	if zone == null or zone.get("field") == null:
		return true
	var field: WorldField = zone.field
	return field.primary_biome(world.x, world.z) != WorldField.Biome.ALPINE or field.height_at(world.x, world.z) > 40.0


func _on_coast() -> bool:
	if player == null:
		return false
	var world := _world_of(player.global_position)
	if zone and zone.get("field"):
		return zone.field.biome_weights(world.x, world.z).w > 0.28
	return world.z > 2400.0


func _on_struck(world_at: Vector3, hit: Node, own := true) -> void:
	lightning_struck.emit(world_at, hit)
	if own:
		_ignite_dry(world_at)
	_trip_grid(world_at)


func _ignite_dry(at: Vector3) -> void:
	if rain_amount >= 0.55:
		return
	if host and host.get("throwables") and host.throwables and host.throwables.has_method("ignite"):
		host.throwables.ignite(at)


func _trip_grid(at: Vector3) -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group("town_substations"):
		if node.has_method("trip_blackout"):
			node.trip_blackout()
		elif node.has_method("set_grid_powered"):
			node.set_grid_powered(false)
	# Freight and town grids listen for lightning_struck; they are not tripped from here.


func _strike_gap() -> float:
	return STRIKE_FRONT if storm_front() else STRIKE_EVERY


func _world_of(scene_at: Vector3) -> Vector3:
	if zone and zone.has_method("to_local"):
		return zone.to_local(scene_at)
	return scene_at


func _to_scene(world_at: Vector3) -> Vector3:
	if zone and zone.has_method("to_global"):
		return zone.to_global(world_at)
	return world_at


func _ground_y(x: float, z: float) -> float:
	if zone and zone.has_method("height_at"):
		return zone.height_at(x, z)
	if zone and zone.get("field"):
		return zone.field.height_at(x, z)
	return 0.0
