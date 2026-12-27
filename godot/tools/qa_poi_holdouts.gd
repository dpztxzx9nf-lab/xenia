extends "res://tools/qa_open_world.gd"
## In-world POI holdouts: generator trigger, escalating waves, cash and supply crate, and a
## clean reset after completion or when the player walks out.
## godot --headless --path godot res://tools/qa_poi_holdouts.tscn -- --no-signin

const Holdouts := preload("res://scripts/poi_holdouts/poi_holdouts_manager.gd")
const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Loot := preload("res://scripts/poi_holdouts/holdout_loot.gd")
const Interior := preload("res://scripts/world_gen/poi_interiors/interior_loot.gd")
const Zombie := preload("res://scripts/zombie.gd")

var hold: Holdouts


func _ready() -> void:
	Engine.max_fps = 0
	seed(19)
	WorldStimuli.reset()
	Career.use_qa_account("qa_poi_holdouts")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(28)
	hold = p.get_node_or_null("PoiHoldouts")
	ok("PLAY raises the POI holdouts", hold != null)
	if hold == null:
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	hold.fast = true
	put(Places.arrival(0) + Vector3.UP * 0.05)
	await ticks(24)
	_check_rules()
	await _check_trigger()
	await _check_waves()
	await _check_crate()
	await _check_exit()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_rules() -> void:
	ok("eight major POIs have a holdout generator", hold.site_count() == 8 and Sites.SITES.size() == 8, hold.site_count())
	ok("a holdout is three to five waves", hold.waves_total >= 3 and hold.waves_total <= 5, hold.waves_total)
	ok("GL Compatibility is untouched", ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility")
	for i in hold.site_count():
		ok("%s generator sits on the ground" % Sites.title_of(i), hold.grounded(i), hold.generator_at(i))
	ok("holdout crate loot has no salvage filler", not Loot.crate_finds(hold.dice, []).any(func(row: Array) -> bool: return row[0] == "salvage"))
	for style: StringName in Interior.FINDS:
		var junk := false
		for row: Array in Interior.FINDS[style]:
			if row[0] == "salvage":
				junk = true
		ok("%s container drops no salvage filler" % style, not junk)
	ok("a far start is refused", not hold.start(0, hold.generator_at(0) + Vector3(20, 0, 0)))


func _check_trigger() -> void:
	var at: Vector3 = hold.generator_at(0)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.4, 0.12, 1.2))
	await ticks(16)
	face(p.zone.to_global(at) - p.player.global_position)
	await ticks(8)
	ok("the player left the vault for Main Town", not p.vaults.inside(), here())
	ok("the idle generator offers a start", "HOLDOUT" in hold.offered() or "START HOLDOUT" in hold.offered(), [hold.offered(), here(), at])
	var cash_before: int = p.trading.cash
	await press()
	await ticks(8)
	ok("[E] fires up the holdout generator", hold.running() and hold.phase == Holdouts.Phase.LIVE, hold.phase)
	ok("the worklight floods the POI", hold.flood_lit())
	ok("the generator hums", hold.humming())
	ok("wave 1 is live", hold.wave == 1, hold.wave)
	ok("the first wave banner is up", "WAVE 1" in hold.hud.last_banner or "HOLDOUT" in hold.hud.last_banner, hold.hud.last_banner)
	ok("wave 1 raises grounded zombies", hold.pack.size() >= 3, hold.pack.size())
	ok("those zombies stay human-scale", hold.human_scale())
	ok("no boss or giant is in the wave", hold.pack.all(func(z: Variant) -> bool: return is_instance_valid(z) and int(z.kind) != Zombie.Kind.BOSS and z.scale.distance_to(Vector3.ONE) < 0.01))
	ok("cash has not paid before the wave is cleared", p.trading.cash == cash_before, [cash_before, p.trading.cash])


