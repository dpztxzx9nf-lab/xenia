class_name PoiLetters
extends RefCounted
## Bold sign-painter's capitals, drawn as strokes. Each stroke is a run of grid points,
## x 0 to 4 and y 0 to 6, two digits a point. Strokes join a place's own mesh, so a town
## full of signs costs no more draws than one without.

const STROKES: Dictionary[String, Array] = {
	"A": ["0005163645 40", "0343"], "B": ["0006364544334241300 0", "0333"], "C": ["453616050110 3041"],
	"D": ["00063645413000"], "E": ["46060040", "0333"], "F": ["460600", "0333"], "G": ["4536160501103041 4323"],
	"H": ["0006", "4046", "0343"], "I": ["0006"], "J": ["4641301001"], "K": ["0006", "4613 40", "0313"],
	"L": ["060040"], "M": ["0006234640"], "N": ["00064046"], "O": ["100105163645413010"], "P": ["00063645443303"],
	"Q": ["100105163645413010", "2240"], "R": ["00063645443303", "2340"], "S": ["453616050413334241301001"],
	"T": ["0646", "2026"], "U": ["060110304146"], "V": ["062046"], "W": ["0610233046"], "X": ["0046", "0640"],
	"Y": ["062346", "2320"], "Z": ["06460040"],
	"0": ["100105163645413010"], "1": ["152620"], "2": ["051636454400 40"], "3": ["051636454433424130 1001", "1333"],
	"4": ["30360242"], "5": ["460603334241301001"], "6": ["4536160501103041423303"], "7": ["064610"],
	"8": ["1304051636454433130201103041 4233"], "9": ["0110304145361605041343"], "'": ["0605"],
}
const NARROW := "I'"
const THICK := 1.15
const TALL := 6.0 + THICK
## Letters stand a little narrower than they are drawn.
const SQUEEZE := 0.86
const APART := 0.85


static func _wide(letter: String) -> float:
	return 0.0 if NARROW.contains(letter) else 2.0 if letter == " " else 4.0


## Draw a line of text centred on this spot, `tall` metres high, facing +z.
static func draw(b: PoiBuilder, text: String, mid: Vector3, tall: float, tint: Color, turn := Basis.IDENTITY) -> void:
	var unit := tall / TALL
	var wide := -APART
	for letter in text:
		wide += _wide(letter) + THICK + APART
	var x := -wide * 0.5 + THICK * 0.5
	for letter in text:
		var n := 0
		for stroke: String in STROKES.get(letter, []):
			var points: Array[Vector2] = []
			var digits := stroke.replace(" ", "")
			for k in range(0, digits.length(), 2):
				points.append(Vector2((x + digits[k].to_int()) * SQUEEZE, digits[k + 1].to_int() - 3.0) * unit)
			# Strokes that cross lie a hair apart, so they never fight.
			_stroke(b, points, THICK * unit, mid, turn, tint, n * 0.002)
			n += 1
		x += _wide(letter) + THICK + APART


static func _stroke(b: PoiBuilder, points: Array[Vector2], thick: float, mid: Vector3, turn: Basis, tint: Color, lift: float) -> void:
	var half := thick * 0.5
	# One mitred ribbon through all the points, square at the ends.
	var left: Array[Vector2] = []
	var right: Array[Vector2] = []
	var closed := points[0].is_equal_approx(points[-1]) and points.size() > 2
	for i in points.size():
		var before := (points[i] - points[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var after := (points[i + 1] - points[i]).normalized() if i < points.size() - 1 else Vector2.ZERO
		var spot := points[i]
		if closed and i == 0:
			before = (points[-1] - points[-2]).normalized()
		elif closed and i == points.size() - 1:
			after = (points[1] - points[0]).normalized()
		elif before == Vector2.ZERO:
			before = after
			spot -= after * half
		elif after == Vector2.ZERO:
			after = before
			spot += before * half
		var side := (before.orthogonal() + after.orthogonal()).normalized()
		var reach := half / maxf(side.dot(after.orthogonal()), 0.45)
		left.append(spot + side * reach)
		right.append(spot - side * reach)
	for i in points.size() - 1:
		var ring: Array[Vector3] = []
		for spot: Vector2 in [left[i], left[i + 1], right[i + 1], right[i]]:
			ring.append(mid + turn * Vector3(spot.x, spot.y, 0.025 + lift))
		b.face(ring, mid - turn.z * 100.0, tint)
