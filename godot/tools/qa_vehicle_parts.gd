extends "res://tools/qa_open_world.gd"
## Parts for vehicles: found, carried, put in a trunk, bolted on at the garage of a base, and what each
## of them does. Played alone in the real world, with saves of its own.
## godot --headless --path godot res://tools/qa_vehicle_parts.tscn -- --no-signin [--part=rules|drive|world]
## With --shots=DIR under xvfb it also takes pictures.

const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Meshes := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const Fittings := preload("res://scripts/vehicle_gear/vehicle_fittings.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Wrecks := preload("res://scripts/world_gen/searchable_wrecks.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")

var part := ""
var shots := ""


func _ready() -> void:
	Engine.max_fps = 0
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--part="):
			part = word.trim_prefix("--part=")
		if word.begins_with("--shots="):
			shots = word.trim_prefix("--shots=")
	if shots != "":
		RenderingServer.render_loop_enabled = false  # Only what is saved is drawn. Needs --fixed-fps.
	Fittings.path = "user://qa_vehicle_parts_%d.json" % OS.get_process_id()
	BaseSave.path = "user://qa_vehicle_parts_base_%d.cfg" % OS.get_process_id()
	if part in ["", "rules"]:
		_check_rules()
		_check_save()
		_check_ground()
		_check_state()
	if part in ["", "drive"]:
		await _check_drive()
	if part in ["", "world"]:
		await _check_world()
	for path: String in [Fittings.path, BaseSave.path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("%s  qa_vehicle_parts, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


# Numbers

func _check_rules() -> void:
	var all: Array = Parts.PARTS.keys()
	ok("every part has one place", all.all(func(id: String) -> bool: return Parts.slot_of(id) != "") and Parts.CHOICES.values().reduce(func(sum: int, list: Array) -> int: return sum + list.size(), 0) == all.size())
	ok("a build fits in its bits", Parts.CHOICES.values().all(func(list: Array) -> bool: return list.size() <= Parts.MASK) and 1 << Parts.SLOTS.size() * Parts.BITS == Parts.MOST + 1)
	var wrong: Array = []
	for id: String in all:
		for other: String in all:
			var build := Parts.with(Parts.with(0, other), id)
			if Parts.at(build, Parts.slot_of(id)) != id or Parts.slot_of(id) != Parts.slot_of(other) and Parts.at(build, Parts.slot_of(other)) != other:
				wrong.append([id, other])
		if Parts.without(Parts.with(0, id), Parts.slot_of(id)) != 0 or Parts.of_word(Parts.word_of(id)) != id:
			wrong.append(id)
	ok("builds keep each part in its place", wrong.is_empty(), wrong)
	ok("words of propane are no parts", Parts.of_word(0) == "" and Parts.of_word(2) == "" and Parts.of_word(99) == "")
	var worse: Array = []
	for id: String in all:
		var row: Dictionary = Parts.PARTS[id]
		for good: String in ["ram", "fuel", "pull", "top"]:
			if float(row.get(good, 1.1)) <= 1.0:
				worse.append([id, good])
		for less: String in ["keep", "hurt", "noise"]:
			if float(row.get(less, 0.9)) >= 1.0:
				worse.append([id, less])
		if Parts.good_of(id).is_empty() or row["scrap"] == 0 and row["often"] == 0.0:
			worse.append(id)
	ok("each part is good for something, harms nothing and can be had", worse.is_empty(), worse)
	ok("what does not fit is left out", Parts.checked(Parts.build_of(["ram_plow", "steel_plates", "supercharger"]), "dirt_bike") == Parts.build_of(["steel_plates"]) and Parts.checked(-4, "pickup_truck") == 0 and Parts.checked(Parts.MOST + 1, "pickup_truck") == 0 and Parts.checked(Parts.MOST, "pickup_truck") == 0)
	var mine := Parts.build_of(["bull_bar", "roof_rack"])
	var theirs := Parts.build_of(["ram_plow", "chains"])
	ok("one build over another", Parts.over(mine, theirs) == Parts.build_of(["bull_bar", "roof_rack", "chains"]))
	# The old garage: 62% of any damage, 35% of that in front, 2.09 times as hard, 140 of fuel, 4 slots.
	for kind: String in Parts.WHEELED:
		var old := Parts.from_old({"armor": true, "fuel": true, "trunk": true}, kind)
		ok("old upgrades of a %s do at least as much" % kind, Parts.checked(old, kind) == old and Parts.scale(old, "hurt") <= 0.62 and Parts.scale(old, "keep") <= 0.35 and Parts.scale(old, "ram") >= 2.09 and Parts.scale(old, "fuel") >= 1.4 and Parts.more_slots(old) >= 4, Parts.parts_of(old))
	var air := Parts.from_old({"armor": true, "fuel": true, "trunk": true}, Parts.HELI)
	ok("and those of a helicopter", Parts.checked(air, Parts.HELI) == air and Parts.scale(air, "hurt") <= 0.62 and Parts.scale(air, "fuel") >= 1.4 and Parts.more_slots(air) >= 4)
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var found := {}
	for i in 2000:
		found[Parts.find(dice)] = int(found.get(Parts.find(dice), 0)) + 1
	ok("everything that is not made turns up", all.all(func(id: String) -> bool: return (float(Parts.PARTS[id]["often"]) > 0.0) == found.has(id)), found)
	var trunk := Trunk.new(6)
	ok("a trunk of six holds two of three slots", trunk.add("car_roof_rack") == 1 and trunk.add("car_bull_bar") == 1 and trunk.used() == 6 and trunk.add("medkit") == 0 and trunk.add("car_muffler") == 0)
	var again := Trunk.new(6)
	again.load_rows(trunk.pack_rows())
	ok("and reads them back", again.used() == 6 and again.find("car_bull_bar") == 1)
	var pack := Trunk.new(16)
	pack.on_a_back = true
	ok("no pack takes one", pack.add("car_muffler") == 0 and pack.add("medkit") == 1)


func _check_save() -> void:
	var world := Node3D.new()
	add_child(world)
	var file := FileAccess.open(Fittings.path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"me": {"town_hub": {"armor": true, "fuel": false, "trunk": true}}, "you": {"town_hub": {"armor": true, "fuel": true, "trunk": true}}}))
	file.close()
	var first := Fittings.new()
	world.add_child(first)
	first.setup(world, "me")
	var got := first.build_of("town_hub")
	ok("an old save comes over", Parts.at(got, "armor") == "steel_plates" and Parts.at(got, "roof") == "roof_rack" and Parts.at(got, "tank") == "", Parts.parts_of(got))
	first.put_up("supercharger")
	first.put_up("supercharger")
	first.hold("chains")
	var second := Fittings.new()
	world.add_child(second)
	second.setup(world, "me")
	ok("the new save is read back the same", second.build_of("town_hub") == got and second.shelf == first.shelf and second.held == "chains", [second.shelf, second.held])
	var other := Fittings.new()
	world.add_child(other)
	other.setup(world, "you")
	ok("somebody else's stays theirs", Parts.at(other.build_of("town_hub"), "tank") == "long_tank" and other.shelf.is_empty())
	world.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Fittings.path))


