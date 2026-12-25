extends Node
## Zombie Rounds, played alone: waves, stations, armor, variants and the display.
## godot --headless --path godot res://tools/qa_zombie_rounds.tscn -- --no-signin [--map=depot]

const Rotation := preload("res://scripts/map_rotation.gd")
const Waves := preload("res://scripts/zombie_rounds_waves.gd")
const Stations := preload("res://scripts/zombie_rounds_stations.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")

var m: Node3D
var fails := 0


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Engine.max_fps = 0
	seed(11)
	var map := "depot"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map = arg.trim_prefix("--map=")
	Rotation.pending_mode = "zombies"
	Rotation.choose(map)
	_check_waves()
	m = load("res://scenes/private_match.tscn").instantiate()
	add_child(m)
	await ticks(12)
	ok("the map is " + map, m.map_id == map)
	_check_places()
	m._request_retry()
	await ticks(2)
	ok("round 1 starts with its whole wave", m.round_number == 1 and m.phase == "active" and m._line.size() == m._remaining_to_spawn, m._line)
	m._spawn_timer = 9999.0
	await _check_stations()
	await _check_plates()
	await _check_armored()
	await _check_howl()
	await _check_lurker()
	await _check_flanker()
	await _check_round_ends()
	_check_guest()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_waves() -> void:
	for number in range(1, 21):
		var count := 4 + 2 * number
		var seen := {}
		var plain := 0
		var bosses := 0
		var line: Array = Waves.roster(number, count, number % 5 == 0)
		for entry: Array in line:
			seen[entry[1]] = seen.get(entry[1], 0) + 1
			plain += int(entry[0] == Zombie.Kind.WALKER and entry[1] == Variants.PLAIN)
			bosses += int(entry[0] == Zombie.Kind.BOSS)
		var wanted := {Variants.FRESH: 1, Variants.FLANKER: 2, Variants.LURKER: 2, Variants.CRAWLER: 3, Variants.HOWLER: 3, Variants.ARMORED: 4}
		var right := line.size() == count and plain > 0 and bosses == int(number % 5 == 0)
		for variant: int in wanted:
			right = right and seen.has(variant) == (number >= wanted[variant])
		ok("round %d sends the right mix" % number, right, seen)


func _check_places() -> void:
	var sorts := {}
	var guns := []
	var home := NavigationServer3D.map_get_closest_point(m.depot.nav_map, m.player.global_position)
	var starts := 0
	for spot in m.stations.spots:
		sorts[spot["sort"]] = true
		if spot["gun"] != "":
			guns.append(spot["gun"])
		var front: Vector3 = m.stations.to_global(spot["at"] + spot["out"] * 1.7)
		var on_mesh := NavigationServer3D.map_get_closest_point(m.depot.nav_map, front)
		ok("%s %s can be walked up to" % [Stations.Sort.keys()[spot["sort"]], spot["gun"]], Vector2(on_mesh.x - front.x, on_mesh.z - front.z).length() < 0.35 and absf(on_mesh.y - front.y) < 0.6, "%.2f" % on_mesh.distance_to(front))
		ok("  and it is the one in reach there", m.stations.nearest(front) == spot)
		var path := NavigationServer3D.map_get_path(m.depot.nav_map, home, on_mesh, true)
		starts += int(not path.is_empty() and path[-1].distance_to(on_mesh) < 0.5)
		for spawn: Array in m.depot.spawns:
			ok("  clear of an entrance", (spawn[1] as Vector3).distance_to(spot["at"]) > 1.9) if (spawn[1] as Vector3).distance_to(spot["at"]) < 2.4 else null
	ok("every sort of station stands here", sorts.size() == 3 and guns.size() == 5, guns)
	ok("two racks, ammo and armor are open from the start", starts == 4, starts)


func _stand_at(sort: int, gun := "") -> void:
	for spot in m.stations.spots:
		if spot["sort"] == sort and spot["gun"] == gun:
			m.player.global_position = m.stations.to_global(spot["at"] + spot["out"] * 1.2) + Vector3.UP * 0.05
			m.player.velocity = Vector3.ZERO
	await ticks(3)


