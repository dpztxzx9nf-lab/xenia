extends Node
## Stills of the world's events, with a player in them.
## godot --path godot --resolution 1280x720 res://tools/capture_events.tscn -- --no-signin --out=<folder> --what=crash|drop|sale|horde|map

const Events := preload("res://scripts/world_gen/public_world_events.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const News := preload("res://scripts/world_gen/world_news.gd")

var p: Node3D
var out := "user://"
var what := "crash"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--what="):
			what = arg.trim_prefix("--what=")
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_events")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()  # It keeps the news away from a new player.
	var events: Events = p.public_events
	var kind: int = {"crash": Events.Kind.CRASH_SITE, "drop": Events.Kind.NIGHT_DROP, "sale": Events.Kind.FLASH_SALE, "horde": Events.Kind.MIGRATION, "map": Events.Kind.MIGRATION}[what]
	var which: int = range(200, 400).filter(func(each: int) -> bool: return Events.kind_of_slot(each) == kind and absf(fposmod(each * Events.SLOT_SECONDS + 100.0, Events.DAY) / 120.0 - 12.5) < 4.2).front()
	p.zone.atmosphere._seconds = which * Events.SLOT_SECONDS + (1.0 if what != "drop" else Events.LEAD - 9.0)
	while events.slot != which:
		await _wait(1)
	await _wait(10)
	match what:
		"crash":
			for i in 3:
				var way := Vector3([7.0, -12.0, 4.0][i], 0.0, [-15.0, -10.0, -9.0][i])
				var turn := Basis(Vector3.UP, events._wreck.rotation.y)
				await _stand(events.site + turn * way, events.site + turn * Vector3(0, 0, -3), i == 0)
				await _shoot("crash-%d" % i)
		"drop":
			await _stand(events.site + Vector3(9, 0, 9), events.site, true)
			await _shoot("drop-falling", 0.35)
			p.zone.atmosphere._seconds += 12.0
			events._drop.skip_to_landed()
			await _wait(100)
			await _shoot("drop-down")
		"sale":
			var market: Node3D = p.get_node(^"BlackMarket")
			var stall: Node3D = market.stalls.filter(func(each: Node3D) -> bool: return each.title == events.sale()["place"])[0]
			await _stand(p.zone.to_local(stall.to_global(Vector3(-1.4, 0.1, 5.0))), p.zone.to_local(stall.to_global(Vector3(-0.8, 0, 0))), true)
			await _wait(70)
			await _shoot("sale-stall", 0.0)
			p.player.global_position = stall.front() + Vector3.UP * 0.1
			await _wait(10)
			p.trading.hardware = 5000
			market.open_at(stall)
			await _wait(5)
			await _shoot("sale-screen", 0.0)
		"horde":
			var row: Dictionary = p.hordes.row(events._band) if events._band >= 0 else {}
			if row.is_empty():
				await _wait(60)
				row = p.hordes.row(events._band)
			await _stand(row["at"] + Vector3(48, 0, 0), row["at"], true)
			await _wait(200)
			await _shoot("horde", 0.0)
		"map":
			await _wait(60)
			await _shoot("banner", 0.1)
			for code: Key in [KEY_M, KEY_G]:
				Input.parse_input_event(_key(code))
				await _wait(40)
			await _shoot("map", 0.0)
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
	at.y = Places.height_at(at.x, at.z) + 0.2 if what != "sale" else at.y + 0.2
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