func _check_ground() -> void:
	var loot := Loot.new()
	var spot := Vector3(10, 2, 10)
	ok("a part is laid down for everybody", loot.lay(["car_ram_plow", 1], [10.5, 2.0, 10.2], spot) and loot.things.size() == 1)
	ok("nothing else is, nor from afar", not loot.lay(["cash", 500], [10, 2, 10], spot) and not loot.lay(["gun", 1, "m4", 4], [10, 2, 10], spot) and not loot.lay(["car_ram_plow", 1], [90, 2, 10], spot) and not loot.lay(["car_nonsense", 1], [10, 2, 10], spot) and not loot.lay("x", null, spot))
	ok("over an edge it may fall further than one can reach", loot.lay(["car_chains", 1], [10.5, -3.5, 10.0], spot) and loot.take(loot.things.keys()[-1], 5, Vector3(10, -3.5, 10)))
	loot.spill([["medkit", 1]], spot, spot + Vector3.RIGHT)
	loot.tick(Loot.STAYS + 1.0)
	ok("it waits longer than small things", loot.things.size() == 1, loot.things)
	var told: Array = loot.whole()
	var heard := Loot.checked(told[1]["things"])
	ok("and is told with its age", heard.size() == 1 and heard.values()[0]["age"] > Loot.STAYS, heard)
	ok("the first to ask has it", loot.take(1, 5, spot) and not loot.take(1, 6, spot))
	for i in Loot.MOST_BIG + 5:
		loot.lay(["car_chains", 1], [10.0, 2.0, 10.0], spot)
	ok("they do not pile up for ever", loot.things.size() == Loot.MOST_BIG)


