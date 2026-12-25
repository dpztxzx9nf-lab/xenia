extends "res://tools/qa_open_world.gd"
## The clan base foundry: raw salvage out of wrecks and lockers into the pack and into trunks, the
## three tiers, the line of jobs, the glow and the noise, all five goods, selling Trade Ingots at
## the plaza, and what is kept on disk.
## godot --headless --path godot res://tools/qa_base_foundry.tscn -- --no-signin
##
## It keeps every file apart from the player's own, and removes them all.

const Bases := preload("res://scripts/world_gen/clan_bases.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Foundry := preload("res://scripts/world_gen/base_foundry.gd")
const Station := preload("res://scripts/world_gen/base_foundry_station.gd")
const FoundrySave := preload("res://scripts/world_gen/base_foundry_save.gd")
const TradeSave := preload("res://scripts/world_gen/trading_save.gd")
const PackSave := preload("res://scripts/vehicles/logistics_save.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Kind := WorldStimuli.Kind
const ACCOUNT := "qa_base_foundry"
const FILES: Array[String] = ["user://qa_foundry.json", "user://qa_foundry_bases.json", "user://qa_foundry_trade.json", "user://qa_foundry_pack.json", "user://xenia_career_qa_base_foundry.json"]

var c: Bases
var f: Foundry
var pack: Trunk
var finished := 0  # Checks that got to their end, as a script error only cuts one short.


func _ready() -> void:
	Engine.max_fps = 0
	FoundrySave.path = FILES[0]
	Bases.save_path = FILES[1]
	TradeSave.path = FILES[2]
	PackSave.path = FILES[3]
	_clean_up()
	Career.use_qa_account(ACCOUNT)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	c = p.clan_bases
	f = c.foundry
	pack = p.logistics.pack
	p.zone.atmosphere.day_length_seconds = 1.0e9  # The hour is what a check says it is.
	clear_all()
	var due := 0
	if _wanted("salvage"):
		due += 4
		_check_places()
		await _check_wrecks()
		await _check_containers()
		await _check_trunks()
	if _wanted("fire"):
		due += 3
		await _check_key()
		await _check_smelting()
		await _check_siege()
	if _wanted("goods"):
		due += 7
		c.claim(0, "WOLF", 4)
		c.set_power(0, true)
		await stand(0, Foundry.FRONT)
		await _check_tiers()
		await _check_goods()
		await _check_trade()
		_check_disk()
		_check_friends()
		await _check_origin()
		_check_reset()
	ok("every check ran to its end", finished == due, "%d of %d" % [finished, due])
	remove_child(p)
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", not FILES.any(FileAccess.file_exists))
	print("%s  qa_base_foundry  fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


## All of it, or only one part with --part=salvage, --part=fire or --part=goods.
func _wanted(part: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + part
	return true


func _clean_up() -> void:
	for path in FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Physics steps, each with a frame that has seen it.
func both(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func press_interact() -> void:
	Input.action_press("interact")
	await both(2)
	Input.action_release("interact")
	await both(2)


## A real key, which screens hear as an event.
func press_key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await both(2)


func stand(i: int, local: Vector3, way := Vector3.RIGHT) -> void:
	p.player.global_position = p._open_ground(c.spot_of(i, local + Vector3.UP * 0.2))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	face(c.bases[i]["frame"].basis * way)
	await both(5)


func heard(i: int, kind: Kind) -> WorldStimuli.Stimulus:
	var node: Node3D = f.rows[i]["node"]
	for what: WorldStimuli.Stimulus in WorldStimuli._sounds:
		if what.source == node.get_instance_id() and what.kind == kind and what.until > WorldStimuli.now():
			return what
	return null


func stock_up(i: int, salvage: int, steel := 0) -> void:
	f.rows[i]["salvage"] = salvage
	f.rows[i]["line"].clear()
	f.rows[i]["tray"].slots.clear()
	if steel > 0:
		f.rows[i]["tray"].add("steel", steel)


## How much of the station is drawn: how many corners, and how tall.
func drawn(node: Station) -> Dictionary:
	var corners := 0
	var top := 0.0
	for piece: MeshInstance3D in node._rig.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh is ArrayMesh:
			corners += piece.mesh.surface_get_array_len(0)
		top = maxf(top, (piece.transform * piece.get_aabb()).end.y)
	return {"corners": corners, "top": top}


# Where they stand

func _check_places() -> void:
	ok("every clan base has a foundry", f.rows.size() == c.base_count() and f.rows.size() == Sites.SITES.size(), f.rows.size())
	for i in f.rows.size():
		var node: Station = f.rows[i]["node"]
		var into: Transform3D = (c.bases[i]["frame"] as Transform3D).affine_inverse() * node.transform
		var crowd := ""
		# Its own floor plan, against all else that is solid in that base, whoever put it there.
		var mine := AABB(Vector3(-2.2, 0.2, -1.05), Vector3(4.4, 4.0, 3.0))  # With room to stand.
		for shape: CollisionShape3D in c.find_children("*", "CollisionShape3D", true, false):
			if f.is_ancestor_of(shape) or shape.disabled or shape.global_position.distance_to(node.global_position) > 30.0:
				continue
			var box := (node.global_transform.affine_inverse() * shape.global_transform) * shape.shape.get_debug_mesh().get_aabb()
			if mine.intersects(box):
				crowd += " %s" % shape.get_parent().get_parent().name
		var pad := into.affine_inverse() * Bases.Market.PAD
		if Vector2(maxf(absf(pad.x) - 2.25, 0.0), maxf(absf(pad.z) - 1.2, 0.0)).length() < Bases.Market.PAD_RADIUS + 0.25:
			crowd += " Helipad"
		var at: Vector3 = node.position
		ok("%s: the foundry stands clear on level ground" % c.bases[i]["name"], crowd == "" and absf(Places.height_at(at.x, at.z) - at.y) < 0.12 and c.base_at(at) == i, crowd)
	finished += 1


# Salvage

func _check_wrecks() -> void:
	pack.slots.clear()
	var wreck: Dictionary = p.wrecks.wrecks[0]
	put(wreck["spot"] + Vector3(0, 0.3, 0) + Basis(Vector3.UP, wreck["yaw"]) * Vector3(1.9, 0, 0))
	for t in 60:
		await both(1)
		if wreck["grounded"]:
			break
	await both(6)
	ok("a junk wreck offers a search", p.wrecks.offered().contains("Search Wreck"), p.wrecks.offered())
	await press_interact()
	ok("the key searches it", wreck["searched"])
	var pile = p.logistics.supplies.near()
	ok("raw salvage lies on the ground in reach", pile != null and pile.item == "salvage" and pile.amount >= Foundry.FROM_WRECK.x and pile.amount <= Foundry.FROM_WRECK.y and pile.visible, pile.amount if pile else "none")
	if pile == null:
		return
	var amount: int = pile.amount
	ok("as a thing with a shape, on the floor", (pile.get_child(0) as MeshInstance3D).mesh.get_faces().size() > 300 and absf(pile.global_position.y - p.player.global_position.y) < 0.5, pile.global_position.y - p.player.global_position.y)
	ok("and has the key before the empty wreck does", p.logistics.offered().contains("Pick Up Raw Salvage") and p.wrecks.offered() == "", [p.logistics.offered(), p.wrecks.offered()])
	await press_interact()
	ok("the key puts all of it in the field pack", pack.count("salvage") == amount and p.logistics.supplies.near() == null, pack.slots)
	# Every other wreck, at every place.
	var paid := 0
	for other: Dictionary in p.wrecks.wrecks.slice(1):
		put(other["spot"] + Vector3(0, 0.3, 0) + Basis(Vector3.UP, other["yaw"]) * Vector3(1.9, 0, 0))
		for t in 90:
			await both(1)
			if other["grounded"]:
				break
		pack.slots.clear()
		p.wrecks.search(other)
		var left = p.logistics.supplies.near()
		if left and p.logistics.collect(left) and pack.count("salvage") >= Foundry.FROM_WRECK.x:
			paid += 1
	ok("so do the wrecks at the other places", paid == p.wrecks.wrecks.size() - 1, "%d of %d" % [paid, p.wrecks.wrecks.size() - 1])
	finished += 1


func _check_containers() -> void:
	for kind: int in Foundry.FROM_BOX:
		var box: Foundry.Container3D = null
		for one in p.no_fake.containers:
			if one.kind == kind and not one.looted:
				box = one
				break
		if box == null:
			ok("there is a %s" % Foundry.Container3D.TITLES[kind], false)
			continue
		put(box.spot + Basis(Vector3.UP, box.yaw) * Vector3(0, 0.3, 1.3))
		for t in 60:
			await both(1)
			if box.grounded:
				break
		pack.slots.clear()
		p.no_fake.search(box)
		await both(2)
		var pile = p.logistics.supplies.near()
		var span: Vector2i = Foundry.FROM_BOX[kind]
		var good: bool = pile != null and pile.item == "salvage" and pile.amount >= span.x and pile.amount <= span.y
		ok("a %s leaves raw salvage too" % box.title(), good and p.logistics.collect(pile) and pack.count("salvage") >= span.x, pack.slots)
	# More than fits.
	pack.slots.clear()
	pack.add("fuel_can", 3)
	pack.add("salvage", 10)
	var heap = f.leave_salvage(p.player.global_position, 7, Vector3.ZERO)
	ok("a nearly full pack takes what fits", p.logistics.collect(heap) and pack.count("salvage") == 12 and heap.amount == 5, [pack.slots, heap.amount])
	ok("and the rest stays on the ground", not p.logistics.collect(heap) and p.logistics.supplies.supplies.has(heap))
	pack.slots.clear()
	p.logistics.collect(heap)
	finished += 1


func _check_trunks() -> void:
	var all: Dictionary = p.logistics.vehicles()
	var car: Node3D = p.buggies.values()[0]
	var heli: Node3D = all[all.keys().filter(func(id: String) -> bool: return id.begins_with("air_"))[0]]
	for craft: Node3D in [car, heli]:
		craft.trunk.slots.clear()
		pack.slots.clear()
		pack.add("salvage", 20)
		pack.add("steel", 4)
		pack.add("ingot", 2)
		while pack.used() > 0 and p.logistics.stow(craft.trunk, 0):
			pass
		ok("%s hauls salvage, steel and ingots" % craft.class_title(), pack.used() == 0 and craft.trunk.count("salvage") == 20 and craft.trunk.count("steel") == 4 and craft.trunk.count("ingot") == 2, craft.trunk.slots)
		p.logistics.save()
		craft.trunk.slots.clear()
		p.logistics.restore()
		ok("and still has them after a reload", craft.trunk.count("salvage") == 20 and craft.trunk.count("ingot") == 2, craft.trunk.slots)
		while craft.trunk.used() > 0 and p.logistics.withdraw(craft.trunk, 0):
			pass
		ok("and gives them back", pack.count("salvage") == 20 and pack.count("steel") == 4 and pack.count("ingot") == 2, pack.slots)
	ok("nobody is offered to use up raw metal", not p.logistics.ui._usable({"id": "salvage", "n": 1}) and not p.logistics.ui._usable({"id": "ingot", "n": 1}))
	pack.slots.clear()
	finished += 1


# The key and the screen

func _check_key() -> void:
	p.zone.atmosphere.set_time_of_day(23.0)
	await stand(0, Foundry.FRONT)
	ok("an unclaimed foundry is cold", c.offered().contains("Foundry cold"), c.offered())
	await press_interact()
	ok("and does not open", not f.ui.is_open() and not f.enqueue(0, "steel"))
	c.claim(0, "WOLF", 4)
	await both(2)
	ok("once claimed it offers itself", c.offered().contains("Foundry: Scrap Bench"), c.offered())
	ok("and nothing else wants the key there", p.no_fake.offered() == "" and p.logistics.offered() == "" and p._prompt.text == "")
	pack.slots.clear()
	pack.add("salvage", 30)
	await press_interact()
	ok("the key opens the foundry", f.ui.is_open() and c.ui_open() and p.player.overlay_locked)
	var held := get_viewport().gui_get_focus_owner()
	ok("a controller starts on Feed Salvage", held is Button and held.text.begins_with("Feed Salvage (30)"), held)
	held.pressed.emit()
	await both(2)
	ok("which fills the hopper as far as it goes", f.rows[0]["salvage"] == 24 and pack.count("salvage") == 6, [f.rows[0]["salvage"], pack.slots])
	var make: Button = f.ui._makes.get_child(0)
	make.pressed.emit()
	await both(2)
	ok("a button puts Refined Steel in line", f.rows[0]["line"].size() == 1 and f.rows[0]["salvage"] == 21 and f.ui._line.get_child_count() == 1, f.rows[0]["line"])
	ok("what a Scrap Bench cannot make is shut off", (f.ui._makes.get_child(4) as Button).disabled and (f.ui._makes.get_child(4) as Button).text.contains("Reinforced Smelter") and f.hindrance(0, "ammo").contains("Hydraulic Press"), f.ui._makes.get_child(4).text)
	await press_key(KEY_E)
	ok("the key closes it, and does not open it again", not f.ui.is_open() and not p.player.overlay_locked)
	finished += 1


# The line, and what gives it away

func _check_smelting() -> void:
	var node: Station = f.rows[0]["node"]
	ok("without power nothing burns", not c.powered(0) and not f.smelting(0) and node.glow() == 0.0 and f.status(0).contains("No power"), f.status(0))
	await both(20)
	ok("nor does the job move on", f.progress(0) == 0.0)
	var dark: Dictionary = c.signature(0)
	c.set_power(0, true)
	await both(2)
	ok("under power it starts by itself", f.smelting(0) and node.running)
	var least := INF
	var most := 0.0
	var lights: Array[float] = []
	var began := f.progress(0)
	var t0 := Time.get_ticks_msec()
	var spent := 0.0
	while Time.get_ticks_msec() - t0 < 1500:
		await get_tree().process_frame
		spent += get_process_delta_time()
		least = minf(least, node.glow())
		most = maxf(most, node.glow())
		lights.append(node.light.light_energy)
	ok("the embers glow over the AgX cut, and flicker", least > 1.25 and most <= Station.GLOW_MOST and most - least > 0.3 and node._heart.emission.srgb_to_linear().r * least > WorldGrade.GLOW_FROM and node._coat.emission.h < 0.1 and node._coat.emission.s > 0.9, "%.2f to %.2f" % [least, most])
	ok("so does a warm light", node.light.visible and lights.max() - lights.min() > 0.2 and lights.min() > 0.5 and node.light.light_color.r > node.light.light_color.b, [lights.min(), lights.max()])
	ok("sparks and smoke come off it, in its own space", node.sparks.emitting and node.smoke.all(func(puff: CPUParticles3D) -> bool: return puff.emitting and puff.local_coords) and node.sparks.local_coords and node.smoke.size() == 1)
	ok("and it roars", node.roaring())
	ok("the job moves on in real time", absf((f.progress(0) - began) * 20.0 - spent) < 0.2, "%.2f s of work in %.2f s" % [(f.progress(0) - began) * 20.0, spent])
	ok("WorldStimuli hears the hum and sees the glow", heard(0, Kind.HUM) != null and heard(0, Kind.GLOW) != null and heard(0, Kind.HUM).radius == 30.0, dark)
	f.rows[0]["line"][0]["left"] = 0.4
	for k in 200:
		await get_tree().process_frame
		if f.rows[0]["line"].is_empty():
			break
	ok("the job finishes into the tray", f.rows[0]["line"].is_empty() and f.rows[0]["tray"].count("steel") == 1, f.rows[0]["tray"].slots)
	await both(1)
	ok("and the furnace goes cold and dark", not node.running and node.glow() == 0.0 and not node.light.visible and not node.sparks.emitting and not node.roaring())
	ok("with nothing left to hear or see", heard(0, Kind.HUM) == null and heard(0, Kind.GLOW) == null)
	finished += 1


func _check_siege() -> void:
	var node: Station = f.rows[0]["node"]
	stock_up(0, 24)
	f.enqueue(0, "steel")
	f.enqueue(0, "barricade")
	ok("a third job does not fit the line of a Scrap Bench", not f.enqueue(0, "steel") and f.rows[0]["salvage"] == 17, f.rows[0]["salvage"])
	await both(2)
	ok("burning again", heard(0, Kind.HUM) != null)
	f.set_banked(0, true)
	ok("banking the fire kills glow and noise at once, with the power on", c.powered(0) and node.glow() == 0.0 and heard(0, Kind.HUM) == null and heard(0, Kind.GLOW) == null)
	var at := f.progress(0)
	await both(10)
	ok("and the job waits", f.progress(0) == at)
	f.set_banked(0, false)
	await both(2)
	ok("until the fire is opened", node.running and heard(0, Kind.GLOW) != null)
	c.set_power(0, false)
	ok("a blackout does the same", node.glow() == 0.0 and heard(0, Kind.HUM) == null and heard(0, Kind.GLOW) == null)
	WorldStimuli.skip(8.0)
	await both(3)
	ok("a blacked-out base is silent", c.signature(0)["light"] == 0.0 and c.signature(0)["noise"] < 20.0, c.signature(0))
	# A real infected, with every other light and engine of the base left out.
	WorldStimuli.reset()
	WorldStimuli.darkness = 1.0
	WorldStimuli.sound(Kind.HUM, node.hearth(), Foundry.TIERS[0]["hum"], node)
	WorldStimuli.sound(Kind.GLOW, node.hearth(), Foundry.TIERS[0]["glow"], node)
	var reach := WorldStimuli.signature(node.hearth(), 5.0)
	ok("a small foundry alone carries over the wall at night", reach["noise"] > 35.0 and reach["light"] > 35.0 and WorldStimuli.strongest(node.hearth() + Vector3(30, 0, 0)) != null, reach)
	WorldStimuli.silence(node)
	WorldStimuli.hushed = p.zone.in_camp
	await stand(0, Foundry.FRONT + Vector3(-48, 0, 0))
	p.player.set_meta(&"crouching", true)
	var z: CharacterBody3D = p._make_zombie(9301, p.zone.to_global(_ground(0, Vector3(38, 0, 0))), false, 0, false, p._packs.size() - 1)
	z.home = z.global_position
	z.home_range = 4.0
	await ticks(40)
	ok("a cold foundry draws nobody", z._lure_left == 0.0, z._lure_left)
	var before := z.global_position.distance_to(node.hearth())
	for k in 300:
		await get_tree().physics_frame
		p.player.health = 100.0
		if k % 10 == 0:
			WorldStimuli.sound(Kind.HUM, node.hearth(), Foundry.TIERS[0]["hum"], node)
			WorldStimuli.sound(Kind.GLOW, node.hearth(), Foundry.TIERS[0]["glow"], node)
	ok("a burning one brings an infected towards the fire", z._lure_left > 0.0 and z._lure.distance_to(node.hearth()) < 3.0 and z.global_position.distance_to(node.hearth()) < before - 3.0, "%.0f m to %.0f m" % [before, z.global_position.distance_to(node.hearth())])
	z.queue_free()
	p._zombies.clear()
	p.player.remove_meta(&"crouching")
	WorldStimuli.silence(node)
	await stand(0, Foundry.FRONT)
	c.set_power(0, true)
	finished += 1


func _ground(i: int, local: Vector3) -> Vector3:
	var at := c.spot_of(i, local)
	return Vector3(at.x, Places.height_at(at.x, at.z) + 0.05, at.z)


# The tiers

func _check_tiers() -> void:
	var node: Station = f.rows[0]["node"]
	stock_up(0, 24)
	p.trading.scrap = 50
	ok("without the Scrap there is no upgrade", not f.upgrade(0) and f.rows[0]["tier"] == 1 and p.trading.scrap == 50)
	p.trading.scrap = 500
	var looks: Array[Dictionary] = [drawn(node)]
	var speeds: Array[float] = []
	for tier: int in [1, 2, 3]:
		if tier > 1:
			var had: int = p.trading.scrap
			ok("Scrap buys the %s" % Foundry.TIERS[tier - 1]["name"], f.upgrade(0) and p.trading.scrap == had - Foundry.TIERS[tier - 1]["cost"] and f.rows[0]["tier"] == tier, [had, p.trading.scrap])
			looks.append(drawn(node))
			ok("the station is rebuilt bigger", node.tier == tier and looks[-1]["corners"] > looks[-2]["corners"] and looks[-1]["top"] > looks[-2]["top"], looks)
		stock_up(0, 24)
		f.enqueue(0, "steel")
		f.advance(0, 2.0)
		speeds.append(f.progress(0) * 20.0 / 2.0)
		await both(1)
		ok("tier %d burns with its own glow, hum and light" % tier, node.running and node.glow() > 1.25 and heard(0, Kind.HUM).radius == Foundry.TIERS[tier - 1]["hum"] and heard(0, Kind.GLOW).radius == Foundry.TIERS[tier - 1]["glow"] and node.embers.size() > 0 and node.embers.all(func(piece: MeshInstance3D) -> bool: return piece.material_override in [node._coat, node._heart]), node.glow())
		await _check_walls(tier)
	ok("each works faster than the last", is_equal_approx(speeds[0], 1.0) and is_equal_approx(speeds[1], 1.6) and is_equal_approx(speeds[2], 2.5), speeds)
	ok("has a longer line and a deeper hopper", Foundry.TIERS[0]["line"] < Foundry.TIERS[1]["line"] and Foundry.TIERS[1]["line"] < Foundry.TIERS[2]["line"] and f.plan(0)["hopper"] == 96)
	ok("the smelter has a press, two stacks and a crucible", node.piston != null and node.smoke.size() == 2 and node._rig.has_node("Crucible"))
	var low := INF
	for k in 200:
		await get_tree().process_frame
		node.animate(0.02)
		low = minf(low, node.piston.position.y)
	ok("and the press goes down and up", low < Station.PRESS_LOW + 0.05, low)
	ok("there is nothing beyond it", f.next_plan(0).is_empty() and not f.upgrade(0))
	finished += 1


## Nobody walks through it, and there is nothing solid where nothing is drawn.
func _check_walls(tier: int) -> void:
	await both(2)
	var node: Station = f.rows[0]["node"]
	var space := node.get_world_3d().direct_space_state
	var hits := 0
	for x: float in [-1.4, 0.0, 1.25]:
		var ray := PhysicsRayQueryParameters3D.create(node.global_transform * Vector3(x, 0.6, 2.4), node.global_transform * Vector3(x, 0.6, 0.0), 1, [p.player.get_rid()])
		var hit := space.intersect_ray(ray)
		hits += int(not hit.is_empty() and node.is_ancestor_of(hit["collider"]))
	var high := PhysicsRayQueryParameters3D.create(node.global_transform * Vector3(1.25, 2.2, 2.4), node.global_transform * Vector3(1.25, 2.2, 0.0), 1, [p.player.get_rid()])
	ok("tier %d is solid where it stands" % tier, hits == 3 and space.intersect_ray(high).is_empty() == (tier == 1), hits)


# The five goods

func _check_goods() -> void:
	stock_up(0, 90, 12)
	p.player.take_weapon("m4", 1)
	p.player.equip_weapon("m4")
	for what in Foundry.RECIPES:
		ok("%s goes in line" % what["label"], f.enqueue(0, what["id"]), f.hindrance(0, what["id"]))
	ok("salvage and steel are used up", f.rows[0]["salvage"] == 90 - 12 and f.rows[0]["tray"].count("steel") == 6, [f.rows[0]["salvage"], f.rows[0]["tray"].slots])
	ok("the wait is as long as the recipes say", absf(f.time_left(0) - 175.0 / 2.5) < 1.0, f.time_left(0))
	ok("one long step works through several", f.advance(0, 60.0) == 4 and f.rows[0]["line"].size() == 1)
	f.advance(0, 20.0)
	var tray: Trunk = f.rows[0]["tray"]
	ok("all five come out", tray.count("steel") == 7 and tray.count("barricade") == 1 and tray.count("armor") == 1 and tray.count("ingot") == 1 and tray.count("ammo") == 60, tray.slots)
	pack.slots.clear()
	p.player._ammo["m4"]["reserve"] = 0
	f.collect_all(0)
	ok("Take All brings them to the player", tray.used() == 0 or pack.used() == pack.capacity, [tray.slots, pack.slots])
	ok("ammo goes to the gun it is for", p.player._ammo["m4"]["reserve"] == 60, p.player._ammo["m4"])
	var left := tray.slots.duplicate(true)
	ok("a full pack leaves the rest in the tray", pack.count("steel") + tray.count("steel") == 7 and pack.count("ingot") + tray.count("ingot") == 1, left)
	# They are the real thing.
	pack.slots.clear()
	pack.add("armor")
	p.player.armor = 0.0
	ok("a plate goes on", p.logistics.use_item(pack, 0) and p.player.armor > 0.0, p.player.armor)
	pack.add("barricade")
	ok("a kit sets up a wall", p.logistics.use_item(pack, 0) and p.forts._from_kit)
	p.forts._leave()
	# Cancelling, and a tray with no room.
	stock_up(0, 10, 3)
	f.enqueue(0, "ingot")
	ok("a job can be cancelled for all it took", f.cancel(0, 0) and f.rows[0]["salvage"] == 10 and tray.count("steel") == 3 and not f.cancel(0, 0))
	stock_up(0, 10)
	tray.add("fuel_can", tray.capacity)
	f.enqueue(0, "steel")
	f.advance(0, 60.0)
	await both(2)
	ok("a full tray holds the job and lets the fire go out", f.jammed(0) and not f.smelting(0) and f.rows[0]["node"].glow() == 0.0 and heard(0, Kind.HUM) == null and tray.count("steel") == 0)
	tray.slots.clear()
	await both(3)
	ok("room in the tray lets it finish", tray.count("steel") == 1 and f.rows[0]["line"].is_empty(), tray.slots)
	finished += 1


# The Trading Post

func _check_trade() -> void:
	pack.slots.clear()
	pack.add("ingot", 2)
	var at: Vector3 = p.trading.trade_at()
	p.player.global_position = p._open_ground(at + Vector3(0.4, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await both(8)
	await press_interact()
	ok("the Trading Post opens", p.trading.ui_open(), p.trading.offered())
	var sell: Button = null
	for row: Button in p.trading.hud._shop_rows.get_children():
		if row.text.contains("Trade Ingot"):
			sell = row
	ok("it buys Trade Ingots", sell != null and sell.text.contains("2 held") and not sell.disabled, sell.text if sell else "")
	await both(4)
	ok("its rows stay put long enough to be clicked", is_instance_valid(sell) and not sell.is_queued_for_deletion())
	var had: int = p.trading.scrap
	await press_key(KEY_I)
	ok("key I sells one for Scrap", p.trading.scrap == had + 45 and pack.count("ingot") == 1, [had, p.trading.scrap])
	ok("and so does the button", p.trading.sell_for_scrap("ingot") and p.trading.scrap == had + 90 and pack.count("ingot") == 0)
	ok("with none left there is no sale", not p.trading.sell_for_scrap("ingot") and not p.trading.sell_for_scrap("steel") and p.trading.scrap == had + 90)
	ok("the Scrap is on disk", FileAccess.get_file_as_string(FILES[2]).contains("%d" % p.trading.scrap))
	p.trading.close_ui()
	await both(2)
	finished += 1


# On disk

func _check_disk() -> void:
	c.claim(2, "WOLF", 1)
	stock_up(0, 41, 5)
	f.enqueue(0, "ammo")
	f.enqueue(0, "ingot")
	f.advance(0, 4.0)
	f.rows[2]["salvage"] = 9
	f.set_banked(2, true)
	f.save()
	var left: float = f.rows[0]["line"][0]["left"]
	var kept := FileAccess.get_file_as_string(FILES[0])
	for row in f.rows:
		row.merge({"tier": 1, "salvage": 0, "banked": false, "line": [] as Array[Dictionary], "tray": Trunk.new(8)}, true)
	f.refresh()
	ok("forgotten in memory", f.rows[0]["node"].tier == 1)
	f.restore()
	ok("read back: tier, salvage, both jobs, how far, and the tray", f.rows[0]["tier"] == 3 and f.rows[0]["node"].tier == 3 and f.rows[0]["salvage"] == 37 and f.rows[0]["line"].size() == 2 and f.rows[0]["line"][0]["weapon"] == "m4" and absf(f.rows[0]["line"][0]["left"] - left) < 0.01 and f.rows[0]["tray"].count("steel") == 1, f.rows[0])
	ok("each base has its own", f.rows[2]["tier"] == 1 and f.rows[2]["salvage"] == 9 and f.rows[2]["banked"] and f.rows[1]["salvage"] == 0)
	f.owner_name = "someone_else"
	f.restore()
	ok("and so has each player", f.rows[0]["tier"] == 1 and f.rows[0]["salvage"] == 0)
	f.save()
	f.owner_name = ""
	f.restore()
	ok("neither writes over the other", f.rows[0]["tier"] == 3 and f.rows[0]["salvage"] == 37)
	print("The parse errors that follow are the damaged files of this check.")
	for junk: String in ["", "{ not json", "[1]", '{"owners": {"local": {"farmhouse": {"tier": 99, "salvage": -5, "banked": 3, "line": [7, {"id": "gold", "left": 1}, {"id": "steel", "left": "x"}, {"id": "ammo", "left": 5, "weapon": "zzz"}, {"id": "steel", "left": 900}], "tray": [{"id": "gold", "n": 1}, {"id": "steel", "n": 900}]}}}}']:
		var file := FileAccess.open(FILES[0], FileAccess.WRITE)
		file.store_string(junk)
		file.close()
		f.restore()
		var row := f.rows[0]
		ok("a damaged file does no harm", row["tier"] in [1, 3] and row["salvage"] == 0 and not row["banked"] and row["line"].size() <= 1 and (row["line"].is_empty() or row["line"][0]["left"] == 20.0) and row["tray"].count("steel") in [0, 6], row["line"])
	var file := FileAccess.open(FILES[0], FileAccess.WRITE)
	file.store_string(kept)
	file.close()
	f.restore()
	finished += 1


# Friends, without a server

func _check_friends() -> void:
	c.accept(501, [[1, "OWL", 2, 1]])
	f.accept(501, [[1, 3, 1]])
	var node: Station = f.rows[1]["node"]
	ok("a friend's smelter stands and burns here too", node.tier == 3 and node.running and node.glow() > 1.25)
	ok("but is not ours to work", not f.enqueue(1, "steel") and not f.upgrade(1) and f.feed(1) == 0 and f.rows[1]["tier"] == 1)
	c.accept(501, [[1, "OWL", 2, 0]])
	ok("their blackout puts it out", not node.running)
	for junk: Variant in [null, 7, "x", [1], [[1]], [["a", 2, 1]], [[99, 1, 1]], [[1, {}, null]], [[1, NAN, 1]]]:
		f.accept(502, junk)
	ok("nonsense from a friend is dropped", (f._friends.get(502, {}) as Dictionary).is_empty())
	ok("friends are told of ours", f.share().size() == 2 and f.share()[0].slice(0, 2) == [0, 3], f.share())
	c._tick_friends(0.0)
	f._tick_friends(0.0)
	ok("a friend who leaves takes theirs along", not c.claimed(1) and not f._friends.has(501))
	f.refresh()
	ok("and our own stands there again", node.tier == 1)
	finished += 1


# Far from where the world began, its solid parts have to come along

func _check_origin() -> void:
	c.set_power(2, true)
	await stand(2, Foundry.FRONT)
	var node: Station = f.rows[2]["node"]
	var ray := PhysicsRayQueryParameters3D.create(node.global_transform * Vector3(-1.4, 0.6, 2.0), node.global_transform * Vector3(-1.4, 0.6, 0.0), 1, [p.player.get_rid()])
	var hit := node.get_world_3d().direct_space_state.intersect_ray(ray)
	ok("after the origin moved the foundry is where it is seen", not hit.is_empty() and node.is_ancestor_of(hit["collider"]) and c.offered().contains("Foundry: Scrap Bench"), [p._frame, c.offered()])
	finished += 1


func _check_reset() -> void:
	f.reset()
	ok("a reset leaves cold, empty Scrap Benches", f.rows.all(func(row: Dictionary) -> bool: return row["tier"] == 1 and row["salvage"] == 0 and row["line"].is_empty() and row["tray"].used() == 0 and row["node"].glow() == 0.0 and row["node"].tier == 1))
	f.restore()
	ok("on disk as well", f.rows[0]["tier"] == 1 and f.rows[0]["salvage"] == 0)
	c.wipe()
	finished += 1
