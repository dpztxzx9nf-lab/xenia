extends Node3D

# Headless 60 Hz dedicated server for the shared open world.
# Start with:
#   godot --headless --path godot -- --dedicated

const Shield := preload("res://scripts/riot_shield.gd")
const Mends := preload("res://scripts/coop/mends.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const LiveZone := preload("res://scripts/world_gen/live_zone.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const Traces := preload("res://scripts/player_traces.gd")
const Wounds := preload("res://scripts/survival/wounds.gd")
const PackLife := preload("res://scripts/world_gen/pack_life.gd")
const SupplyRun := preload("res://scripts/supply_run.gd")
const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Vehicles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const GunMount := preload("res://scripts/vehicles/gun_mount.gd")
const Regions := preload("res://scripts/world_regions.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const LivePings := preload("res://scripts/live_pings.gd")
const PlayerEmotes := preload("res://scripts/player_emotes.gd")
const RadioSystem := preload("res://scripts/world_gen/radio_system.gd")
const TacticalCallouts := preload("res://scripts/comms/tactical_callouts.gd")
const WorldEvents := preload("res://scripts/world_gen/world_events.gd")
const PublicWorldEvents := preload("res://scripts/world_gen/public_world_events.gd")
const Fortifications := preload("res://scripts/world_gen/fortification_system.gd")
const PoiGenerators := preload("res://scripts/world_gen/poi_generators.gd")
const ExtractBeacons := preload("res://scripts/world_gen/poi_extract_beacons.gd")
const BunkerVaults := preload("res://scripts/world_gen/bunker_vaults/bunker_vaults.gd")
const StormDrains := preload("res://scripts/world_gen/storm_drains/storm_drains.gd")
const TunnelVaults := preload("res://scripts/world_gen/tunnel_vaults/tunnel_vaults.gd")
const TunnelTransit := preload("res://scripts/tunnel_transit/tunnel_transit.gd")
const RadioStations := preload("res://scripts/radio/radio_stations.gd")
const CoopRaids := preload("res://scripts/world_gen/coop_raids/coop_raids.gd")
const SharedNoise := preload("res://scripts/coop/shared_noise.gd")
const SharedAir := preload("res://scripts/coop/shared_air.gd")
const SharedThrows := preload("res://scripts/coop/shared_throws.gd")
const FireSquare := preload("res://scripts/fire_grid/fire_cell.gd")
const RaiderDesk := preload("res://scripts/coop/raider_desk.gd")
const ServerSolids := preload("res://scripts/coop/server_solids.gd")
const ServerSiege := preload("res://scripts/coop/server_siege.gd")
const ServerRoadside := preload("res://scripts/coop/server_roadside.gd")
const ServerDoors := preload("res://scripts/coop/server_doors.gd")
const PropDesk := preload("res://scripts/coop/prop_desk.gd")
const GridDesk := preload("res://scripts/coop/grid_desk.gd")
const BoatDesk := preload("res://scripts/water/boat_desk.gd")
const HeliDesk := preload("res://scripts/aircraft/heli_desk.gd")
const SharedDesk := preload("res://scripts/coop/shared_desk.gd")
const FriendAid := preload("res://scripts/survival/friend_aid.gd")
const WildNet := preload("res://scripts/wildlife/wild_net.gd")
const DropLoot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const WalkNet := preload("res://scripts/survivors/walk_net.gd")
const DogNet := preload("res://scripts/wildlife/dog_net.gd")
const FishLedger := preload("res://scripts/fishing/fish_ledger.gd")

const PROTOCOL := 1
const MAX_ACTIVE := 34
const ACTIVE_ALONE := 20
const ACTIVE_EACH := 5
const WAKE_RANGE := 125.0
const SLEEP_RANGE := 175.0
const CLEAR_TIME := 60.0
const CLEAR_RANGE := 55.0
const MAX_HIT := 40.0
const REVIVE_HEALTH := 40.0
const DEATH_SENDS := 6  # Snapshots can get lost, so each death goes out this many times.
const TOUGHNESS := {Zombie.Kind.WALKER: 3.0, Zombie.Kind.RUNNER: 2.4, Zombie.Kind.BRUTE: 13.0}
const PACE := {Zombie.Kind.WALKER: 2.3, Zombie.Kind.RUNNER: 4.9, Zombie.Kind.BRUTE: 2.0}
const COLLISION_MARGIN := 0.006
const DAY_CLOCK_GRAIN := 0.01

var bind_ip := "*"
var port := WorldNet.DEFAULT_PORT
var cert_path := ""
var key_path := ""
var auth_mode := "ticket"
var auth_url := WorldNet.AUTH_API
var insecure := false

var zone: Node3D
var _link := EnetLink.new()
var _tick := 0
var _next_id := 1
var _next_zombie := 1
var _players: Dictionary = {}
var _by_id: Dictionary = {}
var _zombies: Dictionary = {}
var _packs: Array[Dictionary] = []
var hordes: Hordes
var _pack_clock := 0.0
var _deaths: Array = []  # [what to send, how often still]
var _swings: Dictionary = {}
var _run := SupplyRun.new()
var _http := HTTPRequest.new()
var _auth_queue: Array = []
var _auth_busy := false
var _pending_auth: Dictionary = {}
var _restart_in := -1  # Seconds left in a restart countdown, or -1.
var _buggies: Dictionary = {}  # id -> {claim, n, runner, state, heard, home}
var _road_hit: Dictionary = {}  # zombie id -> msec when it may be struck again
var _lamps_lit := false
var _events := WorldEvents.new()
var _fish := FishLedger.new()
var public_events: PublicWorldEvents
var forts: Fortifications
var _gens
var _extract
var bunkers: Node3D
var drains: Node3D  # The tunnels under the street grates.
var vaults: Node3D  # The hub that people arrive in.
var tunnel_transit: Node3D
var raids: CoopRaids
var raiders: Node3D  # coop/raider_desk.gd
var noise: SharedNoise
var throws := SharedThrows.new()
var air := SharedAir.new()
var boats: BoatDesk
var helis: HeliDesk
var grid: GridDesk
var props := PropDesk.new()
var doors: ServerDoors
var solids: ServerSolids
var siege: ServerSiege
var roadside: ServerRoadside
var shared: Node  # The bases, the dropped kits and the holdouts of everybody here.


func _enter_tree() -> void:
	Regions.live = true
	Boot.flat_world = true


func _ready() -> void:
	_read_config()
	Engine.physics_ticks_per_second = WorldNet.TICK_HZ
	Engine.max_fps = WorldNet.TICK_HZ
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_auth_http)
	for spot in Places.packs():
		_packs.append({"at": Vector3(spot[0], spot[1], spot[2]), "spread": spot[3], "count": spot[4], "left": 0, "rest": 0.0, "awake": false})
	_packs.append_array(Hordes.rows())
	_packs.append(PublicWorldEvents.new().pack_row())
	_events.append_hotspot_packs(_packs)
	_gens = PoiGenerators.new()
	_gens.boot_rules()
	add_child(_gens)
	_extract = ExtractBeacons.new()
	_extract.boot_rules()
	add_child(_extract)
	_build_world()
	WorldStimuli.reset()
	Zombie.Wits.Meals.reset()
	WorldStimuli.hushed = zone.in_camp
	public_events = PublicWorldEvents.new()
	public_events.setup(zone, null, null, false)
	add_child(public_events)
	public_events.bind_pack(_packs)
	var tls := _server_tls()
	if tls == null and not insecure:
		push_error("Dedicated server needs --tls-cert/--tls-key, or --insecure for local tests.")
		get_tree().quit(1)
		return
	var err := _link.listen(bind_ip, port, WorldNet.MAX_PLAYERS, tls)
	if err != OK:
		push_error(_link.last_error)
		get_tree().quit(1)
		return
	_link.received.connect(_on_packet)
	_link.disconnected.connect(_on_peer_gone)
	print("Xenia world server listening on UDP %d (%s, auth %s)" % [port, "DTLS" if tls != null else "plain local", auth_mode])


func _exit_tree() -> void:
	Regions.live = false
	Boot.flat_world = false
	if shared:
		shared.book.save()
	_link.close()


func _read_config() -> void:
	_from_env()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--bind="):
			bind_ip = arg.trim_prefix("--bind=")
		elif arg.begins_with("--tls-cert="):
			cert_path = arg.trim_prefix("--tls-cert=")
		elif arg.begins_with("--tls-key="):
			key_path = arg.trim_prefix("--tls-key=")
		elif arg.begins_with("--auth="):
			auth_mode = arg.trim_prefix("--auth=")
		elif arg.begins_with("--auth-url="):
			auth_url = arg.trim_prefix("--auth-url=")
		elif arg == "--insecure":
			insecure = true
			if auth_mode == "ticket":
				auth_mode = "local"


func _from_env() -> void:
	if OS.has_environment("XENIA_PLAY_PORT"):
		port = int(OS.get_environment("XENIA_PLAY_PORT"))
	if OS.has_environment("XENIA_PLAY_BIND"):
		bind_ip = OS.get_environment("XENIA_PLAY_BIND")
	if OS.has_environment("XENIA_TLS_CERT"):
		cert_path = OS.get_environment("XENIA_TLS_CERT")
	if OS.has_environment("XENIA_TLS_KEY"):
		key_path = OS.get_environment("XENIA_TLS_KEY")
	if OS.has_environment("XENIA_AUTH_MODE"):
		auth_mode = OS.get_environment("XENIA_AUTH_MODE")
	if OS.has_environment("XENIA_AUTH_URL"):
		auth_url = OS.get_environment("XENIA_AUTH_URL")
	if OS.get_environment("XENIA_PLAY_INSECURE") == "1":
		insecure = true


func _server_tls() -> TLSOptions:
	if cert_path != "" and key_path != "":
		var cert := X509Certificate.new()
		var key := CryptoKey.new()
		if cert.load(cert_path) != OK or key.load(key_path) != OK:
			push_error("Could not load DTLS certificate or key.")
			return null
		return TLSOptions.server(key, cert)
	if not insecure:
		return null
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var cert := crypto.generate_self_signed_certificate(key, "CN=localhost,O=Xenia,C=US")
	return TLSOptions.server(key, cert)


## The same ground the games stand on, solid only where somebody needs it. The origin never
## moves here, so a place in this scene is the place that is sent.
func _build_world() -> void:
	zone = LiveZone.new()
	zone.name = "Zone"
	add_child(zone)
	zone.build(true)
	_hold_ground()
	zone.load_solid()
	_park_buggies()
	forts = Fortifications.new()
	forts.setup_server(self, zone)
	add_child(forts)
	bunkers = BunkerVaults.serve(self, zone, func(data: Dictionary) -> void: _link.broadcast(data, true))
	drains = StormDrains.serve(self, zone)
	add_child(drains)
	vaults = TunnelVaults.serve(self, zone)
	add_child(vaults)
	tunnel_transit = TunnelTransit.serve(self, zone)
	add_child(tunnel_transit)
	shared = SharedDesk.serve(self, zone)
	add_child(shared)
	raiders = RaiderDesk.serve(self, zone)
	add_child(raiders)
	shared.attacks.siege.raiders = raiders
	noise = SharedNoise.new(zone)
	boats = BoatDesk.new(zone)
	helis = HeliDesk.new(zone)
	grid = GridDesk.new(zone.field)
	doors = ServerDoors.new()
	doors.setup(zone, props, func(data: Dictionary) -> void: _link.broadcast(data, data["s"] != PropDesk.KNOCK), _standing_spots)
	add_child(doors)
	solids = ServerSolids.new()
	solids.setup(zone, doors, shared.stock)
	add_child(solids)
	siege = ServerSiege.new()
	siege.setup(zone, func(data: Dictionary) -> void: _link.broadcast(data, true), solids.houses)
	add_child(siege)
	roadside = ServerRoadside.new()
	roadside.setup(zone, doors, _standing_spots)
	add_child(roadside)
	var blinds := preload("res://scripts/world_gen/detour_blinds.gd").new()
	blinds.setup(zone, null, true)
	add_child(blinds)
	raids = CoopRaids.new()
	raids.boot_rules()
	raids.host = self
	raids.zone = zone
	raids.spots_of = _standing_spots
	raids.tell = func(rows: Array) -> void: _link.broadcast({"op": "coop_raid_state", "t": "coop_raid_state", "raid": rows}, true)
	add_child(raids)
	hordes = Hordes.new()
	hordes.setup(self, zone)
	hordes.generators = _gens
	hordes.built = shared.walls.inside
	hordes.bases = shared.attacks.open_bases
	hordes.join_attack = shared.attacks.join
	hordes.homes = func() -> Array: return shared.walls.standing.values().map(func(base: Node3D) -> Vector3: return base.core_at())
	hordes.besieged = shared.attacks.besieged
	hordes.moved_in = func(house: RefCounted) -> void: shared.stock.fill(shared.stock.key_of(house.bag))
	shared.attacks.siege.hordes = hordes


## In the tunnels, or where they asked to wake up. An older game is sent to the plaza.
func _spawn_point(rec: Dictionary) -> Vector3:
	return zone.to_global(TunnelVaults.spawn_for(rec))


## Solid ground under every player and every pack that is up, and always in the plaza.
func _hold_ground() -> void:
	var camp := Places.camp()
	var spots: Array[Vector2] = [Vector2(camp.x, camp.z)]
	for body in _bodies():
		var here: Vector3 = zone.to_local(body.global_position)
		spots.append(Vector2(here.x, here.z))
	for pack in _packs:
		if pack["awake"] or pack.get("hotspot", false):
			spots.append(Vector2(pack["at"].x, pack["at"].z))
	if _events.drop_live():
		spots.append(Vector2(_events.drop_at.x, _events.drop_at.z))
	if raiders:
		spots.append_array(raiders.grounds())
	if tunnel_transit:
		spots.append_array(tunnel_transit.grounds())
	zone.hold_solid(spots)


# The hour

## Seconds on the world's clock. It runs on the server's own ticks and nothing else, so every
## game that hears it has the same sunrise, the same night and the same weather.
func world_clock() -> float:
	return Places.FIRST_CLOCK + float(_tick) / WorldNet.TICK_HZ


func world_time_hours() -> float:
	return WorldAtmosphere.compute_time_of_day_from_clock(world_clock(), zone.atmosphere.day_length_seconds)


## Dusk and dawn work the headlights of every vehicle that nobody drives. A driver's own game
## works theirs.
func _tick_lamps() -> void:
	zone.atmosphere.sync_clock(world_clock())
	WorldStimuli.darkness = zone.atmosphere.get_light_trigger_factor()
	var lit := Places.lamps_lit(world_clock(), zone.atmosphere.day_length_seconds)
	if lit == _lamps_lit:
		return
	_lamps_lit = lit
	for id: String in _buggies:
		var row: Dictionary = _buggies[id]
		if int(row["state"]["o"][0]) != 0:
			continue
		row["state"] = _with_lamps(row["state"])
		row["n"] = int(row["n"]) + 1
		_link.broadcast(_buggy_packet(id, true), true)


func _with_lamps(state: Dictionary) -> Dictionary:
	state["b"] = (int(state["b"]) & ~1) | int(_lamps_lit)
	return state


func _physics_process(delta: float) -> void:
	_link.poll()
	_tick_auth_timeouts(delta)
	_simulate(delta)
	_tick += 1
	if _tick % WorldNet.SNAPSHOT_EVERY == 0:
		_broadcast_snapshots()
	if _tick % WorldNet.TICK_HZ == 0:
		_tick_restart()
		_tick_lamps()
	_flush_auth_queue()


## The update script leaves a file to ask for a restart, and stops the server once the file is gone.
## Sent every second, so somebody who joins during the countdown sees it too.
func _tick_restart() -> void:
	if _restart_in < 0:
		if not FileAccess.file_exists(ProjectSettings.globalize_path(WorldNet.RESTART_FILE)):
			return
		_restart_in = WorldNet.RESTART_NOTICE
		print("Restart requested with %d playing" % _by_id.size())
	else:
		_restart_in -= 1
	if _by_id.is_empty():
		_restart_in = 0
	else:
		_link.broadcast({"op": "restart", "in": _restart_in}, true)
	if _restart_in <= 0:
		_restart_in = -1
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldNet.RESTART_FILE))


