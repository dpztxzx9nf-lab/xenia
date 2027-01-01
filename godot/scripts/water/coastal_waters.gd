extends Node3D
## Everything to do with the sea in the live world: swimming in it, the skiffs that lie on it, and
## what is washed up beside it. The open world makes one with boot(), and asks it two things: whether
## it needs the interact key just now, and whether the player is aboard a boat.
##
## Lies over the zone, so places and turns in here are in world metres.

const Beat := preload("res://scripts/beat.gd")
const Aim := preload("res://scripts/aim_use.gd")
const Sea := preload("res://scripts/water/sea.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Swimmer := preload("res://scripts/water/swimmer.gd")
const Skiff := preload("res://scripts/water/skiff.gd")
const Marina := preload("res://scripts/water/marina.gd")
const Salvage := preload("res://scripts/water/marine_salvage.gd")
const WaterHud := preload("res://scripts/water/water_hud.gd")
const Audio := preload("res://scripts/water/water_audio.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")

const GOOD := Color("8FE3C8")
const DULL := Color("9AA7B8")
const GOLD := Color("F4D35E")
const AWAKE := 420.0  # Boats further away than this lie still.
const CAN_BELOW := 62.0  # A can is only offered to a tank it mostly fits in.
const PUMP_RATE := 16.0
const SEND_EVERY := 0.1
const REST_EVERY := 4.0
const SEAT_LASTS := 3.0  # Without a word from them, somebody has left their seat.
const LEFT_ALONE := 420.0  # Adrift this long with nobody near, a boat is back at its mooring.
const ALONE_RANGE := 160.0

## [name, x, z, yaw, colour]. The first three are from the middle of the port's pad.
const BERTHS: Array[Array] = [
	["harbor_a", 12.8, 349.0, PI, Color("1AA6B8")], ["harbor_b", 17.8, 349.0, PI, Color("D23B2E")], ["harbor_c", 12.8, 360.0, PI, Color("F7B317")]]
const COVES: Array[Array] = [
	["lighthouse_cove", 2400.0, 5538.0, 0.6, Color("F07A24")], ["west_cove", -1000.0, 5245.0, PI, Color("3FA34D")], ["east_beach", 900.0, 3866.0, PI, Color("2F7FC1")],
	["gull_cove", -196.4, 3920.0, PI, Color("E8D7AE")]]

var _slow := Beat.new(0.1)
var _asks := Beat.new(0.05)
var world: Node3D
var zone: Node3D
var player: CharacterBody3D
var swimmer: Swimmer
var marina: Marina
var salvage: Salvage
var hud: WaterHud
var offers: LootHud
var boats: Dictionary = {}
var ladders: Array[Node3D] = []
var clock := 0.0

var _late := Late.new()
var _homes: Dictionary = {}
var _alone: Dictionary = {}
var _seat_news: Dictionary = {}  # Network id: [boat, seat, seconds since].
var _send_wait := 0.0
var _rest_wait := 0.0
var _seen_at: Dictionary = {}  # Network id: where a friend was drawn last. Swimmers send no speed.
var _pumping := ""
var _pump_voice: AudioStreamPlayer3D
var _lit := false
var _wants := false


## Runs after the players, friends and the world have moved, so nobody sits a frame behind their boat.
class Late extends Node:
	var owner_node: Node3D

	func _init() -> void:
		process_priority = 94  # Friends move at 90, to where their own game last said.

	func _process(delta: float) -> void:
		owner_node.show_frame(delta)


static func boot(host: Node3D, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "CoastalWaters"
	made.world = host
	made.zone = live_zone
	made.player = who
	host.add_child(made)
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	marina = Marina.new()
	marina.setup(zone, COVES.map(func(row: Array) -> Array: return [row[1], row[2], row[3]]))
	add_child(marina)
	if world.landmarks:
		ladders = marina.hang_ladders(world.landmarks)
	salvage = Salvage.new()
	salvage.setup(world, zone, player)
	add_child(salvage)
	swimmer = Swimmer.new()
	swimmer.setup(zone, player)
	add_child(swimmer)
	var pad: Dictionary = marina.pad
	for row in BERTHS:
		_moor(row[0], Vector2(pad["x"] + row[1], pad["z"] + row[2]), row[3], row[4])
	for row in COVES:
		_moor(row[0], Vector2(row[1], row[2]), row[3], row[4])
	hud = WaterHud.new()
	hud.swimmer = swimmer
	add_child(hud)
	offers = LootHud.new()
	offers.name = "WaterOffers"
	add_child(offers)
	_late.owner_node = self
	add_child(_late)
	if not WorldSfx.silent:
		_pump_voice = Audio.voice(self, "pump", 5.0, 30.0)
		_pump_voice.position = marina.pump_place() + Vector3.UP
	Net.message.connect(_hear)


func _exit_tree() -> void:
	if Net.message.is_connected(_hear):
		Net.message.disconnect(_hear)


func _moor(id: String, at: Vector2, yaw: float, tint: Color) -> void:
	var boat := Skiff.new()
	boat.setup(id, at, yaw, tint, zone, player)
	boat.fuel = 85.0
	add_child(boat)
	boats[id] = boat
	_homes[id] = [at, yaw]
	boat.boarded.connect(func(_who: Node3D, _seat: int) -> void: _send_wait = 0.0)
	boat.left.connect(func(_who: Node3D, _seat: int) -> void: _say_left(id))


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for boat: Skiff in boats.values():
		boat.force_update_transform()


# What the open world asks

## The boat this player is in, or null.
func aboard() -> Skiff:
	for boat: Skiff in boats.values():
		if boat.my_seat() >= 0:
			return boat
	return null


## Something here answers to the interact key from where the player stands.
func wants_key() -> bool:
	return _wants


## On land or on a deck: the look at the boat or the site that is aimed at, or null.
func aimed() -> RefCounted:
	var found := Aim.new(player)
	salvage.weigh(found)
	for boat: Skiff in boats.values():
		var look := Aim.at_craft(boat, player) if boat.velocity.length() < 5.0 else null
		if look and look.score < found.score:
			found = look
	return found if found.best != null else null


## From the water, where it is enough to be beside one.
func boat_near() -> Skiff:
	var here := swimmer.here()
	var best: Skiff = null
	var least := INF
	for boat: Skiff in boats.values():
		if boat.in_reach(here) and boat.velocity.length() < 5.0 and boat.gap_to(here) < least:
			least = boat.gap_to(here)
			best = boat
	return best


# Every physics step

func _physics_process(delta: float) -> void:
	clock += delta
	var here := swimmer.here()
	var mine := aboard()
	if mine and mine.lost_my_rider():
		mine.release(Vector3.INF)
		mine = null
	elif mine and player.dying:
		mine.release(mine.way_out())
		mine = null
	for boat: Skiff in boats.values():
		if boat.occupied() or boat.gap_to(here) < AWAKE:
			boat.step(delta, clock)
	swimmer.tick(delta, clock, mine != null)


# Every frame, after the world's own

func _process(delta: float) -> void:
	var here := swimmer.here()
	salvage.tick(delta, clock, here)
	_tick_seats(delta)
	var owed := _slow.due(delta)
	if owed > 0.0:
		_tick_lamps()
		_tick_alone(owed, here)
	# On foot it is asked as often as open_world.gd asks the others, and at once when the key goes down.
	var asked := _asks.due(delta) > 0.0
	if asked or aboard() or swimmer.swimming() or swimmer.climbing or Input.is_action_pressed("interact") or Input.is_action_just_pressed("interact") or Input.is_action_just_released("interact"):
		_tick_key(delta)
	_tick_net(delta)
	hud.boat = aboard()
	hud.refresh(delta, _eyes_under())


func show_frame(delta: float) -> void:
	for boat: Skiff in boats.values():
		boat.show_frame(delta)
	_pose_friends(delta)


func _eyes_under() -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not swimmer.swimming():
		return false
	var eye := zone.to_local(camera.global_position) as Vector3
	if not swimmer.flood.is_empty():
		return eye.y < swimmer.top_at(eye)
	return eye.y < Sea.top(eye.x, eye.z, clock) and Sea.depth(zone, eye.x, eye.z) > 0.0


func _tick_lamps() -> void:
	var dark: bool = zone.atmosphere != null and zone.atmosphere.get_light_trigger_factor() > Places.LAMPS_AT
	if dark == _lit:
		return
	_lit = dark
	marina.set_lamps(dark)
	for boat: Skiff in boats.values():
		if not boat.following:
			boat.set_lights(dark)


## A boat left out at sea finds its way home once nobody could see it go.
func _tick_alone(delta: float, here: Vector3) -> void:
	if Net.is_online() and not world.is_keeper:
		return  # The world server does that, or whoever runs the zombies.
	for id: String in boats:
		var boat: Skiff = boats[id]
		var home: Vector2 = _homes[id][0]
		var strayed := Vector2(boat.position.x, boat.position.z).distance_to(home) > 6.0 or boat.fuel < Condition.LOW
		if boat.occupied() or not strayed or _someone_near(boat, here):
			_alone[id] = 0.0
			continue
		_alone[id] = float(_alone.get(id, 0.0)) + delta
		if _alone[id] > LEFT_ALONE:
			_alone[id] = 0.0
			take_home(id)


func take_home(id: String) -> void:
	var boat: Skiff = boats[id]
	boat.position = Vector3(_homes[id][0].x, Sea.LEVEL, _homes[id][0].y)
	boat.yaw = _homes[id][1]
	boat.velocity = Vector3.ZERO
	boat.yaw_rate = 0.0
	boat.throttle = 0.0
	boat.following = false
	boat.engine_on = false
	boat.fuel = maxf(boat.fuel, 85.0)


func _someone_near(boat: Skiff, here: Vector3) -> bool:
	if boat.gap_to(here) < ALONE_RANGE:
		return true
	for friend: Node3D in world.remotes.values():
		if boat.gap_to(zone.to_local(friend.global_position)) < ALONE_RANGE:
			return true
	return false


# The interact key

func _tick_key(delta: float) -> void:
	var key := _key_name()
	var pressed := Input.is_action_just_pressed("interact")
	var mine := aboard()
	_wants = false
	if swimmer.swimming():
		# These two would say "Let Go", as on a ladder.
		for other: Node in [world.landmarks, world.get_node_or_null("PoiInteriors")]:
			if other:
				other.hud.offer("", "")
	if player.dying or Boot.map_open or player.chat_controls_locked:
		_stop_pump()
		offers.offer("", "")
		return
	if mine:
		_tick_aboard(delta, mine, key, pressed)
		return
	_stop_pump()
	if player.overlay_locked or player.match_controls_locked or (player.traversal != null and not swimmer.swimming()) or swimmer.climbing:
		offers.offer("", "")
		return
	var here := swimmer.here()
	var boat: Skiff = null
	var site := {}
	if swimmer.swimming():
		boat = boat_near()
		site = salvage.near(here)
	else:
		var look := aimed()
		if look == null or not Aim.is_for(look.node, look):
			offers.offer("", "")
			return
		if look.best is Skiff:
			boat = look.best
		else:
			site = look.best
	if world._prompt.text != "":
		offers.offer("", "")
		return
	if boat:
		_wants = true
		_offer_boat(boat, key, pressed)
		return
	if not site.is_empty():
		_wants = true
		offers.offer(key, Salvage.offer_for(site), DULL if site["looted"] else GOLD)
		if pressed:
			if site["looted"]:
				offers.toast("Nothing left in there", DULL)
			else:
				salvage.search(site)
		return
	if swimmer.swimming():
		var drains: Node = world.get_node_or_null(^"StormDrains")
		var rungs: Node3D = drains.ladder_in_reach() if drains and not swimmer.flood.is_empty() else null
		if rungs:
			offers.offer(key, "Climb Out of the Drain")
			if pressed:
				offers.offer("", "")
				swimmer.leave()
				drains.use(rungs.number)
			return
		for ladder in ladders:
			if ladder.gap_to(player) < INF:
				offers.offer(key, ladder.title())
				if pressed:
					swimmer.leave()
					ladder.attach(player)
				return
	offers.offer("", "")


func _offer_boat(boat: Skiff, key: String, pressed: bool) -> void:
	var pack: Object = world.logistics.pack
	var tank := "Fuel %d%%" % ceili(boat.fuel)
	if boat.seat_free(Skiff.HELM) and boat.fuel < CAN_BELOW and pack.count("fuel_can") > 0:
		offers.offer(key, "Refuel with Jerry Can", GOLD, tank)
		if pressed:
			pour_can(boat)
		return
	var seat := boat.next_seat()
	if seat < 0:
		offers.offer(key, "Boat Full", DULL)
		return
	offers.offer(key, "Drive Boat" if seat == Skiff.HELM else "Ride on the Bow Bench", GOLD, tank)
	if pressed:
		board(boat)


func board(boat: Skiff) -> bool:
	if swimmer.swimming():
		swimmer.leave()
	offers.offer("", "")
	if not boat.board(_my_id()):
		return false
	if boat.my_seat() == Skiff.HELM and boat.fuel <= 0.0:
		hud.note("NO FUEL")
	return true


func pour_can(boat: Skiff) -> bool:
	if not world.logistics.pack.spend("fuel_can"):
		return false
	var gain := boat.add_fuel(Condition.CAN)
	world.logistics._changed()
	offers.toast("+%d%% Fuel   ·   Tank %d%%" % [roundi(gain), ceili(boat.fuel)], GOOD)
	if _pump_voice:
		_pump_voice.play()
	return true


func _tick_aboard(delta: float, boat: Skiff, key: String, pressed: bool) -> void:
	_wants = true
	if pressed:
		if not boat.leave():
			hud.note("SLOW DOWN TO GET OUT")
		elif offers:
			offers.offer("", "")
		return
	if boat.my_seat() == Skiff.HELM and at_pump(boat) and (not boat.is_fuel_full() or _pumping != ""):
		_tick_pump(delta, boat)
	else:
		_stop_pump()
		offers.offer("", "")


func at_pump(boat: Skiff) -> bool:
	return boat.gap_to(marina.pump_place()) < Marina.PUMP_REACH and boat.velocity.length() < 0.8


## Lying still beside the pump with the motor idling fills the tank by itself.
func _tick_pump(delta: float, boat: Skiff) -> void:
	boat.add_fuel(PUMP_RATE * delta)
	offers.offer("", "")
	hud.status = "HARBOR PUMP  ·  FILLING"
	if _pumping == "":
		_pumping = boat.id
		if _pump_voice:
			_pump_voice.play()
	if boat.fuel >= boat.fuel_max:
		_stop_pump()
		offers.toast("Tank full", GOOD)


func _stop_pump() -> void:
	_pumping = ""
	hud.status = ""


static func _key_name() -> String:
	if Controller.in_hand():
		return Settings.pad_binding_label("interact", Settings.values)
	return Settings.binding_label("interact", Settings.values)


# Other players
#
# The one at the helm says where the boat is, and everybody aboard says which seat is theirs. The
# keeper repeats where the empty boats lie, for those who come later. On a world
# server boat_desk.gd does that.

func _shares() -> bool:
	return Net.is_online()


static func _my_id() -> int:
	return Net.local_id if Net.local_id != 0 else -1


func _tick_net(delta: float) -> void:
	if not _shares():
		return
	_send_wait -= delta
	var mine := aboard()
	if mine and _send_wait <= 0.0:
		_send_wait = SEND_EVERY
		var said := {"t": "ow_boat", "b": mine.id, "s": mine.my_seat()}
		if mine.my_seat() == Skiff.HELM:
			said["at"] = mine.pack_state()
		Net.send(said)
	_rest_wait -= delta
	if _rest_wait <= 0.0:
		_rest_wait = REST_EVERY
		if world.is_keeper:
			for boat: Skiff in boats.values():
				if boat.seat_free(Skiff.HELM):
					Net.send({"t": "ow_boat", "b": boat.id, "s": -1, "at": boat.pack_state()})


func _say_left(id: String) -> void:
	if _shares():
		Net.send({"t": "ow_boat", "b": id, "s": -2, "at": boats[id].pack_state()})


func _hear(from: int, data: Dictionary) -> void:
	if data.get("t") != "ow_boat" or data.get("b") is not String or not boats.has(data["b"]) or not Skiff._is_number(data.get("s")):
		return
	accept(from, data["b"], int(data["s"]), data.get("at"))


## `seat` is -1 for the keeper's word on an empty boat, -2 when `from` has just got out, and -3 for a
## world server that takes one home. That server is nobody, so its `from` is 0.
func accept(from: int, id: String, seat: int, state: Variant) -> void:
	var boat: Skiff = boats[id]
	if seat == -1:
		if from == (0 if Net.using_dedicated else world._keeper) and boat.seat_free(Skiff.HELM) and state is Dictionary:
			if boat.accept(state):
				boat.engine_on = false
		return
	if seat == -3:
		if from == 0 and not boat.occupied():
			take_home(id)
		return
	if seat < 0:
		var was_driving: bool = boat.seat_ids[Skiff.HELM] == from
		_clear(from)
		if was_driving and state is Dictionary and boat.accept(state):
			boat.engine_on = false
		return
	if seat > Skiff.BENCH:
		return
	var holder: int = boat.seat_ids[seat]
	if holder != 0 and holder != from:
		# Two got in at the same moment. The one who joined first keeps the seat.
		if holder < from:
			return
		if boat.my_seat() == seat:
			boat.release(boat.way_out())
	_clear(from)
	boat.seat_ids[seat] = from
	_seat_news[from] = [id, seat, 0.0]
	if seat == Skiff.HELM and state is Dictionary:
		boat.accept(state)


func _clear(who: int) -> void:
	_seat_news.erase(who)
	var friend: Node3D = world.remotes.get(who)
	if friend and not friend.is_processing() and boats.values().any(func(boat: Skiff) -> bool: return boat.seat_ids.has(who)):
		friend.humanoid.pose_clip = ""
		friend.humanoid.force_clip("Idle_Loop", 0.0)
		friend.set_process(true)
	for boat: Skiff in boats.values():
		for seat in 2:
			if boat.seat_ids[seat] == who:
				boat.seat_ids[seat] = 0


func _tick_seats(delta: float) -> void:
	for who: int in _seat_news.keys():
		_seat_news[who][2] += delta
		if _seat_news[who][2] > SEAT_LASTS:
			var boat: Skiff = boats[_seat_news[who][0]]
			_clear(who)
			boat.come_to_rest()


## Friends aboard sit in their seats, and friends in deep water swim.
func _pose_friends(delta: float) -> void:
	for who: int in world.remotes:
		var friend: Node3D = world.remotes[who]
		if not is_instance_valid(friend.humanoid):
			continue
		if _seat_news.has(who):
			var boat: Skiff = boats[_seat_news[who][0]]
			var clip := Skiff._clip_for(_seat_news[who][1])
			if friend.is_processing() or friend.humanoid.pose_clip != clip:
				# The boat moves them from here on, and not what their own game last said.
				friend.set_process(false)
				friend.net_speed = 0.0
				friend.humanoid.animate(0.0, 0.0, false, true)
				friend.humanoid.transform = Transform3D.IDENTITY  # They may have swum here.
				friend.humanoid.pose_clip = clip
				friend.humanoid.force_clip(clip, 0.0)
			friend.global_transform = boat.seat_place(_seat_news[who][1])
			friend.tick_seated()
			if _seat_news[who][1] == Skiff.HELM and friend.is_visible_in_tree():
				boat.hold_wheel(friend.humanoid)
			continue
		var spot: Vector3 = zone.to_local(friend.global_position)
		var deep := spot.y < Sea.LEVEL - 0.95 and Sea.depth(zone, spot.x, spot.z) > Swimmer.ENTER_DEPTH and spot.y > Sea.LEVEL - Sea.depth(zone, spot.x, spot.z) + 0.1
		deep = deep or Flood.over_feet(spot) > 0.95 and spot.y > float(Flood.at(spot)["floor"]) + 0.1
		var going := friend.global_position.distance_to(_seen_at.get(who, friend.global_position)) / maxf(delta, 0.001)
		_seen_at[who] = friend.global_position
		Swimmer.show_on(friend.humanoid, ("Swim_Fwd_Loop" if going > 0.7 else "Swim_Idle_Loop") if deep else "", delta)
