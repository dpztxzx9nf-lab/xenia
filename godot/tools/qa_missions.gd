extends "res://tools/qa_open_world.gd"
## The missions with a story, in a world of the player's own: the call, every step of Relief Two
## with real keys, what is lost and fetched again, and what is still there after a new start.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_missions.tscn -- --no-signin [--part=1..12]
##
## Everything it saves goes into files of its own, which it removes again.

const Stories := preload("res://scripts/missions/stories.gd")
const Plan := Stories.Plan
const Valves := preload("res://scripts/missions/valve_board.gd")
const Rules := Stories.Rules
const Lies := preload("res://tools/loot_on_ground.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const PackSave := preload("res://scripts/vehicles/logistics_save.gd")
const AIR := 2 * Plan.STEPS  # The first legs of Dead Air and of Low Water.
const LOW := 3 * Plan.STEPS
const TAPE := 4 * Plan.STEPS
const NIGHT := 5 * Plan.STEPS
const NAMES := 6 * Plan.STEPS
const CLEAN := 7 * Plan.STEPS
const HORN := 8 * Plan.STEPS
const MARBLE := 9 * Plan.STEPS
const GATE := 10 * Plan.STEPS
const LISTENED := 11 * Plan.STEPS
const Standing := preload("res://scripts/settlements/standing.gd")
const FILES: Array[String] = ["user://qa_story.json", "user://qa_story_cash.json", "user://qa_story_pack.json", "user://xenia_career_qa_stories.json", "user://qa_story_standing.json"]

var s: Stories


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account("qa_stories")
	Stories.Save.path = FILES[0]
	TradeSave.path = FILES[1]
	PackSave.path = FILES[2]
	Standing.path = FILES[4]
	Standing.read_again()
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
	if part in ["all", "3"]:
		_skip_to(6)
		s.steps.clear()
		await _check_dead_air()
		_forget()
	for each: Array in [["4", _check_low_water], ["5", _check_tape], ["6", _check_night], ["7", _check_names], ["8", _check_clean], ["9", _check_horn], ["10", _check_marble], ["11", _check_gate], ["12", _check_listening]]:
		if part in ["all", each[0]]:
			if is_instance_valid(p.first_steps):
				p.first_steps.queue_free()
				p.first_steps = null
			await (each[1] as Callable).call()
			_forget()
	if part in ["all", "1"]:
		await _check_call()
		await _check_soldier()
		await _check_log()
		await _check_air()
		await _check_fan()
	elif part == "2":
		_skip_to(3)
	if part in ["all", "2"]:
		await _check_vega()
		await _check_medicine()
		await _check_hospital()
		_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_missions  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


## As if nothing of it had been. What was paid out is taken away too: once the player is far off,
## there is no ground under it any more.
func _forget() -> void:
	clear_all()
	Lies.clear(p)
	s.steps.clear()
	s._say.clear()
	s._say_held()
	s.voice.stop()
	s.voice._wait = []
	s.boat._where = Vector3.INF
	s.boat._way = 0.0
	s.voice.spoken.clear()
	s._quiet = 0.0
	s._next_call = s.CALL_AFTER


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
			if row.has("toward") and Plan.frame_of(row["toward"]).origin == Vector3.ZERO:
				wrong.append(leg)
			if row.has("greets") and not Stories.Voice.Lines.CLIPS.has(row["greets"][0]):
				wrong.append(row["greets"])
			if row.has("voice") and not Stories.Voice.Lines.CLIPS.has(row["voice"]):
				wrong.append(row["voice"])
	ok("every step has its place and its voice", wrong.is_empty(), wrong)
	ok("made up numbers mean no step", not Plan.is_leg(-1) and not Plan.is_leg(6) and not Plan.is_leg(Plan.MISSIONS.size() * Plan.STEPS) and not Plan.is_leg(999))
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
	ok("and what was in the cabinet lies on the ground", Lies.amount(p, "swap") >= 360, Lies.amount(p, "swap"))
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


# Dead Air

func note_at(leg: int, off: Vector3, words: String) -> void:
	var said: String = await stand_at(leg, off)
	ok("leg %d says '%s'" % [leg, words], words in said, [said, here(), Plan.at_of(leg).origin])
	await press()
	ok("and it is read", s.ui.showing == "note", s.ui.showing)
	s.ui.close()
	await ticks(AIR + 4)


## Until the crosshair looks that way, which over the shoulder is not quite the way of the body.
func swing(yaw: float) -> void:
	for i in 4:
		var turn := angle_difference(s.hands.look_yaw(), yaw)
		p.player.look_yaw += turn
		p.player.camera_rig.yaw += turn
		p.player.camera_rig.pitch = -0.1
		await ticks(10)


func bearing(leg: int) -> void:
	var words: String = await stand_at(leg, Vector3(0.6, 0, 1.4))
	ok("the loop at leg %d can be turned" % leg, "Turn the loop" in words, [words, here(), Plan.at_of(leg).origin])
	await press()
	ok("it is in the player's hands", s.hands.turning == leg, s.hands.turning)
	var to := Stories.Hands.yaw_to(leg)
	await ticks(30)
	await swing(to + 2.0)
	ok("the wrong way there is nothing but noise", s.voice._clear < 0.02 and not s.voice._plate.visible, s.voice._clear)
	await press()
	ok("and no line to draw", s.step_at(AIR / Plan.STEPS) == leg % Plan.STEPS and s.hands.turning == leg, s.steps)
	var before := s.voice._clear
	for gap: float in [1.0, 0.6, 0.35, 0.2]:
		await swing(to - gap)
		ok("it gets clearer at %.2f" % gap, s.voice._clear > before, s.voice._clear)
		before = s.voice._clear
	await press()
	ok("close is not close enough", s.step_at(AIR / Plan.STEPS) == leg % Plan.STEPS, s.steps)
	await swing(to + 0.03)
	ok("then it is loud, and its words are there to read", s.voice._clear > 0.9 and "Draw the line" in s.offered(), [s.voice._clear, s.offered()])
	await press()
	ok("the line is drawn", s.step_at(AIR / Plan.STEPS) == leg % Plan.STEPS + 1 and s.hands.turning == -1 and s.voice._on_air == "", s.steps)


func _check_dead_air() -> void:
	ok("the call for it is there", s.Voice.Lines.CLIPS.has(Plan.MISSIONS[AIR / Plan.STEPS]["call"]) and Plan.MISSIONS[AIR / Plan.STEPS]["id"] == &"dead_air")
	s.call_out(AIR / Plan.STEPS)
	await ticks(60)
	ok("the radio calls about the voice", s.voice.line == "air_call", s.voice.line)
	await note_at(AIR, Vector3(0, 0, 1.6), "Read the field book")
	await stand_at(AIR + 1, Vector3(0.6, 0, 1.4))
	await press()
	put(Plan.at_of(AIR + 1).origin + Vector3(0, 0.1, 6.0))
	await ticks(10)
	ok("walking away lets go of the loop", s.hands.turning == -1 and s.step_at(AIR / Plan.STEPS) == 1)
	await bearing(AIR + 1)
	ok("one line on the map", Stories.News.lines.get(Stories._news_id(AIR / Plan.STEPS), []).size() == 1, Stories.News.lines)
	put(Plan.at_of(AIR + 2) * Vector3(0, 0.1, 14.0))
	for i in 300:
		p.player.health = 100.0
		await ticks(1)
		if s.rules.guards.has(AIR + 2) and s.rules.guards[AIR + 2].all(func(row: Dictionary) -> bool: return row["id"] != 0):
			break
	ok("three wait at Route Gas", s.rules.guards.has(AIR + 2) and s.rules.guards[AIR + 2].size() == 3, s.rules.guards)
	clear_all()
	await ticks(30)
	await note_at(AIR + 2, Vector3(1.4, 0, 0.9), "Search the radio man")
	await bearing(AIR + 3)
	var rows: Array = Stories.News.lines.get(Stories._news_id(AIR / Plan.STEPS), [])
	ok("two lines on the map", rows.size() == 2, rows)
	var meet: Variant = Geometry2D.segment_intersects_segment(rows[0][0], rows[0][1], rows[1][0], rows[1][1])
	var goal := Plan.at_of(AIR + 4).origin
	ok("they cross where she is", meet != null and (meet as Vector2).distance_to(Vector2(goal.x, goal.z)) < 1.0, meet)
	await ticks(60)
	ok("and no pin says so", not Stories.News.knows(Stories._news_id(AIR / Plan.STEPS)))
	s.voice.stop()
	var spoken := s.voice.spoken.size()
	put(goal + Vector3(0, 0.3, 16.0))
	for i in 400:
		p.player.health = 100.0
		await ticks(1)
		if s.rules.guards.has(AIR + 4) and s.rules.guards[AIR + 4].all(func(row: Dictionary) -> bool: return row["id"] != 0):
			break
	ok("four wait round the trailer", s.rules.guards.has(AIR + 4) and s.rules.guards[AIR + 4].size() == 4 and s.rules.guards[AIR + 4].all(func(row: Dictionary) -> bool: return row["id"] != 0), s.rules.guards)
	ok("her voice comes out of it", s.voice.spoken.size() > spoken and s.voice.spoken.back() == "air_ada", s.voice.spoken)
	clear_all()
	await ticks(30)
	await note_at(AIR + 4, Vector3(0.0, 0, 1.2), "Read what she left")
	ok("which ends it", s.is_done(AIR / Plan.STEPS), s.steps)
	ok("the map is clear", not Stories.News.lines.has(Stories._news_id(AIR / Plan.STEPS)))
	ok("what she left lies on the ground", Lies.amount(p, "swap") >= 300, Lies.amount(p, "swap"))
	var bad: Variant = Lies.badly_placed(p)
	ok("where it can be reached", bad.is_empty(), bad)
	var cash: int = Lies.amount(p, "swap")
	await stand_at(AIR + 4, Vector3(0.0, 0, 1.2))
	await press()
	ok("it pays once", s.ui.showing == "note" and Lies.amount(p, "swap") <= cash, [cash, Lies.amount(p, "swap")])
	s.ui.close()
	var log: Array = s.journal_rows().filter(func(row: Dictionary) -> bool: return row["id"] == AIR / Plan.STEPS)[0]["notes"]
	ok("all of it is in the journal", log.size() == 4, log.size())


# Low Water

func flash(long: bool) -> void:
	Input.action_press("interact")
	await ticks(36 if long else 5)
	Input.action_release("interact")
	await ticks(14)


func _check_low_water() -> void:
	ok("it comes after Dead Air", Plan.MISSIONS[LOW / Plan.STEPS]["id"] == &"low_water" and Plan.MISSIONS[Plan.MISSIONS[LOW / Plan.STEPS]["after"]]["id"] == &"dead_air")
	ok("a mark is told from the pause after it", Stories.Boat.is_lit([1, 0, 1], 0.5) and not Stories.Boat.is_lit([1, 0, 1], 1.3) and Stories.Boat.is_lit([1, 0, 1], 1.8) and not Stories.Boat.is_lit([1, 0, 1], 2.2) and not Stories.Boat.is_lit([1, 0, 1], 5.0))
	s.start(LOW / Plan.STEPS)
	put(Plan.at_of(LOW + 2) * Vector3(0, 0.1, 3))
	await ticks(90)
	ok("there is no crate on the pier yet", not s.props.has(LOW + 2))
	await note_at(LOW, Vector3(0, 0, 0.9), "Read the signal card")
	var words: String = await stand_at(LOW + 1, Vector3(0.1, 0, 1.2))
	ok("the lamp can be worked", "Tap for short" in words, [words, here(), Plan.at_of(LOW + 1).origin])
	await ticks(40)
	ok("a boat lies off the light", s.boat.visible and s.boat.global_position.distance_to(p.player.global_position) > 300.0)
	await flash(true)
	ok("a long one", s.boards.has(LOW + 1) and s.boards[LOW + 1][0] == [1], s.boards)
	await flash(true)
	ok("a wrong one, and it starts again", s.boards[LOW + 1][0].is_empty() and s.boards[LOW + 1][2] == 1, s.boards)
	for long: bool in [true, false, false]:
		await flash(long)
	ok("three of them are right", s.boards[LOW + 1][0] == [1, 0, 0], s.boards)
	ok("and the prompt says so", s.prompt.offered_detail() == "Sent: long, short, short", s.prompt.offered_detail())
	await flash(true)
	ok("then the lamp stays lit", s.boards[LOW + 1][1] > 40.0 and s.props[LOW + 1].running and s.props[LOW + 1]._beam.visible, s.boards)
	var most := 0
	var near := INF
	for i in 4200:
		p.player.health = 100.0
		await ticks(1)
		if s.rules.boards.has(LOW + 1):
			most = maxi(most, s.rules.boards[LOW + 1]["sent"].size())
			for id: int in s.rules.boards[LOW + 1]["sent"]:
				if p._zombies.has(id):
					near = minf(near, Rules.Held.flat(p.zone.to_local(p._zombies[id].global_position), here()))
		if s.step_at(LOW / Plan.STEPS) == 2:
			break
	ok("infected come for the light", most >= 2 and near < 4.0, [most, near])
	ok("and then they answer", s.step_at(LOW / Plan.STEPS) == 2, s.steps)
	clear_all()
	await ticks(60)
	ok("no pin says where", not Stories.News.knows(Stories._news_id(LOW / Plan.STEPS)))
	var lit := 0
	for i in 420:
		await ticks(1)
		lit += int(s.boat.lit)
	ok("the boat goes on saying it", s.boat.visible and lit > 60 and lit < 300, lit)
	put(Plan.at_of(LOW + 2) * Vector3(0, 0.1, 6))
	await ticks(150)
	ok("the crate stands on the pier", s.props.has(LOW + 2))
	ok("the boat lies off it and hails", s.voice.spoken.back() == "water_boat" and s.boat.visible, s.voice.spoken)
	await note_at(LOW + 2, Vector3(0, 0, 1.3), "Open the crate")
	ok("which ends it", s.is_done(LOW / Plan.STEPS), s.steps)
	ok("what they could spare lies on the pier", Lies.amount(p, "swap") >= 360, Lies.amount(p, "swap"))
	var bad: Variant = Lies.badly_placed(p)
	ok("where it can be reached", bad.is_empty(), bad)
	var from: Vector3 = s.boat.position
	await ticks(400)
	ok("and the boat leaves", s.boat.position.distance_to(from) > 8.0, s.boat.position.distance_to(from))


# Orange Tape

func guarded(leg: int, off: Vector3, many: int) -> void:
	put(Plan.at_of(leg) * off)
	for i in 400:
		p.player.health = 100.0
		await ticks(1)
		if s.rules.guards.has(leg) and s.rules.guards[leg].all(func(row: Dictionary) -> bool: return row["id"] != 0):
			break
	ok("%d wait at leg %d" % [many, leg], s.rules.guards.has(leg) and s.rules.guards[leg].size() == many and s.rules.guards[leg].all(func(row: Dictionary) -> bool: return row["id"] != 0), s.rules.guards)
	clear_all()
	await ticks(30)


func _check_tape() -> void:
	ok("it comes after Relief Two", Plan.MISSIONS[TAPE / Plan.STEPS]["id"] == &"orange_tape" and Plan.MISSIONS[TAPE / Plan.STEPS]["after"] == 0)
	s.call_out(TAPE / Plan.STEPS)
	await ticks(60)
	ok("the radio calls about the lookout", s.voice.line == "tape_call", s.voice.line)
	await note_at(TAPE, Vector3(0, 0, 1.3), "Read the note")
	ok("no pin leads on", s.step_at(4) == 1 and not Stories.News.knows(Stories._news_id(4)), s.steps)
	var marks: Array[Vector2] = Plan.TAPE
	var wide := 0.0
	for i in marks.size() - 1:
		wide = maxf(wide, marks[i].distance_to(marks[i + 1]))
	ok("each mark is near the last, and the camp near the end", wide < 34.0 and marks[-1].distance_to(Vector2(Plan.at_of(TAPE + 1).origin.x, Plan.at_of(TAPE + 1).origin.z)) < 34.0, wide)
	ok("the first ones hang there", s.trail.marks.has(0) and s.trail.marks.has(1), s.trail.marks.keys())
	# The whole way on foot, from one to the next.
	put(Vector3(marks[0].x, Plan.Places.height_at(marks[0].x, marks[0].y) + 0.2, marks[0].y))
	await ticks(60)
	Input.action_press("move_forward")
	var stuck: Array = []
	for i in range(1, marks.size()):
		var near := INF
		for k in 1200:
			p.player.health = 100.0
			var gap := marks[i] - Vector2(here().x, here().z)
			near = gap.length()
			if near < 2.5:
				break
			p.player.look_yaw = atan2(-gap.x, -gap.y)
			p.player.camera_rig.yaw = p.player.look_yaw
			await ticks(1)
		if near >= 2.5:
			stuck.append([i, near, here()])
			put(Vector3(marks[i].x, Plan.Places.height_at(marks[i].x, marks[i].y) + 0.2, marks[i].y))
	Input.action_release("move_forward")
	ok("somebody can walk from each to the next", stuck.is_empty(), stuck)
	clear_all()
	await guarded(TAPE + 1, Vector3(4, 1.5, 14), 4)
	await note_at(TAPE + 1, Vector3(0.9, 0.5, 2.7), "Read what she left")
	ok("the summit is on the map", s.step_at(4) == 2 and Stories.News.knows(Stories._news_id(4)), s.steps)
	var words: String = await stand_at(TAPE + 2, Vector3(0.2, 0, 2.6))
	ok("the fire can be lit", "Light the fire" in words, [words, here(), Plan.at_of(TAPE + 2).origin])
	await press()
	ok("it burns", s.boards.has(TAPE + 2) and s.boards[TAPE + 2][1] > 60.0 and s.props[TAPE + 2].running, s.boards)
	await hold_on(TAPE + 2, 5400)
	ok("which ends it", s.is_done(4), s.steps)
	await ticks(90)
	ok("Ruth Calder is heard", s.voice.spoken.back() == "tape_fire", s.voice.spoken)
	ok("what she kept lies there", Lies.amount(p, "swap") >= 330, Lies.amount(p, "swap"))
	var bad: Variant = Lies.badly_placed(p)
	ok("where it can be reached", bad.is_empty(), bad)
	ok("the fire is out of their hands, and burns down", "Light" not in s.offered() and not s.props[TAPE + 2].running, s.offered())


func hold_on(leg: int, most_ticks: int) -> void:
	var most := 0
	var near := INF
	var at := s.step_at(leg / Plan.STEPS)
	for i in most_ticks:
		p.player.health = 100.0
		await ticks(1)
		if s.rules.boards.has(leg):
			most = maxi(most, s.rules.boards[leg]["sent"].size())
			for id: int in s.rules.boards[leg]["sent"]:
				if p._zombies.has(id):
					near = minf(near, Rules.Held.flat(p.zone.to_local(p._zombies[id].global_position), here()))
		if s.step_at(leg / Plan.STEPS) != at:
			break
	ok("infected come, and get to the player", most >= 3 and near < 4.0, [most, near])
	clear_all()


# Night Watch

func _check_night() -> void:
	ok("it comes after Low Water", Plan.MISSIONS[NIGHT / Plan.STEPS]["id"] == &"night_watch" and Plan.MISSIONS[NIGHT / Plan.STEPS]["after"] == LOW / Plan.STEPS)
	s.steps[3] = Plan.count_of(3)
	s.start(5)
	var tower: Vector3 = Stories.Plan.Hideouts.frame_of(2).origin
	ok("the night counts from the bed in the tower", absf(Plan.at_of(NIGHT).origin.distance_to(tower) - 2.6) < 0.05)
	put(Plan.at_of(NIGHT + 2) * Vector3(3, 0.1, 0.5))
	await ticks(60)
	ok("no basket yet, and no boat", not s.props.has(NIGHT + 2) and not s.boat.visible)
	put(tower + Vector3(-0.7, 0.2, 0.9))
	await ticks(120)
	p.hideouts.slept.emit(0)
	await ticks(10)
	ok("a night somewhere else does not count", s.step_at(5) == 0, s.steps)
	p.hideouts.sleep(2)
	await ticks(300)
	ok("after a night there his voice is heard", s.step_at(5) == 1 and s.voice.spoken.back() == "night_tape", [s.steps, s.voice.spoken])
	var pack: RefCounted = p.logistics.pack
	await guarded(NIGHT + 1, Vector3(0.0, 0.0, 9.0), 3)
	var words: String = await stand_at(NIGHT + 1, Vector3(0.0, -0.75, 1.0))
	ok("the padlock can be tried", "Try the padlock" in words, [words, here(), Plan.at_of(NIGHT + 1).origin])
	await press()
	ok("it is held up close", p.hideouts.panel.is_open())
	p.hideouts.panel.digits.assign([1, 2, 3])
	await ticks(20)
	await press()
	ok("a wrong number opens nothing", p.hideouts.panel.is_open() and s.step_at(5) == 1)
	p.hideouts.panel.digits.assign([4, 6, 8])
	await press()
	ok("the county's frequency does", s.step_at(5) == 2 and pack.count("keepsake") == 1 and not p.hideouts.panel.is_open(), [s.steps, pack.count("keepsake")])
	ok("and his letter is read", s.ui.showing == "note", s.ui.showing)
	for i in 30:
		p.player.lose_health(0.05)
		await ticks(1)
	ok("thirst does not take it out of the player's hands", s.ui.showing == "note", s.ui.showing)
	p.player.take_damage(9.0)
	await ticks(2)
	ok("but a blow does", not s.ui.is_open(), s.ui.showing)
	s.ui.close()
	await ticks(60)
	ok("nobody takes two", s.offered() == "", s.offered())
	pack.take(pack.find("keepsake"))
	await ticks(40)
	ok("lost, there is another one", "Take the tin" in s.offered() and s._aim_step(5) == 1, s.offered())
	await press()
	ok("without the lock", pack.count("keepsake") == 1 and not p.hideouts.panel.is_open() and s._aim_step(5) == 2)
	s.voice.spoken.clear()
	words = await stand_at(NIGHT + 2, Vector3(1.5, 0, 0.2))
	ok("the basket waits for it", "Put the tin in the basket" in words, [words, here(), Plan.at_of(NIGHT + 2).origin])
	ok("and the boat off the pier, with Ada on it", s.boat.visible and s.voice.spoken == ["night_pier"], [s.boat.visible, s.voice.spoken])
	await press()
	await ticks(90)
	ok("which ends it", s.is_done(5) and pack.count("keepsake") == 0 and s.voice.spoken.back() == "night_ada", [s.steps, s.voice.spoken])
	ok("what they could spare lies on the pier", Lies.amount(p, "swap") >= 360, Lies.amount(p, "swap"))
	var bad: Variant = Lies.badly_placed(p)
	ok("where it can be reached", bad.is_empty(), bad)
	var from: Vector3 = s.boat.position
	await ticks(400)
	ok("and the boat leaves", s.boat.position.distance_to(from) > 8.0, s.boat.position.distance_to(from))


# Forty-One Names

func _check_names() -> void:
	ok("the radio asks about the bank", Plan.MISSIONS[6]["id"] == &"forty_one_names" and Stories.Voice.Lines.CLIPS.has("names_call"))
	s.call_out(6)
	await note_at(NAMES, Vector3(0, -1.0, 0.95), "Read the book")
	ok("the telegraph office is on the map", s.step_at(6) == 1 and Stories.News.knows(Stories._news_id(6)), s.steps)
	await guarded(NAMES + 1, Vector3(0, -1.0, 4.0), 3)
	await note_at(NAMES + 1, Vector3(0, -1.0, 0.95), "Read the letter")
	ok("no pin says which grave", s.step_at(6) == 2 and not Stories.News.knows(Stories._news_id(6)), s.steps)
	await guarded(NAMES + 2, Vector3(-4.0, 0.1, 3.0), 3)
	var words: String = await stand_at(NAMES + 2, Vector3(0.0, 0, 1.75))
	ok("it can be dug up", "Dig" in words, [words, here(), Plan.at_of(NAMES + 2).origin])
	ok("and the box is not seen yet", not s.props.has(NAMES + 3))
	await press()
	ok("one spit", s.boards.has(NAMES + 2) and s.boards[NAMES + 2][0].size() == 1 and s.props[NAMES + 2]._dug == 1, s.boards)
	Input.action_press("interact")
	for i in 400:
		p.player.health = 100.0
		await ticks(1)
		if s.step_at(6) == 3:
			break
	Input.action_release("interact")
	ok("the key can be held for the rest", s.step_at(6) == 3, s.boards)
	clear_all()
	await ticks(60)
	ok("there is the box", s.props.has(NAMES + 3) and s.props[NAMES + 3].visible and s.props[NAMES + 2]._dug == 5, s.props.keys())
	words = await stand_at(NAMES + 3, Vector3(0.0, 0, 1.6))
	ok("it can be lifted out", "Lift the box out" in words, words)
	await press()
	await ticks(60)
	var pack: RefCounted = p.logistics.pack
	ok("it is in the pack, and no longer in the ground", s.step_at(6) == 4 and pack.count("envelopes") == 1 and not s.props[NAMES + 3].visible, [s.steps, pack.count("envelopes")])
	pack.take(pack.find("envelopes"))
	await ticks(60)
	ok("lost, it can be had again", s.props[NAMES + 3].visible and s._aim_step(6) == 3 and "Lift" in s.offered(), s.offered())
	await press()
	ok("once", pack.count("envelopes") == 1 and s._aim_step(6) == 4)
	words = await stand_at(NAMES + 4, Vector3(0.2, 0, 1.5))
	ok("the board waits for it", "Put the box on the shelf" in words, [words, here(), Plan.at_of(NAMES + 4).origin])
	ok("with an empty shelf", not s.props[NAMES + 4]._brought.visible)
	await press()
	await ticks(90)
	ok("which ends it", s.is_done(6) and pack.count("envelopes") == 0 and s.voice.spoken.back() == "names_end" and s.props[NAMES + 4]._brought.visible, [s.steps, s.voice.spoken])
	await _paid()


func _paid(what := "swap", least := 360) -> void:
	ok("it pays", Lies.amount(p, what) >= least, Lies.amount(p, what))
	var bad: Variant = Lies.badly_placed(p)
	ok("where it can be reached", bad.is_empty(), bad)


# Clean Water

func _check_clean() -> void:
	ok("it comes after Night Watch", Plan.MISSIONS[7]["id"] == &"clean_water" and Plan.MISSIONS[7]["after"] == 5)
	var goal: Array = Plan.step_of(CLEAN + 1)["sets"]
	var right := 0
	for i in 64:
		var wheels := [i % 4, i / 4 % 4, i / 16]
		if range(3).all(func(k: int) -> bool: return Valves.pressure(wheels, k) == Valves.pressure(goal, k)):
			right += 1
	ok("there is one way to have all three on their green", right == 1, right)
	ok("and every needle stays on its gauge", range(64).all(func(i: int) -> bool: return range(3).all(func(k: int) -> bool: return Valves.pressure([i % 4, i / 4 % 4, i / 16], k) >= Valves.LOW and Valves.pressure([i % 4, i / 4 % 4, i / 16], k) <= Valves.HIGH_MOST)))
	s.call_out(7)
	await note_at(CLEAN, Vector3(0, 0, 1.0), "Read the plan")
	var at := CLEAN + 1
	# In front of the middle one, and a look at each of the others from there.
	var words: String = await stand_at(at, Vector3(0.0, 0, 1.35))
	ok("the wheels can be turned", "Turn the wheel" in words, [words, here(), Plan.at_of(at).origin])
	await press()
	ok("a quarter at a time", s.boards.has(at) and s.boards[at][0].reduce(func(a: int, b: int) -> int: return a + b, 0) == 1, s.boards)
	ok("the needle goes with it", s.props[at].panel.down == s.boards[at][0])
	ok("and the prompt says how it stands", "the green" in s.prompt.offered_detail(), s.prompt.offered_detail())
	for i in 3:
		s._ask_wait = 0.0
		await press()
		await ticks(24)
	ok("and after the last it is shut again", s.boards[at][0] == [0, 0, 0], s.boards)
	for i in 3:
		for k: int in goal[i]:
			s._report(at, i)
			await ticks(2)
	ok("then it runs", s.boards[at][1] > 60.0 and s.props[at].running, s.boards)
	await hold_on(at, 5600)
	ok("until the mains are clean", s.step_at(7) == 2, s.steps)
	words = await stand_at(at + 1, Vector3(0.5, 0, 1.2))
	ok("the hydrant can be opened", "Open the hydrant" in words, [words, here(), Plan.at_of(at + 1).origin])
	await press()
	await ticks(90)
	ok("which ends it", s.is_done(7) and s.voice.spoken.back() == "clean_end" and s.props[at + 1]._water.visible, [s.steps, s.voice.spoken])
	await _paid()


# The Horn

func _check_horn() -> void:
	ok("it comes after Clean Water", Plan.MISSIONS[8]["id"] == &"fog_horn" and Plan.MISSIONS[8]["after"] == 7)
	s.call_out(8)
	var early: String = await stand_at(HORN + 4, Vector3(0.0, 0, 1.4))
	await press()
	ok("without its reed the horn does nothing, and says so", "no reed" in early and not s.boards.has(HORN + 4), [early, here(), s.boards])
	put(Plan.at_of(HORN).origin + Vector3(0.9, 0.2, 0.9))
	await ticks(120)
	p.hideouts.sleep(3)
	await ticks(300)
	ok("at five in the morning the keeper is heard", s.step_at(8) == 1 and s.voice.spoken.back() == "horn_tape", [s.steps, s.voice.spoken])
	await guarded(HORN + 1, Vector3(0.0, 0.1, 1.5), 4)
	await note_at(HORN + 1, Vector3(0.3, 0, 1.2), "Read the note")
	var pack: RefCounted = p.logistics.pack
	var words: String = await stand_at(HORN + 2, Vector3(0.0, 0, 1.2))
	ok("the reed can be taken", "Take the reed" in words, [words, here(), Plan.at_of(HORN + 2).origin])
	await press()
	await ticks(60)
	ok("there is one of it", s.step_at(8) == 3 and pack.count("horn_reed") == 1 and not s.props[HORN + 2].visible, [s.steps, pack.count("horn_reed")])
	pack.take(pack.find("horn_reed"))
	await ticks(60)
	ok("lost, it can be had again", s._aim_step(8) == 2 and s.props[HORN + 2].visible and "Take the reed" in s.offered(), s.offered())
	await press()
	words = await stand_at(HORN + 3, Vector3(0.0, 0, 1.3))
	ok("the case waits for it", "Put the reed in" in words and not s.props[HORN + 3]._brought.visible, [words, here(), Plan.at_of(HORN + 3).origin])
	await press()
	ok("it is in there", s.step_at(8) == 4 and pack.count("horn_reed") == 0 and s.props[HORN + 3]._brought.visible, s.steps)
	var at := HORN + 4
	words = await stand_at(at, Vector3(0.0, 0, 1.4))
	ok("the levers can be thrown", "Throw the lever" in words, [words, here(), Plan.at_of(at).origin])
	s._report(at, 0)
	await ticks(6)
	ok("the horn first does nothing but trip", s.boards[at][2] == 1 and s.boards[at][0].is_empty(), s.boards)
	ok("and no boat yet", not s.boat.visible)
	for lever: int in Plan.step_of(at)["order"]:
		s._report(at, lever)
		await ticks(6)
	await ticks(60)
	ok("in his order it sounds", s.boards[at][1] > 70.0 and s.props[at].running and s.props[at]._blast > 5.0, [s.boards, s.props[at]._blast])
	s.rules.boards[at]["left"] = 48.0
	await ticks(90)
	ok("the boat comes out of the fog", s.boat.visible and s.boat._where == s.boat.OFF_LIGHT and s.boat.lit, [s.boat.visible, s.boat._where])
	await hold_on(at, 3600)
	await ticks(90)
	ok("which ends it", s.is_done(8) and s.voice.spoken.back() == "horn_end" and not s.props[at].running, [s.steps, s.voice.spoken])
	ok("and she is still there", s.boat.visible)
	await _paid("scrap", 80)


# One Marble

func _check_marble() -> void:
	ok("it comes after Forty-One Names", Plan.MISSIONS[9]["id"] == &"one_marble" and Plan.MISSIONS[9]["after"] == 6)
	put(Plan.at_of(MARBLE) * Vector3(0.3, 0.1, 4.0))
	await ticks(120)
	ok("the board is there for everybody, and his note is not", s.props.has(NAMES + 4) and not s.props.has(MARBLE) and not s.props.has(MARBLE + 1), s.props.keys())
	s.call_out(9)
	await note_at(MARBLE, Vector3(0.1, 0, 1.3), "Read the note")
	var pack: RefCounted = p.logistics.pack
	var words: String = await stand_at(MARBLE + 1, Vector3(0.0, 0, 1.3))
	ok("his envelope is on the shelf", "Take envelope 41" in words, [words, here(), Plan.at_of(MARBLE + 1).origin])
	await press()
	await ticks(60)
	ok("once", s.step_at(9) == 2 and pack.count("marble") == 1 and not s.props[MARBLE + 1].visible, [s.steps, pack.count("marble")])
	put(Stories.Plan.Hideouts.frame_of(1) * Vector3(-5.3, 0.2, -9.5))  # Between the cot and the wall.
	await ticks(120)
	ok("nothing under the door yet", not s.props.has(MARBLE + 3))
	p.hideouts.sleep(1)
	await ticks(300)
	ok("a night later there is", s.step_at(9) == 3 and s.props.has(MARBLE + 3), [s.steps, s.props.keys()])
	await note_at(MARBLE + 3, Vector3(0.0, 0.05, -1.1), "Read the slip")
	ok("no pin says where the arrows lead", s.step_at(9) == 4 and not Stories.News.knows(Stories._news_id(9)), s.steps)
	var seen := 0
	for i in s.trail._walls.size():
		var wall: Transform3D = s.trail._walls[i][0]
		put(wall * Vector3(0, -0.9, 2.5))
		await ticks(90)
		var from: Vector3 = p.zone.to_global(wall * Vector3(0, 0, 2.0))
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, p.zone.to_global(wall * Vector3(0, 0, -0.5)), 1))
		if s.trail.arrows[i] and not hit.is_empty() and absf((hit["position"] as Vector3).distance_to(from) - 2.0) < 0.12:
			seen += 1
		else:
			print("  arrow ", i, " ", wall.origin, " ", hit.get("position", "no wall"), " ", p.zone.to_global(wall.origin))
	ok("every arrow is on a wall", seen == s.trail._walls.size() and seen == 3, seen)
	put(Plan.at_of(MARBLE + 4) * Vector3(0, 0.1, -3.0))
	for i in 300:
		await ticks(1)
		p.player.health = 100.0
		if s.rules.guards.has(MARBLE + 4) and s.rules.guards[MARBLE + 4].all(func(row: Dictionary) -> bool: return row["id"] != 0):
			break
	ok("four of them are where his things are", s.rules.guards.has(MARBLE + 4) and s.rules.guards[MARBLE + 4].size() == 4, s.rules.guards)
	for row: Dictionary in s.rules.guards.get(MARBLE + 4, []).duplicate():
		var body: Node3D = p._zombies.get(row["id"])
		while is_instance_valid(body) and p._zombies.has(body.arena_id):
			p.player.health = 100.0
			p._land_hit(Net.local_id, body.arena_id, 90.0, 0)
			await ticks(1)
	for i in 120:
		p.player.health = 100.0
		await ticks(1)
		if s.step_at(9) == 5:
			break
	ok("then it is safe", s.step_at(9) == 5, s.steps)
	words = await stand_at(MARBLE + 5, Vector3(0.5, 0, 1.4))
	ok("his crate waits for it", "Put the marble on the crate" in words, [words, here(), Plan.at_of(MARBLE + 5).origin])
	await press()
	await ticks(90)
	ok("which ends it", s.is_done(9) and pack.count("marble") == 0 and s.voice.spoken.back() == "marble_end" and s.props[MARBLE + 5]._brought.visible, [s.steps, s.voice.spoken])
	await _paid("scrap", 80)