func _simulate(delta: float) -> void:
	_tick_revives(delta)
	_tick_lifts()
	for rec in _players.values():
		if rec.get("authed", false):
			_tick_player(rec, delta)
	_tick_run(delta)
	_tick_events(delta)
	if public_events:
		public_events.tick(delta)
		var event_pack := public_events.bind_pack(_packs)
		if event_pack >= 0 and not public_events.guarded() and _packs[event_pack].get("awake", false):
			_send_to_sleep(event_pack)
	if forts:
		forts.server_tick(delta, _by_id.values())
	_tick_gens(delta)
	_tick_extract(delta)
	for row: Dictionary in boats.tick(delta, _standing_spots()):
		_pass_boat(row)
	_tell_of_helis(helis.tick(delta, _standing_spots(), _seconds()))
	for row: Dictionary in grid.tick(delta, _standing_spots()):
		_link.broadcast(row, true)
	shared.tick(delta)
	tunnel_transit.serve_tick(delta)
	_pack_clock -= delta
	if _pack_clock <= 0.0:
		_pack_clock = 0.2
		_hold_ground()
		_tick_packs(0.2)
		if hordes:
			hordes.tick(0.2, _people_at(_bodies()))
		_leave_traces()
		_pick_targets()


func _tick_player(rec: Dictionary, delta: float) -> void:
	if rec.get("downed", false):
		rec["down_for"] = float(rec.get("down_for", 0.0)) + delta
		# Their game is told first, and only then says whether this is a last stand.
		if not _help_near(rec) and float(rec["down_for"]) > WorldNet.DOWN_WORD:
			var alone := TunnelVaults.CHOOSE_TIME if rec.get("choosing", false) else 2.0
			rec["down_left"] = minf(float(rec["down_left"]), WorldNet.LAST_STAND_TIME if _can_rise(rec) else alone - WorldNet.DOWN_WORD)
		if not rec.get("helped", false):
			rec["down_left"] = float(rec["down_left"]) - delta * (WorldNet.LIFTED_BLEEDS if int(rec.get("lifted_by", 0)) != 0 else 1.0)
		if float(rec["down_left"]) <= 0.0:
			_respawn_player(rec)
	rec["fire_cd"] = maxf(float(rec.get("fire_cd", 0.0)) - delta, 0.0)
	rec["hurt_age"] = float(rec.get("hurt_age", 99.0)) + delta
	rec["packets_window"] = float(rec.get("packets_window", 0.0)) + delta
	if float(rec["packets_window"]) >= 1.0:
		if int(rec.get("packets", 0)) > WorldNet.MAX_PACKETS_PER_SEC:
			_drop_player(rec, "Too many packets.")
			return
		rec["packets"] = 0
		rec["packets_window"] = 0.0


## A revive takes time here too, with both players staying close throughout.
func _tick_revives(delta: float) -> void:
	for rec in _by_id.values():
		rec["helped"] = false
	for rec in _by_id.values():
		var target := int(rec.get("reviving", 0))
		if target == 0:
			continue
		var other: Dictionary = _by_id.get(target, {})
		if rec["downed"] or other.is_empty() or not other["downed"] or rec["body"].global_position.distance_to(other["body"].global_position) > WorldNet.REVIVE_RANGE:
			rec["reviving"] = 0
			continue
		other["helped"] = true
		rec["revive_time"] += delta
		if rec["revive_time"] < WorldNet.REVIVE_TIME:
			continue
		rec["reviving"] = 0
		other["downed"] = false
		other["health"] = REVIVE_HEALTH
		other["body"].set_meta("downed", false)
		_link.broadcast({"op": "revived", "id": target, "health": REVIVE_HEALTH, "by": rec["id"], "tick": _tick}, true)


## Last stand, with nobody near: whoever still has a pistol out gets up by a kill of their own.
func _can_rise(rec: Dictionary) -> bool:
	return _stands_last(rec) and Time.get_ticks_msec() >= int(rec.get("rise_ok", 0))


func _stands_last(rec: Dictionary) -> bool:
	return rec.get("downed", false) and rec.get("pose", {}).get("ls", false) == true and _gun_of(rec) in Weapons.SIDEARMS


func _rise_by_kill(rec: Dictionary) -> void:
	if not _can_rise(rec) or _help_near(rec):
		return
	rec["rise_ok"] = Time.get_ticks_msec() + int(WorldNet.LAST_STAND_REST * 1000.0)
	rec["downed"] = false
	rec["health"] = REVIVE_HEALTH
	rec["body"].set_meta("downed", false)
	_link.broadcast({"op": "revived", "id": rec["id"], "health": REVIVE_HEALTH, "by": rec["id"], "tick": _tick}, true)


## Whoever is carried is where their carrier is, until one of them is up, down, seated or gone.
func _tick_lifts() -> void:
	for rec in _by_id.values():
		rec["lifted_by"] = 0
	for rec in _by_id.values():
		var other: Dictionary = _by_id.get(int(rec.get("lifting", 0)), {})
		if other.is_empty() or rec["downed"] or not other["downed"] or int(other["lifted_by"]) != 0 or _rider_seat(int(rec["id"])) >= 0 or helis.ridden(int(rec["id"])) != "" \
				or rec["body"].global_position.distance_to(other["body"].global_position) > WorldNet.LIFT_LOST:
			rec["lifting"] = 0
			continue
		other["lifted_by"] = rec["id"]
		other["body"].global_position = rec["body"].global_position
		other["last_pose"] = rec["body"].global_position
		if other.has("pose"):
			other["pose"]["p"] = WorldNet.pack_vec3(rec["body"].global_position)


func _handle_lift(rec: Dictionary, data: Dictionary) -> void:
	var target := int(data["id"]) if ClanPass.number(data.get("id")) else 0
	rec["lifting"] = 0
	var other: Dictionary = _by_id.get(target, {})
	if rec["downed"] or other.is_empty() or other == rec or not other["downed"] or int(other.get("lifted_by", 0)) != 0:
		return
	if rec["body"].global_position.distance_to(other["body"].global_position) > WorldNet.REVIVE_RANGE + 0.6:
		return
	rec["lifting"] = target
	rec["reviving"] = 0


func _help_near(rec: Dictionary) -> bool:
	for other in _by_id.values():
		if not other["downed"] and other["body"].global_position.distance_to(rec["body"].global_position) < WorldNet.HELP_RANGE:
			return true
	return false


func _tick_run(delta: float) -> void:
	var people := {}
	for id: int in _by_id:
		people[id] = [zone.to_local(_by_id[id]["body"].global_position), not _by_id[id]["downed"]]
	if not _run.tick(delta, people):
		return
	var pile: RefCounted = shared.drops.loot
	pile.spill(DropLoot.run_rows(SupplyRun.pay_of(_run.site), _run.crew.size(), pile.dice, DropLoot.bonus_now()), _run.at + Vector3.UP * 0.6, people[_run.carrier][0])


func _tick_events(delta: float) -> void:
	var news := _events.tick_drop(delta)
	_events.tick_hotspots(delta, _packs)
	if news == "incoming":
		_link.broadcast({"op": "drop", "phase": "incoming", "poi": _events.poi_title(_events.drop_poi), "id": _events.drop_id, "tick": _tick}, true)
	elif news == "landed":
		_link.broadcast({"op": "drop", "phase": "landed", "poi": _events.poi_title(_events.drop_poi), "id": _events.drop_id, "tick": _tick}, true)
	elif news == "expired":
		_link.broadcast({"op": "drop", "phase": "expired", "poi": _events.poi_title(_events.drop_poi), "id": _events.drop_id, "tick": _tick}, true)


func _tick_gens(delta: float) -> void:
	if _gens == null:
		return
	for i in _gens.tick_fuel(delta):
		_link.broadcast({"op": "poi_gen", "i": i, "on": false, "poi": _gens.rows[i]["name"], "gen": _gens.pack(), "tick": _tick}, true)


