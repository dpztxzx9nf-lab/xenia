extends "res://tools/qa_open_world.gd"
## The core loop's systems side by side in one live world: pods, bases, both skill screens,
## holdouts, the backpack and the Black Market. One press of the key does one thing, one screen is
## open at a time and has the keys to itself, and what was earned is there after a new start.
## godot --headless --path godot res://tools/qa_core_loop.tscn -- --no-signin
##
## With --part=cost it only measures how long the frames take.
##
## Everything it saves goes into files of its own, which it removes again.

const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const RunSkills := preload("res://scripts/skill_tree/run_skill_tree.gd")
const SAVES := {
	"bases": preload("res://scripts/player_bases/player_base_save.gd"),
	"run_skills": preload("res://scripts/skill_tree/run_skill_save.gd"),
	"mods": preload("res://scripts/weapon_mods/weapon_mod_save.gd"),
	"life": preload("res://scripts/wildlife/wildlife_save.gd"),
	"cash": preload("res://scripts/world_gen/wallet_save.gd"),
	"pack": preload("res://scripts/vehicles/logistics_save.gd"),
	"kits": preload("res://scripts/survival/dropped_kit_save.gd"),
	"survival": preload("res://scripts/survival/survival_save.gd"),
	"throwables": preload("res://scripts/throwables/throwables_save.gd"),
	"vaults": preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd"),
	"drains": preload("res://scripts/world_gen/storm_drains/drain_save.gd"),
	"steps": preload("res://scripts/hud/first_steps.gd"),
}
const OLD_SKILLS := "user://qa_core_loop_old_skills.json"
const BUILDS := "user://qa_core_loop_builds.cfg"
const CAREER := "qa_core_loop"
const SCREENS: Array[String] = ["backpack", "skill tree", "perks", "base builder", "market", "pod board"]


func _file(id: String) -> String:
	return "user://qa_core_loop_%s.json" % id


func _files() -> Array[String]:
	var made: Array[String] = [OLD_SKILLS, BUILDS, "user://xenia_career_%s.json" % CAREER]
	for id: String in SAVES:
		made.append(_file(id))
	return made


func _clean_up() -> void:
	for path in _files():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	RunSkills.save_override = _file("run_skills")
	SkillTrees.save_override = OLD_SKILLS
	await _start()
	if "--part=cost" in OS.get_cmdline_user_args():
		p.player_bases.plant_core(_surface())
		await _check_cost()
		await _leave()
		return
	await _check_one_press()
	await _check_one_offer()
	await _check_planting()
	await _check_screens()
	await _check_vault()
	await _check_skills()
	await _check_new_start()
	await _leave()


func _leave() -> void:
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_core_loop  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _start() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	clear_all()
	p.get_node(^"Wildlife")._loose = false
	p.player.equip_weapon("m4")
	await ticks(5)


# Input

func key(code: Key, frames := 2) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		for i in frames:
			await get_tree().process_frame
	await get_tree().process_frame


func hold_key(seconds: float) -> void:
	Input.action_press("interact")
	await get_tree().create_timer(seconds).timeout
	Input.action_release("interact")
	await ticks(3)


func click() -> void:
	Input.action_press("attack")
	await ticks(6)
	Input.action_release("attack")
	await ticks(2)


func users() -> Array:
	return p._key_users


func offers() -> PackedStringArray:
	var made := PackedStringArray()
	for each: Node in users():
		if each.offered() != "":
			made.append("%s: %s" % [each.name, each.offered()])
	for early: Node in [p.props, p.logistics]:
		if early.hud.offered() != "":
			made.append("%s: %s" % [early.name, early.hud.offered()])
	if p._prompt.text != "":
		made.append("world: %s" % p._prompt.text)
	return made


## Every screen that is open just now, by name.
func open_now() -> Array[String]:
	var made: Array[String] = []
	if p.get_node(^"BlackMarket").ui_open():
		made.append("market")
	if p.tunnel_transit.ui_open():
		made.append("pod board")
	if p.player_bases.builder.ui_open():
		made.append("base builder")
	if p.run_skill_panel.ui_open():
		made.append("skill tree")
	if p.skill_panel.ui_open():
		made.append("perks")
	if _hud().is_open():
		made.append("backpack")
	if p.hud.paused() and p.hud.pause.is_open:
		made.append("pause")
	return made


func _hud() -> CanvasLayer:
	return p.find_child("TacticalHud", true, false)


func _surface() -> Vector3:
	return Places.stand([&"camp", 120.0, 60.0])  # Clear of the cabins, which a base has to be.


# One press, one thing

