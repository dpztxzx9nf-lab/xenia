extends Node3D
## Knockable highway poles and breachable POI walls. open_world.gd hangs this after the
## power line and the town interiors are up. A place in here is a place in world metres.

const Poles := preload("res://scripts/world_gen/destruction/pole_wreck.gd")
const Walls := preload("res://scripts/world_gen/destruction/breachable_walls.gd")

var poles: Poles
var walls: Walls

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D


static func install(world: Node3D, zone: Node3D, player: CharacterBody3D) -> Node3D:
	var made: Node3D = new()
	made.name = "WorldDestruction"
	made._world = world
	made._zone = zone
	made._player = player
	world.add_child(made)
	return made


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	walls = Walls.new()
	walls.setup(_world, _zone, _player)
	add_child(walls)
	var density: Node = _world.get_node_or_null("WorldDensity")
	if density and density.get("poles"):
		poles = Poles.new()
		poles.setup(_world, _zone, _player, density.poles)
		add_child(poles)


func shift_world(_by: Vector3) -> void:
	if _zone:
		global_transform = _zone.global_transform
		force_update_transform()
	if walls:
		walls.shift_world(_by)
	if poles:
		poles.force_update_transform()


## Blast a hole in any breachable panel in reach. Positions are the scene's.
func try_breach_at(pos: Vector3, radius: float, damage: float) -> bool:
	var opened := walls.try_breach_at(pos, radius, damage) if walls else false
	if poles:
		poles.hit_by_blast(pos, radius, damage)
	return opened


func offered() -> String:
	return poles.offered() if poles else ""


func tick(free: bool, key: String, pressed: bool) -> void:
	if poles:
		poles.tick(free, key, pressed)
