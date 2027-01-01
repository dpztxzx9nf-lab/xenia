extends Node3D
## The pod network. The Vault Hub has one bay for each public stop, and every stop has a station
## under it with stairs to the street. A pod stands at both ends of each line, and whoever boards one
## sends both off: they change places, each in a tunnel of its own.
##
## The ride is real. The pod goes the whole way under the land with its riders in it, along the line
## that transit_route.gd gives, and everybody sees who is inside and sees it leave and come in. How
## far it is follows from how long ago it left, so it is in the same place in every game.
##
## On the way the riders are on their own feet. They walk about in the pod and sit down on its benches,
## see transit_cabin.gd, and their view stays with the pod as it would with a room.
##
## Who boards what, and when the doors close, is transit_desk.gd's to say: on the dedicated server,
## or in the game that runs the zombies. The others follow what it tells them. Player bases are never
## on the network. This node lies over the zone, and transit_sites.gd says where everything is.

const Beat := preload("res://scripts/beat.gd")
const Aim := preload("res://scripts/aim_use.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")
const Desk := preload("res://scripts/tunnel_transit/transit_desk.gd")
const Build := preload("res://scripts/tunnel_transit/transit_build.gd")
const Pod := preload("res://scripts/tunnel_transit/transit_pod.gd")
const Cabin := preload("res://scripts/tunnel_transit/transit_cabin.gd")
const Ride := preload("res://scripts/tunnel_transit/transit_ride.gd")
const Hud := preload("res://scripts/world_gen/loot_hud.gd")
const Sounds := preload("res://scripts/tunnel_transit/transit_sounds.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
## From the glass to the far end of the pod, in the space of a bay.
const DOORS := AABB(Vector3(-Sites.POD_HALF, 0.0, Sites.SCREEN - 0.15), Vector3(Sites.POD_HALF * 2.0, Sites.POD_TALL, Sites.POD + Sites.POD_LONG - Sites.SCREEN + 0.15))

const RED := Color("F2776B")
const ANSWER := 2.5  # Seconds for the desk to give somebody a place.
const WALK := 3.6  # Metres a second through the doors,
const STEP_LEAST := 0.35
const STEP_IN := 0.85  # and at the most so many seconds, before they shut.
const STEP_OUT := 0.7
const OUT_AT_ONCE := 0.4  # Before the pod is out of its bay.
const INSIDE := 1.95  # From the middle of the pod, where they have their own feet again.
const THROUGH := 0.2  # Seconds of walking against the open doors that take somebody out again.
const TURN_ROUND := 0.8  # Seconds in which the view comes round for somebody who sits down.
const TOLD := 2.5  # So long somebody who sits is told how to get up.
const BRACE := 0.075  # Radians that a body leans against the pull, at the most,
const GIVE := 0.03  # and metres that the view gives way to it.
const STRIDE := 1.5  # Metres from one step to the next.
const THINK := 1.2  # From then on the key lets somebody out again who waits for the others.
const TOO_LONG := 6.0  # So long the doors stay shut at the other end, however slow the ground is.
const NEAR := 26.0  # From here on the inside of a station is there to be seen.
const SEEN := 95.0  # The same for a pod.
const BEHIND := 240.0  # Metres from a bay that riders still see it from.
const LATE_MS := 12000  # So long a slow game may take to show a rider at the platform.
const LANDED := 8.0
const ADRIFT := 0.6  # Seconds between this game's clock for a ride and the desk's.

enum Leg { NONE, BOARDING, RIDING, WAITING, LEAVING }

signal left(i: int, from_hub: bool)
signal arrived(i: int, in_hub: bool)

var _show := Beat.new(1.0 / 60.0)
var _above := false
var hud: Hud
var leg := Leg.NONE
## True from the press of the key until the rider has their own feet again.
var busy: bool:
	get:
		return leg != Leg.NONE

## By station: {root, fixed, pod, gate, gate_solid, wait}. The hub's own, and the ones under the
## stops. `pod` is the one that stands there, or that left from there and is still under way.
var hub_bays: Array[Dictionary] = []
var bays: Array[Dictionary] = []
## By stop, what is going on there as it is shown here. See transit_desk.gd.
var _signs_rest := false  # No ride anywhere, and every sign at the bays says so.
var runs: Dictionary[int, Dictionary] = {}
## This one only decides on the server and in the game that runs the zombies.
var desk := Desk.new()

var _survey := -1
var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _serves := false
var _hub: Node3D
var _pods: Node3D
var _unders: Array[Node3D] = []
var _stop := -1
var _from_hub := true
var _seat := 0
var _age := 0.0  # Of this leg.
var _boarded_at := Vector3.ZERO
var _step_time := STEP_IN
var _cabin: Cabin  # Their own feet, from when they are inside.
var _frame := Transform3D.IDENTITY  # The pod in the scene, as of the last step.
var _gait := Vector3.ZERO  # How they walk, in the scene but without what the pod does.
var _facing := Vector3.FORWARD  # Where the body faces.
var _turn_left := 0.0  # That the view still has to come round, for somebody who sits down,
var _turn_for := 0.0  # in so many seconds.
var _pushed := 0.0  # Seconds that they have walked against the open doors.
var _walked := 0.0
var _pull := 0.0
var _ridden: Pod  # What they went in. After the ride it belongs to the bay at the other end.
var _rig: Ride
var _got_off := 0  # When they told the desk so, until it says the same. In ms.
var _just_in := false  # They stand in the pod that brought them, and have not stepped out yet.
var _voices: Array[AudioStreamPlayer] = []
var _rush: AudioStreamPlayer  # The air along the pod, and what drives it.
var _drive: AudioStreamPlayer


static func boot(world: Node, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made := new()
	made._host = world
	made._zone = zone
	made._player = player
	return made


static func serve(server: Node, zone: Node3D) -> Node3D:
	var made := new()
	made._host = server
	made._zone = zone
	made._serves = true
	return made


func _init() -> void:
	name = "TunnelTransit"
	# Before the player and the camera, which have to be where the pod is in the same step.
	process_physics_priority = -20


func _ready() -> void:
	global_transform = _zone.global_transform
	_hub = Node3D.new()
	_hub.name = "HubBays"
	add_child(_hub)
	_pods = Node3D.new()
	_pods.name = "Pods"
	add_child(_pods)
	for i in Sites.count():
		hub_bays.append(_make_bay(_hub, i, true))
		_make_station(i)
	# The way of every line, which takes a moment, before anybody can ask for it.
	_survey = WorkerThreadPool.add_group_task(func(i: int) -> void: Route.way_of(i), Sites.count())
	set_process(not _serves)
	set_physics_process(not _serves)
	if _serves:
		return
	hud = Hud.new()
	hud.name = "TunnelTransitHud"
	add_child(hud)
	Sounds.ready_all()
	if not WorldSfx.silent:
		for k in 3:
			var voice := AudioStreamPlayer.new()
			voice.bus = WorldSfx.effects_bus()
			add_child(voice)
			_voices.append(voice)
		_rush = _make_loop("rush")
		_drive = _make_loop("drive")
	Settings.changed.connect(_apply_settings)
	if _host.field_hud:
		for row in map_rows():
			_host.field_hud.stations.append(row["at"])


func _make_loop(cue: String) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = WorldSfx.effects_bus()
	voice.stream = Sounds.loop(cue)
	voice.volume_db = -60.0
	add_child(voice)
	return voice


func _exit_tree() -> void:
	if _survey >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_survey)
		_survey = -1
	if not _serves:
		if is_instance_valid(_zone) and is_instance_valid(_zone.terrain):
			_zone.terrain.visible = true
		Build.clear()
		Pod.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _apply_settings() -> void:
	Build.hold_steady(bool(Settings.get_value("reduced_flashes")))


func _make_bay(on: Node3D, i: int, in_hub: bool) -> Dictionary:
	var tint := Vaults.tint_of(i)
	var root := Node3D.new()
	root.name = "Bay_%s" % Vaults.STATIONS[i]["id"]
	root.transform = Sites.bay_of(i, in_hub)
	on.add_child(root)
	var fixed := Node3D.new()
	fixed.name = "Fixed"
	root.add_child(fixed)
	Build.bay(fixed, tint, Sites.goal_of(i, in_hub), not _serves)
	if _serves:
		return {"root": root, "fixed": fixed, "pod": null}
	var pod := Pod.new()
	pod.setup(Sites.goal_of(i, in_hub))
	pod.transform = Sites.docked(i, in_hub)
	pod.open(1.0, in_hub)
	_pods.add_child(pod)
	# The doors in the screen, as wide and as tall as its doorway.
	var gate := Node3D.new()
	gate.name = "Gate"
	gate.position.z = Sites.SCREEN
	gate.scale = Vector3(1.22, 1.1, 1.0)
	root.add_child(gate)
	var leaves := Pod.doors(gate, 0.0)
	Pod.slide(leaves, 1.0)
	var bar := StaticBody3D.new()
	bar.name = "GateSolid"
	bar.collision_layer = 0
	bar.collision_mask = 0
	bar.set_meta(&"surface", "glass")
	Build._block(bar, Vector3(0, 1.3, Sites.SCREEN), Vector3(1.7, 2.6, 0.1))
	root.add_child(bar)
	var wait := Build.write(root, "", Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.62, Sites.SCREEN - 0.09)), 40, Build.AMBER, 0.0, 14.0)
	wait.visible = false
	return {"root": root, "fixed": fixed, "pod": pod, "gate": leaves, "gate_solid": bar, "wait": wait}


