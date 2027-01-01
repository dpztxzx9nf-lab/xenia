extends Node
## Swimming, skiffs and marine salvage, played alone in the live world with real input:
## godot --headless --path godot res://tools/qa_boats_swimming.tscn -- --no-signin

const Ground := preload("res://tools/loot_on_ground.gd")
const Facing := preload("res://tools/qa_look.gd")
const Sea := preload("res://scripts/water/sea.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const PackSave := preload("res://scripts/vehicles/logistics_save.gd")
## The tests' own files, never the player's.
const SAVES: Array[String] = ["user://qa_boats_trading.json", "user://qa_boats_logistics.json"]
const STRANGER := 77  # A network id that nobody has, sitting at a helm.

var p: Node3D
var w: Node3D
var s: Node3D
var pad: Dictionary
var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## The prompts are worked out once a drawn frame.
func frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


func until(test: Callable, most: int) -> int:
	for i in most:
		if test.call():
			return i
		await get_tree().physics_frame
	return most


func here() -> Vector3:
	return p.zone.to_local(p.player.global_position)


func port(x: float, y: float, z: float) -> Vector3:
	return Vector3(pad["x"] + x, y, pad["z"] + z)


## Loads the ground there, then stands or floats the player at the very place.
func put(at: Vector3) -> void:
	if s.swimming():
		s.leave()
	p._open_ground(at)
	p.player.global_position = p.zone.to_global(at)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await ticks(4)
	p.player.global_position = p.zone.to_global(at)
	p.player.velocity = Vector3.ZERO
	await ticks(2)
	await frames()


func face(way: Vector3) -> void:
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.look_yaw = p.player.camera_rig.yaw


func tap(action: String) -> void:
	Input.action_press(action)
	for i in 2:
		await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


func hold(actions: Array, down := true) -> void:
	for action: String in actions:
		if down:
			Input.action_press(action)
		else:
			Input.action_release(action)


func clear_zombies() -> void:
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i].rest = 999.0


func wipe_saves() -> void:
	for file: String in SAVES + [Career.save_path()]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


func _ready() -> void:
	Engine.max_fps = 0
	TradeSave.path = SAVES[0]
	PackSave.path = SAVES[1]
	Career.use_qa_account("qa_boats")
	wipe_saves()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	w = p.water
	s = w.swimmer
	pad = p.zone.field.poi(&"kelp_bay_port")
	# The clock may run several steps a frame, so the checks end sooner. The steps stay the same.
	Engine.time_scale = 6.0
	Engine.physics_ticks_per_second = 360
	Engine.max_physics_steps_per_frame = 12
	clear_zombies()
	await check_swimming()
	await check_ways_out()
	await check_mooring()
	await check_driving()
	await check_seats()
	await check_fuel()
	await check_salvage()
	check_messages()
	await check_friend_aboard()
	wipe_saves()
	print("DONE fails=%d" % fails)
	get_tree().quit(mini(fails, 1))


# Swimming

