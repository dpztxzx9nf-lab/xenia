extends Node3D
## The pod network. The Vault Hub has one bay for each public stop, with the pod for it standing
## in it, and every stop has a station under it with stairs to the street and the pod back. A
## press of the key at a pod's doors boards it and it leaves at once: there is nothing to pick.
##
## The ride is real. The pod drives off into its own tunnel with the rider standing in it, and
## comes in at the other end in the same way. Between the two, where the stops are kilometres
## apart, the tunnel comes past the pod instead, while the ground over the stop is loaded.
##
## In the shared world the server says first whether somebody may leave, as it also checks how far
## people can have walked. The others see them at the stop from then on. Player bases are never on
## the network. This node lies over the zone, and transit_sites.gd says where everything is.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Build := preload("res://scripts/tunnel_transit/transit_build.gd")
const Pod := preload("res://scripts/tunnel_transit/transit_pod.gd")
const Ride := preload("res://scripts/tunnel_transit/transit_ride.gd")
const Hud := preload("res://scripts/world_gen/loot_hud.gd")
const Sounds := preload("res://scripts/tunnel_transit/transit_sounds.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")

const RED := Color("F2776B")
const ANSWER := 2.5  # Seconds that the server has to let a pod leave.
const SLACK := 2.5  # Someone else's place arrives a little late.
const STEP_IN := 0.55
const AWAY := 2.1  # From the bay to full speed, and from there into the other one.
const BETWEEN := 2.0  # At least so long at full speed,
const TOO_LONG := 9.0  # and at most, however slow the ground is.
const SPEED := 2.0 * (Sites.CRUISE - Sites.POD) / AWAY
const DARKEN := 0.45  # Seconds for the platform to be lost in the dark behind, or come out of it.
const NEAR := 26.0  # From here on the inside of a station is there to be seen.

enum Leg { NONE, BOARDING, CLOSING, AWAY, BETWEEN, IN, OPENING }

signal left(i: int, from_hub: bool)
signal arrived(i: int, in_hub: bool)

var hud: Hud
var leg := Leg.NONE
## True from the press of the key until the rider has their own feet again.
var busy: bool:
	get:
		return leg != Leg.NONE

## By station: {root, fixed, pod}. The hub's own, and the ones under the stops.
var hub_bays: Array[Dictionary] = []
var bays: Array[Dictionary] = []

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _serves := false
var _hub: Node3D
var _unders: Array[Node3D] = []
var _stop := -1
var _from_hub := true
var _seat := 0
var _asked := 0
var _answer: Dictionary = {}
var _age := 0.0  # Of this leg.
var _swapped := false
var _boarded_at := Vector3.ZERO  # In the bay's own space.
var _turn_left := 0.0
var _rig: Ride
var _dark: MeshInstance3D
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


func _ready() -> void:
	global_transform = _zone.global_transform
	_hub = Node3D.new()
	_hub.name = "HubBays"
	add_child(_hub)
	for i in Sites.count():
		hub_bays.append(_make_bay(_hub, i, true))
		_make_station(i)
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
	Net.world_event.connect(_on_world_event)
	Settings.changed.connect(_apply_settings)
	if _host.field_hud:
		for row in map_rows():
			_host.field_hud.stations.append(row["at"])


func _exit_tree() -> void:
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
	pod.position.z = Sites.POD
	pod.open(true, true)
	root.add_child(pod)
	return {"root": root, "fixed": fixed, "pod": pod}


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
	_hub.visible = Vaults.inside(spot)
	for i in _unders.size():
		var at := Sites.into(i, spot)
		_unders[i].visible = absf(at.x) < NEAR and at.z > -NEAR and at.z < Sites.HALL.end.y + Sites.TUNNEL + 10.0 and at.y > -30.0 and at.y < NEAR
	# bunker_vaults.gd and tunnel_vaults.gd have already set this for their own.
	var i := Sites.inside(spot)
	if i >= 0:
		var deep := Sites.depth_in(i, spot)
		_zone.atmosphere.shade = maxf(_zone.atmosphere.shade, deep)
		_zone.atmosphere.bounce = maxf(_zone.atmosphere.bounce, deep * 0.9)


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
	var at := Sites.bay_at(_here()) if free and not busy else {}
	if at.is_empty():
		if _just_in and free and not busy:
			_just_in = false
			_tell(_set_now())
		hud.offer("", "")
		return
	var i: int = at["i"]
	if _just_in:
		# Step out first, so that a second press does not take them straight back.
		_just_in = _in_pod(i, at["in_hub"])
		if _just_in:
			hud.offer("", "")
			return
		_tell(_set_now())
	hud.offer(key, "Board Pod: Ride to %s" % Sites.goal_of(i, at["in_hub"]), Vaults.tint_of(i), Vaults.far_words(i, not at["in_hub"]).capitalize().replace("Km", "km"))
	if pressed:
		hud.offer("", "")
		board(i, at["in_hub"])


