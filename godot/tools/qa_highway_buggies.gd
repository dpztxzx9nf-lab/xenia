extends Node
## Highway buggies in the live zone, played alone:
## godot --headless --path godot res://tools/qa_highway_buggies.tscn -- --no-signin

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D
var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Engine.max_fps = 0
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(45)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 999.0
	_check_spawns()
	await _check_ride()
	await _check_roadkill()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_spawns() -> void:
	ok("highway buggies for every region", p.buggies.size() == Highway.IDS.size(), p.buggies.keys())
	for id in Highway.IDS:
		var buggy: Node3D = p.buggies.get(id)
		ok("%s is waiting" % id, buggy != null and is_instance_valid(buggy))
		if buggy == null:
			continue
		var local: Vector3 = p.zone.to_local(buggy.global_position)
		var spot := Highway.spot(id)
		ok("%s stands at its pull-off" % id, Vector2(local.x, local.z).distance_to(spot) < 1.6, local)
		ok("%s knows the driver and the seat card" % id, buggy.local_player == p.player and is_equal_approx(buggy.seat_card_top, 268.0))
		ok("%s can tell pavement from dirt" % id, buggy.is_paved.is_valid())
	ok("the minimap lists the buggies", p._corner_map.buggies.size() == Highway.IDS.size())
	ok("the full map has a road panel", p._full_map.get_node_or_null("RoadMap") != null)
	var gas: Vector3 = p.zone.to_local(p.buggies["gas"].global_position)
	ok("the gas buggy is on the forecourt", p.zone.is_paved(p.buggies["gas"].global_position), gas)
	var lodge: Vector3 = p.zone.to_local(p.buggies["pass_outpost"].global_position)
	ok("the mountain bike is off the pavement", not p.zone.is_paved(p.buggies["pass_outpost"].global_position), lodge)


func _check_ride() -> void:
	var buggy: Node3D = p.buggies["crossroads"]
	p.player.global_position = buggy.global_position + buggy.global_transform.basis.x * -1.6 + Vector3.UP * 0.2
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	var held: String = p.player.weapon
	ok("the crossroads buggy takes the driver", buggy.enter_seat(p.player, 0))
	ok("driving locks walking and the gun", p.player.match_controls_locked and p.player.weapon == "" and not p.player.is_physics_processing())
	buggy.work("ignition", buggy.sync.my_id())
	await ticks(70)
	ok("the engine catches", buggy.engine == buggy.Engine_.ON, buggy.engine)
	# Put it at the end of the runway, the one long dead straight, and open the throttle.
	var from := Places.stand([&"airfield", 285.0, -170.0])
	var line := from.z
	p._open_ground(from)
	buggy.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), p.zone.to_global(from + Vector3.UP * 0.05))
	buggy.settle()
	buggy.handbrake = false
	var top := 0.0
	for i in 1800:
		var local: Vector3 = p.zone.to_local(buggy.global_position)
		var steer := 0.0 if absf(local.z - line) < 1.2 else clampf((line - local.z) * -0.08, -0.35, 0.35)
		buggy.autopilot = [1.0, 0.0, steer, false]
		await get_tree().physics_frame
		top = maxf(top, absf(buggy.speed) * 2.23694)
		local = p.zone.to_local(buggy.global_position)
		if top >= 85.0 or local.x < from.x - 480.0:
			break
	buggy.autopilot = [0.0, 1.0, 0.0, false]
	var ended: Vector3 = p.zone.to_local(buggy.global_position)
	ok("the highway straight reaches highway speed", top >= 80.0, "%.1f mph paved=%s gear=%s at %s" % [top, buggy.paved, buggy.gear, ended])
	for i in 240:
		await get_tree().physics_frame
		if absf(buggy.speed) < 1.0:
			break
	buggy.autopilot = []
	ok("the driver can get out", buggy.exit_vehicle(p.player))
	await ticks(4)
	ok("getting out gives the gun and walking back", p.player.weapon == held and p.player.is_physics_processing() and not p.player.match_controls_locked)
	var out: Vector3 = p.zone.to_local(p.player.global_position)
	ok("the driver is standing clear of the buggy", p.player.global_position.distance_to(buggy.global_position) > 0.9 and absf(out.y - Places.height_at(out.x, out.z)) < 0.6, out)
	ok("the passenger seat is free", buggy.enter_seat(p.player, 1))
	ok("the passenger can look from the seat", buggy.view != null and buggy.view.seat == 1 and buggy.local_seat() == 1)
	ok("the passenger keeps a gun and can fire", not p.player.match_controls_locked and p.player.weapon == held and is_instance_valid(p.player.ride_vehicle))
	buggy.exit_vehicle(p.player)
	await ticks(2)


func _check_roadkill() -> void:
	var buggy: Node3D = p.buggies["crossroads"]
	p.player.global_position = buggy.global_position + Vector3.UP * 0.2
	await ticks(4)
	buggy.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), p.zone.to_global(Places.stand([&"airfield", 40.0, -170.0]) + Vector3.UP * 0.05))
	buggy.settle()
	p.player.global_position = buggy.global_position + Vector3.UP * 0.2
	await ticks(4)
	ok("back in the driver seat", buggy.enter_seat(p.player, 0))
	if buggy.engine != buggy.Engine_.ON:
		buggy.work("ignition", buggy.sync.my_id())
		await ticks(70)
	var ahead: Vector3 = buggy.global_position - buggy.global_transform.basis.z * 3.2
	var zombie: CharacterBody3D = p._make_zombie(9101, ahead, false, 0, false, 0)
	zombie.health = 3.0
	await ticks(2)
	var before: int = p._zombies.size()
	buggy.velocity = -buggy.global_transform.basis.z * 18.0
	buggy.speed = 18.0
	buggy._strike_prey()
	await ticks(4)
	ok("a highway hit kills the zombie", not p._zombies.has(9101) or bool(p._zombies[9101].dead), "left %d of %d" % [p._zombies.size(), before])
	buggy.exit_vehicle(p.player)
