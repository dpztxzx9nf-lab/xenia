extends Node
## Stills of a night when people come for a base: the truck, those who get out of it, the charge on the
## wall, whoever carries the bag, and the truck that stays when none of them gets back to it.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_base_crew.tscn -- --no-signin --out=<folder> [--only=night|bag|truck]

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Siege := preload("res://scripts/player_bases/base_siege.gd")
const Crew := preload("res://scripts/player_bases/base_crew.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const LAYOUT := {"0": "turret", "1": "armory", "2": "gunsmith", "4": "vault", "6": "generator", "8": "home", "9": "tower"}

var p: Node3D
var bases: Node3D
var out := "user://"
var only := ""
var cam := Camera3D.new()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	Save.path = "user://capture_base_crew.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false  # Needs --fixed-fps 60: nothing is drawn in between.
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	bases = p.player_bases
	var spot: Vector3 = Places.stand([&"camp", 160.0, 120.0])
	stand(spot, 0.0)
	await ticks(4)
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases.walls_tier = 2
	for bay: String in LAYOUT:
		bases._bays[bay] = {"kind": LAYOUT[bay], "tier": 2}
	bases.nights_held = 8
	bases.stir = 460.0
	bases.fitted = {"wire": 1, "walk": 1, "floods": 1, "trench": 1, "gun": 2}
	bases._raise()
	cam.fov = 60.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	if only in ["", "night"]:
		await _night()
	if only in ["", "bag"]:
		await _bag()
	if only in ["", "truck"]:
		await _truck()
	Save.wipe()
	get_tree().quit()


func _at_hour(hour: float) -> void:
	var day: float = bases.watch.attacks.siege.day.call()
	p.zone.atmosphere._seconds = (floorf(p.zone.atmosphere._seconds / day) + hour / 24.0) * day
	p.zone.atmosphere.snap()


## A place in the base's own space, this high over the ground there.
func at(x: float, up: float, z: float) -> Vector3:
	var spot: Vector3 = bases.core_at() + Vector3(x, 0, z).rotated(Vector3.UP, bases._yaw)
	spot.y = Places.height_at(spot.x, spot.z) + up
	return spot


func crew() -> Crew:
	var siege: Siege = bases.watch.attacks.siege
	return siege.crews[0] if not siege.crews.is_empty() else null


## Where the truck is just now.
func truck_at() -> Vector3:
	for one in bases.watch.night.show.shown.values():
		if is_instance_valid(one.truck):
			return p.zone.to_local(one.truck.global_position)
	return Vector3(1e6, 0, 0)


func members() -> Array:
	return p.get_node(^"Raiders").raiders.filter(func(one: Node3D) -> bool: return is_instance_valid(one) and not one.dead)


func until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if done.call():
			return true
		await ticks(1)
	print("no longer waited for")
	return false


func _send(eta: float) -> void:
	var siege: Siege = bases.watch.attacks.siege
	for one: Crew in siege.crews.duplicate():
		one.quit()  # So that its people are free to be sent again.
	siege.crews.clear()
	siege.rows.clear()
	siege.begin_crew(0, 40)
	siege.rows[0]["eta"] = eta


## Beside somebody, on the side of the base or of the truck.
func _by(one: Node3D, back: float, aside: float, up := 1.5) -> void:
	var spot: Vector3 = p.zone.to_local(one.global_position)
	var ahead: Vector3 = -one.global_basis.z
	_look(spot + ahead * back + ahead.cross(Vector3.UP) * aside + Vector3.UP * up, spot + Vector3.UP * 1.0)


func _night() -> void:
	_at_hour(22.0)
	stand(at(2, 0, 3), bases._yaw)
	await shoot_own("night_0_yard")
	_send(9.0)
	await until(func() -> bool: return truck_at().distance_to(bases.core_at()) < 85.0, 20.0)
	_watch_from_wall()
	await ticks(20)
	await shoot_own("night_1_truck_comes")
	await until(func() -> bool: return crew().stage == Crew.Stage.WORK and members().size() >= 3, 30.0)
	await ticks(30)
	var side := Vector3(cos(crew().side), 0, sin(crew().side))
	var across := side.cross(Vector3.UP)
	_look(crew().stop - side * 7.0 + across * 6.0 + Vector3.UP * 2.0, crew().stop + Vector3.UP * 1.0)
	await shoot("night_2_out_of_the_truck")
	bases.turn_flood(crew().section / 7)
	await until(func() -> bool: return members().any(func(one: Node3D) -> bool: return one.busy_hands), 60.0)
	await ticks(20)
	for one: Node3D in members():
		if one.busy_hands:
			_by(one, 0.4, 3.2)
			await shoot("night_3_at_the_wall")
	await until(func() -> bool: return crew().fuse > 0.0, 20.0)
	var charge := Crew.charge_at(bases, crew().section, 1.9)
	_look(charge + across * 0.7 + Vector3.UP * 1.5, Crew.charge_at(bases, crew().section) + Vector3.UP * 0.9)
	await ticks(20)
	await shoot("night_4_charge")
	p.player.global_position = p.zone.to_global(Crew.charge_at(bases, crew().section, 1.6) + Vector3.UP * 0.1)
	var way := Crew.charge_at(bases, crew().section) - Crew.charge_at(bases, crew().section, 1.6)
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.camera_rig.pitch = -0.15
	await ticks(30)
	await shoot_own("night_5_pull_it")


func _bag() -> void:
	_at_hour(22.0)
	stand(at(-30, 0, -40), bases._yaw)
	_send(1.0)
	await until(func() -> bool: return crew().blasts > 0, 120.0)
	await until(func() -> bool: return crew().carrier > 0, 90.0)
	await ticks(150)
	for one: Node3D in members():
		if one.raider_id == crew().carrier:
			_by(one, 1.2, 2.6)
			await shoot("night_6_bag")
			_by(one, -2.2, 1.2)
			await shoot("night_7_bag_behind")
			one.show_hit()
			await ticks(9)
			for aside: float in [1.9, -1.9, 1.2, -1.2]:
				_by(one, 1.2, aside)
				if one._ray(one.global_position + Vector3.UP * 1.3, get_viewport().get_camera_3d().global_position).is_empty():
					break
			await shoot("night_9_bag_shot_at")
	for one: Node3D in members():
		if one.raider_id == crew().carrier:
			p.get_node(^"Raiders").hurt_raider(one, 40.0, 0)
	await ticks(90)
	if crew().bag.is_finite():
		_look(crew().bag + Vector3(1.6, 1.3, 1.2), crew().bag + Vector3.UP * 0.2)
		await shoot("night_8_bag_down")


## By day, for the look of it.
func _truck() -> void:
	_at_hour(9.0)
	stand(at(2, 0, 3), bases._yaw)
	_send(1.0)
	await until(func() -> bool: return crew().stage == Crew.Stage.WORK and members().size() >= crew().size, 30.0)
	for one: Node3D in members():
		p.get_node(^"Raiders").hurt_raider(one, 40.0, 0)
	await ticks(120)
	var side := Vector3(cos(crew().side), 0, sin(crew().side))
	var across := side.cross(Vector3.UP)
	for i in 3:
		var way: Vector3 = [side + across, across - side, -side * 0.3 - across][i]
		_look(crew().stop + way.normalized() * 6.5 + Vector3.UP * 2.0, crew().stop + Vector3.UP * 0.8)
		await shoot("truck_%d" % (i + 1))
	stand(crew().stop + side * 3.4, atan2(side.x, side.z))
	p.player.camera_rig.pitch = -0.2
	await ticks(40)
	await shoot_own("truck_4_search")


func _watch_from_wall() -> void:
	var best := 0
	var least := INF
	for i in Catalog.SECTIONS:
		var far: float = bases.part_spot("w%d" % i).distance_to(truck_at())
		if is_finite(bases.deck_top(i)) and far < least:
			least = far
			best = i
	_on_deck(best)


func _on_deck(section: int) -> void:
	var way := Catalog.section_out(section).rotated(Vector3.UP, bases._yaw)
	var on: Vector3 = bases.part_spot("w%d" % section) - way * 0.7
	on.y = bases.deck_top(section) + 0.1
	p.player.global_position = p.zone.to_global(on)
	p.player.velocity = Vector3.ZERO
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.camera_rig.pitch = -0.12


func stand(spot: Vector3, yaw: float) -> void:
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p.player.camera_rig.yaw = yaw
	p._snap_footing()


func _look(from: Vector3, to: Vector3) -> void:
	cam.current = true
	cam.look_at_from_position(p.zone.to_global(from), p.zone.to_global(to))
	cam.force_update_transform()


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		await get_tree().physics_frame


func shoot_own(title: String) -> void:
	p.player.camera_rig.camera.current = true
	await shoot(title)


func shoot(title: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
	RenderingServer.render_loop_enabled = false
