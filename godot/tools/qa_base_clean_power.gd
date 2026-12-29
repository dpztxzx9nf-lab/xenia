extends "res://tools/qa_open_world.gd"
## Clan base clean power: Scrap purchases, 3D fittings, daytime solar charge, storm wind boost,
## night battery drain with a silent WorldStimuli signature, and persistence.
## godot --headless --path godot res://tools/qa_base_clean_power.tscn -- --no-signin
##
## It keeps its claims apart from the player's own, and removes them.

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Power := preload("res://scripts/world_gen/base_clean_power.gd")
const Look := preload("res://scripts/world_gen/tycoon/clean_power_mesh.gd")
const FILE := "user://qa_base_clean_power.json"
const ACCOUNT := "qa_base_clean_power"

var c: Bases
var power: Power


func _ready() -> void:
	Engine.max_fps = 0
	Bases.save_path = FILE
	Career.use_qa_account(ACCOUNT)
	_clean_up()
	Career.reload()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	c = p.clan_bases
	power = c.clean_power
	p.zone.atmosphere.day_length_seconds = 1.0e9
	clear_all()
	await _check_raised()
	await _check_buy()
	await _check_solar()
	await _check_wind()
	await _check_night()
	_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", not FileAccess.file_exists(FILE))
	print("%s  qa_base_clean_power, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path: String in [FILE, "user://xenia_career_%s.json" % ACCOUNT]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func hour(at: float) -> void:
	p.zone.atmosphere.set_time_of_day(at)


func weather(state: WorldWeather.State) -> void:
	p.zone.atmosphere.climate.force_state(state, 0.0)
	p.zone.atmosphere.climate.snap(0.0, p.zone.atmosphere.weather)
	p.zone.atmosphere.weather.snap(0.0)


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


func glows(mesh: MeshInstance3D) -> bool:
	var tint := (mesh.material_override as StandardMaterial3D).albedo_color.srgb_to_linear()
	return maxf(tint.r, maxf(tint.g, tint.b)) > WorldGrade.GLOW_FROM


func _check_raised() -> void:
	ok("clean power sits on the clan bases", power != null and c.base_count() == Sites.SITES.size())
	ok("every yard has a power panel", range(c.base_count()).all(func(i: int) -> bool: return c.bases[i].has("clean") and (c.bases[i]["clean"]["panel"] as Node3D).visible))
	ok("unclaimed bases hide solar, wind and batteries", range(c.base_count()).all(func(i: int) -> bool:
		var seen: Dictionary = power.meshes_visible(i)
		return seen["panel"] and not seen["solar"] and not seen["wind"] and not seen["battery"]))
	c.claim(0, "VOLT", 3)
	await stand(0, Sites.PANEL + Vector3(0, 0.1, 1.1))
	await look_for("Power Upgrade Panel")
	ok("the claimed panel offers the upgrade screen", c.offered().contains("Power Upgrade Panel"), c.offered())
	await press_interact()
	ok("the key opens the power panel", power.ui_open() and c.ui_open() and p.player.overlay_locked)
	power.panel.close()
	await both(2)
	ok("closing it gives the key back", not power.ui_open() and not p.player.overlay_locked)


func _check_buy() -> void:
	p.trading.scrap = 0
	ok("a broke purchase is refused", not power.buy(0, &"solar") and int(c.bases[0]["solar"]) == 0)
	p.trading.scrap = 400
	var before: int = p.trading.scrap
	ok("solar tier 1 spends Scrap", power.buy(0, &"solar") and int(c.bases[0]["solar"]) == 1 and p.trading.scrap == before - Power.COST[&"solar"][0], p.trading.scrap)
	ok("wind and battery install the same way", power.buy(0, &"wind") and power.buy(0, &"battery") and int(c.bases[0]["wind"]) == 1 and int(c.bases[0]["battery"]) == 1)
	ok("later tiers still buy", power.buy(0, &"solar") and power.buy(0, &"wind") and power.buy(0, &"battery") and int(c.bases[0]["solar"]) == 2)
	ok("a third solar tier fits", power.buy(0, &"solar") and int(c.bases[0]["solar"]) == 3)
	ok("a fourth is refused", not power.buy(0, &"solar") and int(c.bases[0]["solar"]) == 3)
	var seen: Dictionary = power.meshes_visible(0)
	ok("the three fittings are real 3D meshes", seen["solar"] and seen["wind"] and seen["battery"], seen)
	ok("tier 3 shows every solar rank", (c.bases[0]["clean"]["solar"] as Node3D).get_node("Panel5").visible)
	ok("the mast has three blades", (c.bases[0]["clean"]["wind"] as Node3D).get_node("Nacelle/Rotor").get_child_count() >= 4)
	c.bases[0]["charge"] = power.capacity(0) * 0.8
	power._paint_battery(0)
	ok("charge lamps glow past the AgX threshold", power.led_glow(0) > WorldGrade.GLOW_FROM and glows(c.bases[0]["clean"]["battery"].get_node("Cell0/Led")), power.led_glow(0))
	c.bases[0]["charge"] = power.capacity(0) * 0.2
	power._paint_battery(0)
	ok("a low bank still lights amber lamps", power.led_glow(0) > WorldGrade.GLOW_FROM, power.led_glow(0))


func _check_solar() -> void:
	weather(WorldWeather.State.CLEAR)
	hour(12.5)
	c.set_power(0, false)
	c.bases[0]["charge"] = 0.0
	var noon := power.solar_watts(0)
	ok("daylight solar makes silent power", noon > 8.0 and power.daylight() > 0.7, noon)
	power.simulate(6.0)
	ok("that power fills the battery", float(c.bases[0]["charge"]) > 8.0, c.bases[0]["charge"])
	hour(23.0)
	ok("solar drops to nothing after dark", power.solar_watts(0) == 0.0 and power.daylight() < 0.05, power.daylight())
	hour(12.5)


func _check_wind() -> void:
	hour(12.5)
	weather(WorldWeather.State.CLEAR)
	await both(4)
	var calm := power.wind_watts(0)
	var calm_spin := power.spin_rate(0)
	var calm_wind := power.wind_ms()
	weather(WorldWeather.State.THUNDERSTORM)
	await both(6)
	var storm := power.wind_watts(0)
	ok("a thunderstorm turns the mast harder", storm > calm * 1.25 and power.spin_rate(0) > calm_spin and power.wind_ms() > calm_wind, [calm, storm, calm_wind, power.wind_ms()])
	var rotor: Node3D = c.bases[0]["clean"]["wind"].get_node("Nacelle/Rotor")
	var was := rotor.rotation.z
	Look.spin_turbine(c.bases[0]["clean"]["wind"], 0.25, power.spin_rate(0))
	ok("the blades actually rotate", absf(rotor.rotation.z - was) > 0.2, rotor.rotation.z)
	weather(WorldWeather.State.CLEAR)


func _check_night() -> void:
	hour(23.0)
	weather(WorldWeather.State.CLEAR)
	c.set_power(0, true)
	# Empty the bank so the gas set has to run, then measure that loud night signature.
	c.bases[0]["solar"] = 0
	c.bases[0]["wind"] = 0
	c.bases[0]["battery"] = 0
	c.bases[0]["charge"] = 0.0
	power._drive_generator(0)
	await stand(0, Vector3(0, 0.3, 4))
	WorldStimuli.skip(8.0)
	await both(4)
	var loud: Dictionary = c.signature(0)
	ok("a loud gas generator still runs with no clean kit", c.bases[0]["generator"].running and c.bases[0]["generator"].humming() and loud["noise"] > 50.0, loud)
	c.bases[0]["solar"] = 3
	c.bases[0]["wind"] = 2
	c.bases[0]["battery"] = 2
	c.bases[0]["charge"] = power.capacity(0)
	power._paint(0)
	power._drive_generator(0)
	WorldStimuli.silence(c.bases[0]["generator"])
	WorldStimuli.skip(8.0)
	await both(4)
	ok("a charged bank puts the base on Quiet Power", power.quiet(0) and not c.bases[0]["generator"].running and not c.bases[0]["generator"].humming())
	var hush: Dictionary = c.signature(0)
	ok("Quiet Power massively cuts the noise radius", hush["noise"] < loud["noise"] * 0.45 and hush["noise"] < 30.0, [loud, hush])
	ok("the stash and bench still have power", c.powered(0))
	await stand(0, Sites.STASH + Vector3(0, 0.1, 1.1))
	await look_for("Stash")
	await press_interact()
	ok("the Clan Stash opens on battery", c.stash.ui_open())
	await press_interact()
	await stand(0, Vector3(0, 0.3, 4))
	await both(3)
	ok("the plate shows battery percent and Quiet Power", c.hud.said().contains("POWER ON") and c.hud.said().contains("QUIET POWER") and c.hud._clean.text.contains("BATTERY"), c.hud.said())
	var held := float(c.bases[0]["charge"])
	power.simulate(4.0)
	ok("night Quiet Power drains the bank", float(c.bases[0]["charge"]) < held - 10.0, [held, c.bases[0]["charge"]])
	c.bases[0]["charge"] = 0.0
	power.simulate(0.2)
	ok("an empty bank starts the gas generator again", not power.quiet(0) and c.bases[0]["generator"].running)


func _check_disk() -> void:
	c.bases[0]["solar"] = 2
	c.bases[0]["wind"] = 3
	c.bases[0]["battery"] = 2
	c.bases[0]["charge"] = 33.0
	c.set_power(0, true)
	c.save_claims()
	var kept := FileAccess.get_file_as_string(FILE)
	ok("the clan file keeps the fittings", kept.contains("\"solar\": 2") and kept.contains("\"wind\": 3") and kept.contains("\"battery\": 2"), kept)
	c.bases[0]["solar"] = 0
	c.bases[0]["wind"] = 0
	c.bases[0]["battery"] = 0
	c.bases[0]["charge"] = 0.0
	c.bases[0]["mine"] = {}
	c._settle(0)
	ok("forgotten in memory", int(c.bases[0]["solar"]) == 0 and not c.claimed(0))
	c.load_claims()
	ok("read back: tiers, charge, tag and power", c.claimed(0) and c.bases[0]["tag"] == "VOLT" and int(c.bases[0]["solar"]) == 2 and int(c.bases[0]["wind"]) == 3 and int(c.bases[0]["battery"]) == 2 and is_equal_approx(float(c.bases[0]["charge"]), 33.0) and c.powered(0), power.pack_of(0))
	ok("the 3D kit comes back with the save", power.meshes_visible(0)["solar"] and power.meshes_visible(0)["wind"] and power.meshes_visible(0)["battery"])
	c.wipe()
	ok("wiping clears fittings and the file", int(c.bases[0]["solar"]) == 0 and not FileAccess.file_exists(FILE))
