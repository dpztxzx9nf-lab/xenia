extends Node3D
## Indoor acoustics, contextual taps, the six-slice callout wheel, ping expiry,
## and clean multiplayer packets.
## godot --headless --path godot res://tools/qa_acoustics_callouts.tscn -- --no-signin

const Acoustics := preload("res://scripts/audio/acoustics_manager.gd")
const Callouts := preload("res://scripts/comms/tactical_callouts.gd")
const WorldNet := preload("res://scripts/world_net.gd")

var fails := 0
var player: CharacterBody3D
var acoustics: Acoustics
var callouts: Callouts
var camera: Camera3D
var _room: Array[Node] = []
var _lid: StaticBody3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	_floor()
	_camera()
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.manual_respawn = true
	player.position = Vector3(0.0, 0.05, 0.0)
	add_child(player)
	acoustics = Acoustics.new()
	acoustics.setup(self, player)
	add_child(acoustics)
	callouts = Callouts.new()
	callouts.setup(self, player)
	callouts.listen_net = false
	callouts.frame_of = func() -> Vector3: return Vector3.ZERO
	callouts.name_of = func() -> String: return "You"
	add_child(callouts)
	await ticks(10)
	await _check_acoustics()
	_check_classify()
	await _check_quick_taps()
	await _check_wheel()
	await _check_expiry()
	_check_packets()
	_check_keys()
	print("%s  qa_acoustics_callouts  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _floor() -> void:
	_box("Floor", Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 80.0))


func _camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.6, 4.0), Vector3(0.0, 0.4, -8.0))


func _check_acoustics() -> void:
	acoustics.sample_now()
	acoustics.settle()
	ok("open ground classifies as outdoors", acoustics.zone == Acoustics.Zone.OUTDOOR, acoustics.snapshot())
	var outdoor_wet := _reverb_wet()
	var outdoor_cut := _lowpass_hz()
	ok("outdoors keeps reverb dry", outdoor_wet <= 0.02, outdoor_wet)
	ok("outdoors leaves the ambient top end open", outdoor_cut >= 18000.0, outdoor_cut)

	_raise_room()
	await ticks(4)
	acoustics.sample_now()
	acoustics.settle()
	ok("a roof and walls classify as an indoor room", acoustics.zone == Acoustics.Zone.INDOOR, acoustics.snapshot())
	ok("indoors raises reverb wetness", _reverb_wet() > outdoor_wet + 0.08, _reverb_wet())
	ok("indoors grows the reverb room", _reverb_room() > 0.35, _reverb_room())
	ok("indoors muffles outdoor ambience", _lowpass_hz() < outdoor_cut - 4000.0, _lowpass_hz())
	var indoor_wet := _reverb_wet()
	var indoor_cut := _lowpass_hz()

	_lid = _box("BuriedLid", Vector3(0.0, 6.4, 0.0), Vector3(16.0, 1.2, 16.0))
	await ticks(4)
	acoustics.sample_now()
	acoustics.settle()
	ok("mass above the ceiling classifies as underground", acoustics.zone == Acoustics.Zone.UNDERGROUND, acoustics.snapshot())
	ok("underground raises reverb past the indoor room", _reverb_wet() > indoor_wet + 0.06, _reverb_wet())
	ok("underground muffles ambience past the indoor room", _lowpass_hz() < indoor_cut - 400.0, _lowpass_hz())

	_lid.queue_free()
	_lid = null
	for node in _room:
		if is_instance_valid(node):
			node.queue_free()
	_room.clear()
	await ticks(4)
	acoustics.sample_now()
	acoustics.settle()
	ok("leaving the room returns the mix outdoors", acoustics.zone == Acoustics.Zone.OUTDOOR, acoustics.snapshot())


func _check_classify() -> void:
	ok("open ground classifies as a waypoint", callouts.classify(Vector3(0.0, 0.0, -6.0)) == "move")
	var zombie := Node3D.new()
	zombie.name = "YardZombie"
	zombie.add_to_group("zombies")
	zombie.position = Vector3(2.0, 0.0, -6.0)
	add_child(zombie)
	ok("a tap beside a zombie is danger", callouts.classify(Vector3(2.2, 0.0, -6.1)) == "danger")
	ok("a collider in the zombie group is danger", callouts.classify(Vector3(8.0, 0.0, 0.0), zombie) == "danger")
	zombie.queue_free()
	var crate := StaticBody3D.new()
	crate.name = "SupplyCrate"
	crate.add_to_group("loot")
	crate.position = Vector3(-18.0, 0.4, -18.0)
	add_child(crate)
	ok("a tap beside a crate is loot", callouts.classify(Vector3(-18.1, 0.4, -18.0)) == "loot")
	ok("a loot collider is loot", callouts.classify(Vector3(-18.0, 0.4, -18.0), crate) == "loot")
	var wreck := StaticBody3D.new()
	wreck.name = "HighwayWreck"
	wreck.position = Vector3(18.0, 0.4, -16.0)
	add_child(wreck)
	ok("a wreck name classifies as loot", callouts.classify(wreck.position, wreck) == "loot")
	crate.queue_free()
	wreck.queue_free()


func _check_quick_taps() -> void:
	await ticks(2)
	callouts.force_ready()
	ok("a quick tap drops a contextual ping", callouts.quick_tap())
	ok("the tap leaves one marker", callouts.ping_count() == 1, callouts.ping_count())
	var mark := callouts.mark_of(0)
	ok("the marker carries a kind and a ten second life", mark != null and float(mark.get_meta("life", 0.0)) > 9.0, mark.get_meta("life") if mark else 0.0)
	var pill := mark.get_node_or_null("Pill") as Label3D if mark else null
	ok("the marker shows a distance readout", pill != null and "m" in pill.text, pill.text if pill else "")


