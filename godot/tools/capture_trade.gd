extends Node
## Stills of the trade screen and of what people trade in, lying on the ground.
## godot --path godot --resolution 1600x900 res://tools/capture_trade.tscn -- --no-signin --out=<folder>

const Spill := preload("res://scripts/world_gen/loot_spill.gd")

const Facing := preload("res://tools/qa_look.gd")
const Standing := preload("res://scripts/settlements/standing.gd")

var p: Node3D
var out := "user://"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_trade")
	Standing.path = "user://capture_standing.json"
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
	await _keepers(market)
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


## Whoever keeps a stall: seen by a customer, at gunpoint, and what a friend is shown.
func _keepers(market: Node3D) -> void:
	for title: String in ["Timber Lodge", "Kelp Bay Harbor", "Vault Hub"]:
		var stall: Node3D = market.stalls.filter(func(each: Node3D) -> bool: return each.title == title)[0]
		p.player.global_position = stall.to_global(Vector3(0.3, 0.1, 3.2))
		await _wait(90)
		await Facing.at(p, stall.to_global(Vector3(-1.2, 1.1, 0.2)))
		await _shoot("keeper-" + title.get_slice(" ", 0))
	var stall: Node3D = market.stalls.filter(func(each: Node3D) -> bool: return each.title == "Timber Lodge")[0]
	p.player.global_position = stall.to_global(Vector3(-1.4, 0.1, 2.9))
	p.player.equip_weapon("m4")
	await _wait(90)
	var folk: Node3D = market.keepers.folk_of(stall.title)
	await Facing.at(p, folk.global_position + Vector3.UP * 1.1)
	Input.action_press("weapon_aim")
	await _wait(40)
	await Facing.at(p, folk.global_position + Vector3.UP * 1.1)
	Input.action_press("interact")
	await _wait(50)
	await _shoot("rob")
	Input.action_release("interact")
	Input.action_release("weapon_aim")
	Standing.did(&"stall_Timber Lodge", &"traded", 30.0)
	p.player.global_position = stall.front() + Vector3.UP * 0.1
	await _wait(30)
	market.open_at(stall)
	market.ui.show_page("Under the Counter")
	await _wait(3)
	await _shoot("friend")
	market.ui.close()


func _wait(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _shoot(title: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
	RenderingServer.render_loop_enabled = false