func _in_pod(i: int, in_hub: bool) -> bool:
	return (Sites.bay_of(i, in_hub).affine_inverse() * _here()).z > Sites.SCREEN


# A ride

## Step into the pod of this bay and go. False if they cannot just now.
func board(i: int, from_hub: bool) -> bool:
	if busy or i < 0 or _player.dying or _player.in_match:
		return false
	if Net.using_dedicated and not Net.vaults:
		hud.toast("The pods are not running on this server yet", RED)
		return false
	if _host._riding():
		return false
	if _host._carrying():
		hud.toast("Set the crate down first", RED)
		return false
	if not _player.hold_to(self):
		return false
	_stop = i
	_from_hub = from_hub
	_seat = 0
	_answer = {}
	_swapped = false
	_boarded_at = _bay_now().affine_inverse() * _here()
	_turn_left = wrapf(_yaw_of(_bay_now().basis.z) - _player.look_yaw, -PI, PI)
	_go_on(Leg.BOARDING)
	_player.velocity = Vector3.ZERO
	if Net.using_dedicated:
		_asked = Time.get_ticks_msec()
		Net.send({"op": "ow_transit", "to": String(Vaults.STATIONS[i]["id"]) if from_hub else Sites.HUB_ID})
	else:
		_seat = Sites.free_seat(i, not from_hub, _others(), Net.slot)
		_answer = {"ok": true}
	return true


## Where the ground has to be ready before the pod can come in, in world metres, or infinite.
func ground_ahead() -> Vector3:
	return Sites.arrival_of(_stop, not _from_hub, _seat) if leg in [Leg.AWAY, Leg.BETWEEN] else Vector3.INF


## Where the others see somebody who is under way: at the stop, where the server has them too.
func shown_at() -> Vector3:
	return Sites.arrival_of(_stop, not _from_hub, _seat) if leg > Leg.BOARDING else _here()


func _go_on(to: Leg) -> void:
	leg = to
	_age = 0.0


func _bay_now() -> Transform3D:
	return Sites.bay_of(_stop, _from_hub != _swapped)


func _set_now() -> Dictionary:
	return (hub_bays if _from_hub != _swapped else bays)[_stop]


