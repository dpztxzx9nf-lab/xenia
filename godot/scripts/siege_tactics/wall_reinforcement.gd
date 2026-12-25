extends StaticBody3D
## A corrugated steel panel bolted over a soft inside wall and held by two vertical lock bars.
## Bullets, blades and breaching charges leave it as it is, from either side of the wall.
##
## It stands on the floor against the wall, with the room at +z. Whoever put it up can unbolt it.

const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")

const THICK := 0.09
const RIB := 0.16

var size := Vector2(2.4, 3.0)


func setup(face: Vector2) -> void:
	name = "WallReinforcement"
	size = face
	collision_layer = 1
	collision_mask = 0
	set_meta(&"surface", "metal")
	add_to_group(&"wall_reinforcements")
	add_to_group(&"fortifications")
	Parts.solid(self, Vector3(0, size.y * 0.5, THICK * 0.5), Vector3(size.x, size.y, THICK))
	Parts.box(self, Vector3(0, size.y * 0.5, 0.02), Vector3(size.x, size.y, 0.04), Boot.matte(Parts.STEEL_DARK))
	_corrugate()
	var bar := Boot.matte(Parts.HAZARD)
	var dark := Boot.matte(Parts.INK)
	for side: float in [-1.0, 1.0]:
		var x := side * size.x * 0.3
		Parts.box(self, Vector3(x, size.y * 0.5, THICK + 0.02), Vector3(0.12, size.y, 0.06), bar)
		for y: float in [0.12, size.y * 0.5, size.y - 0.12]:
			Parts.box(self, Vector3(x, y, THICK + 0.055), Vector3(0.2, 0.14, 0.04), dark)


## The ribs in one draw.
func _corrugate() -> void:
	var count := maxi(floori(size.x / RIB), 1)
	var rib := BoxMesh.new()
	rib.size = Vector3(RIB * 0.55, size.y - 0.04, 0.045)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = rib
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3((i + 0.5 - count * 0.5) * size.x / count, size.y * 0.5, 0.06)))
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.material_override = Boot.matte(Parts.STEEL)
	shown.visibility_range_end = 150.0
	add_child(shown)


func aim_center() -> Vector3:
	return to_global(Vector3(0, size.y * 0.5, 0))


## True if a hole this wide, blown through the wall at this place, would have to go through here.
func guards(at: Vector3, wide: float) -> bool:
	var spot := to_local(at)
	return absf(spot.z) < 0.5 and absf(spot.x) < (size.x + wide) * 0.5 - 0.02 and spot.y > -0.3 and spot.y < size.y + 0.3


func take_down() -> void:
	collision_layer = 0
	queue_free()