# The Gate

## Before Wren, with empty hands, wherever in the barn she is.
func _to_wren() -> String:
	if p.player.weapon != "":
		p.player._set_weapon("")
	put(Plan.at_of(GATE) * Vector3(0, 0.15, 0.6))
	await ticks(420)
	var folk: Node3D = p.settlements.body_of(Plan.Town.WREN)
	for i in 6:
		if folk == null:
			return "nobody"
		var way: Vector3 = (p.player.global_position - folk.global_position).slide(Vector3.UP)
		put(p.zone.to_local(folk.global_position + (way.normalized() if way.length() > 0.1 else Vector3.BACK) * 1.7) + Vector3.UP * 0.1)
		await ticks(20)
		turn_to(folk.global_position + Vector3.UP * 1.1)
		await ticks(20)
		if "Wren" in p.settlements.offered():
			break
	return p.settlements.offered()


func _check_gate() -> void:
	ok("it comes after Relief Two", Plan.MISSIONS[10]["id"] == &"the_gate" and Plan.MISSIONS[10]["after"] == 0)
	p.zone.atmosphere.set_time_of_day(14.0)
	p.settlements.rules.rows[0]["rest"] = 1e9
	s.call_out(10)
	var words: String = await _to_wren()
	ok("Wren can be told", "Tell Wren about Relief Two" in words, [words, here()])
	await press()
	await ticks(90)
	ok("and she answers", s.step_at(10) == 1 and s.voice.spoken.back() == "gate_wren" and Standing.flag(&"ranch", "met"), [s.steps, s.voice.spoken])
	words = await _to_wren()
	ok("after that it is small talk again", "Talk to Wren" in words, words)
	await note_at(GATE + 1, Vector3(0.1, 0, 1.3), "Look at the picture")
	var notes: Array = s.journal_rows()[0]["notes"]
	ok("the picture is in the journal", notes.any(func(row: Array) -> bool: return row.size() == 3 and ResourceLoader.exists(row[2])), notes)
	var pack: RefCounted = p.logistics.pack
	words = await stand_at(GATE + 2, Vector3(0.3, 0, 1.3))
	ok("his tags are there", "Take Tom's tags" in words, [words, here(), Plan.at_of(GATE + 2).origin])
	await press()
	await ticks(60)
	ok("once", s.step_at(10) == 3 and pack.count("dog_tags") == 1 and not s.props[GATE + 2].visible, [s.steps, pack.count("dog_tags")])
	ok("no pin says where the gate is", not Stories.News.knows(Stories._news_id(10)))
	ok("and the picture stays in the pocket this far off", s.picture.showing == "")
	ok("Wren remembers something", s.hints_from(Plan.Town.WREN).size() == 2 and s.hints_from(Plan.Town.JUNE).is_empty())
	await guarded(GATE + 3, Vector3(1.9, 0.1, 6.0), 4)
	ok("near it the picture is held up", s.picture.showing == Plan.GATE_PICTURE and s.picture.visible)
	# What it shows is what is seen from where he stood: the steeple right before the elevator.
	var farms := Plan.Places.field().poi(&"millbrook")
	var eye := Plan.at_of(GATE + 3) * Vector3(1.9, 0, 3.9)
	var bell := Vector2(farms["x"] + 19.4 - eye.x, farms["z"] + 66.0 - eye.z)
	var bins := Vector2(farms["x"] - 74.0 - eye.x, farms["z"] - 34.0 - eye.z)
	ok("one tower stands before the other", absf(bell.angle_to(bins)) < 0.01, bell.angle_to(bins))
	words = await stand_at(GATE + 3, Vector3(0.2, 0, 1.6))
	ok("it can be dug up", "Dig" in words, [words, here(), Plan.at_of(GATE + 3).origin])
	Input.action_press("interact")
	for i in 500:
		await ticks(1)
		if s.step_at(10) == 4:
			break
	Input.action_release("interact")
	await ticks(90)
	ok("at the foot of the post", s.step_at(10) == 4 and s.props.has(GATE + 4) and s.picture.showing == "", s.steps)
	words = await stand_at(GATE + 4, Vector3(0.2, 0, 1.6))
	ok("there is something in the ground", "Lift it out" in words, [words, here()])
	await press()
	await ticks(60)
	ok("it goes along", s.step_at(10) == 5 and pack.count("vet_kit") == 1, s.steps)
	pack.take(pack.find("dog_tags"))
	await ticks(90)
	ok("without his tags it is not over", s.word_for(Plan.Town.WREN) == "" and s._aim_step(10) == 2 and not s.is_done(10), s._aim_step(10))
	words = await stand_at(GATE + 2, Vector3(0.3, 0, 1.3))
	ok("they are where they were", "Take Tom's tags" in words, [words, here()])
	await press()
	await ticks(60)
	ok("and then it goes on", pack.count("dog_tags") == 1 and s._aim_step(10) == 5, [pack.count("dog_tags"), s._aim_step(10)])
	var trust := Standing.of(&"ranch")
	p.zone.atmosphere.set_time_of_day(2.0)
	words = await _to_wren()
	ok("by night she can be woken for it", "Wake Wren Adair" in words or "Give Wren what Tom kept" in words, words)
	await press()
	await ticks(90)
	ok("which ends it", s.is_done(10) and pack.count("vet_kit") == 0 and pack.count("dog_tags") == 0 and s.voice.spoken.back() == "gate_end", [s.steps, s.voice.spoken])
	ok("and is not forgotten", Standing.of(&"ranch") > trust + 20.0 and Standing.deeds(&"ranch")[-1][0] == "tom", [trust, Standing.of(&"ranch")])
	p.zone.atmosphere.set_time_of_day(14.0)
	await _paid("scrap", 80)


