extends "res://tools/qa_pad_screens.gd"
## What every screen costs while it is open: milliseconds of a frame beside the same spot without it.
## Without a graphics card it tells what its scripts cost, in real time:
## godot --headless --path godot res://tools/frame_screens.tscn -- --no-signin [--only=map]

const LASTS := 2.5

var only := ""


func _check_all() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	OS.low_processor_usage_mode_sleep_usec = 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").replace("_", " ")
	await super()
	put(_surface())
	await ticks(30)
	clear_all()
	await _walk("map", null, func() -> void: await key(KEY_M), func() -> bool: return Boot.map_open)
	await _walk("gadget wheel", null, func() -> void:
		_hold(true)
		p.hud.wheel.open(KEY_G), func() -> bool: return p.hud.wheel.visible)
	_hold(false)


## The wheel stays up only for as long as its key is down.
func _hold(down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_G
	event.physical_keycode = KEY_G
	event.pressed = down
	Input.parse_input_event(event)


func _walk(what: String, _screen: Node, opens: Callable, is_up: Callable) -> void:
	if only != "" and only != what:
		return
	await ticks(20)
	var bare := await _each()
	await opens.call()
	await ticks(30)
	if not is_up.call():
		print("SCREEN %-14s did not open" % what)
		return
	var with := await _each()
	print("SCREEN %-14s %.2f ms on top of %.2f" % [what, with - bare, bare])
	await pad(JOY_BUTTON_B)
	await ticks(6)
	if is_up.call():
		await key(KEY_ESCAPE)
		await ticks(6)
	if p.hud.pause.is_open:
		p.hud.pause.resume()
	await ticks(5)


## The middle one, as a single slow frame says nothing here.
func _each() -> float:
	var all: Array[int] = []
	var before := Time.get_ticks_usec()
	var end := before + int(LASTS * 1e6)
	while before < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		all.append(now - before)
		before = now
	all.sort()
	return all[all.size() / 2] / 1000.0
