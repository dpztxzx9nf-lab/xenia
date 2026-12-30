extends "res://tools/qa_open_world.gd"
## The pod network, played alone with the real key: a signed bay in the Vault Hub for every public
## stop, a ride both ways between it and a station under that place, and stairs from there up to
## the street. No menu, no ladders, and no player's base is ever on it. The server's side is asked
## with made-up messages.
## godot --headless --path godot res://tools/qa_tunnel_transit.tscn -- --no-signin
## Add --part=list, place, route, lining, prompt, ride, walk, view, cabin, seats, share, mix, chaos, full, late, break or server to run one part.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/tunnel_transit.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")
const Cabin := preload("res://scripts/tunnel_transit/transit_cabin.gd")
const Desk := preload("res://scripts/tunnel_transit/transit_desk.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Bases := preload("res://scripts/world_gen/clan_base_sites.gd")
const Bunkers := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Save := preload("res://scripts/world_gen/tunnel_vaults/vault_save.gd")

const PARTS: Array[String] = ["list", "place", "route", "lining", "prompt", "ride", "walk", "view", "cabin", "seats", "share", "mix", "chaos", "full", "late", "break", "server"]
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
	await turn_to(net._zone.global_transform * Sites.bay_of(i, in_hub) * net.DOORS.get_center())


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
		ok("%s: the line is as long as the way there" % titled, long > crow * 0.9 and long < crow * 1.5 + 1100.0, [long, crow])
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


## Its walls show from within, whichever way the pod goes.
func _check_lining() -> void:
	for away: bool in [true, false]:
		var tunnel := preload("res://scripts/tunnel_transit/transit_ride.gd").new()
		add_child(tunnel)
		tunnel.lay(Sites.by_id("main_town"), away, Color.WHITE)
		var data: Array = (tunnel._pieces[0].get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)
		var spots: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var hidden := 0
		for k in range(0, order.size(), 3):
			var shown := (spots[order[k + 2]] - spots[order[k]]).cross(spots[order[k + 1]] - spots[order[k]])
			hidden += int(shown.dot(data[Mesh.ARRAY_NORMAL][order[k]]) < 0.0)
		ok("the tunnel %s the hub shows its walls from within" % ("from" if away else "to"), hidden == 0, "%d of %d turned away" % [hidden, order.size() / 3])
		tunnel.free()


func _check_prompt() -> void:
	await _stand_at(Sites.by_id("main_town"), true)
	await ticks(60)
	ok("no land hangs into the hub", not net._zone.terrain.visible)
	put(Places.arrival(0) + Vector3.UP * 0.1)
	await ticks(60)
	ok("and it is there outside", net._zone.terrain.visible)
	for i in Sites.count():
		await _stand_at(i, true)
		await look_for("[E] Board Pod: Ride to %s")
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
		ok("%s: and takes them along" % titled, apart < 2.8, apart)
		ok("%s: all the way, with no skip" % titled, furthest < Route.top_speed(i) / Engine.physics_ticks_per_second * 1.6, [furthest, Route.top_speed(i)])
		ok("%s: it gets there" % titled, await settled(func() -> bool: return not net.busy))
		ok("%s: it is the same pod that stands there now" % titled, net.bays[i]["pod"] == pod and net.hub_bays[i]["pod"] == other)
		ok("%s: they stand in the pod, at the station" % titled, Sites.in_pod(i, false, here()) and Sites.inside(here()) == i and p.player.is_on_floor(), here() - Sites.arrival_of(i, false))
		ok("%s: its doors are open" % titled, net.bays[i]["pod"].is_open(false))
		await ticks(4)
		ok("%s: the key does not send them straight back" % titled, net.offered() == "", net.offered())
		ok("%s: they can walk out of it" % titled, await _walk_to(Sites.bay_of(i, false) * Vector3(0, 0, -1.2)))
		await look_for("[E] Board Pod: Ride to Vault Hub")
		ok("%s: and the pod now offers the way back" % titled, net.offered() == "[E] Board Pod: Ride to Vault Hub", net.offered())
		await tap("interact")
		ok("%s: which brings them to its bay in the hub" % titled, await settled(func() -> bool: return net.busy, 1.0) and await settled(func() -> bool: return not net.busy) and Sites.in_pod(i, true, here()), here() - Sites.arrival_of(i, true))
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


func _at() -> Vector2:
	return net._cabin.spot if net._cabin else Vector2.INF


## The view against the pod: the way it looks and which way is up.
func _view_in(pod: Node3D) -> Basis:
	return pod.global_basis.orthonormalized().inverse() * p.player.camera_rig.camera.global_basis


## They walk about in the pod on the way, are stopped by what is in it, and sit down.
func _check_cabin() -> void:
	var i := Sites.by_id("main_town")
	var rig: Node3D = p.player.camera_rig
	await _stand_at(i, true)
	await ticks(60)  # The camera comes after them from the ride before.
	await _stand_at(i, true)
	var looks: float = rig.yaw
	await tap("interact")
	ok("the view is their own while they step in", absf(angle_difference(rig.yaw, looks)) < 0.01, rig.yaw - looks)
	ok("they have their own feet again within a second", await settled(func() -> bool: return net._cabin != null, 1.0))
	ok("the pod leaves", await settled(func() -> bool: return net.leg == Transit.Leg.RIDING, 4.0))
	var pod: Node3D = net._ridden
	# Nothing but the pod turns the view, and in there it stands still.
	var before := _view_in(pod)
	var strayed := 0.0
	var stood := _at()
	for step in 60:
		await get_tree().physics_frame
		await get_tree().process_frame
		strayed = maxf(strayed, before.get_rotation_quaternion().angle_to(_view_in(pod).get_rotation_quaternion()))
	ok("in the pod the view stands still", strayed < 0.01, strayed)
	ok("and so does whoever does nothing", _at().distance_to(stood) < 0.02, _at() - stood)
	ok("on its floor", absf((pod.global_transform.affine_inverse() * p.player.global_position).y - Cabin.FLOOR) < 0.01 and p.player.global_basis.y.dot(pod.global_basis.y) > 0.9999)
	# Up and down it, and into every side.
	var furthest := Rect2(_at(), Vector2.ZERO)
	var most := 0.0
	var clear := true
	for way: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(1, -1), Vector2(-1, 0), Vector2(-1, -1)]:
		var ahead: Vector3 = pod.global_basis * Vector3(way.x, 0, way.y)
		rig.yaw = rig._heading.signed_angle_to(ahead.slide(rig._up).normalized(), rig._up)
		Input.action_press("move_forward")
		for step in 45:
			await get_tree().physics_frame
			most = maxf(most, p.player.net_speed)
			furthest = furthest.expand(_at())
			clear = clear and _at().distance_to(Cabin.room_at(_at())) < 0.01
		Input.action_release("move_forward")
	ok("they walk about while it drives", net.leg == Transit.Leg.RIDING and most > Cabin.PACE * 0.95 and most < Cabin.BRISK and furthest.size.y > 1.2, [net.leg, most, furthest])
	ok("and never into the benches or the walls", clear and absf(furthest.position.x) <= Cabin.WALL and furthest.end.y <= Cabin.END + 0.01, furthest)
	ok("the others are told where", p.player.net_state().get("cab", []) == net._cabin.pack() and Cabin.read(net._cabin.pack())["spot"].distance_to(_at()) < 0.01)
	await settled(func() -> bool: return not net.busy)
	ok("they come out where they had walked to", not net.busy and Sites.in_pod(i, false, here()) and p.player.humanoid.carrier == null and rig.floor_up == Vector3.ZERO and rig._up.is_equal_approx(Vector3.UP), here())
	# Down on a bench, in both views.
	for eyes: bool in [false, true]:
		rig.set_first_person(eyes)
		var titled := "in first person" if eyes else "in third person"
		var from_hub := eyes
		if eyes:
			await _stand_at(i, true)
		else:
			await _walk_to(Sites.bay_of(i, false) * Vector3(0, 0, -1.2))
			await _stand_at(i, false)
		await tap("interact")
		await settled(func() -> bool: return net.leg == Transit.Leg.RIDING, 4.0)
		pod = net._ridden
		var k := 4 if from_hub else 7
		await turn_to(pod.global_transform * Cabin.seat_box(k).get_center())
		await look_for("[E] Sit Down")
		ok("%s: a bench offers a place" % titled, net.offered() == "[E] Sit Down", net.offered())
		await tap("interact")
		ok("%s: they sit down on it" % titled, await settled(func() -> bool: return net._cabin and net._cabin.sit == Cabin.Sit.SITS, 4.0), [net.leg, _at()])
		await ticks(12)
		var body: Node3D = p.player.humanoid
		var hips: Vector3 = Transform3D(Basis(Vector3.UP, net._cabin.yaw), Cabin.place(_at())) * body.to_local(body._bone_pos("pelvis"))
		ok("%s: with the hips over the seat" % titled, Cabin.seat_box(k).grow(0.12).has_point(hips), hips)
		var eye: Vector3 = pod.get_global_transform_interpolated().affine_inverse() * rig.camera.get_global_transform_interpolated().origin
		if eyes:
			ok("%s: the eyes are lower" % titled, eye.y > 1.05 and eye.y < 1.35, eye)
		else:
			ok("%s: the camera stays in the pod" % titled, Sites.Vaults != null and net.Pod.VIEW.grow(0.08).has_point(eye), eye)
		ok("%s: the others see it" % titled, int(p.player.net_state().get("cab", [0, 0, 0, 0])[3]) == Cabin.Sit.SITS)
		if eyes:
			Input.action_press("move_back")
			ok("%s: walking on gets them up" % titled, await settled(func() -> bool: return net._cabin.sit == Cabin.Sit.NO, 2.0))
			Input.action_release("move_back")
		var up := await settled(func() -> bool: return not net.busy)
		ok("%s: they are on their feet when it has come in" % titled, up and body.pose_clip == "" and p.player.is_on_floor() and Sites.in_pod(i, not from_hub, here()), [body.pose_clip, here()])
	rig.set_first_person(false)
	# In, and straight out again through the open doors.
	await _stand_at(i, false)
	await tap("interact")
	net.desk.runs[i]["ready"] = 4.0
	await settled(func() -> bool: return net._cabin != null, 1.0)
	face(-Sites.bay_of(i, false).basis.z)
	Input.action_press("move_forward")
	ok("whoever walks out again is not taken along", await settled(func() -> bool: return not net.busy, 3.0) and not Sites.on_track(i, false, here()), here())
	Input.action_release("move_forward")
	# Somebody stands in the middle of the aisle.
	var one := Cabin.new()
	one.spot = Vector2(0, -2)
	var close := INF
	for step in 200:
		one.tick(1.0 / 60.0, Vector2(0, 1), false, [Vector2(0.02, 0.3)] as Array[Vector2])
		close = minf(close, one.spot.distance_to(Vector2(0.02, 0.3)))
	ok("two people squeeze past each other", one.spot.y > 2.0 and close > 0.12, [one.spot, close])
	# What others might send.
	for bad: Variant in [null, 3, [], [1, 2, 3], ["a", 0, 0, 0], [0, 0, 0, 9], [NAN, 0, 0, 0]]:
		ok("nonsense about a place in it is ignored: %s" % str(bad), Cabin.read(bad).is_empty())
	ok("nobody is put outside of it", absf(Cabin.read([99, -99, 0, 0])["spot"].x) < Cabin.WALL and absf(Cabin.read([99, -99, 0, 2])["spot"].y) <= Cabin.END)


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