# I Was Listening

func _check_listening() -> void:
	ok("it comes after The Horn", Plan.MISSIONS[11]["id"] == &"was_listening" and Plan.MISSIONS[11]["after"] == 8)
	ok("what an earlier mission left is let go of by this one only", Plan.PASSED.keys().all(func(leg: int) -> bool: return Plan.is_leg(leg)) and Plan.PASSED[AIR + 2][0] == 11)
	s.steps[2] = Plan.count_of(2)
	var words: String = await stand_at(AIR + 2, Vector3(1.0, 0, 1.3))
	ok("before it he can be searched", "Search the radio man" in words and not s.props.has(LISTENED), [words, here()])
	s.call_out(11)
	await note_at(LISTENED, Vector3(1.0, 0, 1.1), "Look in the lid")
	ok("and not any more now", s._use_of(AIR + 2) == "" and s.props.has(AIR + 2))
	var pack: RefCounted = p.logistics.pack
	words = await stand_at(LISTENED + 1, Vector3(0.9, 0, 1.3))
	ok("his headset lies there", "Take his headset" in words, [words, here()])
	await press()
	await ticks(60)
	ok("once", s.step_at(11) == 2 and pack.count("headset") == 1 and not s.props[LISTENED + 1].visible, [s.steps, pack.count("headset")])
	await guarded(LISTENED + 2, Vector3(0.3, 0.1, 6.0), 4)
	var plot := LISTENED + 2
	words = await stand_at(plot, Vector3(0.2, 0, 2.0))
	ok("there is only grass, and it can be dug", "Dig" in words and not s.props[plot]._earth.visible, [words, here()])
	await press()
	ok("one spit", s.boards.has(plot) and s.props[plot]._dug == 1 and s.props[plot]._earth.visible, s.boards)
	Input.action_press("interact")
	for i in 600:
		await ticks(1)
		if s.step_at(11) == 3:
			break
	Input.action_release("interact")
	await ticks(60)
	ok("it is deep enough, and open", s.step_at(11) == 3 and not s.props[plot].get_node(^"Board").visible and s.props[plot]._dug == 6, [s.steps, s.props[plot]._dug])
	clear_all()
	await ticks(30)
	words = await stand_at(LISTENED + 3, Vector3(0.5, 0, 1.5))
	ok("he can be carried over", "carry him over" in words, [words, here()])
	var spot := Plan.at_of(LISTENED + 3) * Vector3(6.0, 0.1, 6.0)
	Rules.Held.raise(p, spot, 0, spot)
	await ticks(2)
	ok("but not with one of them this close", s._use_of(LISTENED + 3) == "not now")
	clear_all()
	await ticks(20)
	await aim_at(LISTENED + 3)
	await press()
	await ticks(20)
	ok("the screen goes dark first", s.veil.is_closing() and p.player.overlay_locked and s.props.has(AIR + 2) and not s.props[plot].get_node(^"Board").visible, [s.steps, s.veil._now])
	await ticks(75)
	ok("then it is done", s.step_at(11) == 4 and not s.props.has(AIR + 2) and not s.props.has(LISTENED) and s.props[plot].get_node(^"Board").visible, [s.steps, s.props.keys()])
	ok("and the player stands by him", here().distance_to(Plan.at_of(plot).origin) < 4.0, [here(), Plan.at_of(plot).origin])
	await ticks(260)
	ok("and has the world back", not s.veil.is_down() and not p.player.overlay_locked and s.veil._dark.color.a == 0.0)
	ok("no pin says where she is, but his line does", not Stories.News.knows(Stories._news_id(11)) and Stories.News.lines.has(Stories._news_id(11)))
	var line: Array = Stories.News.lines[Stories._news_id(11)][0]
	var trailer := Plan.at_of(LISTENED + 4).origin
	ok("which runs through the trailer", Geometry2D.get_closest_point_to_segment(Vector2(trailer.x, trailer.z), line[0], line[1]).distance_to(Vector2(trailer.x, trailer.z)) < 5.0, line)
	pack.take(pack.find("headset"))
	ok("without the headset there is the way back for it", s._aim_step(11) == 1)
	words = await stand_at(LISTENED + 1, Vector3(0.9, 0, 1.3))
	ok("where it lies again", "Take his headset" in words, [words, here()])
	await press()
	await ticks(60)
	words = await stand_at(LISTENED + 4, Vector3(0.1, 0, 1.6))
	ok("Ada is in the door, and can be given it", "Give Ada the headset" in words, [words, here()])
	ok("and says who she is", "listen_here" in s.voice.spoken, s.voice.spoken)
	await press()
	await ticks(90)
	ok("she has it", s.step_at(11) == 5 and pack.count("headset") == 0 and s.voice.spoken.back() == "listen_ada", [s.steps, s.voice.spoken])
	var at := LISTENED + 5
	words = await stand_at(at, Vector3(0.0, 0, 1.4))
	ok("the switches can be thrown", "Put it through" in words and s.props[at].panel.levers.size() == 4, [words, here()])
	s._report(at, 0)
	await ticks(20)
	ok("the wrong one first trips it", s.boards[at][2] == 1 and s.boards[at][0].is_empty(), s.boards)
	# As his book has it: the old man, the woman, the child, and then the farm.
	for number: String in ["42.0", "39.6", "27.2", "31.4"]:
		ok("%s is in his book" % number, number in Plan.LISTENING)
		s._report(at, Plan.step_of(at)["levers"].find(number))
		await ticks(12)
	ok("in his order they are through", s.boards[at][1] > 70.0, s.boards)
	await ticks(30)
	ok("she turns to the set", absf(s.props[LISTENED + 4].faces) > 3.0, s.props[LISTENED + 4].faces)
	var came := 0
	for i in 5400:
		p.player.health = 100.0
		if i % 60 == 0:
			put(Plan.at_of(at) * Vector3(0, 0.1, 1.6))
		came = maxi(came, s.rules.boards[at]["sent"].size() if s.rules.boards.has(at) else 0)
		await ticks(1)
		if s.is_done(11):
			break
	await ticks(90)
	ok("they came for the noise", came > 2, came)
	var heard := s.voice.spoken.slice(s.voice.spoken.find("listen_calls"))
	ok("all four answer, one after the other, and then she calls him", heard == ["listen_calls", "listen_brandt", "listen_ruth", "listen_child", "listen_june", "listen_end"], heard)
	ok("which ends it", s.is_done(11), s.steps)
	clear_all()
	ok("Ada stays on", s.props.has(LISTENED + 4) and s.props[LISTENED + 4]._folk.visible)
	await _paid()