func _make_station(i: int) -> void:
	var over := Node3D.new()
	over.name = "Station_%s" % Vaults.STATIONS[i]["id"]
	over.transform = Sites.frame_of(i)
	add_child(over)
	over.add_child(Build.solid(i))
	var under := Node3D.new()
	under.name = "Under"
	add_child(under)
	bays.append(_make_bay(under, i, false))
	_unders.append(under)
	if _serves:
		return
	var hall := Node3D.new()
	hall.name = "Hall"
	hall.transform = over.transform
	under.add_child(hall)
	Build.station(over, hall, i, Vaults.tint_of(i))


# Where the player is

func _here() -> Vector3:
	return _zone.to_local(_player.global_position)


## The station that the player is down in, or -1.
func station() -> int:
	return Sites.inside(_here())


func _process(delta: float) -> void:
	# Up on the land, and with no ride under way, nothing down there has to be in time with the picture.
	if _show.due(delta) <= 0.0 and _above and not under_way():
		return
	var spot := _here()
	var near_hub := leg == Leg.RIDING and _metres_from(true) < BEHIND
	_hub.visible = near_hub or Vaults.inside(spot)
	for i in _unders.size():
		var at := Sites.into(i, spot)
		_unders[i].visible = absf(at.x) < NEAR and at.z > -NEAR and at.z < Sites.HALL.end.y + Sites.TUNNEL + 10.0 and at.y > -30.0 and at.y < NEAR \
				or leg == Leg.RIDING and i == _stop and _metres_from(false) < BEHIND
	for pod: Node3D in _pods.get_children():
		pod.visible = pod.position.distance_to(spot) < SEEN
	# The land hangs down deep at the seams between its tiles, right across the tunnels, and through
	# the hub until the fine tiles above it are there. Nobody can look out of either.
	var eye := get_viewport().get_camera_3d()
	var shut_in := eye != null and Vaults.inside(_zone.to_local(eye.global_position))
	_zone.terrain.visible = not shut_in and (leg != Leg.RIDING or minf(_metres_from(true), _metres_from(false)) < Sites.TUNNEL)
	_seat_friends()
	if _host.field_hud:
		_host.field_hud.riding_to = "Pod to %s" % Sites.goal_of(_stop, _from_hub) if under_way() else ""
	# bunker_vaults.gd and tunnel_vaults.gd have already set this for their own.
	var below := Sites.inside(spot)
	_above = below < 0 and not _hub.visible
	if below >= 0 or under_way():
		var deep := 1.0 if under_way() else Sites.depth_in(below, spot)
		_zone.atmosphere.shade = maxf(_zone.atmosphere.shade, deep)
		_zone.atmosphere.bounce = maxf(_zone.atmosphere.bounce, deep * 0.9)


# How far this player's pod is from the hub or from the stop.
func _metres_from(hub: bool) -> float:
	var gone := Desk.metres(_stop, runs[_stop]["age"]) if runs.has(_stop) else 0.0
	return gone if hub == _from_hub else Route.length_of(_stop) - gone


# The key

func offered() -> String:
	return hud.offered() if hud else ""