func _spin(desk: Desk, seconds: float, people: Dictionary) -> Array[Array]:
	var came: Array[Array] = []
	for step in roundi(seconds * 60.0):
		came.append_array(desk.tick(1.0 / 60.0, people))
	return came


## Everybody at once, in every order. The desk alone, with made-up people.
func _check_mix() -> void:
	for id: String in ["main_town", "trail_camp"]:
		var i := Sites.by_id(id)
		var hub := Sites.bay_of(i, true)
		var there := Sites.bay_of(i, false)
		var door := Vector3(0, 0.05, -0.4)
		var gone := func(desk: Desk) -> bool: return desk.runs.has(i) and desk.runs[i]["phase"] == Desk.Phase.RUN
		var desk := Desk.new()
		# Alone, with nobody at either end.
		desk.ask(1, i, true, hub * door)
		_spin(desk, 0.8, {1: hub * door})
		ok("%s: whoever is alone leaves at once" % id, gone.call(desk))
		# One at each end, in the same moment.
		desk = Desk.new()
		ok("%s: both ends board at once" % id, desk.ask(1, i, true, hub * door) and desk.ask(2, i, false, there * door))
		_spin(desk, 0.8, {1: hub * door, 2: there * door})
		ok("%s: and both leave at once" % id, gone.call(desk) and desk.runs[i]["hub"].has(1) and desk.runs[i]["stop"].has(2))
		var near := INF
		for step in 100:
			near = minf(near, Desk.seat_at(i, true, Desk.whole(i) * step / 100.0, 0).distance_to(Desk.seat_at(i, false, Desk.whole(i) * step / 100.0, 0)))
		ok("%s: and never meet on the way" % id, near > Sites.TUBE * 2.0, near)
		# One at the doors of the other end, who has not pressed anything yet.
		desk = Desk.new()
		desk.ask(1, i, true, hub * door)
		_spin(desk, 2.0, {1: hub * door, 2: there * door})
		ok("%s: it waits for somebody at the doors of the other end" % id, not gone.call(desk) and desk.ask(2, i, false, there * door))
		_spin(desk, 0.8, {1: hub * door, 2: there * door})
		ok("%s: until they are in" % id, gone.call(desk) and desk.runs[i]["stop"].has(2))
		desk = Desk.new()
		desk.ask(1, i, true, hub * door)
		_spin(desk, 0.8, {1: hub * door, 2: there * Vector3(0, 0.05, -6.0), 3: hub * Vector3(10.5, 0.05, -1.0)})
		ok("%s: but not for somebody who only passes by, or stands at the next bay" % id, gone.call(desk))
		# Nine for seven places.
		desk = Desk.new()
		var crowd := {}
		for who in range(1, 10):
			crowd[who] = hub * Vector3(0.1 * who, 0.05, -0.4)
		var got := range(1, 10).filter(func(who: int) -> bool: return desk.ask(who, i, true, crowd[who]))
		ok("%s: seven get in, each in their own place" % id, got.size() == 7 and desk.runs[i]["hub"].values().all(func(seat: int) -> bool: return desk.runs[i]["hub"].values().count(seat) == 1), got)
		crowd[8] = Sites.arrival_of(i, true, 0)
		_spin(desk, 0.8, crowd)
		ok("%s: a full pod does not wait, and takes nobody extra" % id, gone.call(desk) and desk.runs[i]["hub"].size() == 7)
		# They come in, and two are waiting there. One of the seven does not move.
		for who in range(1, 8):
			crowd.erase(who)
		crowd[20] = there * door
		var came: Array[Array] = []
		while desk.runs.has(i):
			came = _spin(desk, 1.0 / 60.0, crowd)
		ok("%s: all seven come in" % id, came.size() == 7, came)
		for row in came:
			crowd[row[0]] = Sites.arrival_of(row[1], row[2], row[3])
		ok("%s: somebody boards while they get out" % id, desk.ask(20, i, false, there * door) and desk.ask(8, i, true, hub * door))
		_spin(desk, 1.6, crowd)
		ok("%s: the doors wait for those who get out" % id, not gone.call(desk))
		for who in range(2, 8):
			crowd[who] = there * Vector3(0, 0.05, -9.0)
		_spin(desk, 1.0, crowd)
		ok("%s: and still for the last one" % id, not gone.call(desk))
		crowd.erase(9)
		_spin(desk, 3.0, crowd)
		ok("%s: but not for ever, and nobody is taken back" % id, gone.call(desk) and desk.runs[i]["stop"].keys() == [20] and desk.runs[i]["hub"].keys() == [8], desk.runs)
		# The game that ran the world is gone, and another one takes over.
		desk = Desk.new()
		desk.take_over({}, {1: Sites.arrival_of(i, false), 2: there * door})
		desk.ask(2, i, false, there * door)
		_spin(desk, 6.0, {1: Sites.arrival_of(i, false), 2: there * door})
		ok("%s: whoever had just come in is not taken back by the next desk either" % id, gone.call(desk) and desk.runs[i]["stop"].keys() == [2], desk.runs)
		# Somebody leaves the game, or gets off again.
		desk = Desk.new()
		desk.ask(1, i, true, hub * door)
		desk.leave(1)
		_spin(desk, 1.0, {})
		ok("%s: no pod leaves for somebody who is gone" % id, desk.runs.is_empty())
		desk.ask(1, i, true, hub * door)
		desk.ask(2, i, false, there * door)
		desk.step_off(1)
		_spin(desk, 0.8, {1: Sites.arrival_of(i, true), 2: there * door})
		_spin(desk, 5.0, {1: Sites.arrival_of(i, true), 2: there * door})
		ok("%s: whoever gets off again is not taken along" % id, desk.ride_of(1).is_empty() and not desk.ride_of(2).is_empty())
		desk.keep_only([1])
		ok("%s: a rider who drops out leaves their place" % id, desk.ride_of(2).is_empty())


