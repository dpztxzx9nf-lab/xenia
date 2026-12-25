extends Node3D
## The Field Upgrade Bench: a steel workbench against a wall, one in each arena.

const Kit := preload("res://scripts/map_kit.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")
const Upgrades := preload("res://scripts/zrounds_upgrades.gd")

const USE_RANGE := 2.1
const INK := Color("1B2130")
const STEEL := Color("55637A")
const PALE := Color("AEBBCB")
const VIOLET := Color("6A45D8")
const TEAL := Color("19B8A8")
const CREAM := Color("FFF1D0")
const GOLD := Color("FFC23D")
const CORAL := Color("F25A3C")
const WOOD := Color("D98B45")
const TOP := 0.92

## The foot of the wall behind it, and the way it faces. Open from the start on every map.
const PLACES := {
	"depot": [Vector3(-0.1, 0, -6.4), 0.0],
	"substation": [Vector3(-0.5, 0, 17.75), 180.0],
	"drydock": [Vector3(2.5, 0, 7.0), 180.0],
}

var placed := false


func build(map_id: String) -> void:
	if not PLACES.has(map_id):
		return
	placed = true
	position = PLACES[map_id][0]
	rotation_degrees.y = PLACES[map_id][1]
	var kit := Kit.new()
	_table(kit)
	_board(kit)
	_tools(kit)
	_gun_in_vise(kit)
	var made := kit.commit(self, Kit.painted(), ["glow"])
	made["glow"].material_override = Kit.glowing()
	_solid(Vector3(0, 0.48, 0.48), Vector3(2.3, 0.96, 0.84))
	_solid(Vector3(0, 1.2, 0.1), Vector3(2.3, 2.4, 0.2))
	_words("FIELD UPGRADE", Vector3(-1.05, 2.29, 0.31), 46, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_words(str(Upgrades.PRICES[2]), Vector3(1.05, 2.29, 0.31), 46, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_words("MK-II", Vector3(-0.72, 1.885, 0.175), 36, Color.WHITE)
	_words("MK-III", Vector3(0.72, 1.885, 0.175), 36, Color.WHITE)


func in_reach(at: Vector3) -> bool:
	if not placed:
		return false
	var gap := to_local(at) - Vector3(0, 0, 1.0)
	return absf(gap.y) < 1.4 and gap.z > -0.8 and Vector2(gap.x, gap.z).length() < USE_RANGE


func _table(kit: Kit) -> void:
	for side: float in [-1.0, 1.0]:
		for z: float in [0.16, 0.82]:
			kit.box(Vector3(side * 1.05, 0.43, z), Vector3(0.12, 0.86, 0.12), INK, Basis.IDENTITY, 0.02)
			kit.box(Vector3(side * 1.05, 0.03, z), Vector3(0.22, 0.06, 0.2), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 1.05, 0.2, 0.49), Vector3(0.07, 0.08, 0.6), INK, Basis.IDENTITY, 0.0)
	# A thick worktop with a steel lip, a drawer cabinet on the right, and a shelf on the left.
	kit.box(Vector3(0, TOP - 0.05, 0.5), Vector3(2.34, 0.1, 0.86), WOOD, Basis.IDENTITY, 0.025)
	kit.box(Vector3(0, TOP - 0.06, 0.935), Vector3(2.36, 0.13, 0.03), PALE, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.6, 0.45, 0.5), Vector3(0.78, 0.74, 0.72), VIOLET, Basis.IDENTITY, 0.03)
	for i in 3:
		kit.box(Vector3(0.6, 0.22 + i * 0.235, 0.87), Vector3(0.7, 0.2, 0.03), VIOLET.lightened(0.16), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0.6, 0.25 + i * 0.235, 0.9), Vector3(0.26, 0.035, 0.04), CREAM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.42, 0.26, 0.49), Vector3(1.2, 0.05, 0.68), STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.72, 0.43, 0.5), Vector3(0.46, 0.3, 0.4), Color("2F9E57"), Basis.IDENTITY, 0.03)
	kit.box(Vector3(-0.72, 0.45, 0.71), Vector3(0.3, 0.08, 0.02), GOLD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.18, 0.4, 0.48), Vector3(0.38, 0.24, 0.36), CORAL, Basis.IDENTITY, 0.03)
	kit.box(Vector3(-0.18, 0.545, 0.48), Vector3(0.22, 0.04, 0.06), INK, Basis.IDENTITY, 0.0)


func _board(kit: Kit) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.12, 1.2, 0.1), Vector3(0.1, 2.4, 0.18), INK, Basis.IDENTITY, 0.025)
	# Lit from above, like the boards of the other stations.
	kit.batch = "glow"
	kit.box(Vector3(0, 1.53, 0.07), Vector3(2.16, 1.16, 0.08), VIOLET.darkened(0.12), Basis.IDENTITY, 0.0)
	for row in 5:
		for i in 13:
			kit.box(Vector3(-0.96 + i * 0.16, 1.1 + row * 0.16, 0.113), Vector3(0.03, 0.03, 0.008), VIOLET.darkened(0.4), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.05, 0.2), Vector3(2.0, 0.035, 0.1), Color("FFF3D2"), Basis.IDENTITY, 0.0)
	# The two tiers, in the metal they give a gun.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.72, 1.885, 0.14), Vector3(0.52, 0.17, 0.05), Color("0E8C80") if side < 0.0 else Color("7E4BF0"), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	kit.box(Vector3(0, 2.29, 0.16), Vector3(2.4, 0.42, 0.28), INK, Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, 2.53, 0.16), Vector3(2.46, 0.07, 0.34), TEAL, Basis.IDENTITY, 0.02)


