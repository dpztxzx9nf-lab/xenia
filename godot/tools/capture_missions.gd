extends Node
## Stills of the places of the missions and of what a player sees there.
## godot --path godot --resolution 1280x720 res://tools/capture_missions.tscn -- --no-signin --out=<folder> --what=<leg>,..|map|call|note|journal|fps

const Stories := preload("res://scripts/missions/stories.gd")
const Plan := Stories.Plan
## Leg -> [[where to stand, in the space of the place, tilt, third person]].
const VIEWS := {
	0: [[Vector3(1.6, 0, 3.2), -0.3], [Vector3(-6, 0, 11), 0.0]],
	1: [[Vector3(0.0, 0, 0.85), -0.45], [Vector3(0.9, 0, 1.7), -0.2]],
	2: [[Vector3(0.15, 0, 1.3), 0.0], [Vector3(1.4, 0, 5.2), 0.0], [Vector3(-8.5, 0, -2.5), -0.1]],
	3: [[Vector3(0, 0, 4.5), 0.0]],
	4: [[Vector3(0.0, 0, 1.7), -0.25], [Vector3(0.6, 0, 4.4), 0.0]],
	5: [[Vector3(0.3, 0, 2.0), 0.0], [Vector3(-1.2, 0, 3.4), 0.0]],
	32: [[Vector3(0.0, 0, 1.55), -0.5], [Vector3(2.5, 0, 6.0), -0.1]],
	33: [[Vector3(0.7, 0, 1.6), -0.15], [Vector3(-3.0, 0, 5.0), 0.0]],
	34: [[Vector3(1.6, 0, 2.6), -0.35], [Vector3(4.0, 0, 9.0), 0.0]],
	35: [[Vector3(-0.8, 0, 1.6), -0.15]],
	36: [[Vector3(0.2, 0, 1.6), 0.0], [Vector3(-4.0, 0, 6.5), 0.1], [Vector3(9.0, 0, 18.0), 0.1], [Vector3(30.0, 0, 70.0), 0.05]],
	48: [[Vector3(0.0, 0, 1.0), -0.6], [Vector3(1.6, 0, 3.0), -0.2]],
	49: [[Vector3(0.3, 0, 1.5), -0.05], [Vector3(1.6, 0, 3.6), 0.0], [Vector3(-0.7, 0, 0.4), -0.04]],
	50: [[Vector3(0.0, 0, 1.6), -0.35], [Vector3(-1.2, 0, 5.0), 0.0]],
	64: [[Vector3(0.2, 0, 1.5), 0.0], [Vector3(2.5, 0, 7.0), 0.0]],
	65: [[Vector3(0.7, 0, 3.0), -0.35], [Vector3(2.5, 0, 6.5), -0.1]],
	66: [[Vector3(0.6, 0, 3.4), -0.05], [Vector3(-3.0, 0, 9.0), 0.1], [Vector3(-3.0, 0, 9.0), 0.1]],
	81: [[Vector3(0.0, 0, 1.0), -0.55], [Vector3(1.2, 0, 6.5), 0.0]],
	96: [[Vector3(0.0, 0, 1.1), -0.5], [Vector3(2.0, 0, 5.0), -0.1]],
	97: [[Vector3(0.0, 0, 1.1), -0.5], [Vector3(1.0, 0, 3.4), -0.15]],
	98: [[Vector3(0.2, 0, 2.2), -0.4], [Vector3(-7.0, 0, 5.0), 0.0], [Vector3(0.2, 0, 2.2), -0.4]],
	99: [[Vector3(0.2, 0, 2.0), -0.45]],
	100: [[Vector3(0.2, 0, 2.4), -0.05], [Vector3(-4.0, 0, 8.0), 0.0], [Vector3(0.2, 0, 2.4), -0.15]],
	112: [[Vector3(0.0, 0, 1.5), -0.4], [Vector3(-2.0, 0, 3.4), -0.1]],
	113: [[Vector3(0.0, 0, 1.7), -0.05], [Vector3(1.0, 0, 4.4), 0.0], [Vector3(0.0, 0, 1.7), -0.05]],
	129: [[Vector3(0.1, 0, 1.6), -0.45], [Vector3(-2.0, 0, 6.0), -0.1]],
	130: [[Vector3(0.1, 0, 1.3), -0.5]],
	131: [[Vector3(0.1, 0, 1.6), -0.1], [Vector3(-1.5, 0, 6.0), 0.1], [Vector3(0.1, 0, 1.6), -0.1]],
	132: [[Vector3(0.2, 0, 1.8), -0.05], [Vector3(2.5, 0, 6.5), 0.1], [Vector3(-9.0, 0, 9.0), 0.1]],
	144: [[Vector3(0.1, 0, 1.3), -0.2], [Vector3(-2.0, 0, 3.5), -0.05]],
	145: [[Vector3(0.1, 0, 1.3), -0.35]],
	147: [[Vector3(-0.9, 0, -1.2), -0.7]],
	149: [[Vector3(0.3, 0, 1.9), -0.4], [Vector3(0.8, 0, 4.0), -0.1], [Vector3(0.45, 0, 1.3), -0.5]],
	161: [[Vector3(0.2, 0, 1.5), -0.5], [Vector3(1.2, 0, 3.6), -0.15]],
	163: [[Vector3(0.3, 0, 1.9), -0.35], [Vector3(1.9, 0, 3.9), 0.0], [Vector3(-3.0, 0, 7.0), 0.0]],
	164: [[Vector3(0.3, 0, 1.7), -0.5]],
	176: [[Vector3(1.5, 0, 1.0), -0.5], [Vector3(2.4, 0, 2.6), -0.25]],
	177: [[Vector3(1.2, 0, 1.0), -0.6]],
	178: [[Vector3(0.2, 0, 1.9), -0.35], [Vector3(2.6, 0, 4.0), -0.1]],
	179: [[Vector3(1.5, 0, 1.4), -0.5]],
	180: [[Vector3(0.2, 0, 1.7), 0.0], [Vector3(-3.5, 0, 6.5), 0.05]],
	181: [[Vector3(0.0, 0, 1.5), -0.1], [Vector3(-2.0, 0, 5.5), 0.05]],
	114: [[Vector3(0.9, 0, 2.2), -0.3], [Vector3(-3.0, 0, 6.0), 0.0], [Vector3(0.9, 0, 2.4), -0.3]],
	82: [[Vector3(1.3, 0, 0.3), -0.5], [Vector3(4.6, 0, 0.4), 0.05]],
}

