class_name PoiKitPit
extends RefCounted
## The Pit: an old brick hall behind the post office where people settle things. A lobby with the
## ringside board, a gate to a boarded floor, and stands all the way round over it. What is where
## is in pit_site.gd, because the referee has to know it too.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Site := preload("res://scripts/matches/pit_site.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat

const WALL := PoiParts.WALL
const DECK := 0.18
const STAIR_WIDE := 1.5
const STAIR_FROM := 9.4  # Where the flights start, from the middle, and where they arrive.
const STAIR_TO := 13.9
const PAINT := 0.012  # Lines on the floor are paint.


static func raise(b: PoiBuilder) -> void:
	b.push(Site.AT.x, 0, Site.AT.y)
	b.group(&"ThePit")
	b.plinth(Rect2(-Site.WIDE * 0.5 - 0.5, -Site.DEEP * 0.5 - 0.5, Site.WIDE + 1.0, Site.DEEP + 3.2), Site.FLOOR, P.CONCRETE, P.CONCRETE_DARK)
	b.push(0, Site.FLOOR, 0)
	_hall(b)
	_floor(b)
	_stands(b)
	_cover(b)
	_boards(b)
	b.pop()
	b.pop()


static func _hall(b: PoiBuilder) -> void:
	var wide := Site.WIDE
	var deep := Site.DEEP
	var front := [PoiParts.doorway(0, 2.6, 2.9, P.CHARCOAL)]
	var back := []
	for x: float in [-13.6, -8.2, 8.2, 13.6]:
		front.append(PoiParts.clear_window(x, 4.5, 2.4, 1.9))
	for x: float in [-13.6, -8.2, 8.2, 13.6]:
		back.append(PoiParts.clear_window(x, 4.5, 2.4, 1.9))
	var side := []
	for x: float in [-7.4, 0.0, 7.4]:
		side.append(PoiParts.clear_window(x, 4.5, 2.6, 1.9))
	PoiParts.walls(b, wide, deep, Site.TALL, P.BRICK, front, back, side, side, P.STONE_LIGHT)
	# Whitewash inside, which gives the lamps something to light.
	var at := deep * 0.5 - WALL
	_wash(b, Vector3(0, 0, at), 180.0, wide - WALL * 2.0, front)
	_wash(b, Vector3(0, 0, -at), 0.0, wide - WALL * 2.0, back)
	_wash(b, Vector3(wide * 0.5 - WALL, 0, 0), -90.0, at * 2.0, side)
	_wash(b, Vector3(WALL - wide * 0.5, 0, 0), 90.0, at * 2.0, side)
	b.push(0, Site.TALL, 0)
	PoiParts.gable(b, wide, deep, 3.6, P.SLATE, P.BRICK, P.STONE_LIGHT)
	b.pop()
	var was := b.use(Tier.DETAIL)
	# Brick piers between the windows, and the trusses that they carry.
	for x: float in [-10.9, -5.4, 5.4, 10.9]:
		for way: float in [-1.0, 1.0]:
			b.clad(Surface.Kind.BRICK)
			b.box(Vector3(x, Site.TALL * 0.5, way * (deep * 0.5 + 0.09)), Vector3(0.7, Site.TALL, 0.2), P.BRICK)
			b.clad(PoiBuilder.GUESS)
			b.box(Vector3(x, Site.TALL - 0.1, way * (deep * 0.5 + 0.11)), Vector3(0.86, 0.2, 0.26), P.STONE_LIGHT)
	for x: float in [-10.9, -5.4, 0.0, 5.4, 10.9]:
		_truss(b, x)
	# The name over the door.
	b.box(Vector3(0, 5.35, deep * 0.5 + 0.06), Vector3(7.4, 1.7, 0.12), P.CHARCOAL)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(0, 5.35 + way * 0.9, deep * 0.5 + 0.09), Vector3(7.6, 0.1, 0.18), P.STEEL_DARK)
		b.box(Vector3(way * 3.75, 5.35, deep * 0.5 + 0.09), Vector3(0.1, 1.9, 0.18), P.STEEL_DARK)
	b.letter("THE PIT", Vector3(0, 5.35, deep * 0.5 + 0.13), 1.15, P.RED, true)
	b.use(was)
	PoiParts.porch(b, 0, deep * 0.5, 5.4, 1.9, 3.0, P.CHARCOAL, P.STEEL_DARK)
	b.lamp(Vector3(0, 2.7, deep * 0.5 + 1.1), 7.0, 0.7)
	for x: float in [-6.4, 6.4]:
		PoiParts.bench(b, x, deep * 0.5 + 0.9, 180.0)


