extends "res://tools/qa_open_world.gd"
## Clan garage bays: pad detection, lamps, refuel and repair, Scrap upgrades, visuals, persistence.
## godot --headless --path godot res://tools/qa_base_garage.tscn -- --no-signin

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Garage := preload("res://scripts/world_gen/base_garage.gd")
const Look := preload("res://scripts/world_gen/base_garage_mesh.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const FILE := "user://qa_base_garage.json"
const TRADE := "user://qa_base_garage_trade.json"

var c: Bases
var g: Garage


func _ready() -> void:
	Engine.max_fps = 0
	Bases.save_path = FILE
	TradeSave.path = TRADE
	_clean_up()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	c = p.clan_bases
	g = c.garage
	p.zone.atmosphere.day_length_seconds = 1.0e9
	clear_all()
	await _check_bays()
	await _check_claim_and_console()
	await _check_detect()
	await _check_service()
	await _check_upgrades()
	_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", not FileAccess.file_exists(FILE) and not FileAccess.file_exists(TRADE))
	print("%s  qa_base_garage fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path: String in [FILE, TRADE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func stand(i: int, local: Vector3) -> void:
	p.player.global_position = p.zone.to_global(c.spot_of(i, local))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face(c.bases[i]["frame"].basis * Vector3.FORWARD)
	await both(4)


func press_interact() -> void:
	Input.action_press("interact")
	await both(2)
	Input.action_release("interact")
	await both(2)


func park(craft: Node3D, i: int, lift := 0.25) -> void:
	var at: Vector3 = c.spot_of(i, Sites.GARAGE + Vector3(0, lift, 0))
	craft.global_position = p.zone.to_global(at)
	craft.velocity = Vector3.ZERO
	if craft.has_method("settle"):
		craft.settle()
	if craft.is_in_group("aircraft"):
		craft.grounded = true


func stash_away(craft: Node3D) -> void:
	craft.global_position += Vector3(40, 0, 40)
	craft.velocity = Vector3.ZERO
	if craft.has_method("settle"):
		craft.settle()


func _check_bays() -> void:
	ok("every clan base has a garage", g != null and g.bay_of(0).size() > 0 and c.base_count() == Sites.SITES.size())
	for i in c.base_count():
		var bay: Dictionary = g.bay_of(i)
		var pad: Node3D = bay["bay"]
		var desk: Node3D = bay["console"]
		ok("%s has a steel lift pad, gantry lamps and a console" % c.bases[i]["name"], pad != null and desk != null and pad.get_node_or_null(^"Pad") != null and pad.get_node_or_null(^"Gantry") != null, [pad, desk])
		ok("%s lamps stay dark before power" % c.bases[i]["name"], g.lamp_hdr(i) < WorldGrade.GLOW_FROM, g.lamp_hdr(i))
		ok("%s bay starts at level 1" % c.bases[i]["name"], g.bay_level(i) == 1, g.bay_level(i))


func _check_claim_and_console() -> void:
	await stand(0, Sites.CONSOLE + Vector3(0, 0.1, 1.0))
	await look_for("Garage locked")
	ok("the console stays locked until the base is claimed", c.offered().contains("Garage locked") or g.offered().contains("Garage locked"), [c.offered(), g.offered()])
	c.claim(0, "BOLT", 2)
	c.set_power(0, true)
	await both(3)
	g.relight()
	ok("powered work lamps sit above the AgX glow cut", g.lamp_hdr(0) > WorldGrade.GLOW_FROM and is_equal_approx(WorldGrade.GLOW_FROM, 1.15), g.lamp_hdr(0))
	await stand(0, Sites.CONSOLE + Vector3(0, 0.1, 1.0))
	await look_for("Garage Console")
	ok("the claimed console offers the key", g.offered().contains("Garage Console") or c.offered().contains("Garage Console"), [g.offered(), c.offered()])
	await press_interact()
	ok("the key opens the garage console", g.ui_open() and p.player.overlay_locked)
	g.hud.close()
	await both(2)
	ok("closing the console gives the player back", not g.ui_open() and not p.player.overlay_locked)


func _check_detect() -> void:
	var car: Node3D = p.buggies["crossroads"]
	var craft: Node3D = p.aircraft.helicopters["airfield"]
	stash_away(craft)
	park(car, 0)
	await both(3)
	ok("a highway vehicle on the pad is detected", g.vehicle_on_bay(0) == car, g.vehicle_id(g.vehicle_on_bay(0)))
	ok("the pad lifts while a vehicle is on it", Look.lifted(g.bay_of(0)["bay"]))
	stash_away(car)
	await both(2)
	ok("a vehicle away from the pad is not on the bay", g.vehicle_on_bay(0) != car)
	park(craft, 0, 0.2)
	await both(3)
	ok("a landed helicopter beside the bay is detected", g.vehicle_on_bay(0) == craft, g.vehicle_id(g.vehicle_on_bay(0)))
	craft.global_position += Vector3(0, 8, 0)
	craft.grounded = false
	ok("a helicopter still in the air is not served", g.vehicle_on_bay(0) != craft)
	stash_away(craft)
	park(car, 0)
	await both(2)


func _check_service() -> void:
	var car: Node3D = p.buggies["crossroads"]
	stash_away(p.aircraft.helicopters["airfield"])
	park(car, 0)
	car.fuel = 22.0
	car.health = 31.0
	p.trading.scrap = 200
	c.set_power(0, true)
	var cheap := g.service_cost(0)
	var quick := g.service_time(0)
	c.set_power(0, false)
	var dear := g.service_cost(0)
	var slow := g.service_time(0)
	ok("blackout service costs more and takes longer", dear > cheap and slow > quick, [cheap, dear, quick, slow])
	c.set_power(0, true)
	var before: int = p.trading.scrap
	ok("powered service starts", g.start_service(0, true))
	ok("the tank and the engine are filled and mended", car.fuel >= 99.5 and car.health >= 99.5, [car.fuel, car.health])
	ok("powered service spent the cheaper Scrap price", p.trading.scrap == before - cheap, [before, p.trading.scrap, cheap])
	car.fuel = 18.0
	car.health = 40.0
	c.set_power(0, false)
	before = p.trading.scrap
	ok("blackout service still works", g.start_service(0, true))
	ok("blackout service spent the dearer price", p.trading.scrap == before - dear, [before, p.trading.scrap, dear])
	ok("blackout still fills and repairs", car.fuel >= 99.5 and car.health >= 99.5, [car.fuel, car.health])
	c.set_power(0, true)
	p.trading.scrap = 0
	car.fuel = 10.0
	ok("a broke service is refused", not g.start_service(0, true) and car.fuel < 20.0)
	p.trading.scrap = 200


func _check_upgrades() -> void:
	var car: Node3D = p.buggies["crossroads"]
	var craft: Node3D = p.aircraft.helicopters["airfield"]
	stash_away(craft)
	park(car, 0)
	await both(2)
	ok("the muscle car is the vehicle on the bay", g.vehicle_on_bay(0) == car, g.vehicle_id(g.vehicle_on_bay(0)))
	var trunk_was: int = car.trunk.capacity
	var taken_was: float = car.damage_scale
	ok("armor can be bought", g.buy_upgrade(0, "armor"))
	ok("armor raises ram power and cuts incoming damage", car.ram_power > 1.2 and car.damage_scale < taken_was, [car.ram_power, car.damage_scale])
	car.health = 80.0
	car.apply_vehicle_damage(20.0)
	ok("armored hull loses less health from the same hit", car.health > 80.0 - 20.0 + 0.1, car.health)
	ok("the bullbar is on the vehicle", Look.has_kit(car, "Bullbar"))
	ok("an extended tank can be bought", g.buy_upgrade(0, "fuel"))
	ok("the tank holds 40% more", is_equal_approx(car.fuel_max, 140.0), car.fuel_max)
	car.fuel = 100.0
	car.add_fuel(50.0)
	ok("the larger tank takes the extra fuel", car.fuel > 130.0 and car.fuel <= 140.0, car.fuel)
	ok("an expanded trunk can be bought", g.buy_upgrade(0, "trunk"))
	ok("the trunk gained extra slots", car.trunk.capacity == trunk_was + Garage.TRUNK_EXTRA, [trunk_was, car.trunk.capacity])
	ok("the cargo rack is on the vehicle", Look.has_kit(car, "Rack"))
	ok("buying the same fitting twice is refused", not g.buy_upgrade(0, "armor") and not g.buy_upgrade(0, "fuel") and not g.buy_upgrade(0, "trunk"))
	ok("the bay itself can be raised", g.upgrade_bay(0) and g.bay_level(0) == 2, g.bay_level(0))
	stash_away(car)
	park(craft, 0, 0.2)
	await both(2)
	ok("the helicopter is the vehicle on the bay", g.vehicle_on_bay(0) == craft)
	p.trading.scrap = 200
	var heli_trunk: int = craft.trunk.capacity
	ok("helicopter armor can be bought", g.buy_upgrade(0, "armor"))
	ok("helicopter tank can be bought", g.buy_upgrade(0, "fuel"))
	ok("helicopter trunk can be bought", g.buy_upgrade(0, "trunk"))
	ok("helicopter stats follow the fittings", craft.fuel_max == 140.0 and craft.trunk.capacity == heli_trunk + Garage.TRUNK_EXTRA and craft.damage_scale < 1.0, [craft.fuel_max, craft.trunk.capacity, craft.damage_scale])
	ok("helicopter hull shows the fitted kit", Look.has_kit(craft, "Bullbar") and Look.has_kit(craft, "Rack"))
	craft.fuel = 20.0
	craft.health = 25.0
	ok("the helicopter can be refuelled and repaired on the pad", g.start_service(0, true) and craft.fuel >= craft.fuel_max - 0.5 and craft.health >= 99.5, [craft.fuel, craft.health])


func _check_disk() -> void:
	g.save_state()
	c.save_claims()
	ok("the garage file is written", FileAccess.file_exists(FILE))
	var kept_level := g.bay_level(0)
	var kept := g.fittings("crossroads")
	g.wipe()
	ok("wipe clears fittings in memory", not g.fittings("crossroads")["armor"] and g.bay_level(0) == 1)
	c.load_claims()
	ok("bay level comes back from disk", g.bay_level(0) == kept_level, [kept_level, g.bay_level(0)])
	ok("vehicle fittings come back from disk", g.fittings("crossroads") == kept, [kept, g.fittings("crossroads")])
	var car: Node3D = p.buggies["crossroads"]
	ok("loaded fittings are applied to the vehicle again", car.fuel_max == 140.0 and car.trunk.capacity >= 10 and Look.has_kit(car, "Bullbar") and Look.has_kit(car, "Rack"), [car.fuel_max, car.trunk.capacity])
	var heli := g.fittings("air_airfield")
	ok("helicopter fittings persist too", heli["armor"] and heli["fuel"] and heli["trunk"], heli)
	var fitted_room: int = car.trunk.capacity
	car.fuel_max = 100.0
	car.damage_scale = 1.0
	car.ram_power = 1.0
	car.trunk.capacity = fitted_room - Garage.TRUNK_EXTRA
	Look.fit_kit(car, false, false)
	g.apply_all()
	ok("fittings land again after the fleet is already in the world", car.fuel_max == 140.0 and car.trunk.capacity == fitted_room and Look.has_kit(car, "Bullbar") and Look.has_kit(car, "Rack"), [car.fuel_max, car.trunk.capacity])
	car.trunk.slots.clear()
	for i in fitted_room:
		car.trunk.add("fuel_can", 1)
	var packed: Array = car.trunk.pack_rows()
	car.trunk.capacity = fitted_room - Garage.TRUNK_EXTRA
	car.trunk.load_rows(packed)
	ok("a stock trunk drops the extra cargo", car.trunk.used() == fitted_room - Garage.TRUNK_EXTRA, car.trunk.used())
	g.apply_all()
	car.trunk.load_rows(packed)
	ok("an expanded trunk keeps the extra cargo after fittings return", car.trunk.used() == fitted_room, car.trunk.used())
	var state: Dictionary = car.get_network_state()
	state["f"] = 140.0
	ok("network state accepts a full extended tank", not Sync.checked(state).is_empty(), state["f"])
	state["f"] = 141.0
	ok("network state still refuses fuel past the extended tank", Sync.checked(state).is_empty(), state["f"])
	car.fuel = 140.0
	ok("a followed buggy keeps fuel above 100 when the tank is fitted", car.apply_network_state(car.get_network_state()) and car.fuel > 100.0, car.fuel)
