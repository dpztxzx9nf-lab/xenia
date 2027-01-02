extends Node3D
## The five weather states, wet roads, lightning and thunder, and what they do to the noises and
## the eyes of zombies: first on their own, and then the same wired into the open world.
## godot --headless --path godot res://tools/qa_dynamic_weather.tscn -- --no-signin

const Zombie := preload("res://scripts/zombie.gd")
const Sounds := preload("res://scripts/world_gen/atmosphere/storm_sounds.gd")
const State := WorldWeather.State
const Kind := WorldStimuli.Kind
const FRAME := 1.0 / 60.0

var fails := 0
var clock := 0.0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


## Let weather time pass at once.
func pass_time(weather: WorldWeather, seconds: float, step := FRAME) -> void:
	for i in ceili(seconds / step):
		clock += step
		weather.advance(step, clock)


func fresh() -> WorldWeather:
	var weather := WorldWeather.new()
	add_child(weather)
	clock = 0.0
	weather.advance(FRAME, clock)
	return weather


func _ready() -> void:
	WorldStimuli.reset()
	_check_states()
	_check_clock()
	_check_roads()
	_check_lightning()
	_check_noises()
	await _check_eyes()
	await _check_cover()
	_check_picture()
	_check_sounds()
	await _check_open_world()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Nothing falls under a roof: the map holds its height, and the ground's beside it.
