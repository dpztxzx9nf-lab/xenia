extends Node3D
## Compound hangout props that actually work: hoop and darts, boombox, camp chair, coffee.

const MeshKit := preload("res://scripts/social_hub/social_hub_mesh.gd")
const Sounds := preload("res://scripts/social_hub/social_hub_audio.gd")

const REACH := 2.3
const CHANNELS: Array[String] = ["OFF", "CAMPFIRE ACOUSTIC", "SYNTH-WAVE NIGHT DRIVE", "WEATHER / RADIO STATIC"]
const LOOPS: Array[String] = ["", "campfire", "synth", "static"]
const RADIO_REACH := [0.0, 16.0, 22.0, 18.0]
const COFFEE_SECONDS := 180.0
const COFFEE_REGEN := 1.15
const CHAIR_REGEN := 28.0
const BULL := 0.045
const INNER := 0.11
const OUTER := 0.3

var player: CharacterBody3D
var zone: Node3D
var prompt_host: Node

var hoops: Array[Node3D] = []
var darts: Array[Node3D] = []
var boxes: Array[Node3D] = []
var chairs: Array[Node3D] = []
var coffees: Array[Node3D] = []

var hoop_score := 0
var hoop_best := 0
var dart_score := 0
var dart_best := 0
var last_dart := 0
var channel := 0
var sitting := false
var coffee_left := 0.0
var last_stimuli := 0.0
var stimuli_pulses := 0

var _ball: RigidBody3D
var _dart: RigidBody3D
var _sit_i := -1
var _sit_from := Vector3.ZERO
var _voice: AudioStreamPlayer3D
var _steam: MeshInstance3D
var _steam_left := 0.0
var _score_wait := 0.0
var _shown := true


func setup(who: CharacterBody3D, live_zone: Node3D, with_view := true) -> void:
	name = "HangoutProps"
	player = who
	zone = live_zone
	_shown = with_view


func boot_rules() -> void:
	name = "HangoutProps"
	_shown = false


func raise_cluster(at: Vector3, yaw := 0.0, hoop := true) -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw))
	if hoop:
		_place(MeshKit.basketball_hoop(), at + basis * Vector3(3.4, 0.0, 0.4), yaw, hoops)
	else:
		_place(MeshKit.dartboard(), at + basis * Vector3(3.4, 0.0, 0.2), yaw, darts)
	_place(MeshKit.dartboard() if hoop else MeshKit.basketball_hoop(), at + basis * Vector3(4.6, 0.0, 1.6), yaw + 20.0, darts if hoop else hoops)
	_place(MeshKit.boombox(), at + basis * Vector3(-1.6, 0.0, 1.1), yaw, boxes)
	_place(MeshKit.camp_chair(), at + basis * Vector3(-0.4, 0.0, 1.5), yaw + 180.0, chairs)
	_place(MeshKit.coffee_station(), at + basis * Vector3(0.8, 0.0, 1.4), yaw, coffees)


func raise_solo() -> void:
	_place(MeshKit.basketball_hoop(), Vector3(0.0, 0.0, 0.0), 0.0, hoops)
	_place(MeshKit.dartboard(), Vector3(3.2, 0.0, 0.0), 180.0, darts)
	_place(MeshKit.boombox(), Vector3(-2.2, 0.0, 1.4), 0.0, boxes)
	_place(MeshKit.camp_chair(), Vector3(-2.2, 0.0, 2.6), 180.0, chairs)
	_place(MeshKit.coffee_station(), Vector3(-0.8, 0.0, 2.6), 0.0, coffees)


func _ready() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.name = "BoomboxVoice"
	_voice.max_distance = 36.0
	_voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	add_child(_voice)


func _exit_tree() -> void:
	_silence_box()
	stand()


func _physics_process(delta: float) -> void:
	_score_wait = maxf(0.0, _score_wait - delta)
	coffee_left = maxf(0.0, coffee_left - delta)
	_steam_left = maxf(0.0, _steam_left - delta)
	if _steam:
		_steam.visible = _steam_left > 0.0
		if _steam.visible:
			_steam.position.y += delta * 0.35
			_steam.scale = Vector3.ONE * (1.0 + (0.8 - _steam_left))
	_watch_swish()
	_watch_dart()
	_tick_body(delta)
	_pulse_radio()


func offer(spot: Vector3) -> Dictionary:
	var best := {"gap": REACH, "kind": "", "i": -1, "text": ""}
	_near(spot, hoops, "hoop", "Shoot the hoop", best)
	_near(spot, darts, "dart", "Throw a dart", best)
	_near(spot, boxes, "radio", "Cycle the boombox" if channel == 0 else "Boombox  %s" % CHANNELS[channel], best)
	_near(spot, chairs, "chair", "Stand up" if sitting else "Sit and rest", best)
	_near(spot, coffees, "coffee", "Pour hot coffee", best)
	return best if String(best["kind"]) != "" else {}


