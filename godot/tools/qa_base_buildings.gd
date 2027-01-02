extends Node
## The buildings of a base in the game itself: a base saved before there were any keeps all it had,
## the player walks through the door of a home and into every workshop, on flat ground and on a
## slope, and what is in them does what it says.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_buildings.tscn -- --no-signin

const Facing := preload("res://tools/qa_look.gd")
const Bases := preload("res://scripts/player_bases/player_bases_manager.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Rooms := preload("res://scripts/player_bases/player_base_rooms.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const SAVE := "user://qa_base_buildings.json"
const SKILL_SAVE := "user://qa_base_buildings_skills.json"
## Every bay taken, the way a base from before the home and the towers could be.
const OLD := {"0": ["generator", 3], "1": ["turret", 3], "2": ["gunsmith", 2], "3": ["vault", 3], "4": ["garage", 1]}

var fails := 0
var p: Node3D
var bases: Bases


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		p.player.health = maxf(p.player.health, 60.0)
		await get_tree().physics_frame


func _wipe() -> void:
	Save.path = SAVE
	SkillTrees.save_override = SKILL_SAVE
	for path: String in [SAVE, SKILL_SAVE]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	bases = p.player_bases
	_rules()
	var spots := _grounds()
	await _keeps_all(spots[0])
	await _builds()
	await _walks("on flat ground")
	await _home()
	await _bench()
	await _vault()
	await _power()
	await _ladders()
	await _alarm()
	await _on_slope(spots[1])
	p.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_wipe()
	Save.path = Save.DEFAULT
	SkillTrees.save_override = ""
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _rules() -> void:
	ok("a home needs a corner", Catalog.fits("home", 8) and not Catalog.fits("home", 2) and not Catalog.fits("vault", 9) and not Catalog.fits("walls", 1))
	var apart := INF
	for i in Catalog.BAYS:
		for j in i:
			var gap := (Catalog.bay_offset(i) - Catalog.bay_offset(j)).abs()
			var need := Catalog.pad_half("garage" if i < Catalog.RING else "", i) + Catalog.pad_half("", j)
			apart = minf(apart, maxf(gap.x - need.x, gap.z - need.x))
	ok("no two spots share ground", apart > 0.0, snappedf(apart, 0.01))
	var row := Rules.clean({"uid": "0123456789abcdef", "at": [0, 0, 0], "yaw": 0.0, "bays": {
		"0": {"kind": "home", "tier": 1}, "1": {"kind": "vault", "tier": 9}, "2": {"kind": "vault", "tier": 1}, "3": {"kind": "turret", "tier": 1},
		"4": {"kind": "turret", "tier": 1}, "5": {"kind": "turret", "tier": 1}, "6": {"kind": "turret", "tier": 1}, "8": {"kind": "home", "tier": 2}}})
	ok("others only believe a base that can be built", row["bays"].keys() == ["1", "3", "4", "5", "8"] and row["bays"]["1"]["tier"] == 3, row["bays"])
	ok("the server puts people into the bed of the home", Rules.bunk_of(row).distance_to(Vector3(-Catalog.LOT, Rules.bunk_of(row).y, -Catalog.LOT)) < 2.0, Rules.bunk_of(row))


## A flat place and one on a slope.
func _grounds() -> Array[Vector3]:
	var flat := Vector3.INF
	var steep := Vector3.INF
	var least := INF
	var most := 0.0
	for x in range(-600, 700, 45):
		for z in range(-600, 600, 45):
			var spot := Vector3(x, Places.height_at(x, z), z)
			var low := INF
			var high := -INF
			for k in 8:
				var h := Places.height_at(x + sin(TAU * k / 8.0) * 12.0, z + cos(TAU * k / 8.0) * 12.0)
				low = minf(low, h)
				high = maxf(high, h)
			if spot.y < 1.0 or high - low > 4.0 or (high - low >= least and high - low <= most) or not bool(bases.valid_surface(spot)["ok"]):
				continue
			if high - low < least:
				least = high - low
				flat = spot
			elif high - low > most:
				most = high - low
				steep = spot
	print("flat ", flat, " rises ", snappedf(least, 0.1), ", steep ", steep, " rises ", snappedf(most, 0.1))
	return [flat, steep]


func stand(spot: Vector3, yaw := 0.0) -> void:
	p.player.global_position = p.zone.to_global(spot)
	p.player.velocity = Vector3.ZERO
	p.player.look_yaw = yaw
	p.player.camera_rig.yaw = yaw
	await ticks(3)


func here() -> Vector3:
	return p.zone.to_local(p.player.global_position)


func _go_to(spot: Vector3) -> void:
	var at: Vector3 = p._open_ground(spot + Vector3.UP * 0.2)
	p.player.global_position = at
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)


