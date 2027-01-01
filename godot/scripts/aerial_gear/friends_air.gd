extends Node3D
## Parachutes over friends and the drones that they fly, and word to them of this player's own.

const Shared := preload("res://scripts/coop/shared_air.gd")
const Parachute := preload("res://scripts/aerial_gear/parachute_controller.gd")
const Canopy := preload("res://scripts/aerial_gear/parachute_mesh.gd")
const Model := preload("res://scripts/aerial_gear/recon_drone_mesh.gd")
const Sounds := preload("res://scripts/aerial_gear/aerial_gear_audio.gd")

const SILENCE := 2.5  # Seconds without word after which it is gone.
const AFTER_END := 400  # Milliseconds in which what was sent before the last word may still come in.
const KEEP_UP := 9.0  # How quickly it gets to where it was told to be.
const JUMP := 30.0  # Metres. Further than this it does not fly, it is there.

var tell := _tell_friends  # Given a message. A check listens here.

var _gear: Node3D  # aerial_gear_manager.gd
var _wait := 0.0
var _told := false  # The last message said that something is up there.
var _seen: Dictionary[int, Dictionary] = {}  # Friend -> what of theirs is in the air.
var _ended: Dictionary[int, int] = {}  # Friend -> when they said that all of it is down.
var _limits := Shared.new()


func setup(gear: Node3D) -> void:
	name = "FriendsAir"
	_gear = gear
	process_priority = 92  # After remote_player.gd has posed the bodies of friends.


func _ready() -> void:
	Net.message.connect(_on_net_message)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = Shared.EVERY
		_tell()
	for from: int in _seen.keys():
		_show(from, delta)


## The world's floating origin moved.
func shift_world(by: Vector3) -> void:
	for row in _seen.values():
		if is_instance_valid(row.get("drone")):
			row["drone"].global_position += by


func count_of(from: int) -> int:
	return int(is_instance_valid(_seen.get(from, {}).get("canopy"))) + int(is_instance_valid(_seen.get(from, {}).get("drone")))


func _tell() -> void:
	var words := {"t": Shared.OP}
	var chute: Parachute = _gear.parachute
	if chute.is_open:
		words["c"] = [chute.fill, chute.bank, chute.pitch]
	var drone: Variant = _gear.drone
	if is_instance_valid(drone) and not drone.gone:
		words["d"] = WorldNet.pack_vec3(drone.global_position + _gear.zone.frame) + [drone.look_yaw, drone.look_pitch]
	var up := words.size() > 1
	if up:
		tell.call(words)
	elif _told:
		words["sure"] = true  # The last word must not get lost.
		tell.call(words)
	_told = up


func _tell_friends(words: Dictionary) -> void:
	if Net.is_online():
		Net.send(words)


func _on_net_message(from: int, data: Dictionary) -> void:
	if String(data.get("t", "")) != Shared.OP:
		return
	var friend := _friend(from)
	if friend == null or not Net.using_dedicated and not _limits.may(from):
		return
	hear(from, Shared.checked(data, friend.global_position + _gear.zone.frame))


## `good` went through Shared.checked().
func hear(from: int, good: Dictionary) -> void:
	if good.is_empty():
		forget(from)
		_ended[from] = Time.get_ticks_msec()
		return
	if Time.get_ticks_msec() - int(_ended.get(from, -AFTER_END)) < AFTER_END:
		return
	var row: Dictionary = _seen.get_or_add(from, {})
	row["heard"] = Time.get_ticks_msec()
	row["c"] = good.get("c")
	row["d"] = good.get("d")
	if row["c"] == null:
		_drop(row, [&"canopy", &"harness"])
	elif not is_instance_valid(row.get("canopy")):
		row["canopy"] = Canopy.new()
		row["harness"] = Canopy.harness()
		row["now"] = Vector3(0, row["c"][1], row["c"][2])
		add_child(row["canopy"])
		add_child(row["harness"])
		Sounds.play("canopy", _friend(from).global_position + Vector3.UP * 3.0, -4.0, 70.0)
	if row["d"] == null:
		_drop(row, [&"drone"])
	elif not is_instance_valid(row.get("drone")):
		row["drone"] = _raise_drone()
		row["drone"].global_position = _spot(row["d"])
		row["drone"].rotation.y = row["d"][3]


## They went away, or all of it came down.
func forget(from: int) -> void:
	_drop(_seen.get(from, {}), [&"canopy", &"harness", &"drone"])
	_seen.erase(from)


func _show(from: int, delta: float) -> void:
	var row := _seen[from]
	var friend := _friend(from)
	if friend == null or Time.get_ticks_msec() - int(row["heard"]) > SILENCE * 1000.0:
		forget(from)
		return
	var near := 1.0 - exp(-KEEP_UP * delta)
	var human: Node3D = friend.humanoid
	if is_instance_valid(row.get("canopy")) and human:
		var now: Vector3 = (row["now"] as Vector3).lerp(Vector3(row["c"][0], row["c"][1], row["c"][2]), near)
		row["now"] = now
		var canopy: Canopy = row["canopy"]
		canopy.show_open(now.x)
		canopy.global_transform = Transform3D(human.global_basis.orthonormalized() * Basis.from_euler(Vector3(now.z + sin(now.x * PI) * 0.18, 0.0, -now.y)), friend.global_position + Vector3.UP * Parachute.HANG)
		Parachute.hold_risers(human, human, canopy, now.z)
		Parachute.strap_on(row["harness"], friend, human, Vector3.UP)
		row["harness"].visible = human.visible
	if is_instance_valid(row.get("drone")):
		var drone: Node3D = row["drone"]
		var goal := _spot(row["d"])
		var before := drone.global_position
		drone.global_position = goal if before.distance_to(goal) > JUMP else before.lerp(goal, near)
		drone.rotation.y = lerp_angle(drone.rotation.y, row["d"][3], near)
		var model: Model = drone.get_child(0)
		var pace := drone.global_basis.inverse() * (drone.global_position - before) / maxf(delta, 0.001) / 13.0
		model.rotation.x = lerpf(model.rotation.x, clampf(pace.z, -1.0, 1.0) * 0.36, near)
		model.rotation.z = lerpf(model.rotation.z, clampf(-pace.x, -1.0, 1.0) * 0.36, near)
		model.gimbal.rotation.x = row["d"][4] - model.rotation.x
		model.turn(delta, 1.0 + pace.length() * 0.4)


func _raise_drone() -> Node3D:
	var drone := Node3D.new()
	drone.name = "FriendsDrone"
	add_child(drone)
	drone.add_child(Model.new())
	var voice := AudioStreamPlayer3D.new()
	voice.bus = WorldSfx.effects_bus()
	voice.volume_db = -17.0
	voice.unit_size = 5.0
	voice.max_distance = 70.0
	drone.add_child(voice)
	if not WorldSfx.silent:
		voice.stream = Sounds.rotor_loop()
		voice.play()
	return drone


func _spot(place: Array) -> Vector3:
	return Vector3(place[0], place[1], place[2]) - _gear.zone.frame


func _friend(from: int) -> Node3D:
	var others: Variant = _gear.world.get("remotes")
	var friend: Variant = others.get(from) if others is Dictionary else null
	return friend if is_instance_valid(friend) and friend.got_state else null


static func _drop(row: Dictionary, parts: Array[StringName]) -> void:
	for part in parts:
		if is_instance_valid(row.get(part)):
			row[part].queue_free()
		row.erase(part)
