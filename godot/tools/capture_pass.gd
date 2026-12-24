extends Node
## Daytime stills of Rocky Mountain Pass and frames for one unbroken drive through it, from
## the south side of the gorge, over the bridge and round the switchbacks:
## godot --path godot --resolution 1920x1080 res://tools/capture_pass.tscn -- --no-signin
##   --out=<folder> [--only=01,04] [--frames=<folder>] [--seconds=15]
##
## Stills use a free camera with the on-screen panels hidden, except for the map.

const FPS := 24.0
const SHOTS := {
	"01_pass_transition": [Vector3(-39, 5.6, -322), Vector3(-58, 11.0, -470), 62.0],
	"02_gorge_bridge": [Vector3(72, 4.5, -724), Vector3(24, 4.5, -712), 64.0],
	"03_lookout_and_lodge": [Vector3(24, 56.0, -996), Vector3(96, 61.0, -1056), 46.0],
}

var p: Node3D
var hills: Node3D
var camera: Camera3D
var out := "user://"
var frames := ""
var seconds := 15.0
var only := PackedStringArray()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var part := arg.split("=")
		match part[0]:
			"--out": out = part[1]
			"--frames": frames = part[1]
			"--seconds": seconds = float(part[1])
			"--only": only = part[1].split(",")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 9999.0
	hills = p.zone.streamer.regions[0]
	camera = Camera3D.new()
	camera.far = 20000.0
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2  # Without the pins of the corner map.
	add_child(camera)
	for shot: String in SHOTS:
		if _wanted(shot):
			await _still(shot)
	if _wanted("04_expanded_map"):
		await _map()
	if frames != "":
		await _drive()
	get_tree().quit()


func _wanted(shot: String) -> bool:
	if only.is_empty():
		return true
	for part in only:
		if shot.begins_with(part):
			return true
	return false


func _hud(shown: bool) -> void:
	get_viewport().canvas_cull_mask = 0xFFFFFFFF if shown else 0


func _stand(spot: Vector3, yaw := 0.0) -> void:
	p.player.global_position = p.zone.to_global(Vector3(spot.x, p.zone.height_at(spot.x, spot.z) + 0.05, spot.z))
	p.player.velocity = Vector3.ZERO
	p.player.camera_rig.yaw = yaw
	p.player.look_yaw = yaw
	p.zone.streamer.flush()


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(path)
	print("WROTE ", path.get_file(), " ", image.get_size())


func _still(shot: String) -> void:
	var from: Vector3 = SHOTS[shot][0]
	_stand({"01_pass_transition": Vector3(-46.5, 0, -334), "02_gorge_bridge": Vector3(41.5, 0, -680), "03_lookout_and_lodge": Vector3(45, 0, -1010)}[shot], -0.4)
	if shot == "01_pass_transition":
		_park("crossroads", Vector3(-52.2, 0.05, -340), 0.0)
	camera.fov = SHOTS[shot][2]
	camera.look_at_from_position(p.zone.to_global(from), p.zone.to_global(SHOTS[shot][1]))
	camera.make_current()
	_hud(false)
	for i in 4:
		await get_tree().process_frame
	await _save(out.path_join(shot + ".png"))
	_hud(true)


func _park(id: String, spot: Vector3, yaw: float) -> void:
	var buggy: Node3D = p.buggies[id]
	buggy.global_transform = Transform3D(Basis(Vector3.UP, yaw), p.zone.to_global(spot))
	buggy.settle()
	buggy.reset_physics_interpolation()


func _map() -> void:
	_stand(Vector3(23, 0, -700), 0.0)
	p._set_map_open(true)
	for i in 4:
		await get_tree().process_frame
	await _save(out.path_join("04_expanded_map.png"))
	p._set_map_open(false)


## A buggy on the real road, seen by a camera that follows it. Time moves one frame per
## picture, however long that picture takes to draw.
func _drive() -> void:
	DirAccess.make_dir_recursive_absolute(frames)
	_hud(false)
	var path: Array[Vector3] = []
	var z := -300.0
	while z > hills.SOUTH:
		path.append(Vector3(-50, 0.03, z))
		z -= 3.0
	path.append_array(hills.line)
	var buggy: Node3D = p.buggies["crossroads"]
	buggy.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().physics_interpolation = false
	var seated: Transform3D = buggy.global_transform.affine_inverse() * buggy.model.global_transform
	camera.make_current()
	camera.fov = 68.0
	var from: float = path.size() - hills.line.size() + hills._bridge_from - 14
	var to := from + 150.0
	var count := int(seconds * FPS)
	for i in count:
		var on := lerpf(from, to, float(i) / count)
		var at := _on(path, on)
		var way := (_on(path, on + 1.0) - _on(path, on - 1.0)).normalized()
		var side := Vector3(-way.z, 0, way.x).normalized()
		buggy.global_transform = Transform3D(Basis.looking_at(way), p.zone.to_global(at + side * _lane(at, side) + Vector3(0, 0.02, 0)))
		buggy.model.global_transform = buggy.global_transform * seated
		# The camera goes along the road too, some way behind, so it never cuts a corner.
		var eye := _on(path, on - 4.6) + Vector3(0, 5.6, 0)
		var ahead := (_on(path, on + 5.0) + _on(path, on + 2.0) + at) / 3.0
		camera.look_at_from_position(p.zone.to_global(eye), p.zone.to_global(ahead + Vector3(0, 1.8, 0)))
		p.player.global_position = buggy.global_position + Vector3(0, 0.4, 0)
		p.player.visible = false
		p.zone.streamer.flush()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(frames.path_join("%04d.jpg" % i), 0.93)
		await get_tree().process_frame
	print("FRAMES ", count)


func _on(path: Array[Vector3], at: float) -> Vector3:
	var i := clampi(int(at), 0, path.size() - 2)
	return path[i].lerp(path[i + 1], clampf(at - i, 0.0, 1.0))


## Keeps right, and moves over for a wreck.
func _lane(at: Vector3, side: Vector3) -> float:
	var over := 1.9
	for wreck: Vector3 in hills.WRECKS:
		var off := wreck - at
		if off.dot(side) > 0.0:
			over = minf(over, lerpf(-1.9, 1.9, smoothstep(9.0, 30.0, off.length())))
	return over