var p: Node3D
var s: Stories
var out := "user://"
var what := "0"
var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--what="):
			what = arg.trim_prefix("--what=")
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_missions")
	Stories.Save.path = "user://capture_missions_%s.json" % what
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Stories.Save.path))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	p.zone.atmosphere._seconds = 1440.0
	s = p.stories
	match what:
		"call":
			await _wait(60)
			s.call_out(0)
			await _wait(150)
			await _shoot("call")
		"map", "globe":
			for leg: int in [33, 36]:
				_come_to(leg)
			await _stand(35, Vector3(1.0, 0, 2.0))
			p._set_map_open(true)
			for map: Node in p.find_children("*", "Control", true, false):
				if map.has_method("show_flat"):
					map.show_flat(what == "map")
			for i in 4:
				await _wait(40, 60)  # The ball is painted on another thread,
				RenderingServer.render_loop_enabled = true
				for k in 3:
					await RenderingServer.frame_post_draw  # and drawn into a view of its own.
				RenderingServer.render_loop_enabled = false
			await _shoot(what)
		"bearing":
			_come_to(33)
			await _stand(33, Vector3(0.3, 0, 1.5))
			s.hands.begin(33)
			for i in 40:
				_yaw += angle_difference(s.hands.look_yaw(), Stories.Hands.yaw_to(33) - 0.02)
				await _wait(6)
			await _shoot("bearing")
			_yaw += 0.5
			await _wait(40)
			await _shoot("bearing-off")
		"note", "journal":
			s.steps[0] = 3 if what == "journal" else 0
			await _stand(0, Vector3(1.0, 0, 1.5))
			if what == "note":
				s.ui.read(Plan.step_of(0)["note"])
			else:
				s.open_journal()
			await _wait(10)
			await _shoot(what)
		"wren":
			_come_to(165)
			p.logistics.pack.add("vet_kit")
			p.player._set_weapon("")
			p.zone.atmosphere.set_time_of_day(14.0)
			await _stand(165, Vector3(0.2, 0, 0.9))
			await _wait(400)
			var wren: Node3D = p.settlements.body_of(Plan.Town.WREN)
			await _stand(165, Plan.at_of(165).affine_inverse() * (p.zone.to_local(wren.global_position) as Vector3) + Vector3(0.9, 0, 1.3), false)
			var way: Vector3 = wren.global_position - p.player.global_position
			_yaw = atan2(-way.x, -way.z)
			_pitch = -0.1
			await _wait(60)
			await _shoot("wren-before")
			s.speak_with(Plan.Town.WREN)
			await _wait(150)
			await _shoot("wren")
			s.ui.read(Plan.step_of(161)["note"])
			await _wait(20)
			await _shoot("wren-note")
		"bury":
			s.rules.guards[178] = [0, 1, 2, 3].map(func(_i: int) -> Dictionary: return {"id": 0, "share": 1.0, "dead": true})
			_come_to(178)
			await _stand(178, Vector3(2.0, 0, 3.0))
			s.boards[178] = [[0, 0, 0, 0], 0.0, 0]
			s._show_board(178, false)
			_pitch = -0.2
			await _shoot("bury-half")
			s.boards.erase(178)
			_come_to(179)
			await _stand(179, Vector3(1.0, 0, 1.3), false)
			print("prompt: ", s.offered())
			s._carried = 179
			s._report(179, 0)
			await _wait(100)
			_yaw = deg_to_rad(150.0)
			_pitch = -0.25
			await _wait(230)
			await _shoot("bury-done")
			await _stand(178, Vector3(-3.0, 0, 3.6), false)
			await _shoot("bury-side")
			p.logistics.pack.add("headset")
			await _stand(180, Vector3(0.2, 0, 1.7))
			s._use(180, 0)
			await _wait(200)
			await _shoot("bury-ada")
			await _stand(181, Vector3(0.0, 0, 1.4), false)
			for lever: int in [3, 2, 0, 1]:
				s._report(181, lever)
				await _wait(30)
			await _wait(1200)
			await _shoot("bury-calls")
			await _stand(180, Vector3(-0.3, 0, 2.6), false)
			await _shoot("bury-set")
		"chalk":
			_come_to(148)
			for row: Array in Plan.step_of(148)["chalk"]:
				var wall := Plan.frame_of([&"room", row[0], row[1], row[2]])
				var spot := wall * Vector3(row[3] * 1.6, 0.1, 4.0)
				_yaw = wall.basis.get_euler().y
				p.player.global_position = p.zone.to_global(spot)
				p.zone.terrain.flush()
				await _hold_at(spot, 200, 10)
				await _wait(40)
				await _shoot("chalk-%s" % row[0])
		"photo":
			# A clean view with nobody in it: --photo=x,z,height,yaw,pitch,how wide[;another]
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--photo="):
					for row in arg.trim_prefix("--photo=").split(";"):
						await _photo(Array(row.split_floats(",")))
		"trail":
			_come_to(65)
			var marks: Array[Vector2] = Plan.TAPE
			for i in range(0, marks.size() - 1, 2):
				var spot := Vector3(marks[i].x, Plan.Places.height_at(marks[i].x, marks[i].y), marks[i].y)
				var way := marks[i + 1] - marks[i]
				_yaw = atan2(-way.x, -way.y)
				_pitch = -0.1
				p.player.global_position = p.zone.to_global(spot + Vector3.UP)
				p.zone.terrain.flush()
				await _hold_at(spot, 80, 15)
				await _wait(40)
				await _shoot("trail-%d" % i)
		"fps":
			for step: int in VIEWS:
				_come_to(step)
				await _stand(step, VIEWS[step][0][0])
				await _measure(step)
		_:
			for word in what.split(","):
				var step := int(word)
				_come_to(step)
				if step in [144, 145]:
					s.steps[6] = 5
				if step == 82:
					s.steps[3] = 3
					p.logistics.pack.add("keepsake")
				if step == 180:
					p.logistics.pack.add("headset")
				if step == 5:
					p.logistics.pack.add("medicine")
				for i: int in VIEWS[step].size():
					var view: Array = VIEWS[step][i]
					await _stand(step, view[0], i == 0)
					_pitch = view[1]
					if step == 3:
						await _wait(260)
					if step == 66 and i == 2:
						s.boards[66] = [[0], 60.0, 0]
						s._show_board(66, false)
						await _wait(260)
					if i == 2 and step in [98, 113]:
						s.boards[step] = [[0, 0, 0] if step == 98 else [2, 2, 1], 0.0, 0]
						s._show_board(step, false)
						await _wait(90)
					if i == 2 and step in [100, 114, 131, 149]:
						s.props[step].open_door()
						await _wait(60)
					if step == 48:
						var top := p.zone.to_global(Plan.at_of(48).origin) as Vector3
						var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP * 1.2, top + Vector3.DOWN * 3.0))
						print("prompt: counter ", hit.get("position", "none"), " ", top)
					if step == 49 and i == 2:
						s.steps[3] = 2
						s.boat.mind(p.zone.to_local(p.player.global_position))
						s.boat._clock = 0.2
						_yaw = Plan.at_of(49).basis.get_euler().y
						await _wait(4)
						print("prompt: boat ", get_viewport().get_camera_3d().unproject_position(s.boat.global_position), s.boat.lit, s.boat._glow.visible, s.boat.global_position)
					if step == 3:
						print("foes ", s._foes, " zombies ", p._zombies.size(), " health ", p.player.health)
						for zombie: Node3D in p._zombies.values():
							print("  ", p.zone.to_local(zombie.global_position), " ", zombie.kind, " ", zombie._chasing)
					await _shoot("step%d-%d" % [step, i])
					if step == 49:
						var cam := get_viewport().get_camera_3d()
						print("prompt: boat ", cam.unproject_position(s.boat.global_position), s.boat.lit, s.boat.visible, cam.far, " ", s.boat.global_position.distance_to(cam.global_position))
					print("prompt: ", s.offered(), "  at ", p.zone.to_local(p.player.global_position))
	get_tree().quit()


