extends RefCounted
## What stands at the places of "Orange Tape" and "Night Watch": the lookout's note on its post, the
## lean-to in the trees, the heap of wood on the summit, Henry Okafor's box and the basket on the pier.
## story_props.gd asks for them. `on` is its node, with +z in front and y = 0 for the floor.

const Kit := preload("res://scripts/map_kit.gd")
const Fire := preload("res://scripts/missions/story_fire.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const PAPER := Color("D6C9A6")
const INK := Color("2A2621")
const STEEL := Color("8B9498")
const DARK := Color("262A2D")
const BARK := Color("5C4836")
const TIMBER := Color("7A5A3C")
const GREY_WOOD := Color("83786A")
const TAPE := Color("FF6A13")
const TARP := Color("4F6150")
const WOOL := Color("6F4038")
const NEEDLES := Color("4B5A34")
const BLUE := Color("2F5B8A")
const WICKER := Color("A9834F")


## A post in the ground with her note nailed to it, a roll of tape on a nail and the first bit of it tied round.
static func nail_note(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.75, 0), Vector3(0.11, 1.7, 0.11), GREY_WOOD, Basis.IDENTITY, 0.012)
		kit.box(Vector3(0, 1.3, 0.066), Vector3(0.34, 0.42, 0.02), TIMBER, Basis.IDENTITY, 0.004)
		kit.box(Vector3(0, 1.3, 0.078), Vector3(0.24, 0.32, 0.004), PAPER, Basis(Vector3.BACK, 0.03), 0.0)
		for i in 10:
			kit.box(Vector3(-0.01 * (i % 3), 1.42 - 0.026 * i, 0.081), Vector3(0.18 - 0.03 * (i % 3), 0.005, 0.001), INK, Basis(Vector3.BACK, 0.03), 0.0)
		kit.tube(Vector3(0, 1.44, 0.075), Vector3(0, 1.44, 0.088), 0.008, STEEL, 8)
		# The roll that she did not need any more, on a nail at the side.
		kit.tube(Vector3(0.05, 1.03, 0), Vector3(0.14, 1.03, 0), 0.006, STEEL, 6)
		kit.tube(Vector3(0.07, 0.98, 0), Vector3(0.12, 0.98, 0), 0.06, TAPE, 16)
		kit.tube(Vector3(0.068, 0.98, 0), Vector3(0.122, 0.98, 0), 0.028, DARK, 12)
		_knot(kit, 0.84, 0.085))
	on._solid(Vector3(0, 0.75, 0), Vector3(0.14, 1.7, 0.14), "wood")
	on.targets.append([0, on, AABB(Vector3(-0.19, 1.06, 0.0), Vector3(0.38, 0.5, 0.12))])


## Tape round something upright, with its ends hanging down.
static func _knot(kit: Kit, high: float, half: float) -> void:
	for y: float in [-0.03, 0.02]:
		kit.tube(Vector3(0, high + y, 0), Vector3(0, high + y + 0.045, 0), half, TAPE, 8)
	for row: Array in [[0.5, 0.42, 0.34], [-0.45, 0.5, -0.22], [0.05, 0.34, 0.1]]:
		var way := Basis(Vector3.UP, row[0]) * Basis(Vector3.BACK, row[2])
		kit.box(Vector3(0, high, 0) + way * Vector3(0, -row[1] * 0.5, half + 0.012), Vector3(0.055, row[1], 0.004), TAPE, way, 0.0)


## One mark of the trail: a dead young pine, stripped of its branches, with the tape at the height of a head.
static func tie_mark(kit: Kit) -> void:
	kit.tube(Vector3(0, -0.3, 0), Vector3(0.03, 1.1, 0.02), 0.036, BARK, 7, 0.03)
	kit.tube(Vector3(0.03, 1.1, 0.02), Vector3(0.0, 2.15, 0.0), 0.03, BARK, 7, 0.012)
	for row: Array in [[0.7, 0.6, 0.3], [1.15, 2.7, 0.24], [1.95, 4.4, 0.2], [2.0, 1.2, 0.17]]:
		var out := Vector3(cos(row[1]), 0.45, sin(row[1])) * float(row[2])
		kit.tube(Vector3(0.02, row[0], 0.01), Vector3(0.02, row[0], 0.01) + out, 0.011, BARK.darkened(0.1), 5, 0.004)
	# Wound round it many times, so that it is seen from the one before.
	for i in 5:
		kit.tube(Vector3(0.012, 1.42 + 0.07 * i, 0.01), Vector3(0.012, 1.485 + 0.07 * i, 0.01), 0.085 + 0.006 * (i % 2), TAPE, 10)
	for i in 5:
		var long: float = [0.95, 0.7, 0.85, 0.6, 0.78][i]
		var way := Basis(Vector3.UP, TAU * i / 5.0 + 0.3) * Basis(Vector3.RIGHT, -0.34 - 0.12 * (i % 2))
		kit.box(Vector3(0.012, 1.74, 0.01) + way * Vector3(0, -long * 0.5, 0.08), Vector3(0.1, long, 0.006), TAPE, way, 0.0)


