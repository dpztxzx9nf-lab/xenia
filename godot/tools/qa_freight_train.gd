extends "res://tools/qa_open_world.gd"
## The looping diesel freight: five cars on the 24 km rail, deck carry, cab controls,
## cargo crates, level crossings, WorldStimuli and the grid-power hooks.
## timeout 90 godot --headless --path godot res://tools/qa_freight_train.tscn -- --no-signin

const MeshKit := preload("res://scripts/train/freight_train_mesh.gd")
const Manager := preload("res://scripts/train/freight_train_manager.gd")

var train: Manager
var density: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	WorldStimuli.reset()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	density = p.get_node_or_null("WorldDensity")
	train = p.get_node_or_null("FreightTrain")
	ok("PLAY raises the freight on the rail loop", train != null and density != null and density.rail != null)
	if train == null or density == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	_check_consist()
	await _check_follow()
	await _check_carry()
	await _check_cab()
	await _check_crates()
	await _check_crossings()
	_check_stimuli()
	await _check_grid()
	_check_hooks()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_consist() -> void:
	ok("five articulated units", train.cars.size() == 5, train.cars.size())
	var kinds: Array = train.cars.map(func(car: Object) -> int: return car.kind)
	ok("loco, two flatbeds, boxcar, caboose", kinds == [MeshKit.Kind.LOCO, MeshKit.Kind.FLATBED, MeshKit.Kind.FLATBED, MeshKit.Kind.BOXCAR, MeshKit.Kind.CABOOSE], kinds)
	ok("the loop is the 24 km railway", density.plan.rail_length() > 20000.0, "%.0f m" % density.plan.rail_length())
	_check_on_rail("spawned")


func _check_on_rail(when: String) -> void:
	var worst := 0.0
	var spacing_ok := true
	for i in train.cars.size():
		var car = train.cars[i]
		var want: Transform3D = density.plan.rail_transform(car.metres)
		var gap: float = Vector2(car.position.x - want.origin.x, car.position.z - want.origin.z).length()
		worst = maxf(worst, gap)
		if i > 0:
			var prev = train.cars[i - 1]
			var along: float = absf(prev.metres - car.metres)
			var expect: float = prev.half() + 1.15 + car.half()
			spacing_ok = spacing_ok and absf(along - expect) < 0.35
	ok("%s: every car sits on rail_transform(metres)" % when, worst < 1.6, "worst %.2f m off the centre line" % worst)
	ok("%s: arc-length spacing holds the couplers" % when, spacing_ok)


func _check_follow() -> void:
	var was: float = train.head_metres
	train.speed = Manager.CRUISE
	train.throttle = Manager.Throttle.CRUISE
	for i in 24:
		await get_tree().physics_frame
	ok("the consist runs along the loop", train.head_metres > was + 2.0 or train.head_metres < was, "%.1f -> %.1f" % [was, train.head_metres])
	_check_on_rail("under way")
	var loco = train.cars[0]
	var ahead: Transform3D = density.plan.rail_transform(loco.metres + 4.0)
	var facing: Vector3 = -loco.global_basis.z
	var rail_way: Vector3 = (ahead.origin - loco.position).normalized()
	ok("the locomotive faces the way the rails run", facing.dot(rail_way) > 0.82, facing.dot(rail_way))


func _check_carry() -> void:
	train.set_throttle(Manager.Throttle.STOP)
	for i in 40:
		if train.speed < 0.05:
			break
		await get_tree().physics_frame
	var bed = train.cars[1]
	var stand: Vector3 = bed.to_global(Vector3(0, bed.deck_y + 0.08, 0))
	p.player.global_position = stand
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	ok("a rider can stand on a flatbed", bed.on_deck(p.player.global_position), p.player.global_position)
	var rider_was: Vector3 = p.player.global_position
	var bed_was: Vector3 = bed.global_position
	train.set_throttle(Manager.Throttle.CRUISE)
	train.speed = Manager.CRUISE
	for i in 20:
		await get_tree().physics_frame
	var rider_moved: float = p.player.global_position.distance_to(rider_was)
	var bed_moved: float = bed.global_position.distance_to(bed_was)
	ok("deck carry moves the rider with the flatbed", rider_moved > 1.5 and absf(rider_moved - bed_moved) < 1.8, "rider %.2f m, deck %.2f m" % [rider_moved, bed_moved])
	ok("the rider stays on the deck", bed.on_deck(p.player.global_position), bed.to_local(p.player.global_position))


func _check_cab() -> void:
	train.set_throttle(Manager.Throttle.CRUISE)
	var loco = train.cars[0]
	p.player.global_position = loco.to_global(Vector3(0.0, loco.deck_y + 0.08, 5.2))
	p.player.velocity = Vector3.ZERO
	await ticks(6)
	ok("the cab is a place a driver can stand", loco.in_cab(p.player.global_position), loco.to_local(p.player.global_position))
	train.cycle_throttle()
	ok("cab throttle steps down to slow", train.throttle == Manager.Throttle.SLOW, train.throttle)
	train.emergency_brake()
	ok("emergency brake orders a stop", train.throttle == Manager.Throttle.STOP)
	for i in 180:
		if train.speed < 0.05:
			break
		await get_tree().physics_frame
	ok("the train actually slows to a halt", train.speed < 0.08, train.speed)
	WorldStimuli.reset()
	train.sound_horn()
	ok("the air horn sounds", train.horn_left > 0.0)
	var heard := WorldStimuli.strongest(p.player.global_position)
	ok("the horn is a WorldStimuli noise", heard != null and heard.kind == WorldStimuli.Kind.HORN, heard.kind if heard else "none")
	train._set_headlamp(true)
	var lens: MeshInstance3D = loco.get_node("HeadLens")
	ok("headlamp lens glow sits above the AgX cut", train.headlamp and lens.material_override.emission_energy_multiplier > WorldGrade.GLOW_FROM, lens.material_override.emission_energy_multiplier)
	var was_lamp: bool = train.headlamp
	train.toggle_headlamp()
	ok("the high-beam headlamp toggles", train.headlamp != was_lamp and loco.headlamp_on() == train.headlamp)
	train.toggle_headlamp()
	train.set_throttle(Manager.Throttle.CRUISE)
	train.speed = Manager.CRUISE


