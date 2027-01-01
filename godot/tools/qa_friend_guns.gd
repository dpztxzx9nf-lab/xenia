extends Node
## A friend's gun as it reaches this game: every part, paint and mod on every gun there and back,
## nonsense, the model that a friend carries against the player's own, and how their shots sound.
## XDG_DATA_HOME=<a throwaway folder> godot --headless --path godot res://tools/qa_friend_guns.tscn -- --no-signin

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

const RailSwitch := preload("res://scripts/weapon_mods/rail_switch.gd")

var fails := 0
var player: CharacterBody3D
var friend: Node3D


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _ready() -> void:
	WeaponBuild._path = "user://qa_friend_guns.cfg"
	WeaponBuild._load()
	WeaponBuild.in_field = true
	_check_letters()
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	add_child(player)
	WorldSfx.silent = false  # Without a speaker nothing would say what it plays.
	friend = load("res://scripts/remote_player.gd").new()
	add_child(friend)
	friend.apply_look({"skin": "drift", "female": true})
	await _check_models()
	await _check_sound()
	await _check_blows()
	await _check_lights()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_letters() -> void:
	var wrong: Array[String] = []
	var most := 0
	for kind in WeaponBuild.weapons():
		for category: String in WeaponBuild.slots(kind):
			for part in WeaponBuild.parts(kind, category):
				if category == "finish":
					WeaponBuild._saved[kind] = WeaponBuild.saved(kind).merged({"finish": part["id"]}, true)
					WeaponBuild._field_changed()
				else:
					WeaponBuild.set_field(kind, [part["id"]])
				var words := WeaponBuild.told(kind, 0.4)
				most = maxi(most, words.length())
				if WeaponBuild.heard(kind, words) != WeaponBuild.worn(kind) or not is_equal_approx(WeaponBuild.wear_heard(words), 0.4):
					wrong.append("%s %s %s" % [kind, part["id"], words])
		WeaponBuild.drop_field(kind)
	ok("every part and paint of every gun arrives", wrong.is_empty(), wrong.slice(0, 5))
	for kind: String in ["m4", "scar", "glock", "katana", "machete"]:
		for id: String in Registry.ALL:
			if Registry.fits(kind, id):
				Registry.fitted = {kind: [id]}
				var words := WeaponBuild.told(kind)
				most = maxi(most, words.length())
				var heard := WeaponBuild.heard(kind, words)
				if heard.get("mods", []) != [id] or WeaponBuild.supports(kind) and heard != WeaponBuild.worn(kind):
					wrong.append("%s %s" % [kind, id])
	Registry.fitted = {}
	ok("so does every mod", wrong.is_empty(), wrong.slice(0, 5))
	ok("in a few letters", most < WeaponBuild.TOLD_MOST, most)
	var plain := WeaponBuild.defaults("m4")
	for junk: Variant in [null, 7, "", "?????????", "zzzzzzzzz", "ZZZZZZZZZZZZ", "A".repeat(400), ["E"], {"a": 1}]:
		var made := WeaponBuild.heard("m4", junk)
		made["side_slot"] = plain["side_slot"]  # Any of its rails will do.
		ok("nonsense is a plain gun %s" % str(junk).left(12), made == plain and WeaponBuild.wear_heard(junk) <= 1.0, made)


func _tell() -> void:
	var pose: Dictionary = JSON.parse_string(JSON.stringify(player.net_state()))
	friend.push_state(pose)
	pose["_t"] -= 1.0


## Every piece of a gun, its shape and its paint. Some meshes are made anew for each gun.
func _pieces(body: Node3D) -> Array:
	return body.humanoid._rifle.find_children("*", "MeshInstance3D", true, false).map(_piece)


func _piece(piece: MeshInstance3D) -> String:
	if not piece.mesh is ArrayMesh:
		return piece.name
	var made := piece.mesh.surface_get_arrays(0)
	return "%s %d %d %.2f" % [piece.name, hash(made[Mesh.ARRAY_VERTEX]), hash(made[Mesh.ARRAY_COLOR]), float(piece.get_instance_shader_parameter(&"worn") if piece.get_instance_shader_parameter(&"worn") != null else 0.0)]


