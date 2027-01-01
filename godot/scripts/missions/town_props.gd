extends RefCounted
## What stands at the places of "Forty-One Names" and "Clean Water": the guard's book on the counter
## of the bank, his note, the grave that he dug for himself, the box and the board it is brought to,
## the table of the water works and the hydrant. story_props.gd asks for them. `on` is its node, with
## +z in front and y = 0 for the floor.

const Kit := preload("res://scripts/map_kit.gd")

const PAPER := Color("D6C9A6")
const INK := Color("2A2621")
const STEEL := Color("8B9498")
const DARK := Color("262A2D")
const TIMBER := Color("7A5A3C")
const GREY_WOOD := Color("83786A")
const EARTH := Color("8A5F42")
const LEATHER := Color("54302A")
const GREEN := Color("3F5F4C")
const BRASS := Color("B8924A")
const RED := Color("B23A2C")
const WATER := Color(0.78, 0.89, 0.95, 0.62)
const SPITS := 5
const FACES: Array[Color] = [Color("8D6B55"), Color("C59B7B"), Color("5E4334"), Color("D9B79A"), Color("A27B5E")]


## A thick book that lies open, and the bell beside it.
static func lay_register(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.012, 0), Vector3(0.5, 0.022, 0.34), LEATHER, Basis.IDENTITY, 0.006)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.119, 0.034, 0), Vector3(0.232, 0.024, 0.315), PAPER.lightened(0.1), Basis(Vector3.BACK, side * -0.05), 0.004)
			for i in 14:
				# The names, and behind each of them what it was.
				if side < 0.0 or i < 11:
					kit.box(Vector3(side * 0.119 - 0.06, 0.0475, -0.13 + i * 0.019), Vector3(0.085 - 0.012 * (i % 3), 0.001, 0.005), INK, Basis(Vector3.BACK, side * -0.05), 0.0)
					kit.box(Vector3(side * 0.119 + 0.05, 0.0475, -0.13 + i * 0.019), Vector3(0.07 - 0.014 * (i % 4), 0.001, 0.004), INK.lightened(0.2), Basis(Vector3.BACK, side * -0.05), 0.0)
		kit.box(Vector3(0.03, 0.05, 0.1), Vector3(0.016, 0.003, 0.24), RED, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(0.38, 0.0, -0.04), Vector3(0.38, 0.016, -0.04), 0.05, DARK, 16)
		kit.tube(Vector3(0.38, 0.016, -0.04), Vector3(0.38, 0.05, -0.04), 0.043, BRASS, 16, 0.016)
		kit.tube(Vector3(0.38, 0.05, -0.04), Vector3(0.38, 0.06, -0.04), 0.007, STEEL, 8)
		kit.tube(Vector3(-0.3, 0.007, -0.1), Vector3(-0.33, 0.007, 0.06), 0.006, DARK, 7))
	on.targets.append([0, on, AABB(Vector3(-0.27, -0.02, -0.19), Vector3(0.54, 0.12, 0.38))])


## His cap, his keys and a sheet that is held down by them.
static func leave_cap(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		on._draw_sheet(kit, Vector3(0.05, 0.003, 0.03), Vector2(0.21, 0.28), 0.12)
		var navy := Color("25304A")
		kit.tube(Vector3(-0.24, 0.0, -0.02), Vector3(-0.24, 0.05, -0.02), 0.095, navy.darkened(0.25), 20)
		kit.pillow(Vector3(-0.24, 0.075, -0.02), Vector3(0.27, 0.07, 0.25), navy, Basis.IDENTITY, 18, 5)
		kit.box(Vector3(-0.24, 0.012, 0.1), Vector3(0.17, 0.01, 0.09), DARK, Basis(Vector3.RIGHT, 0.16), 0.004)
		kit.box(Vector3(-0.24, 0.05, 0.096), Vector3(0.04, 0.035, 0.008), BRASS, Basis.IDENTITY, 0.002)
		for i in 12:
			var a := TAU * i / 12.0
			var b := TAU * (i + 1) / 12.0
			kit.tube(Vector3(0.1 + cos(a) * 0.035, 0.012, -0.08 + sin(a) * 0.035), Vector3(0.1 + cos(b) * 0.035, 0.012, -0.08 + sin(b) * 0.035), 0.0035, STEEL, 5, -1.0, false)
		for turn: float in [0.4, 1.1, 1.9]:
			var way := Vector3(cos(turn), 0, sin(turn))
			kit.tube(Vector3(0.1, 0.012, -0.08) + way * 0.035, Vector3(0.1, 0.01, -0.08) + way * 0.1, 0.005, BRASS if turn > 1.0 else STEEL, 6))
	on.targets.append([0, on, AABB(Vector3(-0.38, -0.02, -0.19), Vector3(0.62, 0.16, 0.38))])