func _come_to(leg: int) -> void:
	s.steps[leg / Plan.STEPS] = leg % Plan.STEPS
	s._changed(leg / Plan.STEPS)
	s._say.clear()


## Frame times at a place, as it is played. Without a cap from the screen.
func _measure(step: int) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.render_loop_enabled = true
	for i in 120:
		await get_tree().process_frame
	var times: Array[float] = []
	var since := Time.get_ticks_usec()
	for i in 600:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - since) / 1000.0)
		since = now
		p.player.health = 100.0
	times.sort()
	var sum: float = times.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	print("FPS step %d: %.0f on average, slowest 1 in 100 at %.1f ms, zombies %d" % [step, 600000.0 / sum, times[593], p._zombies.size()])
	RenderingServer.render_loop_enabled = false


func _stand(step: int, off: Vector3, far := true) -> void:
	var at := Plan.at_of(step)
	var spot := at * off
	var under: bool = Plan.step_of(step)["spot"][0] in [&"room", &"pad", &"post"]
	if not under:
		spot.y = Plan.Places.height_at(spot.x, spot.z)
	p.player.global_position = p.zone.to_global(spot + Vector3.UP * 0.15)
	p.player.velocity = Vector3.ZERO
	var way := at.origin - spot
	_yaw = atan2(-way.x, -way.z)
	if far:
		p.zone.terrain.flush()
		p.zone.pois.flush()
		await _hold_at(spot, 60, 20)
		await _hold_at(spot, 120)
	await _wait(90)


