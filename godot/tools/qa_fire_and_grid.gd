extends Node3D
## Spreading fire and the town substations: by themselves on a bare floor, and then in the open
## world with its real ground, lamps, barrels, scrap and key.
## timeout 90 godot --headless --path godot res://tools/qa_fire_and_grid.tscn -- --no-signin
## Add --part=fire, grid or world to run one part of it.

const Facing := preload("res://tools/qa_look.gd")
const Fires := preload("res://scripts/fire_grid/fire_spread_manager.gd")
const Cell := preload("res://scripts/fire_grid/fire_cell.gd")
const Grid := preload("res://scripts/fire_grid/substation_grid_manager.gd")
const Station := preload("res://scripts/fire_grid/town_substation.gd")
const Meshes := preload("res://scripts/fire_grid/substation_mesh.gd")
const Barricade := preload("res://scripts/world_gen/placeable_barricade.gd")
const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const IDS: Array[String] = ["north_valley", "harbor_basin", "red_mesa"]
const EAST := Vector3.RIGHT

var fails := 0


class Victim:
	extends Node3D
	var health := 100.0

	func take_damage(amount: float) -> void:
		health -= amount


class FakeZombie:
	extends Node3D
	var health := 3.0
	var dead := false

	func take_hit(amount: float, _zone := 0) -> bool:
		health -= amount
		dead = health <= 0.0
		return dead