## Where a boat is may get lost on the way, since more follows. That somebody got out may not.
func _pass_boat(packet: Dictionary, skip: ENetPacketPeer = null) -> void:
	if not packet.is_empty():
		_link.broadcast(packet, packet["s"] < 0, skip)


func _seconds() -> float:
	return Time.get_ticks_msec() * 0.001


## See hear() in heli_desk.gd.
func _tell_of_helis(news: Array, from: ENetPacketPeer = null) -> void:
	for word: Array in news:
		match word[0]:
			"all":
				_link.broadcast(word[1], true)
			"one":
				if _by_id.has(word[2]):
					_link.send_to(_by_id[word[2]]["peer"], word[1], true)
			"near":
				for other: Dictionary in _by_id.values():
					if other["peer"] != from and other.get("body") and other["body"].global_position.distance_to(word[2]) < HeliDesk.SHOWN:
						_link.send_to(other["peer"], word[1], word.size() > 3)
			"spill":
				var at: Vector3 = zone.to_local(word[2])
				shared.drops.loot.spill(word[1], at + Vector3.UP * 0.4, at + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * 2.0)


## What somebody threw or set alight, to whoever is near enough to see it.
func _pass_throw(from: ENetPacketPeer, rec: Dictionary, data: Dictionary) -> void:
	var body: Node3D = rec.get("body")
	if body == null or not throws.may(int(rec["id"])):
		return
	var word := {"op": data["op"], "id": rec["id"]}
	var at := body.global_position
	var spots: Array[Vector3] = []
	if data["op"] == SharedThrows.OP:
		var good := SharedThrows.checked(data, at)
		if good.is_empty() or rec.get("downed", false) and int(good["w"]) in SharedThrows.FROM_HAND:
			return
		word.merge(good)
		spots.append(WorldNet.vec3(good["p"]))
		if int(good["w"]) == SharedThrows.What.SMOKED:
			WorldStimuli.smoke(spots[0])  # Nobody sees through it here either.
	else:
		word["c"] = SharedThrows.checked_fires(data.get("c"), zone.to_local(at), FireSquare.SIZE)
		for square: Array in word["c"]:
			spots.append(zone.to_global(Vector3(square[0] * FireSquare.SIZE, square[2], square[1] * FireSquare.SIZE)))
		if spots.is_empty():
			return
	for other: Dictionary in _by_id.values():
		if other["peer"] != from and other.get("body") and spots.any(func(spot: Vector3) -> bool: return other["body"].global_position.distance_to(spot) < SharedThrows.SHOWN):
			_link.send_to(other["peer"], word, true)


## The parachute or the drone that somebody has up, to whoever is near enough to see it.
func _pass_air(from: ENetPacketPeer, rec: Dictionary, data: Dictionary) -> void:
	var body: Node3D = rec.get("body")
	if body == null or not air.may(int(rec["id"])):
		return
	var good := SharedAir.checked(data, body.global_position)
	var gone := good.is_empty()
	var spots: Array[Vector3] = [body.global_position]
	if good.has("d"):
		spots.append(WorldNet.vec3(good["d"]))
	good.merge({"op": SharedAir.OP, "id": rec["id"]})
	for other: Dictionary in _by_id.values():
		if other["peer"] != from and other.get("body") and (gone or spots.any(func(spot: Vector3) -> bool: return other["body"].global_position.distance_to(spot) < SharedAir.SHOWN)):
			_link.send_to(other["peer"], good, gone)


## Everybody's own game throws it. What draws the infected to it comes as a noise.
func _accept_flare(from: ENetPacketPeer, rec: Dictionary, data: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if rec.get("downed", false) or rec.get("body") == null or now < int(rec.get("flare_ok", 0)):
		return
	var spot := WorldNet.vec3(data.get("p"))
	var velocity := WorldNet.vec3(data.get("v"))
	if not spot.is_finite() or not velocity.is_finite() or spot.distance_to(rec["body"].global_position) > 8.0:
		return
	rec["flare_ok"] = now + 2500
	_link.broadcast({"op": "ow_flare", "id": rec["id"], "p": WorldNet.pack_vec3(spot), "v": WorldNet.pack_vec3(velocity.limit_length(25.0))}, true, from)


func _standing_spots() -> Array:
	var spots: Array = []
	for rec: Dictionary in _players.values():
		if rec.get("authed", false) and not rec.get("downed", false) and rec.get("body"):
			spots.append(zone.to_local(rec["body"].global_position))
	return spots


func _tick_extract(delta: float) -> void:
	if _extract == null:
		return
	_extract.tick(delta, _standing_spots() if _extract.any_live() else [])
	if not _extract.has_waves():
		return
	var room := mini(MAX_ACTIVE, ACTIVE_ALONE + ACTIVE_EACH * maxi(_players.size() - 1, 0))
	for wave: Dictionary in _extract.take_waves():
		var at: Vector3 = wave["at"]
		for n in int(wave.get("count", 0)):
			if _zombies.size() >= room:
				return
			var out := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(wave.get("spread", 16.0))
			var spot: Vector3 = zone.to_global(at + Vector3(out.x, 0.0, out.y))
			spot.y = zone.to_global(at).y + 0.05
			var kind := Zombie.Kind.RUNNER if n % 3 == 0 else Zombie.Kind.WALKER
			var id := _next_zombie
			_next_zombie += 1
			_make_zombie(id, spot, kind, false, 0, 0, 0.0).wits = null  # The siren told them where to go.


func _handle_extract(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false) or _extract == null:
		return
	var i := int(data.get("i", -1))
	var spot: Vector3 = zone.to_local(rec["body"].global_position)
	if not _extract.start(i, spot, ExtractBeacons.REACH + 1.4):
		return
	_link.broadcast({"op": "poi_lift", "i": i, "lift": _extract.pack(), "tick": _tick}, true)


func _handle_gen(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false) or _gens == null:
		return
	var i := int(data.get("i", -1))
	var act := String(data.get("do", ""))
	var spot: Vector3 = zone.to_local(rec["body"].global_position)
	var ok := false
	if act == "start":
		ok = _gens.start(i, spot, PoiGenerators.REACH + 1.4)
	elif act == "refuel":
		ok = _gens.refuel(i, spot, PoiGenerators.REACH + 1.4)
	elif act == "stop":
		ok = _gens.stop(i, spot, PoiGenerators.REACH + 1.4)
	elif act == "flip":
		ok = _gens.flip(i, spot, PoiGenerators.BOX_REACH + 1.4)
	if not ok:
		return
	if act != "refuel":
		# The zombies are run from here, so this is where they hear the relay.
		WorldStimuli.breaker(rec["body"].global_position + Vector3.UP, rec["body"])
	if act == "flip":
		_link.broadcast({"op": "poi_gen", "i": -1, "box": i, "on": not _gens.is_cut(i), "do": act, "gen": _gens.pack(), "tick": _tick}, true)
		return
	_link.broadcast({"op": "poi_gen", "i": i, "on": _gens.powered(i), "do": act, "poi": _gens.rows[i]["name"], "gen": _gens.pack(), "tick": _tick}, true)


func _handle_gen_supply(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false) or _gens == null:
		return
	var now := Time.get_ticks_msec()
	if now < int(rec.get("gen_supply_at", 0)):
		return
	var i := int(data.get("i", -1))
	var spot: Vector3 = zone.to_local(rec["body"].global_position)
	if not _gens.can_resupply(i, spot, 0.0, PoiGenerators.BENCH_REACH + 1.4):
		return
	rec["gen_supply_at"] = now + int(PoiGenerators.RESUPPLY_COOLDOWN * 1000.0)
	rec["health"] = Mends.full(rec)
	_link.send_to(rec["peer"], {"op": "poi_resupply", "health": rec["health"], "tick": _tick}, true)


func _handle_claim(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false):
		return
	if int(data.get("id", _events.drop_id)) != _events.drop_id:
		return
	var spot: Vector3 = zone.to_local(rec["body"].global_position)
	if not _events.claim(int(rec["id"]), spot, String(rec.get("name", "Survivor")), WorldEvents.CLAIM_RANGE + 1.4):
		return
	var pile: RefCounted = shared.drops.loot
	pile.spill(DropLoot.field_rows(pile.dice, DropLoot.bonus_now()), _events.drop_at + Vector3.UP * 0.85, spot)
	rec["kills"] = int(rec.get("kills", 0)) + WorldEvents.DROP_SCORE
	rec["drops"] = int(rec.get("drops", 0)) + 1
	_link.send_to(rec["peer"], {"op": "drop_claim", "spilled": true, "health": rec["health"], "shield": rec.get("shield", 0.0), "kills": rec["kills"], "tick": _tick}, true)
	_link.broadcast({"op": "drop", "phase": "claimed", "poi": _events.poi_title(_events.drop_poi), "id": _events.drop_id, "by": rec.get("name", "Survivor"), "tick": _tick}, true)
	_feed("drop", {"id": rec["id"], "name": rec.get("name", "Survivor"), "poi": _events.poi_title(_events.drop_poi)})


func _note_hotspot_clear(pack_index: int) -> void:
	var slot := _events.hotspot_slot_of_pack(pack_index, _packs.size())
	if slot < 0 or not _events.note_hotspot_cleared(slot, _packs):
		return
	var title := _events.poi_title(_events.hot_poi[slot])
	var home: Vector3 = zone.to_global(_packs[pack_index]["at"])
	for rec in _by_id.values():
		if rec.get("downed", false):
			continue
		if rec["body"].global_position.distance_to(home) > WorldEvents.HOTSPOT_WAKE:
			continue
		rec["kills"] = int(rec.get("kills", 0)) + WorldEvents.HOTSPOT_SCORE
	_link.broadcast({"op": "hotspot", "poi": title, "tick": _tick}, true)
	_feed("hotspot", {"poi": title})


func _handle_run(rec: Dictionary, data: Dictionary) -> void:
	if rec["downed"]:
		return
	match String(data.get("do", "")):
		"take":
			# Poses arrive a moment late, so allow a step more than the game itself does.
			_run.take(rec["id"], zone.to_local(rec["body"].global_position), SupplyRun.TAKE_RANGE + 1.5)
		"drop":
			_run.drop(rec["id"])


func _handle_travel(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false):
		return
	# Only a game from before the tunnels still jumps from anywhere.
	if rec.get("vaults", false) and not zone.is_underground(zone.to_local(rec["body"].global_position)):
		return
	var point: Dictionary = Regions.waypoint_by_id(String(data.get("id", "")))
	if point.is_empty():
		return
	_leave_buggy(int(rec["id"]))
	_tell_of_helis(helis.leave(int(rec["id"]), _seconds()))
	var stand := _stand_waypoint(point)
	var body: Node3D = rec["body"]
	body.global_position = zone.to_global(stand)
	rec["last_pose"] = body.global_position
	rec["travel_grace"] = Time.get_ticks_msec() + WorldNet.TRAVEL_GRACE_MS
	rec["seat_grace"] = Time.get_ticks_msec() + Highway.SEAT_GRACE_MS
	_link.broadcast({
		"op": "travel", "id": rec["id"], "p": WorldNet.pack_vec3(body.global_position),
		"yaw": float(point.get("yaw", 0.0)), "tick": _tick,
	}, true)


func _stand_waypoint(point: Dictionary) -> Vector3:
	var at: Vector2 = point["at"]
	var y: float = zone.height_at(at.x, at.y)
	var from: Vector3 = zone.to_global(Vector3(at.x, y + 8.0, at.y))
	var to: Vector3 = zone.to_global(Vector3(at.x, y - 8.0, at.y))
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if not hit.is_empty():
		y = zone.to_local(hit["position"]).y
	return Vector3(at.x, y + 0.12, at.y)


## Everybody up on the ground, or in a place where the world knows of them. A pod under way passes
## far below, and wakes nobody.
func _bodies() -> Array[Node3D]:
	var all: Array[Node3D] = []
	for rec in _by_id.values():
		if is_instance_valid(rec.get("body")) and not rec.get("in_pod", false):
			all.append(rec["body"])
	return all


func _tick_packs(step: float) -> void:
	var bodies := _bodies()
	var born := false
	var room := mini(MAX_ACTIVE, ACTIVE_ALONE + ACTIVE_EACH * maxi(bodies.size() - 1, 0))
	for index in _packs.size():
		var pack := _packs[index]
		var gap := INF
		for body in bodies:
			gap = minf(gap, body.global_position.distance_to(zone.to_global(pack["at"])))
		var sleep_at: float = float(pack.get("sleep", SLEEP_RANGE))
		var wake_at: float = float(pack.get("wake", WAKE_RANGE))
		if pack["awake"]:
			if gap > sleep_at:
				_send_to_sleep(index)
			elif pack["left"] <= 0 and pack.get("due", 0) <= 0:
				pack["awake"] = false
				pack["rest"] = WorldEvents.HOTSPOT_COOL if pack.get("hotspot", false) else CLEAR_TIME
				if PackLife.settled(index):
					pack["rest"] = 0.0
					PackLife.settle(pack, 0)
				_note_hotspot_clear(index)
			elif pack.get("due", 0) > 0 and not born and _zombies.size() < room and zone.is_solid(pack["at"].x, pack["at"].z):
				if hordes and hordes.owns(index):
					# So many of a horde are up at once. The others walk behind.
					born = hordes.bring_in(index, _people_at(bodies))
					pack["due"] -= int(born)
				else:
					born = true
					pack["due"] -= 1
					_spawn_from(index)
			continue
		pack["rest"] = maxf(0.0, pack["rest"] - step)
		var settled := PackLife.settled(index)
		if settled:
			PackLife.drift(pack, step)
		if gap < wake_at and pack["rest"] <= 0.0 and pack["count"] > 0 and (not pack.get("met", false) or gap > (PackLife.UNSEEN if settled else CLEAR_RANGE)) and (not settled or PackLife.may_wake(pack)):
			pack["awake"] = true
			pack["met"] = true
			pack["due"] = PackLife.wake(pack, bodies.size()) if settled else int(pack["count"]) if pack.get("horde", false) else roundi(pack["count"] * (1.0 + 0.25 * maxi(bodies.size() - 1, 0)))


func _people_at(bodies: Array[Node3D]) -> Array:
	return bodies.map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))


