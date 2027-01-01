extends Node
## Guns get dirty, jam when they are neglected, and are cleaned by holding Reload.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_gun_wear.tscn -- --no-signin

const Wear := preload("res://scripts/gun_wear.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Hud := preload("res://scripts/combat_hud.gd")

var fails := 0
var p: Node
var who: Node
var went_down: Array = []


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		who.health = who.max_health
		await get_tree().physics_frame


func press(action: String, on: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = on
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ready() -> void:
	_check_numbers()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	who = p.player
	await ticks(40)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	who.gun_worn.connect(func(kind: String, tier: int) -> void: went_down.append([kind, tier]))
	await _check_play()
	await _check_saves()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_numbers() -> void:
	for tier in 6:
		ok("a clean gun never jams, %s" % Rarity.tier_name(tier), Wear.jam_chance("m4", tier, 0.0) == 0.0 and Wear.jam_chance("m4", tier, Wear.DIRTY - 0.01) == 0.0)
	ok("a better one jams less and stays clean longer", Wear.jam_chance("m4", 4, 1.0) < Wear.jam_chance("m4", 0, 1.0) and Wear.per_shot("m4", 4) < Wear.per_shot("m4", 0))
	ok("a revolver, a pump and a bolt never jam", ["revolver", "mossberg", "bolt", "sawed_off"].all(func(kind: String) -> bool: return Wear.jam_chance(kind, 0, 1.0) == 0.0))
	ok("launchers, saws and blades do not get dirty", ["rpg", "m79", "chainsaw", "flamethrower", "crossbow", "katana"].all(func(kind: String) -> bool: return not Wear.fouls(kind)))
	var counts := {}
	for kind: String in Weapons.ORDER:
		if kind != "" and Wear.fouls(kind) and kind != Homemade.PIPE_GUN:  # That one is meant to, see qa_homemade.
			counts[kind] = roundi(Wear.DIRTY / Wear.per_shot(kind, 0))
	ok("every gun fires many rounds before it is dirty", counts.values().min() >= 80, counts)
	var wear := Wear.new()
	wear.dice.seed = 5
	var jams := 0
	wear.dirt["m4"] = 1.0
	for i in 3000:
		wear.shot("m4", 0, 10)
		jams += int(wear.jammed("m4"))
		wear.clear_jam("m4")
	ok("the worst gun there is jams about once in 70 shots", jams > 25 and jams < 62, jams)


func _check_play() -> void:
	who.take_weapon("m4", Rarity.Tier.EPIC)
	await ticks(40)
	ok("a found gun is clean", who.wear.of("m4") == 0.0 and who.gun_trouble() == "")
	ok("it looks less worn than a beat up one", who.gun_look() < Wear.look(0, 0.0), who.gun_look())
	var rounds: int = who._mag()
	press("attack", true)
	await ticks(30)
	press("attack", false)
	await ticks(5)
	ok("shooting makes it dirty", who._mag() < rounds and is_equal_approx(who.wear.of("m4"), (rounds - who._mag()) * Wear.per_shot("m4", 3)), who.wear.of("m4"))
	# A jam.
	who.wear.dirt["m4"] = 0.9
	who.wear.jams["m4"] = true
	rounds = who._mag()
	press("attack", true)
	await ticks(20)
	press("attack", false)
	ok("a jammed gun does not fire", who._mag() == rounds and who.gun_trouble() == "jam")
	press("reload", true)
	await ticks(2)
	press("reload", false)
	ok("Reload clears it", who.work() == &"jam", who.reload_phase())
	await ticks(int(Wear.CLEARING * 60.0) + 4)
	ok("in under a second, and no round is lost", who.gun_trouble() == "dirty" and not who._reloading and who._mag() == rounds, [who.gun_trouble(), who._mag()])
	who.wear.dice.seed = 1
	press("attack", true)
	await ticks(8)
	press("attack", false)
	ok("then it fires again", who._mag() < rounds)
	who.wear.clear_jam("m4")
	# Cleaning. With rounds missing the reload comes first.
	await ticks(20)
	press("reload", true)
	await ticks(5)
	ok("Reload still reloads a dirty gun", who._reloading and who.work() == &"")
	var frames := 0
	while who.work() != &"clean" and frames < 400:
		frames += 1
		await ticks(1)
	ok("held on, it goes over to cleaning", who.work() == &"clean" and who._mag() == who.mag_capacity("m4"), frames)
	await ticks(60)
	press("reload", false)
	await ticks(3)
	ok("letting go stops it, and the gun is as dirty as before", not who._reloading and who.wear.is_dirty("m4"))
	press("reload", true)
	await ticks(int((Wear.CLEANING + Wear.HOLD) * 60.0) + 8)
	press("reload", false)
	ok("held to the end it is clean", who.wear.of("m4") == 0.0 and not who._reloading and who._mag() == who.mag_capacity("m4"), who.wear.of("m4"))
	press("reload", true)
	await ticks(50)
	ok("a clean gun is left alone", not who._reloading)
	press("reload", false)
	# Neglect.
	who.wear.dirt["m4"] = 0.9999
	press("attack", true)
	await ticks(3)
	press("attack", false)
	ok("one that is never cleaned goes down a step", who.loot_rarity_of("m4") == Rarity.Tier.RARE and went_down == [["m4", Rarity.Tier.RARE]], went_down)
	who.set_loot_rarity("m4", Rarity.Tier.EPIC)
	ok("the bench brings it back, and clean", who.loot_rarity_of("m4") == Rarity.Tier.EPIC and who.wear.of("m4") == 0.0)
	who.set_loot_rarity("m4", Rarity.Tier.CONTRABAND)
	who.wear.dirt["m4"] = 0.9999
	who.wear.jams.clear()
	await ticks(10)
	press("attack", true)
	await ticks(3)
	press("attack", false)
	ok("what the Black Market sold keeps its condition", who.loot_rarity_of("m4") == Rarity.Tier.CONTRABAND)
	who.in_match = true
	ok("in a match nothing of this counts", not who.guns_wear() and who.gun_trouble() == "" and who.gun_look() == 0.0)
	who.in_match = false
	who.wear.clean("m4")


func _check_saves() -> void:
	who.take_weapon("ak", Rarity.Tier.RARE)
	who.wear.dirt["ak"] = 0.5
	who._save_wear("ak")
	DevMode._loaded = false
	ok("how dirty it is comes back with the game", is_equal_approx(DevMode.dirt_of("ak"), 0.5) and DevMode.tier_of("ak") == Rarity.Tier.RARE, DevMode.dirt_of("ak"))
	who.drop_weapon("ak")
	ok("put away, it is forgotten", DevMode.dirt_of("ak") == 0.0)
	var old := ConfigFile.new()
	old.set_value("loadout", "looted", PackedStringArray(["scar"]))
	old.set_value("loadout", "tiers", {"scar": 4})
	old.save(DevMode.SAVE_PATH)
	DevMode._loaded = false
	ok("a legendary gun from before is Like New and clean", DevMode.tier_of("scar") == 4 and Rarity.tier_name(4) == "LIKE NEW" and DevMode.dirt_of("scar") == 0.0)
	await ticks(1)