func _keeps_all(spot: Vector3) -> void:
	await _go_to(spot)
	ok("a base stands", bases.plant_core(spot), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases.walls_tier = 2
	bases.stash_hardware = 900
	bases.stash_scrap = 77
	bases.wear = {"w3": 100.0, "b4": 40.0}
	for key: String in OLD:
		bases._bays[key] = {"kind": OLD[key][0], "tier": OLD[key][1]}
	bases.save_state()
	bases._bays = {}
	bases.load_state()
	var kept := OLD.keys().all(func(key: String) -> bool: return bases._bays.get(key, {}).get("kind", "") == OLD[key][0] and int(bases._bays[key]["tier"]) == OLD[key][1])
	ok("a base from before keeps every machine and its tier", kept, bases._bays)
	ok("and its vault and its damage", bases.stash_hardware == 900 and bases.stash_scrap == 77 and bases.wear.get("w3") == 100.0)
	bases.wear = {}


func _builds() -> void:
	bases.trade.hardware = 99999
	bases.trade.scrap = 9999
	bases._bays = {}
	bases._raise()
	var plan := {"generator": 0, "gunsmith": 1, "armory": 2, "vault": 3, "garage": 5, "turret": 4, "home": 8, "tower": 9}
	for kind: String in plan:
		for tier in 3:
			ok("%s tier %d goes up" % [kind, tier + 1], bases.place_or_upgrade(kind, plan[kind]), bases.last_error)
			await ticks(2)
	ok("a second home is refused", not bases.place_or_upgrade("home", 10), bases.last_error)
	ok("a home on a bay by the wall is refused", not bases.place_or_upgrade("tower", 6), bases.last_error)
	await ticks(60)


## Straight ahead for a while, from a spot in front of a bay.
func _walk_in(i: int, from: Vector3, how_long: int) -> Vector3:
	var turn := Catalog.bay_turn(i) + bases._yaw
	var start: Vector3 = bases.bay_spot(i) + from.rotated(Vector3.UP, turn)
	start.y = Places.height_at(start.x, start.z) + 0.15
	await stand(start, turn)
	await ticks(10)
	Input.action_press("move_forward")
	await ticks(how_long)
	Input.action_release("move_forward")
	await ticks(12)
	return (here() - bases.bay_spot(i)).rotated(Vector3.UP, -turn)


func _walks(where: String) -> void:
	var got: Vector3
	for i in Catalog.BAYS:
		var kind := String(bases.bay_of(i).get("kind", ""))
		if kind == "home":
			got = await _walk_in(i, Vector3(Rooms.DOOR.x, 0, 5.2), 70)
			ok("the player walks through the door of the home %s" % where, absf(got.x) < Rooms.HALF and got.z < Rooms.HALF - 0.4 and absf(got.y) < 0.3, got)
		elif Rooms.has_shop(kind):
			got = await _walk_in(i, Vector3(0.0 if kind != "garage" else 0.9, 0, 4.4), 70)
			bases.trade.hardware = maxi(bases.trade.hardware, 50)  # The vault asks for something to put in it.
			var use: String = {"gunsmith": "Gunsmith Bay", "garage": "Repair and Refuel", "armory": "Magazines", "vault": "Store", "generator": " the "}[kind]
			ok("the player walks into the %s %s" % [kind, where], got.z < 1.5 and absf(got.y) < 0.35 and await Facing.about(p, use), [got, use])


func _home() -> void:
	var i := 8
	var turn := Catalog.bay_turn(i) + bases._yaw
	var uses := Rooms.uses(3)
	p.survival.satchel.clear()
	p.survival.satchel.add("potato", 1)
	p.get_node(^"Wildlife").set("cooked_meat", 1)
	for use: String in uses:
		await stand(bases.bay_spot(i) + uses[use].rotated(Vector3.UP, turn) + Vector3.UP * 0.05, turn)
		await ticks(6)
		var words: String = {"bed": "Rest", "desk": "Open Base Builder", "pantry": "Open the Pantry", "fridge": "Open the Fridge", "stove": "Cook Meat and Potatoes", "armor": "Put On Fresh Armor"}[use]
		var found: bool = await Facing.about(p, words)
		var off: Vector3 = here() - bases.bay_spot(i) - uses[use].rotated(Vector3.UP, turn)
		ok("somebody can stand at the %s, and it is offered" % use, Vector2(off.x, off.z).length() < 0.3 and found, off)
	# From behind each outer wall, looking straight at the bed.
	var bed_at: Vector3 = bases.bay_spot(i) + uses["bed"].rotated(Vector3.UP, turn)
	var through := []
	for k in 4:
		var out: Vector3 = bases.bay_spot(i) + Vector3(uses["bed"].x if k % 2 == 0 else [1.0, -1.0][k / 2] * 3.4, 0.0, uses["bed"].z if k % 2 == 1 else [1.0, -1.0][k / 2] * 3.4).rotated(Vector3.UP, turn)
		await stand(Vector3(out.x, Places.height_at(out.x, out.z) + 0.2, out.z), turn)
		await ticks(6)
		await Facing.at(p, p.zone.to_global(bed_at + Vector3.UP * 0.5))
		if "Rest" in Facing.said(p):
			through.append(k)
	ok("nobody rests in it through a wall", through.is_empty(), through)
	p.player.health = 61.0
	bases._offer_home(bases, "bed", "E", true)
	ok("a rest in the bed heals", p.player.health >= p.player.max_health)
	var scrap := int(bases.trade.scrap)
	p.player.armor = 0.0
	bases._offer_home(bases, "armor", "E", true)
	ok("the stand gives armor for scrap", p.player.armor >= p.player.MAX_ARMOR and int(bases.trade.scrap) == scrap - bases.ARMOR)
	bases._offer_home(bases, "stove", "E", true)
	ok("the stove cooks what is carried", p.survival.satchel.count("meat_potatoes") == 1 and p.survival.satchel.count("potato") == 0, p.survival.satchel.words())
	bases._offer_home(bases, "desk", "E", true)
	ok("the desk opens the plan", bases.builder.open)
	await _by_pad(bases)
	bases.builder.close()
	var bed: Vector3 = bases.bunk_spot()
	await stand(bed)
	await ticks(20)
	ok("who wakes up in the bed stands beside it", here().distance_to(bed) < 0.6, here() - bed)
	bases.wear = {"b8": 100.0}
	ok("nothing works in a home that is broken down", not await Facing.about(p, "Rest"))
	bases.wear = {}


## What lies in front of the vault and the vault itself are each there for whoever aims at them.
func _vault() -> void:
	var i: int = bases._bay_with("vault")
	var turn := Catalog.bay_turn(i) + bases._yaw
	bases.trade.hardware = maxi(bases.trade.hardware, 50)
	await stand(bases.bay_spot(i) + Vector3(0, 0.1, 1.0).rotated(Vector3.UP, turn), turn)
	await ticks(10)
	ok("the vault can be aimed at", await Facing.about(p, "Store"), Facing.said(p))
	var away: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, p.player.look_yaw)
	var pile: Node3D = p.logistics.supplies.leave("salvage", 5, p.player.global_position + away * 0.18 + Vector3.UP * 0.3)
	await ticks(60)
	await Facing.at(p, pile)
	ok("and so can what lies at its foot", Facing.said(p).contains("Raw Salvage"), Facing.said(p))
	ok("with the vault still there above it", await Facing.about(p, "Store"), Facing.said(p))
	p.logistics.pack.slots.clear()
	p.logistics.collect(pile)


