extends "res://tools/qa_pad_screens.gd"
## The locks of hideouts, and kicking free of a hold, with nothing but a controller.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_pad_locks.tscn -- --no-signin


func _check_all() -> void:
	var view: CanvasLayer = p.hideouts.panel
	var told := []
	view.tried.connect(func(number: int) -> void: told.append(number))
	view.spelled.connect(func(said: String) -> void: told.append(said))
	view.dialled.connect(func(said: Array) -> void: told.append(said))
	for what: Array in [["padlock", view.show_dial, 10], ["word lock", view.show_word, 26]]:
		var name_of: String = what[0]
		told.clear()
		what[1].call()
		await ticks(10)
		view.wheel = 0
		var wheels: Array[int] = view._wheels()
		wheels.fill(5)
		await _tap(JOY_BUTTON_DPAD_UP)
		ok("%s: D-pad up turns the wheel by one" % name_of, wheels[0] == 6, wheels)
		ok("%s: and does not pull on the lock" % name_of, told.is_empty(), told)
		await _tap(JOY_BUTTON_DPAD_DOWN)
		ok("%s: D-pad down turns it back" % name_of, wheels[0] == 5, wheels)
		await _tap(JOY_BUTTON_DPAD_RIGHT)
		ok("%s: D-pad right goes to the next" % name_of, view.wheel == 1, view.wheel)
		await _stick(0.0, -1.0, 6)
		ok("%s: the stick turns it as well" % name_of, wheels[1] == 6, wheels)
		told.clear()
		await _tap(JOY_BUTTON_A)
		ok("%s: A pulls, once" % name_of, told.size() == 1, told)
		ok("%s: it is still up" % name_of, view.is_open())
		await _tap(JOY_BUTTON_B)
		ok("%s: B puts it away" % name_of, not view.is_open() and not p.player.overlay_locked and not p.player.net_crouching)
		await ticks(10)
	view.show_safe()
	await ticks(10)
	var at: float = view.stand
	told.clear()
	await _stick(1.0, 0.0, 40)
	ok("safe: the stick rolls the dial", absf(view.stand - at) > 1.0, view.stand)
	await _tap(JOY_BUTTON_A)
	ok("safe: A tries the handle", told.size() == 1, told)
	await _tap(JOY_BUTTON_B)
	view.show_ring(Vector2.ZERO)
	await ticks(10)
	var bearing: float = view.bearing
	await _stick(1.0, 0.0, 40)
	ok("ring: the stick turns it", absf(view.bearing - bearing) > 1.0, view.bearing)
	await _tap(JOY_BUTTON_B)
	ok("ring: B puts it away", not view.is_open())
	view.show_note("A note", PackedStringArray(["One line"]))
	await ticks(10)
	await _tap(JOY_BUTTON_A)
	ok("note: A puts it away", not view.is_open() and p.player.is_on_floor())

	await _check_hold()
	await _check_hints()


# What is said names the buttons of a controller, and the skills can be reached without a Share button.
func _check_hints() -> void:
	p.survival.satchel.add("canned_food", 2)
	p.survival.satchel.picked = true
	p.survival.needs.food = 0.0
	p.survival._hint_left = 5.0
	await ticks(30)
	var said: String = p.survival.hint_told()
	ok("food: the hint names the gadget wheel", said.begins_with("[Hold Left]") and not "[F]" in said and not "hold for" in said, [said, p.survival.hint_words()])
	p.hud.pause.open()
	await ticks(6)
	for i in 8:
		if get_viewport().gui_get_focus_owner() == p.hud.pause._skills:
			break
		await _tap(JOY_BUTTON_DPAD_DOWN)
	ok("pause menu: the D-pad gets to the skills", get_viewport().gui_get_focus_owner() == p.hud.pause._skills)
	await _tap(JOY_BUTTON_A)
	await ticks(10)
	ok("A opens them, and the menu is gone", p.skill_panel.open and not p.hud.pause.is_open)
	ok("nothing is picked by that", p.skill_trees.picked.is_empty() if "picked" in p.skill_trees else true)
	await _tap(JOY_BUTTON_B)
	await ticks(10)
	ok("B shuts them", not p.skill_panel.open and not p.player.overlay_locked and not p.hud.pause.is_open)


func _check_hold() -> void:
	var one: Node3D = p.player
	put(_surface())
	clear_all()
	one.equip_weapon("m4")
	await ticks(60)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await ticks(20)
	ok("the left trigger aims", one.is_aiming())
	var side: bool = Boot.camera_left_shoulder
	var kicks: int = one.brawl.kicks
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	ok("aiming, RB does not kick", one.brawl.kicks == kicks, one.brawl.kicks - kicks)
	side = Boot.camera_left_shoulder
	var hands := Node3D.new()
	p.add_child(hands)
	hands.global_position = one.global_position + Vector3(0.6, 0, 0)
	var hold := func() -> void: one.gripped(hands)
	get_tree().physics_frame.connect(hold)
	await ticks(6)
	ok("held, and still aiming", one.is_gripped() and one.is_aiming())
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	await ticks(20)
	ok("held, RB kicks and leaves the shoulder", Boot.camera_left_shoulder == side and one.brawl.kicks == kicks + 1, [one.brawl.kicks - kicks, side, Boot.camera_left_shoulder])
	get_tree().physics_frame.disconnect(hold)
	hands.queue_free()
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)


func _axis(axis: JoyAxis, to: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = to
	Input.parse_input_event(event)
	await ticks(3)


func _tap(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		event.pressure = float(down)
		Input.parse_input_event(event)
		await ticks(4)


func _stick(x: float, y: float, steps: int) -> void:
	for on: bool in [true, false]:
		for axis: Array in [[JOY_AXIS_LEFT_X, x], [JOY_AXIS_LEFT_Y, y]]:
			var event := InputEventJoypadMotion.new()
			event.axis = axis[0]
			event.axis_value = axis[1] if on else 0.0
			Input.parse_input_event(event)
		await ticks(steps if on else 4)
