extends "res://tools/qa_core_loop.gd"
## What a new player is told, that it ends, that nobody else gets it, and that the Skins menu fits.
## godot --headless --path godot res://tools/qa_first_minutes.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Steps := preload("res://scripts/hud/first_steps.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	await _check_skins()
	await _check_steps()
	await _check_known()
	_clean_up()
	print("%s  qa_first_minutes  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _check_skins() -> void:
	var lobby: Node = load("res://scenes/lobby.tscn").instantiate()
	add_child(lobby)
	await ticks(5)
	lobby._open_customize()
	for room: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1024, 768), Vector2i(2560, 1080)]:
		get_window().size = room
		await ticks(4)
		var view: Rect2 = lobby._root.get_viewport_rect()
		var box: Rect2 = lobby._customize_box.get_global_rect()
		ok("the Skins menu fits %s" % room, view.grow(-8.0).encloses(box), [box, view])
		ok("and leaves the menu beside it alone", not box.intersects(lobby._nav_stack.get_global_rect()), box)
	lobby.queue_free()
	await ticks(3)


func _look() -> int:
	p.first_steps._look()
	return p.first_steps.step if p.first_steps else Steps.Step.DONE


func _check_steps() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	clear_all()
	p.get_node(^"Wildlife")._loose = false
	var steps: Node = p.first_steps
	ok("a new player gets first steps", steps != null)
	if steps == null:
		return
	ok("the first is a gun", _look() == Steps.Step.GUN and "GUN" in steps._title.text, steps._title.text)
	TopBanners.settle()
	ok("and it is on screen", TopBanners.shown().any(func(row: Array) -> bool: return row[0] == TopBanners.Row.FIRST))
	ok("the supply run waits its turn", p._run_view.hushed)
	put(Places.stand([&"main_street", 0.0, 0.0]) + Vector3.UP * 0.2)
	await ticks(5)
	ok("leaving the vault without a gun keeps that step", _look() == Steps.Step.GUN and "GUN" in steps._title.text, [steps._title.text, here()])
	put(p._arrival())
	await ticks(5)
	p.player.equip_weapon("mpx")
	ok("then a bounty", _look() == Steps.Step.BOUNTY and "BOUNTY" in steps._title.text, [steps._title.text, steps._goal])
	p.bounties.held[0] = false
	var town := Transit.by_id("main_town")
	ok("then the pod to town", _look() == Steps.Step.UP and steps._goal.is_equal_approx(Transit.bay_of(town, true).origin) and "BAY %02d" % (town + 1) in steps._note.text.to_upper(), [steps._goal, steps._note.text])
	put(Transit.bay_of(town, false) * Vector3(0, 0.1, -1.0))
	await ticks(5)
	ok("then the stairs", _look() == Steps.Step.UP and steps._goal.is_equal_approx(Transit.street_of(town)) and "STAIRS" in steps._title.text, [steps._goal, steps._title.text])
	put(Transit.street_of(town))
	await ticks(5)
	ok("then the nearest crate", _look() == Steps.Step.LOOT and steps._goal.distance_to(here()) < 150.0, [steps._goal, here()])
	Career.note_loot("crate")
	ok("then a generator", _look() == Steps.Step.HOLDOUT and steps._goal.distance_to(here()) < 150.0, [steps._goal, here()])
	p.holdouts.crate_open = true
	ok("then a base", _look() == Steps.Step.BASE, steps._title.text)
	ok("which step is kept", Steps._read() == Steps.Step.BASE, Steps._read())
	p.player_bases.start_placing()
	steps._look()
	ok("placing does not finish the steps", p.first_steps != null and steps.step == Steps.Step.BASE, steps.step if p.first_steps else -1)
	p.player_bases.stop_placing()
	await ticks(3)
	ok("and the base line stays after they cancel", p.first_steps != null and _look() == Steps.Step.BASE, steps._title.text if p.first_steps else "")
	ok("a core can be planted", p.player_bases.plant_core(_surface()), p.player_bases.last_error)
	ok("and that is all", _look() == Steps.Step.DONE and p.first_steps == null and not p._run_view.hushed)
	p.queue_free()
	await ticks(3)


func _check_known() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(5)
	ok("they do not come back", p.first_steps == null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Steps.path))
	p.field_hud.found[&"camp"] = true
	ok("nor for somebody from before there were any", Steps.boot(p) == null)
	p.queue_free()
	await ticks(3)


func here() -> Vector3:
	return p.zone.to_local(p.player.global_position)
