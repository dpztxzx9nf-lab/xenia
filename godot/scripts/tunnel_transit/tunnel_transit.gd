extends Node3D
## Public Boring-style pod network: walk to a station terminal, pick a public stop, ride a
## lit tube, and step out when the destination doors open. Player bases are never on the board.
##
## This node lies over the zone. Existing vault hatches stay the walking way down; these
## terminals are the fast ride between public stations.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const StationMesh := preload("res://scripts/tunnel_transit/transit_mesh.gd")
const Hud := preload("res://scripts/tunnel_transit/transit_hud.gd")
const Sounds := preload("res://scripts/tunnel_transit/transit_sounds.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")

const RED := Color("F2776B")
const CYAN := Color("7FE0E6")
const RIDE := 1.6
const ANSWER := 2.5

var view: StationMesh
var hud: Hud
var busy := false

var _host: Node
var _zone: Node3D
var _player: CharacterBody3D
var _serves := false
var _answer: Dictionary = {}
var _from := -1
var _voice: AudioStreamPlayer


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
	view = StationMesh.new()
	view.setup(not _serves)
	add_child(view)
	if _serves:
		return
	hud = Hud.new()
	add_child(hud)
	Sounds.ready_all()
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	add_child(_voice)
	Net.world_event.connect(_on_world_event)


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func ui_open() -> bool:
	return hud != null and (hud.board_open or busy)


func offered() -> String:
	return hud.offered() if hud else ""


func station_ids() -> PackedStringArray:
	return Sites.ids()


func stations() -> Array[Dictionary]:
	return Sites.STATIONS.duplicate()


func tick(free: bool, key: String, pressed: bool) -> void:
	if _serves or hud == null:
		return
	if busy:
		hud.offer("", "")
		return
	if hud.board_open:
		hud.offer(key, "Ride to %s    ‹ › choose    crouch closes" % Sites.name_of(hud.chosen()), CYAN)
		if pressed:
			_confirm_board()
		return
	if not free or _player.dying:
		hud.offer("", "")
		return
	var spot: Vector3 = _zone.to_local(_player.global_position)
	var i := Sites.nearest(spot)
	if i < 0:
		hud.offer("", "")
		return
	hud.offer(key, "Tunnel Transit: Pick a Station", CYAN)
	if pressed:
		hud.offer("", "")
		_from = i
		hud.show_board(i)
		hud.ready_ride()
		_player.overlay_locked = true


func travel_to(id: String) -> void:
	var dest := Sites.by_id(id)
	if dest < 0 or busy or _player == null or _player.dying:
		return
	var here := Sites.nearest(_zone.to_local(_player.global_position))
	if here < 0:
		if hud:
			hud.toast("Stand at a public tunnel terminal", RED)
		return
	_ride(here, dest)


## The board and the ride take the whole screen, so nothing else hears the keys meanwhile.
func _close_board() -> void:
	hud.hide_board()
	hud.offer("", "")
	_player.overlay_locked = false


func _input(event: InputEvent) -> void:
	if hud and hud.board_open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		_close_board()
		get_viewport().set_input_as_handled()


func _confirm_board() -> void:
	var dest := hud.chosen()
	_close_board()
	hud.offer("", "")
	if dest == _from:
		hud.toast("Already at %s" % Sites.name_of(_from), RED)
		return
	_ride(_from, dest)