## A coat of plaster on the inner face of a wall, round the holes that wall has.
static func _wash(b: PoiBuilder, at: Vector3, yaw: float, wide: float, holes: Array) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.clad(Surface.Kind.PLAIN)
	var gaps: Array = holes.map(func(hole: Dictionary) -> Rect2:
		var r: Rect2 = hole["at"]
		return Rect2(-r.end.x, r.position.y, r.size.x, r.size.y).grow(0.02))
	gaps.sort_custom(func(one: Rect2, two: Rect2) -> bool: return one.position.x < two.position.x)
	var from := -wide * 0.5
	for gap: Rect2 in gaps:
		_coat(b, from, gap.position.x, 0.0, Site.TALL)
		_coat(b, gap.position.x, gap.end.x, 0.0, gap.position.y)
		_coat(b, gap.position.x, gap.end.x, gap.end.y, Site.TALL)
		from = gap.end.x
	_coat(b, from, wide * 0.5, 0.0, Site.TALL)
	b.clad(PoiBuilder.GUESS)
	b.pop()


static func _coat(b: PoiBuilder, x0: float, x1: float, y0: float, y1: float) -> void:
	if x1 - x0 > 0.03 and y1 - y0 > 0.03:
		b.box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.01), Vector3(x1 - x0, y1 - y0, 0.02), P.CREAM)


static func _truss(b: PoiBuilder, x: float) -> void:
	var half := Site.DEEP * 0.5 - WALL
	var y := Site.TALL - 0.12
	b.bar(Vector3(x, y, -half), Vector3(x, y, half), 0.16, 0.24, P.STEEL_DARK)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(x, y + 0.2, way * half), Vector3(x, Site.TALL + 3.25, 0.0), 0.16, 0.2, P.STEEL_DARK)
		b.bar(Vector3(x, y, way * half * 0.5), Vector3(x, Site.TALL + 1.75, way * half * 0.5), 0.1, 0.1, P.STEEL_DARK)
		b.bar(Vector3(x, y, 0.0), Vector3(x, Site.TALL + 1.7, way * half * 0.5), 0.1, 0.1, P.STEEL_DARK)
	b.bar(Vector3(x, y, 0.0), Vector3(x, Site.TALL + 3.3, 0.0), 0.1, 0.1, P.STEEL_DARK)


## The fight floor is worn boards with a painted ring and a corner for either side.
static func _floor(b: PoiBuilder) -> void:
	var ring := Site.RING
	var mid := ring.get_center()
	b.clad(Surface.Kind.WOOD)
	b.box(Vector3(mid.x, PAINT * 0.5 - 0.02, mid.y), Vector3(ring.size.x, PAINT + 0.04, ring.size.y), P.TIMBER_LIGHT)
	b.clad(PoiBuilder.GUESS)
	var was := b.use(Tier.DETAIL)
	var line := PAINT + 0.014
	b.turned([Vector2(5.0, line), Vector2(4.8, line)] as Array[Vector2], 48, [P.WHITE], Vector3(mid.x, 0, mid.y))
	for way: float in [-1.0, 1.0]:
		var tint := P.RED if way < 0.0 else P.SKY
		b.box(Vector3(way * 10.4, line - 0.006, mid.y), Vector3(0.22, 0.012, ring.size.y - 0.6), tint)
	b.use(was)


