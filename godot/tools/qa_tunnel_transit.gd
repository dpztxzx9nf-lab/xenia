extends "res://tools/qa_open_world.gd"
## The pod network, played alone with the real key: a signed bay in the Vault Hub for every public
## stop, a ride both ways between it and a station under that place, and stairs from there up to
## the street. No menu, no ladders, and no player's base is ever on it. The server's side is asked
## with made-up messages.
## godot --headless --path godot res://tools/qa_tunnel_transit.tscn -- --no-signin
## Add --part=list, place, route, prompt, ride, walk, view, seats, share, late, break or server to run one part.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/tunnel_transit.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")
const Desk := preload("res://scripts/tunnel_transit/transit_desk.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Bases := preload("res://scripts/world_gen/clan_base_sites.gd")
const Bunkers := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Save := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")

const PARTS: Array[String] = ["list", "place", "route", "prompt", "ride", "walk", "view", "seats", "share", "late", "break", "server"]
const PUBLIC: Array[String] = [
	"fire_lookout", "trail_camp", "main_town", "timber_lodge", "canyon_outpost",
	"black_market", "desert_rose_motel", "red_mesa_airfield", "kelp_bay_harbor", "kelp_bay_lighthouse",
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
	ok("the world has its pod network", net != null)
	if net:
		for part in PARTS:
			if _part(part):
				await call("_check_" + part)
	if FileAccess.file_exists(Save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return which in arg.trim_prefix("--part=").split(",")
	return true


func settled(what: Callable, seconds := 25.0) -> bool:
	var began := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - began < seconds * 1000.0:
		await get_tree().physics_frame
	return what.call()


func tap(action: String) -> void:
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)
	await ticks(2)


## On the platform, before the doors of a pod.
func _stand_at(i: int, in_hub: bool, off := -0.4) -> void:
	put(Sites.bay_of(i, in_hub) * Vector3(0, 0.05, off))
	face(Sites.bay_of(i, in_hub).basis.z)
	await ticks(8)


func _walk_to(goal: Vector3, near := 0.5) -> bool:
	Input.action_press("move_forward")
	for i in 900:
		var gap := goal - here()
		gap.y = 0.0
		if gap.length() < near:
			break
		face(gap)
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await ticks(8)
	return Vector2(goal.x - here().x, goal.z - here().z).length() < near + 0.8


func _check_list() -> void:
	ok("there are ten public stops and the hub", Sites.count() == PUBLIC.size() and Sites.ids().size() == PUBLIC.size() + 1 and Sites.ids()[0] == "vault_hub", Sites.ids())
	for id in PUBLIC:
		ok("%s has a bay and a station" % id, Sites.by_id(id) >= 0 and net.hub_bays.size() == PUBLIC.size() and net.bays.size() == PUBLIC.size())
	for place: StringName in Places.PLACES:
		ok("the landmark %s has a stop" % place, Sites.at_place(place) >= 0)
	ok("so has the Black Market", Sites.Vaults.STATIONS[Sites.by_id("black_market")].get("market", false))
	ok("no stop is anybody's base", not Sites.lists_a_base())
	for site in Bases.SITES:
		ok("%s is not on the network" % site["name"], Sites.by_id(String(site["id"])) < 0)
	ok("names from before still lead somewhere", Sites.FORMER.values().all(func(id: String) -> bool: return Sites.by_id(id) >= 0))
	ok("the ladders are gone", p.vaults.get("hatches") == null and not FileAccess.file_exists("res://scripts/world_gen/tunnel_vaults/vault_hatch.gd"))
	ok("and the menu with them", net.get("board_open") == null and not net.has_method("ui_open"))


func _check_place() -> void:
	# Where a player had built before the station came, right behind the old stairs.
	var camp := Places.stand([&"camp", -28.0, 0.0])
	ok("the Trail Camp stairs are clear of the west side of the camp", Sites.stairs_near(camp, 45.0) < 0)
	for i in Sites.count():
		var titled := Sites.name_of(i)
		var frame := Sites.frame_of(i)
		var low := INF
		var high := -INF
		for x: float in [-3.0, 0.0, 3.0]:
			for z: float in [-3.5, 0.0, 4.0, 7.0]:
				var at := frame * Vector3(x, 0, z)
				low = minf(low, Places.height_at(at.x, at.z))
				high = maxf(high, Places.height_at(at.x, at.z))
		ok("%s: the way in stands on level ground" % titled, high - low < 0.3, high - low)
		var street := Sites.street_of(i)
		ok("%s: off the road" % titled, Places.field().roads.gap_at(street.x, street.z) > 3.0)
		ok("%s: no pack waits at the stairs" % titled, Places.packs().all(func(pack: Array) -> bool: return Vector2(pack[0] - street.x, pack[2] - street.z).length() > 20.0))
		ok("%s: outside every clan yard" % titled, p.clan_bases.base_at(street) < 0)
		var yards := INF
		for site in Bases.SITES:
			var yard := Places.stand([site["pad"], site["at"].x, site["at"].y])
			yards = minf(yards, Vector2(yard.x - street.x, yard.z - street.z).length() - Bases.HALF.length())
		ok("%s: well away from every clan yard" % titled, yards > 12.0, yards)
		var refused := true
		for off: Vector3 in [Vector3.ZERO, Vector3(0, 0, -14), Vector3(0, 0, 20), Vector3(16, 0, 3), Vector3(-16, 0, 3), Vector3(18, 0, 18)]:
			var core := frame * off
			core.y = Places.height_at(core.x, core.z)
			refused = refused and not p.player_bases.valid_surface(core)["ok"]
		ok("%s: nobody can plant a base over its stairs" % titled, refused)
		if Sites.is_landmark(i):
			var pad := Places.stand([Vaults.STATIONS[i]["pad"], 0.0, 0.0])
			ok("%s: right beneath its place" % titled, Vector2(street.x - pad.x, street.z - pad.z).length() < 60.0)
		var covered := true
		var clear := true
		for z in range(13, int(Sites.HALL.end.y + Sites.TUNNEL), 3):
			for x: float in [-4.0, 0.0, 4.0]:
				if z > Sites.HALL.end.y and x != 0.0:
					continue
				var at := frame * Vector3(x, -Sites.DEPTH + 1.0, z)
				covered = covered and Places.height_at(at.x, at.z) > at.y + 3.0
				clear = clear and not Drains.inside(at) and Bunkers.inside(at) < 0 and not Vaults.inside(at)
		ok("%s: the ground is over all of it" % titled, covered)
		ok("%s: clear of every other tunnel" % titled, clear)


## The tunnels are really there to be driven through: from bay to bay with no gap, under the land the
## whole way, and through nothing else that lies down there.
func _check_route() -> void:
	for i in Sites.count():
		var titled := Sites.name_of(i)
		var long := Route.length_of(i)
		var crow := Vaults.distance_of(i)
		ok("%s: the line is as long as the way there" % titled, long > crow * 0.9 and long < crow * 1.5 + 400.0, [long, crow])
		ok("%s: a short ride" % titled, Route.time_of(i) > 6.0 and Route.time_of(i) < 13.0, Route.time_of(i))
		for out: bool in [true, false]:
			var from := Sites.docked(i, out)
			var to := Sites.docked(i, not out)
			var first := Route.at(i, out, 0.0)
			var last := Route.at(i, out, long)
			ok("%s, %s: from bay to bay" % [titled, "out" if out else "back"], first.origin.distance_to(from.origin) < 0.05 and last.origin.distance_to(to.origin) < 0.05 and first.basis.z.dot(from.basis.z) > 0.999 and last.basis.z.dot(to.basis.z) > 0.999, [first.origin - from.origin, last.origin - to.origin])
			var least := INF
			var through := []
			var gap := 0.0
			var bend := 0.0
			var before := first
			var metres := 4.0
			while metres <= long:
				var here_now := Route.at(i, out, metres)
				gap = maxf(gap, absf(here_now.origin.distance_to(before.origin) - 4.0))
				bend = maxf(bend, here_now.basis.z.angle_to(before.basis.z))
				before = here_now
				var mid := here_now.origin + Vector3.UP * Sites.TUBE_RISE
				var end := metres if out else long - metres  # From the hub.
				if end > 90.0 and end < long - 20.0:
					least = minf(least, Places.height_at(mid.x, mid.z) - mid.y)
				var near := Sites.inside(here_now.origin + Vector3.UP * 0.5)
				if Drains.inside(mid) or Bunkers.inside(mid) >= 0 or near >= 0 and near != i or end > 90.0 and Vaults.inside(mid):
					through.append(snappedf(metres, 1.0))
				metres += 4.0
			ok("%s, %s: no gap and no kink" % [titled, "out" if out else "back"], gap < 0.55 and bend < 0.12, [gap, bend])
			ok("%s, %s: under the land all the way" % [titled, "out" if out else "back"], least > Sites.TUBE + 0.3, least)
			ok("%s, %s: through nothing else" % [titled, "out" if out else "back"], through.is_empty(), through.slice(0, 8))
		var fastest := 0.0
		var backward := false
		var was := 0.0
		for step in 400:
			var now := Route.gone(i, Route.time_of(i) * (step + 1) / 400.0)
			backward = backward or now < was
			fastest = maxf(fastest, (now - was) / (Route.time_of(i) / 400.0))
			was = now
		ok("%s: speeds up, runs and slows down" % titled, not backward and absf(was - long) < 0.05 and absf(fastest - Route.top_speed(i)) < Route.top_speed(i) * 0.05, [fastest, Route.top_speed(i)])


func _check_prompt() -> void:
	for i in Sites.count():
		await _stand_at(i, true)
		ok("bay %02d offers %s and nothing else" % [i + 1, Sites.name_of(i)], net.offered() == "[E] Board Pod: Ride to %s" % Sites.name_of(i), net.offered())
		put(Sites.bay_of(i, true) * Vector3(0, 0.05, -5.0))
		await ticks(6)
		ok("bay %02d: only from close by" % (i + 1), net.offered() == "", net.offered())


# One stop for each way that a station can be turned, and the Black Market.
func _check_ride() -> void:
	var gun: String = p.player.weapon
	for id: String in ["main_town", "black_market", "red_mesa_airfield", "fire_lookout"]:
		var i := Sites.by_id(id)
		var titled := Sites.name_of(i)
		await _stand_at(i, true)
		await tap("interact")
		ok("%s: one press and they are on their way" % titled, net.busy and not Boot.map_open)
		ok("%s: they are seen in the pod" % titled, p.player.visible and p.player.traversal == net)
		var pod: Node3D = net.hub_bays[i]["pod"]
		var other: Node3D = net.bays[i]["pod"]
		ok("%s: the pod goes down its tunnel" % titled, await settled(func() -> bool: return net.leg == Transit.Leg.RIDING and (Sites.bay_of(i, true).affine_inverse() * pod.position).z > 12.0))
		ok("%s: while the other one sets out from the station" % titled, other.position.distance_to(Sites.docked(i, false).origin) > 6.0)
		# The whole way, with nothing left out.
		var furthest := 0.0
		var apart := 0.0
		var was := here()
		while net.leg == Transit.Leg.RIDING:
			await get_tree().physics_frame
			furthest = maxf(furthest, here().distance_to(was))
			was = here()
			apart = maxf(apart, was.distance_to(pod.position))
		ok("%s: and takes them along" % titled, apart < 1.2, apart)
		ok("%s: all the way, with no skip" % titled, furthest < Route.top_speed(i) / Engine.physics_ticks_per_second * 1.6, [furthest, Route.top_speed(i)])
		ok("%s: it gets there" % titled, await settled(func() -> bool: return not net.busy))
		ok("%s: it is the same pod that stands there now" % titled, net.bays[i]["pod"] == pod and net.hub_bays[i]["pod"] == other)
		ok("%s: they stand in the pod, at the station" % titled, here().distance_to(Sites.arrival_of(i, false)) < 0.3 and Sites.inside(here()) == i and p.player.is_on_floor(), here() - Sites.arrival_of(i, false))
		ok("%s: its doors are open" % titled, net.bays[i]["pod"].is_open(false))
		await ticks(4)
		ok("%s: the key does not send them straight back" % titled, net.offered() == "", net.offered())
		ok("%s: they can walk out of it" % titled, await _walk_to(Sites.bay_of(i, false) * Vector3(0, 0, -1.2)))
		ok("%s: and the pod now offers the way back" % titled, net.offered() == "[E] Board Pod: Ride to Vault Hub", net.offered())
		await tap("interact")
		ok("%s: which brings them to its bay in the hub" % titled, await settled(func() -> bool: return net.busy, 1.0) and await settled(func() -> bool: return not net.busy) and Vaults.inside(here()) and here().distance_to(Sites.arrival_of(i, true)) < 0.3, here() - Sites.arrival_of(i, true))
	ok("the same person with the same gun", p.player.weapon == gun, p.player.weapon)


## What is solid in and round the way down that is not the station's own.
func _strangers(i: int) -> Array:
	var block := BoxShape3D.new()
	block.size = Vector3(4.4, 2.6, 8.6)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = block
	ask.collision_mask = 1
	ask.transform = p.zone.global_transform * Sites.frame_of(i) * Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 2.2))
	return p.get_world_3d().direct_space_state.intersect_shape(ask, 16).map(func(hit: Dictionary) -> Node: return hit["collider"]).filter(func(body: Node) -> bool: return not net.is_ancestor_of(body) and body != p.player and not String(body.name).contains("Ground"))


