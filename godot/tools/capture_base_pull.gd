extends Node
## Stills of what gives a base away: the yard at night with its lamps lit and put out, and the base
## screen that says how far it is noticed and by what.
## godot --path godot --resolution 1920x1080 --fixed-fps 60 res://tools/capture_base_pull.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Siege := preload("res://scripts/player_bases/base_siege.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")

const LAYOUT := {"0": "turret", "1": "armory", "2": "gunsmith", "3": "turret", "5": "vault", "6": "generator", "8": "home", "9": "tower"}

var p: Node3D
var bases: Node3D
var siege: Siege
var out := "user://"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Save.path = "user://capture_base_pull.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false  # Needs --fixed-fps 60: nothing is drawn in between.
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	bases = p.player_bases
	siege = bases.watch.attacks.siege
	var spot: Vector3 = Places.stand([&"camp", 160.0, 120.0])
	await stand(spot, 0.0)
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases.walls_tier = 2
	for bay: String in LAYOUT:
		bases._bays[bay] = {"kind": LAYOUT[bay], "tier": 2}
	bases.nights_held = 2
	bases.stir = 460.0
	bases.fitted = {"wire": 1, "siren": 1}
	bases.stash_hardware = 90
	bases.stash_scrap = 240
	bases._raise()
	var core: Vector3 = bases.core_at()
	p.zone.atmosphere._seconds = 0.94 * float(siege.day.call())
	p.zone.atmosphere.snap()
	await stand(core + Vector3(6, 0, 27).rotated(Vector3.UP, bases._yaw), bases._yaw + 0.3)
	await ticks(200)
	await shoot("1_lit")
	bases.toggle_lamps()
	await ticks(200)
	await shoot("2_lamps_out")
	bases.toggle_lamps()
	bases.smell()
	siege._count = 0.0
	await ticks(30)
	bases.builder.show_builder(bases)
	await ticks(10)
	await shoot("3_screen")
	Save.wipe()
	get_tree().quit()


func ticks(count: int) -> void:
	for i in count:
		if p.player:
			p.player.health = 100.0
		await get_tree().physics_frame


func until(done: Callable, most: int) -> bool:
	for i in most:
		if done.call():
			return true
		await ticks(1)
	print("gave up waiting")
	return false


func stand(spot: Vector3, yaw: float) -> void:
	p.player.global_position = p._open_ground(spot)
	p.player.velocity = Vector3.ZERO
	p.player.look_yaw = yaw
	p.player.camera_rig.yaw = yaw
	p._snap_footing()
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)


func shoot(called: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		p.player.health = 100.0
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(called + ".jpg"), 0.92)
	print("WROTE ", called)
	RenderingServer.render_loop_enabled = false
