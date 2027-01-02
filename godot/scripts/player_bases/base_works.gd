extends RefCounted
## What nights that were held teach a base to build for the next ones: a walkway to fight from behind
## the wall, a floodlight on each side that draws infected to where it shines, and a trench of fuel
## round it all. Where they stand and how they look. player_base_compound.gd keeps them, base_attack.gd
## and base_siege.gd know what they do.
##
## A side is counted as the sections of the wall are: 0 has the gate, and on round from there. What is
## said here of a side has x along the wall and z out through it.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const SIDES := 4
const COUNT := 7  # Sections of a side.

const UNDER := 1.05  # Metres from the edge of the wall down to the planks: over it standing, hidden crouched.
const DECK := Vector2(12.86, 13.76)  # From the core to its two edges.
const THICK := 0.09
## Those without planks: the gate, and to both sides of it, where its leaves go when it opens.
const BARE: Array[int] = [2, 3, 4]
## Where the ladders are, along each side, clear of everything that can be built.
const LADDERS := [[-7.4, 7.4], [6.2], [7.4], [6.2]]

const POLES: Array[float] = [-6.0, -6.0, 2.0, -6.0]  # Along each side.
const POLE_OUT := 12.66
const POLE_TALL := 5.6
const LEVER := 0.75  # The trench is lit from a lever, so far beside the pole.
const SHINES := 58.0  # Metres.

const DITCH := 19.0  # Metres from the core, square, to the middle of the trench.
const DITCH_WIDE := 1.3
const BURNS := 18.0  # Seconds,
const SOAKS := 70.0  # and how long it takes until there is enough fuel in it again.
const LIGHT_UP := 15  # What that costs, in scrap.
const AFTER := 3.0  # Seconds that somebody burns on who went through it.
const SEARS := 0.36  # Of harm, with every
const SEAR_EVERY := 0.5  # of a second.
## What `ditch` of a base says besides the side that burns.
const READY := -1
const SOAKING := -2


static func turned(side: int) -> Basis:
	return Basis(Vector3.UP, side * PI * 0.5)


static func has_deck(section: int, gate_side := 0) -> bool:
	return section / COUNT != gate_side or section % COUNT not in BARE


## How high the planks are at each joint of a side, in the base's own space: eight of them.
static func deck(ground: Ground, tier: int, side: int) -> PackedFloat32Array:
	var tops := PackedFloat32Array()
	for k in range(-1, COUNT + 1):
		var section := posmod(side * COUNT + k, Catalog.SECTIONS)
		tops.append(ground.span(Catalog.section_offset(section), Vector2(Look.PANEL * 0.5, Look.wall_thickness(tier) * 0.5), section / COUNT * PI * 0.5).y)
	var found := PackedFloat32Array()
	for k in COUNT + 1:
		found.append((tops[k] + tops[k + 1]) * 0.5 + Look.wall_height(tier) - UNDER)
	return found


## How high they are above this place along a side.
static func deck_at(ground: Ground, tier: int, side: int, x: float) -> float:
	var joints := deck(ground, tier, side)
	var at := clampf((x + Catalog.COMPOUND) / Look.PANEL, 0.0, COUNT - 0.001)
	return lerpf(joints[int(at)], joints[int(at) + 1], at - int(at))