class FakeLamp:
	extends Node3D
	var powered := true
	var turned := -1.0
	var clock: Callable

	func set_powered(on: bool) -> void:
		powered = on
		turned = clock.call()


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += int(not good)
	print("%s: %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	WorldStimuli.reset()
	if _part("fire") or _part("grid"):
		var stage := _stage()
		await ticks(3)
		if _part("fire"):
			await _check_fire(stage)
		if _part("grid"):
			await _check_grid(stage)
		stage.queue_free()
		await ticks(2)
	if _part("world"):
		await _check_world()
	print("%s: qa_fire_and_grid fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _stage() -> Node3D:
	var stage := Node3D.new()
	add_child(stage)
	Meshes.solid(stage, "Floor", Vector3(0, -0.5, 0), Vector3(400, 1, 400), "dirt")
	return stage


# Fire

func _fires(stage: Node3D, strength: float, rain: float) -> Fires:
	var made := Fires.new()
	stage.add_child(made)
	made.set_physics_process(false)
	made.set_wind(EAST, strength)
	made.set_rain_intensity(rain)
	return made


func _run(made: Fires, seconds: float) -> void:
	for i in int(seconds * 10.0):
		made.advance(0.1)


## How far it has burned each way, and how many squares, counting the black ones.
func _reach(made: Fires) -> Dictionary:
	var found := {"down": 0.0, "up": 0.0, "side": 0.0, "downs": 0, "ups": 0}
	for cell in made.active_cells() + made.charred_cells():
		found["down"] = maxf(found["down"], cell.position.x)
		found["up"] = maxf(found["up"], -cell.position.x)
		found["side"] = maxf(found["side"], absf(cell.position.z))
		found["downs"] += int(cell.position.x > 0.1)
		found["ups"] += int(cell.position.x < -0.1)
	return found


func _check_fire(stage: Node3D) -> void:
	var fires := _fires(stage, 9.0, 0.0)
	var told := []
	fires.ignited.connect(func(_at: Vector3, source: String) -> void: told.append(source))
	var lit := fires.ignite_at(Vector3.ZERO, 0.0, 1.0, "molotov")
	ok("ignite_at lights a cell and says so", lit == 1 and fires.active_count() == 1 and told == ["molotov"])
	var cell := fires.active_cells()[0]
	_run(fires, 1.0)
	cell.draw(fires.wind())
	ok("with glowing flames, cores and embers", Cell.coat("flame").emission_energy_multiplier > 1.2 and Cell.coat("core").emission_energy_multiplier > 1.2 and Cell.coat("ember").emission_energy_multiplier > 1.2 and cell.flames.visible and cell.embers.multimesh.instance_count > 0)
	# A MultiMesh keeps nothing without a display, so this asks for the shape itself.
	ok("that lean downwind", Cell._lick(Vector3.ZERO, 1.0, 1.0, fires.wind() * 0.075, 1.0).basis.y.x > 0.3)
	ok("zombies can see it", WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.GLOW and noise.source == cell.get_instance_id()) and WorldStimuli.strongest(Vector3(4, 0, 0)) != null)
	ok("and hear it", WorldStimuli.signature(Vector3.ZERO, 5.0)["noise"] > 5.0)
	_run(fires, 13.0)
	var windy := _reach(fires)
	ok("it runs downwind", windy["down"] >= 10.0 and windy["downs"] >= 5, windy)
	ok("much further than upwind", windy["down"] >= windy["up"] * 3.0 + 5.0 and windy["downs"] > windy["ups"] * 3)
	_run(fires, 4.0)
	ok("the first cell has burned out to a black patch", not cell.is_burning() and cell.char_mark.visible and not cell.flames.visible and cell in fires.charred_cells())
	ok("which does not light again by itself", fires.fire_on(Vector3.ZERO) == null)
	var most := 0
	var seconds := 0
	while fires.active_count() > 0 and seconds < 400:
		_run(fires, 1.0)
		seconds += 1
		most = maxi(most, fires.active_count())
	ok("it ends by itself, inside the budget", fires.active_count() == 0 and most <= Fires.MAX_ACTIVE and fires.charred_cells().size() <= Fires.MAX_CHARRED, "%d s, %d at most" % [seconds, most])
	_run(fires, Fires.CHAR_TIME + 1.0)
	ok("and the black patches fade away", fires.charred_cells().is_empty() and fires._cells.is_empty())
	fires.set_wind(-EAST, 9.0)
	fires.ignite_at(Vector3.ZERO, 0.0)
	_run(fires, 14.0)
	var turned := _reach(fires)
	ok("a turned wind drives it the other way", turned["up"] >= turned["down"] * 3.0 + 5.0, turned)
	fires.clear()
	_check_budget(fires)
	_check_rain(stage)
	_check_ground(stage, fires)
	await _check_burns(stage, fires)
	_check_weather(fires)
	fires.clear()
	fires.ignite_at(Vector3(3, 0, 0), 0.0)
	var before := fires.active_cells()[0].global_position
	fires.shift_origin(Vector3(-1024, 0, 512))
	ok("a fire moves with the floating origin", fires.active_cells()[0].global_position.is_equal_approx(before + Vector3(-1024, 0, 512)) and fires.fire_on(before + Vector3(-1024, 0, 512)) == null)
	_run(fires, 1.0)
	ok("and burns on where it now is", fires.fire_on(before + Vector3(-1024, 0, 512)) != null)
	fires.queue_free()
	await ticks(1)


func _check_budget(fires: Fires) -> void:
	for i in 8:
		fires.ignite_at(Vector3(i * 14.0 - 50.0, 0, 0), 6.0, 1.0, "fuel")
	ok("no more cells burn than the budget has", fires.active_count() == Fires.MAX_ACTIVE, fires.active_count())
	fires._process(0.016)
	ok("nor more real lights", fires._lights.filter(func(light: OmniLight3D) -> bool: return light.visible).size() <= Fires.LIGHTS)
	fires.ignite_at(Vector3(0, 0, 80), 0.0)
	ok("yet a new fire still finds room", fires.active_count() <= Fires.MAX_ACTIVE and fires._cells.has(Fires.key_of(Vector3(0, 0, 80))))
	fires.clear()


## Seconds until everything is out, and how many squares burned.
func _burn_down(fires: Fires) -> Vector2:
	var count := [0]
	fires.cell_burned_out.connect(func(_at: Vector3) -> void: count[0] += 1)
	fires.ignite_at(Vector3.ZERO, 2.5, 1.0, "generic")
	var time := 0.0
	while fires.active_count() > 0 and time < 400.0:
		fires.advance(0.1)
		time += 0.1
	return Vector2(time, count[0])


func _check_rain(stage: Node3D) -> void:
	var dry := _fires(stage, 6.0, 0.0)
	var wet := _fires(stage, 6.0, 1.0)
	var in_dry := _burn_down(dry)
	var in_rain := _burn_down(wet)
	ok("rain puts a fire out much sooner", in_rain.x < in_dry.x * 0.4 and in_rain.x < 8.0, "%.1f s against %.1f s" % [in_rain.x, in_dry.x])
	ok("and it hardly spreads", in_rain.y <= 5.0 and in_dry.y >= in_rain.y * 3.0, "%d cells against %d" % [in_rain.y, in_dry.y])
	dry.queue_free()
	wet.queue_free()


func _check_ground(stage: Node3D, fires: Fires) -> void:
	fires.set_wind(EAST, 9.0)
	fires.fuel_at = func(at: Vector3) -> float: return -1.0 if at.x < -20.0 else (0.0 if at.x > 6.0 else 1.0)
	fires.clear()
	fires.ignite_at(Vector3.ZERO, 0.0)
	_run(fires, 40.0)
	ok("fire stops at paving", _reach(fires)["down"] <= 6.0, _reach(fires))
	ok("nothing burns on water", fires.ignite_at(Vector3(-40, 0, 0), 2.5, 1.0, "barrel") == 0)
	fires.clear()
	for x in range(2, 9):
		fires.spill_fuel(Vector3(x * 2.5, 0, 0), 0.0)
	fires.ignite_at(Vector3(2.5, 0, 0), 0.0)
	_run(fires, 12.0)
	ok("but it follows spilt petrol over it", _reach(fires)["down"] >= 17.0, _reach(fires))
	fires.fuel_at = Callable()
	fires.clear()
	var wall := Meshes.solid(stage, "Wall", Vector3(3.75, 1.5, 0), Vector3(0.3, 3, 60), "concrete")
	fires.set_meta(&"wall", wall)


func _check_burns(stage: Node3D, fires: Fires) -> void:
	await ticks(2)
	fires.ignite_at(Vector3.ZERO, 0.0)
	_run(fires, 14.0)
	ok("a wall keeps it in", _reach(fires)["down"] < 3.8, _reach(fires))
	(fires.get_meta(&"wall") as Node).queue_free()
	fires.clear()
	await ticks(2)
	fires.set_wind(EAST, 0.0)
	var near := Victim.new()
	var far := Victim.new()
	var zombie := FakeZombie.new()
	near.add_to_group("fire_targets")
	far.add_to_group("fire_targets")
	zombie.add_to_group("zombies")
	near.position = Vector3(0.6, 0, 0)
	far.position = Vector3(20, 0, 0)
	zombie.position = Vector3(-0.6, 0, 0.3)
	var wood := Barricade.new()
	wood.setup("wood", 1, 0)
	wood.position = Vector3(0, 0, 0.9)
	var metal := Barricade.new()
	metal.setup("metal", 2, 0)
	metal.position = Vector3(0, 0, -0.9)
	for each: Node in [near, far, zombie, wood, metal]:
		stage.add_child(each)
	await ticks(2)
	fires.ignite_at(Vector3.ZERO, 0.0, 1.0, "fuel")
	_run(fires, 3.0)
	ok("whoever stands in it burns, bit by bit", near.health < 90.0 and near.health > 40.0, near.health)
	ok("nobody else does", far.health == 100.0)
	ok("zombies burn too", zombie.health < 2.0, zombie.health)
	ok("wooden barricades burn, metal ones do not", wood.hp < wood.max_hp - 10.0 and metal.hp == metal.max_hp, [wood.hp, metal.hp])
	fires.player = far
	far.remove_from_group("fire_targets")
	far.position = Vector3(0.4, 0, 0)
	_run(fires, 1.0)
	ok("and so does the player", far.health < 100.0, far.health)
	fires.player = null
	for each: Node in [near, far, zombie, wood, metal]:
		each.free()


func _check_weather(fires: Fires) -> void:
	var sky := WorldWeather.new()
	add_child(sky)
	fires.follow_weather()
	ok("without weather a light breeze blows", fires.wind().length() > 1.0 and fires.rain_intensity() == 0.0, fires.wind())
	fires.bind_weather(sky)
	sky.force_state(WorldWeather.State.THUNDERSTORM, 0.0)
	sky.advance(0.1, 100.0)
	ok("it follows WorldWeather", fires.wind().length() > 10.0 and fires.rain_intensity() > 0.9 and fires.drain_rate() > 3.0 and fires.spread_rate() < 0.2, [fires.wind(), fires.rain_intensity()])
	fires.set_wind(EAST, 4.0)
	fires.set_rain_intensity(0.0)
	ok("until one is held", fires.wind().is_equal_approx(EAST * 4.0) and fires.rain_intensity() == 0.0)
	fires.bind_weather(null)
	sky.free()


# Substations

func _check_grid(stage: Node3D) -> void:
	WorldStimuli.reset()
	var grid := Grid.new()
	stage.add_child(grid)
	grid.setup(null, Grid.sites_for())
	grid.set_process(false)
	var said: Array[Array] = []
	grid.grid_state_changed.connect(func(id: String, on: bool) -> void: said.append([id, on]))
	await ticks(2)
	var states := grid.get_substation_states()
	ok("all three substations stand", states.size() == 3 and IDS.all(func(id: String) -> bool: return states.has(id)), states.keys())
	ok("on the ground at 0 without a world, and online", IDS.all(func(id: String) -> bool: return grid.is_substation_online(id) and states[id]["position"].y == 0.0 and states[id]["repair_cost"] == 0))
	ok("an unknown id is not online and cannot be changed", not grid.is_substation_online("nowhere") and not grid.trigger_blackout("nowhere") and not grid.repair_substation("nowhere"))
	var a := grid.stations["north_valley"]
	ok("fence, slab, steel and three coils are solid", a.bodies.size() == 6 and a.coils.size() == 3)
	ok("the beacon glows green and arcs jump", a.beacon_color() == Meshes.ONLINE and a.beacon_energy() > 1.2 and a.arcing() and Meshes.arc_paint().emission_energy_multiplier > 1.4)
	ok("and zombies hear the hum", WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.HUM and noise.source == a.get_instance_id()))
	var time := [0.0]
	var lamps: Array[FakeLamp] = []
	for i in 12:
		var lamp := FakeLamp.new()
		lamp.clock = func() -> float: return time[0]
		stage.add_child(lamp)
		lamp.position = a.position + Vector3(0, 0, 15.0 + i * 14.0)
		grid.connect_light(lamp)
		lamps.append(lamp)
	var other := FakeLamp.new()
	other.clock = lamps[0].clock
	stage.add_child(other)
	other.position = grid.stations["red_mesa"].position + Vector3(0, 0, 20)
	grid.connect_light(other)
	var pass_time := func(seconds: float) -> void:
		for i in int(seconds / 0.02):
			time[0] += 0.02
			grid.advance(0.02)
	# The lever.
	var handle: Node3D = a.lever.get_child(0)
	var up := handle.rotation.x
	ok("the lever takes it down", grid.flip_breaker("north_valley") and not grid.is_substation_online("north_valley") and said == [["north_valley", false]])
	ok("with a loud bang", WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.BREAKER and noise.radius >= 60.0) and grid.audio.played.get("trip", 0) == 1)
	ok("the hum stops with it", not WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.HUM and noise.source == a.get_instance_id() and noise.until > WorldStimuli.now()))
	for i in 30:
		a._process(0.02)
	ok("the handle swings from up to down", absf(up - Meshes.LEVER_UP) < 0.01 and absf(handle.rotation.x - Meshes.LEVER_DOWN) < 0.01)
	ok("the beacon turns red and the arcs die", a.beacon_color() != Meshes.ONLINE and not a.arcing())
	ok("the last lamp is still lit", lamps[-1].powered)
	pass_time.call(2.2)
	var order := true
	for i in range(1, lamps.size()):
		order = order and lamps[i].turned >= lamps[i - 1].turned
	var span := lamps[-1].turned - lamps[0].turned
	ok("the dark runs outwards, lamp by lamp", lamps.all(func(lamp: FakeLamp) -> bool: return not lamp.powered) and order and lamps[-1].turned >= 0.8 and lamps[-1].turned <= 2.0 and span > 0.6, "%.2f s to %.2f s" % [lamps[0].turned, lamps[-1].turned])
	ok("lamps of the others stay on", other.powered and grid.is_substation_online("red_mesa"))
	time[0] = 0.0
	ok("the lever brings it back", grid.flip_breaker("north_valley") and grid.is_substation_online("north_valley") and said[-1] == ["north_valley", true])
	pass_time.call(2.2)
	ok("and the light runs out again", lamps.all(func(lamp: FakeLamp) -> bool: return lamp.powered) and lamps[-1].turned > lamps[0].turned)
	# The coils.
	said.clear()
	for i in 12:
		a.coils[1].strike(a.coils[1].global_position, Vector3.BACK, 1.0, &"shot")
	ok("shots wear a coil without tripping it at once", grid.is_substation_online("north_valley") and a.coils[1].health < 10.0 and grid.repair_cost("north_valley") > 0, a.coils[1].health)
	a.coils[1].strike(a.coils[1].global_position, Vector3.BACK, 1.0, &"shot")
	ok("a burnt-out coil takes it down", not grid.is_substation_online("north_valley") and said == [["north_valley", false]] and grid.get_substation_states()["north_valley"]["cause"] == "coils")
	ok("and the lever will not hold", not grid.flip_breaker("north_valley") and not grid.is_substation_online("north_valley"))
	var cost := grid.repair_cost("north_valley")
	ok("too little scrap mends nothing", cost > 1 and not grid.repair_substation("north_valley", cost - 1) and not grid.is_substation_online("north_valley"), cost)
	var purse := [cost + 5]
	grid.scrap = func() -> int: return purse[0]
	grid.spend_scrap = func(amount: int) -> bool:
		if purse[0] < amount:
			return false
		purse[0] -= amount
		return true
	ok("enough of it does", grid.pay_for_repair("north_valley") and purse[0] == 5 and grid.is_substation_online("north_valley") and a.coil_share() == 1.0 and a.breaker_up and said[-1] == ["north_valley", true])
	a._process(0.02)
	ok("the beacon is green again", a.beacon_color() == Meshes.ONLINE and a.arcing())
	ok("nothing is left to mend", not grid.repair_substation("north_valley") and grid.repair_cost("north_valley") == 0)
	pass_time.call(2.2)
	var fires := _fires(stage, 0.0, 0.0)
	fires.ignite_at(a.coils[0].global_position + Vector3(0, -1.2, 0), 0.0, 1.0, "fuel")
	_run(fires, 8.0)
	ok("fire wears the coils", a.coils[0].health < 95.0, a.coils[0].health)
	fires.free()
	grid.blast(a.global_position + Vector3(0, 1, 0), 9.0, 8.0)
	ok("a big blast trips it", not grid.is_substation_online("north_valley"))
	ok("a free repair is allowed for scripts", grid.repair_substation("north_valley"))
	# The API, and lightning.
	pass_time.call(2.2)
	said.clear()
	ok("trigger_blackout without a cascade darkens all at once", grid.trigger_blackout("north_valley", false) and lamps.all(func(lamp: FakeLamp) -> bool: return not lamp.powered))
	ok("only once", not grid.trigger_blackout("north_valley") and said.size() == 1)
	ok("a tripped one needs the cabinet, not the lever", not grid.flip_breaker("north_valley") and grid.repair_substation("north_valley", grid.repair_cost("north_valley")))
	ok("lightning beside it takes it down", grid.lightning_strike(grid.stations["harbor_basin"].global_position + Vector3(12, 0, 0)) and not grid.is_substation_online("harbor_basin") and grid.get_substation_states()["harbor_basin"]["cause"] == "lightning")
	ok("lightning elsewhere does not", not grid.lightning_strike(Vector3(5000, 0, 5000)))
	# What friends send.
	var row := grid.row_of("harbor_basin")
	row["on"] = true
	ok("a friend's repair counts here", grid.follow(4, row) and grid.is_substation_online("harbor_basin"))
	ok("nonsense does not", not grid.follow(4, {"id": "harbor_basin", "on": false, "hp": [NAN, 1, 2]}) and not grid.follow(4, {"id": 7}) and not grid.follow(4, null) and grid.is_substation_online("harbor_basin"))
	# What is shot at is told, a few times a second and not for every bullet.
	var told: Array[Dictionary] = []
	var was := grid.tell
	grid.tell = func(each: Dictionary) -> void: told.append(each)
	for i in 5:
		grid.stations["harbor_basin"].coils[0].wear(2.0)
	pass_time.call(1.0)
	ok("scorched coils are told, once", told.size() == 1 and told[0]["on"] and int(told[0]["hp"][0]) < 100, told)
	grid.repair_substation("harbor_basin")
	pass_time.call(1.0)
	told.clear()
	grid.stations["harbor_basin"].coils[1].wear(20.0)
	var theirs := grid.row_of("harbor_basin")
	theirs["hp"] = [60, 100, 100]
	grid.follow(5, theirs)
	pass_time.call(1.0)
	ok("a friend's hits do not undo those not told yet", told.size() == 1 and told[0]["hp"] == [60, 80, 100], told)
	grid.stations["harbor_basin"].coils[1].wear(20.0)
	theirs["hp"] = [100, 100, 100]
	grid.follow(5, theirs)
	ok("but a repair does", not grid.needs_repair("harbor_basin"))
	grid.tell = was
	grid.repair_substation("harbor_basin")
	# Off and on again before the first wave has arrived.
	pass_time.call(2.2)
	grid.flip_breaker("north_valley")
	pass_time.call(0.6)
	grid.flip_breaker("north_valley")
	pass_time.call(2.4)
	ok("two waves close together end with the light on", lamps.all(func(lamp: FakeLamp) -> bool: return lamp.powered))