func _check_models() -> void:
	var longest := 0
	for row: Array in [["m4", ["holo", "suppressor", "drum"]], ["ak", ["scope", "brake", "tactical"]], ["glock", ["micro", "extended"]], ["mossberg", []], ["bow", []], ["pipe_shotgun", []], ["nail_bat", []], ["glock", ["bottle"]], ["", []], ["m4", ["iron"]]]:
		if row[0] != "":
			player.give_weapon(row[0])
			WeaponBuild.set_field(row[0], row[1])
		player._set_weapon(row[0])
		for i in 70:
			var from := Time.get_ticks_usec()
			if i % 4 == 0:
				_tell()
			await get_tree().process_frame
			longest = maxi(longest, Time.get_ticks_usec() - from)
			await get_tree().physics_frame
		ok("a friend carries the same %s %s" % row, _pieces(friend) == _pieces(player) and friend.humanoid._weapon == row[0], [_pieces(friend).size(), _pieces(player).filter(func(one: String) -> bool: return one not in _pieces(friend))])
	player.give_weapon("m4")
	player._set_weapon("m4")
	for i in 40:
		_tell()
		await get_tree().physics_frame
	WeaponBuild.set_field("m4", ["scope", "compensator"])
	for i in 20:
		_tell()
		await get_tree().physics_frame
	ok("a part that goes on while they hold it is seen too", _pieces(friend) == _pieces(player) and _pieces(friend).any(func(piece: String) -> bool: return "ompensator" in piece), _pieces(friend))
	print("     longest frame ", longest, " us")


func _check_sound() -> void:
	var at: Vector3 = friend.global_position
	var heard := {}
	for row: Array in [["loud", {}], ["quiet", {"q": 1}]]:
		friend.show_shot({"from": [at.x, at.y, at.z], "ends": [[at.x, at.y, at.z - 9.0]]}.merged(row[1]))
		friend._queued_shots[-1]["time"] -= 1.0
		friend._audio._last_take.clear()
		await get_tree().process_frame
		await get_tree().process_frame
		heard[row[0]] = friend._audio._last_take.keys()
	ok("a silenced shot of theirs sounds silenced", heard["loud"].any(func(take: String) -> bool: return take.begins_with("shot_")) and heard["quiet"].any(func(take: String) -> bool: return take.begins_with("quiet_")), heard)


