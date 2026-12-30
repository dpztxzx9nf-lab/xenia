extends Node
## Losing the online world and coming back by itself, with a real world server on this machine.
## godot --headless --path godot res://tools/qa_rejoin.tscn -- --no-signin

const PORT := 7788

var fails := 0
var _server: Node
var _apart: SubViewport


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func wait_for(test: Callable, seconds := 20.0) -> bool:
	var until := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < until:
		if test.call():
			return true
		await get_tree().process_frame
	return false


func _ready() -> void:
	Career.use_qa_account("qa_rejoin")
	# Scenes come and go under it.
	get_tree().current_scene = null
	Net.play_host = "127.0.0.1"
	Net.play_port = PORT
	Net.play_insecure = true
	Net.relay_url = "ws://127.0.0.1:9/ws"
	Net.rejoin.waits.assign([0.5, 0.5])
	_open_server()
	Net.enter_shared()
	await wait_for(Net.is_online)
	get_tree().change_scene_to_file(Net.rejoin.PLAY)
	await wait_for(func() -> bool: return world() != null, 90.0)
	ok("in the online world", Net.using_dedicated and world() != null, Net.status)
	var first := world().get_instance_id()
	await _pause(2.0)

	_close_server()
	ok("the drop is noticed", await wait_for(func() -> bool: return not Net.is_online()))
	ok("it says that it is coming back", Net.rejoin.going and Boot._server_notice.text == Net.COMING_BACK, Boot._server_notice.text)
	ok("the corner says so too", world()._net_label.text == "Reconnecting", world()._net_label.text)
	await _pause(5.0)
	ok("with no server it goes on alone in the same world", world().get_instance_id() == first and Net.rejoin.going and not Net.is_online())
	_open_server()
	for i in 200:
		world().player.dying = true  # A lone player would wake up by themselves.
		world()._bleed_left = 20.0
		await get_tree().process_frame
	ok("nobody is taken away while down", world() != null and world().get_instance_id() == first and not Net.is_online())
	world().player.dying = false
	var home := Vector3(1, 2, 3)
	world().player.spawn_point = home
	await wait_for(func() -> bool: return Net.rejoin._trying)
	for i in 200:  # Down while the try is under way.
		world().player.dying = true
		world()._bleed_left = 20.0
		await get_tree().process_frame
	ok("nor when they go down during a try", world() != null and world().get_instance_id() == first and Net.rejoin.going and not Net.rejoin._trying and not Net.is_online())
	ok("and the server has not moved them", world().player.spawn_point == home, world().player.spawn_point)
	world().player.dying = false
	ok("it goes back in", await wait_for(func() -> bool: return world() != null and world().get_instance_id() != first, 90.0))
	await _pause(3.0)
	ok("online again, and done", Net.using_dedicated and not Net.rejoin.going, Net.status)
	ok("the server hears from them", _server._by_id.has(Net.local_id) and _server._by_id[Net.local_id].has("pose_at"))
	ok("the screen is clear and the controls work", not Joining.active and not world().player.joining_locked and world().can_process())

	_close_server()
	await wait_for(func() -> bool: return not Net.is_online())
	ok("lost again right away, it is left to the player", not Net.rejoin.going and Boot._server_notice.text == Net.ON_YOUR_OWN, Boot._server_notice.text)

	Net.rejoin._back_at = -INF
	_open_server()
	Net.enter_shared()
	await wait_for(Net.is_online)
	_close_server()
	await wait_for(func() -> bool: return Net.rejoin.going)
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
	await _pause(2.0)
	ok("leaving for the lobby ends it", not Net.rejoin.going and not Net.is_online())
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func world() -> Node:
	var scene := get_tree().current_scene
	return scene if scene != null and scene.scene_file_path == Net.rejoin.PLAY and scene.get("player") != null and scene.get("hud") != null else null


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## In a world of its own, so that its walls are not in this game's way.
func _open_server() -> void:
	_apart = SubViewport.new()
	_apart.own_world_3d = true
	add_child(_apart)
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = PORT
	_apart.add_child(_server)


func _close_server() -> void:
	_apart.free()
