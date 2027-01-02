extends Node
## The hordes of the night, in the player's own world: when they come, the walk, a noise that leads
## them astray, a night that is held and what it brings, one that is lost and what it costs, wire,
## and what is kept on disk.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_siege.tscn -- --no-signin

const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Siege := preload("res://scripts/player_bases/base_siege.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const Zombie := preload("res://scripts/zombie.gd")

const SAVE := "user://qa_base_siege.json"
const SKILL_SAVE := "user://qa_base_siege_skills.json"

var fails := 0
var p: Node3D
var bases: Bases
var siege: Siege


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		await get_tree().physics_frame


func until(done: Callable, most: int) -> bool:
	for i in most:
		if done.call():
			return true
		await ticks(1)
	return done.call()


func _wipe() -> void:
	Save.path = SAVE
	SkillTrees.save_override = SKILL_SAVE
	for path: String in [SAVE, SKILL_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	bases = p.player_bases
	siege = bases.watch.attacks.siege
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	_check_rules()
	await _check_warning()
	await _check_astray()
	await _check_held()
	await _check_crate()
	await _check_wire()
	await _check_lost()
	await _check_hurried_home()
	_check_disk()
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_rules() -> void:
	var core := Vector3(812.4, 10.0, -344.0)
	var day := 2880.0
	var at := Siege.arrives(core, 2, day)
	ok("they come at an hour of the night", Siege.hour_of(core) in Siege.HOURS and absf(at / day - 2.0 - Siege.hour_of(core) / 24.0) < 0.0001)
	ok("a place has the same hour in every game, whatever the last digit", Siege.hour_of(core) == Siege.hour_of(core + Vector3(0.004, 3.0, -0.004)))
	ok("the next one is always ahead, and a day at most", Siege.next_at(core, at - 1.0, day) == at and Siege.next_at(core, at + 1.0, day) == at + day)
	var row := Rules.clean({"uid": "0123456789abcdef", "at": [0, 0, 0], "yaw": 0.0, "held": 3.0, "works": {"wire": 7, "siren": 1, "moat": 2}})
	ok("what another game says of its nights is checked", row["held"] == 3 and row["works"] == {"wire": 2, "siren": 1}, [row["held"], row["works"]])
	ok("a base from before has none", Rules.clean({"uid": "0123456789abcdef", "at": [0, 0, 0], "yaw": 0.0})["works"] == {})
	ok("and so is what it says of a night", Siege.checked([[1, 0, 3, 9, 500, 60, 12, 1], [1, 9, 3, 0, 5, 60, 12, 1], "x", [1, 0]]).size() == 1)


func stand(spot: Vector3) -> void:
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await ticks(4)


func _spot() -> Vector3:
	for spot: Vector3 in [Places.stand([&"camp", 160.0, 120.0]), Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0])]:
		if bases.valid_surface(spot)["ok"]:
			return spot
	return Places.stand([&"camp", 200.0, 60.0])


## The clock stands this many seconds before they are due.
func before(seconds: float, nights_on := 0) -> void:
	bases.stir = 420.0  # Word of it has spread long ago. How it does is for qa_base_pull.gd.
	siege._count = 0.0
	var day: float = siege.day.call()
	var night := floori(p.zone.atmosphere._seconds / day) + nights_on
	while Siege.Crew.comes(bases.core_at(), night, bases.nights_held):
		night += 1  # Those with a truck have a check of their own.
	p.zone.atmosphere._seconds = Siege.arrives(bases.core_at(), night, day) - seconds


## What stands on the maps about the night, and what has been said of it.
func told() -> Array:
	return News.rows().filter(func(row: Dictionary) -> bool: return String(row["title"]).contains("your base") or String(row["title"]).contains("Your base"))


func said(line: String) -> bool:
	return p.find_child("WorldNews", true, false).spoken.has(line)


func band() -> Dictionary:
	return p.hordes.bands.get(siege.rows[0]["slot"], {}) if siege.rows.has(0) else {}


func _gap() -> float:
	return Attacks._flat(p.hordes.row(siege.rows[0]["slot"])["at"], bases.core_at())


