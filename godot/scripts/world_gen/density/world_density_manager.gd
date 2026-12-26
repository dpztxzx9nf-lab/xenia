extends Node3D
## What fills the long empty stretches between the places: the railway loop, the power line along
## the highways and the stops beside them. density_plan.gd says where everything goes, the three
## children here put it up, and the world's own systems make it work.
##
## open_world.gd adds this once everything it hands things to is there. It lies over the zone, so
## a place in here is a place in world metres.

const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Rail := preload("res://scripts/world_gen/density/rail_loop_builder.gd")
const Poles := preload("res://scripts/world_gen/density/power_pole_network.gd")
const Stops := preload("res://scripts/world_gen/density/roadside_stops.gd")

var plan: Plan
var rail: Rail
var poles: Poles
var stops: Stops

var _world: Node3D
var _zone: Node3D
var _player: Node3D


## Hang it all up in `world`, the open world. Returns the node, for whoever wants to ask it things.
static func install(world: Node3D, zone: Node3D, player: Node3D) -> Node3D:
	var made: Node3D = new()
	made.name = "WorldDensity"
	made._world = world
	made._zone = zone
	made._player = player
	world.add_child(made)
	return made


func _ready() -> void:
	global_transform = _zone.global_transform
	plan = Plan.of(_zone.field)
	rail = Rail.new()
	rail.setup(_zone, plan, _focus)
	add_child(rail)
	poles = Poles.new()
	poles.setup(_zone, _player, plan)
	add_child(poles)
	if _world.props:
		for lamp in poles.lamps:
			# The flash, the falling glass and the sound are the town lamps' own.
			lamp.shattered.connect(_world.props._on_lamp_shattered)
	stops = Stops.new()
	stops.setup(_zone, plan, _world.no_fake, _world.props, _world.wrecks, _world.landmarks)
	add_child(stops)


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(_by: Vector3) -> void:
	global_transform = _zone.global_transform
	force_update_transform()
	rail.force_update()
	poles.force_update()
	stops.force_update()


## Everyone here who may stand on the track, this player first.
func _focus() -> Array[Vector3]:
	var spots: Array[Vector3] = [to_local(_player.global_position)]
	for friend: Variant in _world.remotes.values():
		if is_instance_valid(friend) and friend.got_state:
			spots.append(to_local(friend.global_position))
	return spots
