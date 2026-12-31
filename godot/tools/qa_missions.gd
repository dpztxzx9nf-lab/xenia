extends "res://tools/qa_open_world.gd"
## The missions with a story, in a world of the player's own: the call, every step of Relief Two
## with real keys, what is lost and fetched again, and what is still there after a new start.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_missions.tscn -- --no-signin [--part=1|2]
##
## Everything it saves goes into files of its own, which it removes again.

const Stories := preload("res://scripts/missions/stories.gd")
const Plan := Stories.Plan
const Rules := Stories.Rules
const Lies := preload("res://tools/loot_on_ground.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const PackSave := preload("res://scripts/vehicles/logistics_save.gd")
const FILES: Array[String] = ["user://qa_story.json", "user://qa_story_cash.json", "user://qa_story_pack.json", "user://xenia_career_qa_stories.json"]

var s: Stories


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account("qa_stories")
	Stories.Save.path = FILES[0]
	TradeSave.path = FILES[1]
	PackSave.path = FILES[2]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	s = p.stories
	clear_all()
	p.get_node(^"Wildlife")._loose = false
	_check_plan()
	var part := "all"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
	if part != "2":
		await _check_call()
		await _check_soldier()
		await _check_log()
		await _check_air()
		await _check_fan()
	else:
		_skip_to(3)
	if part != "1":
		await _check_vega()
		await _check_medicine()
		await _check_hospital()
		_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_missions  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path in FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _skip_to(step: int) -> void:
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
		p.first_steps = null
	s.steps[0] = step
	s._changed(0)


func _check_plan() -> void:
	var wrong: Array = []
	for mission in Plan.MISSIONS.size():
		ok("a mission has at most %d steps" % Plan.STEPS, Plan.count_of(mission) <= Plan.STEPS)
		if not Stories.Voice.Lines.CLIPS.has(Plan.MISSIONS[mission]["call"]):
			wrong.append(Plan.MISSIONS[mission]["call"])
		for step in Plan.count_of(mission):
			var leg := Plan.leg_of(mission, step)
			var at := Plan.at_of(leg)
			if not Plan.is_leg(leg) or at == Transform3D.IDENTITY or Plan.Places.field().poi(&"main_street").is_empty():
				wrong.append(leg)
			var row := Plan.step_of(leg)
			if row.has("voice") and not Stories.Voice.Lines.CLIPS.has(row["voice"]):
				wrong.append(row["voice"])
	ok("every step has its place and its voice", wrong.is_empty(), wrong)
	ok("made up numbers mean no step", not Plan.is_leg(-1) and not Plan.is_leg(6) and not Plan.is_leg(999))
	ok("nonsense from another game is left out", Rules.checked([[[0, ["x", 1], 5.0, 1], [77, [], 1, 1], "a"], [[3, [[4, 1], [5]]]], [[2, [1, "b"]], [-1, [2]]]]) == [[[0, [1], 5.0, 1]], [[3, [[4, 1]]]], [[2, [1]]]])


func _check_call() -> void:
	ok("nothing to begin with", s.steps.is_empty())
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
		p.first_steps = null
	await ticks(60)
	ok("not in the first moments", s.steps.is_empty())
	s._quiet = s.CALL_AFTER
	for i in 200:
		await ticks(1)
		if s.is_started(0):
			break
	ok("then the radio calls", s.is_started(0) and s.step_at(0) == 0, s._quiet)
	await ticks(90)
	ok("in a voice, with the words on the screen", s.voice.spoken == ["relief_call"] and s.voice._plate.visible and s.voice._what.text != "", s.voice._what.text)
	var news := Stories.News.rows().filter(func(row: Dictionary) -> bool: return row["id"] == &"story:0")
	ok("and the place is on the map", news.size() == 1 and news[0]["title"] == "Look around Checkpoint 1", news)


## In front of a place, looking at one of the things there, until the key says something.
func stand_at(leg: int, off: Vector3, target := 0) -> String:
	var at := Plan.at_of(leg)
	put(at * off + Vector3.UP * 0.1)
	for i in 240:
		await ticks(1)
		if s.props.has(leg) and p.player.is_on_floor():
			break
	if not s.props.has(leg):
		return "no prop"
	await ticks(12)
	await aim_at(leg, target)
	return s.offered()


func aim_at(leg: int, target := 0) -> void:
	var row: Array = s.props[leg].targets[target]
	turn_to((row[1] as Node3D).global_transform * (row[2] as AABB).get_center())
	await ticks(6)


func press() -> void:
	Input.action_press("interact")
	await ticks(3)
	Input.action_release("interact")
	await ticks(6)


func _check_soldier() -> void:
	var words: String = await stand_at(0, Vector3(1.5, 0, 0.6))
	ok("the soldier can be searched", "Search the soldier" in words, [words, here(), Plan.at_of(0).origin])
	await press()
	ok("his note is read", s.ui.showing == "note" and p.player.overlay_locked, s.ui.showing)
	ok("and the step is done", s.step_at(0) == 1, s.steps)
	s.ui.close()
	await ticks(100)
	ok("closing it gives the player back", not p.player.overlay_locked)
	var news := Stories.News.rows().filter(func(row: Dictionary) -> bool: return row["id"] == &"story:0")
	ok("the lookout is on the map", news.size() == 1 and "Lookout" in news[0]["title"], news)
	await press()
	ok("he can be read again, and nothing goes back", s.ui.showing == "note" and s.step_at(0) == 1)
	s.ui.close()
	ok("the body has come to rest", (await rest()) and s.props[0]._body.process_mode == Node.PROCESS_MODE_DISABLED)


func rest() -> bool:
	await ticks(330)
	return true


func _check_log() -> void:
	var words: String = await stand_at(1, Vector3(0.0, -0.7, 0.8))
	ok("the log can be read", "Read the log" in words, [words, here(), Plan.at_of(1).origin])
	await press()
	ok("it says where to go", s.ui.showing == "note" and s.step_at(0) == 2, s.steps)
	s.open_journal()
	await ticks(4)
	ok("both are in the journal", s.journal_rows()[0]["notes"].size() == 2 and s.ui.showing == "journal")
	s.follow(0, false)
	ok("a mission can be taken off the map", not Stories.News.knows(&"story:0"))
	s.follow(0, true)
	ok("and put on it again", Stories.News.knows(&"story:0"))
	s.ui.close()


func _check_air() -> void:
	put(Plan.at_of(3).origin + Vector3(0, 0.1, 0))
	p.player.health = 100.0
	p.player.armor = 0.0
	p.player.world_shield = 0.0
	await ticks(300)
	ok("before the fan has run, the air in there hurts", p.player.health < 95.0 and p.player.health > 40.0, p.player.health)
	ok("and nobody is there yet", s.rules.guards.is_empty())
	p.player.health = 100.0


func lever(name_of: String) -> void:
	var i: int = (Plan.step_of(2)["levers"] as Array).find(name_of)
	await aim_at(2, i)
	ok("the crosshair is on %s" % name_of, s.offered().ends_with(name_of), s.offered())
	await press()
	await ticks(24)


func _check_fan() -> void:
	var words: String = await stand_at(2, Vector3(0.0, 0, 1.15))
	ok("the levers can be thrown", "Throw the lever" in words, [words, here(), Plan.at_of(2).origin])
	await lever("Fuel")
	ok("the first one stays down", s.boards.has(2) and s.boards[2][0] == [2], s.boards)
	await lever("Fan")
	ok("the wrong one trips them all", s.boards[2][0].is_empty() and s.boards[2][2] == 1, s.boards)
	await ticks(110)
	for each: String in ["Fuel", "Pump", "Fan"]:
		await lever(each)
	ok("three in order", s.boards[2][0].size() == 3 and s.step_at(0) == 2, s.boards)
	await lever("Lamps")
	ok("the last one starts it", s.boards[2][1] > 60.0 and s.props[2].running, s.boards)
	var shown := func() -> bool: return Stories.News.rows().any(func(each: Dictionary) -> bool: return each["id"] == &"story:0")
	s.follow(0, false)
	await ticks(60)
	ok("off the map it stays off, also while the fan runs", not shown.call())
	s.follow(0, true)
	await ticks(60)
	ok("and back on again", shown.call())
	var most := 0
	var near := INF
	for i in 5400:
		p.player.health = 100.0
		await ticks(1)
		if s.rules.boards.has(2):
			most = maxi(most, s.rules.boards[2]["sent"].size())
			for id: int in s.rules.boards[2]["sent"]:
				if p._zombies.has(id):
					near = minf(near, Rules.Held.flat(p.zone.to_local(p._zombies[id].global_position), here()))
		if s.step_at(0) == 3:
			break
	ok("infected come for the noise, and get to the player", most >= 3 and near < 4.0, [most, near])
	ok("holding on until the air is clear is the step", s.step_at(0) == 3 and not s.rules.boards.has(2), s.steps)
	ok("those who are left of them guard nothing any more", p._zombies.values().all(func(body: Node3D) -> bool: return not body.has_meta(&"on_guard")))
	await ticks(30)
	ok("the fan goes on running", s.props[2].running and s.props[2].panel.running)
	clear_all()


func _check_vega() -> void:
	put(Plan.at_of(3).origin + Vector3(0, 0.1, 3.0))
	for i in 400:
		p.player.health = 100.0
		await ticks(1)
		if s.rules.guards.has(3) and s.rules.guards[3].all(func(row: Dictionary) -> bool: return row["id"] != 0):
			break
	var rows: Array = s.rules.guards.get(3, [])
	ok("four of the convoy wait in the stope", rows.size() == 4 and rows.all(func(row: Dictionary) -> bool: return p._zombies.has(row["id"])), rows)
	if rows.size() != 4:
		return
	var vega: Node3D = p._zombies[rows[0]["id"]]
	await ticks(40)
	ok("Sergeant Vega wears her name, and takes more", vega.has_node(^"Named") and vega.humanoid.person() == "woman" and vega.full_health > 15.0, [vega.humanoid.person(), vega.full_health])
	var floor_y := Plan.at_of(3).origin.y
	ok("all of them stand on the floor", rows.all(func(row: Dictionary) -> bool: return absf(p.zone.to_local(p._zombies[row["id"]].global_position).y - floor_y) < 0.4))
	for row: Dictionary in rows.duplicate():
		p.player.health = 100.0
		var body: Node3D = p._zombies.get(row["id"])
		while is_instance_valid(body) and p._zombies.has(body.arena_id):
			p._land_hit(Net.local_id, body.arena_id, 90.0, 0)
			await ticks(1)
	for i in 120:
		p.player.health = 100.0
		await ticks(1)
		if s.step_at(0) == 4:
			break
	ok("with all of them down it is done", s.step_at(0) == 4 and s.rules.guards.is_empty(), s.steps)
	clear_all()


func _check_medicine() -> void:
	var pack: RefCounted = p.logistics.pack
	var words: String = await stand_at(4, Vector3(-0.2, 0, 1.3))
	ok("the cases can be taken", "Take a medicine case" in words, [words, here(), Plan.at_of(4).origin])
	var kept: Array = pack.slots.duplicate(true)
	while pack.room_for({"id": "medicine", "n": 1}) > 0:
		pack.add("steel", 6)
	await ticks(4)
	ok("but not with a full pack", "full" in s.offered(), s.offered())
	pack.slots.assign(kept)
	await ticks(4)
	await press()
	ok("one goes into the pack", pack.count("medicine") == 1 and s.step_at(0) == 5, [pack.count("medicine"), s.steps])
	await ticks(90)
	ok("and the recorder plays", s.voice.spoken.back() == "relief_tape" and s.props[4]._plays > 0.0, s.voice.spoken)
	ok("nobody takes two", "Take a" not in s.offered(), s.offered())
	pack.take(pack.find("medicine"))
	await ticks(40)
	var row: Array = Stories.News.rows().filter(func(each: Dictionary) -> bool: return each["id"] == &"story:0")
	ok("lost, the map leads back to the others", row.size() == 1 and row[0]["title"] == "Take the medicine", row)
	await press()
	await ticks(40)
	row = Stories.News.rows().filter(func(each: Dictionary) -> bool: return each["id"] == &"story:0")
	ok("and another one can be had, and brought to the hospital", pack.count("medicine") == 1 and s.step_at(0) == 5 and row[0]["title"].begins_with("Bring"), row)


func _check_hospital() -> void:
	var words: String = await stand_at(5, Vector3(0.0, 0, 1.35))
	ok("the cabinet takes the medicine", "Put the medicine" in words, [words, here(), Plan.at_of(5).origin])
	await press()
	ok("which ends the mission", s.is_done(0) and p.logistics.pack.count("medicine") == 0, s.steps)
	await ticks(90)
	ok("Dr. Reyes speaks", s.voice.spoken.back() == "relief_reyes", s.voice.spoken)
	ok("and what was in the cabinet lies on the ground", Lies.amount(p, "cash") >= 600, Lies.amount(p, "cash"))
	var bad: Variant = Lies.badly_placed(p)
	ok("where it can be reached", bad.is_empty(), bad)
	ok("the map is clear of it", not Stories.News.knows(&"story:0") or s.is_done(0))
	ok("nothing more is asked for there", "medicine" not in s.offered(), s.offered())


func _check_disk() -> void:
	s._keep()
	var again := Stories.new()
	again.zone = p.zone
	again.world = p
	again.player = p.player
	again._load()
	ok("all of it is on disk", again.is_done(0), again.steps)
	again.free()
