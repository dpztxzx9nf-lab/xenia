extends Node
## Walks through the motion gym with the real keys: its room, sliders, slow motion, replay and
## infected, and that the real game's numbers are back once it is left.
##   HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path godot res://tools/qa_motion_gym.tscn -- --no-signin
## Add --shots=DIR (with a display) for pictures, and --part=watching for only that part.

const Feel := preload("res://scripts/gym/feel_values.gd")
const Legacy := preload("res://scripts/gym/legacy_feel.gd")
const Presets := preload("res://scripts/gym/gym_presets.gd")
const Course := preload("res://scripts/gym/gym_course.gd")

var gym: Node3D
var player: CharacterBody3D
var shots := ""
var part := ""
var failed := 0


func ok(what: String, passed: bool, got: Variant = "") -> void:
	if not passed:
		failed += 1
	print("ok    " if passed else "FAIL  ", what, "" if passed else "  got %s" % [got])


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var before := _all_real()
	var kills: int = Career.zombie_kills
	await _open()
	if part in ["", "numbers"]:
		await _numbers(before)
	if part in ["", "moving"]:
		await _moving()
	if part in ["", "infected"]:
		await _infected()
	if part in ["", "watching"]:
		await _watching()
	if part in ["", "everywhere"]:
		await _everywhere()
	if part in ["", "locks"]:
		await _locks()
	if part in ["", "driving"]:
		await _driving()
	ok("nothing counts for the career", Career.zombie_kills == kills, Career.zombie_kills)
	# Leave with something tuned, in slow motion.
	Feel.tune("player.gd WALK_SPEED", 5.0)
	gym.set_pace(0.25)
	await _close()
	ok("the real game is back to its own numbers", _all_real() == before)
	ok("and to its own pace", Engine.time_scale == 1.0 and not Career.practice)
	await _open()
	ok("the gym remembers what was tuned", is_equal_approx(player.WALK_SPEED, 5.0), player.WALK_SPEED)
	Feel.reset_all()
	await _close()
	ok("and forgets it after a reset", _all_real() == before)
	print("QA motion gym: ", "%d FAILED" % failed if failed else "PASS")
	get_tree().quit(mini(failed, 1))


func _locks() -> void:
	gym.go_to(Course.STATIONS.find_custom(func(row: Array) -> bool: return row[0] == "Locks"))
	await _wait(0.5)
	var work: Node3D = gym.locks.locks
	ok("a lock on the board is offered", "Pick the Lock" in gym.locks.prompt.offered(), gym.locks.prompt.offered())
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "interact"
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(5)
	await _frames(42)
	ok("a tap of the key goes at it", work.picking())
	if shots != "" and work.picking():
		await _shot("locks")
	if work.picking():
		work.lock.angle = work.lock.spots[0]
		var box: Node3D = work._box
		Input.action_press("attack")
		await _frames(54)
		Input.action_release("attack")
		if work.picking():
			work.lock.angle = work.lock.spots[-1]
			Input.action_press("attack")
			await _frames(54)
			Input.action_release("attack")
		ok("it opens", not work.picking() and not box.locked())
		await _frames(140)
		ok("and shuts again", box.locked())


func _frames(many: int) -> void:
	for i in many:
		await get_tree().physics_frame


func _open() -> void:
	gym = load("res://scenes/motion_gym.tscn").instantiate()
	gym.process_mode = Node.PROCESS_MODE_PAUSABLE  # As under the root of the game.
	add_child(gym)
	player = gym.player
	await _wait(0.6)


func _close() -> void:
	gym.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _all_real() -> Dictionary:
	var found := {}
	for group: String in Feel.GROUPS:
		for row: Array in Feel.GROUPS[group]:
			found[Feel.id_of(row)] = Feel.read(Feel.id_of(row))
	for row: Array in Feel.ALL_GUNS:
		found[Feel.id_of(row)] = Feel.read(Feel.id_of(row))
	for kind in Weapons.ORDER:
		for row: Array in Feel.gun_rows(kind):
			found[row[1]] = Feel.read(row[1])
	return found


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
	await get_tree().process_frame