func _check_state() -> void:
	var car := Buggy.new()
	car.set_class("pickup_truck")
	add_child(car)
	ok("a bare vehicle says nothing of parts", not car.get_network_state().has("m"))
	var build := Parts.build_of(["bull_bar", "heavy_plates", "mud_tires"])
	car.wear(build)
	var state := car.get_network_state()
	ok("a built one does", int(state.get("m", 0)) == build and int(Sync.checked(state)["m"]) == build)
	for junk: Variant in [-1, "5", 1e12, INF, [3]]:
		var bad := state.duplicate()
		bad["m"] = junk
		ok("nonsense is refused", Sync.checked(bad).is_empty(), junk)
	ok("asks are read with care", Sync.build_in("parts77") == 77 and Sync.build_in("partsx") == -1 and Sync.build_in("parts99999999999999") == -1 and not Sync.can_refit("parts5", 3) and Sync.can_refit("parts5", 0))
	var other := Buggy.new()
	other.set_class("pickup_truck")
	other.class_fixed = true
	add_child(other)
	other.fit_own(Parts.build_of(["roof_rack", "scrap_plates"]))
	state["p"] = Sync.pack(Vector3(0, 1, 0), 0.001)
	other.apply_network_state(state)
	ok("parked, both players' parts are on it, and the one before wins", other.parts == Parts.over(build, other.own_parts), Parts.parts_of(other.parts))
	ok("they can be seen", Meshes.on(other, "heavy_plates") and Meshes.on(other, "roof_rack") and Meshes.on(other, "mud_tires") and not Meshes.on(other, "scrap_plates"))
	other.take_over()
	ok("at the wheel this player's own win", Parts.at(other.parts, "armor") == "scrap_plates" and Parts.at(other.parts, "front") == "bull_bar", Parts.parts_of(other.parts))
	other.wear(0)
	ok("bare again", not Meshes.on(other, "roof_rack") and other.damage_scale == 1.0 and other.ram_power == 1.0 and other.fuel_max == 100.0 and other.body.engine_pull == 1.0 and other.noise == 1.0)
	car.free()
	other.free()


# What they do to the drive

## A long flat yard, and a car on it with this build. Returns how it did.
func _run(kind: String, build: int) -> Dictionary:
	var car := Buggy.new()
	car.set_class(kind)
	car.flat_ground = true
	add_child(car)
	car.wear(build)
	car.global_position = Vector3(0, 0.5, 0)
	car.settle()
	car.fuel = 100.0
	car.engine = car.Engine_.ON
	car.autopilot = [0.0, 0.0, 0.0, false]
	await ticks(60)
	car.autopilot = [1.0, 0.0, 0.0, false]
	var out := {}
	for i in 1200:
		await get_tree().physics_frame
		if not out.has("to20") and car.speed > 20.0:
			out["to20"] = i / 60.0
		out["top"] = maxf(float(out.get("top", 0.0)), car.speed)
	car.free()
	await ticks(2)
	return out