# The open world

func _check_world() -> void:
	WorldStimuli.reset()
	var p: Node = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack: Dictionary in p._packs:
		pack["rest"] = 99999.0
	await ticks(10)
	var system := p.get_node_or_null("FireGrid")
	ok("the open world puts it up", system != null and system.fires != null and system.grid != null)
	if system == null:
		return
	var fires: Fires = system.fires
	var grid: Grid = system.grid
	var field: WorldField = p.zone.field
	for id in IDS:
		var at: Vector3 = p.zone.to_local(grid.stations[id].global_position)
		var gap := 0.0
		for corner: Vector2 in [Vector2(-7, -5), Vector2(7, -5), Vector2(-7, 5), Vector2(7, 5), Vector2.ZERO]:
			var spot: Vector3 = p.zone.to_local(grid.stations[id].global_transform * Vector3(corner.x, 0, corner.y))
			gap = maxf(gap, absf(spot.y - field.height_at(spot.x, spot.z)))
		ok("%s stands level on the ground, off the road" % id, gap < 0.5 and at.y > 2.0 and field.roads.gap_at(at.x, at.z) > 8.0, "%.2f m, at %s" % [gap, at.round()])
		ok("with nothing growing in it, and lamps to feed", Plan.clears(field, at.x, at.z) and grid.lights_of(id).x > 5, grid.lights_of(id))
	ok("wires come over from the power line", IDS.all(func(id: String) -> bool: return grid.stations[id].has_node("ServiceWires")))
	# At night in town, where the lamps can be seen to go.
	p.zone.atmosphere.set_time_of_day(0.0)
	await ticks(4)
	p.night_lights.refresh()
	# The player starts too far off for the town to be up.
	var street: Dictionary = field.poi(&"main_street")
	for i in 200:
		p.player.global_position = p.zone.to_global(Vector3(street["x"], street["height"] + 1.0, street["z"]))
		if p.zone.pois.node_of(&"main_street") and p.zone.pois.node_of(&"main_street").has_node("Detail"):
			break
		await ticks(5)
	var detail: Node3D = p.zone.pois.node_of(&"main_street").get_node("Detail")
	var glow: Node = detail.get_node("NightGlow")
	var heads: int = detail.get_meta(&"lamp_heads").size()
	var town := grid.station_of(Vector3.ZERO)
	var pane: MeshInstance3D = p.zone.pois.node_of(&"main_street").get_node_or_null("Shell/Pane")
	ok("the town's lamps are lit at night", p.night_lights.power > 0.5 and heads > 0 and (glow.get_meta(&"out", {}) as Dictionary).is_empty() and p.props.lamps[0].powered, "%d heads, fed by %s" % [heads, town])
	ok("a blackout is called", grid.trigger_blackout(town))
	for i in 60:
		grid.advance(0.04)
	p.props.refresh_lamps()
	ok("every streetlamp in town goes dark", (glow.get_meta(&"out") as Dictionary).size() == heads and not p.night_lights._lights.any(func(light: OmniLight3D) -> bool: return light.visible))
	ok("and the lamps on the poles and posts", grid.lights_of(town).y == 0 and p.props.lamps.filter(func(lamp: Node3D) -> bool: return lamp.pad == &"main_street").all(func(lamp: Node3D) -> bool: return not lamp.powered and not lamp.cone.visible))
	ok("and the windows", pane == null or pane.material_override != null, pane)
	# To the substation, over a move of the floating origin, and mend it with the key.
	var station := grid.stations["red_mesa"]
	grid.flip_breaker("red_mesa")
	for i in 60:
		grid.advance(0.04)
	var spot: Vector3 = p.zone.to_local(station.cabinet_spot())
	var frame: Vector3 = p._frame
	p.player.global_position = p._open_ground(spot + Vector3.UP * 0.3)
	p._snap_footing()
	await ticks(8)
	ok("the substations follow the floating origin", p._frame != frame and p.zone.to_local(station.global_position).distance_to(Vector3(spot.x, station.position.y, spot.z)) < 9.0 and p.player.global_position.distance_to(station.cabinet_spot()) < 2.0, p.player.global_position.distance_to(station.cabinet_spot()))
	p.trading.scrap = 40
	await ticks(2)
	await Facing.about(p, "Repair Substation")
	ok("the cabinet offers a repair", grid.offered().contains("Repair Substation"), grid.offered())
	var cost := grid.repair_cost("red_mesa")
	Input.action_press("interact")
	var waited := 0
	while not grid.is_substation_online("red_mesa") and waited < 600:
		await get_tree().process_frame
		OS.delay_msec(5)
		waited += 1
	Input.action_release("interact")
	ok("holding the key mends it, for scrap", grid.is_substation_online("red_mesa") and p.trading.scrap == 40 - cost, [cost, p.trading.scrap])
	p.player.global_position = station.lever_spot() + Vector3.UP * 0.2
	await ticks(4)
	await Facing.about(p, "Main Breaker")
	ok("the lever has the same key", grid.offered().contains("Main Breaker"), grid.offered())
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	ok("and one press throws it", not grid.is_substation_online("red_mesa"))
	grid.repair_substation("red_mesa")
	# A rifle round from outside the mesh, down the player's own road for shots.
	await ticks(2)
	var coil := station.coils[1]
	var from := station.global_transform * Vector3(0, 1.4, 5.2)
	var through := station.global_transform * Vector3(-4.4, 1.4, 12.0)
	p.player.global_position = from - Vector3.UP * 1.4
	await ticks(2)
	p.player._pick_combat_target(from, from.direction_to(coil.global_position), 60.0, 0.1)
	ok("a shot at a coil meets it", p.player._wall_hit.get("collider") == coil, p.player._wall_hit.get("collider"))
	p.player.global_position = through - Vector3.UP * 1.4
	await ticks(2)
	p.player._pick_combat_target(through, through.direction_to(station.coils[0].global_position), 60.0, 0.1)
	ok("through the chain link too", p.player._wall_hit.get("collider") == station.coils[0], p.player._wall_hit.get("collider"))
	p.player._shot_end(null, through, through.direction_to(station.coils[0].global_position), 60.0)
	ok("and hurts it", station.coils[0].health < 100.0, station.coils[0].health)
	# What the land has to burn, and what sets it alight.
	var brush := Vector3.INF
	for i in 200:
		var at := Vector3(station.position.x + 40.0 + i * 3.0, 0, station.position.z + 30.0)
		at.y = p.zone.height_at(at.x, at.z)
		if system._fuel_at(at) > 0.3:
			brush = at
			break
	ok("dry brush burns", brush.is_finite(), brush)
	var road := field.roads.point(field.roads.line(&"red_mesa_highway")["first"] + 40)
	var sea := Vector3(0, 0, 4300)  # Open water, well past the quay.
	var others := [system._fuel_at(road), system._fuel_at(p.Places.camp()), system._fuel_at(station.position), system._fuel_at(sea)]
	ok("roads, the camp, the yard and the sea do not", others == [0.0, 0.0, 0.0, -1.0], others)
	p.player.global_position = p._open_ground(brush + Vector3(12, 0.5, 0))
	fires.set_rain_intensity(0.0)
	await ticks(3)
	p.throwables.ignite(p.zone.to_global(brush))
	await ticks(40)
	ok("a molotov lights the brush", fires.active_cells().any(func(cell: Cell) -> bool: return cell.source_kind == "molotov"), fires.active_count())
	fires.clear()
	await ticks(40)  # They are looked for every half second, and only those that stand.
	var barrel: Node3D = p.props.barrels.filter(func(each: Node3D) -> bool: return each.is_in_group("barrels") and system._burns(each.global_position))[0]
	ok("a burst barrel leaves a fire", barrel.is_connected("burst", system._on_barrel_burst))
	barrel.burst.emit(barrel)
	ok("where it stood", fires.active_cells().any(func(cell: Cell) -> bool: return cell.source_kind == "barrel" and cell.global_position.distance_to(barrel.global_position) < 6.0), fires.active_count())
	fires.clear()
	var health: float = p.player.health
	fires.ignite_at(p.player.global_position, 0.0, 1.0, "fuel")
	for i in 20:
		fires.advance(0.1)
	ok("fire hurts the player", p.player.health < health, [health, p.player.health])
	fires.clear()
	p.queue_free()
	await ticks(2)