func _check_warning() -> void:
	var spot := _spot()
	await stand(spot)
	ok("a core stands", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	p.trading.add_hardware(9000, "QA")
	p.trading.add_scrap(3000, "QA")
	before(Siege.LEAD - 1.0)
	await ticks(40)
	ok("a bare core draws nobody", siege.rows.is_empty() and bases.watch.night.when_words(bases).contains("Too small"), siege.rows)
	ok("there is no wire before a night was held", not bases.place_or_upgrade("wire", -1) and bases.last_error.contains("1 night"), bases.last_error)
	for each: Array in [["walls", -1], ["vault", 4], ["generator", 0]]:
		bases.place_or_upgrade(each[0], each[1])
	bases.stash_hardware = 400
	bases.stash_scrap = 100
	ok("something worth coming for stands", bases.worth() == 3 and Siege.wanted(bases), bases.last_error)
	before(Siege.LEAD + 30.0)
	await ticks(30)
	ok("nothing before it is time", siege.rows.is_empty())
	print("WHEN ", bases.watch.night.when_words(bases))
	ok("the core says when", bases.watch.night.when_words(bases).begins_with("Next horde, about ") and bases.watch.night.when_words(bases).ends_with("in 5 min"))
	before(Siege.LEAD - 0.5)
	var from := Time.get_ticks_usec()
	ok("a horde sets out four minutes ahead", await until(func() -> bool: return not bases.watch.night.rows.is_empty(), 400), siege.rows)
	print("TIME to find a way %.1f ms a tick at most" % ((Time.get_ticks_usec() - from) / 1000.0 / 160.0))
	ok("it is really out there, as far as four minutes take", not band().is_empty() and absf(_gap() - Attacks.APPEAR - Siege.LEAD * Hordes.PACE) < 12.0, _gap())
	ok("as many as it says", p.hordes.size_of(siege.rows[0]["slot"]) == siege.rows[0]["size"] and siege.rows[0]["size"] >= Siege.LEAST and siege.rows[0]["eta"] > 225.0, siege.rows[0]["size"])
	ok("on dry land", p.hordes.row(siege.rows[0]["slot"])["at"].y > Hordes.SHORE)
	ok("the radio says so, and the map shows where", await until(func() -> bool: return said("raid_horde"), 1500) and told().size() == 1 and told()[0]["left"] > 200.0 and told()[0]["line"].contains("drawn by"), told())
	var slot: int = siege.rows[0]["slot"]
	var size: int = siege.rows[0]["size"]
	p.hordes.told = p.hordes.pack_rows()
	p._become_keeper()
	await ticks(30)
	ok("if another game takes over, it still comes", siege.on(0) and siege.rows[0]["slot"] == slot and siege.rows[0]["left"] == size and band().get("siege") == 0, siege.rows)
	var was := _gap()
	await ticks(600)
	ok("and it walks", was - _gap() > 15.0 and was - _gap() < 25.0, was - _gap())
	ok("nobody can move the base from under it", bases._move_trouble() != "")


func _check_astray() -> void:
	var at: Vector3 = p.hordes.row(siege.rows[0]["slot"])["at"]
	var aside := at + (at - bases.core_at()).normalized().rotated(Vector3.UP, 1.2) * 60.0
	WorldStimuli.sound(WorldStimuli.Kind.HORN, p.zone.to_global(aside), 60.0, self)
	await ticks(20)
	ok("a horn leads it off", band()["why"] == Hordes.Why.NOISE, band())
	p.hordes.told = p.hordes.pack_rows()
	p._become_keeper()
	await ticks(12)
	ok("whoever takes over just then still knows whose it is", siege.on(0) and band().get("siege") == 0 and siege.rows[0]["left"] > 0, siege.rows)
	WorldStimuli.silence(self)
	ok("and then it comes on again", await until(func() -> bool: return band().get("why") == Hordes.Why.SIEGE, 4000) and band()["goal"].distance_to(Vector2(bases.core_at().x, bases.core_at().z)) < 1.0)


func attackers() -> Array:
	return p._zombies.values().filter(func(each: Node3D) -> bool: return is_instance_valid(each) and each.siege != null and not each.dead)


func kill_all() -> void:
	for each: Node3D in p._zombies.values():
		if is_instance_valid(each) and not each.dead and bases.core_at().distance_to(p.zone.to_local(each.global_position)) < 160.0:
			for i in 3:
				p._land_hit(0, each.arena_id, 6.0, Zombie.Zone.BODY)


## Puts it this near, still on its way.
func bring(gap: float) -> void:
	var pack: Dictionary = p.hordes.row(siege.rows[0]["slot"])
	var way: Vector3 = (pack["at"] - bases.core_at()).slide(Vector3.UP).normalized()
	var at := bases.core_at() + way * gap
	pack["at"] = Vector3(at.x, Places.height_at(at.x, at.z), at.z)


func _check_held() -> void:
	await stand(bases._at + Vector3(2, 0, 5))
	bring(118.0)
	ok("they come up to the walls", await until(func() -> bool: return attackers().size() >= 4, 3000), [attackers().size(), siege.rows])
	ok("which is news", siege.rows[0]["phase"] == Siege.Phase.HERE and bases.watch.night.rows[0][1] == Siege.Phase.HERE and bases.watch.hud.standing().contains("INFECTED LEFT"), bases.watch.hud.standing())
	ok("nobody is counted twice", siege.rows[0]["left"] <= siege.rows[0]["size"], [siege.rows[0]["left"], siege.rows[0]["size"]])
	bases.toggle_power()
	await ticks(60 * 34)
	ok("silence does not send them home", siege.on(0) and attackers().size() > 0, siege.rows)
	bases.toggle_power()
	var cash := int(p.trading.hardware)
	var won: bool = await until(func() -> bool: kill_all(); return siege.rows.get(0, {}).get("phase", -1) == Siege.Phase.HELD, 9000)
	ok("once all are down the night is held", won, [siege.rows, bases.watch.attacks.rows, p.hordes.bands])
	await ticks(3)
	ok("and nothing is left on the map but the crate", told().size() <= 1 and said("raid_held") or await until(func() -> bool: return said("raid_held"), 1200), told())
	ok("the base remembers it", bases.nights_held == 1)
	before(60.0)
	ok("the board speaks of the next night, though this one's hour is still to come", bases.watch.night.when_words(bases).ends_with("in 49 min"), bases.watch.night.when_words(bases))
	ok("nothing is left at the top of the screen", await until(func() -> bool: return bases.watch.hud.standing() == "", 60), bases.watch.hud.standing())
	ok("nobody is handed money for it", int(p.trading.hardware) <= cash + 60 * siege.rows.get(0, {}).get("size", 20), [cash, p.trading.hardware])
	await ticks(60 * 12)
	ok("once", bases.nights_held == 1 and siege.rows.is_empty() and bases.watch.night.rows.is_empty())


func _check_crate() -> void:
	ok("a crate is on its way", siege.crates.size() == 1, siege.crates)
	if siege.crates.is_empty():
		return
	var next := Siege.new()
	next.attacks = bases.watch.attacks
	next.hordes = p.hordes
	next.adopt([], siege.pack()["crates"], 0.0)
	ok("whoever runs the zombies next has the same crate", next.crates.size() == 1 and next.crates[0]["for"] == siege.crates[0]["for"] and next.crates[0]["rows"].slice(0, 6) == siege.crates[0]["rows"].slice(0, 6), siege.pack()["crates"])
	ok("the night just held counts for what is in it", siege.crates[0]["for"][1] == 1, siege.crates[0]["for"])
	next.adopt([], siege.pack()["crates"], 800.0)
	ok("and it lies there no longer for being handed on", absf(next.crates[0]["left"] - siege.crates[0]["left"] + 800.0) < 1.0, [next.crates[0]["left"], siege.crates[0]["left"]])
	var at: Vector3 = siege.crates[0]["at"]
	ok("it lands outside the walls, near by", not bases.walls_in(at) and Attacks._flat(at, bases.core_at()) < 32.0)
	ok("not before it is down", not siege.open(siege.crates[0]["id"], at))
	ok("it comes down", await until(func() -> bool: return bases.watch.night._shown.size() == 1 and bases.watch.night._shown.values()[0].waits(), 60 * 40))
	await stand(at + Vector3(1.9, 0, 0))
	ok("nobody opens it from far off", not siege.open(siege.crates[0]["id"], at + Vector3(12, 0, 0)))
	var crate: Node3D = bases.watch.night._shown.values()[0]
	var lay: int = p.loot._all_pickups().size()
	crate.begin_unlock()
	ok("the lid comes off", await until(func() -> bool: return crate.opened, 60 * 6), siege.crates)
	await ticks(30)
	ok("and it all lies on the ground", p.loot._all_pickups().size() >= lay + 6, p.loot._all_pickups().size() - lay)
	ok("a second time there is nothing", not siege.open(siege.crates[0]["id"], at))
	kill_all()


func _check_wire() -> void:
	ok("one night teaches wire, and not yet a siren", bases.place_or_upgrade("wire", -1) and bases.tier_of("wire") == 1 and not bases.place_or_upgrade("siren", -1), bases.last_error)
	ok("it lies round the wall", bases._root.get_node_or_null(^"Wire") != null)
	bases.nights_held = 2
	ok("two nights a siren", bases.place_or_upgrade("siren", -1) and Siege.lead_of(bases) == Siege.LEAD + Siege.SIREN and bases._root.get_node_or_null(^"SirenMast") != null, bases.last_error)
	await stand(bases._at + Vector3(2, 0, 5))
	var spot := bases.core_at() + Vector3(-12.0, 0.0, 0.0).rotated(Vector3.UP, bases._yaw).normalized() * 16.4
	spot.y = Places.height_at(spot.x, spot.z) + 0.05
	var one: CharacterBody3D = p.raise_held(spot, Zombie.Kind.WALKER, 0)
	p._packs[0]["left"] = int(p._packs[0]["left"]) + 1
	bases.watch.attacks._brief(bases, one)
	var full: float = one.health
	bases.watch.attacks._wire(bases, one, 0.2)
	ok("it cuts and holds up whoever is in it", one.health < full and one.chase_speed < 1.5, [full, one.health, one.chase_speed])
	one.global_position = p.zone.to_global(bases.core_at() + (spot - bases.core_at()) * 1.5)
	bases.watch.attacks._brief(bases, one)
	bases.watch.attacks._wire(bases, one, 0.2)
	ok("and nobody else", one.chase_speed > 2.0)
	kill_all()
	await ticks(5)


func _begin_night() -> void:
	siege.crates.clear()
	bases.wear = {}
	bases._show_wear()
	before(Siege.lead_of(bases) - 0.5, 1)
	await until(func() -> bool: return siege.rows.has(0) and siege.rows[0]["slot"] >= 0, 400)


func _check_lost() -> void:
	bases.stash_hardware = 400
	bases.stash_scrap = 100
	var worth := bases.worth()
	await stand(bases._at + Vector3(700, 0, 0))
	await _begin_night()
	ok("it comes although nobody is home", siege.on(0), siege.rows)
	bring(110.0)
	ok("nobody fights it out there", await until(func() -> bool: return siege.rows[0]["phase"] == Siege.Phase.HERE, 1500) and attackers().is_empty(), siege.rows)
	await ticks(5)
	ok("whoever is out is told to come home", bases.watch.hud.standing().contains("GO BACK"), bases.watch.hud.standing())
	var from := Engine.get_physics_frames()
	ok("in the end they get at the vault", await until(func() -> bool: return siege.rows.get(0, {}).get("phase", -1) == Siege.Phase.LOST, 60 * 600), [bases.wear, siege.rows])
	print("TIME to break in with nobody home %.0f s" % ((Engine.get_physics_frames() - from) / 60.0))
	await ticks(5)
	ok("nothing of it stays on the map", told().is_empty(), told())
	ok("it costs a quarter of what was stored", bases.stash_hardware == 300 and bases.stash_scrap == 75, [bases.stash_hardware, bases.stash_scrap])
	ok("and nothing that was built", bases.worth() == worth and bases._planted and bases.nights_held == 2)
	await ticks(60 * 13)
	ok("then they are gone, and it cost no more", siege.rows.is_empty() and bases.stash_hardware == 300 and bases.watch.attacks.draw.coming(0) == 0 and siege.crates.is_empty())
	bases.mend()


func _check_hurried_home() -> void:
	await _begin_night()
	bring(110.0)
	await until(func() -> bool: return siege.rows[0]["phase"] == Siege.Phase.HERE, 1500)
	ok("they are at it", await until(func() -> bool: return not bases.wear.is_empty(), 60 * 120) and siege.on(0), bases.wear)
	await stand(bases._at + Vector3(2, 0, 5))
	ok("whoever hurries home finds them there", await until(func() -> bool: return attackers().size() >= 4, 2400), [attackers().size(), siege.rows])
	await stand(bases._at + Vector3(700, 0, 0))
	ok("whoever runs again leaves them to it", await until(func() -> bool: return attackers().is_empty() and bases.watch.attacks.draw.coming(0) > 0, 60 * 25) and siege.on(0), siege.rows)
	await stand(bases._at + Vector3(2, 0, 5))
	ok("and can still win", await until(func() -> bool: kill_all(); return siege.rows.get(0, {}).get("phase", -1) == Siege.Phase.HELD, 9000), siege.rows)


func _check_disk() -> void:
	bases.save_state()
	var held := bases.nights_held
	bases.nights_held = 0
	bases.fitted = {}
	bases.load_state()
	ok("nights and what they taught are kept", bases.nights_held == held and bases.fitted == {"wire": 1, "siren": 1}, [bases.nights_held, bases.fitted])