func _driving() -> void:
	gym.go_to(gym.CAR_TRACK)
	await _wait(0.6)
	var track: Node3D = gym.course.track
	var car: Node3D = track.cars[0]
	ok("the road is a loop", track.line[0].distance_to(track.line[-1]) < 4.0 and track.off_line(Vector2(140, -300)) < 0.1, track.line.size())
	ok("the cars wait beside it", car.global_position.distance_to(player.global_position) < 9.0 and track.cars.all(func(each: Node3D) -> bool: return each.paved), car.global_position)
	ok("one can be driven", car.enter_seat(player, 0) and track.car_of(player) == car)
	car.engine = car.Engine_.ON
	await _wait(0.6)
	track.line_up(0, car)
	gym.set_panel(true)
	ok("the sheet opens on the cars", gym.panel._tab == "Cars", gym.panel._tab)
	await _shot("cars_sheet")
	Feel.set_mood("Loose")
	ok("a start to tune from moves the sliders", Feel.count() > 3 and Feel.changed("vehicle_physics.gd REAR_GRIP"))
	Feel.set_mood("Balanced")
	ok("and back", Feel.count() == 0, Feel.count())
	for sky: String in ["Rain", "Snow", "Dry"]:
		track.set_weather(sky)
		await _wait(0.2)
		var felt: float = car.body._grip[0] / float(car.profile["grip"]["asphalt"])
		ok("the ground can be %s" % sky.to_lower(), felt == 1.0 if sky == "Dry" else felt < 0.9, [car.body.surface, felt])
		await _shot("ground_%s" % sky.to_lower())
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok("the shoulder buttons go through the tabs", gym.panel._tab == "Gun", gym.panel._tab)
	gym.set_panel(false)
	car.autopilot = [1.0, 0.0, 0.0, false]
	await _wait(3.0)
	ok("it drives on tyres that slip by themselves", car.speed > 15.0 and not car.body.two_wheeled, car.speed)
	await _shot("driving")
	Feel.tune("vehicle_physics.gd STEER_BITE", 1.05)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _wait(0.1)
	ok("one button puts the real game's car under the driver", Feel.comparing and car.speed > 15.0)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _wait(0.1)
	ok("and the tuned one again", not Feel.comparing and Feel.count() == 1)
	Feel.reset_all()
	car.autopilot = [0.9, 0.0, 1.0, true]
	await _wait(0.5)
	car.autopilot = [0.7, 0.0, 0.0, false]
	await _wait(0.4)
	ok("the handbrake starts a slide", car.drifting(), [car.slip, car.drift_amount()])
	await _shot("sliding")
	if shots != "":
		car.view.toggle_view()
		track.line_up(1, car)
		car.autopilot = [1.0, 0.0, 0.0, false]
		await _wait(2.0)
		car.autopilot = [1.0, 0.0, 1.0, true]
		await _wait(0.6)
		await _shot("sliding_behind")
	car.autopilot = [0.0, 1.0, 0.0, false]
	await _key(KEY_R)
	await _wait(0.2)
	ok("R puts it back on the road", car.global_basis.y.y > 0.99 and car.speed < 2.0, car.speed)
	car.autopilot = []
	gym.go_to(0)
	await _wait(0.3)
	ok("another part of the room lets the driver out", track.car_of(player) == null and player.global_position.length() < 2.0, player.global_position)


func _bone(title: String) -> Vector3:
	var rig: Skeleton3D = player.humanoid._dst
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(title)).origin


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _hold(action: String, seconds: float) -> void:
	Input.action_press(action)
	await _wait(seconds)
	Input.action_release(action)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
	await get_tree().process_frame


func _shot(title: String) -> void:
	if shots == "":
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(title + ".png"))


