extends Node
## Stills of weapons in the hands of a playable skin, in the open world by day.
## godot --path godot --resolution 1280x720 --fixed-fps 60 res://tools/capture_held_weapons.tscn -- --no-signin --out=<folder> --of=mp5,aug --skin=<crew skin>
## Add --only=body, eye, aim or reload for one of the four pictures of each. A hand weapon also has
## swing, as the player sees it, and strike, from the side. A flamethrower has spray, as the player sees
## it, and burn, from the side, with infected in front of it. tank is a tank of
## propane in both hands.

const Melee := preload("res://scripts/melee.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const BESIDE := ["body", "strike", "burn", "tank"]  # Seen from the side, without the HUD.

var _pitch := -0.02  # Of the view.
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
		p.player.set_loot_rarity(kind, int(_said("condition", "4")))  # Clean, unless told otherwise.
		await _wait(70)
		for view in _said("only", "eye,aim,reload,body").split(","):
			_show_hud(view not in BESIDE)
			if kind == "bow" and view in ["aim", "drawn", "body"]:
				Input.action_press("attack")
				await _wait(50)
			match view:
				"aim":
					Input.action_press("weapon_aim")
					await _wait(50)
				"reload":
					p.player._ammo[kind]["mag"] = 0
					p.player._start_reload()
					await _wait(int(p.player.reload_time() * 60.0 * float(_said("at", "0.47"))))
				"spray":
					await _spray()
				"stuck":  # An arrow in one of the infected, who has come close.
					_pitch = -0.20
					var ahead: Vector3 = (p.player.cam_forward as Vector3).slide(Vector3.UP).normalized()
					p._make_zombie(p._next_id, p.player.global_position + ahead * 2.6, false, 0, false, 0)
					p._next_id += 1
					Input.action_press("weapon_aim")
					Input.action_press("attack")
					await _wait(50)
					Input.action_release("attack")
					await _wait(20)
				"cycle":  # A bolt, pump or lever half way through its stroke.
					Input.action_press("attack")
					await _wait(int(Weapons.cycle_time(kind) * 60.0 * 0.42))
					Input.action_release("attack")
				"swing":
					p.player.humanoid.swing()
					await _wait(int(Melee.contact(kind) * 60.0) - 1)
				"body", "strike", "burn", "tank":
					await _set_eye(false)
					if _said("aimed", "1") == "1":
						Input.action_press("weapon_aim")
						await _wait(40)
					if view == "burn":
						await _spray()
					var held: bool = view == "tank"
					if held:
						Input.action_release("weapon_aim")
						var me: Vector3 = p.zone.to_local(p.player.global_position)
						p.propane.pick_up(p.propane._stand(me + Vector3(0.7, 0, 0), 0.0, false, Vector3.UP))
						await _wait(50)
					var up: Vector3 = Boot.surface_up(p.player.global_position)
					var body: Node3D = p.player.humanoid
					var front: Vector3 = body.gun_point(Vector3.RIGHT) - body.gun_point(Vector3.ZERO)
					if Melee.has(kind):
						front = -p.player.global_basis.z
						if view == "strike":
							Input.action_release("weapon_aim")
							p.player.humanoid.swing()
							await _wait(int(Melee.contact(kind) * 60.0) - 1)
					if held:
						front = -p.player.global_basis.z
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
			_pitch = -0.02
			Input.action_release("weapon_aim")
			Input.action_release("attack")
			if view == "reload":
				await _wait(int(p.player.reload_time() * 60.0) + 20)
			if view in BESIDE:
				side.clear_current()
				p.process_mode = Node.PROCESS_MODE_INHERIT
				p.propane.put_down()
				await _set_eye(true)
			await _wait(30)
	get_tree().quit()


## Three infected walk in, and are met with fire.
func _spray() -> void:
	var me: Node3D = p.player
	var ahead: Vector3 = (me.cam_forward as Vector3).slide(Vector3.UP).normalized()
	for row: Array in [[4.6, -0.9], [5.8, 0.7], [7.0, -0.2]]:
		p._make_zombie(p._next_id, me.global_position + ahead * row[0] + ahead.cross(Vector3.UP) * row[1], false, 0, false, 0)
		p._next_id += 1
	await _wait(20)
	Input.action_press("attack")
	await _wait(int(float(_said("for", "0.9")) * 60.0))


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
		p.player.camera_rig.pitch = _pitch
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)
