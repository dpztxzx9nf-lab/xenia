extends Node3D
## Pillars: nine round decks and nothing else to stand on. pillars_grove.gd draws the sinkhole
## around them; the water below is only for show and never catches a falling player.

const FLOOR := Boot.PLANET_RADIUS
const COUNT := 8
const RING_RADIUS := 15.0
const DECK_RADIUS := 3.5
const HUB_RADIUS := 6.25
const WATER_Y := FLOOR - 12.0


static func centers() -> Array[Vector3]:
	# Seat one is the default camera's far side of the ring, at +Z.
	var result: Array[Vector3] = []
	for index in COUNT:
		var angle := TAU * float(index) / float(COUNT)
		result.append(Vector3(sin(angle) * RING_RADIUS, FLOOR + 0.05, cos(angle) * RING_RADIUS))
	result.append(Vector3(0, FLOOR + 0.05, 0))
	return result


static func radius_at(center: Vector3) -> float:
	return HUB_RADIUS if Vector2(center.x, center.z).length_squared() < 0.01 else DECK_RADIUS


func _ready() -> void:
	name = "PillarsMap"
	var seats := centers()
	for index in seats.size():
		var top := seats[index] - Vector3.UP * 0.05
		var column := StaticBody3D.new()
		column.name = "Pylon%02d" % (index + 1) if index < COUNT else "CentralPylon"
		column.position = top
		# Body/floor and existing shot traces. No surrounding rail or invisible floor.
		column.collision_layer = 3
		column.collision_mask = 0
		var shape := CylinderShape3D.new()
		shape.radius = radius_at(top)
		shape.height = 1.05
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position.y = -shape.height * 0.5
		column.add_child(collision)
		add_child(column)
	add_child(preload("res://scripts/pillars_grove.gd").new())