func _ride(here: int, dest: int) -> void:
	if busy or dest < 0 or dest >= Sites.STATIONS.size() or dest == here:
		return
	if _host._carrying() or _host._riding():
		if hud:
			hud.toast("Step off and set the crate down first", RED)
		return
	busy = true
	if hud:
		hud.hold_ride()
	_answer = {}
	_player.overlay_locked = true
	view.swing(here, true)
	_play("door")
	await get_tree().create_timer(StationMesh.SWING + 0.1).timeout
	if hud:
		hud.show_ride(Sites.name_of(dest))
	_play("hum")
	_play("whoosh")
	await get_tree().create_timer(RIDE).timeout
	if Net.using_dedicated:
		_answer = {}
		Net.send({"op": "ow_transit", "to": String(Sites.STATIONS[dest]["id"])})
		var asked := Time.get_ticks_msec()
		while _answer.is_empty() and Time.get_ticks_msec() - asked < ANSWER * 1000.0:
			await get_tree().process_frame
		if _answer.is_empty() or _player.dying or _player.in_match:
			if hud:
				hud.hide_ride()
				hud.toast("The pod will not leave", RED)
			_player.overlay_locked = false
			busy = false
			return
	if not _player.dying and not _player.in_match:
		var told: Variant = _answer.get("seat")
		var seat: int = int(told) if told is int or told is float else Sites.free_seat(dest, _others(), Net.slot)
		_stand(Sites.arrival_of(dest, seat), Sites.look_of(dest))
		view.swing(dest, true)
		_play("door")
		if hud:
			hud.toast("%s  ·  doors open" % Sites.name_of(dest), CYAN)
	_player.overlay_locked = false
	if hud:
		hud.hide_ride()
	await get_tree().create_timer(0.45).timeout
	view.swing(here, false)
	view.swing(dest, false)
	busy = false


## Everybody else in this world.
func _others() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for friend: Node3D in _host.remotes.values():
		found.append(_zone.to_local(friend.global_position))
	return found


func _stand(spot: Vector3, look: Vector3) -> void:
	_player.global_position = _host._open_ground(spot)
	_player.velocity = Vector3.ZERO
	var yaw := atan2(-look.x, -look.z)
	_player.rotation.y = yaw
	_player.look_yaw = yaw
	if _player.camera_rig:
		_player.camera_rig.yaw = yaw
		_player.camera_rig.reset_physics_interpolation()
	_host._snap_footing()
	_player.force_update_transform()
	_player.reset_physics_interpolation()


func _process(_delta: float) -> void:
	if _serves or view == null or _player == null:
		return
	view.present(_player.global_position)
	if hud and hud.board_open:
		_player.velocity = Vector3.ZERO
		if Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("move_forward"):
			hud.move_pick(-1)
		elif Input.is_action_just_pressed("move_right") or Input.is_action_just_pressed("move_back"):
			hud.move_pick(1)
		if Input.is_action_just_pressed("crouch") or _player.dying or _player.in_match or Boot.map_open:
			_close_board()


func handle(rec: Dictionary, data: Dictionary) -> void:
	var dest := Sites.by_id(String(data.get("to", "")))
	var body: Node3D = rec.get("body")
	if body == null or dest < 0 or rec.get("downed", false) or _host._rider_seat(int(rec["id"])) >= 0:
		return
	var spot: Vector3 = _zone.to_local(body.global_position)
	if Sites.nearest(spot) < 0 and not Vaults.inside(spot) and not Sites.inside_market(spot):
		return
	var others: Array[Vector3] = []
	for other: Dictionary in _host._players.values():
		if other["id"] != rec["id"] and is_instance_valid(other.get("body")):
			others.append(_zone.to_local(other["body"].global_position))
	var seat := Sites.free_seat(dest, others)
	body.global_position = _zone.to_global(Sites.arrival_of(dest, seat))
	rec["last_pose"] = body.global_position
	rec["travel_grace"] = Time.get_ticks_msec() + WorldNet.TRAVEL_GRACE_MS
	_host._link.send_to(rec["peer"], {"op": "ow_transit", "to": String(Sites.STATIONS[dest]["id"]), "seat": seat}, true)


func _on_world_event(data: Dictionary) -> void:
	if Net.using_dedicated and data.get("op") == "ow_transit":
		_answer = data


func _play(cue: String) -> void:
	if _voice == null or WorldSfx.silent:
		return
	_voice.stream = Sounds.cue(cue)
	_voice.play()
