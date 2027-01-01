extends Node3D
## What a settlement has left, as it stands on and under their table, and the board by the door that
## says what they are short of. Fewer things are there the less they have.

const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Kit := preload("res://scripts/map_kit.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")

const STEPS := 5
const CHALK := Color("E9E4D4")
const PALE := Color("D8CDB4")
const RED := Color("A83B2E")
const STEEL := Color("7F8A90")
const TIN := Color("B7BCBF")
const LABELS: Array[Color] = [Color("8E3B2F"), Color("3F6B4A"), Color("B98A3A"), Color("3D5F86")]

var index := 0
var _words: Label3D
var _rows: Array[MeshInstance3D] = []
var _shown: Array[int] = []

static var _made: Dictionary[String, ArrayMesh] = {}


## Where the table itself is: this node lies at the middle of their room.
func middle() -> Node3D:
	return _rows[0]


func setup(i: int) -> void:
	index = i
	name = "Table%d" % i
	transform = Town.frame_of(i)
	_words = Label3D.new()
	_words.font = UiKit.far_font()
	_words.font_size = 96
	_words.pixel_size = 0.00095
	_words.line_spacing = 14.0
	_words.outline_size = 0
	_words.modulate = CHALK
	_words.shaded = true
	_words.double_sided = false
	_words.position = (Town.GROUPS[i]["board"] as Vector3)
	_words.visibility_range_end = 45.0
	add_child(_words)
	for k in (Town.GROUPS[i]["stores"] as Array).size():
		var shown := MeshInstance3D.new()
		shown.position = Town.GROUPS[i]["table"] as Vector3
		shown.material_override = Kit.painted()
		shown.visibility_range_end = 45.0
		add_child(shown)
		_rows.append(shown)
		_shown.append(-1)


func show_all(stores: Array) -> void:
	var short: Array[String] = []
	for k in mini(stores.size(), _rows.size()):
		var step := clampi(ceili(float(stores[k]) / 100.0 * STEPS), 0, STEPS)
		if step != _shown[k]:
			_shown[k] = step
			_rows[k].mesh = _heap(Town.GROUPS[index]["stores"][k]["heap"], step)
		if stores[k] < Town.SHORT:
			short.append(String(Town.GROUPS[index]["stores"][k]["title"]).to_upper())
	var said := "LIVING PEOPLE HERE\n%s\n" % Town.GROUPS[index]["words"]["door"] + ("WE NEED\n%s" % "\n".join(short) if not short.is_empty() else "WE HAVE ENOUGH FOR NOW\nTHANK YOU")
	if _words.text != said:
		_words.text = said