## Every frame, after everything else that wants the key.
func tick(free: bool, key: String, pressed: bool) -> void:
	if _serves or hud == null:
		return
	if busy:
		# These two would say "Let Go", as on a ladder.
		for other: Node in [_host.landmarks, _host.get_node_or_null(^"PoiInteriors")]:
			if other:
				other.hud.offer("", "")
		# `free` is never true for a rider, so what else has the keys is asked here.
		var keys_ours := _keys_ours()
		var waits: bool = leg == Leg.BOARDING and _age > THINK and runs.get(_stop, {}).get("phase") == Desk.Phase.BOARDING
		var tone := Vaults.tint_of(_stop)
		if keys_ours and _cabin and _cabin.sit == Cabin.Sit.SITS and _cabin.age < TOLD:
			hud.offer(key, "Stand Up", tone, _wait_words() if waits else "")
			if pressed:
				_cabin.rise()
			return
		var bench := _bench_aimed() if keys_ours and _cabin and leg != Leg.WAITING and not _coming_in() else -1
		if bench >= 0:
			hud.offer(key, "Sit Down", tone, _wait_words() if waits else "")
			if pressed:
				hud.offer("", "")
				_cabin.take(bench)
			return
		if keys_ours and waits and (_cabin == null or _cabin.sit == Cabin.Sit.NO):
			hud.offer(key, "Step Out", Vaults.tint_of(_stop), _wait_words())
			if pressed:
				hud.offer("", "")
				_get_off()
				_step_out()
			return
	var aimed := _bay_aimed() if free and not busy else {}
	var at := aimed if not aimed.is_empty() else Sites.bay_at(_here()) if free and not busy else {}
	if at.is_empty():
		if free and not busy:
			_just_in = false
		hud.offer("", "")
		return
	var i: int = at["i"]
	var in_hub: bool = at["in_hub"]
	var goal := Sites.goal_of(i, in_hub)
	var tint := Vaults.tint_of(i)
	var run: Dictionary = runs.get(i, {})
	if _just_in:
		# Step out first, so that a second press does not take them straight back.
		_just_in = Sites.in_pod(i, in_hub, _here())
		if _just_in:
			if run.is_empty():
				hud.offer("", "")
			else:
				hud.say("Step out: this pod leaves for %s" % goal, tint)
			return
	if not run.is_empty() and run["phase"] == Desk.Phase.RUN:
		hud.say("Pod to %s arrives in %d s" % [goal, ceili(Desk.whole(i) - run["age"])], tint)
		return
	var more := Vaults.far_words(i, not in_hub).capitalize().replace("Km", "km")
	if in_hub:
		var worth := Worth.level(Vaults.Places.stand([Vaults.STATIONS[i]["pad"], Vaults.STATIONS[i]["at"].x, Vaults.STATIONS[i]["at"].y]))
		more += "   ·   " + Worth.words(worth)
	var side: Dictionary = {} if run.is_empty() else run["hub" if in_hub else "stop"]
	if Desk.is_full(side):
		hud.say("Pod to %s is full. Take the next one" % goal, tint)
		return
	if aimed.is_empty():
		hud.offer("", "")
		return
	if not run.is_empty():
		more = "Doors are closing" if not side.is_empty() else "Leaves now, with the pod at the other end"
	hud.offer(key, "Board Pod: Ride to %s" % goal, tint, more)
	if pressed:
		hud.offer("", "")
		board(i, in_hub)


## The bay whose pod or doors the crosshair is on, or that the player stands in the pod of.
func _bay_aimed() -> Dictionary:
	var look := Aim.new(_player)
	var here := _here()
	var in_hub := Vaults.inside(here)
	var below := -1 if in_hub else Sites.inside(here)
	if not in_hub and below < 0:
		return {}
	for i in Sites.count():
		if in_hub or i == below:
			look.area({"i": i, "in_hub": in_hub}, _zone.global_transform * Sites.bay_of(i, in_hub), DOORS)
	var found: Variant = look.take()
	return found if found else {}


## The place on a bench that the crosshair is on and nobody sits on, or -1.
func _bench_aimed() -> int:
	if _cabin.sit != Cabin.Sit.NO or _cabin.bench >= 0:
		return -1
	var pod := _pod_now()
	var taken := _others(true)
	var look := Aim.new(_player)
	for k in Cabin.benches():
		if not taken.any(func(at: Vector2) -> bool: return Cabin.is_on(k, at)):
			look.area(k, pod.global_transform, Cabin.seat_box(k), Aim.REACH, pod)
	var found: Variant = look.take()
	return found if found != null else -1


# Where the friends are in the pod with this player: those who sit, or those on their feet.
func _others(seated: bool) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var pod := _pod_now()
	for friend: Node3D in _host.remotes.values():
		if friend.sits() != seated or friend.is_down():
			continue
		if friend.pod == pod:
			spots.append(friend.spot_aboard())
		elif friend.pod == null and leg != Leg.RIDING:
			var at := pod.to_local(friend.global_position)
			if absf(at.x) < Sites.POD_HALF and absf(at.z) < Sites.POD_LONG and absf(at.y) < 1.0:
				spots.append(Vector2(at.x, at.z))
	return spots


# Whether the keys are this player's to walk with.
func _keys_ours() -> bool:
	return not Boot.map_open and not _player.chat_controls_locked and not _player.match_controls_locked and not _host._screen_open()


# A ride

## Step into the pod of this bay and go. False if they cannot just now.
func board(i: int, from_hub: bool) -> bool:
	if busy or i < 0 or _player.dying or _player.in_match or runs.has(i) and runs[i]["phase"] == Desk.Phase.RUN:
		return false
	if Net.using_dedicated and not Net.pods:
		hud.toast("The pods are not running on this server yet", RED)
		return false
	if _host._riding():
		return false
	if _host._carrying():
		hud.toast("Set the crate down first", RED)
		return false
	if not _take_hold(i, from_hub, 0):
		return false
	_got_off = 0
	if _decides():
		desk.ask(Net.local_id, i, from_hub, _here())
	elif Net.using_dedicated:
		Net.send({"op": "ow_pod", "i": i, "hub": from_hub})
	else:
		Net.send_to(_host._keeper, {"t": "ow_pod", "i": i, "hub": from_hub})
	return true


func _take_hold(i: int, from_hub: bool, seat: int) -> bool:
	if not _player.hold_to(self):
		return false
	_stop = i
	_from_hub = from_hub
	_seat = seat
	_boarded_at = _here()
	_go_on(Leg.BOARDING)
	_facing = -_player.global_basis.z
	_step_time = clampf(_boarded_at.distance_to(_way_in()) / WALK, STEP_LEAST, STEP_IN)
	if Sites.in_pod(i, from_hub, _boarded_at):
		_find_feet(_player.velocity)
	_player.velocity = Vector3.ZERO
	return true


# Its +z always leads away from the hub.
func _forward() -> float:
	return 1.0 if _from_hub else -1.0


# What the doors are still open for.
func _wait_words() -> String:
	for own: bool in [true, false]:
		var in_hub := _from_hub == own
		for friend: Node3D in _host.remotes.values():
			if friend.got_state and not friend.is_down() and Desk.is_coming(_stop, in_hub, _zone.to_local(friend.global_position), own):
				return "Waiting for others on the platform" if own else "Someone is boarding at the other end"
	return "Doors are closing"


## Whether somebody is in a pod that has left and not come in yet. Nobody up on the ground can see
## or reach them then, and they do not see where they pass.
func under_way() -> bool:
	return leg == Leg.RIDING or leg == Leg.WAITING


## The pod that this player is in, for whoever goes with them: {pod, end, moving}, or nothing. `end` is
## the side of it, along its z, whose doors open next or are open. Nobody is in one who steps out.
func cabin_now() -> Dictionary:
	match leg:
		Leg.BOARDING:
			return {"pod": _bay(_stop, _from_hub)["pod"], "end": -_forward(), "moving": false}
		Leg.RIDING:
			return {"pod": _ridden, "end": _forward(), "moving": true}
		Leg.WAITING:
			return {"pod": _bay(_stop, not _from_hub)["pod"], "end": _forward(), "moving": false}
		Leg.LEAVING:
			return {}
	var at := Sites.bay_at(_here())
	if at.is_empty() or not Sites.in_pod(at["i"], at["in_hub"], _here()) or runs.get(at["i"], {}).get("phase") == Desk.Phase.RUN:
		return {}
	return {"pod": _bay(at["i"], at["in_hub"])["pod"], "end": -1.0 if at["in_hub"] else 1.0, "moving": false}


