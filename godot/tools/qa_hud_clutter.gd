extends "res://tools/qa_core_loop.gd"
## What the open world's HUD keeps to itself until it matters, and what it must not lose sight of.
## godot --headless --path godot res://tools/qa_hud_clutter.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const GearPills := preload("res://scripts/hud/gear_pills.gd")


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
	await _check_quiet()
	await _check_pills()
	await _check_messages()
	await _check_kit()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_hud_clutter  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _pills() -> Array:
	return get_tree().get_nodes_in_group(GearPills.GROUP).filter(func(pill: Control) -> bool: return pill.is_visible_in_tree())


func _check_quiet() -> void:
	var weekly: Control = p.hud._weekly
	ok("this week's card is up at first", weekly.is_visible_in_tree())
	p.hud._weekly_left = 0.05
	await ticks(20)
	ok("and then makes room", not weekly.visible)
	put(_surface())
	await ticks(30)
	var decoys: Label = p.stealth.decoys.hud_label()
	ok("the decoys are not counted all the time", not decoys.visible, decoys.text)
	p.stealth.decoys.give("rock")
	await ticks(4)
	ok("but they are when one is found", decoys.visible and "ROCK" in decoys.text, decoys.text)
	ok("no plate for the player's own health", not p.squad_hud.visible)
	ok("alone nothing says so", p._net_label.text == "", p._net_label.text)


func _check_pills() -> void:
	for pill: Control in get_tree().get_nodes_in_group(GearPills.GROUP):
		pill.set_meta(GearPills.UNTIL, 0)
	await ticks(4)
	ok("gear that hangs ready says nothing", _pills().is_empty(), _pills())
	_light().on = true
	await ticks(4)
	ok("the light's plate is up when it is switched", _pills().size() == 1, _pills())
	p.player.grapple.wait = 2.0
	await ticks(4)
	var up := _pills()
	ok("two plates stand one over the other", up.size() == 2 and absf(up[0].position.y - up[1].position.y) >= GearPills.STEP and up[0].position.x == up[1].position.x, up.map(func(pill: Control) -> Vector2: return pill.position))
	_light().on = false
	for pill: Control in up:
		pill.set_meta(GearPills.UNTIL, 0)
	await ticks(2)
	_light()._pill.set_meta(GearPills.UNTIL, 0)
	await ticks(4)
	ok("the one that is left moves down", _pills().size() == 1 and _pills()[0].position.y == GearPills.LOWEST, _pills().map(func(pill: Control) -> Vector2: return pill.position))
	p.player.grapple.wait = 0.0
	await ticks(4)
	ok("and goes when the winch is wound", _pills().is_empty(), _pills())


func _news() -> Array:
	TopBanners.settle()
	return TopBanners.shown().filter(func(row: Array) -> bool: return row[0] >= TopBanners.Row.RUN).map(func(row: Array) -> int: return row[0])


func _check_messages() -> void:
	p._run_view.announce("FIRST", "", Color.WHITE)
	await get_tree().create_timer(0.3).timeout
	ok("a message is shown", _news() == [TopBanners.Row.RUN], _news())
	p.extract_beacons.hud.announce("SECOND", "")
	await get_tree().create_timer(0.4).timeout
	ok("a later one takes its place", _news() == [TopBanners.Row.EXTRACT_NEWS], _news())
	p._run_view.announce("THIRD", "", Color.WHITE)
	await get_tree().create_timer(0.3).timeout
	ok("and a new one from the first takes it back", _news() == [TopBanners.Row.RUN], _news())
	await get_tree().create_timer(6.0).timeout
	ok("in the end none is left", _news().is_empty(), _news())
	put(Vaults.HUB + Vector3.UP * 0.2)
	await ticks(20)
	ok("no supply run line or marker down in the hub", p.vaults.inside() and not p._run_view._panel.visible and not p._run_view._goal.visible)


func _check_kit() -> void:
	var kits: Node = p.dropped_kits
	var at := _surface()
	put(at)
	p.player.equip_weapon("m4")
	await get_tree().create_timer(0.5).timeout
	ok("no marker without a dropped kit", not kits.marked())
	p.player.take_damage(9999.0)
	await ticks(4)
	ok("down, it says so", p.player.dying and p._died_label.visible)
	p._on_dedicated_event({"op": "supply", "health": 100.0, "tick": p._last_tick + 1})
	ok("supplies from the server do not heal the dead", p.player.health <= 0.0, p.player.health)
	p._bleed_left = 0.01
	await ticks(20)
	ok("up again, the words are gone", not p.player.dying and p.player.health > 0.0 and not p._died_label.visible, [p.player.health, p._died_label.text])
	ok("the kit lies where the player fell", not kits.active_own().is_empty())
	put(at + Vector3(60.0, 0.2, 0.0))
	await get_tree().create_timer(0.5).timeout
	ok("its marker is up", kits.marked() and "YOUR KIT" in kits._mark._label.text, kits._mark._label.text)
	kits._notice_left = 0.01
	await get_tree().create_timer(0.5).timeout
	ok("and stays after the notice", kits.marked() and not kits._notice.visible)
	await key(KEY_M)
	await ticks(6)
	var globe: Control = p._full_map._globe
	ok("both big maps have it", globe._kits.size() == 1 and p._full_map._world.kit_rows()[0]["name"] == "YOUR KIT" and "min left" in p._full_map._world.kit_rows()[0]["note"], p._full_map._world.kit_rows())
	ok("the marker is not drawn over the map", not kits.marked())
	await key(KEY_M)
	put(at + Vector3(0.5, 0.2, 0.0))
	await ticks(20)
	ok("beside the pack the marker is out of the way", not kits.marked() and "Recover" in kits.offered(), kits.offered())
	await key(KEY_E)
	await get_tree().create_timer(0.5).timeout
	put(at + Vector3(30.0, 0.2, 0.0))
	await get_tree().create_timer(0.4).timeout
	ok("picked up, it is gone", not kits.marked() and kits.active_own().is_empty() and "m4" in p.player.owned_weapons)


func _light() -> Node:
	return p.find_child("TacticalFlashlight", true, false)
