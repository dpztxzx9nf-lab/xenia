extends "res://tools/qa_open_world.gd"
## Stills of the survivors: trapped, on the way home, and at a base by day and at night.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_survivors.tscn -- --no-signin --out=<folder>
## Add --only=trapped, walk or home for some of them.

const Spots := preload("res://scripts/survivors/hiding_spots.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Mine := preload("res://scripts/survivors/survivors_save.gd")
const PEOPLE: Array[int] = [4711, 4712, 4713, 4714, 4716]

var out := "user://"
var folk: Node3D
var camera := Camera3D.new()


func _ready() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	Save.path = "user://capture_survivors_base.json"
	Mine.path = "user://capture_survivors.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	clear_all()
	folk = p.survivors
	folk.rules.forget()
	folk.rules._fresh = false
	folk.rules.wait = 1e9
	camera.far = 20000.0
	camera.fov = 62.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	if only in ["", "trapped"]:
		await _trapped()
	if only in ["", "walk"]:
		await _walk()
	if only in ["", "raid"]:
		await _raid()
	if only in ["", "home", "night"]:
		await _home(only != "night", only != "home")
	Save.wipe()
	get_tree().quit()


func still(name: String, from: Vector3, at: Vector3) -> void:
	camera.global_position = p.zone.to_global(from)
	camera.look_at(p.zone.to_global(at))
	camera.make_current()
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		layer.offset.x = 9999.0
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
	print("WROTE ", name)
	RenderingServer.render_loop_enabled = false


func _trapped() -> void:
	for i: int in [7, Spots.CHURCH]:
		folk.rules.forget()
		folk.rules.wanted = Callable()  # So that she stays without the mission.
		var number: int = folk.rules.put(PEOPLE[i % PEOPLE.size()] if i != Spots.CHURCH else 900001, i)
		folk.rules._fresh = false
		folk.rules.wait = 1e9
		folk._hear(folk.rules.pack())
		var row: Array = Spots.ROWS[i]
		put(row[1] + Vector3(0, 0.3, 0))
		p.zone.atmosphere.set_time_of_day(14.0)
		p.zone.atmosphere.snap()
		await ticks(240)
		var way := Vector3(-sin(row[2]), 0, -cos(row[2]))
		var body: Node3D = folk.trapped[number]
		var front := -body.global_basis.z
		p.player.visible = false
		print("faces ", front, " row ", way)
		await still("trapped%d" % i, row[1] + front * 2.3 + Vector3(0.5, 1.5, 0), row[1] + Vector3.UP * 0.6)


func _walk() -> void:
	put(town(40.0, 0.0))
	await ticks(60)
	p.zone.atmosphere.set_time_of_day(15.0)
	for k in 2:
		folk._lead(PEOPLE[k], here() + Vector3(1.0 - k * 2, 0, 1.5), 0.0)
	face(Vector3.RIGHT)
	Input.action_press("move_forward")
	await ticks(200)
	var at := here()
	await still("walk", at + Vector3(2.5, 1.7, 4.2), at + Vector3(-1.4, 1.0, 0))
	Input.action_release("move_forward")
	folk.walkers[0].take_bite(500.0)
	await ticks(120)
	var lies: Vector3 = folk.to_local(folk.walkers[0].global_position)
	await still("down", lies + Vector3(1.6, 1.6, 2.4), lies + Vector3.UP * 0.2)


## A guard on the wall, a mechanic at work and somebody who lies in the broken bunkhouse.
func _raid() -> void:
	var bases: Node3D = p.player_bases
	var at := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			at = guess
			break
	put(at + Vector3(0, 0.2, 3.4))
	await ticks(30)
	bases.plant_core(at)
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	for row: Array in [["walls", -1, 2], ["generator", 6, 2], ["home", 8, 2], ["bunkhouse", 10, 3]]:
		bases._set_station(row[0], row[1], row[2])
	bases._raise()
	for number in PEOPLE:
		bases.take_in(number)
	await ticks(200)
	p.zone.atmosphere.set_time_of_day(15.0)
	p.zone.atmosphere.snap()
	var life: Node3D = folk.lives.values()[0]
	bases.wear = {"b6": 60.0}
	var t := 0
	while t < 1500 and not life.people.values().any(func(each: Object) -> bool: return each.task["kind"] == "repair" and each.there):
		t += 10
		await ticks(10)
	await ticks(60)
	for each: Object in life.people.values():
		if each.task["kind"] == "repair":
			await _beside("repair", each, at, 2.6)
	bases.wear = {}
	put(at + Vector3(0, 0.3, -4.0))
	bases.watch.attacks.send(0, bases, PI * 0.5, [[0, 0], [0, 0], [0, 0], [0, 0]], 40.0)
	for each: Object in life.people.values():
		if each.folk.person["trade"] == preload("res://scripts/survivors/survivor_people.gd").Trade.GUARD:
			t = 0
			while t < 2400 and not (bases.embattled and each.folk._gun != "" and each.there):
				t += 10
				p.player.health = 100.0
				await ticks(10)
			await ticks(120)
			await _beside("guard", each, at, 4.0)
			var out: Vector3 = (each.folk.position - at).slide(Vector3.UP).normalized()
			await still("guard_from_outside", each.folk.position + out * 6.0 + out.cross(Vector3.UP) * 3.0 + Vector3.UP * 0.6, each.folk.position + Vector3.UP * 0.8)
	var part: String = preload("res://scripts/survivors/household.gd").shelter(bases)
	bases.wear[part] = 100.0
	for i in 100:
		if bases.folk.filter(func(row: Array) -> bool: return row[3] <= 0.0).size() < 2:
			bases.suffer([[part, 12.0]])
	await ticks(90)
	for each: Object in life.people.values():
		if each.folk.down:
			await _beside("down", each, bases.bay_spot(10), 1.9)


func _beside(name: String, each: Object, toward: Vector3, far: float) -> void:
	var spot: Vector3 = each.folk.position
	var way := (toward - spot).slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.4 else Vector3.BACK
	p.player.visible = false
	await still("%s_%d" % [name, each.number], spot + way.rotated(Vector3.UP, 0.6) * far + Vector3.UP * 1.6, spot + Vector3.UP * 0.8)


func _home(day: bool, night: bool) -> void:
	var bases: Node3D = p.player_bases
	var at := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			at = guess
			break
	put(at + Vector3(0, 0.2, 3.4))
	await ticks(30)
	bases.plant_core(at)
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	for row: Array in [["walls", -1, 2], ["gunsmith", 0, 2], ["turret", 1, 2], ["generator", 6, 2], ["vault", 5, 2], ["home", 8, 2], ["bunkhouse", 10, 3], ["garden", 12, 2]]:
		bases._set_station(row[0], row[1], row[2])
	bases._raise()
	for number in PEOPLE:
		bases.take_in(number)
	bases._raise()
	await ticks(150)
	put(at + Vector3(0, 0.2, 9.0))
	p.zone.atmosphere.set_time_of_day(12.0)
	p.zone.atmosphere.snap()
	await ticks(900 if day else 200)
	var core: Vector3 = bases.core_at()
	if day:
		await still("yard", core + Vector3(3.0, 3.2, 13.0), core + Vector3(-1, 0.6, -2))
	var life: Node3D = folk.lives.values()[0]
	for each: Object in life.people.values() if day else []:
		var spot: Vector3 = each.folk.position
		print(each.task["kind"], " ", spot - core, " there ", each.there)
		var toward := (core - spot).slide(Vector3.UP)
		toward = toward.normalized() if toward.length() > 0.5 else Vector3.BACK
		await still("day_%s_%d" % [each.task["kind"], each.folk.get_instance_id() % 100], spot + toward.rotated(Vector3.UP, 0.5) * 3.0 + Vector3.UP * 1.7, spot + Vector3.UP * 0.9)
	var bunk: Vector3 = bases.bay_spot(10)
	if day:
		await still("bunkhouse", bunk + (core - bunk).normalized() * 8.0 + Vector3(1.5, 2.0, 0), bunk + Vector3.UP * 1.2)
	if not night:
		return
	p.zone.atmosphere.set_time_of_day(23.7)
	p.zone.atmosphere.snap()
	await ticks(900)
	for each: Object in life.people.values():
		var spot: Vector3 = each.folk.global_position
		spot = p.zone.to_local(spot)
		var middle := bunk if spot.distance_to(bunk) < 4.0 else core
		var toward := (middle - spot).slide(Vector3.UP).normalized()
		p.player.visible = false
		await still("night_%s_%d" % [each.task["kind"], each.number], spot + toward * 2.1 + Vector3.UP * 1.3, spot + Vector3.UP * 0.2)
