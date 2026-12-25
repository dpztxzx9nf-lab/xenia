extends Node
## Plays the walkable Gun Range without a screen and checks what it reports:
## godot --headless --path godot res://tools/qa_gun_range.tscn -- --no-signin

const RANGE := "res://scenes/gun_range.tscn"
const EYE := 1.65
const RUNNER := preload("res://scripts/range_runner.gd")
const GONG := preload("res://scripts/range_gong.gd")
const PAPER := preload("res://scripts/range_paper.gd")
const POPUP := preload("res://scripts/range_popup.gd")
const DRILL := preload("res://scripts/gun_range_drill.gd")
const DRILL_BESTS := "user://qa_gun_range_bests.cfg"

var bad := 0
var range_node: Node3D
var player: CharacterBody3D


func _ready() -> void:
	Boot.range_mode = "free"
	range_node = load(RANGE).instantiate()
	add_child(range_node)
	player = range_node.player
	await _ticks(3)
	_access()
	_sight_lines()
	await _rack()
	await _rail()
	await _long_lane()
	await _rates()
	await _real_shot()
	await _papers()
	await _pop_ups()
	await _stats()
	await _wall()
	await _drill()
	await _marks()
	await _other_modes()
	print("QA gun range: ", "PASS" if bad == 0 else "%d FAILED" % bad)
	get_tree().quit(int(bad > 0))


func _check(good: bool, what: String) -> void:
	print("  ok    " if good else "  FAIL  ", what)
	bad += int(not good)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _stand(bay: int, x := 0.0, z := 0.9) -> Vector3:
	player.global_position = Vector3(range_node._free_bay_x(bay) + x, Boot.PLANET_RADIUS + 0.02, z)
	player.velocity = Vector3.ZERO
	return player.global_position + Vector3.UP * EYE


## One shot from the eye at a point, through the range's own trace.
func _fire(at: Vector3) -> Dictionary:
	var from := player.global_position + Vector3.UP * EYE
	var gun := Weapons.spec(player.weapon)
	return range_node._trace_practice_shot(from, from.direction_to(at), float(gun["range"]), float(gun["damage"]))


func _access() -> void:
	var offered: Array = []
	for i in range_node._picker.item_count:
		offered.append(range_node._picker.get_item_metadata(i))
	_check(offered == Array(Weapons.ORDER), "the loadout offers all %d weapons" % (Weapons.ORDER.size() - 1))
	for kind in Weapons.ORDER:
		player.equip_weapon(kind)
		if player.weapon != kind:
			_check(false, "equips " + kind)
	player.equip_weapon("m4")
	player.global_position = Vector3(-4.4, Boot.PLANET_RADIUS + 0.02, 4.4)
	_check(range_node._near_gunsmith(), "the Gunsmith bench is in reach")
	# A body walks from the concourse out into every lane, past the benches on both sides.
	var body := CapsuleShape3D.new()
	body.radius = 0.38
	body.height = 1.75
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.exclude = [player.get_rid()]
	query.collision_mask = 1
	for bay in 5:
		for x: float in [-1.4, 0.0, 1.4]:
			query.transform.origin = Vector3(range_node._free_bay_x(bay) + x, Boot.PLANET_RADIUS + 0.93, 6.0)
			query.motion = Vector3(0, 0, -10.0)
			var free := player.get_world_3d().direct_space_state.cast_motion(query)
			if free[0] < 1.0:
				_check(false, "bay %d is open at x %.1f" % [bay + 1, x])
	_check(true, "every bay entrance was walked")


func _sight_lines() -> void:
	player.equip_weapon("cal50")
	var hidden := 0
	var seen := 0
	for node in get_tree().get_nodes_in_group("range_targets"):
		var target := node as Node3D
		_stand(clampi(roundi(target.global_position.x / 18.0) + 2, 0, 4))
		var from := player.global_position + Vector3.UP * EYE
		var query := PhysicsRayQueryParameters3D.create(from, from + (target.global_position - from) * 1.02, 2)
		var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
		seen += 1
		# Only the runners on rails may pass behind something.
		if hit.get("collider") != target and target.get_script() != RUNNER:
			hidden += 1
			print("        hidden: ", target, " ", target.global_position - Vector3.UP * Boot.PLANET_RADIUS)
	_check(hidden == 0 and seen > 30, "%d targets, each fixed one in clear view from its bay" % seen)


