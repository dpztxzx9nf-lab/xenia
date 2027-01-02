extends Node
## Stills of what held nights teach a base to build: the walkway by day, the floodlight and the
## burning trench by night, seen by the player on the walls and from outside.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_base_works.tscn -- --no-signin --out=<folder> [--only=day|night|gun]

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Works := preload("res://scripts/player_bases/base_works.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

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
	Save.path = "user://capture_base_works.json"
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
	if only == "gun":
		await _gun()
		Save.wipe()
		get_tree().quit()
		return
	if only != "night":
		await _day()
	if only != "day":
		await _night()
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


func _day() -> void:
	_at_hour(10.0)
	stand(at(2, 0, 3), bases._yaw)
	await ticks(120)
	_look(at(4.0, 2.6, 7.0), at(-9.0, 1.4, 13.5))
	await shoot("day_1_walkway")
	_look(at(-11.0, 2.3, -4.0), at(-13.0, 1.2, 7.0))
	await shoot("day_2_pole_and_drum")
	_look(at(-24.0, 5.0, 27.0), at(-8.0, 0.6, 14.0))
	await shoot("day_3_outside")
	_on_deck(9)
	await ticks(60)
	await shoot_own("day_4_on_it")


func _on_deck(section: int) -> void:
	var way := Catalog.section_out(section).rotated(Vector3.UP, bases._yaw)
	var on: Vector3 = bases.part_spot("w%d" % section) - way * 0.7
	on.y = bases.deck_top(section) + 0.1
	p.player.global_position = p.zone.to_global(on)
	p.player.velocity = Vector3.ZERO
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.camera_rig.pitch = -0.12


func _gun() -> void:
	_at_hour(17.0)
	var gun: Node3D = bases._guns_up.values()[0]
	p.player.global_position = gun.stand().origin + Vector3.UP * 0.05
	p.player.velocity = Vector3.ZERO
	await ticks(10)
	var attacks: Attacks = bases.watch.attacks
	attacks.rows[0] = Attacks._row(0, 0.0, 20.0)
	for i in 7:
		attacks._raise(bases, attacks.rows[0], at(4.0 + i * 1.6, 0.05, 27.0 + i % 3 * 2.0), Zombie.Kind.WALKER)
	print("on it: ", gun.attach(p.player))
	p.player.camera_rig.pitch = -0.22
	await ticks(40)
	for eyes: bool in [true, false]:
		p.player.camera_rig.set_first_person(eyes)
		await ticks(50)
		Input.action_press("attack")
		await ticks(9)
		await shoot("gun_%d_%s" % [1 + int(not eyes), "eye" if eyes else "shoulder"])
		Input.action_release("attack")
	var near := gun.global_transform
	_look(p.zone.to_local(near * Vector3(2.0, 1.9, 1.6)), p.zone.to_local(near * Vector3(0, 1.1, 0)))
	await shoot("gun_3_side")
	_look(p.zone.to_local(near * Vector3(-2.6, 1.4, -3.2)), p.zone.to_local(near * Vector3(0, 1.0, 0)))
	await shoot("gun_4_front")


func _night() -> void:
	_at_hour(23.0)
	_on_deck(9)
	bases.turn_flood(1)
	await ticks(60)
	var attacks: Attacks = bases.watch.attacks
	attacks.rows[0] = Attacks._row(0, 0.0, 20.0)
	for i in 9:
		attacks._raise(bases, attacks.rows[0], at(Works.DITCH + 2.0 + i % 4 * 2.1, 0.05, -7.0 + i * 1.7), Zombie.Kind.WALKER)
	bases._light(1)
	await ticks(150)
	await shoot_own("night_1_on_it")
	_look(at(30.0, 4.5, 17.0), at(16.0, 1.0, -1.0))
	await shoot("night_2_outside")
	_look(at(4.0, 3.2, -5.0), at(15.0, 2.0, 2.0))
	await shoot("night_3_yard")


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