func _bench() -> void:
	var gun := String(p.player.weapon)
	var had := int(p.player.reserve) if p.player.get("reserve") != null else -1
	var scrap := int(bases.trade.scrap)
	bases._press_rounds(bases, 2)
	ok("the ammo bench presses rounds for scrap", int(bases.trade.scrap) == scrap - 16, [gun, had, p.player.get("reserve")])


func _power() -> void:
	bases._bays["6"] = {"kind": "turret", "tier": 1}
	bases._bays["7"] = {"kind": "turret", "tier": 1}
	bases._raise()
	var live := []
	for tier in [1, 2, 3]:
		bases._bays["0"]["tier"] = tier
		live.append(bases.live_turrets().size())
	ok("a generator runs one turret for each tier", live == [1, 2, 3], live)
	bases.wear = {"b4": 100.0}
	ok("a broken turret hands its power on", Array(bases.live_turrets()) == [6, 7], bases.live_turrets())
	bases.wear = {}
	bases.shut_down = true
	ok("without power none of them shoots", bases.live_turrets().is_empty())
	bases.shut_down = false


func _ladders() -> void:
	bases._raise()
	ok("the tower and the terrace have a ladder each", bases._ladders.size() == 2, bases._ladders.keys())
	for key: String in bases._ladders:
		var known: Dictionary = p.landmarks.ladders
		ok("the world knows it", known.values().has(bases._ladders[key]))
	for key: String in bases._ladders:
		var ladder: Node3D = bases._ladders[key]
		await stand(p.zone.to_local(ladder.global_transform * Vector3(0, 0.1, 0.7)))
		await ticks(6)
		var held: bool = ladder.attach(p.player)
		Input.action_press("move_forward")
		for k in 60 * 12:
			await ticks(1)
			if held and p.player.traversal == null:
				break
		Input.action_release("move_forward")
		await ticks(15)
		var on: Vector3 = ladder.global_transform.affine_inverse() * p.player.global_position
		ok("it leads up to the top", held and absf(on.y - ladder.height) < 0.3 and on.z < 0.0 and p.player.is_on_floor(), on)
	# On the deck of the tower, and on the terrace.
	for spot: Array in [[9, 5.2, "tower"], [8, Rooms.TALL + 0.16, "terrace"]]:
		var up: Vector3 = bases.bay_spot(spot[0]) + Vector3.UP * (float(spot[1]) + 0.1)
		await stand(up)
		await ticks(20)
		ok("somebody can stand on the %s" % spot[2], here().distance_to(up) < 0.4, here() - up)