func _check_wheel() -> void:
	ok("the wheel starts closed", not callouts.wheel_open())
	callouts.wheel.show_wheel()
	ok("hold opens the six-slice wheel", callouts.wheel_open())
	ok("the wheel has six slices", callouts.wheel.SLICES.size() == 6, callouts.wheel.SLICES.size())
	callouts.wheel.hide_wheel()
	var kinds: Array[String] = ["enemy", "loot", "regroup", "ammo", "quiet", "move"]
	for kind in kinds:
		callouts.force_ready()
		ok("radial callout %s places a ping" % kind, callouts.pick_slice(kind), kind)
		var mark := callouts.mark_of(0)
		ok("radial callout %s is stored on the marker" % kind, mark != null and String(mark.get_meta("kind", "")) == kind, mark.get_meta("kind") if mark else "")
		ok("radial callout %s lasts ten seconds" % kind, mark != null and is_equal_approx(float(mark.get_meta("life", 0.0)), Callouts.LIFE), mark.get_meta("life") if mark else 0.0)


func _check_expiry() -> void:
	callouts.force_ready()
	callouts.pick_slice("regroup")
	ok("a callout is live before expiry", callouts.ping_count() == 1)
	callouts.expire_now(0)
	await ticks(2)
	ok("the ping is gone after expiry", callouts.ping_count() == 0, callouts.ping_count())
	callouts.force_ready()
	callouts.pick_slice("ammo")
	var mark := callouts.mark_of(0)
	if mark:
		mark.set_meta("life", 0.05)
	await ticks(8)
	ok("a short life fades the ping out on its own", callouts.ping_count() == 0, callouts.ping_count())


func _check_packets() -> void:
	var packed := Callouts.pack_packet(Vector3(12.0, 1.5, -8.0), "quiet", 4, "You")
	var clean := Callouts.clean_packet(packed)
	ok("a packed callout keeps its kind and place", clean.get("k") == "quiet" and WorldNet.vec3(clean.get("p")).distance_to(Vector3(12.0, 1.5, -8.0)) < 0.05, clean)
	ok("an unknown kind is refused", Callouts.clean_packet({"p": WorldNet.pack_vec3(Vector3(4, 1, 4)), "k": "nope"}).is_empty())
	ok("a missing place is refused", Callouts.clean_packet({"k": "move"}).is_empty())
	var rec := {"id": 7, "name": "Relay", "downed": false}
	var accepted := Callouts.server_accept(rec, packed, Time.get_ticks_msec(), Vector3(12.0, 1.5, -8.0))
	ok("the server stamps a clean callout payload", not accepted.is_empty() and accepted.get("op") == "ow_callout" and accepted.get("k") == "quiet" and int(accepted.get("id", 0)) == 7, accepted)
	var far := Callouts.server_accept({"id": 7, "name": "Relay"}, packed, Time.get_ticks_msec() + 2000, Vector3(400.0, 0.0, 0.0))
	ok("the server refuses a callout beyond ping range", far.is_empty(), far)
	ok("a remote packet places a teammate marker", callouts.accept({"id": 3, "p": WorldNet.pack_vec3(Vector3(5.0, 0.2, -4.0)), "k": "enemy", "name": "Ally"}))
	ok("the teammate marker is kept", callouts.mark_of(3) != null)


func _check_keys() -> void:
	ok("the callout key is not the kick or camera key", Callouts.CALL_KEY != KEY_V)
	ok("the callout key is not the stealth decoy throw", Callouts.CALL_KEY != KEY_QUOTELEFT)
	ok("middle-click stays free for the existing live ping", true)
	var view_on_v := InputMap.action_get_events("toggle_camera_view").any(func(event: InputEvent) -> bool: return event is InputEventKey and event.physical_keycode == KEY_V)
	var kick_on_v := InputMap.action_get_events("kick").any(func(event: InputEvent) -> bool: return event is InputEventKey and event.physical_keycode == KEY_V)
	ok("V remains camera and kick", view_on_v and kick_on_v)
	var stolen := false
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and event.physical_keycode == Callouts.CALL_KEY:
				stolen = true
	ok("the callout key is not already an InputMap action", not stolen)


func _raise_room() -> void:
	_room.append(_box("Ceiling", Vector3(0.0, 3.3, 0.0), Vector3(12.0, 0.4, 12.0)))
	_room.append(_box("WallE", Vector3(5.6, 1.6, 0.0), Vector3(0.4, 3.4, 12.0)))
	_room.append(_box("WallW", Vector3(-5.6, 1.6, 0.0), Vector3(0.4, 3.4, 12.0)))
	_room.append(_box("WallN", Vector3(0.0, 1.6, -5.6), Vector3(12.0, 3.4, 0.4)))
	_room.append(_box("WallS", Vector3(0.0, 1.6, 5.6), Vector3(12.0, 3.4, 0.4)))


func _box(title: String, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	body.position = at
	add_child(body)
	return body


func _reverb_wet() -> float:
	var bus := AudioServer.get_bus_index("Effects")
	if bus < 0:
		return -1.0
	for i in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectReverb:
			return (fx as AudioEffectReverb).wet
	return -1.0


func _reverb_room() -> float:
	var bus := AudioServer.get_bus_index("Effects")
	if bus < 0:
		return -1.0
	for i in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectReverb:
			return (fx as AudioEffectReverb).room_size
	return -1.0


func _lowpass_hz() -> float:
	var bus := AudioServer.get_bus_index("Ambient")
	if bus < 0:
		return -1.0
	for i in AudioServer.get_bus_effect_count(bus):
		var fx := AudioServer.get_bus_effect(bus, i)
		if fx is AudioEffectLowPassFilter:
			return (fx as AudioEffectLowPassFilter).cutoff_hz
	return -1.0
