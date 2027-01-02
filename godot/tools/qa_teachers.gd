extends "res://tools/qa_open_world.gd"
## People who teach: who knows what, asking, the work they want first, being shown it, walking off
## in the middle, the skill screen, and saves. With the ranch family and with two at a base.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_teachers.tscn -- --no-signin [--only=who|ranch|base|saves] [--shots=<folder>]

const Teachers := preload("res://scripts/progression/teachers.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Standing := preload("res://scripts/settlements/standing.gd")
const Life := preload("res://scripts/settlements/group_life.gd")
const BaseSave := preload("res://scripts/player_bases/player_base_save.gd")
const FolkSave := preload("res://scripts/survivors/survivors_save.gd")
const Facts := preload("res://scripts/progression/skill_branches.gd")
const SAVE := "user://qa_teachers.json"

var skills: SkillTrees
var shots := ""


func _ready() -> void:
	Engine.max_fps = 0
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	if shots != "":
		RenderingServer.render_loop_enabled = false  # Needs --fixed-fps.
	SkillTrees.save_override = SAVE
	Standing.path = "user://qa_teachers_standing.json"
	BaseSave.path = "user://qa_teachers_base.json"
	FolkSave.path = "user://qa_teachers_folk.json"
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(50)
	clear_all()
	skills = p.skill_trees
	p.zone.atmosphere.set_time_of_day(14.0)
	for part: Array in [["who", _who], ["ranch", _ranch], ["base", _base], ["saves", _saves]]:
		if only in ["", part[0]]:
			await part[1].call()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	for path: String in [SAVE, Standing.path, BaseSave.path, FolkSave.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Standing.read_again()


func _picture(title: String) -> void:
	if shots == "":
		return
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(title + ".png"))
	RenderingServer.render_loop_enabled = false
	await ticks(10)


func _press() -> void:
	await get_tree().process_frame
	Input.action_press("interact")
	await ticks(3)
	Input.action_release("interact")
	await ticks(3)


func _someone(past: String) -> int:
	for n in range(1, 2000):
		if People.of(n)["past"] == past:
			return n
	return 0


func _who() -> void:
	var taught := {}
	var bad := []
	for trade: int in People.PASTS:
		for past: String in People.PASTS[trade]:
			var id: String = Teachers.PASTS.get(past, "")
			taught[id] = true
			if not Teachers.LESSONS.has(id) or Teachers.taught_by(_someone(past)) != id:
				bad.append(past)
	for who: int in Teachers.NAMED:
		if not People.NAMED.has(who) or not Teachers.LESSONS.has(Teachers.NAMED[who][0]):
			bad.append(who)
	for group: Dictionary in Town.GROUPS:
		for who: int in group["people"]:
			if Teachers.taught_by(who) == "":
				bad.append(who)
	ok("everybody knows something to teach", bad.is_empty(), bad)
	ok("every last skill has somebody who teaches it", Facts.LESSONS.keys().all(func(id: String) -> bool: return taught.has(id)) and taught.size() == Facts.LESSONS.size(), taught.keys())
	ok("and asks for something that counts", Teachers.LESSONS.values().all(func(row: Dictionary) -> bool: return SkillTrees.DEEDS.has(row["deed"]) and (row["shows"] as Array).size() == 3))


func _ranch() -> void:
	var homes: Node3D = p.settlements
	var teachers: Teachers = skills.teachers
	if p.player.weapon != "":
		p.player._set_weapon("")
	homes.rules.rows[0]["rest"] = 1e9
	put(Town.frame_of(0) * Vector3(2.6, 0, 3.6) + Vector3.UP * 0.15)
	await ticks(420)
	var life: Life = homes.lives.get(0)
	var june: Life.Person = life.people[0]
	await turn_to(june.folk.global_position + Vector3.UP * 1.3)
	await look_for("June")
	ok("a stranger is taught nothing", "Talk to June" in homes.offered(), homes.offered())
	ok("nor told of her before they have met", "security" in teachers.way_to("hard_shove"), teachers.way_to("hard_shove"))
	Standing.set_flag(&"ranch", "met")
	ok("then the screen says when she will", "June Hale" in teachers.way_to("hard_shove") and "once they know you" in teachers.way_to("hard_shove"), teachers.way_to("hard_shove"))
	Standing.did(&"ranch", &"stood", 20.0)
	await ticks(5)
	ok("who they know can ask", "Ask June Hale to Teach You" in homes.offered(), homes.offered())
	await _picture("ask")
	await _press()
	ok("she says what she wants first", june.folk.said == Teachers.NAMED[900002][1] and skills.homework.get("hard_shove") == [900002, 0.0], [june.folk.said, skills.homework])
	await ticks(60)
	await _picture("asked")
	await ticks(320)
	ok("and then it goes up as a note", "June Hale" in str(p.skill_panel._saying), p.skill_panel._saying)
	for i in 14:
		SkillTrees.practise("hand_kill")
	SkillTrees.practise("gun_kill")
	ok("only what she asked for counts", "14 of 15" in teachers.so_far("hard_shove"), teachers.so_far("hard_shove"))
	await ticks(5)
	var heard := {}
	for i in 4:
		heard[homes.offered()] = true
		await _press()
	ok("until then there is only talk", heard.keys().all(func(what: String) -> bool: return "Talk to June" in what), heard.keys())
	SkillTrees.practise("hand_kill")
	await ticks(5)
	ok("then she will show it", "Learn From June Hale" in homes.offered(), homes.offered())
	await _press()
	ok("she has begun", teachers.is_with(june.folk) and june.folk.said == Teachers.LESSONS["hard_shove"]["shows"][0], june.folk.said)
	await ticks(200)
	await turn_to(june.folk.global_position + Vector3.UP * 1.3)
	ok("the prompt says to stay", "Showing You" in homes.offered() and homes.prompt.share > 0.1, [homes.offered(), homes.prompt.share])
	await _picture("shown")
	put(Town.frame_of(0) * Vector3(-1.2, 0, 11.0) + Vector3.UP * 0.15)
	await ticks(5)
	ok("whoever walks off has learned nothing", teachers.folk == null and "hard_shove" not in skills.lessons and teachers.is_done("hard_shove"))
	put(Town.frame_of(0) * Vector3(2.6, 0, 3.6) + Vector3.UP * 0.15)
	await ticks(60)
	await turn_to(june.folk.global_position + Vector3.UP * 1.3)
	await look_for("Learn From June")
	await _press()
	await ticks(60 * 18)
	ok("but can start again and hear all of it", "hard_shove" in skills.lessons and not skills.homework.has("hard_shove"), skills.lessons)
	ok("the skill itself takes practice as well", not skills.has_perk("hard_shove"))
	skills.practice["brawling"] = 430.0
	skills._grow("brawling")
	skills.pick("duelist")
	ok("and comes with it", skills.has_perk("hard_shove"), skills.unlocked)
	ok("nobody teaches what is known", teachers.offer(900002).is_empty())


func _base() -> void:
	var folk: Node3D = p.survivors
	var bases: Node3D = p.player_bases
	var teachers: Teachers = skills.teachers
	var at := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70), Vector3(120, 0, -40)]:
		if bases.valid_surface(guess)["ok"]:
			at = guess
			break
	put(at + Vector3(0, 0.2, 3.4))
	await ticks(30)
	ok("a base", bases.plant_core(at), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	for row: Array in [["walls", -1], ["generator", 1], ["home", 8], ["bunkhouse", 10]]:
		bases._set_station(row[0], row[1], 2)
	var soldier := _someone("served two tours")
	bases.folk = [[soldier, 5, 100.0, 100.0]]
	bases._raise()
	await ticks(240)
	var life: Node3D = folk.lives.values()[0]
	var each: Object = life.people[soldier]
	ok("the screen knows who lives here", People.of(soldier)["name"] in teachers.way_to("one_breath"), teachers.way_to("one_breath"))
	each.chats = 1e9  # Stands still for the test.
	put(p.zone.to_local(each.folk.global_position) + Vector3(0, 0.2, 1.4))
	await ticks(20)
	await turn_to(each.folk.global_position + Vector3.UP * 1.3)
	await look_for("Ask")
	ok("who lives at a base can be asked", "to Teach You" in folk.offered(), folk.offered())
	await _press()
	ok("and wants to see something first", skills.homework.has("one_breath") and each.folk.said == Teachers.LESSONS["one_breath"]["asks"], each.folk.said)
	for i in 10:
		SkillTrees.practise("head_kill")
	await ticks(5)
	ok("then shows it", "Learn From" in folk.offered(), folk.offered())
	await _press()
	ok("begins", teachers.is_with(each.folk))
	each.chats = 1e9
	bases.embattled = true  # For this one look at it: the base itself sees no fight.
	teachers._process(0.01)
	ok("not in the middle of an attack", teachers.folk == null)
	bases.embattled = false
	await ticks(10)
	await look_for("Learn From")
	await _press()
	await ticks(60 * 18)
	ok("and the lesson is learned", "one_breath" in skills.lessons, skills.lessons)


func _saves() -> void:
	skills.wipe()
	skills.take_homework("limp_home", 900004)
	SkillTrees.practise("mend", 75.0)
	ok("wrecks count by how much was repaired", "50%" in skills.teachers.so_far("limp_home"), skills.teachers.so_far("limp_home"))
	skills.save()
	await ticks(10)
	skills.reload()
	ok("what was asked is still there the next time", skills.homework.get("limp_home") == [900004, 75.0], skills.homework)
	for odd: Variant in [{"limp_home": [5, "x"]}, {"limp_home": [900003, 1.0]}, {"nope": [1, 1]}, 7, {"limp_home": [900004, NAN]}]:
		skills._blank()
		skills._read({"v": 2, "homework": odd})
		ok("nonsense is thrown away", skills.homework.is_empty() or is_finite(skills.homework["limp_home"][1]), odd)
	skills._blank()
	skills._read({"v": 2, "unlocked": ["steady_ads"], "practice": {"shooting": 50.0}})
	ok("a save from before has nothing asked", skills.homework.is_empty() and skills.has_perk("steady_ads"))
	skills._read({"v": 2, "unlocked": [], "practice": {"mechanic": 440.0, "brawling": 500.0}, "homework": {"limp_home": [900004, 150.0], "hard_shove": [900002, 4.0]}})
	p.skill_panel.show_skills()
	for id: String in ["limp_home", "hard_shove", "last_stand", "fine_tuning"]:
		p.skill_panel._spots[id].grab_focus()
		await ticks(90)
		print("    ", p.skill_panel._skill_words(id)["how"])
		await _picture("screen_" + id)
	p.skill_panel.close()
