extends Node3D
## Physical gun range, time-trial kiosks and quarantine zombie yard in the shared MMO world.
## Local menu modes stay as they are; these landmarks are walked up to in the live map.

const Places := preload("res://scripts/world_gen/live_places.gd")
const GunRange := preload("res://scripts/mmo_arenas/world_gun_range.gd")
const TimeTrial := preload("res://scripts/mmo_arenas/world_time_trial.gd")
const ZombieArena := preload("res://scripts/mmo_arenas/world_zombie_arena.gd")
const RangeUpgrade := preload("res://scripts/world_activities/mmo_gun_range_upgrade.gd")
const Rally := preload("res://scripts/world_activities/rally_route.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const MeshKit := preload("res://scripts/mmo_arenas/arena_mesh.gd")

const SPAWN_CLEAR := 70.0

var world: Node
var zone: Node3D
var player: Node3D
var trading: Node
var hud: LootHud
var gun_range: GunRange
var range_upgrade: RangeUpgrade
var parkour: TimeTrial
var highway: TimeTrial
var zombies: ZombieArena
var last_reward: Dictionary = {}
var fast := false

var _offer := ""
var _world_hit: Callable


static func boot(owner_play: Node, world_zone: Node3D, who: Node3D, trade: Node) -> Node3D:
	var made := new()
	made.setup(owner_play, world_zone, who, trade)
	return made


func setup(owner_play: Node, world_zone: Node3D, who: Node3D, trade: Node) -> void:
	name = "MmoArenas"
	world = owner_play
	zone = world_zone
	player = who
	trading = trade


func _ready() -> void:
	hud = LootHud.new()
	hud.name = "MmoArenaHud"
	add_child(hud)
	_raise()
	if player:
		_world_hit = player.match_hit
		player.match_hit = _on_player_hit
	if fast:
		_apply_fast()


func _exit_tree() -> void:
	if player and player.match_hit == _on_player_hit:
		player.match_hit = _world_hit


func _on_player_hit(node: Node, amount: float, zone_hit: int) -> bool:
	if zombies and zombies.owns(node):
		return zombies.hurt(node, amount, zone_hit)
	if _world_hit.is_valid():
		return bool(_world_hit.call(node, amount, zone_hit))
	return false


func _process(delta: float) -> void:
	_follow()
	if gun_range:
		gun_range.tick(delta)
		gun_range.present()
	var here := _here()
	var riding := _riding()
	if parkour:
		parkour.tick(delta, here, riding)
		_settle_trial(parkour)
	if highway:
		highway.tick(delta, here, riding)
		_settle_trial(highway)
	if zombies:
		zombies.tick(delta)
		zombies.present()
	_handle_input()


func sites() -> Array[Vector3]:
	var found: Array[Vector3] = []
	if gun_range:
		found.append(gun_range.site)
	if parkour:
		found.append(parkour.site)
	if highway:
		found.append(highway.site)
	if zombies:
		found.append(zombies.site)
	return found


func spawn_clear() -> bool:
	var spawn := Places.arrival(0)
	for at in sites():
		if Vector2(at.x - spawn.x, at.z - spawn.z).length() < SPAWN_CLEAR:
			return false
	return true


func apply_fast() -> void:
	fast = true
	_apply_fast()


func _apply_fast() -> void:
	if gun_range:
		gun_range.drill_seconds = 0.45
		gun_range.count_seconds = 0.05
	if parkour:
		parkour.count_seconds = 0.05
	if highway:
		highway.count_seconds = 0.05
		highway.require_vehicle = false
	if zombies:
		zombies.between_seconds = 0.2


func _raise() -> void:
	gun_range = GunRange.new()
	gun_range.setup(_range_site(), 0.0, player)
	add_child(gun_range)
	range_upgrade = RangeUpgrade.new()
	range_upgrade.setup(gun_range, player)
	gun_range.add_child(range_upgrade)
	parkour = TimeTrial.new()
	parkour.setup(TimeTrial.Kind.PARKOUR, _parkour_site(), 0.0, player)
	add_child(parkour)
	highway = TimeTrial.new()
	highway.setup(TimeTrial.Kind.HIGHWAY, _highway_site(), _highway_yaw(), player)
	add_child(highway)
	zombies = ZombieArena.new()
	zombies.setup(_yard_site(), 0.0, player, zone, world)
	add_child(zombies)
	_follow()


func _follow() -> void:
	if zone == null:
		return
	for arena: Node3D in [gun_range, parkour, highway, zombies]:
		if arena == null:
			continue
		var stands: Vector3 = zone.to_global(arena.site)
		# Setting it again would move the hundreds of parts and bodies that hang from it.
		if arena.global_position.distance_squared_to(stands) > 0.0001:
			arena.global_position = stands


func _range_site() -> Vector3:
	return _ground(Places.stand([&"airfield", 128.0, 78.0]))


func _parkour_site() -> Vector3:
	# North of the camp road, which the old finish stood on.
	return _ground(Places.stand([&"main_street", 74.0, -94.0]))


func _yard_site() -> Vector3:
	return _ground(Places.stand([&"airfield", -148.0, 86.0]))


func _highway_site() -> Vector3:
	var i := Rally.start_point(Places.field())
	if i < 0:
		return _ground(Places.stand([&"desert_rose_motel", 42.0, -28.0]))
	var roads := Places.field().roads
	var way := roads.side(i)
	return _ground(Vector3(roads.px[i] + way.x * 14.0, 0.0, roads.pz[i] + way.z * 14.0))


func _highway_yaw() -> float:
	var i := Rally.start_point(Places.field())
	if i < 0:
		return 0.0
	var way := Places.field().roads.side(i)
	return atan2(way.x, way.z)


func _ground(at: Vector3) -> Vector3:
	at.y = Places.height_at(at.x, at.z)
	return at


func _here() -> Vector3:
	if player == null or zone == null:
		return Vector3.ZERO
	return zone.to_local(player.global_position)


func _riding() -> bool:
	# ride_vehicle is only the seat of a passenger who can shoot. Whoever drives is asked for by name.
	if player == null:
		return false
	var ride: Variant = player.get("ride_vehicle")
	if is_instance_valid(ride):
		return not (ride as Node).is_in_group("aircraft")
	return world != null and world.has_method("_ridden") and world._ridden() != null


func _handle_input() -> void:
	if hud == null or player == null:
		return
	var hands_free: bool = player.get("dying") != true and not Boot.map_open and player.get("chat_controls_locked") != true and player.get("overlay_locked") != true
	if not hands_free:
		hud.offer("", "")
		_offer = ""
		return
	var key := _key_name()
	var pressed := Input.is_action_just_pressed("interact")
	var here := _here()
	var row := _offer_at(here, key)
	if row.is_empty():
		hud.offer("", "")
		_offer = ""
		return
	hud.offer(key if String(row.get("act", "")) != "" else "·", String(row.get("text", "")))
	_offer = String(row.get("text", ""))
	if pressed and String(row.get("act", "")) != "":
		_act(String(row["act"]), String(row.get("who", "")))


func _offer_at(here: Vector3, key: String) -> Dictionary:
	if range_upgrade:
		var lever_offer := range_upgrade.offer(here)
		if not lever_offer.is_empty():
			lever_offer["who"] = "lever"
			return lever_offer
	if gun_range:
		var range_offer := gun_range.offer(here, key)
		if not range_offer.is_empty():
			range_offer["who"] = "range"
			return range_offer
	if parkour:
		var parkour_offer := parkour.offer(here, key)
		if not parkour_offer.is_empty():
			parkour_offer["who"] = "parkour"
			return parkour_offer
	if highway:
		var highway_offer := highway.offer(here, key)
		if not highway_offer.is_empty():
			highway_offer["who"] = "highway"
			return highway_offer
	if zombies:
		var yard_offer := zombies.offer(here, key)
		if not yard_offer.is_empty():
			yard_offer["who"] = "zombies"
			return yard_offer
	return {}


func _act(act: String, who: String) -> void:
	match who:
		"range":
			gun_range.use(act)
		"lever":
			range_upgrade.pull()
		"parkour":
			if act == "start":
				parkour.start()
		"highway":
			if act == "start":
				highway.start()
		"zombies":
			if act == "siren":
				zombies.pull_siren()
			elif act == "extract" or act == "abort":
				if zombies.extract() and act == "extract":
					_pay(zombies.banked_cash, zombies.banked_scrap, "zombie extract")


func _settle_trial(trial: TimeTrial) -> void:
	if trial.phase != TimeTrial.Phase.DONE or trial.paid:
		return
	if trial.last_cash <= 0 and trial.last_scrap <= 0:
		return
	trial.paid = true
	_pay(trial.last_cash, trial.last_scrap, String(TimeTrial.COURSES[trial.kind]["id"]))


func _pay(cash: int, scrap: int, why: String) -> void:
	last_reward = {"cash": cash, "scrap": scrap, "why": why}
	if trading:
		if cash > 0 and trading.has_method("add_cash"):
			trading.add_cash(cash, why)
		if scrap > 0 and trading.has_method("add_scrap"):
			trading.add_scrap(scrap, why)
	if hud:
		hud.toast("+$%d   +%d Scrap" % [cash, scrap], MeshKit.GOLD)


func _key_name() -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label("interact", Settings.values)
	return Settings.binding_label("interact", Settings.values)


func shift_world(by: Vector3) -> void:
	if zombies:
		zombies.shift_pack(by)
	_follow()