func _rack() -> void:
	player.equip_weapon("m4")
	for bay: int in [0, 2]:
		var rack = range_node._racks[0 if bay == 0 else 1]
		var board = range_node._boards[bay]
		_stand(bay)
		_fire(rack.plates[0].global_position)
		await _ticks(18)
		_check(rack.plates[0].is_down and rack.plates[0].collision_layer == 0, "bay %d: a hit plate goes down" % (bay + 1))
		_check(not rack.plates[1].is_down, "its neighbour stays up")
		await _ticks(20)
		_check(rack.plates[0]._hinge.rotation.x < -1.3, "it lies back on its hinge")
		_fire(rack.button.global_position)
		await _ticks(50)
		_check(not rack.plates[0].is_down and rack.plates[0].collision_layer == 2, "the paddle stands it up again")
		for plate in rack.plates:
			_fire(plate.global_position)
			await _ticks(12)
		_check(rack._down == 6, "all six are down")
		_check(board._rack_text.text.begins_with("CLEAR 1.00 s   SPLIT 0.20"), "five gaps of 12 ticks read: " + board._rack_text.text)
		await _ticks(180)
		var up := 0
		for plate in rack.plates:
			up += int(plate.collision_layer == 2 and plate.is_in_group("range_targets"))
		_check(up == 6 and rack._down == 0, "the rack resets itself")
		_check(board._rack_text.text.begins_with("RACK READY   BEST 1.00"), "the best run is kept")


func _rail() -> void:
	player.equip_weapon("m4")
	_stand(2)
	var rail = range_node._rails[0]  # The first one built is in bay 3.
	var top := 0.0
	var far := 0.0
	var jerk := 0.0
	var last := 0.0
	for i in 1200:
		var step: float = (rail.place_at((i + 1) / 60.0) - rail.place_at(i / 60.0)) * 60.0
		top = maxf(top, absf(step))
		far = maxf(far, absf(rail.place_at(i / 60.0)))
		if i > 0:
			jerk = maxf(jerk, absf(step - last))
		last = step
	_check(far <= rail.span + 0.001 and top < rail.speed * 1.3 and jerk < 1.0, "the rail is smooth: %.2f m/s at most, %.2f m/s per tick" % [top, jerk])
	var board = range_node._boards[2]
	await _ticks(2)
	_fire(rail.runner.global_position + Vector3(0, 0.62, 0))
	_check(board.zone == "HEADSHOT" and is_equal_approx(board.damage, 0.95 * 2.0), "a head reads HEADSHOT for %.2f" % board.damage)
	await _ticks(2)
	_fire(rail.runner.global_position + Vector3(0, -0.2, 0))
	_check(board.zone == "BODY" and is_equal_approx(board.damage, 0.95), "a body reads BODY for %.2f" % board.damage)
	_check(absf(board.distance - 21.0) < 1.5, "at %.1f m" % board.distance)
	range_node._shot_total = 0.0
	range_node._shot_head = false


func _long_lane() -> void:
	_stand(4)
	var gongs: Array = []
	for node in get_tree().get_nodes_in_group("range_targets"):
		if node is GONG:
			gongs.append(node)
	gongs.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.z > b.position.z)
	player.equip_weapon("m4")
	_check(not _fire(gongs[0].global_position)["hit"], "the M4 falls short of 100 m")
	player.equip_weapon("bolt")
	_check(_fire(gongs[0].global_position)["hit"], "the bolt action reaches 100 m")
	await _ticks(2)
	_check(not _fire(gongs[1].global_position)["hit"], "but not 180 m")
	player.equip_weapon("cal50")
	_check(_fire(gongs[1].global_position)["hit"], "the .50 CAL rings the 180 m gong")
	await _ticks(8)
	_check(gongs[1]._pivot.rotation.x < -0.05, "the gong swings away")
	_check(absf(range_node._boards[4].distance - 180.9) < 0.5, "the board reads %s" % range_node._boards[4]._distance_text.text)
	await _ticks(600)
	_check(gongs[1]._pivot.rotation.x == 0.0 and not gongs[1].is_physics_processing(), "and settles to rest")


