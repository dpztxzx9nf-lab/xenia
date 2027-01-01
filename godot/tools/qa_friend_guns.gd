extends Node
## A friend's gun as it reaches this game: every part, paint and mod on every gun there and back,
## nonsense, the model that a friend carries against the player's own, and how their shots sound.
## XDG_DATA_HOME=<a throwaway folder> godot --headless --path godot res://tools/qa_friend_guns.tscn -- --no-signin

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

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