func _numbers(before: Dictionary) -> void:
	var missing := before.keys().filter(func(id: String) -> bool: return before[id] == INF)
	ok("every slider has a number behind it", missing.is_empty(), missing)
	var outside := []
	for group: String in Feel.GROUPS:
		for row: Array in Feel.GROUPS[group]:
			if before[Feel.id_of(row)] < row[3] or before[Feel.id_of(row)] > row[4]:
				outside.append(row[0])
	ok("and the real one is on it", outside.is_empty(), outside)
	for title: String in ["Room", "Presets", "Moving", "Jumping", "Slides", "Climbing", "Aiming", "Camera", "Body", "Cars", "Gun"]:
		gym.set_panel(true)
		gym.panel.show_tab(title)
		await get_tree().process_frame
		ok("looking at %s changes nothing" % title, _all_real() == before)
		await _shot("panel_%s" % title.to_lower())
	await _legacy(before)
	gym.set_panel(true)
	gym.panel.show_tab("Moving")
	var slider: HSlider = gym.panel._sliders["player.gd WALK_SPEED"][0]
	slider.value = 5.0
	ok("a slider reaches the player", is_equal_approx(player.WALK_SPEED, 5.0), player.WALK_SPEED)
	gym.panel.show_tab("Gun")
	gym.panel._sliders["weapons.gd m4 recoil"][0].value = 0.06
	gym.panel._sliders["weapon_handling.gd m4 RECOIL[1]"][0].value = 0.05
	ok("and the gun", is_equal_approx(Weapons.spec("m4")["recoil"], 0.06) and is_equal_approx(WeaponHandling.RECOIL["m4"][1], 0.05))
	await _shot("panel_tuned")
	print(Feel.as_text())
	ok("three lines to copy", Feel.as_text().split("\n").size() == 4)
	gym.set_panel(false)
	await _hold("move_forward", 0.8)
	ok("the player walks at that speed", absf(gym.figures.speed - 5.0) < 0.25 or player.net_speed > 4.6, gym.figures.speed)
	await _key(KEY_X)
	ok("X gives the real game's feel", _all_real() == before)
	await _key(KEY_X)
	ok("and back again", is_equal_approx(player.WALK_SPEED, 5.0))
	Feel.reset_all()
	ok("reset puts everything back", _all_real() == before and Feel.count() == 0)
	await _presets(before)


## One preset holds everything that is tuned, and is still there next time.
func _presets(before: Variant) -> void:
	gym.set_panel(true)
	gym.panel.show_tab("Presets")
	gym.panel.keep_preset()
	ok("nothing changed, nothing to save", Presets.all.is_empty())
	Feel.tune("player.gd WALK_SPEED", 5.0)
	Feel.tune("vehicle_physics.gd REAR_GRIP", 0.95)
	Feel.tune("weapons.gd ak recoil", 0.07)
	gym.panel._name.grab_focus()
	gym.panel._name.edit()
	var pace: float = Engine.time_scale
	for letter in "bng [x]":
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.keycode = OS.find_keycode_from_string(letter.to_upper()) if letter.strip_edges() != "" else KEY_SPACE
		event.physical_keycode = event.keycode
		for down: bool in [true, false]:
			event = event.duplicate()
			event.pressed = down
			Input.parse_input_event(event)
			await get_tree().process_frame
	ok("the keys write the name and do nothing else", gym.panel._name.text == "bng [x]" and not gym.replay.open and Engine.time_scale == pace and not Feel.comparing, gym.panel._name.text)
	gym.panel.keep_preset()
	await _wait(0.1)
	ok("one is saved", Presets.all.keys() == ["bng [x]"] and Presets.is_on("bng [x]"), Presets.all)
	Feel.tune("player.gd WALK_SPEED", 5.4)
	gym.panel.show_tab("Presets")
	gym.panel._name.text = "Heavy"
	gym.panel.keep_preset()
	await _wait(0.1)
	await _shot("panel_two_presets")
	Feel.tune("player.gd WALK_SPEED", 5.8)
	gym.panel.load_preset("bng [x]")
	await _wait(0.1)
	ok("loading puts all of it back", is_equal_approx(player.WALK_SPEED, 5.0) and is_equal_approx(load("res://scripts/vehicles/vehicle_physics.gd").REAR_GRIP, 0.95) and is_equal_approx(Weapons.spec("ak")["recoil"], 0.07))
	ok("and what was not saved is not lost", is_equal_approx(Presets.all[Presets.LEFT_OVER]["player.gd WALK_SPEED"], 5.8), Presets.all)
	gym.panel.load_preset("Heavy")
	await _wait(0.1)
	ok("the other one too", is_equal_approx(player.WALK_SPEED, 5.4) and Presets.active == "Heavy")
	gym.panel.clear_preset()
	await _wait(0.1)
	ok("the real game is one of them", _all_real() == before)
	await _close()
	await _open()
	ok("they are there next time", Presets.all.size() == 3 and is_equal_approx(Presets.all["Heavy"]["player.gd WALK_SPEED"], 5.4), Presets.all)
	gym.set_panel(true)
	gym.panel.load_preset("Heavy")
	await _wait(0.1)
	ok("and load", is_equal_approx(player.WALK_SPEED, 5.4))
	await _compare(before)
	for name: String in Presets.all.keys():
		Presets.drop(name)
	Feel.reset_all()
	gym.set_panel(false)
	ok("and can be deleted", Presets.all.is_empty() and _all_real() == before)