## A grave like the others, but the earth is new and so is the board at its head. His shovel stands
## in it. Returns the earth, for show_dug().
static func dig_grave(on: Node3D) -> MeshInstance3D:
	on._piece(func(kit: Kit) -> void:
		var lean := Basis(Vector3.RIGHT, -0.05)
		kit.box(Vector3(0, 0.4, -1.0), Vector3(0.09, 1.3, 0.06), TIMBER, lean, 0.006)
		kit.box(Vector3(0, 0.78, -0.965), Vector3(0.78, 0.3, 0.03), TIMBER.lightened(0.12), lean, 0.006)
		for x: float in [-0.03, 0.03]:
			kit.tube(Vector3(x, 0.78, -0.955), Vector3(x, 0.78, -0.94), 0.008, STEEL, 6)
		# The shovel, upright in the loose ground beside it.
		var foot := Vector3(0.78, -0.08, -0.35)
		var top := foot + Vector3(0.1, 1.22, -0.06)
		kit.tube(foot + Vector3(0.01, 0.2, 0), top, 0.019, GREY_WOOD, 8)
		kit.tube(top + Vector3(-0.07, 0, 0), top + Vector3(0.07, 0, 0), 0.017, GREY_WOOD, 8)
		kit.box(foot + Vector3(0.01, 0.14, 0), Vector3(0.2, 0.3, 0.014), STEEL.darkened(0.25), Basis(Vector3.BACK, -0.08), 0.004))
	on._words("T. OSEI", Vector3(0, 0.78, -0.945), 118, INK, Vector3(-0.05, 0, 0))
	on._solid(Vector3(0, 0.55, -1.0), Vector3(0.8, 1.1, 0.1), "wood")
	var earth := MeshInstance3D.new()
	earth.material_override = WorldStyle.loose(0.9, 0.0)
	on.add_child(earth)
	show_dug(earth, 0)
	on.targets.append([0, on, AABB(Vector3(-0.5, -0.05, -0.85), Vector3(1.0, 0.4, 1.75))])
	return earth


## Less and less of the mound, and more and more of a hole with a heap beside it.
static func show_dug(earth: MeshInstance3D, spits: int) -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	var dice := RandomNumberGenerator.new()
	dice.seed = 17
	var left := 1.0 - spits / float(SPITS)
	for i in 64:
		var along := dice.randf_range(-1.0, 1.0)
		var across := dice.randf_range(-1.0, 1.0)
		var high := 0.26 * (1.0 - across * across) * (1.0 - along * along * 0.6)
		var size := dice.randf_range(0.15, 0.3)
		var at := Vector3(across * 0.42, high - 0.05, along * 0.8)
		if i / 64.0 >= left:
			at = Vector3(-0.95 + across * 0.34, high * 1.15 - 0.03, along * 0.62)
		var turn := Basis.from_euler(Vector3(dice.randf_range(-0.4, 0.4), dice.randf() * TAU, dice.randf_range(-0.4, 0.4)))
		kit.box(at, Vector3(size, size * 0.5, size * 0.8), EARTH.darkened(dice.randf_range(0.0, 0.3)), turn, size * 0.16)
	if spits > 0:
		kit.box(Vector3(0, 0.006, 0), Vector3(0.84, 0.024, 1.5), Color("1E1712"), Basis.IDENTITY, 0.0)
	var holder := Node3D.new()
	earth.mesh = kit.commit(holder, null)["main"].mesh
	holder.free()


## The box as it comes out of the ground: green steel with the name of the bank, and earth on its lid.
static func draw_box(kit: Kit) -> void:
	kit.box(Vector3(0, 0.1, 0), Vector3(0.44, 0.2, 0.28), GREEN, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.215, 0), Vector3(0.455, 0.04, 0.295), GREEN.lightened(0.06), Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 0.155, 0.146), Vector3(0.05, 0.07, 0.012), BRASS, Basis.IDENTITY, 0.003)
	kit.box(Vector3(0, 0.1, 0.1415), Vector3(0.24, 0.035, 0.003), PAPER, Basis.IDENTITY, 0.0)
	for x: float in [-0.06, 0.06]:
		kit.tube(Vector3(x, 0.235, 0), Vector3(x, 0.262, 0), 0.007, STEEL, 6)
	kit.tube(Vector3(-0.06, 0.262, 0), Vector3(0.06, 0.262, 0), 0.008, STEEL, 6)