func use(kind: String, i: int) -> bool:
	match kind:
		"hoop":
			return shoot_hoop(i)
		"dart":
			return throw_dart(i)
		"radio":
			cycle_radio(i)
			return true
		"chair":
			if sitting:
				stand()
			else:
				sit(i)
			return true
		"coffee":
			return pour_coffee(i)
		_:
			return false


func shoot_hoop(i := 0) -> bool:
	if i < 0 or i >= hoops.size():
		return false
	_clear_ball()
	_ball = MeshKit.basketball()
	add_child(_ball)
	var hoop := hoops[i]
	var from := hoop.to_global(Vector3(0.0, 1.35, 2.15))
	if player:
		from = player.global_position + Vector3(0.0, 1.35, 0.0) - hoop.global_transform.basis.z * 0.4
	_ball.global_position = from
	var target := hoop.to_global(Vector3(0.0, 2.95, 0.28))
	var flight := target - from
	var loft := Vector3(flight.x, 0.0, flight.z)
	_ball.linear_velocity = loft.normalized() * 4.6 + Vector3.UP * 6.4
	Sounds.play(self, "bounce", _ball.global_position)
	return true


func drop_swish(i := 0) -> bool:
	if i < 0 or i >= hoops.size():
		return false
	_clear_ball()
	_ball = MeshKit.basketball()
	add_child(_ball)
	_ball.global_position = hoops[i].to_global(Vector3(0.0, 3.22, 0.28))
	_ball.linear_velocity = Vector3(0.0, -1.4, 0.0)
	return true


func throw_dart(i := 0) -> bool:
	if i < 0 or i >= darts.size():
		return false
	_clear_dart()
	_dart = MeshKit.dart()
	add_child(_dart)
	var board := darts[i]
	var from := board.to_global(Vector3(0.0, 1.58, 2.1))
	if player:
		from = player.global_position + Vector3(0.0, 1.5, 0.0)
	_dart.global_position = from
	var target := board.to_global(Vector3(0.0, 1.58, 0.12))
	_dart.look_at(target, Vector3.UP)
	_dart.linear_velocity = (target - from).normalized() * 14.0
	Sounds.play(self, "dart", from)
	return true


func stick_bullseye(i := 0) -> bool:
	if i < 0 or i >= darts.size():
		return false
	_clear_dart()
	_dart = MeshKit.dart()
	add_child(_dart)
	var board := darts[i]
	_dart.global_position = board.to_global(Vector3(0.0, 1.58, 0.55))
	_dart.linear_velocity = -board.global_transform.basis.z * 10.0
	return true


func cycle_radio(i := 0) -> int:
	channel = (channel + 1) % CHANNELS.size()
	Sounds.play(self, "click", boxes[i].global_position if i >= 0 and i < boxes.size() else global_position)
	_tune_voice(i)
	if channel == 0:
		_silence_box()
	else:
		_pulse_radio()
	return channel


func radio_on() -> bool:
	return channel > 0


func sit(i := 0) -> bool:
	if player == null or i < 0 or i >= chairs.size():
		return false
	sitting = true
	_sit_i = i
	_sit_from = player.global_position
	var seat := chairs[i].to_global(Vector3(0.0, 0.52, 0.04))
	player.global_position = seat
	player.velocity = Vector3.ZERO
	if player.get("overlay_locked") != null:
		player.overlay_locked = true
	Sounds.play(self, "sit", seat)
	return true


func stand() -> void:
	if not sitting:
		return
	sitting = false
	if player:
		if _sit_i >= 0 and _sit_i < chairs.size():
			player.global_position = chairs[_sit_i].to_global(Vector3(0.0, 0.08, 0.7))
		elif _sit_from != Vector3.ZERO:
			player.global_position = _sit_from
		player.velocity = Vector3.ZERO
		if player.get("overlay_locked") != null:
			player.overlay_locked = false
	_sit_i = -1


func pour_coffee(i := 0) -> bool:
	if i < 0 or i >= coffees.size():
		return false
	coffee_left = COFFEE_SECONDS
	_steam_left = 1.4
	var at := coffees[i].to_global(Vector3(-0.12, 1.32, 0.0))
	if _steam == null:
		_steam = MeshKit.ball(self, Vector3.ZERO, 0.07, MeshKit.STEAM, true, 1.35)
		_steam.name = "Steam"
	_steam.global_position = at
	_steam.scale = Vector3.ONE
	_steam.visible = true
	Sounds.play(self, "pour", at)
	Sounds.play(self, "steam", at)
	return true


func coffee_buff() -> bool:
	return coffee_left > 0.0


func regen_scale() -> float:
	return COFFEE_REGEN if coffee_buff() else 1.0


func lamp_energy() -> float:
	if boxes.is_empty():
		return MeshKit.DIAL_GLOW
	return MeshKit.dial_energy(boxes[0])