func _send_to_sleep(index: int) -> void:
	var staying := _zombies.values().filter(func(each: Node3D) -> bool: return int(each.get_meta("pack")) == index and Held.stays(each)).size()
	if hordes and hordes.owns(index):
		hordes.put_away(index, staying)
	if PackLife.settled(index):
		PackLife.settle(_packs[index], int(_packs[index]["left"]) - staying + int(_packs[index].get("due", 0)))
	for id: int in _zombies.keys():
		if int(_zombies[id].get_meta("pack")) == index and not Held.stays(_zombies[id]):
			Zombie.Wits.put_away(_zombies[id], _packs[index], zone)
			_zombies[id].queue_free()
			_zombies.erase(id)
	_packs[index]["left"] = staying
	_packs[index]["due"] = 0
	_packs[index]["awake"] = false
	_packs[index]["met"] = false


func _spawn_from(index: int) -> void:
	var pack := _packs[index]
	var space := get_world_3d().direct_space_state
	for _attempt in 12:
		var out := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(pack["spread"])
		var spot: Vector3 = zone.to_global(pack["at"] + Vector3(out.x, 0, out.y))
		var from := Places.rise_from(pack["at"], pack["at"].x + out.x, pack["at"].z + out.y)
		if from == 0.0:
			continue
		var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * from, spot - Vector3.UP * 20.0, 1)
		var hit := space.intersect_ray(down)
		if hit.is_empty() or hit["position"].y - zone.global_position.y > zone.height_at(pack["at"].x + out.x, pack["at"].z + out.y) + 0.3 or shared.walls.inside(zone.to_local(hit["position"])):
			continue
		var kind := Worth.kind(pack["at"], randf())
		var id := _next_zombie
		_next_zombie += 1
		var plan := Variants.arrival(kind, hit["position"] + Vector3.UP * 0.05, zone, pack["at"], float(pack["spread"]), _zombies.values())
		if shared.walls.inside(zone.to_local(plan["at"])):
			continue  # One that stands idle picks its own place.
		Zombie.Wits.recall(_make_zombie(id, plan["at"], kind, plan["variant"] == Variants.CRAWLER, index, Variants.first_state(plan["variant"]), plan["yaw"]), pack, zone)
		pack["left"] += 1
		return


func _make_zombie(id: int, spot: Vector3, kind: int, crawls: bool, pack: int, state: int = 0, yaw: float = 0.0) -> CharacterBody3D:
	var zombie := CharacterBody3D.new()
	zombie.name = "Zombie%d" % id
	zombie.set_script(Zombie)
	zombie.arena_id = id
	zombie.kind = kind
	zombie.crawling = crawls
	zombie.variant = Variants.of(state)
	zombie.start_state = state
	zombie.position = spot
	zombie.rotation.y = yaw
	zombie.health = TOUGHNESS[kind]
	zombie.full_health = TOUGHNESS[kind]
	zombie.set_meta("pack", pack)
	zombie.safe_margin = COLLISION_MARGIN
	zombie.chase_speed = float(Variants.PACE.get(zombie.variant, PACE[kind])) * Zombie.Nature.pace_of(id, kind, zombie.variant) * randf_range(0.95, 1.05)
	zombie.wits = Zombie.Wits.new(zombie)
	zombie.notice_range = 26.0 * PublicWorldEvents.alertness_scale()
	zombie.lose_range = 48.0 * PublicWorldEvents.alertness_scale()
	zombie.home = zone.to_global(_packs[pack]["at"])
	zombie.home_range = float(_packs[pack]["spread"]) + 5.0
	zombie.nav_map = zone.nav_map
	zombie.nav_area = _nav_area_for(_packs[pack]["at"])
	zombie.arena_attack = _on_zombie_attack
	zombie.swung.connect(func() -> void: _swings[id] = true)
	add_child(zombie)
	_zombies[id] = zombie
	return zombie


## A holdout sends one of its zombies in from here, in world metres.
func raise_held(spot: Vector3, kind: int, pack: int, state := 0) -> CharacterBody3D:
	var id := _next_zombie
	_next_zombie += 1
	return _make_zombie(id, zone.to_global(spot), kind, false, pack, state)


func hold_ready(spot: Vector3) -> bool:
	return zone.is_solid(spot.x, spot.z)


## One of the holdouts is in the camp, and there its waves do go for people.
## Nobody plays here, so what players let others hear and see is read from what they send.
func _leave_traces() -> void:
	for rec in _by_id.values():
		if rec.get("downed", false) or not is_instance_valid(rec.get("body")):
			continue
		var body: Node3D = rec["body"]
		body.set_meta(&"bleeding", float(rec["health"]) < Zombie.Wits.BLEEDING or Mends.is_bleeding(rec, Time.get_ticks_msec() / 1000.0))
		var ride := _buggy_of(int(rec["id"]))
		if ride != "":
			var state: Dictionary = _buggies[ride]["state"]
			if int(state["o"][0]) == int(rec["id"]):
				Traces.drive(body, state)
			continue
		if helis.ridden(int(rec["id"])) != "":
			continue
		var pose: Dictionary = rec.get("pose", {})
		if Time.get_ticks_msec() - int(rec.get("pose_at", 0)) < Traces.FRESH_MSEC:
			Traces.leave(body, float(body.get_meta("pace", 0.0)), pose.get("spr", false) == true, Variants.facing(body, self), String(pose.get("mt", "")) in ["", "prone"] and pose.get("fl", true) == true)


func _pick_targets() -> void:
	var open: Array[Node3D] = []
	var pressed: Array[Node3D] = []
	for rec in _by_id.values():
		if rec.get("downed", false) or rec.get("in_pod", false) or shared.matches.spared(int(rec["id"])):
			continue
		var body: Node3D = rec["body"]
		if not zone.in_camp(body.global_position):
			open.append(body)
		elif not shared.holdouts.presses(zone.to_local(body.global_position)):
			continue
		pressed.append(body)
	for rec in _by_id.values():
		open.append_array(WalkNet.prey(rec, zone, Time.get_ticks_msec()))
	open.append_array(shared.settled.prey())
	var others: Array[Node3D] = raiders.prey()
	for zombie: CharacterBody3D in _zombies.values():
		var best: Node3D = null
		var best_gap := INF
		var prey := pressed if shared.holdouts.owns(zombie.arena_id) else open
		for body in prey:
			var gap := body.global_position.distance_squared_to(zombie.global_position)
			if body == zombie.player:
				gap *= 0.7
			if gap < best_gap:
				best_gap = gap
				best = body
		if zombie.siege != null:
			zombie.player = shared.attacks.aim(zombie, open)
			continue
		zombie.player = Variants.prey(zombie, prey, best)
		if zombie.wits:
			zombie.player = zombie.wits.think(prey + others, zombie.player, 0.2)
	raiders.retarget(_zombies)
	for rec: Dictionary in _by_id.values():
		if rec.get("pose", {}).get("fs") == true and _gun_of(rec) == "flamethrower":
			_hear_shot(rec, false)


func _on_zombie_attack(target: Node3D, damage: float) -> void:
	if target.has_method("take_bite"):
		target.take_bite(damage)  # A machine in somebody's base.
		return
	var rec := _record_for_body(target)
	if rec.is_empty() or rec.get("downed", false) or shared.matches.spared(int(rec["id"])):
		return
	if zone.in_camp(target.global_position) and not shared.holdouts.presses(zone.to_local(target.global_position)):
		return
	var pose: Dictionary = rec.get("pose", {})
	if Shield.takes(pose.get("bl") == true and pose.get("w") == Shield.KIND, target, _turn_of(pose)):
		_link.send_to(rec["peer"], {"op": "held_off", "d": snappedf(damage, 0.1), "tick": _tick}, true)
		return
	hurt_player(rec, damage)


## Which way somebody is turned. Their body here only stands where they are.
static func _turn_of(pose: Dictionary) -> Basis:
	var q: Variant = pose.get("q")
	if q is not Array or q.size() != 4:
		return Basis.IDENTITY
	var turn := Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3]))
	return Basis(turn.normalized()) if turn.is_finite() and turn.length_squared() > 0.5 else Basis.IDENTITY


## Whatever hurts somebody: infected, the guns of a base, or `by`, another player.
## `from` is where it came from, if nobody in particular did it.
func hurt_player(rec: Dictionary, damage: float, by: Dictionary = {}, from := Vector3.INF) -> void:
	var left := damage
	var shield := float(rec.get("shield", 0.0))
	if shield > 0.0:
		var soaked := minf(left, shield)
		rec["shield"] = shield - soaked
		left -= soaked
	var plate := minf(left, float(rec.get("armor", 0.0)))
	rec["armor"] = float(rec.get("armor", 0.0)) - plate
	left -= plate
	rec["health"] = maxf(float(rec["health"]) - left, 0.0)
	rec["hurt_age"] = 0.0
	var words := {"op": "hurt", "health": rec["health"], "shield": rec.get("shield", 0.0), "tick": _tick}
	words.merge(Mends.told_by(rec))
	if plate > 0.0:
		words["plate"] = plate
	if not by.is_empty():
		words["at"] = WorldNet.pack_vec3(by["body"].global_position)
	elif from.is_finite():
		words["at"] = WorldNet.pack_vec3(from)
	_link.send_to(rec["peer"], words, true)
	if float(rec["health"]) <= 0.0:
		_put_down(rec, by)


func _put_down(rec: Dictionary, by: Dictionary = {}) -> void:
	rec["downed"] = true
	rec["down_left"] = WorldNet.DOWNED_RESPAWN
	rec["down_for"] = 0.0
	rec["body"].set_meta("downed", true)
	_leave_buggy(int(rec["id"]))
	_tell_of_helis(helis.leave(int(rec["id"]), _seconds()))
	_link.broadcast({"op": "downed", "id": rec["id"], "tick": _tick}, true)
	if by.is_empty():
		_feed("down", {"id": rec["id"], "name": rec.get("name", "Survivor")})
	else:
		_feed("down", {"id": rec["id"], "name": rec.get("name", "Survivor"), "by": by.get("name", "Survivor")})


