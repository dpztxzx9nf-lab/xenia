extends "res://tools/qa_open_world.gd"
## Stills of the ranch family by day, at night and with infected at the bales.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_settlements.tscn -- --no-signin --out=<folder>

const Town := preload("res://scripts/settlements/settlement_plan.gd")

var out := "user://"
var only := ""  # day or night, with --only=
var camera := Camera3D.new()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	clear_all()
	camera.far = 20000.0
	camera.fov = 62.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	p.player._set_weapon("")
	p.settlements.rules.rows[0]["stores"] = [30.0, 80.0, 62.0]
	p.settlements.rules.rows[0]["rest"] = 1e9
	p.zone.atmosphere.set_time_of_day(14.0)
	p.zone.atmosphere.snap()
	put(Town.frame_of(0) * Vector3(3.9, 0.2, 4.0))
	await ticks(400)
	if only.begins_with("trade"):
		await _trade()
		get_tree().quit()
		return
	if only.begins_with("chapel"):
		await _chapel()
		get_tree().quit()
		return
	if only.begins_with("crew"):
		await _crew()
		get_tree().quit()
		return
	if only != "night":
		await _day()
	if only != "day":
		await _night()
	get_tree().quit()


func _day() -> void:
	await still("1_yard", Vector3(2.5, 1.9, 15.0), Vector3(-0.5, 1.6, 4.0))
	await still("2_gap", Vector3(-1.6, 1.7, 9.2), Vector3(-0.8, 1.1, 3.0))
	await still("3_board", Vector3(2.9, 1.6, 8.3), Vector3(2.4, 1.5, 5.6))
	await still("4_table", Vector3(1.9, 1.65, 4.9), Vector3(2.7, 0.95, 1.8))
	await still("5_inside", Vector3(5.9, 2.1, 4.6), Vector3(-1.0, 0.7, -0.4))
	await still("6_beds", Vector3(-4.2, 1.9, 3.9), Vector3(1.6, 0.4, -2.4))


func _night() -> void:
	p.zone.atmosphere.set_time_of_day(23.3)
	p.zone.atmosphere.snap()
	put(Town.frame_of(0) * Vector3(-1.2, 0.2, 1.4))
	await ticks(200)
	p.settlements.rules.start(0, 2)
	for i in 60 * 40:
		await ticks(1)
		p.player.health = p.player.max_health
		if p.settlements.rules.rows[0]["wall"] < 85.0:
			break
	await still("7_night", Vector3(-1.0, 1.75, 2.0), Vector3(-1.2, 1.2, 8.0))
	await still("8_night_out", Vector3(7.0, 2.4, 13.0), Vector3(-1.2, 1.0, 5.0))


## The trade screen at each of their tables.
func _trade() -> void:
	for i in Town.GROUPS.size():
		if only.length() > 5 and only != "trade%d" % i:
			continue
		p.zone.atmosphere.set_time_of_day(14.0)
		p.zone.atmosphere.snap()
		put(Town.frame_of(i) * ((Town.GROUPS[i]["table"] as Vector3) + Vector3(0.0, 0.2, 1.1)))
		await ticks(260)
		p.survival.satchel.add_bandages(6)
		p.survival.satchel.add("corn", 5)
		p.trading.scrap = 100
		p.trading.sold = {}
		print("TRADE ", p.settlements.trade(i))
		var table: RefCounted = p.trading.market.ui.table
		table.put("med:bandage", 2)
		table.want(table.shelf()[0]["id"], 2)
		RenderingServer.render_loop_enabled = true
		for k in 6:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out.path_join("2%d_trade.jpg" % i), 0.9)
		print("WROTE trade ", i)
		RenderingServer.render_loop_enabled = false
		p.trading.market.ui.close()


func _crew() -> void:
	p.settlements.rules.rows[1]["stores"] = [40.0, 60.0, 80.0]
	p.settlements.rules.rows[1]["rest"] = 1e9
	put(Town.frame_of(1) * Vector3(3.9, 0.2, 4.4))
	await ticks(600)
	if only == "crew":
		await still("15_inside", Vector3(4.2, 2.3, 5.4), Vector3(-4.0, 0.7, 1.4), 1)
		await still("11_quay", Vector3(4.5, 2.6, 17.0), Vector3(-1.5, 1.0, 4.0), 1)
		await still("12_wall", Vector3(-4.5, 1.7, 11.0), Vector3(-1.5, 1.2, 4.0), 1)
		await still("13_board", Vector3(4.2, 1.6, 9.2), Vector3(3.4, 1.4, 6.4), 1)
		await still("14_table", Vector3(1.9, 1.65, 4.9), Vector3(2.7, 0.95, 2.0), 1)
		await still("16_above", Vector3(9.0, 8.0, 12.0), Vector3(-2.0, 0.0, 2.0), 1)
		return
	p.zone.atmosphere.set_time_of_day(23.3)
	p.zone.atmosphere.snap()
	put(Town.frame_of(1) * Vector3(0.0, 0.2, 2.6))
	await ticks(200)
	p.settlements.rules.start(1, 2)
	for i in 60 * 40:
		await ticks(1)
		p.player.health = p.player.max_health
		if p.settlements.rules.rows[1]["wall"] < 90.0:
			break
	await still("17_night", Vector3(-1.0, 1.9, 1.2), Vector3(-1.2, 1.2, 8.0), 1)


func still(name: String, from: Vector3, at: Vector3, group := 0) -> void:
	var frame := Town.frame_of(group)
	camera.global_position = p.zone.to_global(frame * from)
	camera.look_at(p.zone.to_global(frame * at))
	camera.make_current()
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		layer.offset.x = 9999.0
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
	print("WROTE ", name)
	RenderingServer.render_loop_enabled = false


func _chapel() -> void:
	p.settlements.rules.rows[2]["stores"] = [80.0, 40.0, 70.0]
	p.settlements.rules.rows[2]["rest"] = 1e9
	put(Town.frame_of(2) * Vector3(2.9, 0.2, 7.2))
	await ticks(600)
	if only == "chapel":
		await still("21_church", Vector3(5.5, 2.4, 24.0), Vector3(-0.5, 3.2, 9.0), 2)
		await still("22_pews", Vector3(-3.0, 1.6, 15.5), Vector3(-0.5, 1.0, 10.0), 2)
		await still("23_way_in", Vector3(5.0, 1.6, 13.6), Vector3(2.4, 1.3, 9.0), 2)
		await still("24_table", Vector3(1.7, 1.65, 8.0), Vector3(3.0, 0.95, 5.3), 2)
		await still("25_inside", Vector3(1.6, 2.2, 8.3), Vector3(-1.4, 0.8, 0.0), 2)
		await ticks(240)
		await still("26_altar", Vector3(-0.4, 1.6, -1.9), Vector3(0.6, 0.7, -6.5), 2)
		await still("27_beds", Vector3(3.6, 2.2, 1.6), Vector3(-3.4, 0.4, 5.0), 2)
		return
	p.zone.atmosphere.set_time_of_day(23.3)
	p.zone.atmosphere.snap()
	put(Town.frame_of(2) * Vector3(0.0, 0.2, 6.6))
	await ticks(200)
	await still("28_candles", Vector3(0.2, 1.7, 4.0), Vector3(0.5, 1.0, -7.0), 2)
	p.settlements.rules.start(2, 2)
	for i in 60 * 40:
		await ticks(1)
		p.player.health = p.player.max_health
		if p.settlements.rules.rows[2]["wall"] < 90.0:
			break
	await still("29_night", Vector3(0.3, 1.9, 8.4), Vector3(-0.8, 1.0, 13.0), 2)
