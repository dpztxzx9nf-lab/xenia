extends "res://tools/qa_wildlife_dogs.gd"
## The compound bow in the live world: how it is drawn, what a weak draw does, where the arrow goes in,
## pulling it back out, and what other players are told.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_bow.tscn -- --no-signin

const Arrow := preload("res://scripts/arrow.gd")
const MINE: Array[String] = ["user://qa_bow.json", "user://xenia_career_qa_bow.json"]


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	Career.use_qa_account("qa_bow")
	Save.path = MINE[0]
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.set_time_of_day(8.5)
	clear_all()
	w._loose = false
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if Places.field().slope_at(one["spot"].x, one["spot"].y) < 0.12:
			meadow = on_land(Vector3(one["spot"].x, 0, one["spot"].y))
			break
	await stand_at(meadow + Vector3(8, 0, 0), meadow)
	p.player.give_weapon("bow")
	await ticks(60)
	await _check_draw()
	await _check_deer()
	await _check_ground()
	await _check_online()
	p.queue_free()
	await ticks(3)
	_wipe()
	print("%s  qa_bow  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	for path in MINE:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func on_body(one: Node3D, along: float, low := 0.0) -> Vector3:
	var tall: float = (one.rig.plan["root"] as Vector3).y
	return one.position + one.basis * Vector3(0, tall - float(one.rig.plan["half"]) * low, float(one.rig.plan["hind"]["hip"].z) * along)


func bag() -> Dictionary:
	return p.player._ammo["bow"]


func draw(frames: int) -> void:
	Input.action_press("attack")
	await ticks(frames)


func let_go(frames := 2) -> void:
	Input.action_release("attack")
	await ticks(frames)


func arrows() -> Array:
	return Arrow.lying.filter(func(one: Variant) -> bool: return is_instance_valid(one) and not one.is_queued_for_deletion())


func _check_draw() -> void:
	var me: Node3D = p.player
	ok("the bow is in hand with an arrow on the string", me.weapon == "bow" and me._mag() == 1, [me.weapon, me._mag()])
	ok("at rest it says so", is_equal_approx(me.reload_phase(), -1.0), me.reload_phase())
	await draw(8)
	ok("held, it is being drawn", me._bow_draw > 0.1 and me._bow_draw < 0.3, me._bow_draw)
	ok("and others are told how far", float(me.net_state()["rl"]) > -1.0 and float(me.net_state()["rl"]) < 0.0, me.net_state()["rl"])
	await let_go(20)
	ok("a weak draw is let down without a shot", me._mag() == 1 and me._bow_draw == 0.0 and arrows().is_empty(), [me._mag(), me._bow_draw])
	await draw(60)
	Boot.map_open = true
	await let_go(3)
	Boot.map_open = false
	await ticks(3)
	ok("let go under the map, it does not shoot when that closes", me._mag() == 1 and me._bow_draw == 0.0 and arrows().is_empty(), [me._mag(), me._bow_draw])
	await draw(60)
	ok("it stays at full draw while held", me._bow_draw == 1.0 and me._mag() == 1, me._bow_draw)
	var hand: Vector3 = me.humanoid._rifle.lever_swing().origin
	ok("the hand goes back with the string", hand.x < -0.40, hand)


func _check_deer() -> void:
	var me: Node3D = p.player
	var buck: Node3D = w.add_deer(meadow, true)
	await both(2)
	w.process_mode = Node.PROCESS_MODE_DISABLED
	await turn_to(w.to_global(on_body(buck, -0.60, 0.0)))
	var had: float = buck.health
	var most := int(bag()["reserve"])
	await let_go(40)
	ok("let go, the arrow hits the deer", buck.health < had or buck.dead, [had, buck.health])
	ok("and it says where it went in", buck.shots == 1, buck.shots)
	ok("the arrow stays in it", arrows().size() == 1 and arrows()[0]._on == buck, arrows())
	ok("without the streak of its flight", arrows().is_empty() or not arrows()[0]._streak.visible)
	w.process_mode = Node.PROCESS_MODE_INHERIT
	await ticks(90)
	ok("the next arrow goes on by itself", me._mag() == 1 and int(bag()["reserve"]) == most - 1, [me._mag(), bag()])
	if arrows().is_empty():
		return
	var arrow: Node3D = arrows()[0]
	ok("it moves with the deer", arrow.global_position.distance_to(buck.global_position) < 2.5, arrow.global_position.distance_to(buck.global_position))
	buck.queue_free()
	await ticks(4)
	var lies: Vector3 = p.zone.to_local(arrow.global_position) if is_instance_valid(arrow) else Vector3.INF
	ok("and lies on the ground once that is gone", absf(lies.y - on_land(lies).y) < 0.3, [lies, on_land(lies)])
	await _pull(arrow)


func _pull(arrow: Node3D) -> void:
	var at: Vector3 = p.zone.to_local(arrow.global_position)
	await stand_at(at + Vector3(1.0, 0, 0), at)
	await turn_to(arrow.global_position)
	await ticks(3)
	var had := int(bag()["reserve"])
	ok("the use key is for the arrow", p.get_node("StuckArrows").offered().contains("Pull Out Arrow"), p.get_node("StuckArrows").offered())
	Input.action_press("interact")
	await ticks(3)
	Input.action_release("interact")
	await ticks(2)
	ok("pulled out, it can be shot again", int(bag()["reserve"]) == had + 1 and arrows().is_empty(), [had, bag(), arrows().size()])


func _check_ground() -> void:
	var me: Node3D = p.player
	var at: Vector3 = p.zone.to_local(me.global_position) + Vector3(-5, 0, 0)
	await turn_to(p.zone.to_global(on_land(at)))
	await draw(60)
	await let_go(60)
	ok("an arrow sticks in the ground", arrows().size() == 1, arrows().size())
	if arrows().size() == 1:
		await _pull(arrows()[0])


func _check_online() -> void:
	var sent := []
	p.player.net_shot.connect(func(from: Vector3, ends: Array) -> void: sent.append([from, ends]))
	await draw(60)
	await let_go(3)
	ok("friends are told where it flies", sent.size() == 1 and sent[0][1].size() == 1, sent)
	for row: Array in [["bow", 12.0, false], ["bow", 4.0, true], ["crossbow", 12.0, false], ["m4", 12.0, true]]:
		clear_all()
		p.player.give_weapon(row[0])
		var sleeper: Node3D = p._make_zombie(9100, p.player.global_position + Vector3(row[1], 0, 0), false, 0, false, 0)
		sleeper.notice_range = 0.0
		sleeper.asleep = true
		p.is_keeper = true
		p.player.net_shot.emit(p.player.global_position, [])
		ok("a shot from the %s %s someone asleep %d m off" % [row[0], "wakes" if row[2] else "does not wake", row[1]], sleeper.asleep != row[2], sleeper.asleep)