## The guns of a base hit a zombie. Nobody gets the credit.
func wound(zombie: CharacterBody3D, amount: float) -> void:
	if not zombie.take_hit(amount, Zombie.Zone.BODY):
		return
	_zombies.erase(zombie.arena_id)
	_packs[int(zombie.get_meta("pack"))]["left"] -= 1
	_note_hotspot_clear(int(zombie.get_meta("pack")))
	_deaths.append([[zombie.arena_id, 0, Zombie.Zone.BODY, zombie.death_word()], DEATH_SENDS])


func _on_packet(from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	if from == null:
		return
	if not _players.has(from):
		_accept_peer(from)
	var rec: Dictionary = _players[from]
	rec["packets"] = int(rec.get("packets", 0)) + 1
	var op := String(data.get("op", data.get("t", "")))
	if not rec.get("authed", false):
		if op == "auth":
			_begin_auth(from, data)
		return
	match op:
		"pose", "state":
			_apply_pose(rec, data)
		"shot":
			_link.broadcast({"op": "shot", "id": rec["id"], "from": data.get("from", []), "ends": data.get("ends", []), "w": data.get("w", ""), "swing": data.get("swing", false), "kick": data.get("kick", false) == true, "q": int(data.get("q", 0) == 1), "sb": int(data.get("sb", 0) == 1), "hv": int(data.get("hv", 0) == 1)}, true, from)
			if data.get("swing", false) != true:
				_hear_shot(rec, data.get("q", 0) == 1, AmmoTypes.hush_said(data))
				if not rec.get("downed", false):
					raiders.rounds_said(rec["body"], data)
		"swing":
			_link.broadcast({"op": "shot", "id": rec["id"], "swing": true}, true, from)
		"ow_hits", "hits":
			_accept_hits(rec, data)
		"ow_raid_hit":
			raiders.hear(rec, data)
		"rise":  # Infected of a holdout die in the games of the players.
			_rise_by_kill(rec)
		"reviving", "revive", "ow_revive":
			_handle_revive(rec, data)
		"lift":
			_handle_lift(rec, data)
		"giveup":
			if rec["downed"] and float(rec["down_left"]) < WorldNet.DOWNED_RESPAWN - 1.0:
				_respawn_player(rec)
		"ow_run":
			_handle_run(rec, data)
		"ow_claim":
			_handle_claim(rec, data)
		"poi_gen":
			_handle_gen(rec, data)
		"poi_lift":
			_handle_extract(rec, data)
		SharedNoise.OP:
			if rec.get("body") and not rec.get("downed", false):
				noise.take(int(rec["id"]), rec["body"], data)
		PropDesk.OP:
			if rec.get("body") and props.hear(int(rec["id"]), zone.to_local(rec["body"].global_position), data, Time.get_ticks_msec() * 0.001):
				_link.broadcast({"op": PropDesk.OP, "id": rec["id"], "k": data["k"], "p": data["p"], "s": data["s"]}, true, from)
				doors.follow(data)
		ServerSiege.Desk.OP:
			if rec.get("body"):
				var word := siege.hear(int(rec["id"]), zone.to_local(rec["body"].global_position), data)
				if not word.is_empty():
					_link.broadcast(word.merged({"op": ServerSiege.Desk.OP, "id": rec["id"]}), true, from)
		GridDesk.OP:
			if rec.get("body") and grid.known(data.get("row")):
				var word := grid.message(data["row"]["id"])
				if not rec.get("downed", false) and grid.hear(zone.to_local(rec["body"].global_position), data["row"], Time.get_ticks_msec() * 0.001):
					word = grid.message(data["row"]["id"])
					# Others may have shot at it too, and then it is worse than its sender knows.
					if word["row"]["on"] == data["row"]["on"] and word["row"]["hp"] == data["row"]["hp"].map(func(left: float) -> int: return roundi(left)):
						_link.broadcast(word, true, from)
					else:
						_link.broadcast(word, true)
				else:
					_link.send_to(from, word, true)  # Nobody is left with one of their own.
		SharedThrows.OP, SharedThrows.FIRES:
			_pass_throw(from, rec, data)
		SharedAir.OP:
			_pass_air(from, rec, data)
		"ow_flare":
			_accept_flare(from, rec, data)
		"ow_boat":
			if rec.get("body") and not rec.get("downed", false):
				_pass_boat(boats.hear(int(rec["id"]), zone.to_local(rec["body"].global_position), data, Time.get_ticks_msec() * 0.001), from)
		HeliDesk.Sync.OP:
			if rec.get("body"):
				_tell_of_helis(helis.hear(int(rec["id"]), rec["body"].global_position, not rec.get("downed", false), data, _seconds()), from)
		"coop_raid":
			if rec.get("body") and not rec.get("downed", false):
				raids.handle(data, zone.to_local(rec["body"].global_position))
		"ow_bunker":
			if rec.get("body"):
				bunkers.handle(data, rec["body"])
		"ow_transit":
			tunnel_transit.handle(rec, data)
		"ow_pod":
			tunnel_transit.handle_pod(rec, data)
		"ow_home":
			vaults.handle_home(rec, data)
		"ow_base", "ow_pack", "ow_hold", "ow_air", "ow_box", "ow_duel", "ow_fight", "ow_job", "ow_folk", "ow_story", "ow_town", "ow_swap":
			shared.handle(rec, data)
		"poi_resupply":
			_handle_gen_supply(rec, data)
		"ow_travel":
			_handle_travel(rec, data)
		"vehicle":
			_accept_vehicle(rec, data)
		"vehicle_ask":
			_accept_vehicle_ask(rec, data)
		"vehicle_tow":
			_accept_tow(rec, data)
		"vehicle_hello":
			_send_buggies(from)
		"ow_road":
			_accept_roadkill(rec, data)
		"mend":
			Mends.count(rec, data, Time.get_ticks_msec() / 1000.0)
			if float(rec["health"]) <= 0.0 and not rec.get("downed", false):
				_put_down(rec)
		"supply", "refill":
			_handle_supply(rec)
		"ow_mark":
			_accept_mark(rec, data)
		"ow_emote":
			_accept_emote(rec, data)
		WalkNet.OP:
			_accept_walkers(from, rec, data)
		"ow_dogs":
			_accept_dogs(from, rec, data)
		"ow_wild", "ow_wild_do":
			_accept_wild(from, rec, data)
		FriendAid.OP:
			var word := FriendAid.server_accept(rec, _by_id, data, Time.get_ticks_msec())
			if not word.is_empty():
				_link.send_to(word[0]["peer"], word[1], true)
		"ow_bitten":
			_accept_bitten(rec, data)
		"ow_radio":
			_accept_radio(rec, data)
		"ow_callout":
			_accept_callout(rec, data)
		"ow_jobs":
			_accept_jobs(from, rec, data)
		"fort_place", "fort_hit", "fort_repair", "fort_pack", "fort_hello":
			if forts:
				forts.handle_server(rec, data)
		"look", "hello":
			if op == "hello":
				# A new arrival also needs to know how everyone already here looks.
				for other in _by_id.values():
					if other != rec:
						_link.send_to(from, {"op": "look", "id": other["id"], "look": other.get("look", {}), "name": other["name"]}, true)
				_send_buggies(from)
				if forts:
					_link.send_to(from, {"op": "fort_all", "rows": forts.pack_all()}, true)
			var look = data.get("look", {})
			if typeof(look) == TYPE_DICTIONARY:
				rec["look"] = look
				_link.broadcast({"op": "look", "id": rec["id"], "look": look, "name": rec["name"]}, true, from)
		"ping":
			_link.send_to(from, {"op": "pong", "tick": _tick}, false)


func _accept_peer(from: ENetPacketPeer) -> void:
	if _players.size() >= WorldNet.MAX_PLAYERS:
		_link.send_to(from, {"op": "reject", "msg": "That world is full."}, true)
		_link.drop(from)
		return
	_players[from] = {"peer": from, "authed": false, "auth_wait": 0.0, "packets": 0, "packets_window": 0.0, "id": 0}


func _begin_auth(from: ENetPacketPeer, data: Dictionary) -> void:
	var rec: Dictionary = _players[from]
	if rec.get("authed", false) or rec.get("auth_pending", false):
		return
	rec["auth_pending"] = true
	rec["pending_name"] = String(data.get("name", "")).substr(0, 16)
	rec["look"] = data.get("look", {}) if typeof(data.get("look", {})) == TYPE_DICTIONARY else {}
	rec["ticket"] = String(data.get("ticket", ""))
	rec["vaults"] = data.has("vaults")
	if String(data.get("world", "")) != Net.SHARED_WORLD:
		# Its map is not this one. The game tries the relay next, where it finds its own kind.
		_finish_auth(from, false, "", "Update Xenia to join this world.")
		return
	if auth_mode == "local":
		_finish_auth(from, true, rec["pending_name"] if rec["pending_name"] != "" else "Wanderer", "")
		return
	if String(rec["ticket"]) == "":
		_finish_auth(from, false, "", "Please sign in again.")
		return
	_auth_queue.append(from)


func _flush_auth_queue() -> void:
	if _auth_busy or _auth_queue.is_empty():
		return
	var from: ENetPacketPeer = _auth_queue.pop_front()
	if not _players.has(from):
		return
	_auth_busy = true
	_pending_auth = {"peer": from}
	var ticket := String(_players[from].get("ticket", ""))
	var err := _http.request(auth_url.rstrip("/") + "/v1/ticket", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"ticket": ticket}))
	if err != OK:
		_auth_busy = false
		_finish_auth(from, false, "", "Could not reach the sign-in server.")


