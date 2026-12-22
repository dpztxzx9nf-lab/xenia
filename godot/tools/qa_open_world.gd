extends Node
## Open world checks, played alone with real input:
## godot --headless --path godot res://tools/qa_open_world.tscn -- --no-signin

var p: Node3D
var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func put(at: Vector3) -> void:
	p.player.global_position = p.zone.to_global(at)
	p.player.velocity = Vector3.ZERO


func here() -> Vector3:
	return p.zone.to_local(p.player.global_position)


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func face(way: Vector3) -> void:
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.look_yaw = p.player.camera_rig.yaw


func clear_all() -> void:
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i].rest = 999.0


func _ready() -> void:
	Engine.max_fps = 0
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("starts standing in camp", p.zone.in_camp(p.player.global_position) and p.player.is_on_floor(), here())
	ok("zombies near on arrival", p._zombies.size() > 0, p._zombies.size())
	# From camp to the street at a sprint.
	var from := here()
	face(Vector3.RIGHT)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var t := 0
	while here().x < -20.0 and t < 900:
		t += 1
		await get_tree().physics_frame
	ok("sprints out of the gate to Main Street", here().x >= -20.0, "%.1f s, %s" % [t / 60.0, here()])
	Input.action_release("sprint")
	clear_all()
	put(Vector3(-8, 0.2, 0))
	await ticks(5)
	face(Vector3.RIGHT)
	await ticks(240)
	ok("walks across the pole", here().x > 4.0, here())
	put(Vector3(5, 0.2, 5.0 - 1.2))
	face(Vector3.BACK)
	await ticks(60)
	ok("steps up the kerb", here().y > 0.05, here())
	# Through the hardware store and out of the back.
	put(Vector3(-17.5, 0.3, -5))
	face(Vector3.FORWARD)
	await ticks(75)
	ok("walks in through a shop door", here().z < -9.0, here())
	Input.action_release("move_forward")
	# A zombie in the yard finds the way inside.
	put(Vector3(-17.5, 0.3, -13))
	await ticks(5)
	p._packs[0].left = 0
	var z: CharacterBody3D = p._make_zombie(9001, p.zone.to_global(Vector3(-17, 0.1, 3)), false, 0, false, 0)
	z._chasing = true
	var hp: float = p.player.health
	t = 0
	while p.player.health >= hp and t < 1200:
		t += 1
		await get_tree().physics_frame
	ok("zombie comes indoors and bites", p.player.health < hp, "%.1f s, health %d" % [t / 60.0, p.player.health])
	# Camp is safe.
	put(p.Zone.CAMP + Vector3(16, 0.2, 0))
	z.global_position = p.zone.to_global(p.Zone.CAMP + Vector3(27, 0.2, 0))
	hp = p.player.health
	await ticks(300)
	ok("zombies leave people in camp alone", p.player.health == hp and not z._chasing, p.zone.to_local(z.global_position))
	# Refill.
	p.player.equip_weapon("m4")
	p.player.health = 40
	put(p.Zone.SUPPLIES + Vector3(0, 0.2, 2.2))
	await ticks(10)
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(2)
	ok("refills at the supply table", p.player.health == 100.0, p._prompt.text)
	put(Vector3(40, 0.2, 0))
	await ticks(5)
	p.player.take_damage(500)
	await ticks(150)
	ok("back in camp after dying alone", not p.player.dying and p.zone.in_camp(p.player.global_position), here())
	put(Vector3(30, -1.5, 30))
	await ticks(20)
	ok("lifted back up after falling through", here().y > -0.1, here())
	put(Vector3(0, p.zone.height_at(0, 400) + 0.3, 400))
	await ticks(10)
	face(Vector3.BACK)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(720)
	ok("walks out over the hills", here().z > 480.0 and absf(here().y + 8.1) < 0.6, here())
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))