## Three people lived here: a roof of branches and a tarp between two trunks, one blanket, a dead
## fire in a ring of stones. What lies on the slope lies as the slope does.
static func pitch(on: Node3D) -> void:
	_tilt(on)
	on._piece(func(kit: Kit) -> void:
		for x: float in [-1.5, 1.5]:
			kit.tube(Vector3(x, -0.5, 0.55), Vector3(x, 1.72, 0.55), 0.07, BARK, 8, 0.055)
			kit.tube(Vector3(x, 1.5, 0.55), Vector3(x * 1.12, 1.95, 0.6), 0.04, BARK, 6, 0.025)
		kit.tube(Vector3(-1.85, 1.66, 0.55), Vector3(1.9, 1.7, 0.55), 0.05, BARK, 8)
		# The roof: poles from the ground to the ridge, needles on them and the tarp under those.
		var low := -1.35
		for i in 11:
			var x := -1.65 + 0.33 * i
			kit.tube(Vector3(x, -0.15, low - 0.1), Vector3(x + 0.05 * (i % 3 - 1), 1.8, 0.68), 0.032, BARK.lightened(0.05 * (i % 2)), 6, 0.024)
		var lean := Basis(Vector3.RIGHT, -atan2(1.75, 1.95))
		var middle := Vector3(0, 0.84, -0.44)
		kit.box(middle + lean * Vector3(0, 0.05, 0), Vector3(3.3, 0.02, 2.56), TARP, lean, 0.0)
		for i in 42:
			var at := Vector3(-1.6 + 0.53 * (i % 7) + 0.11 * (i % 3), 0.1 + 0.016 * (i % 4), 1.1 - 0.42 * (i / 7))
			var turn := lean * Basis(Vector3.UP, 0.5 * ((i * 7) % 5 - 2)) * Basis(Vector3.RIGHT, 0.1)
			kit.box(middle + lean * at, Vector3(0.52, 0.045, 0.62), NEEDLES.darkened(0.06 * (i % 4)), turn, 0.01)
		# A bed of needles with the blanket thrown back, and a pack for a pillow.
		kit.box(Vector3(-0.35, 0.05, -0.25), Vector3(2.1, 0.12, 0.95), NEEDLES.darkened(0.3), Basis.IDENTITY, 0.04)
		kit.box(Vector3(-0.05, 0.13, -0.2), Vector3(1.25, 0.05, 0.84), WOOL, Basis(Vector3.UP, 0.08), 0.02)
		kit.box(Vector3(0.45, 0.17, -0.18), Vector3(0.34, 0.07, 0.86), WOOL.lightened(0.07), Basis(Vector3.UP, 0.12), 0.03)
		kit.pillow(Vector3(-1.2, 0.2, -0.25), Vector3(0.4, 0.3, 0.46), Color("5A6043"))
		# The splint that did not hold, two tins and a helmet.
		for z: float in [-0.05, 0.05]:
			kit.tube(Vector3(1.0, 0.03, 0.1 + z), Vector3(1.45, 0.03, 0.2 + z), 0.014, TIMBER, 6)
		kit.box(Vector3(1.22, 0.045, 0.15), Vector3(0.07, 0.03, 0.17), PAPER.lightened(0.2), Basis(Vector3.UP, -0.22), 0.01)
		for spot: Vector3 in [Vector3(0.75, 0.0, 0.75), Vector3(0.88, 0.0, 0.9)]:
			kit.tube(spot, spot + Vector3.UP * 0.1, 0.038, STEEL, 12)
		kit.pillow(Vector3(1.3, 0.08, -0.45), Vector3(0.28, 0.2, 0.3), Color("4E5540"))
		# The fire, long cold, with the note under a stone beside it.
		for i in 9:
			var a := TAU * i / 9.0
			kit.pillow(Vector3(cos(a) * 0.42, 0.05, 1.5 + sin(a) * 0.42), Vector3(0.22, 0.17 + 0.03 * (i % 3), 0.19), Color("77736C").darkened(0.07 * (i % 3)), Basis(Vector3.UP, a), 8, 4)
		kit.tube(Vector3(0, 0.0, 1.5), Vector3(0, 0.03, 1.5), 0.33, DARK, 14)
		for turn: float in [0.3, 1.5, 2.5]:
			var way := Vector3(cos(turn), 0, sin(turn)) * 0.28
			kit.tube(Vector3(0, 0.05, 1.5) - way, Vector3(0, 0.08, 1.5) + way, 0.035, DARK.lightened(0.05), 7, 0.025)
		on._draw_sheet(kit, Vector3(0.72, 0.02, 1.35), Vector2(0.2, 0.27), 0.25)
		kit.pillow(Vector3(0.68, 0.06, 1.26), Vector3(0.13, 0.09, 0.1), Color("8A857B"), Basis.IDENTITY, 8, 4))
	on._solid(Vector3(-1.5, 0.8, 0.55), Vector3(0.16, 1.8, 0.16), "wood")
	on._solid(Vector3(1.5, 0.8, 0.55), Vector3(0.16, 1.8, 0.16), "wood")
	on._solid(Vector3(0, 0.35, -1.25), Vector3(3.4, 0.9, 0.35), "wood")
	on.targets.append([0, on, AABB(Vector3(0.45, -0.08, 1.02), Vector3(0.55, 0.26, 0.6))])