func _tools(kit: Kit) -> void:
	# On the pegs: a spanner, a mallet, a screwdriver and a spare barrel.
	kit.box(Vector3(-0.84, 1.42, 0.14), Vector3(0.05, 0.42, 0.025), PALE, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(-0.84 + side * 0.04, 1.66, 0.14), Vector3(0.04, 0.11, 0.03), PALE, Basis(Vector3.BACK, side * -0.25), 0.0)
	kit.tube(Vector3(-0.6, 1.2, 0.15), Vector3(-0.6, 1.58, 0.15), 0.02, WOOD, 8)
	kit.box(Vector3(-0.6, 1.62, 0.16), Vector3(0.22, 0.11, 0.1), CORAL, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0.62, 1.44, 0.15), Vector3(0.62, 1.66, 0.15), 0.032, GOLD, 10)
	kit.tube(Vector3(0.62, 1.2, 0.15), Vector3(0.62, 1.44, 0.15), 0.011, PALE, 8)
	kit.tube(Vector3(0.86, 1.14, 0.15), Vector3(0.86, 1.7, 0.15), 0.026, STEEL, 10)
	kit.tube(Vector3(0.86, 1.62, 0.15), Vector3(0.86, 1.72, 0.15), 0.038, INK, 10)
	# On the bench: two anodizing jars, a box of springs, and a hooded lamp.
	for i in 2:
		var at := Vector3(0.74 + i * 0.2, TOP, 0.34)
		kit.tube(at, at + Vector3(0, 0.17, 0), 0.07, [TEAL, Color("8A55F5")][i], 14)
		kit.tube(at + Vector3(0, 0.17, 0), at + Vector3(0, 0.205, 0), 0.075, INK, 14)
	kit.box(Vector3(0.84, TOP + 0.04, 0.68), Vector3(0.34, 0.08, 0.22), CREAM, Basis.IDENTITY, 0.01)
	for i in 5:
		kit.tube(Vector3(0.72 + i * 0.06, TOP + 0.08, 0.63), Vector3(0.72 + i * 0.06, TOP + 0.08, 0.73), 0.018, GOLD, 8)
	kit.tube(Vector3(-0.96, TOP, 0.32), Vector3(-0.96, TOP + 0.03, 0.32), 0.1, INK, 14)
	kit.tube(Vector3(-0.96, TOP, 0.32), Vector3(-0.98, TOP + 0.3, 0.3), 0.016, STEEL, 8)
	kit.tube(Vector3(-0.98, TOP + 0.3, 0.3), Vector3(-0.82, TOP + 0.42, 0.44), 0.016, STEEL, 8)
	kit.tube(Vector3(-0.83, TOP + 0.44, 0.43), Vector3(-0.77, TOP + 0.34, 0.5), 0.04, CORAL, 14, 0.1)
	kit.batch = "glow"
	kit.tube(Vector3(-0.772, TOP + 0.342, 0.498), Vector3(-0.768, TOP + 0.336, 0.502), 0.085, Color("FFF3D2"), 14)
	kit.batch = "main"


# A rifle held in the jaws of a vise, with its metal already done.
func _gun_in_vise(kit: Kit) -> void:
	for side: float in [-0.2, 0.24]:
		kit.box(Vector3(side, TOP + 0.05, 0.56), Vector3(0.16, 0.1, 0.26), INK, Basis.IDENTITY, 0.02)
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(side, TOP + 0.17, 0.56 + z * 0.055), Vector3(0.11, 0.18, 0.035), CORAL, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(side, TOP + 0.11, 0.58), Vector3(side, TOP + 0.11, 0.8), 0.018, PALE, 8)
		kit.tube(Vector3(side - 0.08, TOP + 0.11, 0.79), Vector3(side + 0.08, TOP + 0.11, 0.79), 0.01, PALE, 6)
	var shown := Node3D.new()
	shown.set_script(Rifle)
	add_child(shown)
	shown.show_kind("m4")
	Upgrades.dress(shown, 2)
	shown.scale = Vector3.ONE * 1.12
	shown.position = Vector3(-0.2, TOP + 0.13, 0.56)


func _solid(middle: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = middle
	var hull := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	hull.shape = block
	body.add_child(hull)
	add_child(body)


func _words(text: String, at: Vector3, points: int, tint: Color, side := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var words := Label3D.new()
	words.text = text
	words.position = at
	words.font_size = points
	words.pixel_size = 0.0042
	words.modulate = tint
	words.outline_size = 0
	words.horizontal_alignment = side
	words.double_sided = false
	add_child(words)
