extends Node
## Stills of the trade screen and of what people trade in, lying on the ground.
## godot --path godot --resolution 1600x900 res://tools/capture_trade.tscn -- --no-signin --out=<folder>
## With --only=swap it is the table between two players, and nothing else.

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
	var swap := "--only=swap" in OS.get_cmdline_user_args()
	if swap:
		# No socket behind it, as in qa_matches_play.gd. The game only listens if it starts online.
		Net.set_process(false)
		Net.connected = true
		Net.local_id = 1
		Net.peers = {2: true}
		Net.peer_names = {2: "Sam"}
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
	if swap:
		await _swap()
		await _ground()
		get_tree().quit()
		return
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
	await _ground()
	get_tree().quit()


## What people trade in, and what nobody takes any more.
func _ground() -> void:
	p.player.global_position += -(-p.player.global_basis.z) * 9.0 + Vector3.UP * 0.3
	await _wait(60)
	p.player.camera_rig.yaw += PI
	await _wait(20)
	var at: Vector3 = p.player.global_position
	var ahead: Vector3 = -p.player.global_basis.z
	Spill.burst(p, at + ahead * 2.0 + Vector3.UP * 0.6, [["hardware", 14], ["coffee", 1], ["smokes", 1], ["whiskey", 1], ["batteries", 1], ["soap", 1], ["scrap", 20], ["banknotes", 2]])
	p.player.camera_rig.pitch = -0.55
	await _wait(90)
	await _shoot("ground")


## Two players at one table, and what the key says before.
func _swap() -> void:
	var stall: Node3D = p.get_node(^"BlackMarket").stalls.filter(func(each: Node3D) -> bool: return each.title == "Timber Lodge")[0]
	p.player.global_position = stall.to_global(Vector3(0.5, 0.2, 9.0))
	p.player.camera_rig.yaw = stall.global_rotation.y
	await _wait(60)
	p._become_keeper()
	var at: Vector3 = p.player.global_position
	var friend: Vector3 = at - stall.global_basis.z * 2.2
	var pose := func() -> void: Net.message.emit(2, {"t": "state", "p": WorldNet.pack_vec3(friend + p._frame), "q": [0, 1, 0, 0], "s": 0.0, "w": "m4", "hp": 100.0, "dn": false, "fl": true})
	for i in 40:
		pose.call()
		await _wait(3)
	await Facing.at(p, friend + Vector3.UP * 1.1)
	pose.call()
	await _wait(3)
	await _shoot("swap-ask")
	var swaps: Node = p.swaps
	Net.message.emit(2, {"t": "ow_swap", "do": "ask", "to": 1})
	swaps.ask(2)
	for i in 20:
		pose.call()
		await _wait(1)
	var n: int = swaps.rules.table_of(1)
	swaps.table.put("good:coffee", 4)
	swaps.table.put("hardware", 20)
	swaps.table.put("gun:m4", 1)
	Net.message.emit(2, {"t": "ow_swap", "do": "lay", "n": n, "rows": [["gun:mp5", 1, {"tier": 2, "dirt": 0.1, "mag": 30, "spare": 90, "parts": ["red_dot", "suppressor"]}], ["pack:medkit", 1], ["fish:0", 1, {"fish": "pike", "kg": 5.2}]]})
	pose.call()
	for i in 30:
		pose.call()
		await _wait(3)
	Net.message.emit(2, {"t": "ow_swap", "do": "yes", "n": n, "rev": swaps.rules.tables[n]["rev"]})
	await _wait(4)
	await _shoot("swap")
	swaps.ui.close()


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