## Sixteen people who come, board, change their minds, drop out and stand about as they like, for two
## hours of one line. Whatever they do, these hold.
func _check_chaos() -> void:
	var i := Sites.by_id("trail_camp")
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	var desk := Desk.new()
	var people := {}
	var bad := {}
	var boarding := 0.0
	var longest := 0.0
	var count := 0
	var most := 0
	var full := 0
	var step := 1.0 / 20.0
	var anywhere := func() -> Vector3:
		var bay := Sites.bay_of(i, dice.randf() < 0.5)
		return bay * Vector3(dice.randf_range(-2.0, 2.0), 0.05, [-9.0, -5.0, -0.5, -0.5, Sites.POD][dice.randi() % 5])
	for tick in 20 * 7200:
		var who := dice.randi_range(1, 16)
		var ride := desk.ride_of(who)
		if not people.has(who):
			if dice.randf() < 0.05:
				people[who] = anywhere.call()
		elif dice.randf() < 0.0015:
			people.erase(who)  # Gone, or down.
			desk.leave(who)
		elif ride.is_empty() and dice.randf() < 0.12:
			if dice.randf() < 0.6:
				var in_hub: bool = people[who].distance_to(Sites.bay_of(i, true).origin) < 40.0
				desk.ask(who, i, in_hub, people[who])
			else:
				# Only to where they could walk.
				var goal: Vector3 = anywhere.call()
				if goal.distance_to(people[who]) < 40.0:
					people[who] = goal
		elif not ride.is_empty() and ride["run"]["phase"] == Desk.Phase.BOARDING and dice.randf() < 0.02:
			desk.step_off(who)
		var stood := desk.fresh.duplicate()
		var was: Variant = desk.runs[i]["phase"] if desk.runs.has(i) else -1
		var came := desk.tick(step, people)
		for row in came:
			if people.has(row[0]):
				people[row[0]] = Sites.arrival_of(row[1], row[2], row[3])
		if not desk.runs.has(i):
			boarding = 0.0
			continue
		var run := desk.runs[i]
		if run["phase"] == Desk.Phase.BOARDING:
			boarding += step
			longest = maxf(longest, boarding)
		else:
			boarding = 0.0
			if was != Desk.Phase.RUN:
				count += 1
				if run["hub"].is_empty() and run["stop"].is_empty():
					bad["left with nobody"] = tick
				for rider: int in run["hub"].keys() + run["stop"].keys():
					if stood.has(rider) and desk.fresh.has(rider):
						bad["took somebody back"] = tick
		for side: Dictionary in [run["hub"], run["stop"]]:
			most = maxi(most, side.size())
			full += int(side.size() == Sites.SEATS.size())
			if side.size() > Sites.SEATS.size():
				bad["too many"] = tick
			for seat: int in side.values():
				if side.values().count(seat) > 1:
					bad["two in one place"] = tick
			for rider: int in side:
				if not people.has(rider):
					bad["a rider who is gone"] = tick
		for rider: int in run["hub"]:
			if run["stop"].has(rider):
				bad["in both pods"] = tick
	ok("two hours of sixteen people doing as they like", bad.is_empty() and count > 200, [bad, count])
	ok("with full pods among them", most == Sites.SEATS.size() and full > 0, most)
	ok("the doors never stay open much longer than they should", longest < Desk.WAIT + Desk.HOLD + 0.15, longest)