static func lift_box(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.frame = Transform3D(Basis(Vector3.UP, 0.12), Vector3(0, 0.0, 0.05))
		draw_box(kit)
		for spot: Vector3 in [Vector3(-0.15, 0.245, 0.06), Vector3(0.13, 0.24, -0.08), Vector3(0.18, 0.24, 0.07)]:
			kit.box(spot, Vector3(0.1, 0.03, 0.07), EARTH.darkened(0.1), Basis(Vector3.UP, spot.x * 9.0), 0.01))
	on.targets.append([0, on, AABB(Vector3(-0.4, -0.02, -0.35), Vector3(0.8, 0.4, 0.75))])


## Where the town looks for its people: boards on two posts under a small roof, full of letters and
## faces, and a shelf along the bottom for what is left there. Returns the box, which is not there yet.
static func put_up_board(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		for x: float in [-1.3, 1.3]:
			kit.box(Vector3(x, 1.22, 0), Vector3(0.12, 2.44, 0.12), TIMBER, Basis.IDENTITY, 0.01)
			kit.box(Vector3(x, 0.04, 0), Vector3(0.34, 0.08, 0.5), GREY_WOOD, Basis.IDENTITY, 0.01)
		for i in 8:
			kit.box(Vector3(0, 0.86 + 0.19 * i, 0), Vector3(2.5, 0.184, 0.035), GREY_WOOD.lightened(0.05 * (i % 3)), Basis.IDENTITY, 0.004)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(0, 2.5, side * 0.17), Vector3(2.95, 0.03, 0.42), Color("5B4A3C"), Basis(Vector3.RIGHT, side * 0.42), 0.004)
		kit.box(Vector3(0, 0.66, 0.22), Vector3(2.5, 0.04, 0.44), TIMBER, Basis.IDENTITY, 0.006)
		for x: float in [-1.05, 0.0, 1.05]:
			kit.box(Vector3(x, 0.52, 0.16), Vector3(0.05, 0.26, 0.28), TIMBER.darkened(0.15), Basis(Vector3.RIGHT, 0.5), 0.004)
		var dice := RandomNumberGenerator.new()
		dice.seed = 41
		for i in 41:
			# Row by row, each a little askew, and some of them with a face.
			var at := Vector3(-1.1 + 0.22 * (i % 11) + dice.randf_range(-0.03, 0.03), 1.9 - 0.3 * (i / 11) + dice.randf_range(-0.05, 0.03), 0.021 + 0.0015 * (i % 3))
			var turn := Basis(Vector3.BACK, dice.randf_range(-0.13, 0.13))
			var size := Vector2(dice.randf_range(0.14, 0.19), dice.randf_range(0.17, 0.24))
			kit.box(at, Vector3(size.x, size.y, 0.002), PAPER.lightened(dice.randf_range(-0.05, 0.25)), turn, 0.0)
			kit.tube(at + turn * Vector3(0, size.y * 0.43, 0), at + turn * Vector3(0, size.y * 0.43, 0.01), 0.008, [RED, STEEL, Color("3B6EA5")][i % 3], 7)
			if i % 3 == 0:
				kit.box(at + turn * Vector3(0, 0.02, 0.002), Vector3(size.x * 0.66, size.y * 0.5, 0.001), Color("6F7C80"), turn, 0.0)
				kit.tube(at + turn * Vector3(0, 0.032, 0.002), at + turn * Vector3(0, 0.032, 0.004), 0.021, FACES[i % 5], 12)
				kit.box(at + turn * Vector3(0, -0.018, 0.003), Vector3(0.062, 0.034, 0.001), FACES[(i + 2) % 5].darkened(0.5), turn, 0.0)
			for k in (2 if i % 3 == 0 else 5):
				kit.box(at + turn * Vector3(-0.006 * (k % 3), (-0.3 if i % 3 == 0 else 0.22) * size.y - 0.022 * k, 0.002), Vector3(size.x * (0.74 - 0.12 * (k % 3)), 0.005, 0.001), INK, turn, 0.0)
		# Candles that have burnt down, and flowers in a jar.
		for row: Array in [[-1.02, 0.07], [-0.92, 0.04], [-0.83, 0.1], [0.98, 0.05], [1.08, 0.09]]:
			kit.tube(Vector3(row[0], 0.68, 0.26), Vector3(row[0], 0.68 + row[1], 0.26), 0.022, Color("E8DFC6"), 10)
			kit.tube(Vector3(row[0], 0.68 + row[1], 0.26), Vector3(row[0], 0.695 + row[1], 0.26), 0.003, DARK, 5)
		kit.tube(Vector3(0.8, 0.68, 0.24), Vector3(0.8, 0.8, 0.24), 0.04, Color("9DB4B2"), 12)
		for i in 6:
			var a := i * 1.05
			var top := Vector3(0.8 + cos(a) * 0.08, 0.95 + 0.03 * (i % 3), 0.24 + sin(a) * 0.07)
			kit.tube(Vector3(0.8, 0.78, 0.24), top, 0.004, Color("5D7440"), 5)
			kit.pillow(top, Vector3(0.05, 0.035, 0.05), [Color("D9B23C"), Color("C9CED6"), RED][i % 3], Basis.IDENTITY, 8, 4))
	on._words("WHO WE ARE LOOKING FOR", Vector3(0, 2.18, 0.024), 110, INK)
	on._solid(Vector3(0, 1.15, 0), Vector3(2.72, 2.3, 0.14), "wood")
	on._solid(Vector3(0, 0.6, 0.22), Vector3(2.5, 0.16, 0.44), "wood")
	var box := Node3D.new()
	box.position = Vector3(0, 0.68, 0.24)
	box.visible = false
	on.add_child(box)
	on._piece(draw_box, box)
	on.targets.append([0, on, AABB(Vector3(-0.7, 0.55, -0.02), Vector3(1.4, 1.5, 0.5))])
	return box