func _alarm() -> void:
	ok("its light was tried out before anybody needs it", bases._lamp_tried and not bases._core.has_node(^"AlarmTrial"))
	bases.show_alarm(true)
	await ticks(40)
	var lamp: Node = bases._core.get_node_or_null(^"AlarmLamp")
	ok("the alarm has a light", lamp != null)
	bases.show_alarm(false)
	await ticks(4)
	ok("and goes out", lamp == null or not is_instance_valid(lamp) or not lamp.visible)


func _on_slope(spot: Vector3) -> void:
	await _go_to(spot)
	ok("the base moves to a slope", bases.move_core(spot), bases.last_error)
	await ticks(60)
	await _walks("on a slope")


## Everything there is to build can be reached without a mouse.
func _by_pad(bases: Node) -> void:
	var press := func(button: JoyButton) -> void:
		for down: bool in [true, false]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			event.pressed = down
			Input.parse_input_event(event)
			await get_tree().process_frame
			await get_tree().process_frame
	var on := func() -> String:
		var now := get_viewport().gui_get_focus_owner()
		return String(now.get_meta(bases.builder.MARK, now.get("text"))) if now else ""
	await press.call(JOY_BUTTON_DPAD_DOWN)
	ok("a controller starts at the first thing to build", on.call() == "walls", on.call())
	await press.call(JOY_BUTTON_DPAD_DOWN)
	await press.call(JOY_BUTTON_A)
	ok("goes down the list, and stays on what it picks", on.call() == "home" and bases.builder.pick == "home", [on.call(), bases.builder.pick])
	for n in 12:
		if get_viewport().gui_get_focus_owner() == bases.builder._go:
			break
		await press.call(JOY_BUTTON_DPAD_DOWN)
	ok("and gets to the button that builds it", get_viewport().gui_get_focus_owner() == bases.builder._go, on.call())
	await press.call(JOY_BUTTON_B)
	ok("B shuts it and leaves nothing behind", not bases.builder.open and get_viewport().gui_get_focus_owner() == null, on.call())
	bases.builder.show_builder()
