extends RefCounted
## A small flat picture for each mod, drawn straight onto the screen.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")


## `r` is half the size of the picture.
static func draw(on: CanvasItem, id: String, at: Vector2, r: float, tint: Color) -> void:
	match id:
		Registry.COIL:
			_shape(on, at, r, tint, [Vector2(0.25, -1), Vector2(-0.6, 0.15), Vector2(-0.05, 0.15), Vector2(-0.3, 1), Vector2(0.6, -0.25), Vector2(0.05, -0.25)])
		Registry.TORCH:
			_shape(on, at, r, tint, [Vector2(0.05, -1), Vector2(0.6, -0.1), Vector2(0.62, 0.45), Vector2(0.3, 0.9), Vector2(-0.3, 0.9), Vector2(-0.62, 0.45), Vector2(-0.5, -0.15), Vector2(-0.2, 0.05)])
			_shape(on, at, r, Color("FFF4D6"), [Vector2(0.05, 0.05), Vector2(0.28, 0.5), Vector2(0.12, 0.82), Vector2(-0.15, 0.82), Vector2(-0.25, 0.5)])
		Registry.BARBS:
			_shape(on, at, r, tint, [Vector2(-1, -0.55), Vector2(1, -0.55), Vector2(1, -0.1), Vector2(-1, -0.1)])
			for i in 4:
				_shape(on, at, r, tint, [Vector2(-0.95 + 0.5 * i, -0.1), Vector2(-0.55 + 0.5 * i, -0.1), Vector2(-0.75 + 0.5 * i, 0.8)])
		Registry.DRUM:
			_shape(on, at, r, tint, [Vector2(-0.95, -0.9), Vector2(0.95, -0.9), Vector2(0.95, -0.45), Vector2(-0.95, -0.45)])
			on.draw_circle(at + Vector2(0, 0.3) * r, 0.65 * r, tint)
			on.draw_circle(at + Vector2(0, 0.3) * r, 0.24 * r, Color("16202B"))
		Registry.OPTIC:
			on.draw_arc(at, 0.78 * r, 0.0, TAU, 28, tint, 0.2 * r, true)
			on.draw_circle(at, 0.2 * r, tint)
			for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				on.draw_line(at + way * 0.62 * r, at + way * r, tint, 0.2 * r)
		Registry.CAN:
			_shape(on, at, r, tint, [Vector2(-0.55, -0.42), Vector2(1, -0.42), Vector2(1, 0.42), Vector2(-0.55, 0.42)])
			_shape(on, at, r, tint, [Vector2(-1, -0.18), Vector2(-0.6, -0.18), Vector2(-0.6, 0.18), Vector2(-1, 0.18)])
			for x: float in [-0.05, 0.45]:
				on.draw_line(at + Vector2(x, -0.42) * r, at + Vector2(x, 0.42) * r, Color("16202B"), 0.12 * r)

		Registry.ACOG:
			_shape(on, at, r, tint, [Vector2(-1, -0.4), Vector2(-0.35, -0.3), Vector2(0.35, -0.3), Vector2(1, -0.5), Vector2(1, 0.35), Vector2(-1, 0.25)])
			_shape(on, at, r, tint, [Vector2(-0.4, 0.25), Vector2(0.4, 0.25), Vector2(0.5, 0.75), Vector2(-0.5, 0.75)])
			on.draw_circle(at + Vector2(0, -0.02) * r, 0.14 * r, Color("16202B"))
		Registry.RAIL:
			_shape(on, at, r, tint, [Vector2(-1, -0.15), Vector2(-0.2, -0.15), Vector2(0.1, -0.5), Vector2(0.1, 0.5), Vector2(-0.2, 0.15), Vector2(-1, 0.15)])
			for y: float in [-0.55, 0.0, 0.55]:
				on.draw_line(at + Vector2(0.3, y * 0.6) * r, at + Vector2(1, y) * r, tint, 0.14 * r)
		Registry.LONG_MAG:
			_shape(on, at, r, tint, [Vector2(-0.35, -1), Vector2(0.3, -1), Vector2(0.5, 0.95), Vector2(-0.15, 0.95)])
			for y: float in [-0.3, 0.35]:
				on.draw_line(at + Vector2(-0.3 + y * 0.1, y) * r, at + Vector2(0.42 + y * 0.1, y) * r, Color("16202B"), 0.12 * r)


static func _shape(on: CanvasItem, at: Vector2, r: float, tint: Color, points: Array) -> void:
	var line := PackedVector2Array()
	for point: Vector2 in points:
		line.append(at + point * r)
	on.draw_colored_polygon(line, tint)
