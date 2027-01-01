extends "res://tools/qa_open_world.gd"
## Fuel, engine wear, fuel cans, repair kits and the trunks, played alone with real keys:
## godot --headless --path godot res://tools/qa_vehicle_logistics.tscn -- --no-signin
## Add --part=ground, air, refuel, trunk, damage, hud or supplies to run one of them, side by side.

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Helicopter := preload("res://scripts/aircraft/helicopter.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const VehicleHud := preload("res://scripts/vehicles/vehicle_hud.gd")
const Logistics := preload("res://scripts/vehicles/vehicle_logistics.gd")
const Save := preload("res://scripts/vehicles/logistics_save.gd")
const PropsCheck := preload("res://tools/qa_interactive_props.gd")
const Lockers := preload("res://scripts/world_gen/poi_stash_locker.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const HURRY := 4
const SAVED := "user://qa_vehicle_logistics.json"
const ROOM := {"dune_buggy": 6, "pickup_truck": 12, "muscle_car": 8, "dirt_bike": 4}

var kit: Logistics
var strip := Vector3.ZERO
var car: Buggy
var craft: Helicopter
var _begun := 0  # Checks that were started, and those that came to their end.
var _ended := 0


func _ready() -> void:
	Engine.max_fps = 0
	seed(7)
	Save.path = SAVED  # Never the player's own.
	_forget()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	kit = p.logistics
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	strip = Places.stand([&"airfield", -80.0, -170.0])
	car = p.buggies["crossroads"]
	craft = p.aircraft.helicopters["airfield"]
	await ticks(20)
	# Four times as many steps a second, each as long as ever: the same drive, sooner.
	Engine.physics_ticks_per_second = 60 * HURRY
	Engine.time_scale = HURRY
	Engine.max_physics_steps_per_frame = 8 * HURRY
	if _part("ground"):
		_begun += 1
		await _check_ground_fuel()
	if _part("air"):
		_begun += 1
		await _check_air_fuel()
	if _part("refuel"):
		_begun += 1
		await _check_pump()
		_begun += 1
		await _check_cans()
	if _part("trunk"):
		_begun += 1
		await _check_trunks()
		_begun += 1
		await _check_screen()
		_begun += 1
		await _check_saving()
	if _part("damage"):
		_begun += 1
		await _check_damage()
	if _part("hud"):
		_begun += 1
		await _check_huds()
	if _part("supplies"):
		_begun += 1
		await _check_supplies()
	ok("every check ran to its end", _begun > 0 and _ended == _begun, [_ended, _begun])
	_forget()
	print("%s  qa_vehicle_logistics fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _forget() -> void:
	for file: String in [SAVED, SAVED + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	await frames(1)
	key(code, false)
	await frames()


## Held for some real time, because that is what the key is timed by.
func hold(code: Key, seconds: float) -> void:
	key(code, true)
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
	key(code, false)
	await frames()


## Wait for something to become true, for so many physics steps at most.
func until(what: Callable, most: int) -> bool:
	for i in most:
		if what.call():
			return true
		await get_tree().physics_frame
	return what.call()


func _fill(vehicle: Node3D, fuel := 100.0, health := 100.0) -> void:
	vehicle.fuel = fuel
	vehicle.health = health
	if vehicle.has_method("apply_tires_mask"):
		vehicle.apply_tires_mask(0)


## A clear stretch of runway with one vehicle on it.
func _line_up(which: Buggy) -> void:
	put(strip + Vector3(0, 0.3, 6))
	which.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), p.zone.to_global(strip + Vector3.UP * 0.5))
	which.settle()
	await ticks(60)


## Stands the player somewhere in a vehicle's own metres.
func _stand(vehicle: Node3D, at: Vector3) -> void:
	p.player.global_position = vehicle.global_transform * at
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	await frames()


func _behind(which: Buggy) -> void:
	await _stand(which, Vector3(0, 0.2, float(which.profile["tail"]) + 0.7))


func _start(which: Buggy) -> void:
	which.enter_seat(p.player, 0)
	which.hotwired = true
	which.engine = Buggy.Engine_.ON
	which.boost = 1.0
	await ticks(4)


# 1. Fuel on the ground

func _check_ground_fuel() -> void:
	await _line_up(car)
	_fill(car, 80.0)
	car.engine = Buggy.Engine_.ON
	await ticks(180)
	ok("nobody aboard, nothing burnt", car.fuel == 80.0, car.fuel)
	await _start(car)
	var spent: Array[float] = []
	for keys: Array in [[], [KEY_W], [KEY_W, KEY_SHIFT]]:
		car.boost = 1.0
		for code: Key in keys:
			key(code, true)
		await ticks(20)
		var from := car.fuel
		await ticks(60)
		spent.append(from - car.fuel)
		for code: Key in keys:
			key(code, false)
		await ticks(4)
	ok("idling sips fuel", spent[0] > 0.0 and spent[0] < 0.1, spent[0])
	ok("full throttle burns more", spent[1] > spent[0] * 3.0, spent[1])
	ok("and boost more again", spent[2] > spent[1] * 1.3, spent[2])
	var rates := {}
	for other: Buggy in p.buggies.values():
		rates[other.vehicle_class] = Condition.burn(other.profile, 1.0)
	var different := {}
	for rate: float in rates.values():
		different[snappedf(rate, 0.001)] = true
	ok("every class burns at its own rate", rates.size() == 4 and different.size() == 4, rates)
	# Low.
	car.exit_vehicle(p.player)
	await _line_up(car)
	await _start(car)
	_fill(car, 14.0)
	var coughs: int = car._damage.coughs
	var hiccup := false
	var words := {}
	key(KEY_W, true)
	for i in 300:
		await get_tree().physics_frame
		hiccup = hiccup or car.condition.power() < 1.0
		words[car.status_label()] = true
	ok("under 15% it warns and sputters", car.is_fuel_low() and not car.is_fuel_empty() and car._damage.coughs > coughs and hiccup, [car._damage.coughs - coughs, words.keys()])
	ok("and says so", words.has("LOW FUEL") and words.has("SPUTTERING"), words.keys())
	ok("but it keeps going", car.speed_mps() > 5.0 if car.has_method("speed_mps") else car.velocity.length() > 5.0, car.velocity.length())
	# Empty.
	car.fuel = 0.02
	ok("it stalls when the tank is dry", await until(func() -> bool: return car.is_fuel_empty() and car.engine == Buggy.Engine_.OFF, 120), [car.fuel, car.engine])
	var fast: float = car.velocity.length()
	await ticks(20)
	ok("rolling on, not stopped dead", car.velocity.length() > fast * 0.6, [fast, car.velocity.length()])
	var heading: float = car.global_rotation.y
	key(KEY_A, true)
	await ticks(50)
	key(KEY_A, false)
	ok("it still steers", absf(wrapf(car.global_rotation.y - heading, -PI, PI)) > 0.05, car.global_rotation.y - heading)
	key(KEY_W, false)
	key(KEY_S, true)
	var steps := 0
	while car.velocity.length() > 0.8 and steps < 400:
		steps += 1
		await get_tree().physics_frame
	key(KEY_S, false)
	ok("and still brakes", steps < 300 and is_finite(car.global_position.length()), steps)
	key(KEY_W, true)
	await ticks(90)
	key(KEY_W, false)
	ok("an empty tank does not drive", car.velocity.length() < 1.0, car.velocity.length())
	car.add_fuel(20.0)
	ok("fuel starts it again", await until(func() -> bool: return car.engine == Buggy.Engine_.ON, 400), car.engine)
	car.exit_vehicle(p.player)
	_ended += 1


# 2. Fuel in the air

func _check_air_fuel() -> void:
	_fill(craft)
	await ticks(60)
	ok("a parked helicopter burns nothing", craft.fuel == 100.0, craft.fuel)
	await _fly_up(240)
	var from: float = craft.fuel
	await ticks(120)
	var hover := from - craft.fuel
	ok("hovering burns fuel", hover > 0.05 and hover < 1.0, hover)
	key(KEY_SPACE, true)
	await ticks(20)
	from = craft.fuel
	await ticks(120)
	ok("climbing burns more", from - craft.fuel > hover * 1.05, [from - craft.fuel, hover])
	key(KEY_SPACE, false)
	craft.fuel = 9.0
	var coughs: int = craft._damage.coughs
	await ticks(400)
	ok("low on fuel it sputters", craft._damage.coughs > coughs and craft.is_fuel_low(), craft._damage.coughs - coughs)
	ok("without dropping out of the sky", craft.velocity.y > -2.0 and not craft.grounded, craft.velocity.y)
	var high: float = craft.altitude
	craft.fuel = 0.01
	ok("the engine stops with the tank dry", await until(func() -> bool: return craft.is_fuel_empty() and not craft.engine_on and craft.gliding(), 200))
	key(KEY_W, true)
	await ticks(90)
	key(KEY_W, false)
	ok("it can still be flown in a glide", craft.velocity.slide(Vector3.UP).length() > 3.0 and craft.rpm > 0.7, [craft.velocity, craft.rpm])
	var worst := 0.0
	var steps := 0
	while not craft.grounded and steps < 6000:
		steps += 1
		worst = minf(worst, craft.velocity.y)
		if craft.altitude < 8.0:
			key(KEY_SPACE, true)  # The flare.
		await get_tree().physics_frame
	key(KEY_SPACE, false)
	ok("coming down slowly from %d m" % high, craft.grounded and worst > -7.0 and steps > 120, [worst, steps])
	ok("with the pilot and the craft in one piece", craft.pilot == p.player and p.player.health > 0.0 and craft.health > 60.0 and craft.global_basis.y.y > 0.85, [p.player.health, craft.health])
	await ticks(60)
	key(KEY_SPACE, true)
	await ticks(400)
	key(KEY_SPACE, false)
	ok("it cannot lift off empty", craft.grounded, craft.altitude)
	ok("and the pilot can step out", craft.leave() and craft.pilot == null)
	_ended += 1


func _fly_up(count: int) -> void:
	await _stand(craft, Vector3(2.1, 0.3, -0.6))
	craft.board(p.player)
	key(KEY_SPACE, true)
	await until(func() -> bool: return craft.altitude > 1.0, 600)
	await ticks(count)
	key(KEY_SPACE, false)
	await ticks(60)


# 3. Refuelling

func _check_pump() -> void:
	var station: Node3D = p.props.stations.filter(func(one: Node3D) -> bool: return one.pad == &"airfield")[0]
	put(station.spot + Vector3(3, 0.3, 3))
	await until(func() -> bool: return station.grounded, 1200)
	for vehicle: Node3D in [car, craft]:
		var air := vehicle == craft
		var off := Basis(Vector3.UP, station.yaw) * Vector3(0, 0.4, 8.0 if air else 3.4)
		var home := vehicle.global_transform
		if air:
			craft.move_to(p.props.to_global(station.position + off))
		else:
			car.global_transform = Transform3D(Basis(Vector3.UP, station.yaw + PI * 0.5), p.props.to_global(station.position + off))
			car.settle()
		await ticks(60)
		_fill(vehicle, 11.0, 35.0)
		p.player.global_position = p.props.to_global(station.position + Basis(Vector3.UP, station.yaw) * Vector3(0.0, 0.3, -1.3))
		p.player.velocity = Vector3.ZERO
		await ticks(12)
		await frames()
		var title: String = "helicopter" if air else "vehicle"
		await look_for("Refuel")
		ok("the pump offers itself to a %s" % title, p.props.hud.offered().contains("Refuel"), [p.props.hud.offered(), vehicle.fuel])
		await tap(KEY_E)
		await until(func() -> bool: return vehicle.is_fuel_full(), 600)
		await ticks(4)
		ok("the pump fills up and mends a %s" % title, vehicle.is_fuel_full() and vehicle.get_fuel_pct() == 100.0 and vehicle.get_engine_health_pct() == 100.0, [vehicle.fuel, vehicle.health])
		if air:
			craft.move_to(home.origin)
			craft.settle()
		else:
			car.global_position += Vector3(0, 0, 60)
	_ended += 1


func _check_cans() -> void:
	await _line_up(car)
	kit.pack.slots.clear()
	kit.pack.add("fuel_can")
	kit.pack.add("repair_kit")
	_fill(car, 30.0, 50.0)
	await _behind(car)
	await look_for("[E] Refuel with Jerry Can")
	ok("the tail offers the can first", kit.offered() == "[E] Refuel with Jerry Can", [kit.offered(), kit.job_near()])
	await tap(KEY_E)
	ok("a can pours in 35 to 40 percent", car.fuel >= 65.0 and car.fuel <= 70.0, car.fuel)
	ok("and is used up", kit.pack.count("fuel_can") == 0, kit.pack.slots)
	ok("and says so", " ".join(kit.hud.toasts()).contains("% Fuel"), kit.hud.toasts())
	ok("nobody got in or opened anything", car.seat_of(p.player) < 0 and not kit.ui_open())
	await frames()
	await look_for("[E] Use Repair Kit")
	ok("then the repair kit", kit.offered() == "[E] Use Repair Kit", kit.offered())
	await tap(KEY_E)
	ok("which mends 40 percent", is_equal_approx(car.health, 90.0) and kit.pack.count("repair_kit") == 0, car.health)
	kit.pack.add("fuel_can")
	await frames()
	await hold(KEY_E, 0.7)
	ok("holding the key opens the trunk instead", kit.ui_open() and kit.pack.count("fuel_can") == 1, [kit.ui_open(), kit.pack.slots])
	kit.close_trunk()
	# At the nose, away from the trunk and the seats.
	_fill(car, 97.0)
	await _stand(car, Vector3(0, 0.2, -float(car.profile["nose"]) - 0.8))
	if car.seat_in_reach(p.player) < 0:
		await look_for("[E] Refuel with Jerry Can")
		await tap(KEY_E)
		ok("the last of a can tops the tank up and no more", car.fuel == 100.0, car.fuel)
	else:
		kit.use_on(car, "fuel_can", kit.pack)
		ok("the last of a can tops the tank up and no more", car.fuel == 100.0, car.fuel)
	kit.pack.slots.clear()
	kit.pack.add("fuel_can")
	ok("a full tank keeps the can", not kit.use_on(car, "fuel_can", kit.pack) and kit.pack.count("fuel_can") == 1)
	# The helicopter, at its cargo doors.
	_fill(craft, 20.0)
	put(p.zone.to_local(craft.global_position) + Vector3(5, 0.3, 0))
	await until(func() -> bool: return craft.grounded, 300)
	await _stand(craft, Vector3(1.7, 0.2, 1.4))
	await look_for("[E] Refuel with Jerry Can")
	ok("a helicopter takes a can too", kit.offered() == "[E] Refuel with Jerry Can", [kit.offered(), craft.in_reach(p.player)])
	await tap(KEY_E)
	ok("into its own tank", craft.fuel >= 55.0 and craft.fuel <= 60.0 and craft.pilot == null, craft.fuel)
	_ended += 1


# 4. Trunks

func _check_trunks() -> void:
	var seen := {}
	for which: Buggy in p.buggies.values():
		seen[which.vehicle_class] = which.trunk.capacity
	ok("each class has its own trunk", seen.size() == ROOM.size() and ROOM.keys().all(func(kind: String) -> bool: return seen.get(kind) == ROOM[kind]), seen)
	ok("and the helicopter has ten slots", craft.trunk.capacity == 10, craft.trunk.capacity)
	for kind: String in ROOM:
		var trunk := Trunk.new(ROOM[kind])
		ok("%s: full at %d slots" % [kind, ROOM[kind]], trunk.add("fuel_can", 50) == ROOM[kind] and trunk.add("medkit") == 0 and trunk.used() == ROOM[kind], trunk.used())
	await _line_up(car)
	_fill(car)
	kit.pack.slots.clear()
	await _behind(car)
	await look_for("[E] Open Trunk (0/%d)")
	ok("the tail offers the trunk", kit.offered() == "[E] Open Trunk (0/%d)" % car.trunk.capacity, kit.offered())
	for item: String in ["medkit", "barricade", "fuel_can", "repair_kit"]:
		kit.pack.add(item)
		ok("%s goes in" % item, kit.stow(car.trunk, kit.pack.find(item)) and car.trunk.count(item) == 1 and kit.pack.count(item) == 0)
	for item: String in ["medkit", "barricade", "fuel_can", "repair_kit"]:
		ok("%s comes out" % item, kit.withdraw(car.trunk, car.trunk.find(item)) and car.trunk.count(item) == 0 and kit.pack.count(item) == 1)
	kit.pack.slots.clear()
	# Ammo and guns.
	p.player.equip_weapon("m4")
	var bag: Dictionary = p.player._ammo["m4"]
	bag["reserve"] = 90
	ok("spare ammo goes in", kit.stow_ammo(car.trunk) and bag["reserve"] == 30 and car.trunk.count("ammo") == 60, [bag, car.trunk.slots])
	ok("and comes back round for round", kit.withdraw(car.trunk, car.trunk.find("ammo")) and bag["reserve"] == 90 and car.trunk.used() == 0, bag)
	bag["mag"] = 17
	ok("the gun in hand goes in", kit.stow_weapon(car.trunk) and p.player.weapon != "m4" and car.trunk.count("weapon") == 1, p.player.weapon)
	ok("and comes back as it was", kit.withdraw(car.trunk, car.trunk.find("weapon")) and p.player._ammo["m4"]["mag"] == 17 and p.player._ammo["m4"]["reserve"] == 90, p.player._ammo.get("m4"))
	p.player.armor = 100.0
	ok("armor goes in by the plate", kit.stow_armor(car.trunk) and p.player.armor == 50.0 and car.trunk.count("armor") == 1)
	ok("and back on", kit.use_item(car.trunk, car.trunk.find("armor")) and p.player.armor == 100.0)
	p.player.health = 40.0
	car.trunk.add("medkit")
	ok("a medkit works out of the trunk", kit.use_item(car.trunk, car.trunk.find("medkit")) and p.player.health == 75.0 and car.trunk.count("medkit") == 0, p.player.health)
	# Nothing vanishes when there is no room.
	car.trunk.add("fuel_can", car.trunk.capacity)
	kit.pack.add("repair_kit")
	ok("a full trunk turns things away", not kit.stow(car.trunk, 0) and kit.pack.count("repair_kit") == 1)
	kit.pack.add("repair_kit", kit.pack.capacity)
	ok("and so does a full pack", not kit.withdraw(car.trunk, 0) and car.trunk.count("fuel_can") == car.trunk.capacity)
	car.trunk.slots.clear()
	kit.pack.slots.clear()
	_ended += 1


## The screen, with the keys a player has.
func _check_screen() -> void:
	kit.pack.add("fuel_can")
	car.trunk.add("repair_kit")
	_fill(car, 100.0, 50.0)
	await _behind(car)
	await tap(KEY_E)
	ok("E opens the trunk", kit.ui_open() and p.player.overlay_locked and car.seat_of(p.player) < 0, kit.offered())
	ok("something is chosen for a controller", get_viewport().gui_get_focus_owner() is Button)
	var stow := _button("mine0Stow")
	ok("the pack is listed", stow != null)
	if stow:
		stow.pressed.emit()
		await frames()
		ok("a click stows it", car.trunk.count("fuel_can") == 1 and kit.pack.used() == 0, car.trunk.slots)
	kit.ui._mend.pressed.emit()
	await frames()
	ok("Repair uses the kit in the trunk", is_equal_approx(car.health, 90.0) and car.trunk.count("repair_kit") == 0, car.health)
	car.fuel = 10.0
	await frames()
	kit.ui._pour.pressed.emit()
	await frames()
	ok("Refuel uses the can in the trunk", car.fuel == 48.0 and car.trunk.count("fuel_can") == 0, car.fuel)
	await tap(KEY_E)
	ok("E closes it, and does not open it again", not kit.ui_open() and not p.player.overlay_locked)
	await tap(KEY_E)
	await tap(KEY_ESCAPE)
	ok("Escape closes it, and nothing else opens", not kit.ui_open() and p.player.overlay_locked == false)
	await tap(KEY_E)
	p.player.global_position += Vector3(0, 0, 9)
	await frames()
	ok("walking off closes it", not kit.ui_open() and not p.player.overlay_locked)
	await _behind(car)
	car.locked = true
	car.key_holder = 77
	await frames()
	await look_for("[E] Trunk Locked")
	ok("someone else's locked trunk stays shut", kit.offered() == "[E] Trunk Locked", kit.offered())
	await tap(KEY_E)
	ok("whatever the key says", not kit.ui_open())
	car.locked = false
	car.key_holder = 0
	await _stand(craft, Vector3(1.7, 0.2, 1.4))
	put(p.zone.to_local(craft.global_position) + Vector3(5, 0.3, 0))
	await until(func() -> bool: return craft.grounded, 300)
	_fill(craft)
	await _stand(craft, Vector3(-1.7, 0.2, 1.4))
	await look_for("[E] Open Cargo Bay (0/10)")
	ok("the helicopter has a cargo bay", kit.offered() == "[E] Open Cargo Bay (0/10)", kit.offered())
	await tap(KEY_E)
	ok("which opens", kit.ui_open() and kit.ui.vehicle == craft and craft.pilot == null)
	kit.close_trunk()
	# A medkit nobody needs yet can be kept, and used later with H.
	kit.pack.slots.clear()
	kit.pack.add("medkit")
	p.player.health = 50.0
	await tap(KEY_H)
	ok("H uses a medkit out of the pack", p.player.health == 85.0 and kit.pack.used() == 0, p.player.health)
	# A stored barricade goes up like any other.
	kit.pack.add("barricade")
	ok("a stored barricade can be placed", kit.use_item(kit.pack, 0) and p.forts.building())
	p.forts._leave()
	ok("and is kept when it is not", kit.pack.count("barricade") == 1)
	_ended += 1


func _button(spot: String) -> Button:
	for button: Button in kit.ui.find_children("*", "Button", true, false):
		if String(button.get_meta("spot", "")) == spot:
			return button
	return null


func _check_saving() -> void:
	kit.pack.slots.clear()
	car.trunk.slots.clear()
	craft.trunk.slots.clear()
	car.trunk.add("fuel_can", 2)
	car.trunk.add("medkit", 2)
	car.trunk.put({"id": "ammo", "n": 60, "weapon": "m4"})
	car.trunk.put({"id": "weapon", "n": 1, "weapon": "m4", "rarity": 2, "mag": 11, "reserve": 44, "parts": ["holo", "stubby"]})
	craft.trunk.add("barricade", 3)
	kit.pack.add("repair_kit")
	_fill(car, 42.0, 33.0)
	_fill(craft, 61.0, 72.0)
	var before := [car.trunk.pack_rows(), craft.trunk.pack_rows(), kit.pack.pack_rows()]
	kit.save()
	ok("saved to the test's own file", FileAccess.file_exists(SAVED) and not FileAccess.file_exists(Save.PATH))
	# The whole world is left and entered again.
	remove_child(p)
	p.queue_free()
	await frames()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	kit = p.logistics
	car = p.buggies["crossroads"]
	craft = p.aircraft.helicopters["airfield"]
	ok("the trunks are as they were", _same([car.trunk.slots, craft.trunk.slots, kit.pack.slots], before), [car.trunk.slots, craft.trunk.slots, kit.pack.slots])
	ok("fuel and engine too", absf(car.fuel - 42.0) < 0.2 and absf(car.health - 33.0) < 0.2 and absf(craft.fuel - 61.0) < 0.2 and absf(craft.health - 72.0) < 0.2, [car.fuel, car.health, craft.fuel, craft.health])
	# Someone else on this computer.
	kit.owner_name = "Somebody"
	kit.restore()
	ok("another name has a pack of its own", kit.pack.count("repair_kit") == 0, kit.pack.slots)
	# A file somebody edited badly.
	var file := FileAccess.open(SAVED, FileAccess.WRITE)
	file.store_string(JSON.stringify({"owners": {"Somebody": {"vehicles": {"crossroads": {"fuel": 900, "health": "x", "trunk": [{"id": "tank"}, 7, {"id": "fuel_can", "n": 400}, {"id": "medkit", "n": -3}]}}, "pack": "no"}}}))
	file.close()
	kit.restore()
	ok("nonsense in the file is left out", car.fuel == 100.0 and car.trunk.used() <= car.trunk.capacity and car.trunk.count("medkit") == 0 and car.trunk.find("tank") < 0, [car.fuel, car.trunk.slots])
	_ended += 1


## The same things, whether a number came back whole or not.
func _same(a: Array, b: Array) -> bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)), "", true) == JSON.stringify(JSON.parse_string(JSON.stringify(b)), "", true)