## A door on two trestles with the plan of the mains spread over it, a lamp and a cold mug.
static func set_table(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		for x: float in [-0.62, 0.62]:
			for z: float in [-0.26, 0.26]:
				kit.box(Vector3(x, 0.37, z), Vector3(0.05, 0.76, 0.05), TIMBER, Basis(Vector3.RIGHT, z * -0.5), 0.004)
			kit.box(Vector3(x, 0.72, 0), Vector3(0.07, 0.07, 0.6), TIMBER.darkened(0.1), Basis.IDENTITY, 0.004)
		kit.box(Vector3(0, 0.78, 0), Vector3(1.75, 0.04, 0.78), GREY_WOOD, Basis.IDENTITY, 0.006)
		var plan := Color("335C7E")
		kit.box(Vector3(-0.1, 0.803, 0), Vector3(1.05, 0.004, 0.66), plan, Basis(Vector3.UP, 0.03), 0.0)
		var line := Color("D5E2E8")
		for i in 3:
			# The three mains of the city out of one, as they run on the plan.
			kit.box(Vector3(-0.36 + 0.26 * i, 0.806, 0.02), Vector3(0.008, 0.001, 0.4), line, Basis(Vector3.UP, 0.03), 0.0)
			kit.tube(Vector3(-0.36 + 0.26 * i, 0.805, 0.0), Vector3(-0.36 + 0.26 * i, 0.807, 0.0), 0.035, line, 16)
			kit.tube(Vector3(-0.36 + 0.26 * i, 0.806, 0.0), Vector3(-0.36 + 0.26 * i, 0.8075, 0.0), 0.027, plan, 16)
		for z: float in [-0.18, 0.22]:
			kit.box(Vector3(-0.1, 0.806, z), Vector3(0.7, 0.001, 0.008), line, Basis(Vector3.UP, 0.03), 0.0)
		on._draw_sheet(kit, Vector3(0.22, 0.81, 0.16), Vector2(0.2, 0.27), -0.2)
		kit.tube(Vector3(0.62, 0.8, -0.16), Vector3(0.62, 0.9, -0.16), 0.042, CREAM_MUG, 14)
		kit.tube(Vector3(0.62, 0.885, -0.16), Vector3(0.62, 0.9005, -0.16), 0.036, DARK, 14)
		# The jar that she filled at the tap, brown to the brim.
		kit.tube(Vector3(0.7, 0.8, 0.14), Vector3(0.7, 0.93, 0.14), 0.045, Color("6B5433"), 14)
		kit.tube(Vector3(0.7, 0.93, 0.14), Vector3(0.7, 0.95, 0.14), 0.04, STEEL, 14)
		# Her pipe wrench and her hard hat.
		kit.tube(Vector3(-0.78, 0.82, -0.2), Vector3(-0.68, 0.82, 0.2), 0.016, RED, 8)
		kit.box(Vector3(-0.66, 0.825, 0.25), Vector3(0.09, 0.03, 0.09), STEEL, Basis(Vector3.UP, 0.25), 0.006)
		kit.pillow(Vector3(0.36, 0.86, -0.2), Vector3(0.27, 0.16, 0.22), Color("D8A62E"), Basis.IDENTITY, 16, 6)
		kit.tube(Vector3(0.36, 0.802, -0.19), Vector3(0.36, 0.814, -0.19), 0.15, Color("D8A62E").darkened(0.08), 18))
	on._solid(Vector3(0, 0.4, 0), Vector3(1.75, 0.8, 0.78), "wood")
	on.targets.append([0, on, AABB(Vector3(-0.65, 0.76, -0.36), Vector3(1.1, 0.16, 0.75))])