## What was live before is a preset too, and older presets still feel as they did.
func _legacy(before: Variant) -> void:
	var last: Dictionary = Legacy.ALL.back()
	ok("the last live feel is a preset", Presets.all.has(last["name"]) and Presets.all.size() == Legacy.ALL.size(), Presets.all.keys())
	Presets.load_up(last["name"])
	var now := Feel.everything()
	ok("nothing with a slider is left out", Feel.ALL_GUNS.all(func(row: Array) -> bool: return last["feel"].has(Feel.id_of(row))))
	ok("and it is all there", now.keys().all(func(id: String) -> bool: return is_equal_approx(Feel.read(id), last["feel"].get(id, now[id]))))
	gym.set_panel(true)
	gym.panel.show_tab("Presets")
	await _wait(0.1)
	await _shot("panel_legacy")
	gym.set_panel(false)
	Presets.clear()
	Presets.drop(last["name"])
	await _close()
	await _open()
	ok("deleted is deleted", not Presets.all.has(last["name"]))
	var file := FileAccess.open(Presets.SAVED, FileAccess.WRITE)
	file.store_string(JSON.stringify({"active": "Old", "presets": [{"name": "Old", "tuned": {"player.gd WALK_SPEED": 5.0}}, {"name": last["name"], "tuned": {"player.gd WALK_SPEED": 5.1}}]}))
	file.close()
	Presets.fetch()
	ok("a preset that has the legacy name already is kept", Presets.all.size() == 2 + Legacy.ALL.size() and is_equal_approx(Presets.all[last["name"]]["player.gd WALK_SPEED"], 5.1), Presets.all.keys())
	Presets.load_up("Old")
	ok("one from before keeps the rest of the old feel", is_equal_approx(player.WALK_SPEED, 5.0) and is_equal_approx(player.JUMP_VELOCITY, Legacy.ALL[0]["feel"]["player.gd JUMP_VELOCITY"]), player.JUMP_VELOCITY)
	Presets.clear()
	for name: String in Presets.all.keys():
		Presets.drop(name)
	ok("and the real game is untouched", _all_real() == before and Feel.count() == 0)


## One key after another goes through the real game and all presets, or only the ticked ones.
func _compare(before: Variant) -> void:
	for name: String in Presets.all.keys():
		Presets.drop(name)
	Feel.reset_all()
	for row: Array in [["*", 4.6], ["B", 5.0], ["C", 5.6]]:
		Feel.tune("player.gd WALK_SPEED", row[1])
		Presets.keep(row[0])
	gym.set_panel(false)
	var seen: Array = []
	for i in 5:
		await _key(KEY_X)
		seen.append("%s %.1f" % [Presets.current(), player.WALK_SPEED])
	var real := " %.1f" % Feel.real("player.gd WALK_SPEED")
	ok("X goes through the real game and all of them", seen == [real, "* 4.6", "B 5.0", "C 5.6", real], seen)
	ok("the real game is all real on the way", _all_real() == before)
	await _shot("compare_real")
	Presets.tick("B", false)
	Presets.set_only_ticked(true)
	seen.clear()
	for i in 4:
		await _key(KEY_X)
		seen.append(Presets.current())
	ok("only the ticked ones", seen == ["*", "C", "", "*"], seen)
	Presets.tick("", false)
	seen.clear()
	for i in 3:
		await _key(KEY_X)
		seen.append(Presets.current())
	ok("without the real game as well", seen == ["C", "*", "C"], seen)
	await _close()
	await _open()
	ok("the ticks are there next time", Presets.only_ticked and not Presets.is_ticked("B") and not Presets.is_ticked("") and Presets.is_ticked("*"))
	gym.set_panel(true)
	gym.panel.show_tab("Presets")
	await _wait(0.1)
	await _shot("panel_compare")
	await _key(KEY_X)
	ok("it works with the panel open too", Presets.current() == "*" and gym.panel._sliders.is_empty(), Presets.current())
	gym.panel.show_tab("Moving")
	await _key(KEY_X)
	ok("and the sliders follow", is_equal_approx(gym.panel._sliders["player.gd WALK_SPEED"][0].value, 5.6), gym.panel._sliders["player.gd WALK_SPEED"][0].value)
	gym.panel._sliders["player.gd WALK_SPEED"][0].value = 6.2
	ok("a change is one more to compare", Presets.current() == Presets.UNSAVED and Presets.stops().size() == 3, Presets.stops())
	gym.set_panel(false)
	await _key(KEY_X)
	await _key(KEY_X)
	await _key(KEY_X)
	ok("and is not lost on the way round", Presets.current() == "Unsaved 1" and is_equal_approx(player.WALK_SPEED, 6.2), [Presets.current(), player.WALK_SPEED])
	Presets.set_only_ticked(false)
	while not Feel.comparing:
		await _key(KEY_X)
	gym.set_panel(true)
	gym.panel.show_tab("Moving")
	gym.panel._sliders["player.gd WALK_SPEED"][0].value = 4.2
	ok("a slider moved in the real game is felt at once", is_equal_approx(player.WALK_SPEED, 4.2), player.WALK_SPEED)
	gym.set_panel(false)


