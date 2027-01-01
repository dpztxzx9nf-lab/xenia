extends "res://scripts/world_gen/interactive_props/fuel_barrel.gd"
## A twenty pound tank of propane. It is hit and goes up just as a fuel drum does, and nothing is
## left of it. Unlike a drum it can be carried, see propane_tanks.gd, and once its gas has gone into
## small bottles it is only a can of steel.

const Shapes := preload("res://scripts/flamethrower/propane_meshes.gd")
const SOOT_LASTS := 40.0

var home := false  # It belongs here. Any other was set down by somebody.
var spent := false
var gone := false  # Carried off, or blown up.
var age := 0.0


func setup(place: StringName, at: Vector3, facing: float, _plastic := false) -> void:
	tall = Shapes.TANK.y
	wide = Shapes.TANK.x
	super(place, at, facing)
	name = "PropaneTank"
	gas = true
	_whole.mesh = Shapes.tank()
	_soot.scale = Vector3.ONE * 0.8


func ground(at: Vector3, up: Vector3) -> void:
	super(at, up)
	if gone:
		take_away()
	elif spent:
		drain()


func drain() -> void:
	if not spent:
		age = 0.0
	spent = true
	_whole.mesh = Shapes.tank(true)
	remove_from_group("barrels")


## An empty one does not go up with what bursts beside it.
func light(seconds: float) -> void:
	if not spent and not gone:
		super(seconds)


func take_away() -> void:
	gone = true
	fuse = -1.0
	leaking = 0.0
	age = 0.0
	_whole.visible = false
	_shape.set_deferred(&"disabled", true)
	remove_from_group("barrels")


func burn_out() -> void:
	super()
	_husk.visible = false
	take_away()


func respawn() -> void:
	gone = false
	spent = false
	age = 0.0
	_whole.mesh = Shapes.tank()
	_shape.disabled = false
	super()