func _place(node: Node3D, at: Vector3, yaw: float, into: Array[Node3D]) -> void:
	node.position = at
	node.rotation.y = deg_to_rad(yaw)
	add_child(node)
	into.append(node)
	if node.name == "BasketballHoop":
		var rim := node.get_node_or_null(^"Swish") as Area3D
		if rim:
			rim.body_entered.connect(_on_swish.bind(into.size() - 1))


func _near(spot: Vector3, rows: Array[Node3D], kind: String, text: String, best: Dictionary) -> void:
	for i in rows.size():
		var gap := _flat(spot, _local(rows[i].global_position))
		if gap < float(best["gap"]):
			best["gap"] = gap
			best["kind"] = kind
			best["i"] = i
			best["text"] = text


func _local(at: Vector3) -> Vector3:
	return zone.to_local(at) if zone else at


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _on_swish(body: Node, _i: int) -> void:
	if body != _ball or _score_wait > 0.0:
		return
	if _ball.linear_velocity.y > 0.35:
		return
	_score_wait = 0.6
	hoop_score += 2
	hoop_best = maxi(hoop_best, hoop_score)
	Sounds.play(self, "swish", _ball.global_position)


func _watch_swish() -> void:
	if _ball == null or not is_instance_valid(_ball) or hoops.is_empty() or _score_wait > 0.0:
		return
	for hoop in hoops:
		var local := hoop.to_local(_ball.global_position)
		if absf(local.x) < 0.18 and absf(local.z - 0.28) < 0.18 and local.y < 2.92 and local.y > 2.62 and _ball.linear_velocity.y < 0.2:
			_on_swish(_ball, 0)
			return


func _watch_dart() -> void:
	if _dart == null or not is_instance_valid(_dart) or darts.is_empty():
		return
	if _dart.freeze:
		return
	for board in darts:
		var local := board.to_local(_dart.global_position)
		if local.z < 0.22 and local.z > -0.08 and absf(local.x) < 0.4 and absf(local.y - 1.58) < 0.4:
			_land_dart(board, local)
			return
		if _dart.get_colliding_bodies().size() > 0 and _flat(_local(_dart.global_position), _local(board.global_position)) < 0.7:
			_land_dart(board, local)
			return


func _land_dart(board: Node3D, local: Vector3) -> void:
	_dart.freeze = true
	_dart.linear_velocity = Vector3.ZERO
	var radial := Vector2(local.x, local.y - 1.58).length()
	var points := 0
	if radial <= BULL:
		points = 50
	elif radial <= INNER:
		points = 25
	elif radial <= OUTER:
		points = 10
	last_dart = points
	dart_score += points
	dart_best = maxi(dart_best, dart_score)
	Sounds.play(self, "bull" if points >= 50 else "dart", board.global_position)


func _tick_body(delta: float) -> void:
	if player == null or player.brawl == null:
		return
	if sitting:
		player.brawl.stamina = minf(player.brawl.MAX_STAMINA, player.brawl.stamina + CHAIR_REGEN * delta)
		player.velocity = Vector3.ZERO
	if coffee_buff():
		player.brawl.regen_scale = maxf(player.brawl.regen_scale, COFFEE_REGEN)
		player.brawl.stamina = minf(player.brawl.MAX_STAMINA, player.brawl.stamina + player.brawl.REGEN * 0.15 * delta)
		var survival := _survival()
		if survival != null and survival.get("chill") != null:
			survival.chill = maxf(0.0, float(survival.chill) - 0.18 * delta)


func _pulse_radio() -> void:
	if channel <= 0 or boxes.is_empty():
		last_stimuli = 0.0
		return
	var box := boxes[0]
	var reach: float = RADIO_REACH[channel]
	WorldStimuli.radio(box.global_position, reach, box)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, box.global_position + Vector3.UP * 0.3, 8.0, box)
	last_stimuli = reach
	stimuli_pulses += 1
	if _voice and not _voice.playing:
		_tune_voice(0)


func _tune_voice(i: int) -> void:
	if _voice == null:
		return
	if i >= 0 and i < boxes.size():
		_voice.global_position = boxes[i].global_position
	if channel <= 0:
		_voice.stop()
		return
	_voice.stream = Sounds.loop(LOOPS[channel])
	_voice.play()


func _silence_box() -> void:
	if _voice:
		_voice.stop()
	for box in boxes:
		WorldStimuli.silence(box)
	last_stimuli = 0.0


func _clear_ball() -> void:
	if _ball and is_instance_valid(_ball):
		_ball.queue_free()
	_ball = null


func _clear_dart() -> void:
	if _dart and is_instance_valid(_dart):
		_dart.queue_free()
	_dart = null


func _survival() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	var world := tree.get_first_node_in_group("open_world")
	if world and world.get("survival"):
		return world.survival
	var host := get_parent()
	if host and host.get("world") and host.world and host.world.get("survival"):
		return host.world.survival
	return null