func _moving() -> void:
	gym.go_to(1)
	await _wait(0.3)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(1.2)
	ok("sprints", gym.figures.state in ["Sprinting", "Tactical sprint"], gym.figures.state)
	await _hold("crouch", 0.08)
	await _wait(1.4)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _wait(0.5)
	ok("a slide is measured", gym.figures.slide.get("far", 0.0) > 1.5, gym.figures.slide)
	ok("and so is a stop", gym.figures.stop_time > 0.02 and gym.figures.stop_time < 1.0, gym.figures.stop_time)
	await _hold("jump", 0.08)
	await _wait(1.2)
	ok("a jump is measured", absf(gym.figures.jump.get("high", 0.0) - player.JUMP_VELOCITY * player.JUMP_VELOCITY / (2.0 * player.GRAVITY)) < 0.2, gym.figures.jump)
	ok("feet are measured", gym.foot_drag >= 0.0 and gym.foot_drag < 0.08, [gym.foot_drag, gym._probe.slides])
	await _shot("lane")
	await _key(KEY_N)
	ok("N slows it down", Engine.time_scale == 0.5)
	gym.set_pace(1.0)


func _infected() -> void:
	gym.go_to(11)
	await _wait(0.5)
	await _shot("range")
	var first: CharacterBody3D = gym.dummies._ones[0]
	var stood := first.global_position
	await _wait(0.6)
	ok("they stand still", first.global_position.distance_to(stood) < 0.05, first.global_position - stood)
	player._hurt_combat_target(first, 9.0, 1)
	ok("one dies", first.dead)
	await _wait(4.2)
	ok("and comes back", gym.dummies._ones[0] != first and not gym.dummies._ones[0].dead)
	var second: CharacterBody3D = gym.dummies._ones[1]
	second.health = 50.0
	second.full_health = 50.0
	var speed := []
	for on_its_own: bool in [true, false]:
		second.led = not on_its_own
		second.replica = not on_its_own
		second.balance.clear()
		second.hit_by = "ak"
		second.hit_from = second.global_position + Vector3(4, 1, 0)
		second.take_hit(1.0, 0)
		speed.append(second.balance.speed.length())
	second.balance.clear()
	ok("a hit pushes it as far as it does in the game", speed[0] > 0.1 and is_equal_approx(speed[0], speed[1]), speed)
	second.hit_by = "mossberg"
	second.hit_from = second.global_position + Vector3(4, 1, 0)
	second.take_hit(4.2, 0)
	await _wait(0.5)
	ok("one goes down alive", second.humanoid.felled and second.humanoid.is_falling() and not second.dead)
	await _wait(4.0)
	ok("and gets up", not second.humanoid.felled and not second.dead and second.humanoid.head_position().y > 1.0)
	gym.set_dummies("Walk")
	await _wait(1.0)
	ok("they walk", gym.dummies._ones[1].global_position.distance_to(gym.dummies.place(1)) > 0.2)
	gym.set_dummies("Attack")
	player.global_position = gym.dummies.place(0) + Vector3(1.6, 0, 0)
	await _wait(4.0)
	ok("they attack, and nobody dies of it", player.health > 0.0 and player.health < player.max_health and not player.dying, player.health)
	for i in 12:
		gym.dummies._strike(player, 12.0)
	ok("not of many hits at once either", player.health > 0.0 and not player.dying, player.health)
	gym.set_dummies("Stand")
	player.take_damage(500.0)
	ok("a rocket of one's own does", player.dying)
	await _wait(0.5)
	ok("and one is up again", player.health > 0.0 and not player.dying and player.is_physics_processing(), player.health)
	var from: Vector3 = player.global_position
	await _hold("move_forward", 0.6)
	ok("and can walk", player.global_position.distance_to(from) > 0.5, player.global_position - from)