func _check_one_press() -> void:
	var bases: Node3D = p.player_bases
	for i in Transit.STATIONS.size():
		put(Transit.terminal_of(i) + Vector3.UP * 0.1)
		await ticks(50)
		var before := here()
		await key(KEY_E)
		await ticks(4)
		ok("%s: the key opens the board and nothing else" % Transit.name_of(i), open_now() == (["pod board"] as Array[String]) and not bases.planted() and here().distance_to(before) < 0.6, [open_now(), offers(), bases.planted()])
		await key(KEY_ESCAPE)
		ok("%s: Escape shuts it and pauses nothing" % Transit.name_of(i), open_now().is_empty() and not p.player.overlay_locked, open_now())
		if p.hud.pause.is_open:
			p.hud.pause.resume()


func _check_one_offer() -> void:
	var spots := {}
	for i in Transit.STATIONS.size():
		spots["pod " + Transit.name_of(i)] = Transit.terminal_of(i)
	for i in Holdouts.count():
		spots["holdout " + Holdouts.title_of(i)] = Holdouts.stand_of(i) + Vector3(1.6, 0.0, 0.0)
	for stall: Node3D in p.get_node(^"BlackMarket").stalls:
		spots["stall " + stall.title] = p.zone.to_local(stall.front())
	for i in Vaults.STATIONS.size():
		spots["hatch " + String(Vaults.STATIONS[i]["name"])] = Vaults.doorstep_of(i)
	for named: String in spots:
		put(spots[named] + Vector3.UP * 0.1)
		await ticks(50)
		ok("%s: one offer at a time" % named, offers().size() == 1, offers())


func _check_planting() -> void:
	var bases: Node3D = p.player_bases
	put(_surface())
	Input.action_press("move_forward")
	await ticks(40)
	ok("the core is not offered to somebody passing by", bases.offered() == "", bases.offered())
	Input.action_release("move_forward")
	await ticks(60)
	ok("nor to somebody who just stands there", bases.offered() == "", offers())
	bases.start_placing()
	await ticks(10)
	ok("but it is once they ask for it", "Plant Base Core" in bases.offered(), offers())
	await key(KEY_ESCAPE)
	await ticks(10)
	ok("Escape puts it away and pauses nothing", bases.offered() == "" and not bases.placing and not p.hud.pause.is_open, offers())
	bases.start_placing()
	await click()
	ok("and so does a shot", not bases.placing and bases.offered() == "", offers())
	_hud()._open_pack()
	_hud()._core_btn.pressed.emit()
	await ticks(10)
	ok("the backpack starts it too", not _hud().is_open() and "Plant Base Core" in bases.offered(), offers())
	bases.stop_placing()
	p.hud.pause.open()
	p.hud.pause._core.pressed.emit()
	await ticks(10)
	ok("and so does the pause menu", not p.hud.pause.is_open and "Plant Base Core" in bases.offered(), offers())
	await key(KEY_E)
	ok("a tap does not plant it", not bases.planted())
	await hold_key(1.3)
	ok("holding the key does", bases.planted(), [bases.last_error, offers()])
	await ticks(10)
	ok("and then the core is there to build on", "Open Base Builder" in bases.offered(), offers())


# One screen at a time

func _open(screen: String) -> void:
	match screen:
		"backpack":
			await key(KEY_TAB)
		"skill tree":
			await key(KEY_O)
		"perks":
			await key(KEY_K)
		"base builder":
			put(p.player_bases.core_at() + Vector3(0.0, 0.1, 1.6))
			await ticks(10)
			await key(KEY_E)
		"market":
			put(p.zone.to_local(p.get_node(^"BlackMarket").stalls[0].front()) + Vector3.UP * 0.1)
			await ticks(20)
			await key(KEY_E)
		"pod board":
			put(Transit.terminal_of(0) + Vector3.UP * 0.1)
			await ticks(20)
			await key(KEY_E)
	await ticks(2)


func _check_screens() -> void:
	for screen in SCREENS:
		put(_surface() + Vector3(0.0, 0.1, 12.0))
		await ticks(10)
		var only: Array[String] = [screen]
		await _open(screen)
		ok("%s opens" % screen, open_now() == only, open_now())
		var at := here()
		var ammo: String = p.player.ammo_text()
		var held: String = p.player.weapon
		for code: Key in [KEY_TAB, KEY_O, KEY_K, KEY_I, KEY_2, KEY_3, KEY_G, KEY_B, KEY_F]:
			# Its own key shuts a screen, and that is right.
			if code in {"backpack": [KEY_TAB, KEY_I], "skill tree": [KEY_O], "perks": [KEY_K]}.get(screen, []):
				continue
			await key(code)
			if open_now() != only:
				ok("%s: %s opens nothing over it" % [screen, OS.get_keycode_string(code)], false, open_now())
				break
		ok("%s keeps the keys to itself" % screen, open_now() == only and p.player.weapon == held, [open_now(), p.player.weapon])
		await click()
		Input.action_press("move_forward")
		await ticks(20)
		Input.action_release("move_forward")
		ok("%s: a click fires nothing and nobody walks off" % screen, p.player.ammo_text() == ammo and here().distance_to(at) < 0.4, [ammo, p.player.ammo_text(), here().distance_to(at)])
		if screen == "pod board" and not p.tunnel_transit.hud.board_open:
			continue
		await key(KEY_ESCAPE)
		await ticks(3)
		ok("%s: Escape shuts it and pauses nothing" % screen, open_now().is_empty() and not p.player.overlay_locked, open_now())
		if p.hud.pause.is_open:
			p.hud.pause.resume()
	await _open("base builder")
	await key(KEY_E)
	await ticks(4)
	ok("the key that opened the builder shuts it again", open_now().is_empty(), open_now())


