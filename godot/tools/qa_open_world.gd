extends Node
## Open world checks, played alone with real input:
## godot --headless --path godot res://tools/qa_open_world.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D
var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func put(at: Vector3) -> void:
	# Loads the ground there, as every long jump in the game does.
	p.player.global_position = p._open_ground(at)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()


## A spot in Main Town, over whatever stands there.
func town(x: float, z: float, up := 0.2) -> Vector3:
	return Places.stand([&"main_street", x, z]) + Vector3.UP * up


func here() -> Vector3:
	return p.zone.to_local(p.player.global_position)


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func face(way: Vector3) -> void:
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.look_yaw = p.player.camera_rig.yaw


## Put the crosshair on a place in the scene, or on the middle of something, as the use key needs.
func turn_to(what: Variant) -> void:
	await Facing.at(p, what)


## Look about until the use key does this. What is wrong shows in the check that follows.
func look_for(words: String) -> void:
	await Facing.about(p, words)


func clear_all() -> void:
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i].rest = 999.0


func _ready() -> void:
	Engine.max_fps = 0
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("starts standing in the vault hub", p.vaults.inside() and p.player.is_on_floor(), here())
	put(Places.arrival(0) + Vector3.UP * 0.05)
	await ticks(40)
	ok("zombies near the plaza", p._zombies.size() > 0, p._zombies.size())
	# From the plaza to the street at a sprint.
	face(Vector3.RIGHT)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var t := 0
	while here().x < -4.0 and t < 900:
		t += 1
		await get_tree().physics_frame
	ok("sprints out of the plaza to Main Street", here().x >= -4.0, "%.1f s, %s" % [t / 60.0, here()])
	Input.action_release("sprint")
	clear_all()
	put(town(-8, 0))
	await ticks(5)
	face(Vector3.RIGHT)
	await ticks(240)
	ok("walks across the crossing", here().x > 4.0, here())
	put(town(-8.4, -5))
	await ticks(5)
	var street := here().y
	face(Vector3.LEFT)
	await ticks(60)
	ok("steps up the kerb", here().x < -9.6 and here().y > street - 0.13, [here(), street])
	# Into the hardware store, whose door has to be opened first.
	put(town(-16.0, -43.6, 0.4))
	await ticks(20)
	for door in p.no_fake.doors:
		if door.gap_to(p.zone.to_global(town(-18.5, -43.6))) < 1.5:
			door.open(p.player.global_position)
	face(Vector3.LEFT)
	await ticks(75)
	ok("walks in through a shop door", here().x < -20.0, here())
	Input.action_release("move_forward")
	# A zombie in the street comes in after them.
	put(town(-22.5, -43.6, 0.4))
	await ticks(5)
	p._packs[0].left = 0
	var z: CharacterBody3D = p._make_zombie(9001, p.zone.to_global(town(-6, -43.6, 0.1)), false, 0, false, 0)
	z.wits.told(p.player)
	z._chasing = true
	var hp: float = p.player.health
	t = 0
	while p.player.health >= hp and t < 1200:
		t += 1
		await get_tree().physics_frame
	ok("zombie comes indoors and bites", p.player.health < hp, "%.1f s, health %d" % [t / 60.0, p.player.health])
	# Camp is safe.
	put(Places.camp() + Vector3(8, 0.2, 5))
	z.global_position = p.zone.to_global(Places.camp() + Vector3(27, 0.2, 5))
	hp = p.player.health
	await ticks(300)
	ok("zombies leave people in camp alone", p.player.health == hp and not z._chasing, p.zone.to_local(z.global_position))
	# Refill.
	p.player.equip_weapon("m4")
	p.player.health = 40
	put(Places.supplies() + Vector3(2.0, 0.2, 0))
	await ticks(10)
	await look_for("REFILL AMMO")
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(2)
	ok("refills at the supply table", p.player.health == 100.0, p._prompt.text)
	put(town(40, 0))
	await ticks(5)
	p.player.take_damage(500)
	await ticks(150)
	ok("back in the vault hub after dying alone", not p.player.dying and p.vaults.inside(), here())
	put(town(44, 8, -1.5))
	await ticks(20)
	ok("lifted back up after falling through", here().y > town(44, 8, -0.1).y, here())
	var edge := _harbor_edge()
	put(Vector3(edge.x, Places.height_at(edge.x, edge.y - 25.0) + 0.3, edge.y - 25.0))
	await ticks(10)
	face(Vector3.BACK)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(720)
	ok("walks south into Coastal Harbor", Places.region_at(Vector2(here().x, here().z))["id"] == Places.HARBOR and absf(here().y - Places.height_at(here().x, here().z)) < 0.6, [edge, here(), Places.height_at(here().x, here().z)])
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## Where the road south out of town crosses into the harbor's country.
func _harbor_edge() -> Vector2:
	var roads := Places.field().roads
	for line in roads.lines:
		for i in range(line["first"], line["first"] + line["count"]):
			var at := Vector2(roads.px[i], roads.pz[i])
			if at.y > 400.0 and absf(at.x) < 1200.0 and Places.region_at(at)["id"] == Places.HARBOR:
				return at
	return Vector2.ZERO
