extends Node3D
## Dusk, night and dawn grading, the flashlight toggle and its WorldStimuli light, and a road
## flare's burn and expiry. Lightweight: no open world, only a floor, the player and the kit.
## godot --headless --path godot res://tools/qa_night_shift.tscn -- --no-signin

const Kind := WorldStimuli.Kind

var fails := 0
var player: CharacterBody3D
var kit: TacticalFlashlight


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func wait_for(done: Callable, most := 4.0) -> bool:
	var left := most
	while left > 0.0 and not done.call():
		await get_tree().physics_frame
		await get_tree().process_frame
		left -= get_physics_process_delta_time()
	return done.call()


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	_check_grade()
	var stage := _stage()
	await ticks(12)
	await _check_flashlight()
	await _check_flare(stage)
	stage.queue_free()
	await ticks(3)
	WorldStimuli.reset()
	print("%s  qa_night_shift, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _stage() -> Node3D:
	var stage := Node3D.new()
	add_child(stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	stage.add_child(ground)
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position = Vector3(0.0, 0.05, 0.0)
	stage.add_child(player)
	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	rig.target = player
	player.camera_rig = rig
	stage.add_child(rig)
	kit = TacticalFlashlight.new()
	player.add_child(kit)
	return stage


func _glow_of(from: Object) -> WorldStimuli.Stimulus:
	for noise in WorldStimuli.listed_sounds():
		if noise.kind == Kind.GLOW and noise.source == from.get_instance_id() and noise.until > WorldStimuli.now():
			return noise
	return null


# Dusk, night, dawn

func _check_grade() -> void:
	var dusk := WorldAtmosphere.look_at_hour(18.4)
	var night := WorldAtmosphere.look_at_hour(0.0)
	var dawn := WorldAtmosphere.look_at_hour(6.5)
	var noon := WorldAtmosphere.look_at_hour(12.0)
	ok("night: moonlit, blue, and never black", night.light.b > night.light.r and night.light_energy > 0.25
		and night.ambient.srgb_to_linear().get_luminance() * night.ambient_energy > 0.08,
		"light %.2f ambient %.2f" % [night.light_energy, night.ambient_energy])
	ok("night: the zenith is darker than the horizon, so lamps read against the sky",
		night.zenith.get_luminance() < night.horizon.get_luminance() * 0.55,
		[night.zenith.get_luminance(), night.horizon.get_luminance()])
	ok("dusk: warmer than midnight, and lamps are already coming up",
		dusk.horizon.r > night.horizon.r and WorldAtmosphere.light_trigger_at(18.4) > 0.35
		and WorldAtmosphere.light_trigger_at(18.4) < 0.95,
		WorldAtmosphere.light_trigger_at(18.4))
	ok("dawn: first light is brighter than night and cooler than noon",
		dawn.horizon.get_luminance() > night.horizon.get_luminance()
		and noon.horizon.get_luminance() > dawn.horizon.get_luminance()
		and dawn.light.r > night.light.r,
		[dawn.light_energy, noon.light_energy])
	ok("lamps: off at noon, full at midnight, ramping through dusk and dawn",
		WorldAtmosphere.light_trigger_at(12.0) == 0.0 and WorldAtmosphere.light_trigger_at(0.0) == 1.0
		and WorldAtmosphere.light_trigger_at(5.5) > 0.2 and WorldAtmosphere.light_trigger_at(5.5) < 0.95
		and WorldAtmosphere.light_trigger_at(18.4) > 0.35)
	ok("grade: night is a little darker and punchier than day",
		WorldGrade.NIGHT_EXPOSURE < WorldGrade.EXPOSURE and WorldGrade.NIGHT_CONTRAST > WorldGrade.CONTRAST
		and WorldGrade.NIGHT_SATURATION > 1.1 and WorldGrade.NIGHT_SATURATION < WorldGrade.DAY_SATURATION)
	var jump := 0.0
	var before := WorldAtmosphere.look_at_hour(20.0).light_energy
	for step in range(1, 81):
		var hour := fposmod(20.0 + step / 10.0, 24.0)
		var look := WorldAtmosphere.look_at_hour(hour)
		jump = maxf(jump, absf(look.light_energy - before))
		before = look.light_energy
	ok("grade: moonlight does not jump through the night", jump < 0.04, jump)
	var sky := WorldAtmosphere.new()
	add_child(sky)
	sky.setup(WorldField.new(), true)
	sky.set_process(false)
	sky._make_light()
	sky.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	sky.set_time_of_day(12.0)
	sky.snap()
	ok("grade: noon keeps the shared exposure", is_equal_approx(sky.environment.tonemap_exposure, WorldGrade.EXPOSURE)
		and is_equal_approx(sky.environment.tonemap_agx_contrast, WorldGrade.CONTRAST)
		and is_equal_approx(sky.environment.adjustment_saturation, WorldGrade.DAY_SATURATION),
		[sky.environment.tonemap_exposure, sky.environment.adjustment_saturation])
	sky.set_time_of_day(0.0)
	sky.snap()
	ok("grade: midnight uses the night exposure, contrast and saturation",
		is_equal_approx(sky.environment.tonemap_exposure, WorldGrade.NIGHT_EXPOSURE)
		and is_equal_approx(sky.environment.tonemap_agx_contrast, WorldGrade.NIGHT_CONTRAST)
		and is_equal_approx(sky.environment.adjustment_saturation, WorldGrade.NIGHT_SATURATION),
		[sky.environment.tonemap_exposure, sky.environment.adjustment_saturation])
	sky.set_time_of_day(18.4)
	sky.snap()
	ok("grade: dusk sits between day and night",
		sky.environment.tonemap_exposure < WorldGrade.EXPOSURE
		and sky.environment.tonemap_exposure > WorldGrade.NIGHT_EXPOSURE
		and sky.environment.adjustment_saturation < WorldGrade.DAY_SATURATION
		and sky.environment.adjustment_saturation > WorldGrade.NIGHT_SATURATION,
		[sky.environment.tonemap_exposure, sky.environment.adjustment_saturation])
	sky.set_time_of_day(6.0)
	sky.snap()
	ok("grade: dawn sits between night and day",
		sky.environment.tonemap_exposure > WorldGrade.NIGHT_EXPOSURE
		and sky.environment.tonemap_exposure < WorldGrade.EXPOSURE,
		sky.environment.tonemap_exposure)
	ok("budget: streetlamps keep four real lights and no extra shadows",
		preload("res://scripts/world_gen/night_lights.gd").REAL_LIGHTS == 4)
	sky.queue_free()


# Flashlight

func _check_flashlight() -> void:
	WorldStimuli.darkness = 1.0
	var id := kit.get_instance_id()
	ok("flashlight: starts off, with no beam and no glow",
		not kit.on and not kit.spot.visible and not WorldStimuli.has_beam(id) and _glow_of(kit) == null)
	kit.toggle()
	await ticks(4)
	ok("flashlight: toggle lights the wide lamp and the cooler core",
		kit.on and kit.spot.visible and kit.hotspot.light_color.b >= kit.spot.light_color.b
		and kit.spot.light_color.r > kit.spot.light_color.b, [kit.spot.light_color, kit.hotspot.light_color])
	ok("flashlight: no shadows, reach still in the old band",
		not kit.spot.shadow_enabled and not kit.hotspot.shadow_enabled
		and kit.spot.spot_range >= 38.0 and kit.spot.spot_range <= 45.0)
	ok("flashlight: WorldStimuli has the beam", WorldStimuli.has_beam(id))
	var glow := _glow_of(kit)
	ok("flashlight: and a night glow that carries", glow != null and glow.radius >= kit.GLOW_NIGHT * 0.9, glow.radius if glow else 0.0)
	ok("flashlight: the beam covers what is ahead", WorldStimuli.beam_on(kit.spot.global_position - kit.spot.global_basis.z * 8.0) != null)
	kit.toggle()
	await ticks(3)
	ok("flashlight: toggle off drops the beam and the glow",
		not kit.on and not kit.spot.visible and not WorldStimuli.has_beam(id) and _glow_of(kit) == null)


# Road flare

func _check_flare(stage: Node3D) -> void:
	WorldStimuli.reset()
	WorldStimuli.darkness = 1.0
	var flare := RoadFlare.launch(stage, Vector3(3.0, 0.4, -4.0), Vector3.ZERO)
	await wait_for(func() -> bool: return flare.settled and flare.burn_left < RoadFlare.BURN - 0.4)
	ok("flare: burning, red, and lighting the ground",
		flare.burn_left > 0.0 and flare._light.visible and flare._light.light_color.r > flare._light.light_color.b * 2.0
		and flare._light.light_energy > 3.0 and flare._pool.visible, flare._light.light_energy)
	ok("flare: smoke is still drawn", flare._smoke.multimesh.instance_count == RoadFlare.PUFFS)
	ok("flare: no shadow on its lamp", not flare._light.shadow_enabled)
	var lure := WorldStimuli.strongest(flare.global_position + Vector3(50.0, 0.0, 0.0))
	ok("flare: a lure reaches 50 m", lure != null and lure.kind == Kind.FLARE
		and is_equal_approx(lure.radius, RoadFlare.LURE_RADIUS), lure.radius if lure else 0.0)
	var glow := _glow_of(flare)
	ok("flare: and a glow marks the light", glow != null and is_equal_approx(glow.radius, RoadFlare.GLOW_RADIUS),
		glow.radius if glow else 0.0)
	ok("flare: at most four burn", RoadFlare.MOST == 4)
	flare.burn_left = 0.04
	await ticks(8)
	ok("flare: spent, it draws nobody",
		flare.burn_left <= 0.0 and WorldStimuli.strongest(flare.global_position) == null
		and _glow_of(flare) == null, flare.burn_left)
	flare.queue_free()
	await ticks(3)
	ok("flare: gone from the burning list", RoadFlare.burning().is_empty())
