extends RefCounted
## The player's own waypoint and the small signs that the full map, the corner map and the
## compass draw alike. There is one waypoint at a time, kept in Boot.location_marks.
## What they are drawn `on` is a CanvasItem, or a map_ink.gd that collects for one.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const INK := UiKit.INK
const SLATE := UiKit.PLATE
const GOLD := UiKit.AMBER
const TEAL := Color("1AA6B8")
const HERE := Color("28C3D6")
const VEHICLE := Color("F56B1A")
const FRIEND := Color("7BE38B")
const DOWN := UiKit.BAD
const ZOMBIE := Color("E8453C")
const DROP := Color("FF8A2A")
const HOTSPOT := Color("C4453A")
const EXTRACT := Color("5CE1FF")
const CLAN := UiKit.MUTED  # A clan base that nobody holds.
const VAULT := Color("F0B45A")
const RAID := Color("FF6A3A")


static func has_waypoint() -> bool:
	return not Boot.location_marks.is_empty()


static func waypoint() -> Vector3:
	return Boot.location_marks[0]


## Takes the place of any earlier one.
static func set_waypoint(at: Vector3) -> void:
	Boot.location_marks.clear()
	Boot.location_marks.append(at)


static func clear_waypoint() -> void:
	Boot.location_marks.clear()


## A bunker's blast doors: a square with a dark seam down it.
static func hatch(on: Object, at: Vector2, reach: float, tint: Color) -> void:
	var half := Vector2.ONE * reach
	on.draw_rect(Rect2(at - half - Vector2.ONE * 2.5, half * 2.0 + Vector2.ONE * 5.0), SLATE)
	on.draw_rect(Rect2(at - half, half * 2.0), tint)
	on.draw_line(at - Vector2(0, reach), at + Vector2(0, reach), SLATE, maxf(1.6, reach * 0.22))
	on.draw_line(at - Vector2(reach * 0.6, 0), at + Vector2(reach * 0.6, 0), SLATE, maxf(1.6, reach * 0.22))


## A station of the pod network: an arrow down into a bored tunnel.
static func station(on: Object, at: Vector2, reach: float, tint: Color) -> void:
	on.draw_circle(at, reach + 2.0, Color(SLATE, tint.a), true, -1.0, true)
	on.draw_circle(at, reach, tint, true, -1.0, true)
	var ink := Color(SLATE, tint.a)
	on.draw_line(at + Vector2(0, -reach * 0.6), at + Vector2(0, reach * 0.2), ink, maxf(1.4, reach * 0.28))
	solid(on, PackedVector2Array([at + Vector2(-reach * 0.5, reach * 0.05), at + Vector2(reach * 0.5, reach * 0.05), at + Vector2(0, reach * 0.65)]), ink)


## The player's own camp.
static func tent(on: Object, at: Vector2, size: float, tint: Color) -> void:
	for grown: float in [1.4, 1.0]:
		var r := size * grown
		solid(on, PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, r * 0.8), at + Vector2(-r, r * 0.8)]), Color(SLATE, tint.a) if grown > 1.0 else tint)
	solid(on, PackedVector2Array([at + Vector2(0, -size * 0.1), at + Vector2(size * 0.34, size * 0.8), at + Vector2(-size * 0.34, size * 0.8)]), Color(SLATE, tint.a))


## The clan base that is the player's main home.
static func home(on: Object, at: Vector2, size: float, tint: Color) -> void:
	for grown: float in [1.35, 1.0]:
		var r := size * grown
		solid(on, PackedVector2Array([at + Vector2(-r, 0), at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(r * 0.7, r * 0.9), at + Vector2(-r * 0.7, r * 0.9)]), Color(SLATE, tint.a) if grown > 1.0 else tint)
	on.draw_rect(Rect2(at + Vector2(-size * 0.2, size * 0.15), Vector2(size * 0.4, size * 0.75)), Color(SLATE, tint.a))


## A storm-drain entrance: a round grate with its bars.
static func drain(on: Object, at: Vector2, reach: float, tint: Color) -> void:
	on.draw_circle(at, reach + 2.0, SLATE, true, -1.0, true)
	on.draw_circle(at, reach, tint, true, -1.0, true)
	for k: float in [-0.45, 0.0, 0.45]:
		var half := reach * sqrt(1.0 - k * k) * 0.72
		on.draw_line(at + Vector2(k * reach, -half), at + Vector2(k * reach, half), SLATE, maxf(1.2, reach * 0.2))


## A clan base: a small house in the clan's colour, with a lit doorway while it has power. `row` is
## one of clan_bases.gd's markers.
static func base_sign(on: Object, at: Vector2, size: float, row: Dictionary, fade := 1.0) -> void:
	var tint: Color = row["tint"]
	for grown: float in [1.32, 1.0]:
		var r := size * grown
		solid(on, PackedVector2Array([at + Vector2(-r, -r * 0.1), at + Vector2(0, -r), at + Vector2(r, -r * 0.1), at + Vector2(r * 0.74, r * 0.85), at + Vector2(-r * 0.74, r * 0.85)]), Color(SLATE if grown > 1.0 else tint, fade))
	on.draw_rect(Rect2(at + Vector2(-size * 0.24, 0), Vector2(size * 0.48, size * 0.85)), Color(Color("FFF0B8") if row["power"] else SLATE, fade))
	if row.get("claimed", false) and row.has("emblem"):
		_emblem_mark(on, at + Vector2(0, -size * 0.28), size * 0.28, String(row["emblem"]), Color(INK, fade))
	if row.get("claimed", false) and row.has("second"):
		on.draw_rect(Rect2(at + Vector2(size * 0.42, -size * 0.15), Vector2(size * 0.22, size * 0.7)), Color(row["second"], fade))