func _check_crates() -> void:
	ok("flatbeds and the boxcar carry searchable crates", train.crates.size() >= 6, train.crates.size())
	var crate: Dictionary = train.crates[0]
	var node: Node3D = crate["node"]
	p.player.global_position = node.global_position + Vector3(0, 0.9, 1.1)
	await ticks(3)
	var cash_was := 0
	var scrap_was := 0
	if p.trading:
		cash_was = int(p.trading.cash)
		scrap_was = int(p.trading.scrap)
	var ammo_was := 0
	if p.player.has_method("ammo_text"):
		ammo_was = 1
	var loot: Dictionary = train.search_crate(crate)
	ok("a cargo crate loots cleanly", not loot.is_empty() and crate["taken"], loot)
	ok("the crate lid opens", (crate["lid"] as MeshInstance3D).rotation_degrees.x < -20.0)
	var paid: bool = loot.get("kind", "") in ["scrap", "cash", "ammo", "supplies"]
	ok("loot is scrap, cash, ammo or supplies", paid, loot)
	if p.trading and loot.get("kind") == "cash":
		ok("cash loot reaches the purse", int(p.trading.cash) >= cash_was + int(loot.get("cash", 0)))
	elif p.trading and loot.get("kind") == "scrap":
		ok("scrap loot reaches the purse", int(p.trading.scrap) >= scrap_was + int(loot.get("scrap", 0)))
	else:
		ok("ammo or supplies still count as a clean loot", paid, ammo_was)
	var again: Dictionary = train.search_crate(crate)
	ok("an emptied crate stays empty until the next lap", again.is_empty())
	train.cars[1].refill()
	ok("crates respawn for the next lap", not crate["taken"])


func _check_crossings() -> void:
	var highways: Array = train.highway_crossings()
	ok("the loop has highway level crossings", highways.size() >= 3, highways.size())
	var index: int = highways[0]
	var at: float = train.crossing_metres(index)
	# Sit the locomotive short of the crossing so the approach claims it.
	train.place_at(at - 90.0)
	await ticks(2)
	ok("approaching a level crossing activates the warning", density.rail.is_active(index), "crossing %d at %.0f m, head %.0f" % [index, at, train.head_metres])
	# Put the whole consist past the crossing, then let the manager release it.
	train.place_at(at + train.consist_length() + 40.0)
	await ticks(2)
	ok("clearing the crossing releases the warning", not density.rail.is_active(index), "head %.0f rear %.0f" % [train.head_metres, train.rear_metres()])


func _check_stimuli() -> void:
	WorldStimuli.reset()
	train.horn_left = 0.0
	train.speed = Manager.CRUISE
	train.set_throttle(Manager.Throttle.CRUISE)
	train._engine_wait = 0.0
	train._stimuli()
	var heard := WorldStimuli.strongest(train.cars[0].global_position)
	ok("a moving train emits engine rumble", heard != null and heard.kind == WorldStimuli.Kind.ENGINE, heard.kind if heard else "none")
	train._set_headlamp(true)
	train._stimuli()
	ok("the headlamp reports a WorldStimuli beam", WorldStimuli.has_beam(train.cars[0].get_instance_id()))


func _check_grid() -> void:
	train.set_grid_powered(true)
	train.set_throttle(Manager.Throttle.CRUISE)
	train.speed = Manager.CRUISE
	train.set_grid_powered(false)
	ok("a blackout orders the train to stop", train.throttle == Manager.Throttle.STOP and not train.grid_powered)
	for i in 70:
		if train.speed < 0.05:
			break
		await get_tree().physics_frame
	ok("set_grid_powered(false) strands the train", train.speed < 0.08, train.speed)
	var stuck: float = train.head_metres
	await ticks(10)
	ok("a stranded train stays put", absf(train.head_metres - stuck) < 0.4, train.head_metres - stuck)
	train.set_grid_powered(true)
	ok("set_grid_powered(true) restores throttle", train.grid_powered and train.throttle != Manager.Throttle.STOP, train.throttle)
	for i in 30:
		await get_tree().physics_frame
	ok("the train resumes after power returns", train.speed > 1.0, train.speed)


func _check_hooks() -> void:
	var at: Vector3 = train.get_train_world_pos()
	ok("get_train_world_pos is a world place on the loop", at.is_finite() and Vector2(at.x, at.z).length() > 10.0, at)
	train.load_player_cargo({"scrap": 5, "cash": 12, "ammo": 1, "supplies": 2})
	ok("load_player_cargo keeps a haul for the Market Dock", int(train.cargo["scrap"]) >= 5 and int(train.cargo["cash"]) >= 12, train.cargo)