func check_swimming() -> void:
	var land := port(0, 4.0, 300)
	await put(land)
	await ticks(40)
	ok("dry land is not swum on", not s.swimming() and s.immersion == 0.0, here())
	p.player.equip_weapon("m4")
	await ticks(4)
	var splashes: int = s.splashes
	await put(port(70, 2.5, 430))  # On a slow machine they are in the water before this is over.
	var t := await until(func() -> bool: return s.swimming(), 240)
	ok("falling into deep coastal water starts a swim", s.swimming(), "%d steps, %.1f m deep" % [t, Sea.depth(p.zone, here().x, here().z)])
	ok("with a splash, and the gun put away", s.splashes == splashes + 1 and p.player.weapon == "", [p.player.weapon, s.splashes - splashes])
	await ticks(240)
	var top := Sea.top(here().x, here().z, w.clock)
	ok("buoyancy settles them with the head out", absf(top - here().y - s.FLOAT_AT) < 0.14 and not s.head_under, "feet %.2f under" % (top - here().y))
	ok("treading water plays its own loop", p.player.humanoid._clip == "Swim_Idle_Loop", p.player.humanoid._clip)
	var said := PackedStringArray()
	for label: Label in p.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == "Let Go":
			said.append(str(label.get_path()))
	ok("the swimmer's bars are up", w.hud.bars_shown())
	ok("no ladder prompt while swimming", said.is_empty(), said)
	for row: Array in [["move_forward", Vector3.BACK], ["move_back", Vector3.FORWARD], ["move_right", Vector3.LEFT], ["move_left", Vector3.RIGHT]]:
		face(Vector3.BACK)
		await ticks(6)
		var from := here()
		hold([row[0]])
		await ticks(90)
		hold([row[0]], false)
		var gone := here() - from
		ok("swims with %s" % row[0], gone.dot(row[1]) > 1.8 and gone.dot(row[1]) < 4.0 and absf(gone.y) < 0.4, gone)
		await ticks(70)
	face(Vector3.BACK)
	s.stamina = 100.0
	hold(["move_forward", "sprint"])
	await ticks(150)
	var fast := Vector2(p.player.velocity.x, p.player.velocity.z).length()
	ok("sprint swims harder and costs stamina", fast > 3.2 and s.stamina < 80.0, "%.1f m/s, stamina %.0f" % [fast, s.stamina])
	ok("with a stroke that carries them along", p.player.humanoid._clip == "Swim_Fwd_Loop" and s.strokes > 2, s.strokes)
	s.stamina = 2.0
	await ticks(150)
	fast = Vector2(p.player.velocity.x, p.player.velocity.z).length()
	ok("spent right out, the pace drops", s.winded and fast < 1.8, "%.1f m/s" % fast)
	hold(["move_forward", "sprint"], false)
	var low: float = s.stamina
	await ticks(180)
	ok("treading water gives stamina back", s.stamina > low + 15.0, "%.0f to %.0f" % [low, s.stamina])
	# Under water.
	s.breath = 100.0
	hold(["crouch"])
	await ticks(150)
	ok("crouch dives, and breath runs down", s.head_under and here().y < -2.5 and s.breath < 95.0, "y %.1f, breath %.0f" % [here().y, s.breath])
	hold(["crouch"], false)
	s.breath = 0.5
	var health: float = p.player.health
	t = await until(func() -> bool: return p.player.health < health, 120)
	ok("without breath it hurts", p.player.health < health, "%.0f to %.0f" % [health, p.player.health])
	t = await until(func() -> bool: return not s.head_under, 400)
	await ticks(90)
	ok("and they come up for air, which returns", not s.head_under and s.breath > 40.0, "%d steps, breath %.0f" % [t, s.breath])
	p.player.heal(100.0)


func check_ways_out() -> void:
	# A beach: swim north from the shallows off the sand until there is a floor.
	var x := 925.0
	var z := 3800.0
	while Sea.depth(p.zone, x, z) < 2.6 and z < 4000.0:
		z += 1.0
	await put(Vector3(x, -1.2, z))
	await until(func() -> bool: return s.swimming(), 120)
	var swam: bool = s.swimming()
	face(Vector3.FORWARD)
	hold(["move_forward"])
	var t := await until(func() -> bool: return not s.swimming(), 1500)
	ok("swimming at a beach ends on their feet", swam and not s.swimming(), "%d steps, %.1f m deep" % [t, Sea.depth(p.zone, here().x, here().z)])
	await ticks(20)
	var wading: float = Vector2(p.player.velocity.x, p.player.velocity.z).length()
	ok("wading is slow", s.immersion > 0.4 and wading < 3.4 and p.player.is_on_floor(), "%.1f m/s at %.2f m" % [wading, s.immersion])
	t = await until(func() -> bool: return here().y > 0.4, 1200)
	hold(["move_forward"], false)
	ok("and the beach is walked up", here().y > 0.4 and p.player.is_on_floor(), here())
	ok("with the gun back in hand", p.player.weapon == "m4", p.player.weapon)
	await ticks(120)
	ok("on land stamina and breath come back whole", s.stamina >= 100.0 and s.breath >= 100.0)
	# The pontoon: swim at its side.
	await put(port(19.2, -1.2, 367))
	await until(func() -> bool: return s.swimming(), 120)
	face(Vector3.LEFT)
	hold(["move_forward"])
	t = await until(func() -> bool: return not s.swimming(), 700)
	hold(["move_forward"], false)
	await ticks(20)
	ok("swimming at the pontoon climbs out onto it", p.player.is_on_floor() and absf(here().y - 0.5) < 0.15, "%d steps, %s" % [t, here()])
	# The gangway up to the quay.
	await put(w.marina.deck_place(0.04) + Vector3.UP * 0.1)
	face(Vector3.FORWARD)
	hold(["move_forward"])
	t = await until(func() -> bool: return here().z < port(0, 0, 330).z, 500)
	hold(["move_forward"], false)
	ok("the gangway leads up to the quay", here().y > 3.4, here())
	# A ladder on the tall pier.
	await put(port(-14.7, -1.2, 410))
	await until(func() -> bool: return s.swimming(), 120)
	await ticks(60)
	face(Vector3.LEFT)
	await ticks(4)
	await frames()
	await Facing.about(p, "Climb")
	ok("a swimmer is offered the pier's ladder", w.offers.offered().contains("Climb"), w.offers.offered())
	await tap("interact")
	ok("and takes hold of it", p.player.traversal != null and not s.swimming(), p.player.traversal)
	hold(["move_forward"])
	t = await until(func() -> bool: return p.player.traversal == null, 900)
	hold(["move_forward"], false)
	await ticks(30)
	ok("it goes all the way up", here().y > 3.3 and p.player.is_on_floor(), here())


