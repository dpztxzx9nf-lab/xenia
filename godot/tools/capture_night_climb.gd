extends Node
## Stills of infected that go over the wall of a base, from the yard and from beside the wall, one
## every few tenths of a second.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_night_climb.tscn -- --no-signin --out=<folder> [--tier=2]

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

const SECTION := 10

var p: Node3D
var bases: Node3D
var out := "user://"
var tier := 2
var cam: Camera3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--tier="):
			tier = int(arg.trim_prefix("--tier="))
	Save.path = "user://capture_night_climb.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false  # Needs --fixed-fps 60: nothing is drawn in between.
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	bases = p.player_bases
	var spot: Vector3 = Places.stand([&"camp", 160.0, 120.0])
	p.player.global_position = p._open_ground(spot)
	p._snap_footing()
	await ticks(4)
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases.walls_tier = tier
	for bay: String in {"4": "vault", "6": "generator"}:
		bases._bays[bay] = {"kind": {"4": "vault", "6": "generator"}[bay], "tier": 2}
	bases._raise()
	var core: Vector3 = bases.core_at()
	p.zone.atmosphere._seconds = floorf(p.zone.atmosphere._seconds / 2880.0) * 2880.0 + 2880.0 * 0.40
	p.zone.atmosphere.snap()
	p.player.global_position = p._open_ground(core + Vector3(2, 0, 4))
	await ticks(60)
	var attacks: Attacks = bases.watch.attacks
	attacks.rows[0] = Attacks._row(0, 0.0, 20.0)
	var away := Catalog.section_out(SECTION).rotated(Vector3.UP, bases._yaw)
	var along := away.cross(Vector3.UP)
	var wall: Vector3 = bases.part_spot("w%d" % SECTION)
	var one: CharacterBody3D
	for i in 4:
		var at := wall + away * (1.2 + 0.3 * (i % 2)) + along * (-1.2 + 0.8 * i)
		at.y = Places.height_at(at.x, at.z) + 0.05
		attacks._raise(bases, attacks.rows[0], at, Zombie.Kind.WALKER)
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	for i in 60 * 30:
		await ticks(1)
		for each: CharacterBody3D in attacks.rows[0]["held"].values():
			if each.climbing():
				one = each
		if one:
			break
	if one == null:
		print("nobody climbed")
		get_tree().quit(1)
		return
	await ticks(int(one.CLIMB_TIME * 60.0 * 0.5))
	for n in 9:
		var mid: Vector3 = wall + Vector3.UP * 1.6
		_look(mid - away * 4.2 + along * 3.0 + Vector3.UP * 0.9, mid)
		await shoot("in_%02d" % n)
		_look(mid + along * 4.4 + away * 3.2 + Vector3.UP * 0.8, mid)
		await shoot("side_%02d" % n)
		await ticks(9)
	Save.wipe()
	get_tree().quit()


func _look(from: Vector3, at: Vector3) -> void:
	cam.current = true
	cam.look_at_from_position(p.zone.to_global(from), p.zone.to_global(at))
	cam.force_update_transform()


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		await get_tree().physics_frame


func shoot(title: String) -> void:
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
