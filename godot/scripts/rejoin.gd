extends Node
## Brings a player back online by itself after the connection dropped. Until it can, the world
## goes on as a solo one. Coming back is what PLAY in the lobby does: behind the loading screen, with
## everything that was saved. net.gd owns this and says when a connection was lost.

const PLAY := "res://scenes/play.tscn"
const WAITS: Array[float] = [3.0, 5.0, 8.0, 12.0, 20.0, 30.0]  # Seconds before each try. The last one repeats.
const GIVE_UP := 600.0
const TICKET_EVERY := 60.0
const STAYED := 60.0  # Lost again sooner than this after coming back, and it is left to the player.
## A world server that restarts is back well within this. Until then nobody is sent to the relay,
## away from the others.
const RELAY_FROM := 90.0

var waits := WAITS  # The tests are in more of a hurry.
var going := false

var _dedicated := false
var _trying := false
var _tries := 0
var _wait := 0.0
var _gone := 0.0  # Since the connection was lost.
var _ticket_from := 0.0
var _back_at := -INF


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## False if the player has to go back online by hand.
func lost(dedicated: bool) -> bool:
	if not _in_world() or _now() - _back_at < STAYED:
		return false
	going = true
	_dedicated = dedicated
	_trying = false
	_tries = 0
	_gone = 0.0
	_ticket_from = 0.0
	_wait = waits[0]
	set_process(true)
	return true


func stop() -> void:
	going = false
	set_process(false)
	if Net.entered.is_connected(_on_entered):
		Net.entered.disconnect(_on_entered)
	if _trying:
		_trying = false
		Net.leave()


func _process(delta: float) -> void:
	if not _in_world():
		stop()  # Back in the lobby.
		return
	_gone += delta
	if _trying:
		return
	if _gone > GIVE_UP:
		stop()
		Net.peer_left.emit()  # Whoever says so on the screen looks again.
		Boot.show_server_notice(Net.ON_YOUR_OWN, 8.0)
		return
	_wait -= delta
	if _wait > 0.0 or _down():
		return
	_try()


func _try() -> void:
	_trying = true
	# After hours of play the ticket from the start is too old to be let in with.
	if _tries > 0 and _gone >= _ticket_from and Account.signed_in and Account.has_saved_session():
		_ticket_from = _gone + TICKET_EVERY
		await Account.restore()
		if not going:
			return
	Net.entered.connect(_on_entered, CONNECT_ONE_SHOT)
	Net.enter_shared(_dedicated and _gone < RELAY_FROM)


func _on_entered(online: bool) -> void:
	if online and _down():  # Since the try began. It starts over once they are up.
		Net.leave()
		_trying = false
		_wait = waits[0]
	elif online:
		_go_back()
	else:
		_try_later()


func _try_later() -> void:
	_trying = false
	_tries += 1
	_wait = waits[mini(_tries, waits.size() - 1)]


func _go_back() -> void:
	if not _in_world():
		stop()
		return
	var world := get_tree().current_scene
	Joining.open(Joining.Stage.LOADING)
	# The world that was played alone has nothing to say to the others.
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var placed: bool = await Net.prepare_mmo_spawn()
	if placed:
		await Joining.drawn()
	if not going or not is_instance_valid(world) or get_tree().current_scene != world:
		Joining.close()
		return
	if placed and Net.is_online() and get_tree().change_scene_to_file(PLAY) == OK:
		going = false
		_trying = false
		_back_at = _now()
		set_process(false)
		Boot.show_server_notice("")
		return
	Net.leave()
	world.process_mode = Node.PROCESS_MODE_INHERIT
	Joining.close()
	_try_later()


## Nobody is taken away from being down, or it would be a way out of it.
func _down() -> bool:
	var scene := get_tree().current_scene
	var player: Variant = scene.get("player") if scene != null else null
	return is_instance_valid(player) and player.get("dying") == true


func _in_world() -> bool:
	var scene := get_tree().current_scene
	# None while one scene makes way for the next.
	return scene != null and scene.scene_file_path == PLAY


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