func _check_drive() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	add_child(ground)
	await ticks(3)
	for kind: String in ["pickup_truck", "muscle_car", "dune_buggy", "dirt_bike"]:
		var bare := await _run(kind, 0)
		var built := await _run(kind, Parts.build_of(["intake" if kind == "dirt_bike" else "supercharger"]))
		ok("the engine part of a %s is felt" % kind, built.get("to20", 99.0) < bare.get("to20", 99.0) and built["top"] > bare["top"] * (1.0 if kind == "dirt_bike" else 1.02), [bare, built])
		ok("but it stays within what a world allows", built["top"] <= float(load("res://scripts/vehicles/vehicle_profiles.gd").of(kind)["boost_top"]) + 0.5, built["top"])
		var heavy := await _run(kind, Parts.checked(Parts.build_of(["ram_plow", "heavy_plates", "roof_rack", "long_tank", "run_flats", "muffler"]), kind))
		ok("and what has nothing to do with driving changes nothing", absf(heavy["top"] - bare["top"]) < 0.05, [bare, heavy])
	var car := Buggy.new()
	car.set_class("pickup_truck")
	add_child(car)
	car.global_position = Vector3(0, 0.5, 0)
	await ticks(5)
	car.wear(Parts.build_of(["run_flats"]))
	car._pop_tire(0)
	var tough: float = car.body.tire_grip[0]
	car.wear(0)
	ok("a flat is harmless on run-flats and bad without", tough > 0.8 and car.body.tire_grip[0] < 0.4, [tough, car.body.tire_grip[0]])
	car.health = 100.0
	car.velocity = Vector3.ZERO
	car.apply_vehicle_damage(20.0)
	var lost := 100.0 - car.health
	car.health = 100.0
	car.wear(Parts.build_of(["ram_plow", "heavy_plates"]))
	car.velocity = -car.global_basis.z * 10.0
	car.apply_vehicle_damage(20.0)
	var ahead := 100.0 - car.health
	car.health = 100.0
	car.velocity = car.global_basis.z * 10.0
	car.apply_vehicle_damage(20.0)
	ok("armor takes its share, a plow more in front", ahead < lost * 0.2 and absf((100.0 - car.health) - lost * 0.48) < 0.3, [lost, ahead, 100.0 - car.health])
	car.velocity = Vector3.ZERO
	car.wear(Parts.build_of(["chains"]))
	ok("chains hold on snow only", car.body.parts_grip.has("snow") and not car.body.parts_grip.has("asphalt"))
	car.free()
	ground.free()
	await ticks(2)


# In the world