## `worn` as for the walls: where a section is down its planks went with it.
static func raise_deck(ground: Ground, tier: int, trim: Color, worn: Dictionary, gate_side := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Walkway"
	var spots: Array[Transform3D] = []
	var body := Look._body(root, "wood")
	var middle := (DECK.x + DECK.y) * 0.5
	for side in SIDES:
		var joints := deck(ground, tier, side)
		var turn := turned(side)
		for k in COUNT:
			var section := side * COUNT + k
			if not has_deck(section, gate_side) or worn.get(section, 0) == 2:
				continue
			var from := turn * Vector3(-Catalog.COMPOUND + k * Look.PANEL, joints[k], middle)
			var to := turn * Vector3(-Catalog.COMPOUND + (k + 1) * Look.PANEL, joints[k + 1], middle)
			var along := (to - from) / Look.PANEL
			# It leans with the wall, but its legs stay upright.
			spots.append(Transform3D(Basis(along, Vector3.UP, turn.z), (from + to) * 0.5))
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(from.distance_to(to) + 0.04, THICK, DECK.y - DECK.x)
			shape.shape = box
			var flat := along.normalized()
			shape.transform = Transform3D(Basis(flat, turn.z.cross(flat), turn.z), (from + to) * 0.5 - Vector3.UP * THICK * 0.5)
			body.add_child(shape)
	Look._row(root, "deck|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_deck(kit, trim), spots)
	return root


static func _draw_deck(kit: Kit, trim: Color) -> void:
	var wide := DECK.y - DECK.x
	var steel := Look._paint(Look.STEEL)
	var dark := Look._paint(Look.STEEL_DARK)
	# Three planks along it, no two of them alike, with a worn one among them.
	for n in 3:
		var z := -wide * 0.5 + (n + 0.5) * wide / 3.0
		for half: float in [-1.0, 1.0]:
			var tint := Look.WOOD.darkened(0.06 + 0.09 * ((n * 2 + int(half > 0.0)) % 3))
			kit.box(Vector3(half * 1.0, -THICK * 0.5, z), Vector3(1.985, THICK, wide / 3.0 - 0.018), Look._paint(tint, Surface.Kind.WOOD), Basis.IDENTITY, 0.012)
	# A lip on the side of the yard, so that nobody steps off it backwards without noticing.
	kit.box(Vector3(0, 0.05, -wide * 0.5 + 0.02), Vector3(3.98, 0.1, 0.035), trim, Basis.IDENTITY, 0.006)
	for x: float in [-1.55, 0.0, 1.55]:
		# Brackets from the wall, and a leg under every other one.
		kit.box(Vector3(x, -THICK - 0.04, 0.0), Vector3(0.07, 0.08, wide), steel, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(x, -THICK - 0.06, -wide * 0.42), Vector3(x, -0.78, wide * 0.44), 0.022, dark, 5)
	kit.tube(Vector3(0, -THICK, -wide * 0.42), Vector3(0, -3.2, -wide * 0.42), 0.034, steel, 6)


## Where a ladder stands at its foot in the base's own space, looking into the yard, and how tall it is.
static func ladders(ground: Ground, tier: int, worn: Dictionary) -> Array:
	var found := []
	for side in SIDES:
		for x: float in LADDERS[side]:
			var section := side * COUNT + clampi(floori((x + Catalog.COMPOUND) / Look.PANEL), 0, COUNT - 1)
			if worn.get(section, 0) == 2:
				continue
			var foot := turned(side) * Vector3(x, 0.0, DECK.x - 0.05)
			foot.y = ground.height(foot.x, foot.z)
			found.append([Transform3D(turned(side) * Basis(Vector3.UP, PI), foot), deck_at(ground, tier, side, x) - foot.y])
	return found


# The guns on the wall

## Where they stand, the first beside the gate and the second at the back: [side, how far along it].
const GUNS := [[0, 11.9], [2, -4.0]]
const GUN_OUT := 13.76


## [[section, frame], ...] for as many as there are. A frame is on the planks with -z out over the wall.
static func guns(ground: Ground, tier: int, many: int, worn: Dictionary) -> Array:
	var found := []
	for i in mini(many, GUNS.size()):
		var side: int = GUNS[i][0]
		var x: float = GUNS[i][1]
		var section := side * COUNT + clampi(floori((x + Catalog.COMPOUND) / Look.PANEL), 0, COUNT - 1)
		if worn.get(section, 0) == 2:
			continue
		var at := turned(side) * Vector3(x, 0.0, GUN_OUT)
		at.y = deck_at(ground, tier, side, x)
		found.append([section, Transform3D(turned(side) * Basis(Vector3.UP, PI), at)])
	return found


# Floodlights

static func pole_spot(ground: Ground, side: int) -> Vector3:
	var at := turned(side) * Vector3(POLES[side], 0.0, POLE_OUT)
	at.y = ground.height(at.x, at.z)
	return at


static func lever_spot(ground: Ground, side: int) -> Vector3:
	var at := turned(side) * Vector3(POLES[side] + LEVER, 0.0, POLE_OUT)
	at.y = ground.height(at.x, at.z)
	return at


## One pole on each side. What shines on it is under "Shine", for show_flood.
static func raise_floods(ground: Ground, trim: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Floods"
	for side in SIDES:
		var pole := Node3D.new()
		pole.name = "Pole%d" % side
		pole.transform = Transform3D(turned(side), pole_spot(ground, side))
		root.add_child(pole)
		Look._stand(pole, "flood|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_flood(kit, trim))
		Look._solid(Look._body(pole), Vector3(0.14, POLE_TALL + Look.DEEP, 0.14), Vector3(0, (POLE_TALL - Look.DEEP) * 0.5, 0))
		if Look.solids_only:
			continue
		var shine := Node3D.new()
		shine.name = "Shine"
		shine.visible = false
		pole.add_child(shine)
		Look._stand(shine, "floodshine", _draw_flood_glass, false)
		for glass: Node in shine.get_children():
			glass.remove_meta(&"lit")  # It goes by its own switch.
		var light := SpotLight3D.new()
		light.name = "Light"
		light.position = Vector3(0, POLE_TALL, 0.4)
		light.rotation = Vector3(-0.2, PI, 0)
		light.spot_range = SHINES
		light.spot_angle = 46.0
		light.spot_attenuation = 0.65
		light.spot_angle_attenuation = 0.7
		light.light_energy = 9.0
		light.light_color = Color("FFF3D6")
		light.shadow_enabled = false
		shine.add_child(light)
	return root


static func _draw_flood(kit: Kit, trim: Color) -> void:
	var steel := Look._paint(Look.STEEL)
	var dark := Look._paint(Look.STEEL_DARK)
	kit.box(Vector3(0, (0.2 - Look.DEEP) * 0.5, 0), Vector3(0.44, Look.DEEP + 0.2, 0.44), Look._paint(Look.CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.03)
	kit.tube(Vector3(0, 0.2, 0), Vector3(0, POLE_TALL, 0), 0.06, steel, 10, 0.045)
	kit.box(Vector3(0, POLE_TALL + 0.02, 0.02), Vector3(1.35, 0.08, 0.08), steel, Basis.IDENTITY, 0.0)
	# The switch, on the side of the yard, and its cable up the pole.
	kit.box(Vector3(0, 1.32, -0.12), Vector3(0.26, 0.36, 0.14), trim, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 1.32, -0.205), Vector3(0.05, 0.13, 0.05), Look._paint(Look.RED), Basis(Vector3.RIGHT, 0.4), 0.0)
	kit.tube(Vector3(0.06, 1.5, -0.06), Vector3(0.05, POLE_TALL, -0.05), 0.013, Look._paint(Look.RUBBER), 5)
	for side: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.UP, side * 0.3) * Basis(Vector3.RIGHT, 0.2)
		var at := Vector3(side * 0.42, POLE_TALL + 0.24, 0.1)
		kit.box(at, Vector3(0.56, 0.36, 0.16), dark, tilt, 0.03)
		kit.box(at + tilt * Vector3(0, 0, 0.085), Vector3(0.52, 0.32, 0.02), Look._paint(Look.PALE), tilt, 0.0)
		for n in 4:
			kit.box(at + tilt * Vector3(-0.21 + n * 0.14, 0, -0.1), Vector3(0.02, 0.3, 0.06), dark, tilt, 0.0)


static func _draw_flood_glass(kit: Kit) -> void:
	kit.batch = "lit"
	for side: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.UP, side * 0.3) * Basis(Vector3.RIGHT, 0.2)
		kit.box(Vector3(side * 0.42, POLE_TALL + 0.24, 0.1) + tilt * Vector3(0, 0, 0.102), Vector3(0.47, 0.27, 0.02), Color("FFF6DE"), tilt, 0.0)
	kit.batch = "main"


## Only the one on this side shines, or none for -1.
static func show_flood(floods: Node3D, side: int) -> void:
	for each in SIDES:
		var shine := floods.get_node_or_null("Pole%d/Shine" % each) as Node3D
		if shine and shine.visible != (each == side):
			shine.visible = each == side


# The trench

## A line all round but for the way to the gate: where each piece lies, by side.
static func ditch_spots(ground: Ground, side: int, step: float, gate_side := 0) -> Array[Transform3D]:
	var spots: Array[Transform3D] = []
	var count := roundi(DITCH * 2.0 / step)
	var long := DITCH * 2.0 / count
	for k in count:
		var x := -DITCH + (k + 0.5) * long
		if side == gate_side and absf(x) - long * 0.5 < Catalog.WIRE_GAP - 0.1:
			continue
		var from := turned(side) * Vector3(x - long * 0.5, 0, DITCH)
		var to := turned(side) * Vector3(x + long * 0.5, 0, DITCH)
		from.y = ground.height(from.x, from.z)
		to.y = ground.height(to.x, to.z)
		spots.append(Transform3D(Basis((to - from) / long, Vector3.UP, turned(side).z), (from + to) * 0.5))
	return spots


static func raise_ditch(ground: Ground, trim: Color, gate_side := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Trench"
	var step := DITCH * 2.0 / 19.0
	var spots: Array[Transform3D] = []
	for side in SIDES:
		spots.append_array(ditch_spots(ground, side, step, gate_side))
		var lever := Node3D.new()
		lever.name = "Lever%d" % side
		lever.transform = Transform3D(turned(side), lever_spot(ground, side))
		root.add_child(lever)
		Look._stand(lever, "ditchlever|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_lever(kit, trim))
	Look._row(root, "ditch", func(kit: Kit) -> void: _draw_ditch(kit, step), spots, false)
	return root


## Two low banks of turned earth, and between them ground that is black with fuel.
static func _draw_ditch(kit: Kit, long: float) -> void:
	var half := DITCH_WIDE * 0.5
	var soil := Surface.marked(Color("7A6044"), Surface.Kind.EARTH)
	var wet := Surface.marked(Color("2A2320"), Surface.Kind.EARTH)
	kit.box(Vector3(0, -0.05, 0), Vector3(long + 0.02, 0.18, half * 1.5), wet, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		for n in 3:
			var x := (n - 1) * long / 3.0
			var high := 0.17 + 0.05 * ((n * 2 + int(side > 0.0)) % 3)
			kit.box(Vector3(x, high * 0.5 - 0.12, side * half), Vector3(long / 3.0 + 0.06, high + 0.24, 0.46), soil.darkened(0.05 * ((n + int(side > 0.0)) % 2)), Basis(Vector3.UP, 0.07 * (n - 1) * side), 0.1)


static func _draw_lever(kit: Kit, trim: Color) -> void:
	var steel := Look._paint(Look.STEEL)
	var red := Look._paint(Look.RED)
	# A drum of fuel on its stand, a valve on a pipe that goes down to the trench, and the lighter.
	kit.box(Vector3(0, 0.04, 0), Vector3(0.52, 0.12, 0.52), Look._paint(Look.STEEL_DARK), Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0, 0.1, 0), Vector3(0, 0.92, 0), 0.21, red, 14)
	for y: float in [0.34, 0.66]:
		kit.tube(Vector3(0, y, 0), Vector3(0, y + 0.035, 0), 0.222, red.darkened(0.2), 14)
	kit.tube(Vector3(0, 0.92, 0), Vector3(0, 1.16, 0), 0.03, steel, 8)
	kit.box(Vector3(0, 1.2, -0.02), Vector3(0.16, 0.12, 0.14), trim, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0.09, 1.2, -0.02), Vector3(0.19, 1.42, -0.1), 0.014, steel, 6)
	kit.tube(Vector3(0.18, 1.4, -0.095), Vector3(0.2, 1.46, -0.115), 0.03, Look._paint(Look.HAZARD), 8)
	kit.tube(Vector3(0, 0.2, 0.2), Vector3(0, -0.4, 0.5), 0.035, steel, 6)


## Whether a place, in the base's own space, is in the part of the trench on this side.
static func in_ditch(off: Vector3, side: int, gate_side := 0) -> bool:
	var at := turned(side).inverse() * off
	return absf(at.z - DITCH) < DITCH_WIDE * 0.5 + 0.2 and absf(at.x) < DITCH + 0.5 and (side != gate_side or absf(at.x) > Catalog.WIRE_GAP)