func _check_walk() -> void:
	for i in Sites.count():
		var titled := Sites.name_of(i)
		var frame := Sites.frame_of(i)
		await _stand_at(i, false, -1.5)
		ok("%s: a floor under the platform" % titled, p.player.is_on_floor() and absf(here().y - frame.origin.y + Sites.DEPTH) < 0.15, here().y - frame.origin.y)
		ok("%s: nothing of the place stands in its stairs or its house" % titled, _strangers(i).is_empty(), _strangers(i))
		await _walk_to(frame * Vector3(0, -Sites.DEPTH, 13.6))
		var up := await _walk_to(Sites.street_of(i))
		clear_all()
		ok("%s: the stairs lead up to the street" % titled, up and absf(here().y - Sites.street_of(i).y) < 0.4 and Sites.inside(here()) < 0 and p.player.is_on_floor(), here() - Sites.street_of(i))
		await _walk_to(frame * Vector3(0, 0, 0.4))
		var down := await _walk_to(frame * Vector3(0, -Sites.DEPTH, 14.0))
		ok("%s: and down again" % titled, down and Sites.inside(here()) == i and absf(here().y - frame.origin.y + Sites.DEPTH) < 0.2, here() - frame.origin)
		# Into every wall at a sprint.
		var held := true
		for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3(1, 0, 1).normalized(), Vector3(-1, 0, 1).normalized()]:
			put(frame * Vector3(0, -Sites.DEPTH + 0.05, 17.0))
			await ticks(3)
			face(frame.basis * way)
			Input.action_press("move_forward")
			Input.action_press("sprint")
			await ticks(80)
			Input.action_release("sprint")
			Input.action_release("move_forward")
			var at := Sites.into(i, here())
			held = held and Sites.HALL.grow(0.1).has_point(Vector2(at.x, at.z)) and absf(at.y + Sites.DEPTH) < 0.3
		ok("%s: its walls hold" % titled, held, Sites.into(i, here()))