## `step` things of a store, in the space of the table.
static func _heap(what: String, step: int) -> ArrayMesh:
	var key := "%s%d" % [what, step]
	if step == 0:
		return null
	if _made.has(key):
		return _made[key]
	var kit := Kit.new()
	kit.ground_shade = false
	for n in step:
		match what:
			"medicine":  # Boxes of dressings and brown bottles.
				var at := Vector3(-0.82 + 0.13 * n, 0.835, -0.16 + 0.1 * (n % 2))
				if n % 2:
					kit.tube(at, at + Vector3.UP * 0.1, 0.03, Color("6B3F1E"), 10)
					kit.tube(at + Vector3.UP * 0.1, at + Vector3.UP * 0.13, 0.016, PALE, 8)
				else:
					kit.box(at + Vector3.UP * 0.045, Vector3(0.16, 0.09, 0.11), PALE, Basis(Vector3.UP, 0.2 * (n - 2)), 0.004)
					kit.box(at + Vector3(0, 0.0915, 0), Vector3(0.06, 0.002, 0.018), RED, Basis(Vector3.UP, 0.2 * (n - 2)), 0.0)
					kit.box(at + Vector3(0, 0.0915, 0), Vector3(0.018, 0.002, 0.06), RED, Basis(Vector3.UP, 0.2 * (n - 2)), 0.0)
			"soap":  # Bars of it, and dressings.
				var at := Vector3(-0.84 + 0.1 * n, 0.835, -0.15 + 0.13 * (n % 2))
				var turn := Basis(Vector3.UP, 0.25 * (n - 2))
				if n % 3 == 2:
					kit.box(at + Vector3.UP * 0.045, Vector3(0.16, 0.09, 0.11), PALE, turn, 0.004)
					kit.box(at + Vector3(0, 0.0915, 0), Vector3(0.06, 0.002, 0.018), RED, turn, 0.0)
					kit.box(at + Vector3(0, 0.0915, 0), Vector3(0.018, 0.002, 0.06), RED, turn, 0.0)
				else:
					for j in 2:
						kit.box(at + Vector3(0, 0.017 + 0.036 * j, 0), Vector3(0.085, 0.032, 0.055), [Color("D9CFA8"), Color("A9BFA6")][(n + j) % 2], turn * Basis(Vector3.UP, 0.3 * j), 0.006)
			"cells":  # Batteries, standing in a row and in their boxes.
				var at := Vector3(-0.28 + 0.1 * n, 0.835, -0.15)
				kit.box(at + Vector3.UP * 0.035, Vector3(0.085, 0.07, 0.06), Color("2E3338"), Basis.IDENTITY, 0.003)
				kit.box(at + Vector3(0, 0.035, 0.0305), Vector3(0.07, 0.03, 0.001), Color("C98A3A"), Basis.IDENTITY, 0.0)
				for j in 2:
					var foot := at + Vector3(-0.02 + 0.042 * j, 0, 0.13 + 0.03 * (n % 2))
					kit.tube(foot, foot + Vector3.UP * 0.058, 0.016, Color("2E3338"), 10)
					kit.tube(foot + Vector3.UP * 0.04, foot + Vector3.UP * 0.0585, 0.0163, Color("C98A3A"), 10)
					kit.tube(foot + Vector3.UP * 0.058, foot + Vector3.UP * 0.063, 0.006, TIN, 8)
			"metal":  # Sheet and bar, leaned in front of the table.
				var turn := Basis(Vector3.RIGHT, -0.28)
				kit.box(Vector3(-0.55 + 0.09 * n, 0.34, 0.53 + 0.022 * n), Vector3(0.34 - 0.03 * (n % 3), 0.66 - 0.06 * (n % 2), 0.012), STEEL.darkened(0.08 * (n % 3)), turn * Basis(Vector3.BACK, 0.06 * (n % 3 - 1)), 0.0)
			"tins":  # Tins, two high.
				for j in 2:
					var at := Vector3(0.28 + 0.115 * n, 0.835 + 0.0, -0.18 + 0.12 * j)
					kit.tube(at, at + Vector3.UP * 0.11, 0.042, TIN, 12)
					kit.tube(at + Vector3.UP * 0.014, at + Vector3.UP * 0.096, 0.0432, LABELS[(n + j) % 4], 12, -1.0, false)
				if n > 1:
					var high := Vector3(0.28 + 0.115 * (n - 1.5), 0.947, -0.12)
					kit.tube(high, high + Vector3.UP * 0.11, 0.042, TIN, 12)
					kit.tube(high + Vector3.UP * 0.014, high + Vector3.UP * 0.096, 0.0432, LABELS[(n + 2) % 4], 12, -1.0, false)
			"greens":  # Corn, tomatoes and potatoes, in a fish box.
				if n == 0:
					kit.box(Vector3(0.62, 0.845, 0.0), Vector3(0.6, 0.02, 0.42), Color("5b7f93"), Basis.IDENTITY, 0.0)
					for side: float in [-1.0, 1.0]:
						kit.box(Vector3(0.62 + side * 0.29, 0.895, 0.0), Vector3(0.02, 0.12, 0.42), Color("5b7f93"), Basis.IDENTITY, 0.0)
						kit.box(Vector3(0.62, 0.895, side * 0.2), Vector3(0.6, 0.12, 0.02), Color("5b7f93"), Basis.IDENTITY, 0.0)
				for j in 3:
					var at := Vector3(0.42 + 0.1 * n, 0.9, -0.12 + 0.12 * j)
					if (n + j) % 3 == 0:
						kit.tube(at - Vector3(0, 0, 0.08), at + Vector3(0.02, 0.01, 0.08), 0.024, Color("E0B940"), 8)
						kit.tube(at - Vector3(0, 0, 0.1), at + Vector3(0, 0, 0.0), 0.027, Color("6E8F45"), 8)
					else:
						kit.tube(at, at + Vector3.UP * 0.055, 0.036, Color("B8402C") if (n + j) % 3 == 1 else Color("A98455"), 10)
			"water":  # Bottles, and a can for what they boil.
				var at := Vector3(-0.28 + 0.115 * n, 0.835, -0.14 + 0.12 * (n % 2))
				kit.tube(at, at + Vector3.UP * 0.17, 0.034, Color("9CC6D6"), 10)
				kit.tube(at + Vector3.UP * 0.06, at + Vector3.UP * 0.12, 0.0345, Color("E8ECEA"), 10, -1.0, false)
				kit.tube(at + Vector3.UP * 0.17, at + Vector3.UP * 0.2, 0.014, Color("3D5F86"), 8)
	var root := Node3D.new()
	kit.commit(root, null)
	_made[key] = (root.get_child(0) as MeshInstance3D).mesh
	root.free()
	return _made[key]