## The side of this pod that lies at a platform, or 0 while it drives.
func open_end(pod: Node3D) -> float:
	for i in bays.size():
		for in_hub: bool in [true, false]:
			if _bay(i, in_hub)["pod"] == pod:
				var run: Dictionary = runs.get(i, {})
				if run.is_empty() or run["phase"] != Desk.Phase.RUN or run["steps"] < 2:
					return -1.0 if in_hub else 1.0
				# Until the doors are shut for the next ride it still counts as the bay it came from.
				return 0.0 if run["steps"] < 4 else (1.0 if in_hub else -1.0)
	return 0.0


## The same for anybody: this player, or a friend.
func has_away(body: Node3D) -> bool:
	return under_way() if body == _player else body.get("pod") != null


## Where the ground has to be ready before the pod comes in, in world metres, or infinite.
func ground_ahead() -> Vector3:
	return Sites.arrival_of(_stop, not _from_hub, _seat) if under_way() else Vector3.INF


func _go_on(to: Leg) -> void:
	leg = to
	_age = 0.0


func _bay(i: int, in_hub: bool) -> Dictionary:
	return (hub_bays if in_hub else bays)[i]


# The desk, if it is here

func _decides() -> bool:
	return not Net.using_dedicated and _host.is_keeper


# Where everybody is who could ride.
func _people() -> Dictionary:
	var people := {}
	for body: Node3D in _host._bodies(true):
		if _host._standing(body):
			people[Net.local_id if body == _player else _host.remotes.find_key(body)] = _zone.to_local(body.global_position)
	if not _player_can_ride():
		people.erase(Net.local_id)
	return people


func _physics_process(delta: float) -> void:
	if _decides():
		for who: int in _host.remotes:
			if _host.remotes[who].is_down():
				desk.leave(who)
		desk.keep_only([Net.local_id] + _host.remotes.keys())
		# With nobody on the way or just come in, the desk has no question to ask about them.
		desk.tick(delta, {} if desk.runs.is_empty() and desk.fresh.is_empty() else _people())
		_clear_tracks(_host._zombies.values())
	_run_all(delta)
	if _decides():
		follow(desk.pack())
	if busy:
		_ride(delta)
	else:
		_mind_the_gap()
	_hold_view(delta)
	_hum(delta)


# The pod of this bay leaves, or is away, and this player is not a rider: one too many, too late, or
# they had come in with it and never stepped out.
func _mind_the_gap() -> void:
	if _player.in_match:
		return
	var spot := _here()
	for i: int in runs:
		if runs[i]["phase"] != Desk.Phase.RUN or Desk.find(runs, Net.local_id).get("i", -1) == i:
			continue
		for in_hub: bool in [true, false]:
			if Sites.on_track(i, in_hub, spot):
				_stop = i
				_from_hub = in_hub
				if _player.hold_to(self):
					hud.toast("The pod to %s left without you" % Sites.goal_of(i, in_hub), Vaults.tint_of(i))
					_step_out(true)
				else:
					_player.global_position = _zone.to_global(Sites.platform_of(i, in_hub, Net.local_id))
					_player.velocity = Vector3.ZERO
					_player.reset_physics_interpolation()
				return


# While the pods are under way nothing stands where they drive. The doors push a zombie out.
func _clear_tracks(zombies: Array) -> void:
	for i: int in desk.runs:
		if desk.runs[i]["phase"] != Desk.Phase.RUN:
			continue
		for zombie: Node3D in zombies:
			for in_hub: bool in [true, false]:
				if Sites.on_track(i, in_hub, _zone.to_local(zombie.global_position)):
					zombie.global_position = _zone.to_global(Sites.platform_of(i, in_hub, zombie.get_instance_id()))


# The camera stays between the walls of the pod that the player stands in.
func _hold_view(delta: float) -> void:
	var rig: Node3D = _player.camera_rig
	if rig == null:
		return
	var pod: Node3D = null
	if leg == Leg.RIDING:
		pod = _ridden
	elif leg == Leg.BOARDING:
		pod = _bay(_stop, _from_hub)["pod"] if _cabin or _age > _step_time * 0.5 else null
	elif leg == Leg.WAITING:
		pod = _bay(_stop, not _from_hub)["pod"]
	else:
		var at := Sites.bay_at(_here())
		if not at.is_empty() and Sites.in_pod(at["i"], at["in_hub"], _here()) and runs.get(at["i"], {}).get("phase") != Desk.Phase.RUN:
			pod = _bay(at["i"], at["in_hub"])["pod"]
	if pod != rig.room and is_instance_valid(rig.room) and rig.room is Pod:
		rig.room.seen_from()
	if pod:
		rig.room = pod
		# Out over the benches to look across the pod, and between the rails to look along it.
		var across := absf((pod.global_basis.inverse() * _player.cam_forward).normalized().x)
		var half := lerpf(Pod.VIEW_ALONG, Pod.VIEW.end.x, smoothstep(0.5, 0.95, across))
		rig.room_box = AABB(Vector3(-half, Pod.VIEW.position.y, Pod.VIEW.position.z), Vector3(half * 2.0, Pod.VIEW.size.y, Pod.VIEW.size.z))
		pod.seen_from(Vector3.INF if rig.first_person else rig.camera.global_position)
	rig.room_share = move_toward(rig.room_share, 1.0 if pod else 0.0, delta * 3.0)


func _player_can_ride() -> bool:
	return busy or not _player.dying and not _player.in_match and _player.traversal == null and not _host._riding() and not _host._carrying()


## Another game asks this one, which runs the world.
func hear(from: int, data: Dictionary) -> void:
	if not _decides() or not _host.remotes.has(from):
		return
	if data.has("off"):
		desk.step_off(from)
	elif Desk._number(data.get("i")) and not _host.remotes[from].is_down():
		desk.ask(from, int(data["i"]), data.get("hub") == true, _zone.to_local(_host.remotes[from].global_position))


## This game runs the world from now on. Whoever is under way stays so.
func adopt() -> void:
	desk.take_over(runs, _people())


# The pods, as the desk tells it

