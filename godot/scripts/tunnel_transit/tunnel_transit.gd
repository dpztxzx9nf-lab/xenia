extends Node3D
## The pod network. The Vault Hub has one bay for each public stop, and every stop has a station
## under it with stairs to the street. A pod stands at both ends of each line, and whoever boards one
## sends both off: they change places, each in a tunnel of its own.
##
## The ride is real. The pod goes the whole way under the land with its riders in it, along the line
## that transit_route.gd gives, and everybody sees who is inside and sees it leave and come in. How
## far it is follows from how long ago it left, so it is in the same place in every game.
##
## Who boards what, and when the doors close, is transit_desk.gd's to say: on the dedicated server,
## or in the game that runs the zombies. The others follow what it tells them. Player bases are never
## on the network. This node lies over the zone, and transit_sites.gd says where everything is.

const Aim := preload("res://scripts/aim_use.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")
const Desk := preload("res://scripts/tunnel_transit/transit_desk.gd")
const Build := preload("res://scripts/tunnel_transit/transit_build.gd")
const Pod := preload("res://scripts/tunnel_transit/transit_pod.gd")
const Ride := preload("res://scripts/tunnel_transit/transit_ride.gd")
const Hud := preload("res://scripts/world_gen/loot_hud.gd")
const Sounds := preload("res://scripts/tunnel_transit/transit_sounds.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
## From the glass to the far end of the pod, in the space of a bay.
const DOORS := AABB(Vector3(-Sites.POD_HALF, 0.0, Sites.SCREEN - 0.15), Vector3(Sites.POD_HALF * 2.0, Sites.POD_TALL, Sites.POD + Sites.POD_LONG - Sites.SCREEN + 0.15))

const RED := Color("F2776B")
const ANSWER := 2.5  # Seconds for the desk to give somebody a place.
const STEP_IN := 0.55
const STEP_OUT := 0.4  # Before the pod is out of its bay.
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
var _turn_left := 0.0
var _facing := Vector3.ZERO  # The way that the pod points, as of the last step.
var _ridden: Pod  # What they went in. After the ride it belongs to the bay at the other end.
var _rig: Ride
var _got_off := 0  # When they told the desk so, until it says the same. In ms.
var _just_in := false  # They stand in the pod that brought them, and have not stepped out yet.
var _voices: Array[AudioStreamPlayer] = []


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
	Settings.changed.connect(_apply_settings)
	if _host.field_hud:
		for row in map_rows():
			_host.field_hud.stations.append(row["at"])


func _exit_tree() -> void:
	if _survey >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_survey)
		_survey = -1
	if not _serves:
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


func _process(_delta: float) -> void:
	var spot := _here()
	var near_hub := leg == Leg.RIDING and _metres_from(true) < BEHIND
	_hub.visible = near_hub or Vaults.inside(spot)
	for i in _unders.size():
		var at := Sites.into(i, spot)
		_unders[i].visible = absf(at.x) < NEAR and at.z > -NEAR and at.z < Sites.HALL.end.y + Sites.TUNNEL + 10.0 and at.y > -30.0 and at.y < NEAR \
				or leg == Leg.RIDING and i == _stop and _metres_from(false) < BEHIND
	for pod: Node3D in _pods.get_children():
		pod.visible = pod.position.distance_to(spot) < SEEN
	_seat_friends()
	if _host.field_hud:
		_host.field_hud.riding_to = "Pod to %s" % Sites.goal_of(_stop, _from_hub) if under_way() else ""
	# bunker_vaults.gd and tunnel_vaults.gd have already set this for their own.
	var below := Sites.inside(spot)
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
		var keys_ours: bool = not Boot.map_open and not _player.chat_controls_locked and not _host._screen_open()
		if keys_ours and leg == Leg.BOARDING and _age > THINK and runs.get(_stop, {}).get("phase") == Desk.Phase.BOARDING:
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
	_facing = Sites.docked(i, from_hub).basis.z
	_turn_left = wrapf(_yaw_of(_facing * _forward()) - _player.look_yaw, -PI, PI)
	_player.velocity = Vector3.ZERO
	_go_on(Leg.BOARDING)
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


