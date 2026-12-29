extends "res://tools/qa_open_world.gd"
## The use key acts on what the crosshair is on, and on nothing else: in first and third person, for one
## of each kind of thing that has a use, wherever the player stands at arm's length.
## godot --headless --path godot res://tools/qa_aim_use.tscn -- --no-signin [--only=<part>] [--shots=<folder>]
## The parts: loot, rides, world, base, places.

const Aim := preload("res://scripts/aim_use.gd")
const EYES: Array[bool] = [false, true]

var shots := ""
var only := ""


func _ready() -> void:
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if shots != "":
		RenderingServer.render_loop_enabled = false  # Only the pictures are drawn. Needs --fixed-fps.
	seed(5)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(30)
	for part in ["loot", "rides", "world", "places"]:
		if only in ["", part]:
			await call("_check_" + part)
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func eyes(first: bool) -> void:
	p.player.camera_rig.set_first_person(first)
	await ticks(4)


func view() -> String:
	return "first person" if p.player.camera_rig.first_person else "third person"


## Stand on each side of something at arm's length: aimed at it is offered, and beside it is not.
func check(what: String, target: Node3D, words: String, spot := Vector3.INF, far := 1.6, sides := 8) -> void:
	var shape := Aim.outline(target)
	var middle: Vector3 = spot if spot.is_finite() else shape[0] * (shape[1] as AABB).get_center()
	for first in EYES:
		await eyes(first)
		var tried := 0
		var good := 0
		var away := 0
		var heard: Array[String] = []
		for k in sides:
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / sides)
			if not _stand(middle, out, far):
				continue
			await ticks(3)
			await turn_to(spot if spot.is_finite() else target)
			var now := Facing.said(p)
			if not _sees(middle, target):
				continue
			tried += 1
			if now.contains(words):
				good += 1
				if shots != "" and good == 1:
					await shot("%s_%s" % [what.replace(" ", "_"), "first" if first else "third"])
			else:
				heard.append(now)
			p.player.camera_rig.yaw += 2.5
			p.player.camera_rig.pitch = 0.1
			await ticks(4)
			if Facing.said(p).contains(words):
				away += 1
		ok("%s, %s: aimed at from %d sides" % [what, view(), tried], tried > 0 and good == tried, heard)
		ok("%s, %s: not offered when looking elsewhere" % [what, view()], away == 0, away)


func _stand(middle: Vector3, out: Vector3, far: float) -> bool:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var at := middle + out * far
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 2.6, 1, [p.player.get_rid()])
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit["normal"].y < 0.8:
		return false
	var room := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.3
	body.height = 1.6
	room.shape = body
	room.transform.origin = hit["position"] + Vector3.UP * 0.95
	room.collision_mask = 1
	room.exclude = [p.player.get_rid()]
	if not space.intersect_shape(room, 1).is_empty():
		return false
	p.player.global_position = hit["position"] + Vector3.UP * 0.03
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	return true


## Whether nothing else stands between the eye and it.
func _sees(middle: Vector3, target: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p.player.camera_rig._eye_point(), middle, 1, [p.player.get_rid()])
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit["position"].distance_to(middle) < 0.12 or hit["collider"] == target or target.is_ancestor_of(hit["collider"])


func shot(label: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shots)
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [shots, label], 0.9)
	RenderingServer.render_loop_enabled = false


## Go near a place of the world and wait until what stands there is set down.
func go(at: Vector3) -> void:
	put(at + Vector3(0, 0.4, 0))
	await ticks(50)


func _check_loot() -> void:
	var crate: Node3D = p.loot.crates[0]
	await go(crate.spot + Basis(Vector3.UP, crate.yaw) * Vector3(0, 0, 1.4))
	await check("loot crate", crate, "Open")
	var wreck: Dictionary = p.wrecks.wrecks[0]
	await go(wreck["spot"] + Vector3(3.2, 0, 0))
	await check("wreck", wreck["node"], "Search Wreck", Vector3.INF, 2.6)
	await go(p.stash.lockers[0]["spot"] + Vector3(0, 0, 1.4))
	await check("stash locker", p.stash.lockers[0]["node"], "Stash Locker")
	await go(p.benches.bench_at(0) + Vector3(0, 0, 1.4))
	await check("weapon bench", p.benches.benches[0]["node"], "Weapon Bench")


func _check_rides() -> void:
	var car: Node3D = p.buggies["crossroads"]
	await go(p.zone.to_local(car.global_position) + Vector3(3.0, 0, 0))
	await check("car", car, "Get in", Vector3.INF, 2.4)
	var craft: Node3D = p.aircraft.helicopters.values()[0]
	await go(p.zone.to_local(craft.global_position) + Vector3(4.0, 0, 0))
	await check("helicopter", craft, "Fly Helicopter", craft.global_transform * Vector3(0, 1.1, -1.4), 2.4)