## What goes on at every stop, from `pack()`.
func follow(rows: Variant) -> void:
	if not rows is Array:
		return
	var told := Desk.read(rows)
	for i: int in told:
		var row := told[i]
		if not runs.has(i):
			if row["phase"] == Desk.Phase.RUN and row["age"] > Desk.whole(i) - ADRIFT:
				continue
			runs[i] = row
			runs[i]["steps"] = 0
		var run := runs[i]
		if run["phase"] == Desk.Phase.BOARDING and row["phase"] == Desk.Phase.RUN or absf(run["age"] - row["age"]) > ADRIFT and run["phase"] == row["phase"] or _decides():
			run["age"] = row["age"]
		elif run["phase"] == Desk.Phase.RUN and row["phase"] == Desk.Phase.BOARDING:
			# The next ride already, before this one was over here.
			run["age"] = Desk.whole(i)
			continue
		run["phase"] = row["phase"]
		run["hub"] = row["hub"]
		run["stop"] = row["stop"]
	for i: int in runs.keys():
		# One that has left comes in by itself, but not long after it has for everybody else.
		if told.has(i):
			continue
		if runs[i]["phase"] == Desk.Phase.BOARDING:
			runs.erase(i)
		elif runs[i]["age"] < Desk.whole(i) - ADRIFT - Desk.SWING:
			runs[i]["age"] = Desk.whole(i) - Desk.SWING
	var mine := Desk.find(runs, Net.local_id)
	if mine.is_empty():
		_got_off = 0
		return
	if _got_off > 0:
		# What was sent before the desk had heard of it does not put them back in.
		if Time.get_ticks_msec() - _got_off > LATE_MS / 4:
			_get_off()
		else:
			_forget_seat()
		return
	if not busy and float(mine["run"]["age"]) < Desk.whole(mine["i"]) - 1.0:
		# The doors closed with this player in the pod.
		if not _player_can_ride() or not _take_hold(mine["i"], mine["from_hub"], mine["seat"]):
			_get_off()
	elif leg == Leg.WAITING:
		# The next ride has swept them up before they could step out of the last one.
		if mine["from_hub"] != _from_hub:
			_get_off()
	elif busy and mine["i"] == _stop:
		_seat = mine["seat"]


func _get_off() -> void:
	_got_off = Time.get_ticks_msec()
	if _decides():
		desk.step_off(Net.local_id)
	elif Net.using_dedicated:
		Net.send({"op": "ow_pod", "off": 1})
	else:
		Net.send_to(_host._keeper, {"t": "ow_pod", "off": 1})
	_forget_seat()


func _forget_seat() -> void:
	for run: Dictionary in runs.values():
		run["hub"].erase(Net.local_id)
		run["stop"].erase(Net.local_id)


func _run_all(delta: float) -> void:
	if runs.is_empty() and _signs_rest:
		return
	_signs_rest = runs.is_empty()
	for i: int in runs.keys():
		var run := runs[i]
		run["age"] += delta
		if run["phase"] == Desk.Phase.RUN:
			_run(i, run)
	for i in hub_bays.size():
		var run: Dictionary = runs.get(i, {})
		var away: bool = not run.is_empty() and run["phase"] == Desk.Phase.RUN
		for in_hub: bool in [true, false]:
			var wait: Label3D = _bay(i, in_hub)["wait"]
			wait.visible = away and run["steps"] >= 2
			if wait.visible:
				var words := "NEXT POD  %d S" % ceili(maxf(Desk.whole(i) - run["age"], 1.0))
				if wait.text != words:
					wait.text = words


# One pair of pods. A game that has just joined, or was slow, takes the steps that it missed.
func _run(i: int, run: Dictionary) -> void:
	var age: float = run["age"]
	var goes := Route.time_of(i)
	if run["steps"] == 0:
		run["steps"] = 1
		for in_hub: bool in [true, false]:
			_bay(i, in_hub)["gate_solid"].collision_layer = Build.PLAYERS_ONLY
			_sound(i, in_hub, "door", -4.0)
	if run["steps"] == 1 and age >= Desk.SWING:
		run["steps"] = 2
		for in_hub: bool in [true, false]:
			_bay(i, in_hub)["pod"].set_solid(false)
			_sound(i, in_hub, "whoosh", -7.0)
	if run["steps"] == 2 and age >= Desk.SWING + goes - 1.6:
		run["steps"] = 3
		for in_hub: bool in [true, false]:
			_sound(i, in_hub, "whoosh", -10.0)
	var gone := Desk.metres(i, age)
	var far := "%.1f KM" % (maxf(Route.length_of(i) - gone, 0.0) / 1000.0)
	for from_hub: bool in [true, false]:
		var pod: Pod = _bay(i, from_hub)["pod"]
		pod.transform = Route.at(i, from_hub, gone)
		if run["steps"] < 4:
			pod.tell(Sites.goal_of(i, from_hub), far if run["steps"] >= 2 else "")
			var share := clampf(1.0 - age / Desk.SWING, 0.0, 1.0)
			pod.open(share, from_hub)
			Pod.slide(_bay(i, from_hub)["gate"], share)
	if age < Desk.SWING + goes:
		return
	if run["steps"] < 4:
		run["steps"] = 4
		for in_hub: bool in [true, false]:
			_bay(i, not in_hub)["pod"].set_solid(true)
			_sound(i, in_hub, "door", -3.0)
	var wide := clampf((age - Desk.SWING - goes) / Desk.SWING, 0.0, 1.0)
	for from_hub: bool in [true, false]:
		_bay(i, from_hub)["pod"].open(wide, not from_hub)
		Pod.slide(_bay(i, not from_hub)["gate"], wide)
	if age >= Desk.whole(i):
		_dock(i)


# They have changed places.
func _dock(i: int) -> void:
	runs.erase(i)
	var one: Pod = hub_bays[i]["pod"]
	hub_bays[i]["pod"] = bays[i]["pod"]
	bays[i]["pod"] = one
	for in_hub: bool in [true, false]:
		var bay := _bay(i, in_hub)
		bay["gate_solid"].collision_layer = 0
		bay["pod"].transform = Sites.docked(i, in_hub)
		bay["pod"].set_solid(true)
		bay["pod"].open(1.0, in_hub)
		bay["pod"].tell(Sites.goal_of(i, in_hub))
		Pod.slide(bay["gate"], 1.0)


# Friends who ride stand in their pod, wherever it is, and not where their own game last said.
func _seat_friends() -> void:
	for who: int in _host.remotes:
		var friend: Node3D = _host.remotes[who]
		var ride := Desk.find(runs, who)
		if ride.is_empty() or ride["run"]["phase"] != Desk.Phase.RUN:
			friend.pod = null
			friend.pod_pull = 0.0
			continue
		friend.pod = _bay(ride["i"], ride["from_hub"])["pod"]
		friend.pod_seat = Sites.seat(ride["seat"])
		friend.pod_pull = Route.pull_at(ride["i"], ride["run"]["age"] - Desk.SWING) * (BRACE if ride["from_hub"] else -BRACE)


# This player's own ride