func _check_waves() -> void:
	var cash_before: int = p.trading.cash
	hold.clear_wave()
	await ticks(4)
	ok("clearing wave 1 pays cash", p.trading.cash > cash_before, [cash_before, p.trading.cash, hold.last_cash])
	ok("a breather follows the wave", hold.phase == Holdouts.Phase.BREAK, hold.phase)
	var waited := 0.0
	while hold.phase == Holdouts.Phase.BREAK and waited < 2.0:
		await ticks(4)
		waited += 4.0 / 60.0
	ok("wave 2 starts after the breather", hold.phase == Holdouts.Phase.LIVE and hold.wave == 2, [hold.phase, hold.wave])
	ok("wave 2 is larger than wave 1", hold.pack.size() >= 4, hold.pack.size())
	ok("later waves press with infected hounds or wolves", hold.infected.size() >= 1, hold.infected.size())
	ok("wave 2 stays human-scale", hold.human_scale())
	# Finish the remaining waves.
	while hold.phase != Holdouts.Phase.DONE and hold.wave <= hold.waves_total:
		if hold.phase == Holdouts.Phase.LIVE:
			hold.clear_wave()
		await ticks(6)
		if hold.phase == Holdouts.Phase.IDLE:
			break
	ok("the holdout finishes after the last wave", hold.phase == Holdouts.Phase.DONE, [hold.phase, hold.wave])
	ok("finishing pays a cash bonus", hold.cash_paid >= Loot.wave_cash(1) + Loot.FINISH_CASH, hold.cash_paid)


func _check_crate() -> void:
	ok("an unlocked supply crate stands beside the generator", hold.crate_at().is_finite(), hold.crate_at())
	var crate_gap := hold.crate_at().distance_to(hold.generator_at(hold.active if hold.active >= 0 else 0))
	ok("the crate is right beside the generator", crate_gap < 3.0, crate_gap)
	var finds: Array = hold.crate_loot
	ok("the crate holds high-impact kit", finds.any(func(row: Array) -> bool: return row[0] == "cash") and finds.any(func(row: Array) -> bool: return row[0] == "fuel_can") and finds.any(func(row: Array) -> bool: return row[0] == "barricade") and finds.any(func(row: Array) -> bool: return row[0] == "medkit") and finds.any(func(row: Array) -> bool: return row[0] == "scrap"), finds)
	ok("the crate holds no salvage filler", not finds.any(func(row: Array) -> bool: return row[0] == "salvage"), finds)
	var cash_before: int = p.trading.cash
	var scrap_before: int = p.trading.scrap
	if hold.crate_at().is_finite():
		put(hold.crate_at() + Vector3(0.2, 0.12, 1.1))
		await ticks(12)
		await press()
		await ticks(8)
	ok("opening the crate pays cash", p.trading.cash > cash_before, [cash_before, p.trading.cash])
	ok("opening the crate pays scrap", p.trading.scrap > scrap_before, [scrap_before, p.trading.scrap])
	ok("the holdout resets after the crate is taken", hold.phase == Holdouts.Phase.IDLE and hold.alive() == 0 and not hold.crate_at().is_finite(), [hold.phase, hold.alive()])
	ok("the worklight goes out on reset", not hold.flood_lit() and not hold.humming())


func _check_exit() -> void:
	var at: Vector3 = hold.generator_at(1)
	p._open_ground(at + Vector3.UP * 0.12)
	put(at + Vector3(0.3, 0.12, 1.1))
	await ticks(12)
	ok("a second POI generator can start", hold.start(1, hold.generator_at(1)) and hold.running(), hold.phase)
	ok("the second holdout raises a wave", hold.alive() > 0, hold.alive())
	put(at + Vector3(80, 0.12, 0))
	await ticks(10)
	ok("walking out of the POI resets the holdout", hold.phase == Holdouts.Phase.IDLE and hold.alive() == 0, [hold.phase, hold.alive()])
	ok("exit leaves no crate behind", not hold.crate_at().is_finite())
	ok("exit quiets the generator", not hold.flood_lit() and not hold.humming())


func press() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame
	await ticks(2)
