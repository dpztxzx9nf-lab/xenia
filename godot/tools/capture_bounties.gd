extends Node
## Stills of the bounty boards and of what they send a player out for.
## godot --path godot --resolution 1280x720 res://tools/capture_bounties.tscn -- --no-signin --out=<folder> --what=board|screen|crate|target|parcel

const Bounties := preload("res://scripts/bounties/bounties.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D
var out := "user://"
var what := "board"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--what="):
			what = arg.trim_prefix("--what=")
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_bounties")
	Bounties.Save.path = "user://capture_bounties_%s.json" % what
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Bounties.Save.path))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()  # It keeps the news away from a new player.
	p.zone.atmosphere._seconds = 100 * Bounties.Plan.WINDOW + 60.0 + (1440.0 - fposmod(100 * Bounties.Plan.WINDOW, 2880.0))
	await _wait(6)
	var b: Bounties = p.bounties
	match what:
		"board":
			for i in [0, 2, 5]:
				var board: Node3D = b.boards[i]
				var stall: Transform3D = Bounties.Plan.boards()[i]["at"]
				if i > 0:
					await _stand(stall * Vector3(0.9, 0.1, 5.2), stall * Vector3(1.0, 0, 0), true)
				p.player.global_position = p.zone.to_global(stall * Vector3(1.1, 0.1, 3.6 if i == 0 else 4.6))
				_yaw = stall.basis.get_euler().y - 0.16
				await _wait(80)
				await _shoot("board-%d" % i, 0.02)
				p.player.global_position = board.to_global(Vector3(0.75, 0.1, 1.3))
				_yaw = board.global_basis.get_euler().y
				await _wait(60)
				await _shoot("board-%d-near" % i, 0.05)
		"screen":
			var board: Node3D = b.boards[0]
			p.player.global_position = board.front() + Vector3.UP * 0.1
			_yaw = board.global_basis.get_euler().y
			await _wait(20)
			b.take(Bounties.Plan.number(b._window, 0, 1))
			b.take(Bounties.Plan.number(b._window, 0, 2))
			b.held[Bounties.Plan.number(b._window, 0, 1)] = true
			b.open_at(board)
			await _wait(8)
			await _shoot("screen", 0.0)
			b.settle("pay:%d" % Bounties.Plan.number(b._window, 0, 1))
			b.ui.close()
			await _wait(70)
			await _shoot("paid", -0.25)
			Input.parse_input_event(_key(KEY_M))
			await _wait(50)
			await _shoot("map", 0.0)
		"crate", "target":
			var kind: int = Bounties.Kind.CRATE if what == "crate" else Bounties.Kind.TARGET
			for board: Node3D in b.boards:
				for job: Dictionary in Bounties.Plan.on_board(board.number, b._window):
					if job["kind"] == kind and b.held.is_empty():
						b.take(job["id"])
			var job: Dictionary = Bounties.Plan.of(b.held.keys()[0])
			await _stand(job["at"] + Vector3(3, 0, 9 if what == "crate" else 16), job["at"], true)
			await _wait(150)
			if what == "target" and not b.foes.is_empty():
				var body: Node3D = p._zombies[b.foes[0][1]]
				var way: Vector3 = body.global_position - p.player.global_position
				_yaw = atan2(-way.x, -way.z)
			await _shoot(what, 0.05)
	get_tree().quit()


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	return event


var _yaw := 0.0
var _pitch := -0.12


func _stand(at: Vector3, towards: Vector3, far: bool) -> void:
	at.y = Places.height_at(at.x, at.z) + 0.2 
	p.player.global_position = p.zone.to_global(at)
	p.player.velocity = Vector3.ZERO
	var way := towards - at
	_yaw = atan2(-way.x, -way.z)
	if far:
		p.zone.terrain.flush()
		p.zone.pois.flush()
		await _wait(60, 20)
	await _wait(80)


func _shoot(called: String, tilt := 0.0) -> void:
	_pitch = -0.12 + tilt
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