## Both views last the whole way, and the camera never leaves the pod.
func _check_view() -> void:
	var i := Sites.by_id("main_town")
	var rig: Node3D = p.player.camera_rig
	for eyes: bool in [false, true]:
		await _stand_at(i, true)
		rig.set_first_person(eyes)
		await ticks(20)
		await tap("interact")
		var seen := true
		var worst := 0.0
		var jump := 0.0
		var off := Vector3.INF
		while net.busy:
			await get_tree().create_timer(0.0).timeout  # Once the camera has had its turn.
			if net.under_way():
				seen = seen and rig.first_person == eyes and p.get_viewport().get_camera_3d() == rig.camera
				worst = maxf(worst, rig.camera.global_position.distance_to(p.player.global_position))
				var now: Vector3 = rig.camera.global_position - p.player.global_position
				if off.is_finite():
					jump = maxf(jump, now.distance_to(off))
				off = now
		ok("%s person: the ride is seen from there all the way" % ("first" if eyes else "third"), seen)
		ok("and the camera keeps up", worst < 5.0, worst)
		ok("without a jump", jump < 0.6, jump)
	rig.set_first_person(false)
	await _stand_at(i, true)
	Input.action_press("move_back")
	await tap("interact")
	await ticks(30)
	await tap("jump")
	Input.action_release("move_back")
	ok("nobody jumps or walks out on the way", await settled(func() -> bool: return not net.busy) and Sites.inside(here()) == i, here())