## A small clan emblem on a claimed base pin.
static func _emblem_mark(on: Object, at: Vector2, reach: float, emblem: String, tint: Color) -> void:
	match emblem:
		"wolf":
			solid(on, PackedVector2Array([at + Vector2(0, -reach), at + Vector2(reach, reach * 0.7), at + Vector2(-reach, reach * 0.7)]), tint)
		"compass":
			solid(on, PackedVector2Array([at + Vector2(0, -reach), at + Vector2(reach * 0.35, 0), at + Vector2(0, reach), at + Vector2(-reach * 0.35, 0)]), tint)
		"lightning":
			solid(on, PackedVector2Array([at + Vector2(reach * 0.15, -reach), at + Vector2(-reach * 0.45, 0.05 * reach), at + Vector2(0.05 * reach, 0.05 * reach), at + Vector2(-reach * 0.15, reach), at + Vector2(reach * 0.45, -0.05 * reach), at + Vector2(-0.05 * reach, -0.05 * reach)]), tint)
		"crown":
			solid(on, PackedVector2Array([at + Vector2(-reach, reach * 0.45), at + Vector2(-reach, -reach * 0.1), at + Vector2(-reach * 0.35, reach * 0.15), at + Vector2(0, -reach), at + Vector2(reach * 0.35, reach * 0.15), at + Vector2(reach, -reach * 0.1), at + Vector2(reach, reach * 0.45)]), tint)
		"anchor":
			on.draw_rect(Rect2(at + Vector2(-reach * 0.16, -reach), Vector2(reach * 0.32, reach * 1.5)), tint)
			on.draw_rect(Rect2(at + Vector2(-reach * 0.7, -reach), Vector2(reach * 1.4, reach * 0.28)), tint)
		_:
			solid(on, PackedVector2Array([at + Vector2(0, -reach), at + Vector2(reach * 0.8, -reach * 0.35), at + Vector2(reach * 0.55, reach * 0.7), at + Vector2(0, reach), at + Vector2(-reach * 0.55, reach * 0.7), at + Vector2(-reach * 0.8, -reach * 0.35)]), tint)


static func metres(gap: float) -> String:
	return "%d m" % roundi(gap)


## A filled shape with soft edges.
static func solid(on: Object, shape: PackedVector2Array, tint: Color) -> void:
	on.draw_colored_polygon(shape, tint)
	shape.append(shape[0])
	on.draw_polyline(shape, tint, 1.0, true)


## A map pin whose point rests on `tip`.
static func pin(on: Object, tip: Vector2, size: float) -> void:
	_drop(on, tip + Vector2(0, 2), size + 2.0, SLATE)
	_drop(on, tip, size, GOLD)
	on.draw_circle(tip + Vector2(0, -size * 2.0), size * 0.42, SLATE, true, -1.0, true)


static func _drop(on: Object, tip: Vector2, size: float, tint: Color) -> void:
	var head := tip + Vector2(0, -size * 2.0)
	on.draw_circle(head, size, tint, true, -1.0, true)
	solid(on, PackedVector2Array([head + Vector2(-size * 0.88, size * 0.48), head + Vector2(size * 0.88, size * 0.48), tip]), tint)


static func diamond(on: Object, at: Vector2, size: float, tint: Color) -> void:
	for step in 2:
		var reach := size + 2.0 if step == 0 else size
		solid(on, PackedVector2Array([at + Vector2(0, -reach), at + Vector2(reach, 0), at + Vector2(0, reach), at + Vector2(-reach, 0)]), SLATE if step == 0 else tint)


## A small arrowhead at `at`, pointing along `way`.
static func chevron(on: Object, at: Vector2, way: Vector2, size: float, tint: Color) -> void:
	var side := way.orthogonal()
	for step in 2:
		var reach := size + 1.8 if step == 0 else size
		solid(on, PackedVector2Array([at + way * reach, at - way * reach * 0.6 + side * reach, at - way * reach * 0.6 - side * reach]), SLATE if step == 0 else tint)


## A distance on a dark plate whose middle is at `at`, kept inside `room`.
static func plate(on: Object, font: Font, at: Vector2, text: String, size: int, room: Rect2) -> void:
	var box := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 10.0, size + 5.0)
	var from := (at - box * 0.5).clamp(room.position, room.end - box)
	on.draw_rect(Rect2(from, box), Color(SLATE, 0.92))
	on.draw_rect(Rect2(from, box), GOLD, false, 1.0)
	on.draw_string(font, from + Vector2(5.0, size), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, GOLD)