func _ride(delta: float) -> void:
	if _player.traversal != self:
		_break_off()
		return
	_gait = Vector3.ZERO
	_age += delta
	var run: Dictionary = runs.get(_stop, {})
	match leg:
		Leg.BOARDING:
			_step_in(delta)
			var aboard: bool = not run.is_empty() and run["hub" if _from_hub else "stop"].has(Net.local_id)
			if aboard and run["phase"] == Desk.Phase.RUN and run["steps"] >= 2:
				_pull_away()
			elif not aboard and not run.is_empty() and Desk.is_full(run["hub" if _from_hub else "stop"]):
				hud.toast("That pod is full. Take the next one", RED)
				_step_out()
			elif not aboard and not run.is_empty() and run["phase"] == Desk.Phase.RUN:
				hud.toast("The doors have just closed. Take the next one", RED)
				_step_out(true)
			elif not aboard and _age > ANSWER:
				hud.toast("The pod did not answer. Try again", RED)
				_step_out()
		Leg.LEAVING:
			_go_out()
			if _age >= _step_time:
				leg = Leg.NONE
				_just_in = false
				_player.let_go(_gait)
		Leg.RIDING:
			_ride_along(delta)
			if run.is_empty():
				_go_on(Leg.WAITING)
			elif run["steps"] >= 4:
				# Everybody gets up as the doors open.
				_cabin.rise()
				_drop_rig()
		Leg.WAITING:
			# Not with the pod any more: somebody else may send it off already.
			_walk_in(delta, Sites.docked(_stop, not _from_hub))
			_cabin.rise()
			var goal := _here()
			if _cabin.sit == Cabin.Sit.NO and _zone.is_solid(goal.x, goal.z) or _age > TOO_LONG:
				_step_free()


# Just inside the doors. Several who come together do not all walk to one spot.
func _way_in() -> Vector3:
	return Sites.docked(_stop, _from_hub) * Vector3([0.0, 0.2, -0.2][posmod(Net.local_id, 3)], Cabin.FLOOR, -INSIDE * _forward())


func _coming_in() -> bool:
	return leg == Leg.BOARDING and _cabin == null


func _step_in(delta: float) -> void:
	if _cabin:
		_walk_in(delta, Sites.docked(_stop, _from_hub))
		_try_doors(delta)
		return
	# Through the doorway first. From there on they walk as they like.
	var out := Sites.bay_of(_stop, _from_hub)
	_step_along(out * Vector3(0, 0.03, Sites.SCREEN), _way_in(), (out.affine_inverse() * _boarded_at).z < Sites.SCREEN)
	if _age >= _step_time:
		_find_feet(_gait)


# On the way from where they were, which starts gently and ends at a walk.
func _step_along(door: Vector3, goal: Vector3, through: bool) -> void:
	var part := minf(_age / _step_time, 1.0)
	var share := part * part * (3.0 - part) * 0.5
	var was := _here()
	_put(_boarded_at.bezier_interpolate(door, door, goal, share) if through else _boarded_at.lerp(goal, share))
	var delta := get_physics_process_delta_time()
	_gait = ((_here() - was) / delta).slide(Vector3.UP)
	if _gait.length() > 0.3:
		_facing = _eased(_facing, _gait.normalized(), Vector3.UP, 1.0 - exp(-Cabin.TURNING * delta))


static func _eased(from: Vector3, to: Vector3, up: Vector3, share: float) -> Vector3:
	return from.rotated(up, from.signed_angle_to(to, up) * share)


# Whoever walks out again through the open doors has changed their mind.
func _try_doors(delta: float) -> void:
	var run: Dictionary = runs.get(_stop, {})
	var out := _cabin.spot.y * -_forward()
	var wants := _wish().y * -_forward() > 0.6
	_pushed = _pushed + delta if wants and out > Cabin.END - 0.05 and absf(_cabin.spot.x) < 0.5 and run.get("phase") == Desk.Phase.BOARDING else 0.0
	if _pushed > THROUGH:
		_get_off()
		_step_out()


# Back on the platform, from wherever they are in the bay.
func _step_out(at_once := false) -> void:
	_leave_cabin()
	_boarded_at = _here()
	_facing = -_player.global_basis.z
	_step_time = OUT_AT_ONCE if at_once else clampf(_boarded_at.distance_to(Sites.platform_of(_stop, _from_hub, Net.local_id)) / WALK, STEP_LEAST, STEP_OUT)
	_go_on(Leg.LEAVING)


func _go_out() -> void:
	var out := Sites.bay_of(_stop, _from_hub)
	var door := out * Vector3(0, 0.03, Sites.SCREEN)
	var goal := Sites.platform_of(_stop, _from_hub, Net.local_id)
	_step_along(door, goal, (out.affine_inverse() * _boarded_at).z > Sites.SCREEN)


# From here on they walk about in the pod. `going` is how they came in.
func _find_feet(going: Vector3) -> void:
	_frame = _pod_now().global_transform.orthonormalized()
	_cabin = Cabin.new()
	var at := _frame.affine_inverse() * _player.global_position
	_cabin.spot = Cabin.room_at(Vector2(at.x, at.z))
	var way := _frame.basis.inverse() * going
	_cabin.way = Vector2(way.x, way.z).limit_length(Cabin.BRISK)
	var ahead := _frame.basis.inverse() * _facing
	_cabin.yaw = atan2(-ahead.x, -ahead.z)
	_turn_left = 0.0
	_turn_for = 0.0
	_pushed = 0.0
	_player.humanoid.carrier = _pod_now()


# On the ground again, or down.
func _leave_cabin() -> void:
	if _cabin == null:
		return
	_cabin = null
	_pull = 0.0
	_player.humanoid.carrier = null
	Cabin.pose(_player.humanoid, Cabin.Sit.NO)
	if _player.camera_rig:
		_player.camera_rig.stand_free()
		_player.camera_rig.set_move_tech(0.0, 0.0)
		_player.camera_rig.ride_sway = Vector3.ZERO


# The one that they stand in.
func _pod_now() -> Pod:
	return _ridden if leg == Leg.RIDING else _bay(_stop, _from_hub if leg == Leg.BOARDING else not _from_hub)["pod"]


# Where the keys send them, against the pod.
func _wish() -> Vector2:
	if not _keys_ours():
		return Vector2.ZERO
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var ahead: Vector3 = _player.cam_forward.slide(_frame.basis.y).normalized()
	var way: Vector3 = _frame.basis.inverse() * (ahead.cross(_frame.basis.y) * input.x - ahead * input.y)
	return Vector2(way.x, way.z)


# One step in the pod, which is at `spot` by now, in world metres. It takes them and their view along,
# and in it they go where they like.
func _walk_in(delta: float, spot: Transform3D) -> void:
	var frame := (_zone.global_transform * spot).orthonormalized()
	var rig: Node3D = _player.camera_rig
	_put(_zone.to_local(frame * Cabin.place(_cabin.spot)))
	if rig:
		rig.turn_with(frame.basis * _frame.basis.inverse(), frame.basis.y)
	else:
		_player.look_yaw += (_frame.basis.z).signed_angle_to(frame.basis.z, Vector3.UP)
	_frame = frame
	var before := _cabin.sit
	if before == Cabin.Sit.SITS and _keys_ours() and _cabin.age > 0.2 and (Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("interact")):
		_cabin.rise()
	_cabin.tick(delta, _wish(), Input.is_action_pressed("sprint"), _others(false))
	_player.global_position = frame * Cabin.place(_cabin.spot)
	_facing = frame.basis * (Basis(Vector3.UP, _cabin.yaw) * Vector3.FORWARD)
	_gait = frame.basis * Vector3(_cabin.way.x, 0, _cabin.way.y) if _cabin.sit == Cabin.Sit.NO else Vector3.ZERO
	Cabin.pose(_player.humanoid, _cabin.sit)
	_step_sounds(delta)
	if before == Cabin.Sit.NO and _cabin.sit == Cabin.Sit.DOWN:
		_look_from(_cabin.bench)
	_sway(delta)
	if rig == null:
		return
	rig.set_move_tech(Cabin.LOW * _cabin.lowered(), 0.0)
	if _turn_for > 0.0:
		var share := minf(delta / _turn_for, 1.0)
		rig.yaw = wrapf(rig.yaw + _turn_left * share, -PI, PI)
		_player.look_yaw = rig.yaw
		_turn_left -= _turn_left * share
		_turn_for -= delta