## Friends who come in together each get their own place.
func _check_seats() -> void:
	for i in Sites.count():
		for in_hub: bool in [true, false]:
			var stood: Array[Vector3] = []
			for k in Sites.SEATS.size():
				stood.append(Sites.arrival_of(i, in_hub, Sites.free_seat(i, in_hub, stood)))
			var least := INF
			for a in stood.size():
				for b in a:
					least = minf(least, stood[a].distance_to(stood[b]))
			ok("%s, %s: a full group has room" % [Sites.name_of(i), "hub" if in_hub else "station"], least > Sites.SEAT_ROOM - 0.01, least)


## Whoever stands on the platform gets into the same pod, and both ends leave together. The desk
## alone, with made-up people.
func _check_share() -> void:
	var i := Sites.by_id("trail_camp")
	var desk := Desk.new()
	var door := Sites.bay_of(i, true) * Vector3(0, 0.05, -0.4)
	var late := Sites.bay_of(i, true) * Vector3(1.0, 0.05, -4.0)
	var far := Sites.bay_of(i, false) * Vector3(0, 0.05, -0.4)
	var people := {1: door, 2: late, 3: far}
	ok("the first one boards", desk.ask(1, i, true, door) and desk.ride_of(1)["seat"] == 0)
	ok("nobody boards twice, or from out of reach", not desk.ask(1, i, true, door) and not desk.ask(4, i, true, far) and not desk.ask(4, i + 1, true, door))
	for step in 90:
		desk.tick(1.0 / 60.0, people)
	ok("the doors wait for a friend on the platform", desk.runs[i]["phase"] == Desk.Phase.BOARDING)
	ok("who gets a place of their own", desk.ask(2, i, true, late) or desk.ask(2, i, true, door), desk.runs)
	ok("somebody at the other end boards there", desk.ask(3, i, false, far))
	for step in 60:
		desk.tick(1.0 / 60.0, people)
	ok("then they all leave", desk.runs[i]["phase"] == Desk.Phase.RUN and desk.runs[i]["hub"].size() == 2 and desk.runs[i]["stop"].size() == 1, desk.runs)
	ok("nobody boards a pod that has left", not desk.ask(4, i, true, door))
	ok("each in their own place", desk.spot_of(1).distance_to(desk.spot_of(2)) > Sites.SEAT_ROOM - 0.01, [desk.spot_of(1), desk.spot_of(2)])
	var read := Desk.read(JSON.parse_string(JSON.stringify(desk.pack())))
	ok("others are told the same", read[i]["hub"] == desk.runs[i]["hub"] and read[i]["stop"] == desk.runs[i]["stop"] and read[i]["phase"] == Desk.Phase.RUN, read)
	for bad: Variant in [null, 3, [3], [[99, 1, 0.0, [], []]], [[0, 7, 0.0, [], []]], [[0, 1, "x", [], []]], [[0, 1, 0.0, {}, []]]]:
		ok("nonsense is left out: %s" % str(bad), Desk.read(bad).is_empty())
	var came: Array[Array] = []
	for step in 1200:
		came.append_array(desk.tick(1.0 / 60.0, {}))
	ok("they come out at the other ends", came.size() == 3 and came.all(func(row: Array) -> bool: return row[1] == i and row[2] == (row[0] == 3)), came)
	ok("and the pods can go again", desk.runs.is_empty() and desk.ask(1, i, true, door))
	for step in 400:
		desk.tick(1.0 / 60.0, {1: door, 2: late})
	ok("it does not wait for ever", desk.runs[i]["phase"] == Desk.Phase.RUN and desk.runs[i]["hub"].size() == 1)


