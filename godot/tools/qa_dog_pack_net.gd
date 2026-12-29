extends "res://tools/qa_coop_shared_net.gd"
## The dogs of one player on a real world server: a friend who is near hears of them, somebody far
## away does not, and nonsense goes no further.
## godot --headless --path godot res://tools/qa_dog_pack_net.tscn -- --insecure --port=7811


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7811
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.open(_server.port)
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	ok("all three are welcomed", _owner.id > 0 and _friend.id > 0 and _stranger.id > 0)
	var at := Places.stand([&"camp", 0.0, 30.0])
	put(_owner, at)
	put(_friend, at + Vector3(12, 0, 0))
	put(_stranger, Places.stand([&"camp", 900.0, 30.0]))
	await ticks(12)
	var row := ["collie:merle", at.x + 2.0, at.y, at.z, 1.2, 3.0, 1, 0, 4]
	_owner.say("ow_dogs", {"d": [row, ["wyrm", 0, 0, 0, 0, 0, 0, 0, 0], ["lab:yellow", at.x, at.y, at.z, 0.0, 0.0, 2, 1, 0]]})
	await ticks(14)
	var seen: Array = told(_friend)
	ok("a friend nearby is told of both dogs, and whose they are", seen.size() == 1 and int(seen[0]["id"]) == _owner.id and seen[0]["d"].size() == 2 and String(seen[0]["d"][0][0]) == "collie:merle", seen)
	ok("somebody far away is not", told(_stranger).is_empty())
	ok("nor is the owner told of their own", told(_owner).is_empty())
	for i in 30:
		_owner.say("ow_dogs", {"d": [row]})
	await ticks(14)
	ok("a flood of them is held back", told(_friend).size() <= 6, told(_friend).size())
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func told(guest: Guest) -> Array:
	return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_dogs")