func _check_stations() -> void:
	var me: Dictionary = m._me()
	me["points"] = 500
	await _stand_at(Stations.Sort.RACK, "mpx")
	ok("a rack says what it sells", m._station_prompt("[E]") == "[E]  BUY MPX  /  1000 POINTS  /  NEED 500 MORE", m._station_prompt("[E]"))
	m._use_station()
	ok("no sale without the points", me["points"] == 500 and "mpx" not in m.player.owned_weapons)
	me["points"] = 5000
	m._use_station()
	ok("the gun is bought and drawn", me["points"] == 4000 and m.player.weapon == "mpx")
	ok("a full gun needs nothing", m._station_offer()["item"] == "", m._station_prompt("[E]"))
	m.player._ammo["mpx"]["reserve"] = 5
	m._use_station()
	ok("a rack refills its own gun", m._gun_full("mpx") and me["points"] == 4000 - Stations.refill_price("mpx"), me["points"])
	m.player.equip_weapon("glock")
	m._use_station()
	ok("a rack swaps to its gun for nothing", m.player.weapon == "mpx" and me["points"] == 3600)
	ok("nobody buys from across the arena", not m._host_buy(Net.local_id, "refill:glock") and not m._host_buy(Net.local_id, "ammo") and not m._host_buy(Net.local_id, "plates"))
	await _stand_at(Stations.Sort.AMMO)
	ok("full guns need no ammo", m._station_prompt("[E]") == "AMMO FULL")
	m.player._ammo["glock"]["reserve"] = 0
	m._use_station()
	ok("the crate refills everything", me["points"] == 3200 and m.player.owned_weapons.all(m._gun_full))


func _check_plates() -> void:
	var me: Dictionary = m._me()
	await _stand_at(Stations.Sort.ARMOR)
	m._use_station()
	ok("a vest comes with a plate", me["armor"] == 1 and me["plates"] == 30.0 and me["points"] == 2200 and m.player.health == 100.0)
	m._hurt_player(Net.local_id, 12.0)
	ok("plates take the hit", me["plates"] == 18.0 and m.player.health == 100.0)
	m._hurt_player(Net.local_id, 24.0)
	ok("what is left goes to health", me["plates"] == 0.0 and is_equal_approx(m.player.health, 94.0), m.player.health)
	m._use_station()
	ok("the stand refills the plates", me["plates"] == 30.0 and me["points"] == 1950 and me["armor"] == 1)
	m._use_station()
	m.player.health = 100.0


func _spawn(kind: int, variant: int, gap: float) -> CharacterBody3D:
	m._clear_zombies()
	m._next_zombie_id += 1
	var way: Vector3 = m.depot.to_global(Vector3.ZERO) - m.player.global_position
	way.y = 0.0
	var at := NavigationServer3D.map_get_closest_point(m.depot.nav_map, m.player.global_position + way.normalized() * gap)
	var z: CharacterBody3D = m._make_zombie(m._next_zombie_id, at + Vector3.UP * 0.05, false, kind, Variants.first_state(variant))
	z.arena_speed = 2.0
	z.player = m.player
	return z


func _check_armored() -> void:
	var z := _spawn(Zombie.Kind.WALKER, Variants.ARMORED, 6.0)
	var before: int = m._me()["points"]
	ok("the armored wear their gear", z.armor_stage[Gear.Part.VEST] == Gear.Stage.WHOLE)
	z.health = 50.0
	for i in 8:
		m._local_hit(z, 1.0, Zombie.Zone.VEST)
	await ticks(2)
	ok("a vest breaks and pays for it", z.armor_stage[Gear.Part.VEST] == Gear.Stage.GONE and m._me()["points"] == before + 80 + m.BREAK_POINTS, m._me()["points"] - before)
	ok("the display says so", m._hud._callouts.get_child_count() > 0)
	var row: int = z.pack_state()
	ok("others see the same zombie", Variants.of(row) == Variants.ARMORED and (row >> Variants.VEST_SHIFT) & 3 == Gear.Stage.GONE)


func _check_howl() -> void:
	await _stand_at(Stations.Sort.AMMO)
	var howler := _spawn(Zombie.Kind.WALKER, Variants.HOWLER, 7.0)
	m._next_zombie_id += 1
	var other: CharacterBody3D = m._make_zombie(m._next_zombie_id, howler.global_position + Vector3(1.0, 0, 0), false, Zombie.Kind.WALKER, 0)
	other.arena_speed = 0.01
	howler.arena_speed = 0.01
	var before: int = m._me()["points"]
	howler._start_howl()
	for i in 200:
		await ticks(1)
		if other.rallied():
			break
	await ticks(2)
	ok("a howl rallies the one beside it", other.rallied() and m._rally_left > 0.0)
	m._rally_left = 0.01
	m.player.health = 100.0
	for i in 30:
		await get_tree().process_frame
	ok("outlasting it pays", m._me()["points"] == before + m.RALLY_POINTS, m._me()["points"] - before)