## The ground at the other end is slow, and somebody there sends the pod off again meanwhile.
func _check_late() -> void:
	var i := Sites.by_id("trail_camp")
	await _stand_at(i, true)
	await tap("interact")
	await settled(func() -> bool: return net.leg == Transit.Leg.RIDING)
	await settled(func() -> bool: return net.runs.is_empty() or net.runs[i]["age"] > Desk.whole(i) - 0.1)
	while net.leg == Transit.Leg.RIDING:
		await get_tree().physics_frame
	ok("they wait for the ground", net.leg == Transit.Leg.WAITING)
	net.desk.runs[i] = {"phase": Desk.Phase.RUN, "age": 0.0, "ready": 0.0, "hub": {}, "stop": {Net.local_id: 0}}
	var strayed := 0.0
	for step in 90:
		await get_tree().physics_frame
		strayed = maxf(strayed, here().distance_to(Sites.arrival_of(i, false)))
	ok("whoever has arrived stays there when the pod leaves again", strayed < 1.0 and Sites.inside(here()) == i, [strayed, here()])
	await settled(func() -> bool: return net.runs.is_empty() and not net.busy)
	# Whoever is still standing in the pod when somebody else sends it off goes along.
	await _stand_at(i, false, Sites.POD)
	net._just_in = true
	net.desk.runs[i] = {"phase": Desk.Phase.RUN, "age": 0.0, "ready": 0.0, "hub": {}, "stop": {Net.local_id: 0}}
	ok("and whoever stays inside rides back", await settled(func() -> bool: return net.busy, 1.0) and await settled(func() -> bool: return not net.busy) and Vaults.inside(here()), here())