# 5. Damage

func _check_damage() -> void:
	await _line_up(car)
	put(p.zone.to_local(craft.global_position) + Vector3(5, 0.3, 0))
	await until(func() -> bool: return craft.grounded, 300)
	for vehicle: Node3D in [car, craft]:
		var title: String = "helicopter" if vehicle == craft else "vehicle"
		var fx: Node3D = vehicle._damage
		_fill(vehicle)
		await frames()
		ok("%s: sound, no smoke" % title, not fx.smoking())
		vehicle.apply_vehicle_damage(30.0)
		vehicle.apply_vehicle_damage(29.0)
		await frames()
		ok("%s: 41%% still runs without smoke" % title, is_equal_approx(vehicle.health, 41.0) and not fx.smoking(), vehicle.health)
		ok("%s: hood steam around half health" % title, fx.steaming, [vehicle.health, fx.steaming])
		vehicle.apply_vehicle_damage(6.0)
		await frames()
		ok("%s: light smoke under 40%%" % title, fx.level == Condition.Smoke.LIGHT and fx._smoke.visible and not fx._sparks.visible, vehicle.health)
		var light: Color = fx._smoke.color
		vehicle.apply_vehicle_damage(20.0)
		await frames()
		ok("%s: dark smoke under 20%%" % title, fx.level == Condition.Smoke.HEAVY and fx._smoke.color.v < light.v * 0.5, [vehicle.health, fx._smoke.color])
		var sparks: int = fx.sparked
		ok("%s: and sparks now and then" % title, await until(func() -> bool: return fx.sparked > sparks, 600))
		vehicle.apply_vehicle_damage(1000.0)
		ok("%s: damage can finish the engine, and it stays repairable" % title, vehicle.health == Condition.HEALTH_LEAST and vehicle.health <= Condition.DEAD, vehicle.health)
		vehicle.repair_vehicle(100.0)
		await until(func() -> bool: return not fx.smoking(), 30)  # A parked one is not looked at in every frame.
		ok("%s: mended, the smoke is gone at once" % title, vehicle.get_engine_health_pct() == 100.0 and not fx.smoking() and not fx._smoke.visible and not fx._sparks.visible, [vehicle.get_engine_health_pct(), vehicle.health, fx.level, fx._smoke.visible, fx._sparks.visible])
		vehicle.shot_hit(4.6)
		ok("%s: the heaviest bullet hurts it a little" % title, vehicle.health < 98.0 and vehicle.health > 94.0, vehicle.health)
		vehicle.apply_vehicle_damage(-50.0)
		ok("%s: no damage below nothing" % title, vehicle.health > 70.0 and vehicle.health <= 100.0)
	# Real bullets and a real wall.
	await _line_up(car)
	_fill(car)
	p.player.equip_weapon("m4")
	var from: Vector3 = car.global_transform * Vector3(-6, 1.0, 0.3)
	var way: Vector3 = (car.global_transform * Vector3(0, 0.75, 0.3) - from).normalized()
	p.player.global_position = from - Vector3.UP
	p.player._shot_end(p.player._pick_combat_target(from, way, 20.0, 0.1), from, way, 20.0)
	ok("a shot at the bodywork lands", car.health < 100.0 and car.health > 98.0, car.health)
	_fill(car)
	p.player.rocket_exploded(car.global_position + Vector3(2, 0, 0), 6.0, 4.6)
	ok("a rocket hurts it a good deal more", car.health < 85.0 and car.health > 60.0, car.health)
	_fill(car)
	await _start(car)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(8, 5, 8)
	shape.shape = block
	wall.add_child(shape)
	p.zone.add_child(wall)
	wall.global_position = car.global_transform * Vector3(0, 1, -34)
	key(KEY_W, true)
	await until(func() -> bool: return car.health < 100.0, 600)
	key(KEY_W, false)
	ok("a crash costs engine health", car.health < 98.0 and car.health >= 60.0, car.health)
	wall.queue_free()
	car.exit_vehicle(p.player)
	var hurt: float = car.health
	await ticks(900)
	ok("and it stays until someone mends it", car.health == hurt, car.health)
	_ended += 1