func _check_lurker() -> void:
	m._clear_zombies()
	var found := 0
	for i in 5:
		var bed: Dictionary = m._find_hide()
		if bed.is_empty():
			continue
		found += 1
		ok("a hiding place is out of the way", bed["at"].distance_to(m.player.global_position) >= m.HIDE_FROM)
	ok("lurkers find somewhere to hide", found > 0, found)
	var z: Node3D
	for i in 8:
		# About one in eight finds nowhere to hide, and comes in by the door instead.
		m._clear_zombies()
		m._remaining_to_spawn = 1
		m._line = [[Zombie.Kind.WALKER, Variants.LURKER]]
		m._spawn_next()
		z = m._zombies.values()[0]
		if z.asleep:
			break
	ok("it lies there asleep", z.asleep)
	for i in 5:
		await get_tree().process_frame
	ok("the last of a wave gets up by itself", not z.asleep)


func _check_flanker() -> void:
	await _stand_at(Stations.Sort.AMMO)
	var z := _spawn(Zombie.Kind.WALKER, Variants.FLANKER, 12.0)
	z.arena_speed = 3.4
	z.global_position = m._entrance()
	var start: float = z.global_position.distance_to(m.player.global_position)
	var closest := start
	for i in 900:
		await ticks(1)
		closest = minf(closest, z.global_position.distance_to(m.player.global_position))
		m.player.health = 100.0
		if closest < 2.0:
			break
	ok("a flanker finds its way to the player", closest < 2.0, "%.1f from %.1f" % [closest, start])


func _check_round_ends() -> void:
	m._clear_zombies()
	m._remaining_to_spawn = 0
	var before: int = m._me()["plates"]
	m._me()["plates"] = 0.0
	for i in 3:
		await get_tree().process_frame
	ok("the round ends when nobody is left", m.phase == "intermission", before)
	m._wave_timer = 0.0
	for i in 3:
		await get_tree().process_frame
	ok("the next one refills the plates", m.round_number == 2 and m._me()["plates"] == 30.0 * m._me()["armor"])
	# Play round 4 through at speed: everyone who arrives is shot at once.
	m.round_number = 3
	m._begin_round()
	var total: int = m._remaining_to_spawn
	var kinds := {}
	var deaths: int = m.match_kills
	for i in 4000:
		m._spawn_timer = minf(m._spawn_timer, 0.0)
		m.player.health = 100.0
		await get_tree().process_frame
		for id in m._zombies.keys():
			kinds[m._zombies[id].variant] = true
			m._host_hit(Net.local_id, id, 40.0, Zombie.Zone.HEAD)
		if m.phase != "active":
			break
	ok("round 4 can be cleared", m.phase == "intermission" and m.match_kills - deaths == total, "%d of %d" % [m.match_kills - deaths, total])
	ok("with all six variants in it", kinds.size() == 7, kinds.keys())


## What a guest makes of the host's messages. No other game is needed for this.
func _check_guest() -> void:
	m._clear_zombies()
	m.is_host = false
	var mine := str(Net.local_id)
	var worn := Variants.first_state(Variants.ARMORED)
	var snapshot := {
		"t": "zr_state", "v": m.PROTOCOL, "run": m._run, "round": m.round_number + 1, "left": 2, "kills": 0,
		"phase": "active", "wait": 0, "crew": {mine: [100.0, 900, 0, 0, 0, 1, 0, 30.0]}, "doors": 0, "drums": m.depot.barrel_mask(),
		"z": [
			[7001, 3.0, 0.0, 3.0, 0.0, 1.0, 1.0, 0, worn],
			[7002, 4.0, 0.0, 3.0, 0.0, 0.0, 1.0, 0, Variants.first_state(Variants.LURKER)],
		], "dead": [],
	}
	m._apply_snapshot(snapshot)
	var armored: Node3D = m._zombies.get(7001)
	var lurker: Node3D = m._zombies.get(7002)
	ok("a guest sees the variants", armored != null and armored.variant == Variants.ARMORED and lurker != null and lurker.asleep)
	ok("a guest has their own armor", m._me()["plates"] == 30.0)
	snapshot["crew"][mine][7] = 12.0
	snapshot["z"][0][8] = worn | Gear.Stage.GONE << Variants.VEST_SHIFT | Variants.SWINGS
	snapshot["z"][1][8] = Variants.LURKER << Variants.VARIANT_SHIFT
	m._apply_snapshot(snapshot)
	ok("and sees gear break, sleepers wake and plates wear", armored.armor_stage[Gear.Part.VEST] == Gear.Stage.GONE and not lurker.asleep and m._me()["plates"] == 12.0)