static func _stands(b: PoiBuilder) -> void:
	var y := Site.STANDS
	var ring := Site.RING
	var x1 := Site.WIDE * 0.5 - WALL
	var z1 := Site.DEEP * 0.5 - WALL
	# The hoarding round the floor. It carries the edge of the stands.
	var tall := y - DECK
	var long := ring.size.y
	var mid := ring.get_center().y
	for way: float in [-1.0, 1.0]:
		b.push(way * ring.end.x, 0, mid, -90.0 * way)
		_hoarding(b, long, tall)
		b.pop()
	b.push(0, 0, ring.position.y)
	_hoarding(b, ring.size.x, tall)
	b.pop()
	b.push(0, 0, ring.end.y, 180)
	_hoarding(b, ring.size.x, tall, [PoiParts.gap(0, Site.GATE_WIDE, Site.GATE_TALL)])
	b.pop()
	# From the lobby the same wall is brick.
	b.push(0, 0, ring.end.y + WALL * 2.0 - 0.02)
	PoiParts.wall(b, x1 * 2.0, tall, P.BRICK, [PoiParts.gap(0, Site.GATE_WIDE, Site.GATE_TALL)], P.STONE_LIGHT)
	b.pop()
	# The decks: left, right, back, and the front one over the lobby with a way up at either end.
	var top := y - DECK * 0.5
	var ex := ring.end.x
	var lobby := ring.end.y
	var stair := z1 - STAIR_WIDE - 0.3
	for way: float in [-1.0, 1.0]:
		_deck(b, Rect2(ex if way > 0.0 else -x1, -z1, x1 - ex, lobby + z1), top)
		_deck(b, Rect2(STAIR_TO if way > 0.0 else -x1, stair, x1 - STAIR_TO, z1 - stair), top)
	_deck(b, Rect2(-ex, -z1, ex * 2.0, ring.position.y + z1), top)
	_deck(b, Rect2(-x1, lobby, x1 * 2.0, stair - lobby), top)
	_deck(b, Rect2(-STAIR_FROM, stair, STAIR_FROM * 2.0, z1 - stair), top)
	# Rails at the edge over the floor, and round the stairwells.
	var in_x := ex + 0.08
	var in_z := Vector2(ring.position.y - 0.08, lobby + 0.08)
	for way: float in [-1.0, 1.0]:
		PoiParts.rail(b, Vector3(way * in_x, y, in_z.x), Vector3(way * in_x, y, in_z.y), P.STEEL_DARK, 1.05, 4)
		PoiParts.rail(b, Vector3(way * STAIR_FROM, y, stair), Vector3(way * STAIR_TO, y, stair), P.STEEL_DARK, 1.05, 3)
		PoiParts.rail(b, Vector3(way * STAIR_FROM, y, stair), Vector3(way * STAIR_FROM, y, z1), P.STEEL_DARK, 1.05, 3)
		var lane := z1 - STAIR_WIDE * 0.5 - 0.12
		PoiParts.flight(b, Vector3(way * STAIR_FROM, 0, lane), Vector3(way * STAIR_TO, y, lane), STAIR_WIDE, P.TIMBER, P.STEEL_DARK, 0)
		# A handrail on the open side, up to where the deck begins.
		PoiParts.rail(b, Vector3(way * STAIR_FROM, 0, lane - STAIR_WIDE * 0.5 - 0.02), Vector3(way * lerpf(STAIR_FROM, STAIR_TO, 0.62), y * 0.62, lane - STAIR_WIDE * 0.5 - 0.02), P.STEEL_DARK, 0.95, 2)
	for z: float in [in_z.x, in_z.y]:
		PoiParts.rail(b, Vector3(-in_x, y, z), Vector3(in_x, y, z), P.STEEL_DARK, 1.05, 4)
	# Two posts carry the front deck where the lobby is widest.
	for x: float in [-6.6, 6.6]:
		b.block(Vector3(x, tall * 0.5, stair), Vector3(0.22, tall, 0.22), P.STEEL_DARK)
	# Seats, with room to walk behind them.
	for x: float in [-6.0, -2.0, 2.0, 6.0]:
		PoiParts.bench(b, x, lobby + 1.9, 180.0, y)
		PoiParts.bench(b, x, ring.position.y - 1.5, 0.0, y)
	for z: float in [-6.6, -2.8, 1.0, 4.8]:
		PoiParts.bench(b, -ex - 1.5, z, 90.0, y)
		PoiParts.bench(b, ex + 1.5, z, -90.0, y)
	# Light: a row of hoods low over the floor, and two in the lobby.
	var was := b.use(Tier.DETAIL)
	for x: float in [-7.4, 0.0, 7.4]:
		for z: float in [-4.4, 2.8]:
			_hood(b, Vector3(x, 6.1, z), Site.TALL - 0.24)
	for x: float in [-3.4, 4.6]:
		_hood(b, Vector3(x, 2.72, lobby + 2.7), tall)
	b.use(was)
	# What they give is in pit_boards.gd, as it burns all day.


## Boards on a frame, looking at the floor.
static func _hoarding(b: PoiBuilder, wide: float, tall: float, holes: Array = []) -> void:
	PoiParts.wall(b, wide, tall, P.TIMBER, holes, P.TIMBER_DARK, Surface.Kind.WOOD)
	var was := b.use(Tier.DETAIL)
	var gate := 0.0 if holes.is_empty() else Site.GATE_WIDE * 0.5 + 0.1
	for y: float in [0.16, tall - 0.12]:
		if gate > 0.0 and y < 1.0:
			for way: float in [-1.0, 1.0]:
				b.box(Vector3(way * (wide * 0.5 + gate) * 0.5, y, 0.04), Vector3(wide * 0.5 - gate, 0.26, 0.08), P.TIMBER_DARK)
		else:
			b.box(Vector3(0, y, 0.04), Vector3(wide, 0.2, 0.08), P.TIMBER_DARK)
	var posts := roundi(wide / 2.7)
	for k in posts + 1:
		var x := lerpf(-wide * 0.5 + 0.08, wide * 0.5 - 0.08, float(k) / posts)
		if absf(x) > gate:
			b.box(Vector3(x, tall * 0.5, 0.035), Vector3(0.14, tall, 0.07), P.TIMBER_DARK)
	if gate > 0.0:
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(way * (gate + 0.02), Site.GATE_TALL * 0.5, 0.05), Vector3(0.2, Site.GATE_TALL, 0.1), P.STEEL_DARK)
		b.box(Vector3(0, Site.GATE_TALL + 0.1, 0.05), Vector3(gate * 2.0 + 0.24, 0.2, 0.1), P.STEEL_DARK)
	b.use(was)


