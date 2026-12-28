extends "res://tools/qa_matches_play.gd"
## Frame rate of a duel in the open and of a full match in The Pit, with up to seven others who
## run about. It needs a real graphics card and a window, and saves nothing of the player's.
##
##   godot --path godot --resolution 1920x1080 res://tools/qa_pit_fps.tscn -- --no-signin
##
## --people=2 for a match of two, --part=pit to leave out the duel.

var LOOK := 4.0  # Seconds at each place.

var others: Array[Friend] = []
var _phase_of := 0.0
var _people := 8


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	Book.path = RIVALS
	Net.set_process(false)
	Net.connected = true
	Net.local_id = 1
	Net.peers = {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--people="):
			_people = clampi(int(arg.trim_prefix("--people=")), 2, 8)
	for id in range(2, _people + 1):
		Net.peers[id] = true
	await _start()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	p._become_keeper()
	for id in range(2, _people + 1):
		var one := Friend.new()
		one.id = id
		one.play = p
		one.say({"do": "hello"})
		others.append(one)
	friend = others[0]
	m = p.matches
	print("graphics: ", RenderingServer.get_video_adapter_name(), " at ", get_viewport().get_visible_rect().size)
	if _wanted("duel"):
		await _measure_duel()
	if _wanted("pit"):
		await _measure_pit()
	friend = null
	others.clear()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("PIT-FPS done")
	get_tree().quit()


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		_phase_of += 1.0 / 60.0
		for one in others:
			one.tick(i)


func _measure(what: String, turn := 0.0, moves := false) -> void:
	await ticks(60)
	var times: Array[float] = []
	var ends := Time.get_ticks_usec() + int(LOOK * 1e6)
	var last := Time.get_ticks_usec()
	var i := 0
	while last < ends:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		i += 1
		_phase_of += times[-1] / 1000.0
		if turn != 0.0:
			p.player.camera_rig.yaw += turn * times[-1] / 1000.0
			p.player.look_yaw = p.player.camera_rig.yaw
		if moves:
			_run_about()
		if i % 3 == 0:
			for one in others:
				one.tick(0)
	times.sort()
	var sum: float = times.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	print("PIT-FPS  %-34s  average %4d   worst 1%% %4d   longest frame %.1f ms   draws %d" % [what, roundi(1000.0 * times.size() / sum), roundi(1000.0 / times[int(times.size() * 0.99) - 1]), times[-1], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _run_about() -> void:
	for k in others.size():
		var turn := _phase_of * 0.6 + TAU * k / others.size()
		var way := Vector3(-sin(turn) * 8.0, 0.0, cos(turn) * 5.0) * 0.6
		others[k].at = Site.middle() + Vector3(cos(turn) * 8.0, 0.05, -0.8 + sin(turn) * 5.0)
		others[k].speed = way.length()
		others[k].faces = atan2(-way.x, -way.z)


func _measure_duel() -> void:
	var spot := _surface()
	place(spot + Vector3.UP * 0.1)
	friend.at = spot + Vector3(0, 0, -2.0)
	face(Vector3.FORWARD)
	await ticks(80)
	await _measure("open ground, no duel", 1.0)
	face(Vector3.FORWARD)
	await ticks(10)
	await key(KEY_E)
	await wait_for(func() -> bool: return friend.sees_ask())
	friend.say({"do": "answer", "ok": true})
	await wait_for(func() -> bool: return not mine().is_empty() and mine()["phase"] == Phase.LIVE)
	if mine().is_empty():
		print("PIT-FPS  the duel did not begin")
		return
	friend.at = them()["mark"]
	await _measure("duel in its ring", 1.0)
	Input.action_press("attack")
	await _measure("duel, firing", 0.0)
	Input.action_release("attack")
	m._ask({"do": "leave"})
	await wait_for(func() -> bool: return not p.player.in_match)
	await wait_for(func() -> bool: return m._state["bouts"].is_empty(), 12.0)


func _measure_pit() -> void:
	place(Site.middle() + Vector3(0.0, 0.2, 24.0))
	for k in others.size():
		others[k].at = Site.middle() + Vector3(-6.0 + 2.0 * k, 0.05, 11.0)
	face(Vector3.FORWARD)
	await ticks(120)
	await _measure("outside The Pit")
	place(Site.middle() + Vector3(Site.BOARD.x, 0.2, 10.4))
	await ticks(90)
	await _measure("at the ringside board")
	m.ask_board("join")
	await ticks(20)
	for one in others:
		one.say({"do": "join"})
	await ticks(20)
	for more: Dictionary in [{"game": Games.Game.FREE}, {"guns": 1}]:
		m.ask_board("set", more)
		await ticks(20)
	m.ask_board("start")
	await wait_for(func() -> bool: return not mine().is_empty() and mine()["phase"] == Phase.LIVE)
	if mine().is_empty():
		print("PIT-FPS  the match did not begin")
		return
	print("PIT-FPS  fighters on the floor: ", mine()["who"].size())
	face(Site.middle() - here())
	await _measure("%d fighters, looking at the floor" % _people, 0.0, true)
	await _measure("%d fighters, turning round" % _people, 1.0, true)
	face(Site.middle() - here())
	Input.action_press("attack")
	await _measure("%d fighters, firing" % _people, 0.0, true)
	Input.action_release("attack")