## What this player sees of it: a full pod, doors that close before them, one that leaves while they
## stand in it, and a zombie in the way.
func _check_full() -> void:
	var i := Sites.by_id("trail_camp")
	var full := {}
	for seat in Sites.SEATS.size():
		full[900 + seat] = seat
	var row := func(phase: int, hub: Dictionary) -> Array: return [[i, phase, 0.1, Desk._flat(hub), []]]
	var hold := func(phase: int, hub: Dictionary) -> void:
		net.set_physics_process(false)
		net.runs.clear()
		net.follow(row.call(phase, hub))
	await _stand_at(i, true)
	hold.call(Desk.Phase.BOARDING, full)
	await ticks(4)
	await look_for("Pod to %s is full. Take the next one")
	ok("a full pod says so, and does not take the key", net.offered() == "Pod to %s is full. Take the next one" % Sites.name_of(i), net.offered())
	await tap("interact")
	ok("so nobody is held in it", not net.busy)
	net.runs.clear()
	net.set_physics_process(true)
	# Pressed just as the doors close: the desk has not got them.
	for late: bool in [true, false]:
		await _stand_at(i, true)
		if late:
			net._take_hold(i, true, 0)
			await ticks(20)
		else:
			put(Sites.arrival_of(i, true))
			net._just_in = true
			net.desk.fresh[Net.local_id] = {"i": i, "in_hub": true, "seat": 0, "age": 0.0}
			await ticks(3)
		net.desk.runs[i] = {"phase": Desk.Phase.RUN, "age": 0.0, "ready": 0.0, "hub": {}, "stop": {}}
		var ran := false
		for step in 40:
			await get_tree().physics_frame
			ran = ran or net.runs.has(i)
		var words := "whoever comes too late" if late else "whoever never stepped out"
		ok("%s is back on the platform before the pod has gone" % words, ran and not net.busy and p.player.traversal == null and Vaults.inside(here()) and not Sites.on_track(i, true, here()), [ran, net.leg, here()])
		await settled(func() -> bool: return net.runs.is_empty())
	# Out again, while the doors wait.
	await _stand_at(i, true)
	await tap("interact")
	net.desk.runs[i]["ready"] = 3.0
	await ticks(roundi(Transit.THINK * Engine.physics_ticks_per_second) + 6)
	for lock: String in ["chat", "map"]:
		if lock == "chat":
			p.player.chat_controls_locked = true
		else:
			Boot.map_open = true
		await ticks(4)
		var quiet := net.offered() == ""
		await tap("interact")
		ok("the key does nothing to a rider while the %s has it" % lock, quiet and net.leg == Transit.Leg.BOARDING, [net.offered(), net.leg])
		p.player.chat_controls_locked = false
		Boot.map_open = false
	await ticks(4)
	await look_for("[E] Step Out")
	ok("while it waits they may step out", net.offered() == "[E] Step Out", net.offered())
	await tap("interact")
	await ticks(40)
	ok("and do", not net.busy and net.runs.is_empty() and not Sites.on_track(i, true, here()), [net.leg, here()])
	# The same over a slow line: what still comes in says that they are a rider.
	await _stand_at(i, true)
	net.set_physics_process(false)
	net.runs.clear()
	var stale := [[i, Desk.Phase.BOARDING, 1.0, [Net.local_id, 0], []]]
	net.follow(stale)
	ok("a rider by the desk's word is held", net.busy)
	net._get_off()
	net.leg = Transit.Leg.NONE
	p.player.let_go(Vector3.ZERO)
	for late in 10:
		net.follow(stale)
	ok("late word does not pull them back in", not net.busy and Desk.find(net.runs, Net.local_id).is_empty(), net.runs)
	net.follow([])
	net.follow(stale)
	ok("once the desk has agreed, a new ride counts again", net.busy)
	net._get_off()
	net.leg = Transit.Leg.NONE
	p.player.let_go(Vector3.ZERO)
	net.follow([])
	net.set_physics_process(true)
	# Zombies in the pod, at either end.
	var beasts: Array[Node3D] = []
	for in_hub: bool in [true, false]:
		var beast := Node3D.new()
		p.zone.add_child(beast)
		beast.global_position = p.zone.to_global(Sites.arrival_of(i, in_hub))
		beasts.append(beast)
	net.desk.runs[i] = {"phase": Desk.Phase.BOARDING, "age": 0.0, "ready": 9.0, "hub": {1: 0}, "stop": {}}
	net._clear_tracks(beasts)
	ok("a zombie can come into a pod that stands", Sites.in_pod(i, true, p.zone.to_local(beasts[0].global_position)))
	net.desk.runs[i]["phase"] = Desk.Phase.RUN
	net._clear_tracks(beasts)
	ok("the doors push it out before the pod leaves, at both ends", [true, false].all(func(in_hub: bool) -> bool: return p.zone.to_local(beasts[0 if in_hub else 1].global_position).distance_to(Sites.platform_of(i, in_hub)) < 2.0))
	net.desk.runs.clear()
	for beast in beasts:
		beast.queue_free()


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
	ok("whoever has arrived is let out on the platform when the pod leaves again", strayed < 8.0 and Sites.inside(here()) == i and not Sites.on_track(i, false, here()) and not net.busy, [strayed, here()])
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
