extends Node
## Hooks passenger seats, the fast-rope and cargo drops onto a helicopter without
## filling open_world.gd. world_aircraft.gd calls attach() once per machine.

const Cabin := preload("res://scripts/vehicles/heli_cabin.gd")
## What a controller's buttons stand for while flying.
const PADS := {JOY_BUTTON_DPAD_LEFT: KEY_G, JOY_BUTTON_X: KEY_B, JOY_BUTTON_Y: KEY_C}
const Rope := preload("res://scripts/vehicles/heli_fast_rope.gd")
const Cargo := preload("res://scripts/vehicles/heli_cargo_drop.gd")
const Combat := preload("res://scripts/vehicles/passenger_combat.gd")

var craft: Node3D


static func attach(heli: Node3D) -> Node:
	if heli == null:
		return null
	if heli.get("ride") != null and is_instance_valid(heli.ride):
		return heli.ride
	var ride := new()
	ride.name = "HeliRide"
	ride.craft = heli
	heli.add_child(ride)
	ride.set_process_unhandled_input(true)
	heli.ride = ride
	var cabin := Cabin.new()
	cabin.setup(heli)
	heli.add_child(cabin)
	heli.cabin = cabin
	var rope := Rope.new()
	rope.setup(heli)
	heli.add_child(rope)
	heli.rope = rope
	var cargo := Cargo.new()
	cargo.setup(heli)
	heli.add_child(cargo)
	heli.cargo = cargo
	return ride


func _unhandled_input(event: InputEvent) -> void:
	if craft == null or craft.pilot == null or Boot.map_open:
		return
	if not event.is_pressed() or event.is_echo():
		return
	var key: int = event.physical_keycode if event is InputEventKey else KEY_NONE
	if event is InputEventJoypadButton:
		key = PADS.get(event.button_index, KEY_NONE)
	if key == KEY_G and craft.rope:
		craft.rope.toggle()
		get_viewport().set_input_as_handled()
	elif key == KEY_B and craft.cargo:
		craft.cargo.drop()
		get_viewport().set_input_as_handled()
	elif key == KEY_F and craft.rope:
		if not craft.rope.deployed:
			craft.rope.deploy()
		elif craft.pilot:
			craft.rope.rappel(craft.pilot)
		get_viewport().set_input_as_handled()
	elif key in [KEY_2, KEY_KP_2] and craft.cabin:
		craft.cabin.swap_seat(craft.pilot, 1)
		get_viewport().set_input_as_handled()
	elif key == KEY_C and craft.cabin and Combat.swap_safe(craft.velocity.length()):
		craft.cabin.cycle_seat(craft.pilot)
		get_viewport().set_input_as_handled()
