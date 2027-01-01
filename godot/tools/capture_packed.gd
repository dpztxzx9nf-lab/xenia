extends Node
## Stills of a building full of infected: from the street, its door, its rooms and the pack in it, and
## then while it burns.
## godot --path godot --resolution 1280x720 --fixed-fps 60 res://tools/capture_packed.tscn -- --no-signin --out=<folder>
## With --only=street,door,hall,upstairs,pack,fire it makes those of them, and with --hour=22 at that hour.

const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")
const WHAT := &"lodging"
const PAD := &"desert_rose_motel"
## [the eye, what it looks at], in the building's own space.
const SHOTS := {
	"street": [Vector3(7.0, 1.7, 15.0), Vector3(0, 2.6, 2.0)], "door": [Vector3(1.5, 1.6, 8.0), Vector3(0.0, 0.9, 4.4)],
	"hall": [Vector3(0.0, 1.75, 4.0), Vector3(0.6, 1.1, -1.0)], "upstairs": [Vector3(4.4, 5.0, 3.6), Vector3(-0.5, 4.2, -1.5)],
	"pack": [Vector3(2.4, 4.9, -1.6), Vector3.ZERO], "fire": [Vector3(7.0, 1.7, 15.0), Vector3(0, 2.6, 2.0)],
}

var p: Node3D
var out := "user://"


func _ready() -> void:
	var only := PackedStringArray(SHOTS.keys())
	var hour := 13.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--hour="):
			hour = float(arg.trim_prefix("--hour="))
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		if not p._packs[i].get("horde", false):
			p._packs[i]["rest"] = 1e9
	for slot: int in p.hordes.bands.keys():
		p.hordes.end(slot)
	var house: Houses.House = Houses.all()[Houses.all().find_custom(func(one: Houses.House) -> bool: return one.pad == PAD and one.what == WHAT)]
	var slot: int = p.hordes.fill(house, 0.75)
	var spot: Vector3 = house.stand * Vector3(4.0, 0.2, 24.0)
	p.player.global_position = p._open_ground(spot)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	p.player.set_physics_process(false)
	p.player.visible = false
	await ticks(200)
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.near = 0.05
	camera.fov = 70.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	p.zone.atmosphere.set_time_of_day(hour)
	for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	for shot in only:
		if shot == "fire":
			p.throwables._on_bottle_shattered(p.zone.to_global(house.stand * Vector3(0, 0.3, 2.6)), Vector3.UP, null)
			await ticks(520)
		var eye: Vector3 = house.stand * (SHOTS[shot][0] as Vector3)
		var to: Vector3 = house.stand * (SHOTS[shot][1] as Vector3) if shot != "pack" else house.bag
		camera.global_position = p.zone.to_global(eye)
		camera.look_at(p.zone.to_global(to))
		camera.make_current()
		RenderingServer.render_loop_enabled = true
		await ticks(6)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("packed_%s_%d.png" % [shot, hour]))
		RenderingServer.render_loop_enabled = false
		print("WROTE ", shot, " up ", p.hordes.row(slot)["left"])
	get_tree().quit()


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		p.player.set_meta(&"exposure", 0.0)
		await get_tree().physics_frame