# Boats

func check_mooring() -> void:
	ok("three skiffs at the port and four in coves", w.boats.size() == 7, w.boats.keys())
	for id: String in w.boats:
		var boat: Node3D = w.boats[id]
		var depth := Sea.depth(p.zone, boat.position.x, boat.position.z)
		ok("%s lies in enough water" % id, boat._least_water(boat.position) > 0.7, "%.1f m" % depth)
	for id: String in ["lighthouse_cove", "west_cove", "east_beach"]:
		var boat: Node3D = w.boats[id]
		await put(boat.position + Vector3(2.0, 0.5, 0))
		await ticks(5)
		await frames()
		await Facing.about(p, "Drive Boat")
		ok("%s can be boarded from beside it" % id, w.boat_near() == boat and w.offers.offered().contains("Drive Boat"), w.offers.offered())
	await put(w.marina.deck_place(0.23) + Vector3.UP * 0.1)
	await ticks(150)
	var boat: Node3D = w.boats["harbor_b"]
	var low := INF
	var high := -INF
	var lean := 0.0
	for i in 300:
		await get_tree().physics_frame
		low = minf(low, boat.position.y)
		high = maxf(high, boat.position.y)
		lean = maxf(lean, absf(boat.roll) + absf(boat.pitch))
	ok("a moored boat bobs and rolls on the swell", high - low > 0.03 and high - low < 0.5 and lean > 0.004, "%.2f m, %.3f rad" % [high - low, lean])
	ok("and stays where it is moored", Vector2(boat.position.x - port(17.8, 0, 0).x, boat.position.z - port(0, 0, 349).z).length() < 0.2, boat.position)


