extends "res://tools/qa_open_world.gd"
## Public tunnel pod network, played alone: every public station registers, a round trip
## carries the same character between the Vault Hub and a POI, and no player base is listed.
## godot --headless --path godot res://tools/qa_tunnel_transit.tscn -- --no-signin

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/tunnel_transit.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Bases := preload("res://scripts/world_gen/clan_base_sites.gd")
const Save := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")

const PUBLIC: Array[String] = [
	"vault_hub", "town_center", "highway_depot", "red_mesa_range", "canyon_outpost", "black_market",
]

var net: Transit


func _ready() -> void:
	Engine.max_fps = 0
	Save.path = "user://qa_tunnel_transit_%d.json" % OS.get_process_id()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	await ticks(30)
	net = p.get_node_or_null("TunnelTransit")
	ok("the world has its public tunnel network", net != null)
	if net:
		_check_register()
		await _check_prompt()
		await _check_round_trip()
		await _check_market()
		await _check_arrivals()
		_check_no_bases()
		_check_real_gear()
	if FileAccess.file_exists(Save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func settled(what: Callable, seconds := 20.0) -> bool:
	var began := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - began < seconds * 1000.0:
		await get_tree().physics_frame
	return what.call()


func tap(action: String) -> void:
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)
	await ticks(2)


func _stand_terminal(i: int) -> void:
	put(Sites.terminal_of(i) + Vector3.UP * 0.08)
	await ticks(8)


func _check_register() -> void:
	var ids := net.station_ids()
	ok("every public station registers", ids.size() == PUBLIC.size(), ids)
	for id in PUBLIC:
		ok("%s is on the public board" % id, id in ids and Sites.by_id(id) >= 0, ids)
	ok("the hub terminal stands in the vault", Vaults.inside(Sites.terminal_of(0)), Sites.terminal_of(0))
	ok("the black market is its own chamber", Sites.inside_market(Sites.arrival_of(Sites.by_id("black_market"))))


func _check_prompt() -> void:
	await _stand_terminal(0)
	ok("the hub terminal asks for the key", net.offered().contains("Tunnel Transit"), net.offered())
	await tap("interact")
	ok("and opens the public station board", net.hud.board_open)
	await tap("crouch")
	await ticks(4)
	ok("crouch puts the board away", not net.hud.board_open)
	await _check_one_tube()


func _check_round_trip() -> void:
	var gun: String = String(p.player.weapon) if "weapon" in p.player else ""
	await _stand_terminal(0)
	net.travel_to("town_center")
	ok("the pod leaves the vault for Town Center", await settled(func() -> bool: return not net.busy))
	var town := Sites.arrival_of(Sites.by_id("town_center"))
	ok("and arrives at the Town Center station", here().distance_to(town) < 2.4, here() - town)
	ok("on solid ground", p.player.is_on_floor(), here())
	await _stand_terminal(Sites.by_id("town_center"))
	net.travel_to("vault_hub")
	ok("the return pod reaches the Vault Hub", await settled(func() -> bool: return not net.busy) and Vaults.inside(here()), here())
	ok("the rider is still the same character", gun == "" or String(p.player.weapon) == gun, p.player.weapon if "weapon" in p.player else "")
	await _stand_terminal(0)
	net.travel_to("red_mesa_range")
	ok("a second POI ride reaches Red Mesa Range", await settled(func() -> bool: return not net.busy) and here().distance_to(Sites.arrival_of(Sites.by_id("red_mesa_range"))) < 2.6, here())
	await _stand_terminal(Sites.by_id("red_mesa_range"))
	net.travel_to("vault_hub")
	ok("and comes home to the hub", await settled(func() -> bool: return not net.busy) and Vaults.inside(here()), here())


func _check_market() -> void:
	await _stand_terminal(0)
	net.travel_to("black_market")
	ok("the underground market is on the public ride", await settled(func() -> bool: return not net.busy) and Sites.inside_market(here()), here())
	ok("with a floor under the chamber", p.player.is_on_floor(), here())
	await _stand_terminal(Sites.by_id("black_market"))
	net.travel_to("highway_depot")
	ok("and the market rides out to Highway Depot", await settled(func() -> bool: return not net.busy) and here().distance_to(Sites.arrival_of(Sites.by_id("highway_depot"))) < 2.6, here())
	await _stand_terminal(Sites.by_id("highway_depot"))
	net.travel_to("canyon_outpost")
	ok("Canyon Outpost is a public stop", await settled(func() -> bool: return not net.busy) and here().distance_to(Sites.arrival_of(Sites.by_id("canyon_outpost"))) < 2.8, here())


## Friends step out beside each other, and the camera has room behind whoever arrives.
## The tube built while the board is read is the one that is ridden in, and it goes when it is not wanted.
func _check_one_tube() -> void:
	await ticks(3)
	ok("closing the board drops the tube", net.hud._tube == null)
	net._from = 1
	net.hud.show_board(1)
	net.hud.ready_ride()
	var made: Node = net.hud._tube
	net._confirm_board()
	while not net.hud._ride.visible:
		await ticks(1)
	ok("the ride uses the tube that was ready", is_instance_valid(made) and net.hud._tube == made)
	while net.busy:
		await ticks(1)
	await ticks(60)
	ok("and drops it on arrival", net.hud._tube == null)


func _check_arrivals() -> void:
	for i in Sites.STATIONS.size():
		var stood: Array[Vector3] = []
		for k in Sites.SEATS.size():
			stood.append(Sites.arrival_of(i, Sites.free_seat(i, stood)))
		var least := INF
		for a in stood.size():
			for b in a:
				least = minf(least, stood[a].distance_to(stood[b]))
		ok("%s: a full group steps out side by side" % Sites.name_of(i), least > 0.9, least)
		put(Sites.arrival_of(i) + Vector3.UP * 0.05)
		await ticks(6)
		var eye := Sites.arrival_of(i) + Vector3.UP * 1.6
		var ask := PhysicsRayQueryParameters3D.create(p.zone.to_global(eye), p.zone.to_global(eye - Sites.look_of(i) * 2.4), 1)
		ok("%s: nothing stands in the camera's place" % Sites.name_of(i), p.get_world_3d().direct_space_state.intersect_ray(ask).is_empty())


func _check_no_bases() -> void:
	ok("the public list never names a base", not Sites.lists_a_base())
	var ids := net.station_ids()
	for site in Bases.SITES:
		ok("%s is not a tunnel station" % site["name"], String(site["id"]) not in ids and Sites.by_id(String(site["id"])) < 0)
		for row in net.stations():
			ok("%s is not named on the board" % site["name"], String(row["name"]) != String(site["name"]))
	ok("every listed stop is marked public", net.stations().all(func(row: Dictionary) -> bool: return String(row["id"]) in PUBLIC))


func _check_real_gear() -> void:
	ok("there is no scav or scrapper ride", not net.has_method("start_scav") and not net.has_method("scrapper_run"))
	ok("travel keeps the live player body", p.player != null and is_instance_valid(p.player))
