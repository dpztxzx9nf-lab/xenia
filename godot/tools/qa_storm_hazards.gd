extends Node3D
## Extreme storm hazards: weather states, rolling coastal fog, and physical lightning.
## timeout 90 godot --headless --path godot res://tools/qa_storm_hazards.tscn -- --no-signin

const Manager := preload("res://scripts/storm_hazards/storm_hazard_manager.gd")
const FRAME := 1.0 / 60.0

var fails := 0
var manager: Manager
var dummy: CharacterBody3D
var roof: StaticBody3D
var env: Environment
var struck: Array = []


var remotes := {}
var throwables: Gadgets


class Target:
	extends CharacterBody3D
	var health := 100.0
	var hits := 0

	func take_damage(amount: float) -> void:
		health = maxf(health - amount, 0.0)
		hits += 1


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func pass_time(seconds: float, step := FRAME) -> void:
	for i in ceili(seconds / step):
		manager.advance(step)
		if manager.live_strike and is_instance_valid(manager.live_strike):
			pass


func _ready() -> void:
	Engine.max_fps = 0
	WorldStimuli.reset()
	_build_stage()
	await ticks(4)
	_check_states()
	_check_fog_bank()
	await _check_lightning()
	_check_weekly()
	_check_scene_height()
	_check_climate_lift()
	_check_reduced_flashes()
	_check_recentre_and_fade()
	_check_together()
	print("%s  qa_storm_hazards  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _build_stage() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child(ground)

	dummy = Target.new()
	dummy.name = "Target"
	dummy.position = Vector3(0, 0.1, 0)
	var body := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	body.shape = capsule
	body.position = Vector3(0, 0.85, 0)
	dummy.add_child(body)
	add_child(dummy)

	roof = StaticBody3D.new()
	roof.name = "Roof"
	var lid := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(6, 0.3, 6)
	lid.shape = slab
	roof.add_child(lid)
	roof.position = Vector3(12, 3.2, 0)
	add_child(roof)

	env = Environment.new()
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_begin = 80.0
	env.fog_depth_end = 4000.0
	var holder := WorldEnvironment.new()
	holder.environment = env
	add_child(holder)

	manager = Manager.new()
	manager.setup(self, null, dummy)
	manager.environment = env
	manager.draws = false
	add_child(manager)
	manager.set_process(false)
	manager.force_state(Manager.State.CLEAR, 0.0)
	manager.advance(FRAME)


func _check_states() -> void:
	ok("starts clear with light wind and thin fog", manager.state == Manager.State.CLEAR and manager.wind_gust < 4.0 and manager.fog_density < 0.1, [manager.wind_gust, manager.fog_density])
	var arrived: Array[int] = []
	manager.state_changed.connect(func(which: Manager.State) -> void: arrived.append(which))
	var clear_wind := manager.wind_gust
	var clear_fog := manager.fog_density
	manager.force_state(Manager.State.COASTAL_FOG, 1.2)
	pass_time(0.6)
	ok("eases toward coastal fog", manager.transition > 0.3 and manager.transition < 0.8 and manager.fog_density > clear_fog, [manager.transition, manager.fog_density])
	pass_time(0.8)
	ok("arrives in coastal fog", manager.state == Manager.State.COASTAL_FOG and manager.fog_density > 0.5 and manager.wind_gust > clear_wind, [manager.fog_density, manager.wind_gust])
	var fog_wind := manager.wind_gust
	var fog_thick := manager.fog_density
	manager.force_state(Manager.State.EXTREME_STORM, 1.2)
	pass_time(1.4)
	ok("extreme storm raises wind and keeps fog", manager.state == Manager.State.EXTREME_STORM and manager.wind_gust > fog_wind + 4.0 and manager.storm_amount > 0.9, [manager.wind_gust, manager.storm_amount])
	ok("extreme storm is windier than coastal fog", manager.wind_gust > fog_wind and manager.fog_density > 0.3, [fog_thick, manager.fog_density, manager.wind_gust])
	manager.force_state(Manager.State.CLEAR, 1.2)
	pass_time(1.4)
	ok("returns to clear", manager.state == Manager.State.CLEAR and manager.wind_gust < 4.0 and manager.fog_density < 0.1 and manager.storm_amount < 0.05, [manager.wind_gust, manager.fog_density])
	ok("the asked states arrived in order", arrived == ([1, 3, 0] as Array[int]), arrived)
	ok("GL Compatibility is untouched", ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility")


func _check_fog_bank() -> void:
	for bank in manager.banks:
		if is_instance_valid(bank):
			bank.queue_free()
	manager.banks.clear()
	manager.force_state(Manager.State.COASTAL_FOG, 0.0)
	manager.advance(FRAME)
	var bank: CoastalFogBank = manager.spawn_bank(Vector3(0, 2, 0), 40.0, 1.0)
	bank.set_process(false)
	bank.drift = 0.0
	dummy.global_position = Vector3(0, 0.1, 0)
	manager.advance(FRAME)
	var inside := manager.fog_factor
	var inside_end := env.fog_depth_end
	ok("entering the bank raises the fog factor", inside > 0.7, inside)
	ok("visibility closes in inside the bank", inside_end < 80.0 and inside_end > 18.0, inside_end)
	dummy.global_position = Vector3(18, 0.1, 0)
	manager.advance(FRAME)
	var edge := manager.fog_factor
	ok("the rim of the bank is thinner than the core", edge > 0.05 and edge < inside, [inside, edge])
	dummy.global_position = Vector3(80, 0.1, 0)
	manager.advance(FRAME)
	ok("outside the bank the fog factor clears", manager.fog_factor < 0.02, manager.fog_factor)
	ok("visibility opens again outside", env.fog_depth_end > inside_end + 20.0, env.fog_depth_end)
	dummy.global_position = Vector3(0, 0.1, 0)
	manager.force_state(Manager.State.CLEAR, 0.0)
	manager.advance(FRAME)


func _check_lightning() -> void:
	WorldStimuli.reset()
	struck.clear()
	manager.lightning_struck.connect(func(at: Vector3, hit: Node) -> void: struck.append([at, hit]))
	dummy.global_position = Vector3(0, 0.1, 0)
	dummy.health = 100.0
	dummy.hits = 0
	manager.force_state(Manager.State.EXTREME_STORM, 0.0)
	manager.advance(FRAME)
	var bolt: LightningStrike = manager.strike_at(dummy.global_position, dummy)
	bolt.set_physics_process(false)
	ok("warning cue starts before the bolt", bolt.phase == LightningStrike.Phase.WARNING and bolt.warning_age == 0.0 and not bolt.discharged_once)
	ok("the warning lasts 1.2 seconds", is_equal_approx(LightningStrike.WARNING, 1.2), LightningStrike.WARNING)
	pass_time(0.5)
	ok("halfway through the warning nobody is hit yet", dummy.hits == 0 and dummy.health == 100.0 and struck.is_empty() and bolt.phase == LightningStrike.Phase.WARNING, [dummy.hits, bolt.warning_age])
	ok("ozone crackle is the warning cue", manager.audio.last_cue == "crackle" or manager.audio.cue("crackle") != null, manager.audio.last_cue)
	pass_time(0.8)
	ok("the bolt discharges after the warning", bolt.discharged_once and bolt.warning_age >= 1.2, bolt.warning_age)
	ok("lightning_struck fires with the strike point", struck.size() == 1 and (struck[0][0] as Vector3).distance_to(dummy.global_position) < 0.2, struck)
	ok("an exposed target takes the hit", dummy.hits == 1 and dummy.health < 100.0, [dummy.hits, dummy.health])
	ok("the bolt glow sits above the AgX threshold", LightningStrike.GLOW > 1.2, LightningStrike.GLOW)
	# Nearby thunder is almost immediate; give the delay a couple of frames.
	pass_time(0.2)
	ok("thunderclap lands on WorldStimuli", bolt.thunder_fired and WorldStimuli.strongest(dummy.global_position) != null, WorldStimuli.thunder)
	var heard := WorldStimuli.strongest(dummy.global_position + Vector3(40, 0, 0))
	ok("the clap carries far enough to stir a horde", heard != null and heard.kind == WorldStimuli.Kind.CRASH and heard.radius >= 120.0, heard.radius if heard else 0.0)
	ok("nearby thunder still lets the bolt fade", bolt._bolt_age > 0.15, bolt._bolt_age)
	WorldStimuli.thunder = 0.0
	manager._after_weather(FRAME)
	ok("physical thunder masking survives climate measurement", WorldStimuli.thunder > 0.5, WorldStimuli.thunder)

	# Roofed shelter: same strike, no damage.
	dummy.global_position = Vector3(12, 0.1, 0)
	dummy.health = 100.0
	dummy.hits = 0
	await ticks(2)
	ok("the roof is a real shelter", bolt.under_roof(dummy) or _roofed(dummy), dummy.global_position)
	var shelter: LightningStrike = manager.strike_at(dummy.global_position, dummy)
	shelter.set_physics_process(false)
	pass_time(1.4)
	ok("roofed shelter blocks the strike", dummy.hits == 0 and dummy.health == 100.0 and shelter.sheltered_nodes.has(dummy), [dummy.hits, shelter.sheltered_nodes.size()])
	ok("the sheltered strike still reports lightning_struck", struck.size() >= 2, struck.size())


func _roofed(who: Node3D) -> bool:
	var from := who.global_position + Vector3.UP * 1.7
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 8.0)
	query.exclude = [who.get_rid()]
	return not who.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _check_weekly() -> void:
	Manager.weekly_modifier = ""
	WeeklyModifiers.override_for_qa(&"salvage_boom")
	ok("plain weather keeps the usual strike gap", is_equal_approx(manager._strike_gap(), Manager.STRIKE_EVERY) and not manager.storm_front(), manager._strike_gap())
	WeeklyModifiers.override_for_qa(&"storm_front")
	ok("Storm Front is read from the weekly modifiers", manager.storm_front() and WeeklyModifiers.storm_boost())
	ok("Storm Front shortens the wait between strikes", manager._strike_gap() < Manager.STRIKE_EVERY, manager._strike_gap())
	WeeklyModifiers.release_override()
	Manager.weekly_modifier = ""


class Ridge:
	extends Node3D
	func height_at(_x: float, _z: float) -> float:
		return 14.0


func _check_scene_height() -> void:
	var ridge := Ridge.new()
	ridge.position = Vector3(0.0, 18000.0, 0.0)
	add_child(ridge)
	manager.zone = ridge
	dummy.global_position = Vector3(0.0, 18014.1, 0.0)
	var at: Vector3 = manager._pick_strike()
	ok("a live-world strike keeps scene-space height", at.y > 17000.0 and absf(at.y - 18014.0) < 2.0, at)
	manager.zone = null
	dummy.global_position = Vector3(0.0, 0.1, 0.0)
	ridge.queue_free()


func _check_climate_lift() -> void:
	var climate := WorldWeather.new()
	add_child(climate)
	climate.snap(0.0)
	manager._climate = climate
	manager.force_state(Manager.State.EXTREME_STORM, 0.0)
	manager.advance(FRAME)
	climate.advance(FRAME, 0.0)
	ok("an extreme storm lifts rain into the weather mix", climate.rain_intensity > 0.9, climate.rain_intensity)
	ok("an extreme storm lifts storm and wind into the weather mix", climate.storm_intensity > 0.9 and climate.part(WorldWeather.Part.WIND) >= 0.0 and climate.hazard_wind > 10.0, [climate.storm_intensity, climate.hazard_wind])
	manager.force_state(Manager.State.CLEAR, 0.0)
	manager.advance(FRAME)
	climate.advance(FRAME, 1.0)
	ok("clear weather drops the hazard lift", climate.hazard_rain < 0.05 and climate.hazard_storm < 0.05, [climate.hazard_rain, climate.hazard_storm, climate.rain_intensity])
	manager._climate = null
	climate.queue_free()


func _check_reduced_flashes() -> void:
	var was := bool(Settings.get_value("reduced_flashes"))
	var draft: Dictionary = Settings.values.duplicate(true)
	draft["reduced_flashes"] = false
	Settings.preview(draft)
	ok("a full discharge keeps the AgX bolt glow", LightningStrike.bolt_glow() > 1.2 and LightningStrike.flash_peak() > 10.0, [LightningStrike.bolt_glow(), LightningStrike.flash_peak()])
	draft["reduced_flashes"] = true
	Settings.preview(draft)
	ok("reduced flashes softens the lightning flash", LightningStrike.flash_peak() < 8.0, LightningStrike.flash_peak())
	ok("reduced flashes still keeps the bolt above AgX", LightningStrike.bolt_glow() > 1.2, LightningStrike.bolt_glow())
	draft["reduced_flashes"] = was
	Settings.preview(draft)


class Mate extends Node3D:
	var got_state := true


class Gadgets extends Node:
	var bolts: Array[Vector3] = []
	var lit := 0

	func tell_of_bolt(at: Vector3) -> void:
		bolts.append(at)

	func ignite(_at: Vector3) -> void:
		lit += 1


## Two players in one storm: one game chooses where it strikes, and the other shows that.
func _check_together() -> void:
	throwables = Gadgets.new()
	add_child(throwables)
	var mate := Mate.new()
	add_child(mate)
	mate.global_position = Vector3(20, 0, 0)
	var was := [Net.connected, Net.local_id]
	Net.connected = true
	Net.local_id = 5
	manager.force_state(Manager.State.EXTREME_STORM, 0.0)
	pass_time(4.0)
	var from := manager.strikes
	var wait := func(seconds: float) -> int:
		var before := manager.strikes
		pass_time(seconds)
		return manager.strikes - before
	remotes = {9: mate}
	manager._strike_wait = 0.1
	ok("the lower number chooses where it strikes, and tells", wait.call(1.0) == 1 and throwables.bolts == [manager.live_strike.world_pos], throwables.bolts)
	pass_time(6.0)
	remotes = {2: mate}
	manager._strike_wait = 0.1
	throwables.bolts.clear()
	ok("the other waits for word", wait.call(3.0) == 0)
	manager.rain_amount = 0.0
	throwables.lit = 0
	get_tree().call_group(&"storm_hazards", &"strike_too", Vector3(12, 0, 9))
	ok("and it strikes there", manager.live_strike.world_pos == Vector3(12, 0, 9) and throwables.bolts.is_empty(), manager.live_strike.world_pos)
	manager.strike_too(Vector3(-12, 0, 9))
	ok("one at a time", manager.live_strike.world_pos == Vector3(12, 0, 9))
	manager._on_struck(Vector3.ZERO, null, false)
	var lit: int = throwables.lit
	manager._on_struck(Vector3.ZERO, null)
	ok("what it sets alight is one game's business", lit == 0 and throwables.lit <= 1, [lit, throwables.lit])
	pass_time(6.0)
	ok("with no word for long it goes on by itself", wait.call(12.0) >= 1)
	pass_time(4.0)
	mate.global_position = Vector3(400, 0, 0)
	manager._strike_wait = 0.1
	ok("and far apart each has their own", wait.call(1.0) == 1)
	pass_time(4.0)
	manager.force_state(Manager.State.CLEAR, 0.0)
	manager.advance(FRAME)
	from = manager.strikes
	manager.strike_too(Vector3.ZERO)
	ok("never out of a clear sky", manager.strikes == from)
	Net.connected = was[0]
	Net.local_id = was[1]
	remotes = {}
	mate.queue_free()
	throwables.queue_free()
	throwables = null


func _check_recentre_and_fade() -> void:
	dummy.global_position = Vector3(0.0, 0.1, 0.0)
	dummy.health = 100.0
	dummy.hits = 0
	var bolt: LightningStrike = manager.strike_at(dummy.global_position, dummy)
	bolt.set_physics_process(false)
	var by := Vector3(800.0, 0.0, 0.0)
	manager.shift_world(by)
	dummy.global_position += by
	pass_time(1.4)
	ok("a recentred warning still hits the exposed target", dummy.hits == 1 and bolt.world_pos.distance_to(dummy.global_position) < 0.3, [dummy.hits, bolt.world_pos, dummy.global_position])
	dummy.global_position = Vector3(0.0, 0.1, 0.0)
	manager.shift_world(-by)