func _rates() -> void:
	_stand(2)
	var plate: Vector3 = Vector3(-5.6, 1.5 + Boot.PLANET_RADIUS, -6.5)
	var board = range_node._boards[2]
	player.equip_weapon("glock")
	for i in 5:
		_fire(plate)
		await _ticks(9)
	_check(absf(board.dps - 0.62 / 0.15) < 0.1, "five Glock hits at full rate read %.2f damage a second" % board.dps)
	player.equip_weapon("mossberg")
	await _ticks(130)
	for i in 8:
		_fire(plate)
	var away := (player.global_position + Vector3.UP * EYE).distance_to(plate)
	var worth := 8.0 * 0.52 * lerpf(1.0, 0.18, (away - 8.0) / 12.0)
	_check(absf(board.damage - worth) < 0.03, "eight pellets at %.1f m read as one shot of %.2f" % [away, board.damage])
	range_node._shot_total = 0.0
	range_node._shot_head = false


## The trigger, the player's own aim, the crosshair number and the board, end to end.
func _real_shot() -> void:
	_stand(2)
	player.equip_weapon("m4")
	var shown: Array = []
	player.hit_damage.connect(func(amount: float, _tint: Color) -> void: shown.append(amount))
	Boot.map_open = false
	var rig = player.camera_rig
	rig.yaw = 0.0
	rig.pitch = -0.02
	await _ticks(60)
	var before: int = player.shots_fired
	var camera: Camera3D = get_viewport().get_camera_3d()
	# Move the shooter until the crosshair rests on a near plate.
	var goal := Vector3(-5.6, 1.5 + Boot.PLANET_RADIUS, -6.5)
	for i in 30:
		var way := camera.global_position.direction_to(goal)
		var now := -camera.global_basis.z
		rig.yaw += atan2(now.x, -now.z) - atan2(way.x, -way.z)
		rig.pitch += asin(way.y) - asin(now.y)
		await _ticks(2)
	Input.action_press("attack")
	await _ticks(30)
	Input.action_release("attack")
	await _ticks(2)
	_check(player.shots_fired > before + 3, "holding fire shoots: %d rounds" % (player.shots_fired - before))
	_check(shown.size() > 2, "%d of them land on the plate" % shown.size())
	_check(range_node._boards[2]._weapon == "m4" and is_equal_approx(range_node._boards[2].damage, 0.95), "and the board follows")


func _all(kind: Script) -> Array:
	return get_tree().get_nodes_in_group("range_targets").filter(func(node: Node) -> bool: return node.get_script() == kind)


func _bay_of(target: Node3D) -> int:
	return clampi(roundi(target.global_position.x / 18.0) + 2, 0, 4)


func _clear_shot() -> void:
	range_node._shot_total = 0.0
	range_node._shot_head = false


func _papers() -> void:
	player.equip_weapon("cal50")
	var papers := _all(PAPER)
	_check(papers.size() == 11, "%d paper silhouettes stand in the bays" % papers.size())
	var wrong := 0
	for paper: Node3D in papers:
		var bay := _bay_of(paper)
		var board = range_node._boards[bay]
		_stand(bay)
		for part: Array in [[0.65, "HEADSHOT", 2.0], [0.12, "BULLSEYE", 1.0], [-0.30, "BODY", 1.0]]:
			await _ticks(1)
			_fire(paper.global_position + Vector3(0, part[0], 0))
			if board.zone != part[1] or not is_equal_approx(board.damage, 4.6 * part[2]) or board._badge.visible != (part[1] == "HEADSHOT"):
				wrong += 1
				print("        ", part[1], " read ", board.zone, " ", board.damage, " at ", paper.position)
	_check(wrong == 0, "each reads head, bullseye and body, and only a head lights the badge")
	_clear_shot()


func _pop_ups() -> void:
	player.equip_weapon("cal50")
	var steel := _all(POPUP)
	_check(steel.size() == 8, "%d pop-ups stand outside the drill" % steel.size())
	var fell := 0
	for popup: Node3D in steel:
		_stand(_bay_of(popup))
		_fire(popup.global_position)
		fell += int(not popup.is_up and popup.collision_layer == 0 and not popup.is_in_group("range_targets"))
	_check(fell == steel.size(), "every one goes down to a hit")
	await _ticks(30)
	_check(steel[0]._hinge.rotation.x < -1.4, "and lies flat behind its shield")
	await _ticks(100)
	var up := 0
	for popup: Node3D in steel:
		up += int(popup.is_up and popup.collision_layer == 2 and is_zero_approx(popup._hinge.rotation.x))
	_check(up == steel.size(), "then they all stand back up")
	_clear_shot()