const CREAM_MUG := Color("DAD6C8")


## A red hydrant on the kerb. Returns the water that comes out of it once it is open.
static func stand_hydrant(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		kit.tube(Vector3(0, 0, 0), Vector3(0, 0.05, 0), 0.19, RED.darkened(0.25), 18)
		kit.tube(Vector3(0, 0.05, 0), Vector3(0, 0.58, 0), 0.125, RED, 18, 0.115)
		kit.tube(Vector3(0, 0.58, 0), Vector3(0, 0.62, 0), 0.165, RED.darkened(0.12), 18)
		kit.tube(Vector3(0, 0.62, 0), Vector3(0, 0.74, 0), 0.14, RED, 18, 0.05)
		kit.tube(Vector3(0, 0.74, 0), Vector3(0, 0.79, 0), 0.032, BRASS, 5)
		for way: float in [-1.0, 1.0]:
			kit.tube(Vector3(way * 0.1, 0.44, 0), Vector3(way * 0.2, 0.44, 0), 0.055, RED, 14)
			kit.tube(Vector3(way * 0.2, 0.44, 0), Vector3(way * 0.235, 0.44, 0), 0.066, BRASS, 6)
		kit.tube(Vector3(0, 0.4, 0.1), Vector3(0, 0.4, 0.21), 0.078, RED, 16)
		kit.tube(Vector3(0, 0.4, 0.2), Vector3(0, 0.4, 0.222), 0.06, DARK, 16)
		for i in 8:
			var out := Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)) * 0.165
			kit.tube(out + Vector3.UP * 0.05, out + Vector3.UP * 0.07, 0.013, STEEL, 6)
		# The key that she left on it.
		kit.tube(Vector3(0, 0.79, 0), Vector3(0, 0.83, 0), 0.042, STEEL, 8)
		kit.tube(Vector3(-0.05, 0.81, 0), Vector3(0.4, 0.84, 0.05), 0.014, STEEL, 8))
	on._solid(Vector3(0, 0.4, 0), Vector3(0.3, 0.8, 0.3))
	on.targets.append([0, on, AABB(Vector3(-0.3, 0.0, -0.25), Vector3(0.75, 0.95, 0.55))])
	var water := Node3D.new()
	water.visible = false
	on.add_child(water)
	var wet := StandardMaterial3D.new()
	wet.vertex_color_use_as_albedo = true
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = 0.12
	var kit := Kit.new()
	kit.ground_shade = false
	# A thick stream that falls into the gutter, and the sheet that it makes there.
	var from := Vector3(0, 0.4, 0.2)
	for i in range(1, 15):
		var t := i / 14.0
		var to := Vector3(0, 0.4 - 0.55 * t * t, 0.2 + 1.45 * t)
		kit.tube(from, to, 0.058 + 0.05 * (t - 1.0 / 14.0), WATER.lightened(0.25 * (i % 2)), 10, 0.058 + 0.05 * t, false)
		from = to
	kit.commit(water, wet, ["main"])
	var drops := CPUParticles3D.new()
	var bead := SphereMesh.new()
	bead.radius = 0.018
	bead.height = 0.036
	bead.radial_segments = 6
	bead.rings = 3
	var shine := StandardMaterial3D.new()
	shine.albedo_color = Color(0.9, 0.96, 1.0)
	shine.roughness = 0.1
	bead.material = shine
	drops.mesh = bead
	drops.amount = 60
	drops.lifetime = 0.55
	drops.position = Vector3(0, -0.1, 1.6)
	drops.direction = Vector3(0, 1, 0.5)
	drops.spread = 50.0
	drops.initial_velocity_min = 1.0
	drops.initial_velocity_max = 2.6
	drops.scale_amount_min = 0.5
	drops.scale_amount_max = 1.3
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.add_child(drops)
	return water