# The vault gives back what it took

func _check_vault() -> void:
	var bases: Node3D = p.player_bases
	var purse: Node = p.trading
	purse.add_cash(5000)
	purse.add_scrap(5000)
	ok("a vault goes up", bases.place_or_upgrade("vault", 0), bases.last_error)
	put(bases.core_at() + bases.Catalog.bay_offset(0).rotated(Vector3.UP, bases._yaw) + Vector3.UP * 0.1)
	await ticks(20)
	var cash: int = purse.cash
	var scrap: int = purse.scrap
	ok("it says what a tap and a hold do", "Store" in bases.offered(), offers())
	await key(KEY_E)
	await ticks(4)
	ok("a tap puts a step of both away", bases.stash_cash == bases.VAULT_STEP and purse.cash == cash - bases.VAULT_STEP and purse.scrap == scrap - bases.VAULT_STEP, [bases.stash_cash, purse.cash])
	await hold_key(1.3)
	ok("holding the key takes it all out again", bases.stash_cash == 0 and purse.cash == cash and purse.scrap == scrap, [bases.stash_cash, cash, purse.cash])


# Skills

func _check_skills() -> void:
	var skills: Node = p.run_skills
	var pack: RefCounted = p.logistics.pack
	skills.tick_world()
	ok("the skill tree leaves the backpack its sixteen tiles", pack.capacity >= 16, pack.capacity)
	var before: int = pack.capacity
	skills.grant_points(3)
	ok("a pack perk is learned", skills.unlock("trail_pack"))
	skills.tick_world()
	ok("and adds to them", pack.capacity == before + 2 and _hud().bag.room() == before + 2, [pack.capacity, _hud().bag.room()])
	ok("a steadier hand is learned", skills.unlock("quick_reload") and skills.unlock("steady_ads"))
	ok("and the recoil that the player feels goes by it", RunSkills.modifier("recoil_mult") < 0.9)


func _check_new_start() -> void:
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	pack.add("medkit", 60)
	var stacks: int = pack.used()
	pack.add("barricade", 200)
	ok("the pack is filled beyond sixteen", pack.used() > 16 and stacks > 0, pack.used())
	p.logistics._changed()
	var full: int = pack.used()
	var life: Node3D = p.get_node(^"Wildlife")
	life.raw_meat = 4
	life.save()
	p.get_node(^"BlackMarket")._mods().grant_built("m4", "holo")
	var cash: int = p.trading.cash
	var scrap: int = p.trading.scrap
	var xp: int = p.run_skills.xp
	var core: Vector3 = p.player_bases.core_at()
	p.queue_free()
	await ticks(5)
	await _start()
	p.run_skills.tick_world()
	await ticks(90)
	ok("the base stands where it stood", p.player_bases.planted() and p.player_bases.core_at().distance_to(core) < 0.1 and p.player_bases.tier_of("vault") == 1, p.player_bases.core_at())
	ok("the perks are still known", p.run_skills.has_perk("trail_pack") and p.run_skills.has_perk("steady_ads"), p.run_skills.unlocked)
	ok("nothing fell out of the pack", p.logistics.pack.used() == full, [full, p.logistics.pack.used()])
	ok("the meat is what was saved, and is no new hunt", p.get_node(^"Wildlife").raw_meat == 4 and p.run_skills.xp == xp, [p.get_node(^"Wildlife").raw_meat, xp, p.run_skills.xp])
	ok("the money is all there", p.trading.cash == cash and p.trading.scrap == scrap, [cash, p.trading.cash, scrap, p.trading.scrap])


## How long a frame takes with nothing drawn, at each system's own place. Only worth comparing with
## another run on the same quiet computer.
func _check_cost() -> void:
	OS.low_processor_usage_mode_sleep_usec = 1  # Without a window the engine sleeps between frames.
	var stall: Node3D = p.get_node(^"BlackMarket").stalls[-1]
	var spots := {"vault hub": Transit.terminal_of(0), "town pod": Transit.terminal_of(1), "own base": _surface() + Vector3(0, 0, 3), "holdout": Holdouts.stand_of(2) + Vector3(2, 0, 0), "stall": p.zone.to_local(stall.front())}
	for named: String in spots:
		put(spots[named] + Vector3.UP * 0.1)
		await ticks(120)
		var spent: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in 400:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			spent.append((now - last) / 1000.0)
			last = now
		spent.sort()
		print("COST  %s  median %.2f ms, 95%% %.2f ms" % [named, spent[200], spent[380]])