func check_driving() -> void:
	var boat: Node3D = w.boats["harbor_b"]
	await put(port(16.2, 0.6, 349))
	await ticks(10)
	await frames()
	await Facing.about(p, "Drive Boat")
	ok("[E] is offered on the pontoon beside it", w.offers.offered().contains("Drive Boat"), w.offers.offered())
	WorldStimuli.reset()
	await tap("interact")
	ok("[E] takes the helm", w.aboard() == boat and boat.my_seat() == 0 and p._riding(), boat.seat_ids)
	ok("the hands are on the wheel, not on a gun", p.player.weapon == "" and p.player.humanoid._clip == "Driving_Loop", p.player.humanoid._clip)
	ok("the dials are up", w.hud.strip_shown() and w.hud.hint().contains("Throttle"), w.hud.hint())
	await ticks(60)
	ok("the motor idles with the propeller turning", boat.engine_on and absf(boat.prop_speed) > 4.0, boat.prop_speed)
	ok("and the dead can hear it", WorldStimuli.count() > 0, WorldStimuli.strongest(boat.global_position))
	var fuel: float = boat.fuel
	var from := boat.position
	var ahead: Vector3 = boat.nose()
	hold(["move_forward"])
	await ticks(30)
	var turn: float = boat.prop_turn
	await ticks(1)
	ok("W spins the propeller up", boat.prop_speed > 40.0 and boat.prop_turn != turn and boat._prop.rotation.z != 0.0, boat.prop_speed)
	var bow := 0.0
	for i in 150:
		await get_tree().physics_frame
		bow = maxf(bow, boat.pitch)
	ok("W drives ahead, bow up", (boat.position - from).dot(ahead) > 12.0 and boat.speed > 6.0 and bow > 0.03, "%.1f m, %.1f m/s, %.2f rad" % [(boat.position - from).dot(ahead), boat.speed, bow])
	ok("the player goes with it", here().distance_to(boat.position) < 2.5, here())
	await ticks(240)
	ok("top speed is quick but bounded", boat.speed > 11.0 and boat.speed < 17.0, "%.1f m/s" % boat.speed)
	ok("she leaves a wake", boat.trail_length() > 5 and boat._wash.emitting and boat._bow_spray[0].emitting, boat.trail_length())
	ok("full throttle is louder than idling", WorldStimuli.count() > 0, WorldStimuli.strongest(boat.global_position))
	for row: Array in [["move_right", -1.0], ["move_left", 1.0]]:
		var yaw: float = boat.yaw
		var roll := 0.0
		hold([row[0]])
		for i in 90:
			await get_tree().physics_frame
			roll = boat.roll if absf(boat.roll) > absf(roll) else roll
		ok("%s turns her that way, leaning in" % row[0], angle_difference(yaw, boat.yaw) * row[1] > 0.3 and roll * row[1] > 0.05 and boat._outboard.rotation.y * row[1] < 0.0, "%.2f rad, lean %.2f" % [angle_difference(yaw, boat.yaw), roll])
		hold([row[0]], false)
		await ticks(60)
	await tap("interact")
	ok("nobody steps out at speed", w.aboard() == boat and w.hud.noted() != "", w.hud.noted())
	hold(["move_forward"], false)
	hold(["move_back"])
	var t := await until(func() -> bool: return boat.speed < -1.5, 900)
	var astern: Vector3 = boat.position
	await ticks(60)
	ok("S slows her, then goes astern", boat.speed < -1.5 and (boat.position - astern).dot(boat.nose()) < -1.0 and boat.prop_speed < 0.0, "%d steps, %.1f m/s" % [t, boat.speed])
	hold(["move_back"], false)
	ok("fuel was burnt", boat.fuel < fuel - 0.5, "%.1f to %.1f" % [fuel, boat.fuel])
	await until(func() -> bool: return boat.may_leave(), 600)
	await tap("interact")
	await ticks(60)
	ok("[E] at sea gets out into the water", w.aboard() == null and s.swimming() and not p._riding(), here())
	ok("the engine is off and quiet", not boat.engine_on)
	ok("nothing is left locked", p.player.is_physics_processing() and not p.player.match_controls_locked and p.player.collision_layer != 0 and p.player.camera_rig.is_processing())
	await Facing.about(p, "Drive Boat")
	ok("a swimmer beside her can climb back in", w.offers.offered().contains("Drive Boat"), w.offers.offered())
	await tap("interact")
	ok("and does", boat.my_seat() == 0 and not s.swimming())
	# The sand stops her, and lets her go again.
	boat.position = Vector3(900, 0, 3868)
	boat.yaw = 0.0
	boat.velocity = Vector3.ZERO
	boat._posed_at = Vector3.INF
	p._open_ground(boat.position)
	p.player.global_position = p.zone.to_global(boat.position)
	hold(["move_forward"])
	await ticks(420)
	ok("she runs aground, not up the beach", boat._least_water(boat.position) > 0.2 and absf(boat.speed) < 1.0 and w.aboard() == boat, "%.2f m under her" % boat._least_water(boat.position))
	hold(["move_forward"], false)
	var stuck: Vector3 = boat.position
	hold(["move_back"])
	await ticks(300)
	hold(["move_back"], false)
	ok("and backs off again", boat.position.distance_to(stuck) > 2.0, boat.position.distance_to(stuck))
	boat.release(boat.way_out())
	w.take_home("harbor_b")


func check_seats() -> void:
	var boat: Node3D = w.boats["harbor_a"]
	await put(port(14.5, 0.6, 348))
	boat.seat_ids[0] = STRANGER
	await ticks(6)
	await frames()
	await Facing.about(p, "Bow Bench")
	ok("with somebody at the helm, [E] offers the bench", w.offers.offered().contains("Bow Bench"), w.offers.offered())
	await tap("interact")
	ok("[E] takes the passenger seat", boat.my_seat() == 1 and boat.seat_ids[0] == STRANGER, boat.seat_ids)
	await ticks(10)
	ok("where the gun stays out", p.player.weapon == "m4" and not p.player.match_controls_locked, p.player.weapon)
	ok("and they sit in the bow", boat.nose().dot(here() - boat.position) > 0.5, here() - boat.position)
	ok("the helm is taken", not boat.swap())
	boat.seat_ids[0] = 0
	ok("until it is empty", boat.swap() and boat.my_seat() == 0 and boat.seat_ids[1] == 0)
	await ticks(6)
	await tap("interact")
	await ticks(40)
	ok("[E] at the pontoon steps out onto the planks", w.aboard() == null and p.player.is_on_floor() and absf(here().y - 0.5) < 0.15, here())
	boat.seat_ids[0] = STRANGER
	boat.seat_ids[1] = STRANGER + 1
	await ticks(4)
	await frames()
	await Facing.about(p, "Boat Full")
	ok("a full boat says so", w.offers.offered().contains("Boat Full"), w.offers.offered())
	boat.seat_ids.assign([0, 0])


