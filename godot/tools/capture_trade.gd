extends Node
## Stills of the trade screen and of what people trade in, lying on the ground.
## godot --path godot --resolution 1600x900 res://tools/capture_trade.tscn -- --no-signin --out=<folder>

const Spill := preload("res://scripts/world_gen/loot_spill.gd")

var p: Node3D
var out := "user://"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_trade")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	var purse: Node = p.trading
	purse.hardware = 64
	purse.scrap = 140
	for row: Array in [["coffee", 7], ["smokes", 12], ["whiskey", 2], ["batteries", 9], ["soap", 4]]:
		purse.goods[row[0]] = row[1]
	p.survival.satchel.add("canned_food", 4)
	p.survival.satchel.add("bottled_water", 3)
	p.survival.satchel.add_antibiotics(3)
	p.survival.satchel.add_bandages(5)
	p.get_node(^"Wildlife").pelts["deer_hide"] = 2
	p.fishing.creel.land("pike", 6.0)
	p.logistics.pack.add("fuel_can")
	p.player.take_weapon("ak", 2)
	p.player.take_weapon("m4", 1)
	var market: Node3D = p.get_node(^"BlackMarket")
	for title: String in ["Red Mesa Airfield", "Desert Rose Motel"]:
		var stall: Node3D = market.stalls.filter(func(each: Node3D) -> bool: return each.title == title)[0]
		p.player.global_position = stall.front() + Vector3.UP * 0.1
		p.player.camera_rig.yaw = stall.global_rotation.y
		await _wait(60)
		market.open_at(stall)
		await _wait(3)
		var table: RefCounted = market.ui.table
		await _shoot("open-" + title.get_slice(" ", 0))
		if title.begins_with("Red"):
			table.want("pack:repair_kit", 2)
			table.want("good:batteries", 4)
			table.put("fish:0", 1)
			await _wait(3)
			await _shoot("short")
			market.ui._on_fair()
			await _wait(3)
			await _shoot("fair")
			market.ui.show_page("Contraband")
			await _wait(3)
			await _shoot("contraband")
			market.ui.show_page("Attachments")
			await _wait(3)
			await _shoot("parts")
		market.ui.close()
	p.player.global_position += -(-p.player.global_basis.z) * 9.0 + Vector3.UP * 0.3
	await _wait(60)
	p.player.camera_rig.yaw += PI
	await _wait(20)
	var at: Vector3 = p.player.global_position
	var ahead: Vector3 = -p.player.global_basis.z
	Spill.burst(p, at + ahead * 2.0 + Vector3.UP * 0.6, [["hardware", 14], ["coffee", 1], ["smokes", 1], ["whiskey", 1], ["batteries", 1], ["soap", 1], ["scrap", 20]])
	p.player.camera_rig.pitch = -0.55
	await _wait(90)
	await _shoot("ground")
	get_tree().quit()


func _wait(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _shoot(title: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
	RenderingServer.render_loop_enabled = false