static func _tilt(on: Node3D) -> void:
	var at := on.position
	var up := Vector3(Places.height_at(at.x - 1.5, at.z) - Places.height_at(at.x + 1.5, at.z), 3.0, Places.height_at(at.x, at.z - 1.5) - Places.height_at(at.x, at.z + 1.5)).normalized()
	on.basis = Basis(Quaternion(Vector3.UP, up)) * on.basis


## Logs laid crosswise with brushwood in them, as high as a chest, and a can that was not used. The
## pack that Calder left stands beside it. Returns its fire.
static func stack_pyre(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		for i in 12:
			var a := TAU * i / 12.0
			kit.pillow(Vector3(cos(a) * 1.15, 0.08, sin(a) * 1.15), Vector3(0.42, 0.3 + 0.05 * (i % 3), 0.34), Color("77736C").darkened(0.06 * (i % 4)), Basis(Vector3.UP, -a), 9, 5)
		for layer in 5:
			for k in 3:
				var off := (k - 1) * 0.5 * (1.0 - 0.09 * layer)
				var long := 0.95 - 0.1 * layer
				var y := 0.13 + 0.19 * layer
				var tint := BARK.lightened(0.05 * ((layer + k) % 3))
				var from := Vector3(-long, y, off) if layer % 2 == 0 else Vector3(off, y, -long)
				var to := Vector3(long, y + 0.02, off + 0.05) if layer % 2 == 0 else Vector3(off + 0.05, y + 0.02, long)
				kit.tube(from, to, 0.1 - 0.008 * layer, tint, 9, 0.085 - 0.008 * layer)
		for i in 22:
			var a := i * 2.4
			var foot := Vector3(cos(a), 0, sin(a)) * (0.5 + 0.1 * (i % 4)) + Vector3.UP * (0.1 + 0.05 * (i % 5))
			kit.tube(foot, Vector3(-cos(a) * 0.1, 1.15 + 0.07 * (i % 5), -sin(a) * 0.1), 0.018, TIMBER.darkened(0.1 * (i % 3)), 5, 0.006)
		kit.box(Vector3(1.75, 0.2, 0.35), Vector3(0.3, 0.4, 0.18), Color("9C2F23"), Basis(Vector3.UP, 0.4), 0.02)
		kit.tube(Vector3(1.7, 0.4, 0.37), Vector3(1.62, 0.47, 0.4), 0.025, DARK, 8)
		kit.pillow(Vector3(-1.75, 0.24, 0.5), Vector3(0.46, 0.5, 0.34), Color("8A6A3A"), Basis(Vector3.UP, 0.5))
		kit.box(Vector3(-1.68, 0.22, 0.66), Vector3(0.26, 0.2, 0.06), Color("745730"), Basis(Vector3.UP, 0.5), 0.02))
	on._solid(Vector3(0, 0.5, 0), Vector3(1.7, 1.1, 1.7), "wood")
	on.targets.append([0, on, AABB(Vector3(-0.95, 0.1, -0.95), Vector3(1.9, 1.2, 1.9))])
	var fire := Fire.new()
	on.add_child(fire)
	return fire