func _check_world() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	p.process_mode = Node.PROCESS_MODE_INHERIT
	var bases: Node3D = p.player_bases
	var spot := Places.stand([&"camp", 48.0, 36.0])
	for guess: Vector3 in [spot, Places.stand([&"main_street", 70.0, 55.0]), Places.stand([&"timber_lodge", 40.0, 30.0]), Vector3(90.0, Places.height_at(90.0, 70.0), 70.0)]:
		if bool(bases.valid_surface(guess)["ok"]):
			spot = guess
			break
	put(spot)
	await ticks(10)
	ok("a base stands", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	p.trading.add_scrap(600, "", true)
	p.trading.add_hardware(9000, "", true)
	for kind: String in ["generator", "garage"]:
		bases.place_or_upgrade(kind, bases.snap_bay_for(kind))
	ok("with a garage", bases._garage_pad() != Vector3.INF, bases.last_error)
	await ticks(20)
	clear_all()
	var truck: Node3D = p.buggies["town_hub"]
	var pad: Vector3 = p.zone.to_global(bases._garage_pad())
	truck.global_position = pad + Vector3.UP * 0.5
	truck.settle()
	await ticks(60)
	ok("the truck is on its pad", bases.on_garage(truck), truck.global_position.distance_to(pad))

	# Found: a part lies there, and goes into the hands.
	var nose: Vector3 = -truck.global_basis.z
	put(p.zone.to_local(truck.global_position - nose * 5.0))
	await ticks(20)
	var from: Vector3 = p.player.global_position
	var lies: Node3D = p.logistics.supplies.toss("car_bull_bar", 1, from + Vector3.UP, from + truck.global_basis.x * 1.6)
	await ticks(70)
	await turn_to(lies)
	ok("it is offered with what it does", p.logistics.offered().contains("Carry Bull Bar"), p.logistics.offered())
	await _shot("1_found")
	var weapon: String = p.player.weapon
	await tap("interact")
	ok("it is in the hands, not in the pack", p.part_carrier.carrying() and p.part_carrier.part == "bull_bar" and p.logistics.pack.count("car_bull_bar") == 0 and p.player.hands_full, p.part_carrier.part)
	ok("nothing lies there any more", not is_instance_valid(lies))
	ok("and is saved as held", p.fittings.held == "bull_bar")
	var st := {}
	p._add_to_state(st)
	ok("the others hear of it", Parts.of_word(int(st.get("pt", 0))) == "bull_bar", st.get("pt"))
	await ticks(20)
	await _shot("2_carried")
	p.player.camera_rig.set_first_person(true)
	await ticks(30)
	await _shot("2_carried_other_view")
	p.player.camera_rig.set_first_person(false)
	await ticks(10)

	# Down and up again.
	face(-nose)
	await ticks(10)
	ok("away from everything it can be put down", p.part_carrier.offered().contains("Put Down"), p.part_carrier.offered())
	await tap("interact")
	await ticks(70)
	ok("it lies on the ground again and the gun is back", not p.part_carrier.carrying() and p.fittings.held == "" and p.player.weapon == weapon and p.logistics.supplies.supplies.any(func(one: Node3D) -> bool: return one.item == "car_bull_bar"), p.player.weapon)
	var again: Node3D = p.logistics.supplies.supplies.filter(func(one: Node3D) -> bool: return one.item == "car_bull_bar")[0]
	await turn_to(again)
	await tap("interact")
	ok("and is picked up once more", p.part_carrier.carrying())

	# Onto the truck, by holding the key.
	put(p.zone.to_local(truck.global_position - nose * (float(truck.profile["tail"]) + 1.0)))
	await ticks(20)
	await turn_to(truck.global_position - nose * float(truck.profile["tail"]) + Vector3.UP * 0.9)
	ok("at the truck it is offered to bolt it on", p.part_carrier.offered().contains("Hold to Bolt On"), p.part_carrier.offered())
	ok("nobody gets in with full hands", truck.occupant(0) == null)
	await tap("interact")
	ok("a tap puts it in the trunk", truck.trunk.count("car_bull_bar") == 1 and not p.part_carrier.carrying(), truck.trunk.pack_rows())
	p.logistics.open_trunk(truck)
	await ticks(3)
	ok("the trunk opens", p.logistics.ui_open())
	p.logistics.withdraw(truck.trunk, truck.trunk.find("car_bull_bar"))
	await ticks(5)
	ok("from there it comes back into the hands", p.part_carrier.carrying() and not p.logistics.ui_open() and truck.trunk.count("car_bull_bar") == 0)
	await turn_to(truck.global_position - nose * float(truck.profile["tail"]) + Vector3.UP * 0.9)
	Input.action_press("interact")
	await ticks(130)
	Input.action_release("interact")
	await ticks(5)
	ok("held, it is bolted on", Parts.at(truck.parts, "front") == "bull_bar" and Meshes.on(truck, "bull_bar") and not p.part_carrier.carrying() and truck.ram_power > 1.5, Parts.parts_of(truck.parts))
	await _shot("3_bolted_on")

	# The shelf, and the screen.
	var station: Array = []
	p.part_carrier.take("supercharger")
	p.part_carrier.shelve()
	ok("one goes on the shelf", p.fittings.shelf.has("supercharger"))
	p.fittings.put_up("crash_bars")
	p.fittings.put_up("heavy_plates")
	var screen: CanvasLayer = bases.garage
	screen.open(truck)
	await ticks(40)
	ok("the screen opens with its own view", screen.is_open() and p._screen_open() and get_viewport().get_camera_3d() == screen.eye)
	await _shot("4_screen_front")
	screen.show_spot("engine")
	await ticks(50)
	ok("it offers what is on the shelf", _button(screen, "do_supercharger") != null and _button(screen, "do_supercharger").text == "Bolt on" and not _button(screen, "do_supercharger").disabled and _button(screen, "do_intake") == null)
	await _shot("5_screen_engine")
	_button(screen, "do_supercharger").pressed.emit()
	await ticks(5)
	ok("the button bolts it on", Parts.at(truck.parts, "engine") == "supercharger" and not p.fittings.shelf.has("supercharger") and truck.body.engine_pull > 1.1)
	ok("and then takes it off", _button(screen, "do_supercharger").text == "Take off")
	var scrap: int = screen.scrap()
	screen.show_spot("roof")
	await ticks(3)
	ok("some are made from scrap", _button(screen, "do_roof_rack").text.contains("scrap"), _button(screen, "do_roof_rack").text)
	_button(screen, "do_roof_rack").pressed.emit()
	await ticks(50)
	ok("which is paid, and the trunk grows", screen.scrap() == scrap - screen.price_of("roof_rack") and truck.trunk.capacity == int(truck.profile["trunk"]) + 4, [scrap, screen.scrap(), truck.trunk.capacity])
	await _shot("6_screen_roof")
	while truck.trunk.add("fuel_can") == 1:
		pass
	screen.refresh()
	ok("the rack stays on while the trunk is too full without it", _button(screen, "do_roof_rack").disabled and _button(screen, "do_roof_rack").text.contains("Empty"), _button(screen, "do_roof_rack").text)
	truck.trunk.slots.clear()
	screen.refresh()
	p.fittings.put_up("cargo_box")
	screen.show_spot("roof")
	screen.bolt_on("cargo_box")
	truck.trunk.add("car_roof_rack")
	while truck.trunk.add("fuel_can") == 1:
		pass
	p.fittings.shelf.erase("roof_rack")
	ok("a part in a full trunk makes its own room", screen.bolt_on("roof_rack") and truck.trunk.used() == truck.trunk.capacity, [truck.trunk.used(), truck.trunk.capacity])
	truck.trunk.slots.clear()
	screen.show_spot("armor")
	await ticks(3)
	_button(screen, "do_heavy_plates").pressed.emit()
	await ticks(50)
	await _shot("7_screen_armor")
	screen.show_spot("tires")
	screen.make("mud_tires")
	ok("what has to be found cannot be made", Parts.at(truck.parts, "tires") == "")
	truck.trunk.add("car_mud_tires")
	screen.refresh()
	_button(screen, "do_mud_tires").pressed.emit()
	await ticks(50)
	ok("one in the trunk can be used too", Parts.at(truck.parts, "tires") == "mud_tires" and truck.trunk.used() == 0)
	await _shot("8_screen_tires")
	screen.show_spot("shelf")
	await ticks(40)
	await _shot("9_screen_shelf")
	ok("the shelf lists what fits another one", _button(screen, "do_crash_bars") != null)
	_button(screen, "do_crash_bars").pressed.emit()
	await ticks(5)
	ok("and hands it out", p.part_carrier.part == "crash_bars" and not screen.is_open() and get_viewport().get_camera_3d() == p.player.camera_rig.camera and not p.player.overlay_locked)
	p.part_carrier.shelve()
	screen.open(truck)
	await ticks(2)
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	Input.parse_input_event(event)
	await ticks(3)
	ok("Escape shuts it", not screen.is_open())
	event = InputEventAction.new()
	event.action = "ui_cancel"
	Input.parse_input_event(event)

	# The prompt of the garage itself.
	put(bases._garage_pad() + Vector3(3.4, 0.2, 3.4))
	for i in 60:
		await ticks(4)
		await look_for("Repair and Refuel")
		if bases.offered().contains("Repair and Refuel"):
			break
	ok("the garage says what holding does", bases.offered().contains("Repair and Refuel"), bases.offered())
	Input.action_press("interact")
	await ticks(70)
	Input.action_release("interact")
	await ticks(3)
	ok("holding the key opens the screen", screen.is_open())
	screen.close()
	await ticks(5)
	p.part_carrier.take("muffler")
	await ticks(3)
	await look_for("on the Shelf")
	await tap("interact")
	ok("with a part in hand it goes on the shelf", p.fittings.shelf.has("muffler") and not p.part_carrier.carrying(), p.fittings.shelf)

	# A car that hits people harder, and what the wreck gives.
	var found := 0
	p.wrecks.rarity_dice.seed = 3
	for i in 400:
		found += int(p.wrecks.finds_of(p.wrecks.wrecks[0]).any(func(row: Array) -> bool: return Parts.is_item(row[0])))
	ok("about a third of the wrecks has a part", found > 100 and found < 180, found)
	ok("everything is written down", FileAccess.get_file_as_string(Fittings.path).contains("_shelf"))

	# All the classes with everything on, out in the world.
	if shots != "":
		await _portraits()
	p.queue_free()
	await ticks(3)


## Two built vehicles out in the daylight, and a helper's view of a carried plow.
func _portraits() -> void:
	p.part_carrier.take("ram_plow")
	await ticks(30)
	await _shot("10_plow_in_hands")
	p.part_carrier.shelve()


func tap(action: String) -> void:
	Input.action_press(action)
	await ticks(3)
	Input.action_release(action)
	await ticks(4)


func _button(screen: Node, spot: String) -> Button:
	for button: Button in screen.find_children("*", "Button", true, false):
		if String(button.get_meta(&"spot", "")) == spot and not button.is_queued_for_deletion():
			return button
	return null


func _shot(title: String) -> void:
	if shots == "":
		return
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [shots, title])
	RenderingServer.render_loop_enabled = false
	await get_tree().physics_frame  # A key pressed between two steps would be missed.