func _check_cover() -> void:
	for part: Array in [[Vector3(5000, 6, 5000), Vector3(8, 0.4, 6)], [Vector3(5000, -0.5, 5000), Vector3(90, 1, 90)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[1]
		body.position = part[0]
		body.add_child(shape)
		add_child(body)
	await ticks(2)
	var cover := WeatherCover.new()
	var space := get_world_3d().direct_space_state
	var frames := 0
	while frames < 200 and (frames == 0 or not cover._new.is_empty()):
		cover.follow(Vector3(5001.3, 1.7, 5000.2), space)
		frames += 1
	ok("the cover around the camera is known at once", frames <= 24, "%d frames" % frames)
	ok("a roof covers what is under it", absf(cover.height(5000.5, 5000.5) - 6.2) < 0.01 and absf(cover.height(4996.5, 5002.5) - 6.2) < 0.01)
	ok("the ground beside the roof stays open", absf(cover.height(5006.5, 5000.5)) < 0.01 and absf(cover.height(5000.5, 5005.5)) < 0.01)
	cover.follow(Vector3(5004.3, 1.7, 5000.2), space)
	ok("a few steps on only need the new ground", cover._new.size() <= 3 * WeatherCover.WIDE and absf(cover.height(5000.5, 5000.5) - 6.2) < 0.01, cover._new.size())
	var began := Time.get_ticks_usec()
	for i in 1000:
		cover.follow(Vector3(5004.3, 1.7, 5000.2), space)
	print("COST  %.1f us a frame standing still" % ((Time.get_ticks_usec() - began) / 1000.0))


func _check_states() -> void:
	var weather := fresh()
	ok("the world starts clear and dry", weather.state == State.CLEAR and weather.wetness == 0.0 and weather.rain_intensity == 0.0 and weather.sight_scale == 1.0)
	ok("there are five states, each with a name", State.size() == 5 and WorldWeather.NAMES.size() == 5 and WorldWeather.PROFILES.size() == 5)
	var arrived: Array[int] = []
	weather.state_changed.connect(func(state: State) -> void: arrived.append(state))
	const RANGE: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 12.0, 400.0, 4.0]
	for wanted: State in [State.OVERCAST, State.LIGHT_RAIN, State.THUNDERSTORM, State.MIST, State.CLEAR]:
		weather.force_state(wanted, 8.0)
		var before := weather._now.duplicate()
		var worst := 0.0
		var halfway := -1.0
		for i in 60 * 9:
			pass_time(weather, FRAME)
			for part in WorldWeather.PARTS:
				worst = maxf(worst, absf(weather.part(part) - before[part]) / RANGE[part])
			before = weather._now.duplicate()
			if i == 239:
				halfway = weather.transition
				if weather.state == wanted:
					halfway = -1.0
		ok("eases into %s" % WorldWeather.state_name(wanted), weather.state == wanted and absf(halfway - 0.5) < 0.02 and worst < 0.006, "%.4f of a range in a frame at most" % worst)
	ok("each arrival is told once", arrived == ([1, 2, 3, 4, 0] as Array[int]), arrived)
	var looks := {}
	for state: State in State.values():
		weather.force_state(state, 0.0)
		pass_time(weather, FRAME)
		looks[state] = [weather.rain_intensity, weather.fog_intensity, weather.storm_intensity, weather.part(WorldWeather.Part.GLOOM)]
	ok("a forced state can come at once", weather.state == State.MIST and weather.transition == 1.0)
	ok("clear has none of it", looks[State.CLEAR] == [0.0, 0.0, 0.0, 0.0], looks[State.CLEAR])
	ok("overcast is grey and dry", looks[State.OVERCAST][0] == 0.0 and looks[State.OVERCAST][3] > 0.5, looks[State.OVERCAST])
	ok("light rain is less than a storm's", looks[State.LIGHT_RAIN][0] > 0.3 and looks[State.LIGHT_RAIN][0] < 0.7 and looks[State.THUNDERSTORM][0] == 1.0)
	ok("only the thunderstorm has a storm in it", looks[State.THUNDERSTORM][2] == 1.0 and looks[State.LIGHT_RAIN][2] == 0.0 and looks[State.MIST][2] == 0.0)
	ok("mist is thickest", looks[State.MIST][1] == 1.0 and looks[State.MIST][0] == 0.0, looks[State.MIST])
	weather.force_state(State.CLEAR, 0.0)
	var walked: Array[int] = []
	for i in 5:
		walked.append(weather.force_next(0.0))
	ok("one call steps through all five", walked == ([1, 2, 3, 4, 0] as Array[int]), walked)
	# Changing its mind halfway must not jump.
	weather.force_state(State.THUNDERSTORM, 8.0)
	pass_time(weather, 4.0)
	var half := weather.rain_intensity
	weather.force_state(State.MIST, 8.0)
	pass_time(weather, FRAME)
	ok("a change can be changed halfway", half > 0.3 and absf(weather.rain_intensity - half) < 0.01, [half, weather.rain_intensity])
	weather.release()
	pass_time(weather, WorldWeather.EASE + 1.0)
	ok("released, it follows the clock again", not weather.forced and weather.state == WorldWeather.state_at(clock))
	weather.free()


func _check_clock() -> void:
	var seen := {}
	for slot in WorldWeather.ROUND.size():
		seen[WorldWeather.state_at((slot + 0.5) * WorldWeather.SLOT)] = true
	ok("the clock brings every state", seen.size() == 5)
	var a := fresh()
	var b := fresh()
	var storm := WorldWeather.ROUND.find(State.THUNDERSTORM) * WorldWeather.SLOT
	a.snap(storm + 50.0)
	b.snap(storm + 50.0)
	var flashes: Array[Array] = [[], []]
	a.lightning.connect(func(far: float) -> void: flashes[0].append(snappedf(far, 0.1)))
	b.lightning.connect(func(far: float) -> void: flashes[1].append(snappedf(far, 0.1)))
	for i in 60 * 60:
		a.advance(FRAME, storm + 50.0 + i * FRAME)
	for i in 60 * 20:
		b.advance(FRAME * 3.0, storm + 50.0 + i * FRAME * 3.0)
	ok("two games with the same clock have the same storm", a.state == State.THUNDERSTORM and flashes[0].size() >= 4 and flashes[0] == flashes[1], flashes[0])
	# The clock is corrected by a second or so now and then, and must not repeat a flash.
	var count: int = flashes[0].size()
	a.advance(FRAME, storm + 108.5)
	for i in 60:
		a.advance(FRAME, storm + 108.5 + i * FRAME)
	ok("a corrected clock does not strike twice", flashes[0].size() == count, flashes[0].size() - count)
	a.free()
	b.free()


func _check_roads() -> void:
	for file: String in ["world_road.gdshader", "poi/poi_matte.gdshader"]:
		var paint := ShaderMaterial.new()
		paint.shader = load("res://scripts/world_gen/" + file)
		var known := paint.shader.get_shader_uniform_list().map(func(one: Dictionary) -> String: return one["name"])
		ok("%s can get wet" % file, ["wet", "tarmac_roughness", "tarmac_specular", "wet_sky"].all(func(one: String) -> bool: return one in known), known.size())
	var road := ShaderMaterial.new()
	road.shader = load("res://scripts/world_gen/world_road.gdshader")
	var weather := fresh()
	weather.add_road(road)
	# What WorldAtmosphere does with every frame it draws.
	var rough := func() -> float:
		weather._paint_roads(Color.BLACK)
		return road.get_shader_parameter("tarmac_roughness")
	var dry: float = rough.call()
	ok("a dry road is as rough as ever", is_equal_approx(dry, 0.84) and is_equal_approx(road.get_shader_parameter("tarmac_specular"), 0.12), dry)
	weather.force_state(State.LIGHT_RAIN, 0.0)
	pass_time(weather, 5.0)
	var damp: float = rough.call()
	pass_time(weather, 40.0)
	var wet_light: float = rough.call()
	ok("light rain wets it little by little", damp < dry and wet_light < damp - 0.1 and weather.wetness < 1.0, [dry, damp, wet_light])
	weather.force_state(State.THUNDERSTORM, 0.0)
	pass_time(weather, 40.0)
	var soaked: float = rough.call()
	ok("a storm soaks it to a shine", weather.wetness == 1.0 and soaked < 0.3 and soaked < wet_light and road.get_shader_parameter("tarmac_specular") > 0.4, soaked)
	weather.force_state(State.CLEAR, 0.0)
	pass_time(weather, 5.0)
	var after: float = rough.call()
	ok("it stays wet for a while after", after > soaked and after < dry - 0.3, after)
	var worst := 0.0
	var before := after
	for i in 60 * 90:
		pass_time(weather, FRAME)
		var now: float = rough.call()
		worst = maxf(worst, absf(now - before))
		before = now
	ok("and dries smoothly back to what it was", weather.wetness == 0.0 and is_equal_approx(before, dry) and worst < 0.002, "%.5f in a frame at most" % worst)
	weather.free()


func _check_lightning() -> void:
	var weather := fresh()
	var events: Array[Array] = []
	weather.lightning.connect(func(far: float) -> void: events.append(["flash", clock, far]))
	weather.thunder.connect(func(far: float) -> void: events.append(["thunder", clock, far]))
	for calm: State in [State.CLEAR, State.OVERCAST, State.LIGHT_RAIN, State.MIST]:
		weather.force_state(calm, 0.0)
		pass_time(weather, 30.0)
	ok("no other weather has lightning", events.is_empty(), events.size())
	weather.force_state(State.THUNDERSTORM, 0.0)
	var brightest := 0.0
	var masked_early := false
	var masks := 0
	var was := false
	var expected := false
	for i in 60 * 70:
		pass_time(weather, FRAME)
		brightest = maxf(brightest, weather.flash_intensity)
		if weather.thunder_mask_active and not was:
			masks += 1
			# The window may only open on a clap that has just been heard.
			expected = not events.is_empty() and events.any(func(one: Array) -> bool: return one[0] == "thunder" and clock - one[1] < 0.02)
			masked_early = masked_early or not expected
		was = weather.thunder_mask_active
	var flashes := events.filter(func(one: Array) -> bool: return one[0] == "flash")
	var claps := events.filter(func(one: Array) -> bool: return one[0] == "thunder")
	ok("a storm flashes again and again", flashes.size() >= 5 and brightest > 0.5 and brightest <= 1.0, [flashes.size(), brightest])
	var off := 0.0
	var soonest := INF
	var longest := 0.0
	for i in claps.size():
		var gap: float = claps[i][1] - flashes[i][1]
		off = maxf(off, absf(gap - flashes[i][2] / 343.0))
		soonest = minf(soonest, gap)
		longest = maxf(longest, gap)
	ok("thunder follows each flash at the speed of sound", claps.size() >= flashes.size() - 1 and off < 0.04 and soonest > 0.9 and longest < 8.0, "%.2f to %.2f s, %.3f s off at most" % [soonest, longest, off])
	ok("only a clap opens the mask", masks == claps.size() and not masked_early, [masks, claps.size()])
	weather.force_state(State.CLEAR, 0.0)
	pass_time(weather, 15.0)
	events.clear()
	weather.strike(1029.0)
	ok("a strike can be asked for", weather.flash_intensity > 0.5 and not weather.thunder_mask_active)
	pass_time(weather, 2.9)
	ok("the sky is dark again before the thunder", weather.flash_intensity == 0.0 and not weather.thunder_mask_active and events.size() == 1)
	pass_time(weather, 0.2)
	ok("a kilometre is three seconds", events.size() == 2 and absf(events[1][1] - events[0][1] - 3.0) < 0.05 and weather.thunder_mask_strength > 0.8, weather.thunder_mask_strength)
	pass_time(weather, WorldWeather.MASK_HOLD + WorldWeather.MASK_FADE)
	ok("and the mask closes behind it", not weather.thunder_mask_active)
	Settings._current["reduced_flashes"] = true
	weather.strike(400.0)
	var soft := 0.0
	for i in 70:
		pass_time(weather, FRAME)
		soft = maxf(soft, weather.flash_intensity)
	Settings._current["reduced_flashes"] = false
	ok("reduced flashes make it a faint swell", soft > 0.05 and soft < 0.3, soft)
	weather.free()


## How far the last noise of a kind carries, by the list that zombies ask.
func heard(kind: int) -> float:
	for noise in WorldStimuli._sounds:
		if noise.kind == kind and noise.until > WorldStimuli.now():
			return noise.radius
	return 0.0


func step(crouching := false, sprinting := false) -> float:
	WorldStimuli.footstep(Vector3.ZERO, crouching, sprinting, self)
	return heard(Kind.FOOTSTEP)


func shot(gun := "ak", quiet := false) -> float:
	WorldStimuli.gunshot(gun, Vector3.ZERO, quiet, self)
	return heard(Kind.GUNSHOT)


func _check_noises() -> void:
	WorldStimuli.reset()
	var walk := step()
	var run := step(false, true)
	var bang := shot()
	ok("without weather nothing changes", walk == WorldStimuli.WALK_RADIUS and run == WorldStimuli.RUN_RADIUS and bang == WorldStimuli.gun_radius("ak"), [walk, run, bang])
	var weather := fresh()
	weather.force_state(State.THUNDERSTORM, 0.0)
	pass_time(weather, FRAME)
	ok("a downpour takes 35% off a footstep", absf(step() / walk - 0.65) < 0.001 and absf(step(false, true) / run - 0.65) < 0.001 and absf(step(true) / WorldStimuli.CREEP_RADIUS - 0.65) < 0.001, step())
	WorldStimuli._sounds.clear()
	ok("a walker 10 m off no longer hears a walk", step() < 10.0 and WorldStimuli.strongest(Vector3(1.9, 0, 0)) != null and WorldStimuli.strongest(Vector3(10, 0, 0)) == null)
	ok("but rain alone does not hide a shot", shot() == bang)
	weather.force_state(State.LIGHT_RAIN, 0.0)
	pass_time(weather, FRAME)
	ok("light rain takes less", step() > walk * 0.66 and step() < walk * 0.95, step())
	weather.force_state(State.CLEAR, 0.0)
	pass_time(weather, FRAME)
	ok("and dry ground none", step() == walk)
	for far: float in [WorldWeather.NEAREST, WorldWeather.FURTHEST]:
		weather.strike(far)
		pass_time(weather, FRAME)
		ok("the flash of %d m hides nothing yet" % far, shot() == bang and weather.flash_intensity > 0.3)
		pass_time(weather, far / 343.0 + 0.1)
		var cut := 1.0 - shot() / bang
		ok("its thunder takes 60 to 75% off a shot", cut >= 0.599 and cut <= 0.751, "%.0f%%" % (cut * 100.0))
		ok("suppressed or not", absf(shot("ak", true) / WorldStimuli.gun_radius("ak", true) - (1.0 - cut)) < 0.001)
		WorldStimuli.reset()
		pass_time(weather, FRAME)
		shot()
		ok("a zombie 40 m off misses it", WorldStimuli.strongest(Vector3(40, 0, 0)) == null and WorldStimuli.strongest(Vector3(10, 0, 0)) != null)
		pass_time(weather, WorldWeather.MASK_HOLD + WorldWeather.MASK_FADE)
		ok("after it the same shot is loud", shot() == bang and WorldStimuli.strongest(Vector3(40, 0, 0)) != null)
	weather.force_state(State.THUNDERSTORM, 0.0)
	pass_time(weather, FRAME)
	WorldStimuli.reset()
	ok("a reset forgets the weather", WorldStimuli.step_scale() == 1.0 and WorldStimuli.shot_scale() == 1.0 and WorldStimuli.sight == 1.0)
	pass_time(weather, FRAME)
	ok("until the weather speaks again", WorldStimuli.step_scale() < 0.7)
	weather.free()
	ok("and it leaves nothing behind when it goes", WorldStimuli.step_scale() == 1.0 and WorldStimuli.shot_scale() == 1.0 and WorldStimuli.sight == 1.0)
	WorldStimuli.reset()


func _zombie(at: Vector3, prey: Node3D) -> CharacterBody3D:
	var zombie := CharacterBody3D.new()
	zombie.set_script(Zombie)
	zombie.arena_id = 100 + get_child_count()
	zombie.position = at
	zombie.player = prey
	zombie.notice_range = 26.0
	zombie.lose_range = 48.0
	add_child(zombie)
	return zombie


func _check_eyes() -> void:
	var weather := fresh()
	weather.set_process(false)
	var prey := Node3D.new()
	add_child(prey)
	prey.global_position = Vector3(22.0, 0.0, 0.0)
	var zombie := _zombie(Vector3.ZERO, prey)
	zombie.set_physics_process(false)
	await ticks(1)
	var seen := {}
	for state: State in State.values():
		weather.force_state(state, 0.0)
		pass_time(weather, FRAME)
		zombie._chasing = false
		zombie._update_mood()
		seen[state] = [zombie.sight_range(), zombie._chasing]
	ok("in clear weather it sees 26 m", seen[State.CLEAR] == [26.0, true] and seen[State.OVERCAST] == [26.0, true])
	ok("light rain does not blind it", seen[State.LIGHT_RAIN][0] > 24.0 and seen[State.LIGHT_RAIN][1], seen[State.LIGHT_RAIN])
	ok("a downpour takes a little", absf(seen[State.THUNDERSTORM][0] - 26.0 * 0.8) < 0.01 and not seen[State.THUNDERSTORM][1], seen[State.THUNDERSTORM])
	ok("and fog more", absf(seen[State.MIST][0] - 26.0 * 0.65) < 0.01 and not seen[State.MIST][1], seen[State.MIST])
	prey.global_position.x = 12.0
	zombie._update_mood()
	ok("up close it still sees", zombie._chasing)
	zombie.free()
	prey.free()
	weather.free()


func sky_light(look: WorldAtmosphere.Look) -> float:
	return (look.zenith.get_luminance() + look.middle.get_luminance() + look.horizon.get_luminance()) / 3.0


## The sky, the light and the haze, by the same maths the drawing uses.
func _check_picture() -> void:
	var weather := fresh()
	var region := RegionalWeather.new()
	region.setup(WorldField.new(), false)
	region.climate = weather
	region.snap(300.0)
	const P := RegionalWeather.Part
	var far := {}
	for state: State in State.values():
		weather.force_state(state, 0.0)
		weather.advance(FRAME, clock, region)
		far[state] = region.part(P.HAZE_END)
	ok("haze closes in with rain, storm and fog", far[State.CLEAR] >= 8000.0 and far[State.LIGHT_RAIN] < far[State.OVERCAST] and far[State.THUNDERSTORM] < far[State.LIGHT_RAIN] and far[State.MIST] < 300.0, far.values())
	weather.force_state(State.THUNDERSTORM, 0.0)
	weather.advance(FRAME, clock, region)
	ok("the region has the storm's rain and wind", region.part(P.RAIN) == 1.0 and region.part(P.GLOOM) == 1.0 and region.wind().length() > 10.0 and weather.rain_intensity == 1.0)
	ok("on the snowy pass it falls as snow", weather.over(P.RAIN, 0.0, 1.0) == 0.0 and weather.over(P.SNOW, 0.9, 1.0) == 1.0)
	for hour: float in [12.0, 0.0]:
		var dark := WorldAtmosphere.light_trigger_at(hour)
		var clear := WorldAtmosphere.look_at_hour(hour)
		var storm := WorldAtmosphere.look_at_hour(hour, 1.0)
		weather.tint(storm, dark)
		ok("a storm at %s is darker, but never black" % WorldAtmosphere.time_string_at(hour),
			sky_light(storm) < sky_light(clear) * 0.9 and storm.light_energy < clear.light_energy * 0.4
			and storm.ambient_energy < clear.ambient_energy and storm.ambient.srgb_to_linear().get_luminance() * storm.ambient_energy > 0.05,
			[sky_light(clear), sky_light(storm), storm.ambient_energy])
	ok("the time of day still shows through", WorldAtmosphere.look_at_hour(12.0, 1.0).horizon.get_luminance() > WorldAtmosphere.look_at_hour(0.0, 1.0).horizon.get_luminance() * 1.5)
	ok("Low draws less rain than Medium, and Medium less than High", WeatherParticles.rain_share("Low") < WeatherParticles.rain_share("Medium") and WeatherParticles.rain_share("Medium") < WeatherParticles.rain_share("High") and WeatherParticles.rain_share("High") == 1.0)
	ok("the game keeps the GL Compatibility renderer", ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility")
	# The real light and environment, without the display they are usually made for.
	var sky := WorldAtmosphere.new()
	add_child(sky)
	sky.setup(WorldField.new(), true)
	sky.set_process(false)
	sky._make_light()
	sky.set_time_of_day(12.0)
	sky.climate.force_state(State.CLEAR, 0.0)
	sky.snap()
	var open: Environment = sky.environment.duplicate()
	sky.climate.force_state(State.MIST, 0.0)
	sky.snap()
	var fog := sky.environment
	ok("fog is the plain distance kind", fog.fog_enabled and fog.fog_mode == Environment.FOG_MODE_DEPTH and fog.fog_depth_end < open.fog_depth_end * 0.05 and fog.fog_sky_affect > 0.8 and open.fog_sky_affect == 0.0, [open.fog_depth_end, fog.fog_depth_end])
	ok("and never volumetric", not fog.volumetric_fog_enabled and not open.volumetric_fog_enabled)
	ok("the tone and the glow are left alone", fog.tonemap_mode == Environment.TONE_MAPPER_LINEAR and fog.glow_enabled and is_equal_approx(fog.glow_hdr_threshold, WorldGrade.GLOW_FROM) and is_equal_approx(fog.tonemap_exposure, open.tonemap_exposure))
	sky.set_time_of_day(0.0)
	sky.climate.force_state(State.THUNDERSTORM, 0.0)
	sky.snap()
	var before := [sky.environment.ambient_light_energy, sky.rim_light.light_energy]
	sky.climate.strike(400.0)
	sky._paint(0.0)
	ok("a flash lights the night", sky.environment.ambient_light_energy > before[0] * 1.5 and sky.rim_light.light_energy > before[1] + 1.0, [before, sky.rim_light.light_energy])
	for i in 70:
		sky.climate.advance(FRAME, sky._spell_seconds, sky.weather)
	sky._paint(0.0)
	ok("and then it is as dark as before", is_equal_approx(sky.environment.ambient_light_energy, before[0]) and is_equal_approx(sky.rim_light.light_energy, before[1]))
	sky.free()
	region.free()
	weather.free()


func _check_sounds() -> void:
	for take: String in ["near", "far", "rain"]:
		var wav := Sounds.cue(take)
		var data: PackedByteArray = preload("res://tools/sound_data.gd").of(wav)
		var peak := 0
		var loudest_at := 0
		for i in range(0, data.size() - 1, 2):
			var level := absi(data.decode_s16(i))
			if level > peak:
				peak = level
				loudest_at = i
		ok("%s is loud enough and never clips" % take, peak > 9000 and peak < 32000 and wav.get_length() >= 3.0, "%d at %.2f of %.1f s" % [peak, loudest_at / 2.0 / wav.mix_rate, wav.get_length()])
	var rain := Sounds.cue("rain")
	ok("rain loops", rain.loop_mode == AudioStreamWAV.LOOP_FORWARD and absf(rain.loop_end - rain.get_length() * rain.mix_rate) < 2.0)


func _check_open_world() -> void:
	Climate.hold(1.4)  # In winter this rain would be snow.
	Net.slot = 0
	var play: Node3D = load("res://scenes/play.tscn").instantiate()
	add_child(play)
	get_tree().current_scene = self
	await ticks(20)
	var sky: WorldAtmosphere = play.zone.atmosphere
	var weather := sky.climate
	ok("the open world has weather, and begins clear", weather.state == State.CLEAR and not weather.forced)
	weather.force_state(State.THUNDERSTORM, 0.0)
	await ticks(3)
	ok("the player's steps are quieter in its rain", weather.rain_intensity == 1.0 and absf(WorldStimuli.step_scale() - 0.65) < 0.001)
	sky.sync_clock(sky._seconds + 2.0)
	await ticks(2)
	ok("the server's clock does not undo a forced state", weather.state == State.THUNDERSTORM)
	# An idle one hears a shot the same way as the rest, and thunder covers that too.
	weather.strike(0.0)
	await ticks(3)
	ok("thunder masks the player's shots", weather.thunder_mask_active and WorldStimuli.shot_scale() < 0.4, WorldStimuli.shot_scale())
	var lurker := _zombie(play.player.global_position + Vector3(20.0, 0.0, 0.0), null)
	lurker.set_physics_process(false)
	lurker.posted = true
	Zombie.Variants.hear_shot([lurker], play.player, false)
	ok("an idle one 20 m off stays put through thunder", lurker.posted)
	weather._mask_age = INF
	await ticks(2)
	Zombie.Variants.hear_shot([lurker], play.player, false)
	ok("and not without the thunder", not lurker.posted)
	lurker.free()
	await _check_dev_mode(weather)
	weather.force_state(State.THUNDERSTORM, 0.0)
	await ticks(2)
	play.queue_free()
	await ticks(3)
	ok("leaving the world leaves no weather behind", WorldStimuli.step_scale() == 1.0 and WorldStimuli.shot_scale() == 1.0 and WorldStimuli.sight == 1.0)


func _check_dev_mode(weather: WorldWeather) -> void:
	weather.release()
	var signed := Account.signed_in
	var id: Variant = Account.account_id
	var called: Variant = Account.player_name
	Settings.values["dev_weather"] = "Mist / Fog"
	Settings.values["dev_mode"] = true
	DevMode.apply_weather()
	ok("nobody but the owner can hold the weather", not weather.forced)
	Account.signed_in = true
	Account.account_id = "acct-owner"
	Account.player_name = DevMode.OWNER
	for i in WorldWeather.NAMES.size():
		Settings.values["dev_weather"] = WorldWeather.NAMES[i]
		DevMode.apply_weather()
		ok("Dev Mode can hold %s" % WorldWeather.NAMES[i], weather.forced and weather.target_state == i)
	Settings.values["dev_weather"] = "Auto"
	DevMode.apply_weather()
	ok("Auto lets go of it", not weather.forced)
	Settings.values["dev_weather"] = "Heavy Thunderstorm"
	DevMode.apply_weather()
	Settings.values["dev_mode"] = false
	DevMode.apply_weather()
	ok("and so does turning Dev Mode off", not weather.forced)
	ok("an unknown choice falls back to Auto", Settings._validated({"dev_weather": "Frogs"})["dev_weather"] == "Auto" and Settings._validated({"dev_weather": "Overcast"})["dev_weather"] == "Overcast")
	Settings.values["dev_weather"] = "Auto"
	Account.signed_in = signed
	Account.account_id = id
	Account.player_name = called
	await ticks(1)
