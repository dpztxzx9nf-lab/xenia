extends Node
## Stills of weapons in the hands of a playable skin, in the open world by day.
## godot --path godot --resolution 1280x720 --fixed-fps 60 res://tools/capture_held_weapons.tscn -- --no-signin --out=<folder> --of=mp5,aug --skin=<crew skin>
## Add --only=body, eye, aim or reload for one of the four pictures of each. A hand weapon also has
## swing, as the player sees it, and strike, from the side.

const Melee := preload("res://scripts/melee.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D
var _hidden: Array[CanvasLayer] = []


func _said(name_: String, otherwise: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name_):
			return arg.get_slice("=", 1)
	return otherwise


func _ready() -> void:
	# Undrawn frames are short, so this needs --fixed-fps.
	RenderingServer.render_loop_enabled = false
	Boot.player_tint = _said("skin", "")
	Boot.camera_first_person = true
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	print("IN at ", Time.get_ticks_msec())
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	p.zone.atmosphere.set_time_of_day(float(_said("hour", "15.5")))
	p.zone.atmosphere.snap()
	var spot: Vector3 = Places.stand([&"main_street", 0.0, 6.0])
	spot.y = p.zone.field.height_at(spot.x, spot.z) + 0.2
	p.player.global_position = p.zone.to_global(spot)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	print("READY at ", Time.get_ticks_msec())
	await _wait(60, 20)
	print("SETTLED at ", Time.get_ticks_msec())
	var side := Camera3D.new()
	side.fov = 34.0
	add_child(side)
	for kind in _said("of", "m4").split(","):
		p.player.give_weapon(kind)
		await _wait(70)
		for view in _said("only", "eye,aim,reload,body").split(","):
			_show_hud(view not in ["body", "strike"])
			match view:
				"aim":
					Input.action_press("weapon_aim")
					await _wait(50)
				"reload":
					p.player._ammo[kind]["mag"] = 0
					p.player._start_reload()
					await _wait(int(p.player.reload_time() * 60.0 * float(_said("at", "0.47"))))
				"swing":
					p.player.humanoid.swing()
					await _wait(int(Melee.contact(kind) * 60.0) - 1)
				"body", "strike":
					await _set_eye(false)
					if _said("aimed", "1") == "1":
						Input.action_press("weapon_aim")
						await _wait(40)
					var up: Vector3 = Boot.surface_up(p.player.global_position)
					var body: Node3D = p.player.humanoid
					var front: Vector3 = body.gun_point(Vector3.RIGHT) - body.gun_point(Vector3.ZERO)
					if Melee.has(kind):
						front = -p.player.global_basis.z
						if view == "strike":
							Input.action_release("weapon_aim")
							p.player.humanoid.swing()
							await _wait(int(Melee.contact(kind) * 60.0) - 1)
					front = (front - up * front.dot(up)).normalized()
					var right := front.cross(up)
					var mid: Vector3 = p.player.global_position + up * 1.18 + front * 0.18
					# The body turns to whichever camera is on, so everything stands still for this one.
					p.process_mode = Node.PROCESS_MODE_DISABLED
					_show_hud(false)
					side.make_current()
					for turn in _said("turns", "-0.95").split(","):
						side.look_at_from_position(mid + (front * cos(float(turn)) + right * sin(float(turn))) * float(_said("away", "2.1")) + up * 0.15, mid + up * 0.16, up)
						if turn != _said("turns", "-0.95").split(",")[-1]:
							await _take("%s-body%s" % [kind, turn])
			await _take("%s-%s" % [kind, view])
			Input.action_release("weapon_aim")
			if view == "reload":
				await _wait(int(p.player.reload_time() * 60.0) + 20)
			if view in ["body", "strike"]:
				side.clear_current()
				p.process_mode = Node.PROCESS_MODE_INHERIT
				await _set_eye(true)
			await _wait(30)
	get_tree().quit()


func _set_eye(on: bool) -> void:
	p.player.camera_rig.set_first_person(on)
	await _wait(50)


func _show_hud(on: bool) -> void:
	if on:
		for layer in _hidden:
			layer.visible = true
		_hidden.clear()
		return
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			_hidden.append(layer)


func _take(called: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
		if not _hidden.is_empty():
			_show_hud(false)
	get_viewport().get_texture().get_image().save_jpg(_said("out", "user://").path_join(called + ".jpg"), 0.93)
	RenderingServer.render_loop_enabled = false
	print("WROTE %s at %.0f s" % [called, Time.get_ticks_msec() / 1000.0])


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = 100.0
		p.player.look_yaw = 0.0
		p.player.camera_rig.yaw = 0.0
		p.player.camera_rig.pitch = -0.02
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)