func _check_break() -> void:
	var i := Sites.by_id("trail_camp")
	await _stand_at(i, true)
	await tap("interact")
	await settled(func() -> bool: return net.leg == Transit.Leg.RIDING)
	await ticks(30)
	p.player.take_damage(500)
	await ticks(6)
	ok("whoever goes down under way is let go of", not net.busy and p.player.traversal == null)
	ok("and lies where the pod was going", Sites.inside(here()) == i, here())
	ok("the pods go on and come in", await settled(func() -> bool: return net.runs.is_empty()) and [true, false].all(func(in_hub: bool) -> bool: return (net.hub_bays if in_hub else net.bays)[i]["pod"].position.distance_to(Sites.docked(i, in_hub).origin) < 0.01))
	await settled(func() -> bool: return not p.player.dying)
	await ticks(20)
	await _stand_at(i, true)
	await tap("interact")
	ok("and the next ride works", await settled(func() -> bool: return net.busy, 1.0) and await settled(func() -> bool: return not net.busy) and Sites.inside(here()) == i)


# As the dedicated server uses it, with a stand-in for its link.
class FakeLink:
	var sent: Array[Dictionary] = []
	func send_to(_peer: Variant, data: Dictionary, _reliable: bool) -> void:
		sent.append(data)


class FakeServer extends Node:
	var _link := FakeLink.new()
	var _players := {}
	func _rider_seat(_id: int) -> int:
		return -1


func _check_server() -> void:
	var server := FakeServer.new()
	add_child(server)
	var theirs := Transit.serve(server, p.zone)
	if theirs.get_parent() == null:
		server.add_child(theirs)
	var body := Node3D.new()
	server.add_child(body)
	var rec := {"id": 5, "body": body, "peer": null, "slot": 2, "downed": false}
	var is_at := func(at: Vector3) -> bool: return p.zone.to_local(body.global_position).distance_to(at) < 0.1
	body.global_position = p.zone.to_global(town(0, 0))
	for to: String in ["vault_hub", "fire_lookout"]:
		theirs.handle(rec, {"to": to})
	ok("nobody boards in the middle of the street", server._link.sent.size() == 0 or server._link.sent.all(func(data: Dictionary) -> bool: return data.get("ok", true) == false) , server._link.sent)
	server._link.sent.clear()
	body.global_position = p.zone.to_global(Sites.bay_of(3, true) * Vector3(0, 0, -0.5))
	theirs.handle(rec, {"to": "timber_lodge"})
	ok("a bay leads to its station", is_at.call(Sites.arrival_of(3, false)), p.zone.to_local(body.global_position))
	theirs.handle(rec, {"to": "main_town"})
	ok("a station leads nowhere but the hub", is_at.call(Sites.arrival_of(3, false)))
	theirs.handle(rec, {"to": "vault_hub"})
	ok("and back there", is_at.call(Sites.arrival_of(3, true)))
	var before := body.global_position
	for bad: Dictionary in [{}, {"to": 4}, {"to": "clan_base_1"}, {"to": ""}, {"to": null}]:
		theirs.handle(rec, bad)
	ok("nonsense is ignored", body.global_position == before)
	rec["downed"] = true
	theirs.handle(rec, {"to": "timber_lodge"})
	ok("and so is somebody on the ground", body.global_position == before)
	server.queue_free()