func _check_world() -> void:
	var door: Node3D = p.no_fake.doors[0]
	await go(p.zone.to_local(door.global_position) + Vector3(1.5, 0, 0))
	await check("door", door, "Door")
	var box: Node3D = p.no_fake.containers[0]
	await go(box.spot + Basis(Vector3.UP, box.yaw) * Vector3(0, 0, 1.2))
	await check("container", box, "Search")
	var gens: Object = p.poi_gens
	await go(gens.generator_at(0) + Vector3(2.0, 0, 0))
	await check("generator", gens.views[0].get_node(^"Generator"), "Generator", Vector3.INF, 2.0)


## Somebody who asks others in turn, as the bases do. Told to be quiet, it asks them all the same.
class Several extends RefCounted:
	var score := 0.0
	var on := false

	func tick(free: bool, _key: String, _pressed: bool) -> void:
		Facing.Aim.choose([], free, "E", false)
		on = free and score < Facing.Aim.bar
		if on:
			var look: Variant = Facing.Aim.new(null)
			look.score = score
			look.best = self
			look.take()

	func offered() -> String:
		return "It" if on else ""


## The nearest of several wins, also when the ones before it asked others.
func _check_turns() -> void:
	var askers: Array = [3.0, 2.0, 1.0].map(func(score: float) -> Several:
		var one := Several.new()
		one.score = score
		return one)
	Facing.Aim.bar = INF
	var first: Object = Facing.Aim.choose(askers, true, "E", false)
	ok("the best of three that ask others has the key", first == askers[2] and Facing.Aim.claimed != null and Facing.Aim.claimed.best == askers[2])


func _check_places() -> void:
	_check_turns()
	await _check_neighbours()
	await _check_wall()
	var ladder: Node3D = p.landmarks.ladders.values()[0]
	await go(p.zone.to_local(ladder.global_transform * Vector3(0, 0.1, 1.0)))
	p.player.global_position = ladder.global_transform * Vector3(0, 0.1, 1.0)
	p._snap_footing()
	for first in EYES:
		await eyes(first)
		await turn_to(ladder.global_transform * Vector3(0, 1.4, 0))
		ok("ladder, %s: offered on its rungs" % view(), Facing.said(p).contains("Climb Ladder"), Facing.said(p))
		await turn_to(ladder.global_transform * Vector3(0, 1.4, 6))
		ok("ladder, %s: not with the back to it" % view(), Facing.said(p) == "", Facing.said(p))


## Two things that lie side by side: the one that is aimed at is picked up, and the other stays.
func _check_neighbours() -> void:
	put(Places.arrival(0) + Vector3.UP * 0.1)
	await ticks(30)
	var lies: Array[Node3D] = []
	for k in 2:
		lies.append(p.logistics.supplies.leave(["steel", "salvage"][k], 3 + k, p.player.global_position + Vector3(-0.3 + 0.6 * k, 0.3, -1.3)))
	await ticks(60)
	for first in EYES:
		await eyes(first)
		for k in 2:
			await turn_to(lies[k])
			ok("side by side, %s: %s" % [view(), ["steel", "salvage"][k]], Facing.said(p).to_lower().contains(["steel", "salvage"][k]), Facing.said(p))
	p.logistics.pack.slots.clear()
	await turn_to(lies[1])
	Input.action_press("interact")
	await ticks(3)
	Input.action_release("interact")
	await ticks(3)
	ok("the key takes the one that is aimed at", p.logistics.pack.count("salvage") == 4 and p.logistics.pack.count("steel") == 0, p.logistics.pack.slots)


## Nothing is used through a wall.
func _check_wall() -> void:
	var steel: Node3D = p.logistics.supplies.leave("steel", 2, p.player.global_position + Vector3(1.4, 0.3, 0))
	await ticks(60)
	await turn_to(steel)
	ok("in the open it is offered", Facing.said(p).to_lower().contains("steel"), Facing.said(p))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.1, 4.0, 4.0)
	wall.add_child(shape)
	p.add_child(wall)
	wall.global_position = p.player.global_position + Vector3(0.75, 1.0, 0)
	await ticks(3)
	for first in EYES:
		await eyes(first)
		await turn_to(steel)
		ok("behind a wall it is not, %s" % view(), not Facing.said(p).to_lower().contains("steel"), Facing.said(p))
	wall.queue_free()
