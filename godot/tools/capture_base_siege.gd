extends Node
## Stills of the horde of the night, as the player sees it: the warning, the walls with wire and a
## siren, the fight, the crate after it, and the plan of the base with what a held night teaches.
## godot --path godot --resolution 1920x1080 --fixed-fps 60 res://tools/capture_base_siege.tscn -- --no-signin --out=<folder>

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
	Save.path = "user://capture_base_siege.json"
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
	bases.stash_hardware = 900
	bases.stash_scrap = 240
	bases._raise()
	var core: Vector3 = bases.core_at()
	var day: float = siege.day.call()
	var night := floori(p.zone.atmosphere._seconds / day)
	while Siege.Crew.comes(core, night, bases.nights_held):
		night += 1  # People come on that one. See capture_base_crew.gd.
	p.zone.atmosphere._seconds = Siege.arrives(core, night, day) - Siege.lead_of(bases) - 1.0
	p.zone.atmosphere.snap()
	var gate := core + Vector3(0, 0, 30).rotated(Vector3.UP, bases._yaw)
	await stand(gate + Vector3(4, 0, 6), bases._yaw)
	if not await until(func() -> bool: return siege.rows.has(0) and siege.rows[0].get("slot", -1) >= 0, 400):
		print("no horde: ", siege.rows)
		get_tree().quit(1)
		return
	var news: Node = p.find_child("WorldNews", true, false)
	await until(func() -> bool: return news.spoken.has("raid_horde"), 1500)
	await ticks(60)
	await shoot("1_warning")
	var way := _way()
	bring(100.0)
	await stand(core + way * 22.0 + way.cross(Vector3.UP) * 5.0, atan2(-way.x, -way.z))
	await until(func() -> bool: return _near(core + way * 24.0, 9.0) >= 5, 2400)
	await shoot("2_horde_at_the_wire")
	await until(func() -> bool: kill_all(); return siege.rows.get(0, {}).get("phase", -1) == Siege.Phase.HELD, 9000)
	await ticks(150)
	await shoot("3_held")
	await until(func() -> bool: return bases.watch.night._shown.size() == 1 and bases.watch.night._shown.values()[0].waits(), 3000)
	var at: Vector3 = siege.crates[0]["at"]
	var back := (at - core).slide(Vector3.UP).normalized()
	await stand(at + back * 4.5, atan2(back.x, back.z))
	await ticks(60)
	await shoot("4_relief_crate")
	bases.watch.night._shown.values()[0].begin_unlock()
	await until(func() -> bool: return siege.crates[0]["open"], 500)
	await ticks(90)
	await shoot("5_opened")
	bases.fitted = {}
	bases.nights_held = 3
	bases.builder.show_builder(bases)
	await ticks(10)
	await shoot("6_plan")
	Save.wipe()
	get_tree().quit()


func _way() -> Vector3:
	return (p.hordes.row(siege.rows[0]["slot"])["at"] - bases.core_at()).slide(Vector3.UP).normalized()


func _near(spot: Vector3, reach: float) -> int:
	return p._zombies.values().filter(func(each: Node3D) -> bool: return is_instance_valid(each) and not each.dead and Attacks._flat(p.zone.to_local(each.global_position), spot) < reach).size()


func bring(gap: float) -> void:
	var at: Vector3 = bases.core_at() + _way() * gap
	p.hordes.row(siege.rows[0]["slot"])["at"] = Vector3(at.x, Places.height_at(at.x, at.z), at.z)


func kill_all() -> void:
	for each: Node3D in p._zombies.values():
		if is_instance_valid(each) and not each.dead:
			for i in 3:
				p._land_hit(0, each.arena_id, 6.0, Zombie.Zone.BODY)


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
