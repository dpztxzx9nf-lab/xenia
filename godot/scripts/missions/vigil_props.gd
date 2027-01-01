extends RefCounted
## What stands at the places of "I Was Listening": what Henry Okafor kept in the lid of his case, his
## headset, the grave that is dug for him and the switches that put four callers through to his daughter.
## story_props.gd asks for them. `on` is its node, with +z in front and y = 0 for the floor.

const Kit := preload("res://scripts/map_kit.gd")
const Towns := preload("res://scripts/missions/town_props.gd")
const Switches := preload("res://scripts/missions/switch_board.gd")
const Folk := preload("res://scripts/survivors/folk_body.gd")

const ADA := 900008  # Of survivor_people.gd.
const OLIVE := Color("5A6043")
const DARK := Color("262A2D")
const STEEL := Color("8B9498")
const PAPER := Color("E3DAC2")
const INK := Color("2A2621")
const TIMBER := Color("7A5A3C")
const GREY_WOOD := Color("9A8B76")
const WOOL := Color("6A6F74")
const EARTH := Color("4A3626")
const ORANGE := Color("C4622A")
const CASE := Vector3(0.95, 0.365, -0.5)  # The top of his case, as signal_props.gd puts it beside him.
const CASE_TURN := 0.3
const SET := Vector3(0, 0.475, -0.66)  # Before the radio, on the floor of the trailer.
const SPITS := 6


## A narrow book with a strap round it, in the lid of his case.
static func lay_listening_book(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		var turn := Basis(Vector3.UP, CASE_TURN + 0.14)
		kit.box(CASE + Vector3(0, 0.013, 0), Vector3(0.15, 0.026, 0.2), PAPER, turn, 0.003)
		for y: float in [0.001, 0.028]:
			kit.box(CASE + Vector3(0, y, 0), Vector3(0.16, 0.005, 0.21), Color("3B2C3F"), turn, 0.002)
		kit.box(CASE + Vector3(0, 0.0145, 0) + turn * Vector3(0.045, 0, 0), Vector3(0.012, 0.035, 0.214), ORANGE, turn, 0.001)
		kit.box(CASE + Vector3(0, 0.0315, 0) + turn * Vector3(-0.02, 0, -0.04), Vector3(0.07, 0.001, 0.045), PAPER, turn, 0.0))
	on.targets.append([0, on, AABB(CASE + Vector3(-0.17, -0.04, -0.17), Vector3(0.34, 0.14, 0.34))])


## A band of steel and leather, with a cup of black rubber at each end and the lead wound round it.
static func draw_headset(kit: Kit) -> void:
	var last := Vector3(-0.085, 0.03, 0.05)
	for i in range(1, 11):
		var a := PI * i / 10.0
		var next := Vector3(-cos(a) * 0.085, 0.03, 0.05 - sin(a) * 0.13)
		kit.tube(last, next, 0.0065, DARK if i in [1, 10] else STEEL.darkened(0.2), 7)
		last = next
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.1, 0.032, 0.055), Vector3(side * 0.066, 0.032, 0.055), 0.036, DARK, 16)
		kit.tube(Vector3(side * 0.066, 0.032, 0.055), Vector3(side * 0.054, 0.032, 0.055), 0.031, Color("3A3F42"), 16)
		kit.tube(Vector3(side * 0.1, 0.032, 0.055), Vector3(side * 0.104, 0.032, 0.055), 0.022, STEEL, 12)
	# A hair band of his daughter's holds it together where it broke.
	kit.tube(Vector3(0.066, 0.03, -0.018), Vector3(0.05, 0.03, -0.042), 0.0105, ORANGE, 9)
	for k in 3:
		for i in 12:
			var a := TAU * i / 12.0
			var b := TAU * (i + 1) / 12.0
			var wide := 0.04 + 0.006 * k
			kit.tube(Vector3(cos(a) * wide, 0.006 + k * 0.005, 0.02 + sin(a) * wide * 0.7), Vector3(cos(b) * wide, 0.006 + k * 0.005, 0.02 + sin(b) * wide * 0.7), 0.0028, DARK, 5, -1.0, false)