func _hold_at(spot: Vector3, frames: int, pause := 0) -> void:
	for i in frames:
		p.player.global_position = p.zone.to_global(spot + Vector3.UP * 0.15)
		p.player.velocity = Vector3.ZERO
		await _wait(1, pause)


func _photo(row: Array) -> void:
	var spot := Vector3(row[0], Plan.Places.height_at(row[0], row[1]), row[1])
	p.player.global_position = p.zone.to_global(spot + Vector3.UP * 0.15)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await _hold_at(spot, 200, 15)
	var eye := Camera3D.new()
	add_child(eye)
	eye.far = 6000.0
	eye.fov = row[5]
	eye.global_position = p.zone.to_global(spot + Vector3.UP * float(row[2]))
	eye.rotation_degrees = Vector3(row[4], row[3], 0)
	eye.current = true
	p.player.visible = false
	for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		layer.offset = Vector2(20000, 0)
	for piece: Node3D in s.props.values():
		if piece._earth:
			piece._earth.visible = false
	await _wait(60)
	eye.current = true
	print("prompt: ground ", spot, " camera ", get_viewport().get_camera_3d() == eye)
	await _shoot("photo%d-%d" % [int(row[0]), int(row[1])])
	eye.queue_free()


func _shoot(called: String) -> void:
	await _wait(12)
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join("%s.jpg" % called), 0.92)
	RenderingServer.render_loop_enabled = false
	print("WROTE ", called)


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = 100.0
		p.player.look_yaw = _yaw
		p.player.camera_rig.yaw = _yaw
		p.player.camera_rig.pitch = _pitch
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)