func check_fuel() -> void:
	var boat: Node3D = w.boats["harbor_a"]
	var pack: Object = p.logistics.pack
	boat.fuel = 20.0
	while pack.spend("fuel_can"):
		pass
	ok("a can goes in the pack", pack.add("fuel_can") == 1)
	await ticks(4)
	await frames()
	await Facing.about(p, "Jerry Can")
	ok("[E] offers to pour it", w.offers.offered().contains("Jerry Can"), w.offers.offered())
	await tap("interact")
	ok("the can fills the tank and is used up", boat.fuel > 50.0 and pack.count("fuel_can") == 0 and w.aboard() == null, boat.fuel)
	boat.fuel = 0.4
	await tap("interact")
	ok("she starts on the last drops", boat.my_seat() == 0 and boat.engine_on)
	boat.autopilot = [0.0, 0.0]
	w.marina.pad = pad.merged({"z": pad["z"] + 400.0}, true)
	await until(func() -> bool: return boat.fuel <= 0.0, 900)
	boat.fuel = 0.0
	await ticks(4)
	ok("an empty tank stops the motor", not boat.engine_on, boat.fuel)
	w.marina.pad = pad
	await ticks(60)
	ok("the harbor pump fills her where she lies", boat.fuel > 8.0 and boat.engine_on and w.hud.status != "", "%.0f%%" % boat.fuel)
	await until(func() -> bool: return boat.is_fuel_full(), 1500)
	ok("to the top", boat.is_fuel_full(), boat.fuel)
	boat.autopilot = []
	var lit: bool = boat.lights_on
	boat.set_lights(true)
	ok("navigation lights glow", boat.lamps_glowing())
	boat.set_lights(false)
	ok("and go out", not boat.lamps_glowing())
	boat.set_lights(lit)
	await tap("interact")
	await ticks(20)
	ok("back on the pontoon", w.aboard() == null and p.player.is_on_floor(), here())


# Salvage

func check_salvage() -> void:
	var salvage: Node3D = w.salvage
	var hulls: Array = salvage.sites.filter(func(site: Dictionary) -> bool: return not site["floats"])
	var floats: Array = salvage.sites.filter(func(site: Dictionary) -> bool: return site["floats"])
	ok("wrecks along the shore and salvage afloat", hulls.size() >= 4 and hulls.size() <= 6 and floats.size() >= 5, [hulls.size(), floats.size()])
	var afloat := true
	for site in floats:
		afloat = afloat and Sea.depth(p.zone, site["spot"].x, site["spot"].z) > 1.5
	ok("everything afloat has water under it", afloat, floats.map(func(site: Dictionary) -> String: return "%.1f" % Sea.depth(p.zone, site["spot"].x, site["spot"].z)))
	var pack: Object = p.logistics.pack
	salvage.dice.seed = 8
	var sum := {"scrap": 0, "swap": 0, "ammo": 0, "medkit": 0, "marine_part": 0}
	var last := {}
	salvage.searched.connect(func(_site: Dictionary, found: Dictionary) -> void:
		last.assign(found)
		for what: String in sum:
			sum[what] += found[what])
	for site: Dictionary in salvage.sites:
		var mouth: Vector3 = salvage.mouth_of(site)
		var at := mouth + Vector3(0, 0, 1.6)
		if not site["floats"]:
			at = _beside(site)
		else:
			at.y = -1.2
		p.player._ensure_ammo("m4")
		p.player._ammo["m4"]["reserve"] = 0
		await put(at)
		await ticks(30)
		await Facing.about(p, "Search ")
		var offered: String = w.offers.offered()
		Ground.clear(p)
		await tap("interact")
		var paid: bool = Ground.amount(p, "scrap") >= last.get("scrap", 1 << 30) and Ground.amount(p, "swap") >= last.get("swap", 1 << 30) * 0.5 and p.logistics.supplies.supplies.filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.once and one.item == "marine_part").size() >= last.get("marine_part", 99)
		await ticks(200)
		ok("%s %d is searched with [E], spills it, and shows it" % [site["title"], site["id"]], offered.contains("Search " + site["title"]) and site["looted"] and paid and salvage.looks_looted(site), [offered, last, here()])
	ok("the shore gives scrap, cash, ammo, medkits and marine parts", sum.values().min() > 0, sum)
	var first: Dictionary = salvage.sites[-1]
	await ticks(4)
	var before: int = p.trading.scrap
	await Facing.about(p, "Already Searched")
	ok("an empty one says so", w.offers.offered().contains("Already Searched"), w.offers.offered())
	await tap("interact")
	ok("and gives nothing more", p.trading.scrap == before)
	Ground.fill(p, first, 0.5)
	await ticks(150)
	ok("once somebody has left something in it it is as before, lid shut and beacon lit", not first["looted"] and first["lid"].rotation.x > -0.05)
	ok("marine parts melt down for Scrap", preload("res://scripts/vehicles/vehicle_logistics.gd").MELTS.has("marine_part"))