static func _deck(b: PoiBuilder, area: Rect2, y: float) -> void:
	var mid := area.get_center()
	b.clad(Surface.Kind.WOOD)
	b.block(Vector3(mid.x, y, mid.y), Vector3(area.size.x, DECK, area.size.y), P.TIMBER)
	b.clad(PoiBuilder.GUESS)


## An enamel hood on a rod.
static func _hood(b: PoiBuilder, at: Vector3, from: float) -> void:
	b.pipe(at + Vector3.UP * 0.2, Vector3(at.x, from, at.z), 0.02, P.CHARCOAL, 6)
	b.turned([Vector2(0.44, 0.0), Vector2(0.42, 0.05), Vector2(0.14, 0.2), Vector2(0.09, 0.3), Vector2(0, 0.32)] as Array[Vector2], 18, [P.GREEN], at)
	b.turned([Vector2(0, 0.03), Vector2(0.4, 0.03)] as Array[Vector2], 18, [P.WHITE], at)
	b.skin = Coat.GLOW
	b.turned([Vector2(0, -0.05), Vector2(0.08, -0.02), Vector2(0.09, 0.04), Vector2(0, 0.06)] as Array[Vector2], 10, [P.WARM], at)
	b.skin = Coat.MATTE


## Something to be behind, the same from both ends.
static func _cover(b: PoiBuilder) -> void:
	var mid := Site.RING.get_center().y
	b.push(0, PAINT, mid)
	# Two blocks and one on top, in the middle.
	b.block(Vector3(-0.66, 0.5, 0), Vector3(1.24, 1.0, 1.3), P.CONCRETE)
	b.block(Vector3(0.66, 0.5, 0), Vector3(1.24, 1.0, 1.3), P.CONCRETE_DARK)
	b.block(Vector3(0, 1.42, 0), Vector3(1.24, 0.84, 1.3), P.CONCRETE)
	for way: float in [-1.0, 1.0]:
		_barrier(b, Vector3(way * 4.7, 0, way * 4.6), 0.0)
		_barrier(b, Vector3(way * 4.7, 0, way * -4.6), 90.0)
		_barrier(b, Vector3(way * 8.4, 0, 0), 90.0)
		for z: float in [-6.2, 6.2]:
			_pillar(b, Vector3(way * 8.2, 0, z))
	b.pop()


## A stub of brick with a cap, taller than anybody.
static func _pillar(b: PoiBuilder, at: Vector3) -> void:
	b.clad(Surface.Kind.BRICK)
	b.block(at + Vector3.UP * 0.92, Vector3(1.24, 1.84, 1.24), P.BRICK)
	b.clad(PoiBuilder.GUESS)
	b.block(at + Vector3.UP * 1.91, Vector3(1.38, 0.14, 1.38), P.STONE_LIGHT)


## A cast road barrier, waist high.
static func _barrier(b: PoiBuilder, at: Vector3, yaw: float) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.push(0, 0, 0, 90)
	b.prism([Vector2(-0.36, 0), Vector2(0.36, 0), Vector2(0.36, 0.12), Vector2(0.17, 0.42), Vector2(0.11, 1.05), Vector2(-0.11, 1.05), Vector2(-0.17, 0.42), Vector2(-0.36, 0.12)] as Array[Vector2], -1.25, 1.25, P.CONCRETE)
	b.pop()
	b.pop()


static func _boards(b: PoiBuilder) -> void:
	var was := b.use(Tier.DETAIL)
	_panel(b, Site.BOARD, 0.0, Site.BOARD_SIZE)
	for row in Site.SCORES:
		_panel(b, row[0], row[1], Site.SCORE_SIZE)
	b.use(was)


## A dark board in a steel frame, with its middle on the wall behind it.
static func _panel(b: PoiBuilder, at: Vector3, yaw: float, size: Vector2) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0, 0.0), Vector3(size.x, size.y, 0.06), P.RUBBER)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * (size.x * 0.5 + 0.04), 0, 0.02), Vector3(0.1, size.y + 0.18, 0.12), P.STEEL_DARK)
		b.box(Vector3(0, way * (size.y * 0.5 + 0.04), 0.02), Vector3(size.x + 0.18, 0.1, 0.12), P.STEEL_DARK)
	b.pop()
