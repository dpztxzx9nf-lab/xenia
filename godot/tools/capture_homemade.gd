extends Node
## Stills of the homemade weapons: the bottle on guns in both views, the backpack with what goes into
## each, and what it takes lying on the ground.
## xvfb-run godot --path godot --resolution 1280x720 --fixed-fps 60 res://tools/capture_homemade.tscn -- --no-signin --out=<folder>

const Places := preload("res://scripts/world_gen/live_places.gd")
const Goods := preload("res://scripts/world_gen/interactive_props/logistics_meshes.gd")

var p: Node3D
var out := "user://"
var _hidden: Array[CanvasLayer] = []


func _ready() -> void:
	RenderingServer.render_loop_enabled = false  # Undrawn frames are short, so this needs --fixed-fps.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Boot.camera_first_person = true
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	p.zone.atmosphere.set_time_of_day(15.5)
	p.zone.atmosphere.snap()
	var spot: Vector3 = Places.stand([&"main_street", 0.0, 6.0])
	spot.y = p.zone.field.height_at(spot.x, spot.z) + 0.2
	p.player.global_position = p.zone.to_global(spot)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await _wait(80)
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	for row: Array in [["nails", 2], ["pipe", 1], ["soda_bottle", 3], ["duct_tape", 2], ["part_bottle", 2]]:
		pack.add(row[0], row[1])
	p.trading.scrap = 40
	p.player.take_weapon("baseball_bat", 0)
	for kind: String in ["glock", "m4"]:
		p.player.take_weapon(kind, 3)
		WeaponBuild.set_field(kind, ["bottle"])
		p.player.equip_weapon("glock" if kind == "m4" else "baseball_bat")
		p.player.equip_weapon(kind)
		await _shot("bottle-%s" % kind, 70)
		Input.action_press("weapon_aim")
		await _shot("bottle-%s-aim" % kind, 50)
		Input.action_release("weapon_aim")
		await _beside("bottle-%s-body" % kind)
	p.hud.kit._open_pack()
	var sheet: Node = p.hud.kit.sheet
	for i in pack.slots.size():
		if pack.slots[i]["id"] in ["pipe", "nails", "part_bottle"]:
			sheet._choose(sheet._cells.find_custom(func(cell: Dictionary) -> bool: return cell["index"] == i and cell["kind"] == sheet.Kind.PACK))
			await _shot("pack-%s" % pack.slots[i]["id"], 14)
	p.hud.kit._close_pack()
	_hide_hud()
	var at := 0
	for id: String in ["nails", "pipe", "soda_bottle", "part_bottle"]:
		var thing := Goods.make(id)
		p.add_child(thing)
		thing.global_position = _ground(p.player.global_position + Vector3(-1.05 + 0.62 * at, 0.0, -9.0))
		thing.rotation.y = 0.5
		at += 1
	await _from(p.player.global_position + Vector3(0.0, 1.0, -7.2), p.player.global_position + Vector3(-0.1, 0.05, -9.0), "found")
	get_tree().quit()


func _hide_hud() -> void:
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			_hidden.append(layer)


func _ground(at: Vector3) -> Vector3:
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 4.0, 1))
	return hit.get("position", at)


func _beside(title: String) -> void:
	p.player.camera_rig.set_first_person(false)
	Input.action_press("weapon_aim")
	await _wait(60)
	var body: Node3D = p.player.humanoid
	var front: Vector3 = body.gun_point(Vector3.RIGHT) - body.gun_point(Vector3.ZERO)
	front.y = 0.0
	front = front.normalized()
	var mid: Vector3 = p.player.global_position + Vector3.UP * 1.3 + front * 0.3
	# The body turns to whichever camera is on, so everything stands still for this one.
	p.process_mode = Node.PROCESS_MODE_DISABLED
	await _from(mid + (front * 0.58 - front.cross(Vector3.UP) * 0.81) * 2.4 + Vector3.UP * 0.1, mid, title)
	p.process_mode = Node.PROCESS_MODE_INHERIT
	Input.action_release("weapon_aim")
	p.player.camera_rig.set_first_person(true)
	await _wait(30)


func _from(at: Vector3, to: Vector3, title: String) -> void:
	var eye := Camera3D.new()
	eye.fov = 38.0
	add_child(eye)
	eye.look_at_from_position(at, to)
	var was := get_viewport().get_camera_3d()
	eye.make_current()
	_hide_hud()
	await _shot(title, 3)
	for layer in _hidden:
		layer.visible = true
	_hidden.clear()
	was.make_current()
	eye.queue_free()


func _wait(count: int) -> void:
	for i in count:
		p.player.health = p.player.max_health
		await get_tree().physics_frame


func _shot(title: String, after: int) -> void:
	await _wait(after)
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(title + ".jpg"), 0.93)
	RenderingServer.render_loop_enabled = false