static func lay_headset(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.frame = Transform3D(Basis(Vector3.UP, 0.9), Vector3(0.72, 0.0, -0.02))
		draw_headset(kit))
	on.targets.append([0, on, AABB(Vector3(0.56, -0.02, -0.18), Vector3(0.32, 0.16, 0.32))])


## A blanket, folded beside him by whoever dug.
static func fold_blanket(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		for i in 3:
			kit.pillow(Vector3(-0.72, 0.03 + i * 0.042, 0.2), Vector3(0.5 - i * 0.02, 0.05, 0.36 - i * 0.015), WOOL.darkened(0.06 * (i % 2)), Basis(Vector3.UP, 0.2 + 0.03 * i), 14, 4)
		kit.box(Vector3(-0.72, 0.142, 0.2), Vector3(0.05, 0.004, 0.33), Color("8E2F22"), Basis(Vector3.UP, 0.26), 0.0))
	on.targets.append([0, on, AABB(Vector3(-1.0, 0.0, -1.3), Vector3(1.75, 0.55, 2.5))])


## Grass to begin with. What is dug lies beside it, and once he is in it there is a mound, with a board
## at his head, his cap on that and his case beside it. He looks along +z.
static func mark_plot(on: Node3D) -> MeshInstance3D:
	on._piece(func(kit: Kit) -> void:
		# The spade that is stuck in the ground there, and four pegs with a cord round them.
		var foot := Vector3(0.86, -0.08, -0.5)
		var top := foot + Vector3(0.08, 1.16, -0.05)
		kit.tube(foot + Vector3(0.01, 0.2, 0), top, 0.019, GREY_WOOD, 8)
		kit.tube(top + Vector3(-0.07, 0, 0), top + Vector3(0.07, 0, 0), 0.017, GREY_WOOD, 8)
		kit.box(foot + Vector3(0.01, 0.14, 0), Vector3(0.2, 0.3, 0.014), STEEL.darkened(0.25), Basis(Vector3.BACK, -0.06), 0.004))
	var pegs := Node3D.new()
	pegs.name = "Pegs"
	on.add_child(pegs)
	on._piece(func(kit: Kit) -> void:
		var spots: Array[Vector3] = [Vector3(-0.5, 0, -1.0), Vector3(0.5, 0, -1.0), Vector3(0.5, 0, 1.0), Vector3(-0.5, 0, 1.0)]
		for i in 4:
			kit.tube(spots[i] - Vector3.UP * 0.1, spots[i] + Vector3.UP * 0.2, 0.014, TIMBER, 6)
			kit.tube(spots[i] + Vector3.UP * 0.15, spots[(i + 1) % 4] + Vector3.UP * 0.15, 0.004, ORANGE, 4), pegs)
	var board := Node3D.new()
	board.name = "Board"
	board.visible = false
	on.add_child(board)
	on._piece(func(kit: Kit) -> void:
		var lean := Basis(Vector3.RIGHT, -0.04)
		kit.box(Vector3(0, 0.42, -1.12), Vector3(0.09, 1.3, 0.06), TIMBER, lean, 0.006)
		kit.box(Vector3(0, 0.74, -1.085), Vector3(0.84, 0.34, 0.03), TIMBER.lightened(0.14), lean, 0.006)
		for x: float in [-0.03, 0.03]:
			kit.tube(Vector3(x, 0.86, -1.075), Vector3(x, 0.86, -1.06), 0.008, STEEL, 6)
		# His cap, on the post.
		kit.tube(Vector3(0, 1.055, -1.13), Vector3(0, 1.13, -1.13), 0.098, OLIVE, 16, 0.085)
		kit.box(Vector3(0, 1.062, -1.01), Vector3(0.16, 0.012, 0.1), OLIVE.darkened(0.2), Basis(Vector3.RIGHT, 0.2), 0.005)
		var turn := Basis(Vector3.UP, 0.25)
		kit.box(Vector3(0.78, 0.17, -0.95), Vector3(0.62, 0.34, 0.24), OLIVE, turn, 0.02)
		kit.box(Vector3(0.78, 0.35, -0.95), Vector3(0.63, 0.03, 0.25), OLIVE.darkened(0.25), turn, 0.006), board)
	var was: int = on.get_child_count()
	on._words("HENRY OKAFOR", Vector3(0, 0.79, -1.066), 104, INK, Vector3(-0.04, 0, 0))
	on._words("46.8", Vector3(0, 0.67, -1.063), 92, INK, Vector3(-0.04, 0, 0))
	for i in range(was, on.get_child_count()):
		on.get_child(was).reparent(board, false)
	var earth := MeshInstance3D.new()
	earth.material_override = WorldStyle.loose(0.9, 0.0)
	earth.visible = false
	on.add_child(earth)
	on.targets.append([0, on, AABB(Vector3(-0.5, -0.1, -0.95), Vector3(1.0, 0.42, 1.9))])
	return earth


