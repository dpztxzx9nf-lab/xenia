extends RefCounted
## What the Field Upgrade Bench does to a gun: three tiers, their prices, and the anodized
## metal that shows them. Tier 1 is the gun as it was bought.

const FIRST := 1
const TOP := 3
const PRICES := {2: 2500, 3: 5000}
const MARKS := {1: "", 2: "MK-II", 3: "MK-III"}
const TITLES := {1: "", 2: "TUNED", 3: "MATCH GRADE"}
const DAMAGE := {1: 1.0, 2: 1.5, 3: 2.2}
const ROUNDS := {1: 1.0, 2: 1.4, 3: 1.8}
const RELOAD := {1: 1.0, 2: 0.82, 3: 0.66}
## The badge, and the same tone as the weapon models store it: linear, and as dark as metal.
const TINTS := {1: Color("C9D3DE"), 2: Color("19C2B0"), 3: Color("9A6BFF")}
const METAL := {2: Color(0.012, 0.200, 0.190), 3: Color(0.130, 0.050, 0.400)}
const KEEP := 48

static var _made := {}


## The price of the next tier, or -1 when there is none.
static func price(tier: int) -> int:
	return PRICES.get(tier + 1, -1)


## Rounds that fit after an upgrade. Even a launcher that holds one gets another.
static func rounds(base: int, tier: int) -> int:
	return base if base <= 0 or tier <= FIRST else maxi(ceili(base * float(ROUNDS[tier])), base + tier - 1)


## Color the metal of a weapon model. Its meshes are shared, so it gets copies of its own.
static func dress(weapon: Node3D, tier: int) -> void:
	if weapon == null or weapon.get_child_count() == 0:
		return
	# show_kind() builds this node afresh, so a new weapon always starts without the mark.
	var model := weapon.get_child(0)
	if int(model.get_meta("tier", FIRST)) == tier:
		return
	model.set_meta("tier", tier)
	for piece: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not piece.mesh is ArrayMesh or piece.has_meta("full"):  # The rounds in a clear magazine.
			continue
		if not piece.has_meta("plain_mesh"):
			piece.set_meta("plain_mesh", piece.mesh)
		var plain: ArrayMesh = piece.get_meta("plain_mesh")
		piece.mesh = plain if tier <= FIRST else _anodized(plain, tier)


static func _anodized(plain: ArrayMesh, tier: int) -> ArrayMesh:
	var key := [plain, tier]
	if _made.has(key):
		return _made[key]
	var mesh := ArrayMesh.new()
	for i in plain.get_surface_count():
		var arrays := plain.surface_get_arrays(i)
		if arrays[Mesh.ARRAY_COLOR] != null:
			arrays[Mesh.ARRAY_COLOR] = _paint(arrays[Mesh.ARRAY_COLOR], METAL[tier])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _made.size() >= KEEP:
		_made.erase(_made.keys()[0])
	_made[key] = mesh
	return mesh


static func _paint(colors: PackedColorArray, metal: Color) -> PackedColorArray:
	var seen := {}
	for i in colors.size():
		var ink := colors[i]
		if not seen.has(ink):
			seen[ink] = _tint(ink, metal)
		colors[i] = seen[ink]
	return colors


# Alpha is the kind of surface, as in weapon.gdshader. Grips, wood, lenses, sight dots and
# brass keep their color.
static func _tint(ink: Color, metal: Color) -> Color:
	var share: float = {1: 0.62, 2: 0.42}.get(int(ink.a * 16.0), 0.0)
	var bright := maxf(ink.r, maxf(ink.g, ink.b))
	if bright - minf(ink.r, minf(ink.g, ink.b)) > 0.12:
		return ink
	var made := ink.lerp(metal, share)
	made.a = ink.a
	return made
