extends "res://tools/qa_open_world.gd"
## The gun range, the rooftop sprint and the rally ring, used in the real open world: real rounds
## at the steel, the lever, the board, and both courses from arch to arch.
## godot --headless --path godot res://scenes/qa/qa_mmo_activities.tscn -- --no-signin
## Add --part=range, sprint or rally to run one part of it.

const GunRange := preload("res://scripts/mmo_arenas/world_gun_range.gd")
const Upgrade := preload("res://scripts/world_activities/mmo_gun_range_upgrade.gd")
const TimeTrial := preload("res://scripts/mmo_arenas/world_time_trial.gd")

const FAST := 4  # Times real time. Each physics step stays as long as it is in the game.

var arenas: Node3D
var gun: GunRange
var extra: Upgrade


func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 60 * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = 8 * FAST
	seed(5)
	# Times somebody has really run are put back at the end.
	var kept := FileAccess.get_file_as_bytes(TimeTrial.SAVE)
	if FileAccess.file_exists(TimeTrial.SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	p.zone.atmosphere.day_length_seconds = 1.0e9
	quiet()
	arenas = p.get_node_or_null("MmoArenas")
	gun = arenas.gun_range
	extra = arenas.range_upgrade
	if _part("range"):
		await _check_way_in()
		await _check_steel()
		await _check_rail()
		await _check_board()
		await _check_lever()
	if _part("sprint"):
		await _check_sprint()
	if _part("rally"):
		await _check_rally()
	_check_cost()
	if kept.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TimeTrial.SAVE))
	else:
		FileAccess.open(TimeTrial.SAVE, FileAccess.WRITE).store_buffer(kept)
	print("%s  qa_mmo_activities  fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


## Nobody about to shoot at or be bitten by.
func quiet() -> void:
	clear_all()
	for i in p._packs.size():
		p._packs[i].rest = 99999.0
	for zombie: Node in p._zombies.values():
		p._retire(zombie)
	p._zombies.clear()
	p.player.health = 100.0


## A spot of the range or of a course, in the world's own metres.
func on(site: Node3D, local: Vector3) -> Vector3:
	return site.site + local.rotated(Vector3.UP, site.yaw)


func stand_in_bay(x := -2.0) -> void:
	put(on(gun, Vector3(x, 0.15, 1.6)))
	p.player.equip_weapon("m4")
	await ticks(40)
	quiet()


## One real round at a place, through the player's own trigger, camera and ballistics.
func shoot(at: Vector3, with := "m4") -> void:
	if p.player.weapon != with:
		p.player.equip_weapon(with)
	await ticks(1)
	aim(at)
	p.player._ensure_ammo(with)
	p.player._ammo[with]["mag"] = 5
	p.player._shoot(steady(with))
	# Far steel is still in the air after a couple of frames. Wait until the round lands.
	var waited := 0
	while p.player.rounds.count() > 0 and waited < 180:
		waited += 1
		await get_tree().physics_frame
	await get_tree().process_frame


## The gun without its spread, so that a miss here is the range's fault.
func steady(with: String) -> Dictionary:
	var spec := Weapons.spec(with).duplicate()
	spec["spread"] = 0.0
	return spec


func aim(at: Vector3) -> void:
	var camera: Camera3D = p.get_viewport().get_camera_3d()
	camera.look_at(at)


func _check_way_in() -> void:
	put(on(gun, Vector3(0, 0.1, 8.5)))
	await ticks(20)
	face(Vector3.FORWARD)
	Input.action_press("move_forward")
	var t := 0
	while gun.to_local(p.player.global_position).z > 1.6 and t < 400:
		t += 1
		await get_tree().physics_frame
	Input.action_release("move_forward")
	ok("the range can be walked into through its door", gun.to_local(p.player.global_position).z <= 1.6, gun.to_local(p.player.global_position))
	ok("that puts the shooter in the bay", extra.in_bay())
	var bench := INF
	for i: int in p.benches.bench_count():
		bench = minf(bench, p.benches.bench_at(i).distance_to(gun.site))
	ok("a working weapon bench stands beside the range", bench < 10.0, bench)


func _check_steel() -> void:
	ok("steel stands at 15, 35, 65 and 100 m", GunRange.DISTANCES == ([15.0, 35.0, 65.0, 100.0] as Array[float]) and gun.targets.size() == 4)
	await stand_in_bay()
	for i in gun.targets.size():
		var steel := gun.target_body(i)
		var hits_was := gun.hits
		# A carbine carries 66 m from the eye, so the two far ones are for a marksman rifle.
		await shoot(steel.global_position + Vector3(0, 0.1, 0), "m4" if i < 2 else "svch")
		ok("a real round knocks down the steel at %d m" % int(GunRange.DISTANCES[i]), not gun.target_up(i) and gun.hits == hits_was + 1, [gun.hits, extra.distance])
		await ticks(20)
		ok("it has swung back, and it rang", steel.get_node("Hinge").rotation.x < deg_to_rad(-70.0) and gun.targets[i]["voice"].stream != null, steel.get_node("Hinge").rotation_degrees.x)
		ok("the board reads its distance", absf(extra.distance - GunRange.DISTANCES[i]) < 6.0, extra.distance)
	await ticks(150)
	for i in gun.targets.size():
		ok("the steel at %d m has stood up again" % int(GunRange.DISTANCES[i]), gun.target_up(i) and absf(gun.target_body(i).get_node("Hinge").rotation.x) < 0.02 and not gun.targets[i]["shape"].disabled)


func _check_rail() -> void:
	var low := INF
	var high := -INF
	var jump := 0.0
	var was := extra.rail_body().position.x
	for i in int(60.0 * 4.0 * Upgrade.SPAN / Upgrade.SPEED * 1.1):
		await get_tree().physics_frame
		var x := extra.rail_body().position.x
		jump = maxf(jump, absf(x - was))
		was = x
		low = minf(low, x)
		high = maxf(high, x)
	ok("the rail target runs the whole track both ways", low < -0.95 * Upgrade.SPAN and high > 0.95 * Upgrade.SPAN, [low, high])
	ok("it glides, and never jumps", jump > 0.02 and jump < 0.12, jump)
	var rings := extra.rail_rings
	await shoot(extra.rail_body().global_position + Vector3(0, 0.1, 0))
	ok("a round on the runner rings", extra.rail_rings == rings + 1 and not extra.last_ding, extra.rail_rings)
	extra._ring(false)  # Again, to watch it from its first moment.
	rings += 1
	var rocked := 0.0
	var ran := extra.rail_body().position.x
	for i in 20:
		await ticks(1)
		rocked = minf(rocked, extra.rail_body().get_node("Hinge").rotation_degrees.x)
	ok("it rocks back and keeps running", rocked < -8.0 and absf(extra.rail_body().position.x - ran) > 0.2, rocked)
	await shoot(extra.rail_body().global_position + Vector3(0, 0.6, 0))
	ok("its head answers with the brighter ding", extra.rail_rings == rings + 2 and extra.last_ding, extra.rail_rings)


func _check_board() -> void:
	gun.reset_targets()
	extra.clear()
	ok("a cleared board shows nothing", extra.board_text() == "--\n--\n--\n--", extra.board_text())
	await stand_in_bay()
	await shoot(gun.target_body(0).global_position + Vector3(0, 0.1, 0))
	await shoot(gun.target_body(1).global_position + Vector3(0, 0.58, 0))
	ok("two hits make a streak of two, half of them heads", extra.streak == 2 and extra.headshot_share() == 50, [extra.streak, extra.heads, extra.hits])
	var spec := Weapons.spec("m4")
	ok("the damage rate counts the head double", extra.live and extra.dps > float(spec["damage"]) and extra.dps < 3.0 * float(spec["damage"]) / Weapons.cycle_time("m4") + 0.1, extra.dps)
	var rows := extra.board_text().split("\n")
	ok("the board shows distance, streak, heads and rate", rows.size() == 4 and rows[0].ends_with(" m") and rows[1] == "2" and rows[2] == "50%" and rows[3] == "%.1f" % extra.dps, rows)
	await shoot(gun.global_position + Vector3(0, 9, -60))
	ok("a miss ends the streak and nothing else", extra.streak == 0 and extra.hits == 2 and extra.shots == 3, [extra.streak, extra.hits, extra.shots])
	await ticks(150)
	ok("the rate is not live once the burst is over", not extra.live)
	# From one shell, whatever number of pellets lands is one hit.
	var steel := gun.target_body(0).global_position
	gun._on_net_shot(steel + Vector3(0, 0, 14), [steel, steel + Vector3(0.1, 0.1, 0), steel + Vector3(-0.1, 0, 0)])
	ok("the pellets of one shell count as one hit", extra.hits == 3 and extra.shots == 4, [extra.hits, extra.shots])
	put(on(gun, Vector3(0, 0.1, 30)))
	await ticks(10)
	var shots_was := extra.shots
	await shoot(gun.global_position + Vector3(20, 9, 0))
	ok("shots from outside the bay are not read out", extra.shots == shots_was, extra.shots)
	await ticks(int(60 * Upgrade.FORGET) + 10)
	ok("and the board clears itself after the shooter has gone", extra.shots == 0 and extra.board_text().begins_with("--"), extra.shots)


func _check_lever() -> void:
	await stand_in_bay(4.0)
	await shoot(gun.target_body(1).global_position)
	ok("a target is down before the lever", not gun.target_up(1) and extra.shots == 1, extra.shots)
	await turn_to(p.zone.to_global(extra.lever_at() + Vector3.UP * 0.95))
	await ticks(2)
	ok("the lever is offered at the firing line", arenas._offer_at("E").get("act", "") == "reset", arenas._offer_at("E"))
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await ticks(20)
	ok("pulling it stands the steel up and clears the board", gun.target_up(1) and extra.shots == 0 and gun.hits == 0, [gun.target_up(1), extra.shots, gun.hits])
	gun.start_drill()
	ok("it leaves a timed drill alone", extra.offer(here()).is_empty() and not extra.pull())
	gun.finish_drill()
	gun.reset_targets()


## Moves whoever runs the course in a straight line, a stride at a time.
func carry(who: Node3D, trial: TimeTrial, path: Array[Vector3], stride: float) -> void:
	for stop in path:
		var at: Vector3 = p.zone.to_local(who.global_position)
		var goal := on(trial, stop)
		while at.distance_to(goal) > 0.01:
			at = at.move_toward(goal, stride)
			who.global_position = p.zone.to_global(at)
			await get_tree().physics_frame
			await get_tree().process_frame
	# Whoever sits in a car is moved along by it a moment later.
	await ticks(8)


func _check_sprint() -> void:
	var trial: TimeTrial = arenas.parkour
	var hardware: int = p.trading.hardware
	var scrap: int = p.trading.scrap
	put(on(trial, Vector3(0, 0.2, 3)))
	await ticks(20)
	p.player.set_physics_process(false)
	ok("the sprint waits", trial.phase == TimeTrial.Phase.IDLE and trial.board_text().contains("BEST  --"), trial.board_text())
	# The wrong way through does nothing.
	await carry(p.player, trial, [Vector3(5, 0, 3), Vector3(5, 0, -3), Vector3(0, 0, -3), Vector3(0, 0, 3)], 0.2)
	ok("backwards through the arch starts nothing", trial.phase == TimeTrial.Phase.IDLE)
	await carry(p.player, trial, [Vector3(0, 0, -1)], 0.2)
	ok("running through the start arch starts the clock, with its chime", trial.phase == TimeTrial.Phase.LIVE and trial.last_cue == "course_go", [trial.phase, trial.last_cue])
	var feet: Array[Vector3] = []
	for i in trial.gates.size():
		feet.append(trial.gates[i] + (Vector3.DOWN * 1.2 if trial.halves[i] == 0.0 else trial.ways[i]))
	await carry(p.player, trial, [feet[4]], 0.6)
	ok("a waypoint can not be skipped", trial.next_gate == 0, trial.next_gate)
	await carry(p.player, trial, [Vector3(5, 0, 3), Vector3(0, 0, 3), Vector3(0, 0, -1)], 0.6)
	ok("the arch starts it afresh", trial.phase == TimeTrial.Phase.LIVE and trial.clock < 0.5, trial.clock)
	for i in feet.size():
		if i == feet.size() - 1:
			await carry(p.player, trial, [Vector3(14, 0, -7)], 0.3)
		await carry(p.player, trial, [feet[i]], 0.3)
		ok("waypoint %d is taken" % (i + 1), trial.splits.size() == i + 1, trial.splits.size())
	ok("the finish arch logs the time", trial.phase == TimeTrial.Phase.DONE and trial.best > 0.0 and is_equal_approx(trial.best, trial.last_time), trial.best)
	ok("the board at the finish shows it", trial.board_text().contains("BEST  " + trial._clock_text(trial.best)), trial.board_text())
	await ticks(4)
	ok("it pays once", p.trading.hardware == hardware + trial.last_hardware and p.trading.scrap == scrap + trial.last_scrap and trial.last_hardware + trial.last_scrap > 0, [p.trading.hardware - hardware, p.trading.scrap - scrap])
	_check_saved(trial)
	p.player.set_physics_process(true)


func _check_saved(trial: TimeTrial) -> void:
	var again := TimeTrial.new()
	again.setup(trial.kind, trial.site, trial.yaw, null)
	ok("the best time and its splits are kept", is_equal_approx(again.best, trial.best) and again.best_splits.size() == trial.gates.size(), again.best)
	again.free()


func _check_rally() -> void:
	var trial: TimeTrial = arenas.highway
	var start := trial.start_at
	put(on(trial, start - trial.start_way * 12.0) + Vector3.UP * 0.2)
	await ticks(20)
	quiet()
	p.player.set_physics_process(false)
	await carry(p.player, trial, [start + trial.start_way * 3.0], 0.4)
	ok("walking through the rally arch starts nothing", trial.phase == TimeTrial.Phase.IDLE)
	p.player.set_physics_process(true)
	var car: Node3D = p.buggies["desert_hangar"]
	put(on(trial, start - trial.start_way * 14.0) + Vector3.UP * 0.4)
	car.global_position = p.player.global_position
	car.process_mode = Node.PROCESS_MODE_INHERIT
	await ticks(5)
	ok("the player takes the wheel of a real car", car.enter_seat(p.player, 0) and arenas._riding(), car.local_seat())
	ok("a driver has no gun seat, and still counts as riding", p.player.ride_vehicle == null)
	await _lap(car, trial)
	ok("the lap is logged at the arch it began at", trial.phase == TimeTrial.Phase.DONE and trial.best > 0.0, [trial.phase, trial.best])
	ok("the rally board shows the best time", trial.board_text().contains("BEST  " + trial._clock_text(trial.best)), trial.board_text())
	_check_saved(trial)
	var best := trial.best
	trial.best_splits.fill(1000.0)
	await _lap(car, trial, true)
	ok("a second lap keeps the faster time", trial.phase == TimeTrial.Phase.DONE and is_equal_approx(trial.best, minf(best, trial.last_time)), [best, trial.last_time])
	# Off into the desert, and the clock is not left running.
	await carry(car, trial, [start - trial.start_way * 6.0, start + trial.start_way * 3.0], 3.0)
	ok("it starts again", trial.phase == TimeTrial.Phase.LIVE)
	trial.clock = 1000.0
	await ticks(3)
	ok("a run nobody finishes is given up", trial.phase == TimeTrial.Phase.IDLE, trial.phase)


func _lap(car: Node3D, trial: TimeTrial, paced := false) -> void:
	await carry(car, trial, [trial.start_at - trial.start_way * 8.0 + Vector3.UP * 0.5, trial.start_at + trial.start_way * 4.0 + Vector3.UP * 0.5], 2.0)
	ok("driving through the arch starts the lap", trial.phase == TimeTrial.Phase.LIVE and trial.last_cue == "course_go", trial.last_cue)
	for i in trial.gates.size():
		var up := Vector3.UP * 0.6
		await carry(car, trial, [trial.gates[i] - trial.ways[i] * 9.0 + up, trial.gates[i] + trial.ways[i] * 5.0 + up], 5.0)
		var chime := "medal" if i == trial.gates.size() - 1 else ("course_ahead" if paced else "course_gate")
		ok("arch %d takes a split with a chime" % (i + 1), trial.splits.size() == i + 1 and (trial.last_cue.begins_with(chime) or trial.last_cue == "course_finish"), [trial.splits.size(), trial.last_cue])


func _check_cost() -> void:
	for site: Node3D in [gun, arenas.parkour, arenas.highway]:
		var drawn := 0
		var casts := 0
		for piece: GeometryInstance3D in site.find_children("*", "GeometryInstance3D", true, false):
			if piece.visible and piece.layers != 0:
				drawn += 1
				casts += int(piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and piece is MeshInstance3D)
		var lamps := site.find_children("*", "Light3D", true, false).size()
		ok("%s is cheap to draw" % site.name, drawn <= 60 and casts <= 20 and lamps == 0, [drawn, casts, lamps])