static func _yaw_of(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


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
					_step_out()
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
		pod = _bay(_stop, _from_hub)["pod"] if _age > STEP_IN * 0.5 else null
	else:
		var at := Sites.bay_at(_here())
		if not at.is_empty() and Sites.in_pod(at["i"], at["in_hub"], _here()) and runs.get(at["i"], {}).get("phase") != Desk.Phase.RUN:
			pod = _bay(at["i"], at["in_hub"])["pod"]
	if pod:
		rig.room = pod
		rig.room_box = Pod.VIEW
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
			continue
		friend.pod = _bay(ride["i"], ride["from_hub"])["pod"]
		friend.pod_seat = Sites.seat(ride["seat"])


# This player's own ride

func _ride(delta: float) -> void:
	if _player.traversal != self:
		_break_off()
		return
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
				_step_out()
			elif not aboard and _age > ANSWER:
				hud.toast("The pod did not answer. Try again", RED)
				_step_out()
		Leg.LEAVING:
			_go_out()
			if _age >= STEP_OUT:
				leg = Leg.NONE
				_just_in = false
				_player.let_go(Vector3.ZERO)
		Leg.RIDING:
			_ride_along()
			if run.is_empty():
				_go_on(Leg.WAITING)
			elif run["steps"] >= 4 and _rig:
				_drop_rig()
		Leg.WAITING:
			# Not with the pod any more: somebody else may send it off already.
			var goal := Sites.arrival_of(_stop, not _from_hub, _seat)
			_put(goal)
			if _zone.is_solid(goal.x, goal.z) or _age > TOO_LONG:
				_step_free()


func _step_in(delta: float) -> void:
	var share := smoothstep(0.0, 1.0, minf(_age / STEP_IN, 1.0))
	# Through the doorway first, then to their own place.
	var out := Sites.bay_of(_stop, _from_hub)
	var goal := Sites.arrival_of(_stop, _from_hub, _seat)
	var door := out * Vector3(0, 0.03, Sites.SCREEN)
	var outside := (out.affine_inverse() * _boarded_at).z < Sites.SCREEN
	_put(_boarded_at.bezier_interpolate(door, door, goal, share) if outside else _boarded_at.lerp(goal, share))
	var turn := _turn_left * minf(delta / maxf(STEP_IN - _age + delta, delta), 1.0)
	_turn_left -= turn
	_turn_view(turn, 0.0)


# Back on the platform, from wherever they are in the bay.
func _step_out() -> void:
	_boarded_at = _here()
	_go_on(Leg.LEAVING)


func _go_out() -> void:
	var out := Sites.bay_of(_stop, _from_hub)
	var door := out * Vector3(0, 0.03, Sites.SCREEN)
	var goal := Sites.platform_of(_stop, _from_hub, Net.local_id)
	var share := smoothstep(0.0, 1.0, minf(_age / STEP_OUT, 1.0))
	var inside := (out.affine_inverse() * _boarded_at).z > Sites.SCREEN
	_put(_boarded_at.bezier_interpolate(door, door, goal, share) if inside else _boarded_at.lerp(goal, share))


# In the pod, at whichever end of the line it is or on the way.
func _ride_along() -> void:
	_put(_ridden.transform * Sites.seat(_seat))
	var way := _ridden.basis.z
	var look := Vector3.FORWARD.rotated(Vector3.UP, _player.look_yaw)
	var flat := Vector3(way.x, 0, way.z).normalized()
	_turn_view(Vector3(_facing.x, 0, _facing.z).signed_angle_to(flat, Vector3.UP), (asin(way.y) - asin(_facing.y)) * look.dot(flat))
	_facing = way
	if _rig:
		_rig.follow(Desk.metres(_stop, runs[_stop]["age"]) if runs.has(_stop) else Route.length_of(_stop))


func _put(spot: Vector3) -> void:
	var to: Vector3 = _zone.to_global(spot)
	var by := to - _player.global_position
	_player.global_position = to
	# The camera would trail behind at this speed.
	if _player.camera_rig:
		_player.camera_rig._follow += by


# Round by so much, and up by so much. The view turns with the pod.
func _turn_view(by: float, up: float) -> void:
	_player.look_yaw += by
	if _player.camera_rig:
		_player.camera_rig.yaw += by
		_player.camera_rig.pitch = clampf(_player.camera_rig.pitch + up, -1.4, 1.4)


func _pull_away() -> void:
	_ridden = _bay(_stop, _from_hub)["pod"]
	_rig = Ride.new()
	add_child(_rig)
	_rig.lay(_stop, _from_hub, Vaults.tint_of(_stop))
	_show_ends(false)
	_play("hum", -5.0)
	left.emit(_stop, _from_hub)
	_go_on(Leg.RIDING)
	_ride_along()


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
	_player.let_go(Vector3.ZERO)
	_host._snap_footing()
	var in_hub := not _from_hub
	hud.toast(Sites.HUB_NAME if in_hub else "%s  ·  Stairs to the surface" % Sites.name_of(_stop), Vaults.tint_of(_stop))
	arrived.emit(_stop, in_hub)


# They went down, or a match took them. Whoever was under way lies on the platform ahead, where
# friends can reach them. The pod goes on without them.
func _break_off() -> void:
	var away := under_way()
	leg = Leg.NONE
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
	return Basis(Vector3.UP, float(_player.look_yaw)) * Vector3.FORWARD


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
			_stand(rec, Sites.arrival_of(row[1], row[2], row[3]))
			# A slow game shows them on the way for a moment longer.
			rec["pod_due"] = {"at": rec["body"].global_position, "until": Time.get_ticks_msec() + LATE_MS}
	for rec: Dictionary in _host._by_id.values():
		var spot := desk.spot_of(int(rec["id"]))
		rec["in_pod"] = spot.is_finite()
		if rec.get("downed", false) and is_instance_valid(rec.get("body")):
			_lift_off_track(rec)
		if rec["in_pod"] and is_instance_valid(rec.get("body")):
			rec["body"].global_position = _zone.to_global(spot)
			rec["last_pose"] = rec["body"].global_position


	if not desk.runs.is_empty():
		_clear_tracks(_host._zombies.values())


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