static func _yaw_of(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


## Everybody else in this world.
func _others() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for friend: Node3D in _host.remotes.values():
		found.append(_zone.to_local(friend.global_position))
	return found


func _physics_process(delta: float) -> void:
	if not busy:
		return
	if _player.traversal != self:
		_break_off()
		return
	_age += delta
	match leg:
		Leg.BOARDING:
			_step_in(delta)
		Leg.CLOSING:
			_place(Sites.POD)
			if _age >= Pod.SWING:
				_pull_away()
		Leg.AWAY:
			var part := minf(_age / AWAY, 1.0)
			_place(lerpf(Sites.POD, Sites.CRUISE, part * part))
			_dim((_age - AWAY + DARKEN) / DARKEN)
			if part >= 1.0:
				_run_between()
		Leg.BETWEEN:
			_place(Sites.CRUISE)
			_between()
		Leg.IN:
			var part := maxf(1.0 - _age / AWAY, 0.0)
			_place(lerpf(Sites.POD, Sites.CRUISE, part * part))
			_dim(1.0 - _age / DARKEN)
			if part <= 0.0:
				_dock()
		Leg.OPENING:
			_place(Sites.POD)
			if _age >= Pod.SWING:
				_step_free()


func _step_in(delta: float) -> void:
	var share := smoothstep(0.0, 1.0, minf(_age / STEP_IN, 1.0))
	# Through the doorway first, then to their own place.
	var goal := _seat_at(Sites.POD)
	var door := Vector3(0, 0.03, Sites.SCREEN)
	var at := _boarded_at.bezier_interpolate(door, door, goal, share) if _boarded_at.z < Sites.SCREEN else _boarded_at.lerp(goal, share)
	_put(_bay_now() * at)
	var turn := _turn_left * minf(delta / maxf(STEP_IN - _age + delta, delta), 1.0)
	_turn_left -= turn
	_turn_view(turn)
	if _age < STEP_IN:
		return
	if not _answer.is_empty():
		var told: Variant = _answer.get("seat")
		if told is int or told is float:
			_seat = int(told)
		_set_now()["pod"].open(false)
		_play("door", -4.0)
		_go_on(Leg.CLOSING)
	elif Time.get_ticks_msec() - _asked > ANSWER * 1000.0:
		leg = Leg.NONE
		_just_in = false
		_player.let_go(Vector3.ZERO)
		hud.toast("The pod will not leave. Try again", RED)


func _seat_at(z: float) -> Vector3:
	var place := Sites.SEATS[posmod(_seat, Sites.SEATS.size())]
	# The same place in the pod at both ends, although it comes in the other way round.
	return Vector3(place.x, 0.03, z + place.y)


# The pod and whoever is in it.
func _place(z: float) -> void:
	var set := _set_now()
	set["pod"].position.z = z
	var goal := _seat_at(z)
	_put(_bay_now() * goal)
	if _rig:
		_rig.pod_at = z


func _put(spot: Vector3) -> void:
	var to: Vector3 = _zone.to_global(spot)
	var by := to - _player.global_position
	_player.global_position = to
	# The camera would trail behind at this speed.
	if _player.camera_rig:
		_player.camera_rig._follow += by


func _turn_view(by: float) -> void:
	_player.look_yaw += by
	if _player.camera_rig:
		_player.camera_rig.yaw += by


func _pull_away() -> void:
	var set := _set_now()
	set["pod"].set_solid(false)
	_rig = Ride.new()
	add_child(_rig)
	_rig.lie_at(_bay_now(), false)
	_rig.pod_at = Sites.POD
	_tunnel_of(set).visible = false
	_dark = MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * Sites.TUBE * 2.0
	_dark.mesh = sheet
	var coat := Boot.unshaded(Color("0A1115"))
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dark.material_override = coat
	_dark.position = Vector3(0, Sites.TUBE_RISE, Sites.SCREEN + 0.4)
	_dark.visible = false
	_rig.add_child(_dark)
	_play("hum", -5.0)
	_play("whoosh", -7.0)
	left.emit(_stop, _from_hub)
	_go_on(Leg.AWAY)


static func _tunnel_of(set: Dictionary) -> Node3D:
	return set["fixed"].get_node(^"Tunnel")


# How dark it is at the platform.
func _dim(part: float) -> void:
	_dark.visible = part > 0.0
	(_dark.material_override as StandardMaterial3D).albedo_color.a = clampf(part, 0.0, 1.0)


func _run_between() -> void:
	_set_now()["fixed"].visible = false
	_dark.visible = false
	_rig.way = 1.0
	_rig.speed = SPEED
	_rig.gone = 0.0
	_rig.lie_at(_bay_now(), true)
	_go_on(Leg.BETWEEN)


func _between() -> void:
	var past := _rig.just_whole()
	if not _swapped:
		var goal := ground_ahead()
		if _age >= BETWEEN * 0.5 and (_zone.is_solid(goal.x, goal.z) or _age > TOO_LONG):
			_swap()
	elif _age >= BETWEEN and past >= 0.0:
		# The rings lie as they do in the bay, so the pod can move again.
		_rig.lie_at(_bay_now(), false)
		_set_now()["fixed"].visible = true
		_tunnel_of(_set_now()).visible = false
		_go_on(Leg.IN)
		_age = minf(past / SPEED, 0.1)
		_dim(1.0)
		_play("whoosh", -10.0)


# From the one end to the other, while there is nothing to see but tunnel.
func _swap() -> void:
	var before := _bay_now().basis.z
	var set := _set_now()
	_put_back(set)
	_swapped = true
	var after := -_bay_now().basis.z
	set = _set_now()
	set["fixed"].visible = false
	set["pod"].open(false, true)
	# It says where it is bound for until they step out, and then where it goes next.
	set["pod"].tell(Sites.goal_of(_stop, _from_hub))
	set["pod"].set_solid(false)
	set["pod"].position.z = Sites.CRUISE
	_host._open_ground(_bay_now() * _seat_at(Sites.CRUISE))
	_place(Sites.CRUISE)
	_turn_view(before.signed_angle_to(after, Vector3.UP))
	_player.rotation.y = _player.look_yaw
	# In the same rings as before, seen from the other end.
	_rig.gone += 2.0 * (Sites.CRUISE - Build.FIRST)
	_rig.way = -1.0
	_rig.lie_at(_bay_now(), true)
	_host._snap_footing()
	_settle(set)


# Everything stands where it was put, without a slide from where it was.
func _settle(set: Dictionary) -> void:
	_player.force_update_transform()
	_player.reset_physics_interpolation()
	set["pod"].reset_physics_interpolation()
	if _player.camera_rig:
		_player.camera_rig._follow = _player.global_position
		_player.camera_rig._apply()  # It has had its turn, and the picture is drawn before the next.
		_player.camera_rig.reset_physics_interpolation()


# The bay as it is when nobody rides.
func _put_back(set: Dictionary) -> void:
	set["fixed"].visible = true
	_tunnel_of(set).visible = true
	var pod: Pod = set["pod"]
	pod.position.z = Sites.POD
	pod.set_solid(true)
	pod.open(true, true)
	_tell(set)
	pod.reset_physics_interpolation()


# Where its pod goes next.
func _tell(set: Dictionary) -> void:
	var in_hub := hub_bays.has(set)
	set["pod"].tell(Sites.goal_of((hub_bays if in_hub else bays).find(set), in_hub))


func _dock() -> void:
	_drop_rig()
	var set := _set_now()
	_tunnel_of(set).visible = true
	set["pod"].set_solid(true)
	set["pod"].open(true)
	_play("door", -3.0)
	_go_on(Leg.OPENING)


func _drop_rig() -> void:
	if _rig:
		_rig.queue_free()
	_rig = null
	_dark = null


func _step_free() -> void:
	leg = Leg.NONE
	_just_in = true
	_player.let_go(Vector3.ZERO)
	var in_hub := not _from_hub
	hud.toast(Sites.HUB_NAME if in_hub else "%s  ·  Stairs to the surface" % Sites.name_of(_stop), Vaults.tint_of(_stop))
	arrived.emit(_stop, in_hub)


# They went down under way, or a match took them. The pod still gets where it was going.
func _break_off() -> void:
	var under_way := leg > Leg.CLOSING or Net.using_dedicated and leg > Leg.BOARDING
	leg = Leg.NONE
	_drop_rig()
	_put_back(hub_bays[_stop])
	_put_back(bays[_stop])
	if not under_way or _player.in_match:
		return
	_player.global_position = _host._open_ground(Sites.arrival_of(_stop, not _from_hub, _seat))
	_player.velocity = Vector3.ZERO
	_host._snap_footing()
	_settle(bays[_stop])


# What player.gd asks of whatever has hold of somebody

func carry(_delta: float) -> Vector3:
	return Basis(Vector3.UP, float(_player.look_yaw)) * Vector3.FORWARD


func footed() -> bool:
	return true


# On the server

## Somebody asks to leave: from the hub to any stop, and from a station only to the hub.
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
	body.global_position = _zone.to_global(Sites.arrival_of(way["i"], way["in_hub"], seat))
	rec["last_pose"] = body.global_position
	rec["travel_grace"] = Time.get_ticks_msec() + WorldNet.TRAVEL_GRACE_MS
	_host._link.send_to(rec["peer"], {"op": "ow_transit", "to": data["to"], "seat": seat}, true)


## Where somebody at this place would come out who asks for this stop: {i, in_hub}, or nothing.
static func way_for(spot: Vector3, to: String) -> Dictionary:
	if to == Sites.HUB_ID:
		var from := Sites.bay_at(spot, SLACK)
		return {"i": from["i"], "in_hub": true} if not from.is_empty() and not from["in_hub"] else {}
	var i := Sites.by_id(to)
	return {"i": i, "in_hub": false} if i >= 0 and Vaults.inside(spot) else {}


func _on_world_event(data: Dictionary) -> void:
	if Net.using_dedicated and data.get("op") == "ow_transit" and leg == Leg.BOARDING:
		_answer = data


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