func _press(action: String) -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _stats() -> void:
	player.equip_weapon("m4")
	player.resupply_practice_ammo()
	_stand(0)
	await _ticks(2)
	var board = range_node._boards[0]
	board.reset()
	var plate := Vector3(-40.0, 1.5 + Boot.PLANET_RADIUS, -4.8)
	for i in 4:
		if i < 3:
			_fire(plate)
		player.shots_fired += 1
		await _ticks(3)
	_check(board.hits == 3 and board.shots == 4 and board._accuracy_text.text == "75%", "three hits from four shots read " + board._accuracy_text.text)
	_check(is_equal_approx(board.total, 0.95 * 3.0), "for %.2f damage in all" % board.total)
	_check(absf(board.ttk - 3.0 * 60.0 / 800.0) < 0.001, "four M4 body shots kill in %.3f s" % board.ttk)
	_fire(range_node.to_global(Vector3(-36.0, Boot.PLANET_RADIUS, 0) + range_node.YARD.BOARD_RESET))
	player.shots_fired += 1
	await _ticks(2)
	_check(board.hits == 0 and board.shots == 0 and board._total_text.text == "--", "shooting the paddle clears the board, and is no miss")
	# The reload key only clears the board when there is nothing to reload.
	_fire(plate)
	player._ammo["m4"]["mag"] = 12
	_press("reload")
	await _ticks(2)
	_check(player._reloading and board.hits == 1, "reload with a part magazine reloads and keeps the numbers")
	await _ticks(ceili(player.reload_time() * 60.0) + 10)
	_check(not player._reloading and player._mag() == 30 and board.hits == 1, "and the reload finishes")
	_press("reload")
	await _ticks(2)
	_check(not player._reloading and board.hits == 0, "with a full one it clears the board")
	_clear_shot()


func _wall() -> void:
	var wall = range_node._weapon_wall
	var hung: Array = wall.kinds.duplicate()
	var offered: Array = Array(Weapons.ORDER).filter(func(kind: String) -> bool: return kind != "")
	hung.sort()
	offered.sort()
	_check(hung == offered, "the weapon wall holds all %d weapons once" % hung.size())
	var taken := 0
	for i in wall.kinds.size():
		var spot: Vector3 = wall.to_global(wall._spots[i])
		player.global_position = Vector3(spot.x, Boot.PLANET_RADIUS + 0.02, 9.7)
		var eye := player.global_position + Vector3.UP * EYE
		if wall.pick(player.global_position, eye, eye.direction_to(spot)) != i:
			print("        cannot pick ", wall.kinds[i])
			continue
		range_node._use = i
		range_node._use_station()
		taken += int(player.weapon == wall.kinds[i])
	_check(taken == hung.size(), "each can be taken by looking at it")
	player.global_position = Vector3(0, Boot.PLANET_RADIUS + 0.02, 5.0)
	_check(wall.pick(player.global_position, player.global_position + Vector3.UP * EYE, Vector3.BACK) == -1, "but not from across the concourse")
	# And with the real key and camera.
	var m4: Vector3 = wall.to_global(wall._spots[0])
	player.equip_weapon("m4")
	player._ammo["m4"] = {"mag": 3, "reserve": 0}
	player.global_position = Vector3(m4.x, Boot.PLANET_RADIUS + 0.02, 9.7)
	player.velocity = Vector3.ZERO
	var rig = player.camera_rig
	rig.yaw = PI
	rig.pitch = 0.0
	await _ticks(40)
	var camera: Camera3D = get_viewport().get_camera_3d()
	for i in 20:
		var way := camera.global_position.direction_to(m4)
		var now := -camera.global_basis.z
		rig.yaw += angle_difference(atan2(way.x, -way.z), atan2(now.x, -now.z))
		rig.pitch += asin(way.y) - asin(now.y)
		await _ticks(2)
	_check(range_node._use_panel.visible and range_node._use_text.text.ends_with("REFILL M4"), "the prompt reads: " + range_node._use_text.text)
	_press("interact")
	await _ticks(2)
	_check(player.ammo_text() == "30 / 90", "and the key refills it to " + player.ammo_text())
	rig.yaw = 0.0