func _hold(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		if i % 4 == 0:
			_tell()
		await get_tree().physics_frame


func _check_lights() -> void:
	var ground := StaticBody3D.new()
	var flat := CollisionShape3D.new()
	flat.shape = WorldBoundaryShape3D.new()
	ground.add_child(flat)
	add_child(ground)
	player.global_position = Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	WeaponBuild.set_field("m4", ["iron", "laser"])
	RailSwitch.on = true
	await _hold(0.8)
	var beam := func() -> Node3D: return friend.humanoid._rifle.find_child("Laser", true, false)
	ok("the laser of a friend shows", beam.call() != null and beam.call().is_visible_in_tree())
	RailSwitch.on = false
	await _hold(0.8)
	RailSwitch.on = true  # As this player's own would be.
	friend.humanoid.refresh_weapon()
	ok("and goes out by their switch, not by this player's", beam.call() != null and not beam.call().visible)
	ok("no light was on so far", friend._lamp == null)
	var kit := TacticalFlashlight.new()
	player.add_child(kit)
	kit.on = true
	await _hold(0.8)
	var lamp: Node3D = friend._lamp
	ok("the flashlight of a friend shines", lamp != null and lamp.is_visible_in_tree() and lamp.spot.visible)
	ok("where they look", (-lamp.global_basis.z).dot(-friend.global_basis.z) > 0.9, -lamp.global_basis.z)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(8, 8, 0.3)
	wall.add_child(shape)
	add_child(wall)
	wall.global_transform = Transform3D(friend.global_basis, friend.global_position - friend.global_basis.z * 5.0)
	await _hold(1.0)
	ok("and not through a wall", lamp.spot.spot_range < 7.0, lamp.spot.spot_range)
	wall.free()
	await _hold(1.0)
	ok("far again in the open", lamp.spot.spot_range > 35.0, lamp.spot.spot_range)
	camera.global_position = friend.global_position + Vector3(0, 0, 120)
	await _hold(0.3)
	ok("from far off the lens is seen, but it throws no light", lamp.visible and not lamp.spot.is_visible_in_tree() or lamp.spot.distance_fade_begin + lamp.spot.distance_fade_length < 100.0)
	kit.on = false
	await _hold(0.6)
	ok("it goes out with theirs", not lamp.visible)
	WeaponBuild.set_field("m4", ["light"])
	await _hold(0.8)
	friend.set_process(false)  # As a vehicle does with whoever takes a seat.
	await _hold(0.1)
	ok("it does not stay behind when they get into a car", not lamp.visible)
	friend.set_process(true)
	await _hold(0.3)
	ok("a light on their gun is one light", lamp.visible and friend.find_children("*", "SpotLight3D", true, false).filter(func(one: Node3D) -> bool: return one.is_visible_in_tree()) == [lamp.spot])
	await _check_hook()
	player.go_down()
	await _hold(0.6)
	ok("and it is out while they are down", not lamp.visible)


func _check_hook() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(30, 8, 2)
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = player.global_position + Vector3(0, 4, -17)
	await _hold(0.1)
	player.grapple.enabled = true
	var found: Dictionary = player.grapple.target_along(player.global_position + Vector3.UP * 1.5, Vector3(0, 0.3, -1).normalized())
	ok("the hook finds the wall", not found.is_empty(), player.grapple.refused)
	player.grapple._on = found["on"]
	player.grapple._on_at = found["on"].to_local(found["at"])
	player.grapple._goal = found["goal"]
	player.grapple._into = found["into"]
	player.grapple._held = 0.0
	player.grapple._flown = 0.0
	player.grapple.phase = player.grapple.Phase.FLYING
	await _hold(0.75)
	var hook: Node3D = friend._hook
	ok("the cable of a friend is seen", hook != null and hook.visible and hook._pulls)
	ok("and ends where theirs does", hook.gear[1].global_position.distance_to(found["at"]) < 0.1, [hook.gear[1].global_position, found["at"]])
	ok("and starts in their hand", hook.gear[2].global_position.distance_to(friend.global_position) < 2.2)
	player.grapple.cancel()
	await _hold(0.5)
	ok("it goes when they let go", not hook.visible)
	wall.free()
	var tilt := func(said: Dictionary) -> float:
		for i in 12:
			friend.push_state({"p": [0, 0, 0], "q": [0, 0, 0, 1], "fl": true, "w": "m4", "raise": true}.merged(said, true))
			await get_tree().physics_frame
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		return rad_to_deg(friend.humanoid.rotation.z)
	ok("upright to begin with", absf(await tilt.call({})) < 0.01)
	var head: Vector3 = friend.humanoid._bone_pos("Head")
	var out: float = await tilt.call({"ln": 1.0})
	ok("a friend leans out of cover", absf(out + 11.0) < 0.1, out)
	var moved: float = (friend.humanoid.to_global(friend.humanoid._bone_pos("Head")) - friend.humanoid.to_global(head)).length() + absf(friend.humanoid.to_global(head).x)
	ok("and the head goes with it", moved > 0.2, moved)
	for odd: Variant in [NAN, "1", [1], null]:
		ok("upright for %s" % str(odd), absf(await tilt.call({"ln": odd})) < 0.01)
	ok("no more than all the way", absf(await tilt.call({"ln": -50}) - 11.0) < 0.1)
	ok("and upright again", absf(await tilt.call({})) < 0.01)
	var far := func(words: Variant) -> void:
		friend.push_state({"p": [0, 0, 0], "q": [0, 0, 0, 1], "fl": true, "wc": words})
		for i in 4:
			await get_tree().physics_frame
	friend.global_position = Vector3.ZERO
	friend.set_process(false)  # At the wheel.
	await far.call([2, 0.5, 0, 2, 0.5, -12])
	ok("the winch cable of a friend at the wheel is seen", friend._winch != null and friend._winch.visible and friend._winch._hook.global_position.distance_to(Vector3(2, 0.5, -12)) < 0.1)
	ok("and how long it is at rest is not known from an older game", friend.winch_told()[2] == 0.0)
	await far.call([2, 0.5, 0, 2, 0.5, -12, 11.5])
	ok("but from this one it is", friend.winch_told()[2] == 11.5)
	# A new origin, as on a long drive.
	friend.frame = Vector3(1000, 0, 0)
	friend.global_position -= friend.frame
	await get_tree().physics_frame
	ok("a new origin does not throw it about", absf(friend.winch_told()[1].x + 998.0) < 0.1, friend.winch_told())
	friend.frame = Vector3.ZERO
	friend.global_position = Vector3.ZERO
	for junk: Variant in [[1, 2], "x", [1, 2, NAN, 1, 1, 1], [2, 0, 0, 900, 0, 0], null]:
		await far.call(junk)
		ok("no cable for %s" % str(junk), not friend._winch.visible)
	friend.set_process(true)
	await _hold(0.3)
	for junk: Variant in [null, 3, [], [1, 2, 3], [1, 2, NAN, 1], ["a", 1, 1, 1], {"a": 1}]:
		ok("nonsense is no cable %s" % str(junk), not friend.FriendHook.is_told(junk))


func _check_blows() -> void:
	WorldSfx.silent = true  # It was so when the world's voices were made, and a blow asks for one.
	friend.push_state({"p": [0, 0, 0], "q": [0, 0, 0, 1]})
	var say := func(more: Dictionary, beats := 10) -> void:
		for i in beats:
			friend.push_state({"p": [0, 0, 0], "q": [0, 0, 0, 1], "fl": true}.merged(more))
			await get_tree().create_timer(0.05).timeout
	await say.call({"w": "chainsaw", "sw": 2})
	ok("the chainsaw of a friend runs and is heard", friend.humanoid._saw_running and friend._audio.saw_state() == "rev")
	await say.call({"w": "chainsaw", "sw": 1})
	friend.set_process(false)
	await get_tree().create_timer(0.1).timeout
	ok("nobody saws on from a seat", friend._audio.saw_state() == "" and not friend.humanoid._saw_running)
	friend.set_process(true)
	await say.call({"w": "chainsaw", "sw": 1})
	ok("then ticks over", not friend.humanoid._saw_running and friend._audio.saw_state() == "idle")
	await say.call({"w": "chainsaw"})
	ok("and is off", friend._audio.saw_state() == "")
	await say.call({"w": "sledgehammer", "wu": 0.8})
	ok("a heavy blow is seen held back", friend.humanoid._winding)
	friend.show_shot({"swing": true, "hv": 1})
	await say.call({"w": "sledgehammer", "wu": 0.9}, 2)
	await say.call({"w": "sledgehammer"}, 3)
	ok("and comes down as one", friend.humanoid.swing_side() == preload("res://scripts/melee.gd").HEAVY and not friend.humanoid._winding and friend.humanoid.swing_phase() > 0.0, [friend.humanoid.swing_side(), friend.humanoid.swing_phase()])
	await say.call({"w": "sledgehammer"}, 24)
	ok("a blow into thin air meets nothing", not friend._meet("sledgehammer").is_finite())
	var post := StaticBody3D.new()
	var thick := CollisionShape3D.new()
	thick.shape = BoxShape3D.new()
	post.add_child(thick)
	add_child(post)
	post.global_position = friend.global_position + Vector3(0, 1.2, -1.4)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ok("but a wall rings", friend._meet("sledgehammer").is_finite())
	post.free()
	await say.call({"w": "sledgehammer", "wu": 0.5})
	await say.call({"w": "sledgehammer"})
	ok("or is thought better of", not friend.humanoid._winding)
	for junk: Variant in ["x", null, [], NAN, -4, 99]:
		await say.call({"w": "chainsaw", "sw": junk, "wu": junk}, 4)
	ok("nonsense breaks nothing", friend.humanoid._weapon == "chainsaw")
	await say.call({})