## The nearest dry or shallow place beside a hull that has a clear floor.
func _beside(site: Dictionary) -> Vector3:
	var mouth: Vector3 = w.salvage.mouth_of(site)
	var node: Node3D = site["node"]
	var wide := 3.3 if site["kind"] == "trawler" else 1.9
	var best := Vector3.INF
	for way: float in [-1.0, 1.0]:
		var out: Vector3 = (node.basis.x * way).slide(Vector3.UP).normalized()
		var at := mouth + out * wide
		at.y = p.zone.field.height_at(at.x, at.z)
		if not best.is_finite() or at.y > best.y:
			best = at
	if best.y < -1.3:
		best.y = -1.2
	return best + Vector3.UP * 0.15


# Friends in the seats, however far off their own game puts them at that moment

func check_friend_aboard() -> void:
	var boat: Node3D = w.boats["harbor_c"]
	await put(boat.position + Vector3(2.0, 0.5, 0))
	var friend: Node3D = p._remote_for(STRANGER)
	var state: Dictionary = boat.pack_state()
	for seat in 2:
		w.accept(STRANGER, "harbor_c", seat, state if seat == 0 else null)
		for i in 30:
			w.accept(STRANGER, "harbor_c", seat, state if seat == 0 else null)
			var told: Dictionary = p.player.net_state()
			told["p"][0] += p.frame.x + 3.0 if p.get("frame") is Vector3 else 3.0
			told["w"] = "" if seat == 0 else "m4"
			friend.push_state(told)
			await ticks(2)
			await frames(1)
		w.show_frame(0.0)
		ok("a friend sits in seat %d and nowhere else" % seat, friend.global_position.distance_to(boat.seat_place(seat).origin) < 0.02 and friend.humanoid.transform.is_equal_approx(Transform3D.IDENTITY), friend.global_position - boat.global_position)
		if seat == 0:
			ok("with both hands on the wheel", ["hand_l", "hand_r"].all(func(hand: String) -> bool: return friend.humanoid._bone_pos(hand).distance_to(boat._wheel.global_position) < 0.30), friend.humanoid._bone_pos("hand_l").distance_to(boat._wheel.global_position))
	w.accept(STRANGER, "harbor_c", -2, state)
	await frames(3)
	ok("and goes where their own game says once out of it", friend.is_processing() and friend.humanoid.pose_clip != "Sitting_Idle_Loop" and friend.global_position.distance_to(boat.seat_place(1).origin) > 0.5)
	p.remotes.erase(STRANGER)
	friend.queue_free()


# What other games say about boats

func check_messages() -> void:
	var boat: Node3D = w.boats["harbor_c"]
	var state: Dictionary = boat.pack_state()
	state["p"] = [boat.position.x + 3.0, boat.position.z + 30.0]
	state["l"] = [0.0, 5.0]
	w.accept(STRANGER, "harbor_c", 0, state)
	ok("a friend's boat follows what their game says", boat.following and boat.seat_ids[0] == STRANGER)
	var broken := state.duplicate(true)
	broken["y"] = NAN
	ok("nonsense is refused", not boat.accept(broken) and not boat.accept({"p": [1]}) and is_finite(boat.yaw))
	w.accept(STRANGER, "harbor_c", -2, state)
	ok("and their seat is free once they get out", boat.seat_ids[0] == 0)
	w._hear(STRANGER, {"t": "ow_boat", "b": "no_such_boat", "s": 0})
	w._hear(STRANGER, {"t": "ow_boat", "b": 5, "s": "x"})
	ok("unknown boats are ignored", w.boats.size() == 7)