## More and more of a hole, and then a mound where it was.
static func show_plot(on: Node3D, earth: MeshInstance3D, spits: int, filled: bool) -> void:
	on.get_node(^"Pegs").visible = not filled
	on.get_node(^"Board").visible = filled
	earth.visible = spits > 0
	if spits <= 0:
		return
	var kit := Kit.new()
	kit.ground_shade = false
	var dice := RandomNumberGenerator.new()
	dice.seed = 29
	var out := spits / float(SPITS)
	for i in 72:
		var along := dice.randf_range(-1.0, 1.0)
		var across := dice.randf_range(-1.0, 1.0)
		var size := dice.randf_range(0.15, 0.3)
		var turn := Basis.from_euler(Vector3(dice.randf_range(-0.4, 0.4), dice.randf() * TAU, dice.randf_range(-0.4, 0.4)))
		var tint := EARTH.darkened(dice.randf_range(0.0, 0.3))
		var high := 0.22 * (1.0 - across * across) * (1.0 - along * along * 0.6)
		if filled:
			kit.box(Vector3(across * 0.44, high - 0.05, along * 0.92), Vector3(size, size * 0.5, size * 0.8), tint, turn, size * 0.16)
		elif i / 72.0 < out:
			kit.box(Vector3(-0.98 + across * 0.36, high * 1.2 - 0.03, along * 0.8), Vector3(size, size * 0.5, size * 0.8), tint, turn, size * 0.16)
	if not filled:
		kit.box(Vector3(0, 0.0, 0), Vector3(0.9, 0.03, lerpf(0.5, 1.9, out)), Color("1E1712"), Basis.IDENTITY, 0.0)
	var holder := Node3D.new()
	earth.mesh = kit.commit(holder, null)["main"].mesh
	holder.free()


## She has come ashore, and stands in the door of her trailer.
static func bring_ada(on: Node3D) -> Node3D:
	var ada := Folk.new()
	ada.setup(ADA)
	ada.position = SET
	on.add_child(ada)
	on.targets.append([0, on, AABB(SET + Vector3(-0.34, 0.0, -0.3), Vector3(0.68, 1.75, 0.9))])
	return ada


## Four switches in a field case, each with its number, and the lead from them to the trailer.
static func run_switches(on: Node3D, step: Dictionary) -> Switches:
	var made := Switches.new()
	on.add_child(made)
	made.setup(step["levers"])
	for i: int in (step["levers"] as Array).size():
		on.targets.append([i, made, made.reach_of(i)])
	on._piece(func(kit: Kit) -> void:
		var last := Vector3(0.3, 0.7, -0.1)
		for spot: Vector3 in [Vector3(0.36, 0.3, -0.24), Vector3(0.42, 0.015, -0.4), Vector3(0.7, 0.012, -0.8), Vector3(0.84, 0.012, -1.25), Vector3(1.2, 0.02, -1.62), Vector3(1.42, 0.4, -1.86)]:
			kit.tube(last, spot, 0.013, DARK, 7)
			last = spot)
	on._words("CALLS WAITING", Vector3(0, 1.62, 0.106), 40, PAPER)
	return made
