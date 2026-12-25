extends Node3D
## A ram-air canopy: nine cells side by side in a shallow arch, open at the front where the air goes
## in, with lines down to two risers. The harness and the pack are apart, for the wearer's back.
## It faces -z, and its origin is between the wearer's shoulders.

const Weld := preload("res://scripts/aerial_gear/gear_weld.gd")

const ORANGE := Color("F56B1A")
const CREAM := Color("FFF1D8")
const TEAL := Color("17A2A8")
const DARK := Color("20252D")
const WEBBING := Color("39424F")
const LINE := Color("E9E2D0")
const CELLS := 9
const SPAN := 6.2
const CHORD := 2.5
const THICK := 0.36
const ARCH := 0.95  # How far the tips hang under the middle.
const HIGH := 4.4
const RISER := Vector3(0.21, 0.16, -0.02)

var canopy: Node3D
var lines: MeshInstance3D


func _init() -> void:
	name = "Canopy"
	canopy = Node3D.new()
	canopy.name = "Cloth"
	add_child(canopy)
	canopy.add_child(_cloth())
	lines = _strings()
	add_child(lines)
	show_open(0.0)


## Where a seam between cells is, from the left tip (0) to the right one (CELLS), along the chord
## from the front (0) to the back (1).
static func seam(cell: float, along: float, top: bool) -> Vector3:
	var out := cell / CELLS * 2.0 - 1.0
	var bend := out * 0.95
	var x := sin(bend) / sin(0.95) * SPAN * 0.5
	var y := -ARCH * out * out
	# An aerofoil: full near the front and thin at the back.
	var full := THICK * (1.0 - along) * (0.72 + 1.6 * along) + 0.02
	var z := (along - 0.42) * CHORD * (1.0 - 0.12 * out * out)
	return Vector3(x, HIGH + y + (full if top else 0.0) - along * 0.10, z)


func _cloth() -> MeshInstance3D:
	var coats: Array[Material] = []
	for tint: Color in [ORANGE, CREAM, TEAL]:
		var coat := Weld.paint(tint, 0.0, 0.9)
		coat.cull_mode = BaseMaterial3D.CULL_DISABLED
		coats.append(coat)
	var inside := Weld.paint(DARK, 0.0, 1.0)
	inside.cull_mode = BaseMaterial3D.CULL_DISABLED
	var weld := Weld.new()
	const STEPS := 6
	const ROUND := 4
	for cell in CELLS:
		var coat := coats[2] if cell in [0, CELLS - 1] else coats[cell % 2]
		for i in STEPS:
			var a := float(i) / STEPS
			var b := float(i + 1) / STEPS
			for k in ROUND:
				# Each cell bulges between its seams.
				var l := float(k) / ROUND
				var r := float(k + 1) / ROUND
				_quad(weld, coat, _puff(cell, l, a, true), _puff(cell, r, a, true), _puff(cell, r, b, true), _puff(cell, l, b, true))
				_quad(weld, coat, _puff(cell, l, b, false), _puff(cell, r, b, false), _puff(cell, r, a, false), _puff(cell, l, a, false))
		# The mouth is dark a hand's breadth in.
		_quad(weld, inside, _puff(cell, 0.0, 0.05, false), _puff(cell, 1.0, 0.05, false), _puff(cell, 1.0, 0.05, true), _puff(cell, 0.0, 0.05, true))
	for tip: float in [0.0, float(CELLS)]:
		for i in STEPS:
			var a := float(i) / STEPS
			var b := float(i + 1) / STEPS
			_quad(weld, coats[2], seam(tip, a, false), seam(tip, a, true), seam(tip, b, true), seam(tip, b, false))
	return weld.done("Cells")


static func _puff(cell: int, share: float, along: float, top: bool) -> Vector3:
	var at := seam(cell + share, along, top)
	at.y += sin(share * PI) * 0.075 * (1.0 if top else -0.6) * (1.0 - along * 0.7)
	return at


static func _quad(weld: Weld, coat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var tool := weld.tool_for(coat)
	var normal := (c - a).cross(b - a).normalized()
	for at: Vector3 in [a, b, c, a, c, d]:
		tool.set_normal(normal)
		tool.add_vertex(at)


func _strings() -> MeshInstance3D:
	var cord := Weld.paint(LINE, 0.0, 0.9)
	var strap := Weld.paint(WEBBING)
	var weld := Weld.new()
	for side: float in [-1.0, 1.0]:
		var hold := Vector3(RISER.x * side, RISER.y, RISER.z)
		var link := hold + Vector3(side * 0.10, 0.62, 0.0)
		weld.strut(strap, hold, link, 0.017)
		for n: int in [0, 2, 4]:
			var cell := float(n) if side < 0.0 else float(CELLS - n)
			for along: float in [0.10, 0.45, 0.85]:
				weld.strut(cord, link, seam(cell, along, false), 0.007, 4)
		# The brake line and its toggle, by the hand.
		weld.strut(cord, link + Vector3(0, 0, 0.05), seam(1.0 if side < 0.0 else CELLS - 1.0, 1.0, false), 0.007, 4)
	return weld.done("Lines")


## 0 is packed and 1 is full of air.
func show_open(share: float) -> void:
	visible = share > 0.01
	var wide := maxf(0.05, share)
	canopy.scale = Vector3(wide, lerpf(0.55, 1.0, share), lerpf(0.35, 1.0, share))
	lines.scale = canopy.scale


## Straps over the shoulders, across the chest and round the legs, and the pack on the back.
## The origin is on the chest bone's place, level with the shoulders.
static func harness() -> MeshInstance3D:
	var strap := Weld.paint(WEBBING)
	var pack := Weld.paint(ORANGE)
	var dark := Weld.paint(DARK)
	var weld := Weld.new()
	weld.box(pack, Vector3(0.30, 0.40, 0.13), Vector3(0, -0.20, 0.215))
	weld.box(dark, Vector3(0.31, 0.05, 0.135), Vector3(0, -0.12, 0.215))
	weld.box(dark, Vector3(0.10, 0.03, 0.02), Vector3(0, -0.30, 0.285))
	for side: float in [-1.0, 1.0]:
		weld.strut(strap, Vector3(side * 0.12, -0.02, 0.16), Vector3(side * 0.13, 0.075, 0.02), 0.019)
		weld.strut(strap, Vector3(side * 0.13, 0.075, 0.02), Vector3(side * 0.12, -0.08, -0.145), 0.019)
		weld.strut(strap, Vector3(side * 0.12, -0.08, -0.145), Vector3(side * 0.15, -0.40, -0.12), 0.019)
		weld.strut(strap, Vector3(side * 0.15, -0.40, -0.12), Vector3(side * 0.13, -0.38, 0.16), 0.019)
		weld.box(dark, Vector3(0.045, 0.045, 0.02), Vector3(side * 0.12, -0.08, -0.155))
	weld.strut(strap, Vector3(-0.12, -0.16, -0.150), Vector3(0.12, -0.16, -0.150), 0.017)
	weld.box(pack, Vector3(0.05, 0.05, 0.022), Vector3(0, -0.16, -0.165))
	return weld.done("Harness")