func _watching() -> void:
	gym.go_to(1)
	for gun: String in ["m4", "glock"]:
		player.equip_weapon(gun)
		await _hold("move_forward", 1.2)
		await _wait(0.2)
		var there: Transform3D = player.humanoid.global_transform
		await _key(KEY_B)
		ok("B plays back the last seconds (%s)" % gun, gym.replay.open and get_tree().paused)
		gym.replay.playing = false
		gym.replay.seek(gym.replay.frames() / 2)
		var middle: Vector3 = player.humanoid.global_position
		ok("the body goes back to where it was", middle.distance_to(there.origin) > 0.3, middle)
		await _wait(0.1)
		var gun_off: float = player.humanoid.get("_rifle").global_position.distance_to(_bone("hand_r"))
		ok("the gun is in the hand", gun_off < 0.3, gun_off)
		await _shot("replay_%s" % gun)
		var was: int = gym.replay.shown
		await _key(KEY_RIGHT)
		ok("one frame on", gym.replay.shown == was + 1)
		await _key(KEY_B)
		await _wait(0.1)
		ok("and the game goes on from where it stopped", not get_tree().paused and player.humanoid.global_position.distance_to(there.origin) < 0.4)
	# The model of a gun put away is gone, so what was kept of it must be too.
	player.equip_weapon("m4")
	await _wait(1.2)
	await _key(KEY_B)
	gym.replay.playing = false
	gym.replay.seek(0)
	var whole: bool = gym.replay._frames[0]["parts"].all(func(row: Array) -> bool: return is_instance_valid(row[0]))
	ok("the replay starts with the gun in hand after a swap", gym.replay.open and whole)
	await _key(KEY_B)
	for side: String in ["Side", "Front", "Feet"]:
		gym.panel.set_side(side)
		await _hold("move_forward", 0.4)
		await _shot("second_%s" % side.to_lower())
	player.camera_rig.set_first_person(true)
	gym.panel.set_side("Side")
	await _hold("move_forward", 0.4)
	ok("the body is drawn for the second camera in first person", player.humanoid.visible)
	await _shot("second_first_person")
	gym.panel.set_side("Off")
	await _wait(0.2)
	ok("and not without it", not player.humanoid.visible)
	var arms: Node3D = player.camera_rig._view_preview
	await _key(KEY_B)
	ok("the replay shows the body without the first person arms", player.humanoid.visible and not arms.visible)
	await _shot("replay_first_person")
	await _key(KEY_B)
	ok("and gives them back", arms.visible and not player.humanoid.visible)
	player.camera_rig.set_first_person(false)
	await _wait(0.1)
	ok("the body is back in third person", player.humanoid.visible)
	# Aiming in third person looks down the sights and comes back, with the second camera watching.
	gym.go_to(0)
	await _wait(0.6)
	for gun: String in ["m4", "glock"]:
		player.equip_weapon(gun)
		await _wait(1.2)
		for held: float in [1.2, 0.15, 0.5]:
			gym.panel.set_side("Side")
			await _hold("weapon_aim", held)
			await _wait(1.0)
			ok("the body is there after aiming for %.2f s (%s)" % [held, gun], _seen(), _layers())
		Input.action_press("weapon_aim")
		await _wait(1.0)
		gym.panel.set_side("Off")
		await _wait(0.2)
		Input.action_release("weapon_aim")
		await _wait(1.0)
		ok("and when the second camera goes off meanwhile (%s)" % gun, _seen(), _layers())
	gym.panel.set_side("Side")
	Input.action_press("weapon_aim")
	await _wait(1.0)
	player.equip_weapon("m4")
	await _wait(0.5)
	Input.action_release("weapon_aim")
	await _wait(1.2)
	ok("and when the gun changes meanwhile", _seen(), _layers())
	for times in 2:
		player.camera_rig.set_first_person(true)
		await _wait(0.4)
		player.camera_rig.set_first_person(false)
		await _wait(1.0)
		ok("the body is there again after first person with the second camera on", _seen(), _layers())
	await _shot("after_aiming")
	# No place the sliders can put the camera leaves the body out.
	Settings._current["aim_down_sights"] = false
	for group: String in ["Camera", "Aiming"]:
		for row: Array in Feel.GROUPS[group]:
			if row[2] in ["DISTANCE", "SHOULDER", "AIM_DISTANCE", "AIM_SHOULDER"]:
				Feel.tune(Feel.id_of(row), row[3])
	for aiming: bool in [false, true]:
		if aiming:
			Input.action_press("weapon_aim")
		for look: float in [-1.2, -0.035, 1.0]:
			player.camera_rig.pitch = look
			await _wait(0.6)
			ok("the closest camera still shows the body%s, looking %.1f" % [", aiming" if aiming else "", look], _seen(), _layers())
	Input.action_release("weapon_aim")
	Settings._current["aim_down_sights"] = true
	Feel.reset_all()
	gym.panel.set_side("Off")