func _on_auth_http(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_auth_busy = false
	var from: ENetPacketPeer = _pending_auth.get("peer")
	_pending_auth = {}
	if from == null or not _players.has(from):
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	var payload: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	if code == 404:
		_finish_auth(from, false, "", "Online world sign-in is not available yet.")
		return
	if code != 200:
		_finish_auth(from, false, "", "Please sign in again.")
		return
	var acct = payload.get("account", payload)
	var player_name := ""
	var account_id := ""
	if typeof(acct) == TYPE_DICTIONARY:
		player_name = String(acct.get("name", payload.get("name", "")))
		account_id = String(acct.get("id", payload.get("id", "")))
	if player_name == "":
		player_name = String(_players[from].get("pending_name", "Wanderer"))
	_finish_auth(from, true, player_name, "", account_id)


func _finish_auth(from: ENetPacketPeer, ok: bool, player_name: String, message: String, account_id: String = "") -> void:
	if not _players.has(from):
		return
	var rec: Dictionary = _players[from]
	rec["auth_pending"] = false
	if not ok:
		_link.send_to(from, {"op": "reject", "msg": message}, true)
		_drop_player(rec, message)
		return
	var id := _next_id
	_next_id += 1
	rec["authed"] = true
	rec["id"] = id
	rec["name"] = player_name
	rec["account_id"] = account_id
	rec["health"] = 100.0
	rec["downed"] = false
	rec["kills"] = 0
	rec["zombie_kills"] = 0
	rec["drops"] = 0
	rec["slot"] = _by_id.size()
	var body := Node3D.new()
	body.name = "Player%d" % id
	add_child(body)
	body.global_position = _spawn_point(rec)
	body.set_meta("downed", false)
	rec["body"] = body
	rec["last_pose"] = body.global_position
	_by_id[id] = rec
	shared.raids.arrived(rec)
	var others: Array = []
	for other in _by_id.values():
		if int(other["id"]) == id:
			continue
		others.append({"id": other["id"], "name": other["name"], "look": other.get("look", {})})
	_link.send_to(from, {
		"op": "welcome",
		"world": Net.SHARED_WORLD,
		"id": id,
		"slot": rec["slot"],
		"tick": _tick,
		"clock": snappedf(world_clock(), DAY_CLOCK_GRAIN), "cal": Climate.calendar(),
		"world_time_hours": snappedf(world_time_hours(), 0.001),
		"name": player_name,
		"spawn": WorldNet.pack_vec3(body.global_position),
		"peers": others,
		"vehicles": 1,
		"vaults": 1,
		"pods": 1,
		"gen": _gens.pack() if _gens else [],
		"lift": _extract.pack() if _extract else [],
	}, true)
	_link.broadcast({"op": "peer", "id": id, "name": player_name, "look": rec.get("look", {})}, true, from)
	_feed("join", {"id": id, "name": player_name}, from)
	print("Player joined: %s (%d)" % [player_name, id])


func _tick_auth_timeouts(delta: float) -> void:
	var stale: Array = []
	for from in _players.keys():
		var rec: Dictionary = _players[from]
		if rec.get("authed", false):
			continue
		rec["auth_wait"] = float(rec.get("auth_wait", 0.0)) + delta
		if float(rec["auth_wait"]) > WorldNet.AUTH_TIMEOUT:
			stale.append(rec)
	for rec in stale:
		_drop_player(rec, "Sign-in timed out.")


func _on_peer_gone(who: ENetPacketPeer) -> void:
	if _players.has(who):
		_forget_player(_players[who])


func _apply_pose(rec: Dictionary, data: Dictionary) -> void:
	var body: Node3D = rec.get("body")
	if body == null:
		return
	var pos := WorldNet.vec3(data.get("p"))
	if pos.length() < Boot.PLANET_RADIUS * 0.5:
		return
	var place: Vector3 = tunnel_transit.true_place(rec, pos)
	if place != pos:
		pos = place
		data["p"] = WorldNet.pack_vec3(place)  # The others are shown them there too.
	var last: Vector3 = rec.get("last_pose", pos)
	var now := Time.get_ticks_msec()
	var elapsed := float(now - int(rec.get("pose_at", now))) / 1000.0
	if int(rec.get("lifted_by", 0)) != 0:
		rec["pose_at"] = now
		return
	if rec.get("downed", false):
		# Crawl only: a downed survivor may inch, not sprint.
		if pos.distance_to(last) > 1.35 * maxf(elapsed, 0.05) + 0.4:
			_link.send_to(rec["peer"], {"op": "correct", "p": WorldNet.pack_vec3(last)}, true)
			return
		body.global_position = pos
		rec["last_pose"] = pos
		rec["pose"] = data
		rec["pose_at"] = now
		body.set_meta("downed", true)
		return
	var seated := _rider_seat(int(rec["id"])) >= 0 or now < int(rec.get("seat_grace", 0))
	var jumped := now < int(rec.get("travel_grace", 0))
	var reach := BoatDesk.pose_limit(elapsed) if boats.carries(int(rec["id"])) else Highway.pose_limit(elapsed, seated, _buggy_of(int(rec["id"])))
	if not jumped and pos.distance_to(last) > reach and not helis.carries(int(rec["id"]), pos):
		_link.send_to(rec["peer"], {"op": "correct", "p": WorldNet.pack_vec3(last)}, true)
		return
	body.global_position = pos
	if not rec.has("pose_at"):
		_link.set_patience(rec["peer"], false)  # Their world has loaded.
		_link.send_to(rec["peer"], {"op": "ow_fish", "gone": _fish.rows(world_clock())}, true)
		for packet: Dictionary in props.packets(now * 0.001) + boats.rows_for_newcomer() + helis.packets() + grid.packets() + siege.desk.packets():
			_link.send_to(rec["peer"], packet, true)
	rec["last_pose"] = pos
	rec["pose"] = data
	rec["pose_at"] = now
	if data.has("rod"):
		var caught := _fish.hear(data["rod"], zone.to_local(pos), world_clock())
		if caught != "":
			_link.broadcast({"op": "ow_fish", "gone": [[caught, 0.0]]}, true)
	body.set_meta("downed", rec.get("downed", false))
	body.set_meta("crouching", is_same(data.get("cr"), true))
	body.set_meta("prone", is_same(data.get("pr"), true))
	body.set_meta("lamp", is_same(data.get("lamp"), true))
	body.set_meta(&"unseen", Zombie.Wits.heard_unseen(data.get("un")))
	body.set_meta(&"masked", Wounds.heard(data.get("wd", 0)) & Wounds.MASKED != 0)
	body.set_meta("pace", float(data["s"]) if typeof(data.get("s")) in [TYPE_INT, TYPE_FLOAT] else 0.0)


# The noise comes from where the server knows the player to be, not from where they say.
func _hear_shot(rec: Dictionary, quiet: bool, hush := 1.0) -> void:
	rec["body"].set_meta(&"quiet_gun", quiet or Weapons.is_strung(_gun_of(rec)))  # For the raiders.
	if not rec.get("downed", false) and not zone.in_camp(rec["body"].global_position):
		Variants.hear_shot(_zombies.values(), rec["body"], quiet or Weapons.is_strung(_gun_of(rec)), hush)
		WorldStimuli.gunshot(_gun_of(rec), rec["body"].global_position, quiet, rec["body"], false, hush)


func _accept_hits(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false) and not _stands_last(rec):
		return
	var rows = data.get("h", [])
	if typeof(rows) != TYPE_ARRAY:
		return
	for row in rows.slice(0, 40):
		if typeof(row) != TYPE_ARRAY or row.size() < 3:
			continue
		var said := int(row[3]) if row.size() > 3 and typeof(row[3]) in [TYPE_INT, TYPE_FLOAT] else 0
		_land_hit(rec, int(row[0]), float(row[1]), int(row[2]), Zombie.Limbs.how_in(said), Zombie.Limbs.limb_said(said), AmmoTypes.in_code(row[4]) if row.size() > 4 else "")


func _land_hit(rec: Dictionary, id: int, amount: float, zone_hit: int, how := 0, limb := 0, round := "") -> void:
	if not _zombies.has(id) or not is_finite(amount) or amount <= 0.0:
		return
	var zombie: CharacterBody3D = _zombies[id]
	zombie.hit_from = rec["body"].global_position
	zombie.hit_by = _gun_of(rec)
	zombie.struck_how = clampi(how, 0, preload("res://scripts/melee.gd").How.BURN)
	zombie.hit_round = round
	zombie.hit_limb = clampi(limb, 0, 12)
	zombie.hit_dir = -_turn_of(rec.get("pose", {})).z if zone_hit == Zombie.Zone.MELEE or how > 0 else Vector3.ZERO
	if not zone.in_camp(rec["body"].global_position) and zombie.has_method("provoke"):
		zombie.provoke(rec["body"])
	if not zombie.take_hit(minf(amount, MAX_HIT), zone_hit):
		return
	_zombies.erase(id)
	_packs[int(zombie.get_meta("pack"))]["left"] -= 1
	_note_hotspot_clear(int(zombie.get_meta("pack")))
	rec["kills"] = int(rec.get("kills", 0)) + PublicWorldEvents.score_for(1)
	rec["zombie_kills"] = int(rec.get("zombie_kills", 0)) + 1
	_deaths.append([[id, rec["id"], zone_hit, zombie.death_word()], DEATH_SENDS])
	_link.send_to(rec["peer"], {"op": "kill", "kills": rec["kills"]}, true)
	_feed("kill", {"id": rec["id"], "name": rec.get("name", "Survivor"), "what": "zombie"})
	_rise_by_kill(rec)


func _handle_revive(rec: Dictionary, data: Dictionary) -> void:
	# A game from before "reviving" only sends this at the end of its own countdown.
	var target := int(data.get("id", 0))
	if rec["downed"] or target == int(rec.get("reviving", 0)):
		return
	rec["reviving"] = target if target != rec["id"] and _by_id.has(target) else 0
	rec["revive_time"] = 0.0


func _handle_supply(rec: Dictionary) -> void:
	if rec.get("downed", false):
		return
	if zone.to_local(rec["body"].global_position).distance_to(Places.supplies()) > 4.0:
		return
	rec["health"] = Mends.full(rec)
	_link.send_to(rec["peer"], {"op": "supply", "health": rec["health"], "tick": _tick}, true)


func _respawn_player(rec: Dictionary) -> void:
	rec["downed"] = false
	rec["health"] = Mends.full(rec)
	rec["shield"] = 0.0
	rec["armor"] = 0.0
	var body: Node3D = rec["body"]
	Zombie.Wits.Meals.lay(body.global_position, Zombie.Wits.Meals.LEAVINGS)
	body.global_position = _spawn_point(rec)
	rec["last_pose"] = body.global_position
	body.set_meta("downed", false)
	shared.raids.arrived(rec)
	_link.send_to(rec["peer"], {"op": "respawn", "p": WorldNet.pack_vec3(body.global_position), "health": rec["health"], "tick": _tick}, true)


func _broadcast_snapshots() -> void:
	var rows: Array = []
	for id: int in _zombies:
		var zombie: CharacterBody3D = _zombies[id]
		var spot: Vector3 = zone.to_local(zombie.global_position)
		var pace: float = zombie.truly().slide(Vector3.UP).length()
		var flags: int = zombie.pack_state() | int(_swings.has(id)) * Variants.SWINGS
		rows.append([id, snappedf(spot.x, 0.01), snappedf(spot.y, 0.01), snappedf(spot.z, 0.01), snappedf(zombie.rotation.y, 0.01), snappedf(pace, 0.1), snappedf(zombie.health / maxf(zombie.full_health, 0.01), 0.01), zombie.kind, flags, zombie.get_meta("pack")])
	_swings.clear()
	# Who is held, as pairs: one of the infected and a player.
	var held: Array = []
	for id: int in _zombies:
		var body: Node3D = _zombies[id].held()
		if body:
			held.append_array([id, int(_record_for_body(body).get("id", -1))])
	var run := _run.pack()
	var pods: Array = tunnel_transit.desk.pack()
	var packs: Array = []
	for pack in _packs:
		packs.append([ceili(pack["rest"]), int(pack.get("due", 0)), int(pack["awake"]) | int(pack.get("met", false)) << 1])
	var dead: Array = []
	for row: Array in _deaths.slice(0, 20):
		dead.append(row[0])
		row[1] -= 1
	_deaths = _deaths.filter(func(row: Array) -> bool: return row[1] > 0)
	for rec in _players.values():
		if not rec.get("authed", false):
			continue
		var players: Array = []
		for other in _by_id.values():
			var pose: Dictionary = other.get("pose", {})
			players.append({
				"id": other["id"], "name": other["name"],
				"p": pose.get("p", WorldNet.pack_vec3(other["body"].global_position)),
				"q": pose.get("q", [0, 0, 0, 1]),
				"s": pose.get("s", 0.0), "spr": pose.get("spr", false), "tac": pose.get("tac", false),
				"cr": pose.get("cr", false), "fl": pose.get("fl", true), "raise": pose.get("raise", false),
				"rl": pose.get("rl", -1.0), "pitch": pose.get("pitch", 0.0), "w": pose.get("w", ""),
				"dn": other.get("downed", false), "hp": other.get("health", 100.0), "rv": other.get("reviving", 0), "lf": other.get("lifting", 0),
				"kills": int(other.get("kills", 0)), "zk": int(other.get("zombie_kills", 0)),
				"drops": int(other.get("drops", 0)), "ping": _peer_ping(other),
				"em": String(other.get("emote", "")),
			})
			if pose.get("gb") is String and pose["gb"].length() <= WeaponBuild.TOLD_MOST:
				players[-1]["gb"] = pose["gb"]
			for key: String in ["lamp", "lz"]:  # A flashlight, and the laser on the gun.
				if pose.get(key) is bool and pose[key]:
					players[-1][key] = true
			# Tactical moves (slide, dive, prone, vault, mantle), gestures, the kind of reload, the place in a pod, what a fishing rod or a lock pick does and what wounds show pass through as sent.
			for key: String in ["mt", "mw", "mp", "ml", "pr", "ac", "an", "rd", "cab", "mg", "rod", "wd", "bl", "fs", "pt", "ls", "lp", "gh", "wu", "sw", "wc", "ln"]:
				if pose.has(key):
					players[-1][key] = pose[key]
		_link.send_to(rec["peer"], {
			"op": "snap",
			"tick": _tick,
			"you": {"hp": rec.get("health", 100.0), "dn": rec.get("downed", false), "kills": rec.get("kills", 0), "zk": rec.get("zombie_kills", 0), "drops": rec.get("drops", 0), "sh": snappedf(float(rec.get("shield", 0.0)), 0.1), "left": snappedf(rec.get("down_left", 0.0), 0.1), "lf": rec.get("lifting", 0)}.merged(Mends.told_by(rec)),
			"players": players,
			"ow": {"t": "ow_state", "v": PROTOCOL, "term": 1, "z": rows, "held": held, "next": _next_zombie, "packs": packs, "dead": dead, "run": run, "clock": snappedf(world_clock(), DAY_CLOCK_GRAIN), "cal": Climate.calendar(), "drop": _events.pack_drop(), "hot": _events.pack_hot(), "gen": _gens.pack() if _gens else [], "lift": _extract.pack() if _extract else [], "hordes": hordes.pack_rows() if hordes else [], "pods": pods},
		}, false)


func _accept_mark(rec: Dictionary, data: Dictionary) -> void:
	var packet := LivePings.server_accept(rec, data, Time.get_ticks_msec(), rec["body"].global_position)
	if packet.is_empty():
		return
	_link.broadcast(packet, true)


func _accept_emote(rec: Dictionary, data: Dictionary) -> void:
	var packet := PlayerEmotes.server_accept(rec, data, Time.get_ticks_msec())
	if packet.is_empty():
		return
	_link.broadcast(packet, true)


## A player's dogs, for those who are near enough to see them.
func _accept_dogs(from: ENetPacketPeer, rec: Dictionary, data: Dictionary) -> void:
	var packet := DogNet.server_accept(rec, data, Time.get_ticks_msec())
	if packet.is_empty():
		return
	for other: Dictionary in _by_id.values():
		if other["peer"] != from and other["body"].global_position.distance_to(rec["body"].global_position) < DogNet.SEEN_FROM:
			_link.send_to(other["peer"], packet, false)


## The survivors who walk with a player, for those who are near enough to see them.
func _accept_walkers(from: ENetPacketPeer, rec: Dictionary, data: Dictionary) -> void:
	var packet := WalkNet.server_accept(rec, data, Time.get_ticks_msec(), zone, func(who: int, harm: float) -> void:
		_link.send_to(rec["peer"], {"op": "ow_folk", "do": "bit", "who": who, "d": snappedf(harm, 0.1)}, true))
	if packet.is_empty():
		return
	for other: Dictionary in _by_id.values():
		if other["peer"] != from and other["body"].global_position.distance_to(rec["body"].global_position) < WalkNet.SEEN_FROM:
			_link.send_to(other["peer"], packet, false)


## The wild animals that a player's game thinks for, and what was done to one of them.
func _accept_wild(from: ENetPacketPeer, rec: Dictionary, data: Dictionary) -> void:
	var packet := WildNet.server_accept(rec, data, Time.get_ticks_msec())
	if packet.is_empty():
		return
	for other: Dictionary in _by_id.values():
		if other["peer"] != from and other["body"].global_position.distance_to(rec["body"].global_position) < WildNet.HEARD_FROM * 1.5:
			_link.send_to(other["peer"], packet, packet["op"] == WildNet.DEED)


## A player's own game says that an animal got them.
func _accept_bitten(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false) or shared.matches.spared(int(rec["id"])) or zone.in_camp(rec["body"].global_position):
		return
	var harm := WildNet.server_bite(rec, data, Time.get_ticks_msec())
	if harm > 0.0:
		hurt_player(rec, harm)


func _accept_radio(rec: Dictionary, data: Dictionary) -> void:
	var packet := RadioSystem.server_accept(rec, data, Time.get_ticks_msec())
	if packet.is_empty():
		return
	_link.broadcast(packet, true)


func _accept_callout(rec: Dictionary, data: Dictionary) -> void:
	var packet := TacticalCallouts.server_accept(rec, data, Time.get_ticks_msec(), rec["body"].global_position)
	if packet.is_empty():
		return
	_link.broadcast(packet, true)


func _accept_jobs(from: ENetPacketPeer, rec: Dictionary, data: Dictionary) -> void:
	var rows: Variant = data.get("j", [])
	if typeof(rows) != TYPE_ARRAY or rows.size() > 80:
		return
	_link.broadcast({"op": "ow_jobs", "id": rec["id"], "j": rows}, true, from)


func _feed(kind: String, data: Dictionary, skip: ENetPacketPeer = null) -> void:
	var packet := data.duplicate()
	packet["op"] = "feed"
	packet["kind"] = kind
	packet["tick"] = _tick
	_link.broadcast(packet, true, skip)


func _peer_ping(rec: Dictionary) -> int:
	var peer: ENetPacketPeer = rec.get("peer")
	if peer == null:
		return -1
	return maxi(0, roundi(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))


func _record_for_body(body: Node3D) -> Dictionary:
	for rec in _players.values():
		if rec.get("body") == body:
			return rec
	return {}


func _drop_player(rec: Dictionary, _reason: String) -> void:
	var peer: ENetPacketPeer = rec.get("peer")
	_forget_player(rec)
	if peer != null:
		_link.drop(peer)


func _forget_player(rec: Dictionary) -> void:
	var peer = rec.get("peer")
	var id := int(rec.get("id", 0))
	if rec.get("body") != null and is_instance_valid(rec["body"]):
		rec["body"].queue_free()
	if peer != null:
		_players.erase(peer)
	if id > 0:
		_leave_buggy(id)
		boats.leave(id)
		_tell_of_helis(helis.gone(id, _seconds()))
		noise.forget(id)
		throws.forget(id)
		air.forget(id)
		props.forget(id)
		_by_id.erase(id)
		siege.forget(id)
		shared.matches.gone(id)
		tunnel_transit.gone(id)
		_link.broadcast({"op": "left", "id": id, "name": rec.get("name", "Survivor")}, true)
		_feed("leave", {"id": id, "name": rec.get("name", "Survivor")})
		shared.left(rec)
		WalkNet.drop(rec)


func _park_buggies() -> void:
	_buggies.clear()
	for id in Highway.IDS:
		_buggies[id] = {
			"claim": 0, "n": 1, "driver_n": 0, "runner": 0,
			"state": _with_lamps(Highway.parked_state(zone, id)),
			"heard": Time.get_ticks_msec(),
			"home": Highway.place(zone, id).origin,
		}


func _send_buggies(to: ENetPacketPeer) -> void:
	_rest_abandoned()
	for id in Highway.IDS:
		_link.send_to(to, _buggy_packet(id, true), true)


func _buggy_packet(id: String, sure: bool) -> Dictionary:
	var row: Dictionary = _buggies[id]
	return {
		"op": "vehicle", "t": "vehicle", "id": id, "from": 0,
		"claim": row["claim"], "n": row["n"], "at": Time.get_ticks_msec(),
		"state": row["state"], "sure": sure, "fix": true,
	}


## What they shoot with: the gun in hand, or the one on the vehicle that they work.
func _gun_of(rec: Dictionary) -> String:
	var pose: Dictionary = rec.get("pose", {})
	if pose.has("mg"):
		var id := _buggy_of(int(rec["id"]))
		var on_board := String(Vehicles.of(Highway.class_of(id)).get("gun_like", "")) if id != "" else ""
		if on_board != "":
			return on_board
		var spot: Vector3 = zone.to_local(rec["body"].global_position)
		for base: Node3D in shared.walls.standing.values():
			if base.at_gun(spot):
				return String(GunMount.GUNS["wall_gun"]["like"])
	return String(pose.get("w", ""))


func _rider_seat(player_id: int) -> int:
	for id in Highway.IDS:
		var seat := Highway.seat_of(_buggies[id]["state"], player_id)
		if seat >= 0:
			return seat
	return -1


func _buggy_of(player_id: int) -> String:
	for id in Highway.IDS:
		if Highway.seat_of(_buggies[id]["state"], player_id) >= 0:
			return id
	return ""


func _accept_vehicle(rec: Dictionary, data: Dictionary) -> void:
	var id := String(data.get("id", ""))
	if not Highway.known(id) or rec.get("downed", false):
		return
	if not (Sync._is_number(data.get("claim"), 1e9) and Sync._is_number(data.get("n"), Sync.MAX_ID) and data.get("state") is Dictionary):
		return
	var clean := Sync.checked(data["state"])
	if clean.is_empty():
		return
	var row: Dictionary = _buggies[id]
	var claim := int(data["claim"])
	var count := int(data["n"])
	var me := int(rec["id"])
	var held: Array = row["state"]["o"]
	var driver_now := int(held[0])
	# Only the seated driver, or someone standing beside an empty wheel, may move it.
	if driver_now != 0 and driver_now != me:
		_link.send_to(rec["peer"], _buggy_packet(id, true), true)
		return
	if driver_now == 0:
		var beside: bool = rec["body"].global_position.distance_to(Sync._vector(row["state"]["p"])) <= 6.0
		if not beside or int(clean["o"][0]) != me:
			_link.send_to(rec["peer"], _buggy_packet(id, true), true)
			return
	if me == int(row["runner"]) and count <= int(row["driver_n"]):
		return
	var speed := (clean["l"] as Vector3).length()
	if speed > Highway.top_speed(id) + 6.0:
		_link.send_to(rec["peer"], _buggy_packet(id, true), true)
		return
	# Seats belong to the server. A driving state cannot empty a passenger the server seated,
	# and it cannot put anyone else on board.
	var kept := [driver_now, int(held[1])]
	if kept[0] == 0:
		kept[0] = me
	if kept[0] == me and int(clean["o"][0]) != me:
		kept[0] = 0
	if kept[1] == me and int(clean["o"][1]) != me:
		kept[1] = 0
	clean["o"] = kept
	clean["c"] = int(row["state"]["c"])  # The class belongs to the server too.
	if clean.has("m"):
		clean["m"] = CarParts.checked(clean["m"], Highway.class_of(id))
	row["claim"] = maxi(int(row["claim"]), claim)
	row["driver_n"] = count
	row["n"] = int(row["n"]) + 1
	row["runner"] = me if int(kept[0]) == me else 0
	row["state"] = _pack_clean(clean)
	row["heard"] = Time.get_ticks_msec()
	_buggies[id] = row
	_mark_riders(id)
	var sure: bool = data.get("sure") == true
	_link.broadcast(_buggy_packet(id, sure), sure, rec["peer"])


func _accept_vehicle_ask(rec: Dictionary, data: Dictionary) -> void:
	var id := String(data.get("id", ""))
	var wish := String(data.get("do", ""))
	if not Highway.known(id) or rec.get("downed", false):
		return
	var row: Dictionary = _buggies[id]
	var state: Dictionary = row["state"]
	var seats: Array = state["o"]
	var me := int(rec["id"])
	var here: Vector3 = rec["body"].global_position
	var there := Sync._vector(state["p"])
	var flags := int(state["b"])
	match wish:
		"sit":
			# Newer games say which seat. The other one than theirs is a move across.
			var asked := int(data["seat"]) if Sync._is_number(data.get("seat"), 1.0) and data["seat"] >= 0 else -1
			var from := Highway.seat_of(state, me)
			if from >= 0 and (asked < 0 or asked == from or asked >= Highway.seats_of(id) or int(seats[asked]) != 0):
				_link.send_to(rec["peer"], _buggy_packet(id, true), true)
				return
			if from < 0 and here.distance_to(there) > 6.0:
				_link.send_to(rec["peer"], _buggy_packet(id, true), true)
				return
			var seat := asked if asked >= 0 else (1 if int(seats[0]) != 0 else 0)
			if int(seats[seat]) != 0 and asked < 0:
				seat = 1 - seat
			if int(seats[seat]) != 0 or seat >= Highway.seats_of(id):
				_link.send_to(rec["peer"], _buggy_packet(id, true), true)
				return
			if ((flags >> 1) & 1) == 1 and int(state["k"]) != me:
				_link.send_to(rec["peer"], _buggy_packet(id, true), true)
				return
			if from >= 0:
				seats[from] = 0
			seats[seat] = me
			if seat == 0:
				row["runner"] = me
			elif from == 0:
				row["runner"] = 0
				row["driver_n"] = 0
		"leave":
			var seat := Highway.seat_of(state, me)
			if seat < 0:
				return
			seats[seat] = 0
			rec["seat_grace"] = Time.get_ticks_msec() + Highway.SEAT_GRACE_MS
		"lights", "lock", "radio":
			if Highway.seat_of(state, me) < 0:
				return
			var bit: int = {"lights": 0, "lock": 1, "radio": 2}[wish]
			flags ^= 1 << bit
			state["b"] = flags
			if wish == "lock":
				state["k"] = me if ((flags >> 1) & 1) == 1 else 0
		_ when wish.begins_with("tune"):
			var station := int(wish.substr(4))
			if Highway.seat_of(state, me) < 0 or not RadioStations.known(station):
				return
			state["b"] = flags | 4
			state["s"] = station
		_ when wish.begins_with("parts"):
			# What somebody bolted on beside it. A driver's own game tells it with every state.
			if not Sync.can_refit(wish, int(seats[0])) or here.distance_to(there) > Sync.CARE_REACH:
				return
			state["m"] = CarParts.checked(Sync.build_in(wish), Highway.class_of(id))
		"fuel", "mend", "wrench", "tape":
			# A driver's own game knows better. This is for one that nobody drives.
			if int(seats[0]) != 0 or here.distance_to(there) > Sync.CARE_REACH:
				return
			if wish == "fuel":
				state["f"] = snappedf(minf(Sync.FUEL_MAX, float(state["f"]) + Condition.CAN), 0.1)
			elif wish == "wrench":
				var extra := int(state.get("x", 0))
				state["x"] = extra & ~Sync.DAMAGE
				state.erase("t")
			elif wish == "tape":
				# One tire, the first that is flat, and with none the engine.
				var tires := int(state.get("t", 0))
				var flat := tires & 15
				if flat != 0:
					var first := flat & -flat
					state["t"] = tires & ~first | first << 4
				else:
					var extra := int(state.get("x", 0))
					var had := 100.0 - ((extra & Sync.DAMAGE) >> Sync.DAMAGE_SHIFT) / 0.07
					var held := maxf(had, minf(Condition.TAPE_MOST, had + Condition.TAPE))
					state["x"] = (extra & ~Sync.DAMAGE) | (ceili((100.0 - held) * 0.07 - 0.001) << Sync.DAMAGE_SHIFT)
			else:
				var extra := int(state.get("x", 0))
				var mended := minf(100.0, 100.0 - ((extra & Sync.DAMAGE) >> Sync.DAMAGE_SHIFT) / 0.07 + Condition.KIT)
				state["x"] = (extra & ~Sync.DAMAGE) | (ceili((100.0 - mended) * 0.07 - 0.001) << Sync.DAMAGE_SHIFT)
				if mended >= Condition.FULL:
					state.erase("t")
		_:
			return
	state["o"] = [int(seats[0]), int(seats[1])]
	row["state"] = state
	row["n"] = int(row["n"]) + 1
	if wish == "leave" and int(state["o"][0]) == 0:
		row["driver_n"] = 0
		row["runner"] = 0
	row["heard"] = Time.get_ticks_msec()
	_buggies[id] = row
	# The dashboard moves nobody. Putting riders back where the last state had them would jolt a
	# driver whose own game is already further on.
	if wish == "sit" or wish == "leave":
		_mark_riders(id)
	_link.broadcast(_buggy_packet(id, true), true)


## Somebody pulls an empty vehicle with a winch. Only where it stands changes.
func _accept_tow(rec: Dictionary, data: Dictionary) -> void:
	var id: String = data["id"] if data.get("id") is String else ""
	if not Highway.known(id) or rec.get("downed", false) or not Sync._is_number(data.get("n"), Sync.MAX_ID):
		return
	# The last word comes another way than those before it, and can overtake them.
	var heard: Dictionary = rec.get_or_add("tows", {})
	if int(data["n"]) <= int(heard.get(id, 0)):
		return
	heard[id] = int(data["n"])
	var row: Dictionary = _buggies[id]
	var state: Dictionary = (row["state"] as Dictionary).duplicate()
	for key: String in ["p", "q", "l"]:
		state[key] = data.get(key)
	var clean := Sync.checked(state)
	if clean.is_empty():
		return
	var me := int(rec["id"])
	var now := Time.get_ticks_msec()
	var there := Sync._vector(row["state"]["p"])
	var since := clampf((now - int(row["heard"])) / 1000.0, 0.0, 0.5)
	var others: bool = int(row.get("hauler", 0)) != me and now - int(row.get("hauled", -100000)) < 1000
	var shut: bool = clean["b"][1] and int(clean["k"]) != me
	if int(clean["o"][0]) != 0 or others or shut or clean["l"].length() > Sync.HAUL_FAST \
			or rec["body"].global_position.distance_to(clean["p"]) > Sync.HAUL_REACH or there.distance_to(clean["p"]) > 2.0 + Sync.HAUL_FAST * since:
		_link.send_to(rec["peer"], _buggy_packet(id, true).merged({"halt": true}), true)
		return
	for key: String in ["p", "q", "l"]:
		row["state"][key] = data[key]
	var sure: bool = data.get("sure") == true
	row["hauler"] = 0 if sure else me
	row["hauled"] = -100000 if sure else now
	row["n"] = int(row["n"]) + 1
	row["heard"] = now
	_mark_riders(id)
	_link.broadcast(_buggy_packet(id, sure), sure, rec["peer"])


func _accept_roadkill(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("downed", false):
		return
	var zombie_id := int(data.get("id", 0))
	var vehicle := String(data.get("vehicle", ""))
	var speed := float(data.get("s", 0.0))
	if not Highway.known(vehicle) or not is_finite(speed) or speed < 0.0 or speed > Highway.top_speed(vehicle) + 6.0:
		return
	if Highway.seat_of(_buggies[vehicle]["state"], int(rec["id"])) != 0:
		return
	if not _zombies.has(zombie_id):
		return
	var now := Time.get_ticks_msec()
	if now < int(_road_hit.get(zombie_id, 0)):
		return
	var zombie: CharacterBody3D = _zombies[zombie_id]
	var buggy_at := Sync._vector(_buggies[vehicle]["state"]["p"])
	var pace := maxf(speed, Sync._vector(_buggies[vehicle]["state"]["l"]).length())
	if zombie.global_position.distance_to(rec["body"].global_position) > Highway.ROAD_RANGE and zombie.global_position.distance_to(buggy_at) > Highway.ROAD_RANGE:
		return
	var blow := Highway.roadkill(pace, zombie.kind, Highway.class_of(vehicle))
	var ram := CarParts.scale(int(_buggies[vehicle]["state"].get("m", 0)), "ram")
	blow["damage"] = float(blow["damage"]) * ram
	blow["knock"] = float(blow["knock"]) * ram
	if float(blow["damage"]) <= 0.0:
		return
	_road_hit[zombie_id] = now + Highway.ROAD_COOLDOWN_MS
	zombie.hit_from = rec["body"].global_position - Vector3(0, 0, 0.1)
	zombie.hit_by = "buggy"
	zombie.rammed(Sync._vector(_buggies[vehicle]["state"]["l"]))
	if not blow["kill"] and zombie.has_method("show_hit"):
		zombie.show_hit(Zombie.Zone.BODY)
	if not blow["kill"]:
		zombie.velocity += (zombie.global_position - rec["body"].global_position).slide(Vector3.UP).normalized() * float(blow["knock"])
	_land_hit(rec, zombie_id, float(blow["damage"]), Zombie.Zone.BLAST if blow["heavy"] else Zombie.Zone.BODY)


func _leave_buggy(player_id: int) -> void:
	var id := _buggy_of(player_id)
	if id == "":
		return
	var row: Dictionary = _buggies[id]
	var seats: Array = row["state"]["o"]
	for seat in 2:
		if int(seats[seat]) == player_id:
			seats[seat] = 0
	row["state"]["o"] = [int(seats[0]), int(seats[1])]
	if int(row["runner"]) == player_id:
		row["runner"] = int(seats[0])
		row["driver_n"] = 0
	row["n"] = int(row["n"]) + 1
	_buggies[id] = row
	if _by_id.has(player_id):
		_by_id[player_id]["seat_grace"] = Time.get_ticks_msec() + Highway.SEAT_GRACE_MS
	_link.broadcast(_buggy_packet(id, true), true)


## The garage that some vehicles stood in is gone from here, so they stand on the ground now. `pad`
## is the top of its floor in world metres. A vehicle that somebody drives falls by itself.
func let_down_parked(pad: Vector3, reach: float) -> void:
	for id: String in _buggies:
		var row: Dictionary = _buggies[id]
		var at := zone.to_local(Sync._vector(row["state"]["p"]))
		if int(row["state"]["o"][0]) != 0 or at.distance_to(pad) > reach or at.y < pad.y - 0.2:
			continue
		at.y -= maxf(0.0, pad.y - Places.height_at(at.x, at.z))
		row["state"]["p"] = Sync.pack(zone.to_global(at), 0.001)
		row["n"] = int(row["n"]) + 1
		_link.broadcast(_buggy_packet(id, true), true)


func _mark_riders(id: String) -> void:
	var state: Dictionary = _buggies[id]["state"]
	var at := Sync._vector(state["p"])
	for seat in 2:
		var who := int(state["o"][seat])
		if who == 0 or not _by_id.has(who):
			continue
		var rider: Dictionary = _by_id[who]
		rider["body"].global_position = at
		rider["last_pose"] = at
		rider["seat_grace"] = Time.get_ticks_msec() + Highway.SEAT_GRACE_MS


func _rest_abandoned() -> void:
	var now := Time.get_ticks_msec()
	for id in Highway.IDS:
		var row: Dictionary = _buggies[id]
		var state: Dictionary = row["state"]
		if int(state["o"][0]) != 0 or int(state["o"][1]) != 0:
			continue
		if now - int(row["heard"]) < Highway.ABANDON_MS:
			continue
		var at := Sync._vector(state["p"])
		if at.distance_to(row["home"]) < Highway.HOME_RANGE and float(state["f"]) > 8.0:
			continue
		row["state"] = _with_lamps(Highway.parked_state(zone, id))
		row["claim"] = int(row["claim"]) + 1
		row["n"] = int(row["n"]) + 1
		row["driver_n"] = 0
		row["runner"] = 0
		row["heard"] = now
		_buggies[id] = row
		_link.broadcast(_buggy_packet(id, true), true)


func _pack_clean(clean: Dictionary) -> Dictionary:
	var flags := 0
	for i in 8:
		flags |= int(clean["b"][i]) << i
	var q: Quaternion = clean["q"]
	var packed := {
		"v": Sync.VERSION,
		"p": Sync.pack(clean["p"], 0.001),
		"q": [snappedf(q.x, 0.00001), snappedf(q.y, 0.00001), snappedf(q.z, 0.00001), snappedf(q.w, 0.00001)],
		"l": Sync.pack(clean["l"], 0.01),
		"st": clean["st"], "th": clean["th"], "g": clean["g"], "r": clean["r"],
		"e": clean["e"], "f": clean["f"], "b": flags, "k": clean["k"],
		"o": [int(clean["o"][0]), int(clean["o"][1])],
	}
	if clean.has("c"):
		packed["c"] = clean["c"]
	if clean.has("x"):
		packed["x"] = clean["x"]  # Horn, boost and high beam.
	if clean.has("t"):
		packed["t"] = clean["t"]  # Blown tyres. Older games leave it out.
	if clean.has("w"):
		packed["w"] = clean["w"]
	if clean.has("s"):
		packed["s"] = clean["s"]  # The radio station.
	if clean.has("m"):
		packed["m"] = clean["m"]  # What is bolted on.
	return packed


## Nothing here has a baked way through it, so zombies come straight on.
func broadcast_fort(data: Dictionary) -> void:
	_link.broadcast(data, true)


func send_forts(rec: Dictionary, rows: Array) -> void:
	_link.send_to(rec["peer"], {"op": "fort_all", "rows": rows}, true)


func _nav_area_for(_at: Vector3) -> Rect2:
	return Rect2()


func _process(_delta: float) -> void:
	_link.poll()
	_rest_abandoned()
