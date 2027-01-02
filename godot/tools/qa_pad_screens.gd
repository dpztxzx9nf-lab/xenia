extends "res://tools/qa_core_loop.gd"
## Every screen of the open world with nothing but a controller: something is marked when it opens, the
## D-pad gets to everything that can be pressed, and B shuts it without doing anything else.
## godot --headless --path godot res://tools/qa_pad_screens.tscn -- --no-signin
##
## With --only=trade,garage it is those screens and no others.
## Everything it saves goes into files of its own, which it removes again.

const SIDES: Array[Side] = [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	RenderingServer.render_loop_enabled = _word("--shots=") == ""
	await _start()
	await pad(JOY_BUTTON_DPAD_DOWN)
	ok("the controller is the one in hand", Controller.in_hand())
	await _check_all()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_pad_screens  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		event.pressure = float(down)
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
	await get_tree().process_frame


func _check_all() -> void:
	var bases: Node3D = p.player_bases
	put(_surface())
	await ticks(10)
	ok("a base stands", bases.plant_core(_surface()), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	p.trading.add_scrap(9000, "", true)
	p.trading.add_hardware(20000, "", true)
	for kind: String in ["generator", "garage", "vault", "gunsmith", "home"]:
		if not bases.place_or_upgrade(kind, bases.snap_bay_for(kind)):
			print("     no ", kind, ": ", bases.last_error)
	await ticks(20)
	clear_all()
	await _walk("backpack", null, func() -> void: await key(KEY_TAB), func() -> bool: return "backpack" in open_now())
	await _walk("skills", p.skill_panel, func() -> void: p.skill_panel.toggle(), func() -> bool: return p.skill_panel.ui_open())
	await _walk("base builder", bases.builder, func() -> void: bases.builder.show_builder(bases), func() -> bool: return bases.builder.ui_open())
	# Something on the player that goes into each, or there is nothing to press.
	for food: String in bases.larder_ui.Food.FOOD:
		p.survival.satchel.add(food, 1)
	for which: String in ["pantry", "fridge"]:
		await _walk(which, bases.larder_ui, func() -> void: bases.larder_ui.open(bases, which), func() -> bool: return bases.larder_ui.is_open())
	var truck: Node3D = p.buggies["town_hub"]
	truck.global_position = p.zone.to_global(bases._garage_pad()) + Vector3.UP * 0.5
	truck.settle()
	await ticks(60)
	put(p.zone.to_local(truck.global_position + truck.global_basis.x * 3.0))
	await ticks(5)
	p.fittings.put_up("heavy_plates")
	await _walk("garage", bases.garage, func() -> void: bases.garage.open(truck), func() -> bool: return bases.garage.is_open())
	# At the base itself, and one in the world is the same screen.
	await _walk("Gunsmith", bases.overlay, func() -> void: bases.overlay.open_for(p.player), func() -> bool: return bases.overlay.is_open())
	await _walk("blueprint mods", bases.mod_bench, func() -> void: bases.mod_bench.open_for(p.player), func() -> bool: return bases.mod_bench.is_open())
	await _walk("trunk", null, func() -> void: p.logistics.open_trunk(truck), func() -> bool: return p.logistics.ui_open())
	await _walk("fish log", p.fishing.log_view, func() -> void: p.fishing.log_view.open(), func() -> bool: return p.fishing.log_view._open)
	await _walk("journal", p.stories.ui, func() -> void: p.stories.ui.open_journal(), func() -> bool: return p.stories.ui.showing != "")
	await _walk("pause menu", p.hud.pause, func() -> void: p.hud.pause.open(), func() -> bool: return p.hud.pause.is_open)
	var board: Node3D = p.bounties.boards[0]
	p.player.global_position = board.front()
	await ticks(20)
	clear_all()
	p.player.global_position = board.front()
	await _walk("bounty board", p.bounties.ui, func() -> void: p.bounties.open_at(board), func() -> bool: return p.bounties.ui._open)
	var market: Node = p.get_node(^"BlackMarket")
	put(p.zone.to_local(market.stalls[0].global_position) + Vector3(0, 0.2, 1.6))
	await ticks(20)
	await _walk("trade", market.ui, func() -> void: market.open_at(market.stalls[0]), func() -> bool: return market.ui_open())


func _walk(what: String, screen: Node, opens: Callable, is_up: Callable) -> void:
	if _word("--only=") != "" and what not in _word("--only=").split(","):
		return
	await pad(JOY_BUTTON_DPAD_DOWN)
	await opens.call()
	await ticks(12)
	if not is_up.call():
		ok("%s opens" % what, false)
		return
	await _shoot(what)
	var first := get_viewport().gui_get_focus_owner()
	if what == "backpack":
		first = null  # It marks its own slots, which are no buttons.
	elif first == null:
		await pad(JOY_BUTTON_DPAD_DOWN)
		first = get_viewport().gui_get_focus_owner()
		print("     %s marks nothing until the D-pad is used" % what)
	ok("%s: something is marked" % what, first != null or what == "backpack")
	if first:
		var top: Node = screen if screen else _layer_of(first)
		var seen: Array[Control] = [first]
		var i := 0
		while i < seen.size():
			for side in SIDES:
				var next := seen[i].find_valid_focus_neighbor(side)
				if next and next not in seen:
					seen.append(next)
			i += 1
		var lost: Array[String] = []
		var all := 0
		for button: Node in top.find_children("*", "BaseButton", true, false):
			var one := button as BaseButton
			if one.is_visible_in_tree() and not one.disabled and one.get_global_rect().has_area():
				all += 1
				if one not in seen:
					lost.append("%s '%s'" % [one.get_path().get_name(one.get_path().get_name_count() - 1), one.get("text")])
		ok("%s: the D-pad gets to all %d buttons" % [what, all], lost.is_empty(), lost)
		var out := seen.filter(func(one: Control) -> bool: return not top.is_ancestor_of(one))
		ok("%s: and nowhere else" % what, out.is_empty(), out.map(func(one: Control) -> String: return str(one.get_path())))
	# D-pad up is the use button as well, and the others call up things of their own.
	var before: Array = _behind()
	for way: JoyButton in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]:
		await pad(way)
		await ticks(3)
		if not is_up.call():
			break
	ok("%s: the D-pad does not shut it" % what, is_up.call())
	var after: Array = _behind()
	ok("%s: nor reach the game behind it" % what, before == after, [before, after])
	var low: bool = p.player.net_crouching
	await pad(JOY_BUTTON_B)
	await ticks(6)
	ok("%s: B shuts it" % what, not is_up.call())
	ok("%s: and does nothing else" % what, p.player.net_crouching == low and not p.player.overlay_locked and not p.hud.pause.is_open, [p.player.net_crouching, p.player.overlay_locked])
	if is_up.call():
		await key(KEY_ESCAPE)
		await ticks(5)
	if p.hud.pause.is_open:
		p.hud.pause.resume()
	await ticks(5)


## A picture of each, with --shots=<folder>, a window and --fixed-fps 60. Nothing else is drawn
## meanwhile, which takes most of the time without a graphics card.
func _shoot(what: String) -> void:
	var to := _word("--shots=")
	if to == "":
		return
	await ticks(20)
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [to, what.replace(" ", "-")])
	RenderingServer.render_loop_enabled = false


func _word(named: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(named):
			return word.trim_prefix(named)
	return ""


## What the D-pad does in the game: the light, the wheel, what is thrown, and decoys.
func _behind() -> Array:
	return [p.player.get_node(^"TacticalFlashlight").on, p.hud.wheel.visible, p.throwables.selected, p.throwables.counts.values(), p.stealth.decoys.thrown.size(), p.hud.pause.is_open]


func _layer_of(one: Node) -> Node:
	while one and not one is CanvasLayer:
		one = one.get_parent()
	return one