## Whether the game's own camera draws the body and the gun.
func _seen() -> bool:
	var mask: int = player.camera_rig.camera.cull_mask
	return player.humanoid.visible and player.humanoid.find_children("*", "GeometryInstance3D", true, false).all(func(each: GeometryInstance3D) -> bool: return each.layers & mask != 0)


func _layers() -> Dictionary:
	var kinds := {}
	for each: GeometryInstance3D in player.humanoid.find_children("*", "GeometryInstance3D", true, false):
		kinds[each.layers] = int(kinds.get(each.layers, 0)) + 1
	return kinds


func _everywhere() -> void:
	for i in Course.STATIONS.size():
		gym.go_to(i)
		await _wait(0.5)
		var place: Vector3 = Course.STATIONS[i][1]
		ok("stands at %s" % Course.STATIONS[i][0], player.is_on_floor() and player.global_position.distance_to(place) < 0.3, player.global_position)
		await _shot("at_%02d" % i)
	# Up the ramps and the stairs, over a wall, up the ladder and down the cable.
	for i in Course.RAMPS.size() - 1:
		ok("walks up the %d° ramp" % Course.RAMPS[i], await _walk_up(Vector3(20.0 + i * 4.0, 0.05, -4.5), 0.0, Course.RAMP_RISE), player.global_position)
	for i in Course.STEPS.size():
		ok("walks up the %d cm steps" % roundi(Course.STEPS[i] * 100.0), await _walk_up(Vector3(8.5 + i * 3.5, 0.05, -4.5), 0.0, 2.4), player.global_position)
	Input.action_press("sprint")
	await _walk_up(Vector3(6, 0.05, 5), 180.0, INF, 1.7)
	Input.action_release("sprint")
	ok("vaults the 0.9 m wall", player.global_position.z > 10.6, player.global_position)
	ok("climbs the ladder", await _walk_up(Vector3(30, 0.05, 26), 0.0, Course.DROPS[-1]), player.global_position)
	player.global_position = gym.course.zipline.global_position + gym.course.zipline.start_spot()
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	Input.parse_input_event(event)
	await _wait(0.3)
	ok("E takes the cable", player.traversal == gym.course.zipline)
	await _wait(5.0)
	ok("and it ends on the floor", player.traversal == null and player.global_position.y < 0.6, player.global_position)


## Forward until the feet are this high, or for so long at the most.
func _walk_up(at: Vector3, yaw: float, high: float, most := 8.0) -> bool:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.yaw = deg_to_rad(yaw)
	player.look_yaw = player.camera_rig.yaw
	await _wait(0.2)
	Input.action_press("move_forward")
	while most > 0.0 and player.global_position.y < high - 0.05:
		await _wait(0.1)
		most -= 0.1
	await _wait(0.5)
	Input.action_release("move_forward")
	await _wait(0.3)
	return player.global_position.y > high - 0.1 and player.is_on_floor()