# Somebody who sits down comes to look across the pod. From behind them the glass is in the way of
# that, so the view goes along the pod then, with the longer part of it behind.
func _look_from(k: int) -> void:
	var rig: Node3D = _player.camera_rig
	if rig == null:
		return
	var at := Cabin.seat_spot(k)
	var ahead := Vector3(-signf(at.x), 0, 0)
	if not rig.first_person:
		ahead = Vector3(-signf(at.x) * 0.12, 0, signf(at.y)).normalized()
	_turn_left = _player.cam_forward.slide(_frame.basis.y).signed_angle_to(_frame.basis * ahead, _frame.basis.y)
	_turn_for = TURN_ROUND


# They lean against the pull as the pod gathers speed and loses it, and the view gives way a little.
func _sway(delta: float) -> void:
	var run: Dictionary = runs.get(_stop, {})
	var pull := 0.0
	if leg == Leg.RIDING and not run.is_empty():
		pull = Route.pull_at(_stop, run["age"] - Desk.SWING) * _forward()
	_pull = lerpf(_pull, pull, 1.0 - exp(-6.0 * delta))
	_player.humanoid.sway = lean_of(_pull, _cabin.yaw, _cabin.sit)
	if _player.camera_rig:
		_player.camera_rig.ride_sway = _frame.basis.z * -_pull * GIVE * float(Settings.get_value("bob"))


## How a body that faces `yaw` leans against a pull along the pod.
static func lean_of(pull: float, yaw: float, sit: int) -> Vector2:
	var to := Basis(Vector3.UP, -yaw) * Vector3(0, 0, pull * BRACE * (1.0 if sit == Cabin.Sit.NO else 0.4))
	return Vector2(to.z, -to.x)


# On a voice of this node. One in the world would be left behind on the way.
func _step_sounds(delta: float) -> void:
	var pace := _gait.length()
	if pace < 0.55:
		_walked = STRIDE * 0.6
		return
	_walked += pace * delta
	if _walked >= STRIDE:
		_walked = fmod(_walked, STRIDE)
		WorldSfx.step_aboard(pace, 0.0)


# How loud and how high it is follows the speed.
func _hum(delta: float) -> void:
	if _rush == null:
		return
	var run: Dictionary = runs.get(_stop, {})
	var fast := 0.0
	if leg == Leg.RIDING and not run.is_empty():
		fast = clampf(Route.speed_at(_stop, run["age"] - Desk.SWING) / Route.top_speed(_stop), 0.0, 1.0)
	for voice: AudioStreamPlayer in [_rush, _drive]:
		var level := linear_to_db(maxf(sqrt(fast), 0.001)) + (-13.0 if voice == _rush else -20.0)
		voice.volume_db = lerpf(voice.volume_db, level, 1.0 - exp(-9.0 * delta))
		voice.pitch_scale = lerpf(0.6, 1.1, fast) if voice == _rush else lerpf(0.5, 1.7, fast)
		if voice.playing != (leg == Leg.RIDING or voice.volume_db > -50.0):
			voice.playing = not voice.playing


func _ride_along(delta: float) -> void:
	_walk_in(delta, _ridden.transform)
	if _rig:
		_rig.follow(Desk.metres(_stop, runs[_stop]["age"]) if runs.has(_stop) else Route.length_of(_stop))


func _put(spot: Vector3) -> void:
	var to: Vector3 = _zone.to_global(spot)
	var by := to - _player.global_position
	_player.global_position = to
	# The camera would trail behind at this speed.
	if _player.camera_rig:
		_player.camera_rig._follow += by


func _pull_away() -> void:
	_ridden = _bay(_stop, _from_hub)["pod"]
	_rig = Ride.new()
	add_child(_rig)
	_rig.lay(_stop, _from_hub, Vaults.tint_of(_stop))
	_show_ends(false)
	_play("hum", -9.0)
	left.emit(_stop, _from_hub)
	if _cabin == null:
		_put(_way_in())
		_find_feet(Vector3.ZERO)
	_go_on(Leg.RIDING)


# The dark at the end of the bay's own rings, which is not there for whoever drives on.
func _show_ends(on: bool) -> void:
	for in_hub: bool in [true, false]:
		_bay(_stop, in_hub)["fixed"].get_node(^"Tunnel/End").visible = on


func _drop_rig() -> void:
	if _rig:
		_rig.queue_free()
		_show_ends(true)
	_rig = null


func _step_free() -> void:
	leg = Leg.NONE
	_just_in = true
	_drop_rig()
	var going := _gait
	if _cabin.sit != Cabin.Sit.NO:
		_put(Sites.docked(_stop, not _from_hub) * Cabin.place(Cabin.room_at(_cabin.spot)))
	_leave_cabin()
	_player.let_go(going)
	_host._snap_footing()
	var in_hub := not _from_hub
	hud.toast(Sites.HUB_NAME if in_hub else "%s  ·  Stairs to the surface" % Sites.name_of(_stop), Vaults.tint_of(_stop))
	arrived.emit(_stop, in_hub)


# They went down, or a match took them. Whoever was under way lies on the platform ahead, where
# friends can reach them. The pod goes on without them.
func _break_off() -> void:
	var away := under_way()
	leg = Leg.NONE
	_leave_cabin()
	_drop_rig()
	_get_off()
	if not away or _player.in_match:
		return
	_player.global_position = _host._open_ground(Sites.platform_of(_stop, not _from_hub, Net.local_id))
	_player.velocity = Vector3.ZERO
	_host._snap_footing()
	_player.force_update_transform()
	_player.reset_physics_interpolation()
	if _player.camera_rig:
		_player.camera_rig._follow = _player.global_position
		_player.camera_rig._apply()  # The picture is drawn before its next turn.
		_player.camera_rig.reset_physics_interpolation()


# What player.gd asks of whatever has hold of somebody

func carry(_delta: float) -> Vector3:
	return _facing


func floor_up() -> Vector3:
	return _frame.basis.y if _cabin else Vector3.UP


## How they walk, whatever the pod does.
func gait() -> Vector3:
	return _gait


## Where they are in the pod, for the others.
func net_pose() -> Dictionary:
	return {"cab": _cabin.pack()} if _cabin else {}


func footed() -> bool:
	return true


# On the server