## A whole run on the drill's own clock, so 30 seconds need not pass.
func _drill() -> void:
	var drill = range_node._drill
	DirAccess.remove_absolute(DRILL_BESTS)
	var kept := ConfigFile.new()
	kept.set_value("best_centiseconds", "sprint", 1234)
	kept.save(DRILL_BESTS)
	drill.best_file = DRILL_BESTS
	drill.load_best()
	player.equip_weapon("m4")
	_check(drill.best == 0 and _drill_up(drill) == 0, "the drill waits with its targets down")
	player.global_position = drill.to_global(DRILL.CONSOLE) + Vector3(0, 0.02, 1.0)
	player.velocity = Vector3.ZERO
	await _ticks(3)
	_check(range_node._use_panel.visible and "START" in range_node._use_text.text, "the console offers: " + range_node._use_text.text)
	range_node._racks[1].plates[0].take_hit(1.0)
	_press("interact")
	await _ticks(2)
	_check(drill.state == DRILL.COUNT and not range_node._racks[1].plates[0].is_down, "the key starts the count and stands the rack up")
	_stand(2)
	drill.advance(3.0)
	_check(drill.state == DRILL.LIVE, "three seconds later it is live")
	var hidden := 0
	var most := 0
	for i in 12:
		drill.advance(0.25)
		await _ticks(14)
		most = maxi(most, _drill_up(drill))
		for popup in drill.popups:
			if popup.is_up and popup.collision_layer == 2:
				_fire(popup.global_position + Vector3(0, 0.62 if i % 2 else 0.0, 0))
				hidden += int(popup.is_up)
				player.shots_fired += 1
				break
	player.shots_fired += 4
	await _ticks(2)
	_check(hidden == 0 and drill.hits == 12 and drill.heads == 6, "%d hits, %d of them heads, none hidden" % [drill.hits, drill.heads])
	_check(most > 0 and most <= DRILL.UP_AT_ONCE, "never more than %d up at once" % most)
	_check(drill.shots == 16 and roundi(drill.accuracy() * 100.0) == 75 and drill.score() == 1125, "16 shots make %d%% and %d points" % [roundi(drill.accuracy() * 100.0), drill.score()])
	Boot.map_open = true
	var clock: float = drill.left
	await _ticks(10)
	_check(is_equal_approx(clock, drill.left), "an open menu stops the clock")
	Boot.map_open = false
	while drill.state == DRILL.LIVE:
		drill.advance(0.1)
	await _ticks(25)
	_check(_drill_up(drill) == 0 and drill.best == 1125, "time runs out, the targets fold and %d is the best" % drill.best)
	var save := ConfigFile.new()
	save.load(DRILL_BESTS)
	_check(save.get_value("range_drill", "score", 0) == 1125 and save.get_value("best_centiseconds", "sprint", 0) == 1234, "it is saved beside the other bests")
	drill.start()
	drill.advance(3.0)
	drill.advance(0.3)
	await _ticks(20)
	_check(_drill_up(drill) in [1, 2] and drill.hits == 0 and drill.shots == 0, "it can start over straight away")
	_press("interact")
	await _ticks(25)
	_check(not drill.running() and _drill_up(drill) == 0 and drill.best == 1125, "and the key cancels it from the line")
	drill.advance(2.0)
	_check(drill.state == DRILL.IDLE and not drill._panel.visible, "then its panel closes")
	DirAccess.remove_absolute(DRILL_BESTS)
	_clear_shot()


func _drill_up(drill: Node3D) -> int:
	var up := 0
	for popup in drill.popups:
		up += int(popup.is_up)
	return up


func _marks() -> void:
	_stand(2)
	player.equip_weapon("m4")
	for i in 100:
		_fire(player.global_position + Vector3(-3.0 + 0.06 * i, 0.3, -12.0))
		if i % 10 == 0:
			await _ticks(1)
	var made := {}
	for mark in range_node._marks:
		made[mark.get_instance_id()] = true
	_check(range_node._marks.size() == 40 and made.size() == 40, "a hundred shots share %d marks" % made.size())
	_fire(player.global_position + Vector3(0, 0.3, -12.0))
	_check(made.has(range_node._marks[range_node._next_mark].get_instance_id()), "and the next takes an old one")
	_clear_shot()


func _other_modes() -> void:
	range_node.queue_free()
	await _ticks(2)
	for mode: String in ["standard", "close", "long", "flick", "track", "steel", "sprint", "runshot"]:
		Boot.range_mode = mode
		var drill: Node3D = load(RANGE).instantiate()
		add_child(drill)
		await _ticks(3)
		_check(is_instance_valid(drill.player) and drill._boards.is_empty(), "%s still opens" % mode)
		drill.queue_free()
		await _ticks(2)