# 6. The dashboards

func _check_huds() -> void:
	ok("the fuel bar: fine, amber, red", VehicleHud.fuel_tone(60.0) != VehicleHud.fuel_tone(10.0) and VehicleHud.fuel_tone(10.0) != VehicleHud.fuel_tone(0.0) and VehicleHud.fuel_tone(10.0) == VehicleHud.AMBER)
	await _line_up(car)
	await _start(car)
	for row: Array in [[80.0, 100.0], [10.0, 35.0], [4.0, 12.0], [0.0, 5.0]]:
		_fill(car, row[0], row[1])
		car.hud._face.queue_redraw()
		await frames()
		ok("dashboard at %d%% fuel, %d%% engine" % row, car.hud.visible and car.hud._seat == 0 and (car.status_label() == "") == (row[0] > 15.0), car.status_label())
	car.exit_vehicle(p.player)
	_fill(craft)
	await _fly_up(60)
	for row: Array in [[80.0, 100.0], [10.0, 35.0], [4.0, 12.0], [0.0, 5.0]]:
		_fill(craft, row[0], row[1])
		await frames()
		var read: Array = p.aircraft.hud.readings()
		var want := "EMPTY" if row[0] <= 0.0 else str(ceili(craft.fuel))
		ok("flight panel at %d%% fuel, %d%% engine" % row, p.aircraft.hud.piloting() and String(read[4][1]) == want and String(read[5][1]).begins_with(str(roundi(craft.health))) and (p.aircraft.hud.warning() == "") == (row[0] > 15.0), [read[4], read[5], p.aircraft.hud.warning()])
	ok("it says how to get down", craft.gliding() and p.aircraft.hud.warning() != "", p.aircraft.hud.warning())
	_fill(craft)
	key(KEY_CTRL, true)
	await until(func() -> bool: return craft.grounded, 2400)
	key(KEY_CTRL, false)
	ok("and down it comes", craft.leave() and craft.pilot == null)
	_ended += 1