## In every step, before the zombies choose whom to follow.
func serve_tick(delta: float) -> void:
	var people := {}
	for rec: Dictionary in _host._by_id.values():
		var id := int(rec["id"])
		if not is_instance_valid(rec.get("body")):
			continue
		if rec.get("downed", false) or _host.shared.matches.spared(id):
			_set_off(rec)
		elif _host._rider_seat(id) < 0:
			people[id] = _zone.to_local(rec["body"].global_position)
	for row in desk.tick(delta, people):
		var rec: Dictionary = _host._by_id.get(row[0], {})
		if not rec.is_empty():
			_stand(rec, Sites.docked(row[1], row[2]) * _spot_in_pod(rec, row[3]))
			# A slow game shows them on the way for a moment longer.
			rec["pod_due"] = {"at": rec["body"].global_position, "until": Time.get_ticks_msec() + LATE_MS}
	for rec: Dictionary in _host._by_id.values():
		var ride := desk.ride_of(int(rec["id"]))
		var spot := Vector3.INF if ride.is_empty() else desk.spot_of(int(rec["id"]), _spot_in_pod(rec, ride["seat"]))
		rec["in_pod"] = spot.is_finite()
		if rec.get("downed", false) and is_instance_valid(rec.get("body")):
			_lift_off_track(rec)
		if rec["in_pod"] and is_instance_valid(rec.get("body")):
			rec["body"].global_position = _zone.to_global(spot)
			rec["last_pose"] = rec["body"].global_position


	if not desk.runs.is_empty():
		_clear_tracks(_host._zombies.values())


# Where somebody is in their pod: where they have walked to, or the place that a game from before that
# could be done shows them in.
func _spot_in_pod(rec: Dictionary, seat: int) -> Vector3:
	var row := Cabin.read(rec.get("pose", {}).get("cab"))
	return Sites.seat(seat) if row.is_empty() else Cabin.place(row["spot"])


# Somebody who lies where the pods drive.
func _lift_off_track(rec: Dictionary) -> void:
	for i: int in desk.runs:
		for in_hub: bool in [true, false]:
			if desk.runs[i]["phase"] == Desk.Phase.RUN and Sites.on_track(i, in_hub, _zone.to_local(rec["body"].global_position)):
				_stand(rec, Sites.platform_of(i, in_hub, int(rec["id"])))


## They have left the game.
func gone(who: int) -> void:
	desk.leave(who)


# Off the pod: on the platform ahead if it has left.
func _set_off(rec: Dictionary) -> void:
	var ride := desk.ride_of(int(rec["id"]))
	if ride.is_empty():
		return
	desk.step_off(int(rec["id"]))
	if ride["run"]["phase"] == Desk.Phase.RUN and rec.get("downed", false):
		_stand(rec, Sites.platform_of(ride["i"], not ride["from_hub"], int(rec["id"])))


func _stand(rec: Dictionary, spot: Vector3) -> void:
	rec["body"].global_position = _zone.to_global(spot)
	rec["last_pose"] = rec["body"].global_position
	rec["travel_grace"] = Time.get_ticks_msec() + WorldNet.TRAVEL_GRACE_MS


## Where a rider really is, whatever their own game says: in the pod, or at the platform until their
## game has brought them there too.
func true_place(rec: Dictionary, said: Vector3) -> Vector3:
	if rec.get("in_pod", false):
		return rec["body"].global_position
	var due: Dictionary = rec.get("pod_due", {})
	if due.is_empty():
		return said
	if said.distance_to(due["at"]) < LANDED or rec["body"].global_position.distance_to(due["at"]) > 1.0:
		rec.erase("pod_due")
		return said
	if Time.get_ticks_msec() > due["until"]:
		# Their game is told where they are, as for any other jump.
		rec.erase("pod_due")
		rec["travel_grace"] = 0
		return said
	return due["at"]


## Where the ground has to be ready for those who are under way.
func grounds() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for i: int in desk.runs:
		if desk.runs[i]["phase"] == Desk.Phase.RUN:
			var at := Sites.docked(i, false).origin
			spots.append(Vector2(at.x, at.z))
	return spots


## Somebody boards, or gets off before the doors have closed.
func handle_pod(rec: Dictionary, data: Dictionary) -> void:
	if rec.get("body") == null:
		return
	if data.has("off"):
		var ride := desk.ride_of(int(rec["id"]))
		_set_off(rec)
		if not ride.is_empty() and ride["run"]["phase"] == Desk.Phase.RUN and not rec.get("downed", false):
			_stand(rec, Sites.platform_of(ride["i"], ride["from_hub"], int(rec["id"])))
	elif Desk._number(data.get("i")) and not rec.get("downed", false) and _host._rider_seat(int(rec["id"])) < 0:
		desk.ask(int(rec["id"]), int(data["i"]), data.get("hub") == true, _zone.to_local(rec["body"].global_position))


## A game from before the pods were shared asks to leave: from the hub to any stop, and from a
## station only to the hub. It shows a ride of its own, and is at the other end at once.
func handle(rec: Dictionary, data: Dictionary) -> void:
	var body: Node3D = rec.get("body")
	if body == null or not data.get("to") is String or rec.get("downed", false) or _host._rider_seat(int(rec["id"])) >= 0:
		return
	var way := way_for(_zone.to_local(body.global_position), data["to"])
	if way.is_empty():
		return
	var others: Array[Vector3] = []
	for other: Dictionary in _host._players.values():
		if other["id"] != rec["id"] and is_instance_valid(other.get("body")):
			others.append(_zone.to_local(other["body"].global_position))
	var seat := Sites.free_seat(way["i"], way["in_hub"], others)
	_stand(rec, Sites.arrival_of(way["i"], way["in_hub"], seat))
	_host._link.send_to(rec["peer"], {"op": "ow_transit", "to": data["to"], "seat": seat}, true)


## Where somebody at this place would come out who asks for this stop: {i, in_hub}, or nothing.
static func way_for(spot: Vector3, to: String) -> Dictionary:
	if to == Sites.HUB_ID:
		var from := Sites.bay_at(spot, Desk.SLACK)
		return {"i": from["i"], "in_hub": true} if not from.is_empty() and not from["in_hub"] else {}
	var i := Sites.by_id(to)
	return {"i": i, "in_hub": false} if i >= 0 and Vaults.inside(spot) else {}


# For the maps

## Every way down to a pod: {at: world x and z, name, tint}.
func map_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not Net.using_dedicated or Net.vaults:
		for i in Sites.count():
			var at := Sites.frame_of(i).origin
			rows.append({"at": Vector2(at.x, at.z), "name": Sites.name_of(i), "tint": Vaults.tint_of(i)})
	return rows


func _play(cue: String, level: float) -> void:
	for voice in _voices:
		if not voice.playing:
			voice.stream = Sounds.cue(cue)
			voice.volume_db = level
			voice.play()
			return


# At a platform, for whoever is near enough to hear it.
func _sound(i: int, in_hub: bool, cue: String, level: float) -> void:
	var gap := _here().distance_to(Sites.bay_of(i, in_hub).origin)
	if gap < NEAR and (not busy or i == _stop):
		_play(cue, level - gap * 0.7)
