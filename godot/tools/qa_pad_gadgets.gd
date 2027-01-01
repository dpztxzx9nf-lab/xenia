extends "res://tools/qa_pad_screens.gd"
## What only had a key of its own, with nothing but a controller: marking for friends and the winch on
## foot, the winch at the wheel, and seats, cargo and rope in a helicopter.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_pad_gadgets.tscn -- --no-signin


func _check_all() -> void:
	clear_all()
	var wheel: CanvasLayer = p.hud.wheel
	var gear: Node = p.vehicle_gear
	var pings: Node = p.live_pings
	p.player.camera_rig.pitch = -0.5
	await ticks(20)
	await _down(JOY_BUTTON_DPAD_LEFT)
	await ticks(25)
	ok("D-pad left held brings up the wheel", wheel.visible)
	ok("marking is on it, and no winch without a truck", "ping" in wheel.items and "winch" not in wheel.items, wheel.items)
	wheel._go(wheel.items.find("ping"))
	var marks: int = pings._marks.size()
	await _up(JOY_BUTTON_DPAD_LEFT)
	await ticks(3)
	ok("letting go marks what is looked at", pings._marks.size() == marks + 1, pings._marks.size())

	var truck: Node3D = p.buggies["town_hub"]
	var other: Node3D = null
	for id: String in p.buggies:
		if p.buggies[id] != truck and gear.has_winch(p.buggies[id]):
			other = p.buggies[id]
	var spot := _surface()
	truck.global_position = p.zone.to_global(spot) + Vector3.UP * 0.6
	other.global_position = truck.global_position - truck.global_basis.z * 9.0 + Vector3.UP * 0.3
	for car: Node3D in [truck, other]:
		car.settle()
	await ticks(60)
	var nose: Vector3 = truck.to_global(gear.bumper_local(truck, false)) - truck.global_basis.z * 0.9
	p.player.global_position = nose + Vector3.UP * 0.2
	await ticks(20)
	clear_all()
	ok("at the bumper the winch has something to do", gear.bumper_words() == "Let go to hook it up", gear.bumper_words())
	await _down(JOY_BUTTON_DPAD_LEFT)
	await ticks(25)
	ok("and is on the wheel", "winch" in wheel.items, wheel.items)
	wheel._go(wheel.items.find("winch"))
	await _up(JOY_BUTTON_DPAD_LEFT)
	await ticks(3)
	var cable: Node3D = gear.cables[0] if gear.cables.size() else null
	ok("it hooks the cable up", cable != null and cable.attached)
	if cable:
		cable.detach()
	await ticks(5)

	ok("the player gets in", truck.enter_seat(p.player, 0))
	await ticks(10)
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	await ticks(5)
	cable = gear.cable_of(truck)
	ok("LB at the wheel hooks it up", cable != null)
	if cable:
		var rest: float = cable.rest_length
		await _down(JOY_BUTTON_LEFT_SHOULDER)
		await ticks(60)
		ok("held it reels", cable.rest_length < rest - 0.2, [rest, cable.rest_length])
		await _up(JOY_BUTTON_LEFT_SHOULDER)
		await ticks(5)
		ok("and keeps the cable", gear.cable_of(truck) != null)
		await pad(JOY_BUTTON_LEFT_SHOULDER)
		await ticks(5)
		ok("a tap lets go", gear.cable_of(truck) == null)
	truck.exit_vehicle(p.player)
	await ticks(20)

	var craft: Node3D = p.aircraft.helicopters["airfield"]
	p.player.global_position = craft.global_position + craft.global_basis.x * 3.5 + Vector3.UP * 0.5
	await ticks(40)
	clear_all()
	ok("the player flies", craft.board(p.player))
	await ticks(20)
	ok("the hint names the buttons", "Cargo" in craft.hud.hint() and "D-PAD" in craft.hud.hint(), craft.hud.hint())
	await pad(JOY_BUTTON_BACK)
	var flat: bool = p._full_map._world.flat
	await pad(JOY_BUTTON_Y)
	ok("with the map open Y is the map's", craft.pilot == p.player and p._full_map._world.flat != flat)
	await pad(JOY_BUTTON_B)
	await ticks(3)
	await pad(JOY_BUTTON_Y)
	await ticks(10)
	ok("Y goes to the next seat", craft.cabin.local_seat > 0, craft.cabin.local_seat)
	var seat: int = craft.cabin.local_seat
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await ticks(10)
	ok("D-pad right to the one after it", craft.cabin.local_seat != seat, craft.cabin.local_seat)


func _down(button: JoyButton, pressed := true) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	event.pressure = float(pressed)
	Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame


func _up(button: JoyButton) -> void:
	await _down(button, false)