# 7. Cans and kits out in the world

func _check_supplies() -> void:
	var places := {}
	var made := {}
	var ruler: Node = PropsCheck.new()  # For its way of telling what is drawn where.
	for supply in kit.supplies.supplies:
		places[supply.pad] = true
		var title := "%s %s (%.1f, %.1f)" % [supply.pad, supply.item, supply.spot.x - Places.stand([supply.pad, 0.0, 0.0]).x, supply.spot.z - Places.stand([supply.pad, 0.0, 0.0]).z]
		put(supply.spot + Vector3(1.0, 0.4, 1.0))
		await until(func() -> bool: return supply.grounded, 1200)
		await ticks(6)
		if not supply.grounded:
			ok("%s finds its floor" % title, false)
			continue
		var off: float = supply.position.y - supply.spot.y
		ok("%s stands on the ground" % title, absf(off) < 0.45 and supply.basis.y.y > 0.93, [off, supply.basis.y.y])
		var room := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.5, 0.4, 0.4)
		room.shape = box
		room.transform = supply.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.32, 0))
		room.exclude = [p.player.get_rid()]
		var touching: Array = p.get_world_3d().direct_space_state.intersect_shape(room)
		ok("%s is not inside anything" % title, touching.is_empty(), touching.map(func(hit: Dictionary) -> String: return str(hit["collider"])))
		var pad: Dictionary = p.zone.field.poi(supply.pad)
		if not made.has(supply.pad):
			made[supply.pad] = PoiKits.build(p.zone.field, pad)
		var into: Transform3D = supply.transform.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(pad["x"], pad["height"], pad["z"]))
		var drawn: int = ruler._drawn_through(made[supply.pad], into, AABB(Vector3(-0.3, 0.12, -0.25), Vector3(0.6, 0.55, 0.5)))
		ok("%s cuts through nothing that is drawn" % title, drawn == 0, drawn)
		ok("%s is out in the open" % title, _open_sky(supply), "")
		ok("%s can be walked up to" % title, _way_to(supply))
		var crate_gap := INF
		for crate: Node3D in p.loot.crates:
			crate_gap = minf(crate_gap, crate.position.distance_to(supply.position))
		for row: Array in Lockers.SPOTS:
			crate_gap = minf(crate_gap, Places.stand([row[0], row[1], row[2]]).distance_to(supply.position))
		ok("%s leaves the crates and lockers their key" % title, crate_gap > 4.2, crate_gap)
	ruler.free()
	ok("they are at pumps, garages and lookouts", places.size() >= 7, places.keys())
	var one: Node3D = kit.supplies.supplies[0]
	kit.pack.slots.clear()
	put(one.spot + Vector3(0.9, 0.4, 0.0))
	await ticks(20)
	await frames()
	await look_for("Pick Up")
	ok("one in reach is offered", kit.offered().contains("Pick Up"), kit.offered())
	await tap(KEY_E)
	ok("E picks it up", kit.pack.used() == 1 and not one.visible, kit.pack.slots)
	await frames()
	ok("and it is gone from there", not one.waiting())
	kit.pack.slots.clear()
	kit.pack.add("fuel_can", kit.pack.capacity)
	one.left = 0.0
	one.visible = true
	await tap(KEY_E)
	ok("a full pack leaves it standing", one.waiting() and kit.pack.used() == kit.pack.capacity)
	_ended += 1


func _open_sky(supply: Node3D) -> bool:
	var from: Vector3 = supply.global_position + Vector3.UP * 0.6
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 1.6, 1)
	ray.exclude = [p.player.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## At least one of eight sides has room for someone to stand, on the same level.
func _way_to(supply: Node3D) -> bool:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var body := PhysicsShapeQueryParameters3D.new()
	var tall := CapsuleShape3D.new()
	tall.radius = 0.32
	tall.height = 1.5
	body.shape = tall
	body.exclude = [p.player.get_rid()]
	var open := 0
	for i in 8:
		var at: Vector3 = supply.global_position + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8.0) * 1.1
		body.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.2)
		open += int(space.intersect_shape(body).is_empty())
	return open >= 2