## A blue steel box on a bench with a padlock of three wheels. Returns its lid.
static func put_box(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		for z: float in [-0.135, 0.135]:
			kit.box(Vector3(0, 0.08, z), Vector3(0.42, 0.16, 0.01), BLUE, Basis.IDENTITY, 0.003)
		for x: float in [-0.205, 0.205]:
			kit.box(Vector3(x, 0.08, 0), Vector3(0.01, 0.16, 0.27), BLUE, Basis.IDENTITY, 0.003)
			kit.tube(Vector3(x * 1.05, 0.1, -0.05), Vector3(x * 1.05, 0.1, 0.05), 0.008, STEEL, 6)
		kit.box(Vector3(0, 0.006, 0), Vector3(0.42, 0.012, 0.28), BLUE.darkened(0.3), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 0.1, 0.143), Vector3(0.05, 0.06, 0.008), STEEL, Basis.IDENTITY, 0.002)
		# Worn at its corners.
		for x: float in [-0.2, 0.2]:
			kit.box(Vector3(x, 0.01, 0.137), Vector3(0.03, 0.02, 0.008), STEEL.darkened(0.2), Basis.IDENTITY, 0.0))
	on._solid(Vector3(0, 0.09, 0), Vector3(0.42, 0.18, 0.28))
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.162, -0.14)
	on.add_child(lid)
	on._piece(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.016, 0.14), Vector3(0.43, 0.034, 0.29), BLUE.lightened(0.05), Basis.IDENTITY, 0.006)
		kit.tube(Vector3(-0.06, 0.05, 0.14), Vector3(0.06, 0.05, 0.14), 0.008, STEEL, 6)
		for x: float in [-0.06, 0.06]:
			kit.tube(Vector3(x, 0.03, 0.14), Vector3(x, 0.05, 0.14), 0.007, STEEL, 6)
		# The padlock hangs on the hasp, and comes up with it.
		kit.box(Vector3(0, -0.01, 0.287), Vector3(0.036, 0.05, 0.006), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, -0.075, 0.298), Vector3(0.052, 0.05, 0.022), Color("B8924A"), Basis.IDENTITY, 0.004)
		for x: float in [-0.015, 0.0, 0.015]:
			kit.tube(Vector3(x - 0.005, -0.078, 0.308), Vector3(x + 0.005, -0.078, 0.308), 0.009, DARK, 10)
		for x: float in [-0.016, 0.016]:
			kit.tube(Vector3(x, -0.05, 0.298), Vector3(x, -0.022, 0.296), 0.0045, STEEL, 6), lid)
	on.targets.append([0, on, AABB(Vector3(-0.23, -0.01, -0.16), Vector3(0.46, 0.24, 0.34))])
	return lid


## A fish basket that was let down from the boat, with its line still on it, and a lamp so that it is found.
static func hang_basket(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.tube(Vector3(0, 0.0, 0), Vector3(0, 0.02, 0), 0.26, WICKER.darkened(0.3), 18)
		for i in 9:
			var y := 0.03 + 0.036 * i
			var r := 0.265 + 0.007 * i
			kit.tube(Vector3(0, y, 0), Vector3(0, y + 0.03, 0), r, WICKER.darkened(0.09 * (i % 2)), 18, r + 0.006, false)
			kit.tube(Vector3(0, y + 0.03, 0), Vector3(0, y, 0), r - 0.016, WICKER.darkened(0.25), 18, r - 0.02, false)
		for i in 18:
			var a := TAU * i / 18.0
			kit.tube(Vector3(cos(a) * 0.272, 0, sin(a) * 0.272), Vector3(cos(a) * 0.335, 0.35, sin(a) * 0.335), 0.009, WICKER.lightened(0.06), 5)
		for i in 20:
			var a := TAU * i / 20.0
			var b := TAU * (i + 1) / 20.0
			kit.tube(Vector3(cos(a) * 0.332, 0.36, sin(a) * 0.332), Vector3(cos(b) * 0.332, 0.36, sin(b) * 0.332), 0.02, WICKER, 6, -1.0, false)
		# Three lines to one, which lies slack over the edge of the pier.
		for i in 3:
			var a := TAU * i / 3.0 + 0.4
			kit.tube(Vector3(cos(a) * 0.33, 0.37, sin(a) * 0.33), Vector3(0.05, 0.72, -0.05), 0.008, Color("CFC4A2"), 5)
		var from := Vector3(0.05, 0.72, -0.05)
		for spot: Vector3 in [Vector3(0.02, 0.4, -0.42), Vector3(0.0, 0.05, -0.5), Vector3(-0.05, 0.02, -0.62)]:
			kit.tube(from, spot, 0.01, Color("CFC4A2"), 5)
			from = spot)
	on._solid(Vector3(0, 0.18, 0), Vector3(0.6, 0.36, 0.6), "wood")
	on.targets.append([0, on, AABB(Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 0.55, 0.7))])
