extends "res://tools/qa_pad_screens.gd"
## The big map with nothing but a controller, both as a globe and flat.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_pad_map.tscn -- --no-signin
## With --shots=<folder> and a window it makes pictures.

const Pins := preload("res://scripts/world_gen/map_pins.gd")


func _check_all() -> void:
	clear_all()
	var map: Control = p._full_map
	var world: Control = map._world
	var globe: Control = map._globe
	Pins.clear_waypoint()
	await pad(JOY_BUTTON_BACK)
	ok("the map button opens it", map.visible and Boot.map_open)
	map.show_flat(true)
	await ticks(3)
	ok("something marks the middle", map._mark.visible)
	await _shoot("flat")
	var was: Vector2 = world._middle
	await _hold(JOY_AXIS_TRIGGER_RIGHT, 1.0, 90)
	ok("the right trigger zooms in", world._zoom > 3.0, world._zoom)
	await _hold(JOY_AXIS_LEFT_X, 1.0, 30)
	ok("the stick moves the map to the right", world._middle.x > was.x + 100.0 and absf(world._middle.y - was.y) < 1.0, [was, world._middle])
	await pad(JOY_BUTTON_A)
	ok("A marks what is in the middle", Pins.has_waypoint() and _flat(Pins.waypoint()).distance_to(world._middle) < 2.0, [Pins.waypoint(), world._middle])
	ok("and does not jump", not p.player.traversal and p.player.is_on_floor())
	await _shoot("flat-marked")
	await pad(JOY_BUTTON_X)
	ok("X clears it", not Pins.has_waypoint())
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	var id: StringName = world.Places.PLACES.keys()[1]
	ok("the D-pad goes down the list", world.selected == id and world._middle.distance_to(world.Places.flat([id, 0.0, 0.0])) < 400.0, world.selected)
	await pad(JOY_BUTTON_DPAD_UP)
	ok("and up again", world.selected == world.Places.PLACES.keys()[0])
	world.selected = _shut_place(world)
	if world.selected != &"":
		await pad(JOY_BUTTON_A)
		ok("A marks a place out of the list", _flat(Pins.waypoint()).distance_to(world.Places.flat([world.selected, 0.0, 0.0])) < 2.0)
		await pad(JOY_BUTTON_A)
		ok("and once more takes it back", not Pins.has_waypoint())
	await pad(JOY_BUTTON_Y)
	await ticks(5)
	ok("Y changes to the globe", globe.visible and not world.flat)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await ticks(120)
	await _shoot("globe")
	var look: Vector2 = globe._look
	await _hold(JOY_AXIS_RIGHT_X, 1.0, 20)
	ok("the other stick turns it", globe._look.x > look.x, [look, globe._look])
	var far: float = globe._want_far
	await _hold(JOY_AXIS_TRIGGER_LEFT, 1.0, 20)
	ok("the left trigger goes away from it", globe._want_far > far)
	await ticks(40)
	await pad(JOY_BUTTON_A)
	ok("A marks there too", Pins.has_waypoint() and _flat(Pins.waypoint()).distance_to(globe.spot_of(globe._front())) < 60.0, [Pins.waypoint(), globe.spot_of(globe._front())])
	await _shoot("globe-marked")
	Pins.clear_waypoint()
	await pad(JOY_BUTTON_B)
	ok("B closes it", not map.visible and not Boot.map_open)
	await ticks(5)
	ok("and nothing else happened", not p.player.net_crouching and not p.hud.wheel.visible and not p.player.get_node(^"TacticalFlashlight").on)
	await pad(JOY_BUTTON_BACK)
	await key(KEY_SHIFT)
	await ticks(2)
	ok("with a key pressed the mark is gone", map.visible and not map._mark.visible)
	await key(KEY_ESCAPE)


func _shut_place(world: Control) -> StringName:
	for id: StringName in world.Places.PLACES:
		var way: String = world.waypoint_at(id)
		if way == "" or not world.is_open(way):
			return id
	return &""


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _hold(axis: JoyAxis, to: float, steps: int) -> void:
	for value: float in [to, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis
		event.axis_value = value
		Input.parse_input_event(event)
		await ticks(steps if value != 0.0 else 2)
