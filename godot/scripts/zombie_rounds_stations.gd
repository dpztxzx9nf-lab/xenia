extends Node3D
## The stations in Zombie Rounds: weapon racks on the walls, an ammo crate and an armor stand.
## Each map lists where its own stand. The later the area, the bigger the gun.

const Kit := preload("res://scripts/map_kit.gd")
const Rifle := preload("res://scripts/rifle_mockup.gd")
const Shop := preload("res://scripts/arena_shop.gd")

enum Sort { RACK, AMMO, ARMOR }

const USE_RANGE := 2.1
const REFILL_SHARE := 0.4
const PLATE_REFILL := 250

const INK := Color("1B2130")
const STEEL := Color("4A566B")
const CREAM := Color("FFF1D0")
const GOLD := Color("FFC23D")
const BRASS := Color("F0A92E")
const CRATE := Color("2F9E57")
const NAVY := Color("23479A")
const SKY := Color("2FA8E8")
const CORAL := Color("F25A3C")
const BOARDS := {
	"mossberg": Color("F2633A"), "mpx": Color("17A9A3"), "ak": Color("F0A420"),
	"scar": Color("3C78E6"), "lmg_tan": Color("D43D6B"),
}

## Sort, gun, the foot of the wall behind it, and the way it faces.
const PLACES := {
	"depot": [
		[Sort.RACK, "mossberg", Vector3(-19.0, 0, -0.2), 90.0],
		[Sort.RACK, "mpx", Vector3(6.75, 0, -2.6), -90.0],
		[Sort.ARMOR, "", Vector3(6.75, 0, -0.2), -90.0],
		[Sort.AMMO, "", Vector3(6.75, 0, 7.1), -90.0],
		[Sort.RACK, "ak", Vector3(7.25, 0, 12.5), 90.0],
		[Sort.RACK, "scar", Vector3(19.0, 0, -2.0), -90.0],
		[Sort.RACK, "lmg_tan", Vector3(-7.4, 3, -17.0), 0.0],
	],
	"substation": [
		[Sort.RACK, "mossberg", Vector3(2.2, 0, -8.25), 0.0],
		[Sort.RACK, "mpx", Vector3(-9.6, 0, -8.25), 0.0],
		[Sort.ARMOR, "", Vector3(-6.4, 0, -8.25), 0.0],
		[Sort.AMMO, "", Vector3(-5.8, 0, 17.75), 180.0],
		[Sort.RACK, "ak", Vector3(-8.0, 0, -8.75), 180.0],
		[Sort.RACK, "scar", Vector3(8.0, 0, -17.75), 0.0],
		[Sort.RACK, "lmg_tan", Vector3(13.3, 3, -4.8), 90.0],
	],
	"drydock": [
		[Sort.RACK, "mossberg", Vector3(-3.0, 0, 7.0), 180.0],
		[Sort.RACK, "mpx", Vector3(-9.8, 3, 14.5), 180.0],
		[Sort.ARMOR, "", Vector3(9.6, 3, 14.5), 180.0],
		[Sort.AMMO, "", Vector3(-1.4, 3, 14.5), 180.0],
		[Sort.RACK, "ak", Vector3(-8.6, 3, -14.5), 0.0],
		[Sort.RACK, "scar", Vector3(17.0, 3, -14.5), 0.0],
		[Sort.RACK, "lmg_tan", Vector3(-6.0, 6, -3.2), 0.0],
	],
}

var spots: Array[Dictionary] = []


func build(map_id: String) -> void:
	for row: Array in PLACES.get(map_id, []):
		var stand := Node3D.new()
		stand.position = row[2]
		stand.rotation_degrees.y = row[3]
		add_child(stand)
		spots.append({"sort": row[0], "gun": row[1], "at": row[2], "out": stand.basis.z})
		match row[0]:
			Sort.RACK: _rack(stand, row[1])
			Sort.AMMO: _ammo_crate(stand)
			Sort.ARMOR: _armor_stand(stand)
		_pool(stand)


## The station someone can use from here, or an empty one.
func nearest(at: Vector3) -> Dictionary:
	var best := {}
	var best_gap := USE_RANGE
	var here := to_local(at)
	for spot in spots:
		var front: Vector3 = spot["at"] + spot["out"] * 0.7
		var gap := here - front
		var way: Vector3 = here - spot["at"]
		if absf(gap.y) < 1.4 and way.dot(spot["out"]) > 0.0 and Vector2(gap.x, gap.z).length() < best_gap:
			best_gap = Vector2(gap.x, gap.z).length()
			best = spot
	return best


func sells(at: Vector3, item: String) -> bool:
	var spot := nearest(at)
	if spot.is_empty():
		return false
	match spot["sort"]:
		Sort.AMMO: return item == "ammo"
		Sort.ARMOR: return item in ["armor", "plates"]
	return item in [spot["gun"], "refill:" + spot["gun"]]


static func refill_price(gun: String) -> int:
	return roundi(int(Shop.GUNS.get(gun, 0)) * REFILL_SHARE / 50.0) * 50


# --- Models. The wall is at z = 0 and the station faces +z. ---------------------------------

func _finish(kit: Kit, stand: Node3D) -> void:
	var made := kit.commit(stand, Kit.painted(), ["glow"])
	if made.has("glow"):
		made["glow"].material_override = Kit.glowing()


func _solid(stand: Node3D, middle: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = middle
	var hull := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	hull.shape = block
	body.add_child(hull)
	stand.add_child(body)


## Posts, a painted board and a lit header, shared by all three.
func _frame(kit: Kit, stand: Node3D, wide: float, tint: Color, title: String, price: String) -> void:
	var half := wide * 0.5
	var letters := 54 if wide > 1.7 else 46
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * half, 1.18, 0.12), Vector3(0.11, 2.36, 0.2), INK, Basis.IDENTITY, 0.025)
		kit.box(Vector3(side * half, 0.06, 0.18), Vector3(0.2, 0.12, 0.34), STEEL, Basis.IDENTITY, 0.03)
	# The board is lit from above, so it reads as clearly in a dark shed as in the open.
	kit.batch = "glow"
	kit.box(Vector3(0, 1.32, 0.07), Vector3(wide - 0.1, 1.5, 0.08), tint.darkened(0.12), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0, 1.32 + side * 0.72, 0.12), Vector3(wide - 0.1, 0.06, 0.04), tint.lightened(0.25), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.32, 0.17), Vector3(wide + 0.16, 0.44, 0.3), INK, Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, 2.57, 0.17), Vector3(wide + 0.22, 0.07, 0.36), tint, Basis.IDENTITY, 0.02)
	kit.batch = "glow"
	kit.box(Vector3(0, 2.085, 0.2), Vector3(wide - 0.3, 0.035, 0.12), Color("FFF3D2"), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	_words(stand, title, Vector3(-half + 0.02, 2.32, 0.33), letters, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_words(stand, price, Vector3(half - 0.02, 2.32, 0.33), letters, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)


func _rack(stand: Node3D, gun: String) -> void:
	var kit := Kit.new()
	var tint: Color = BOARDS[gun]
	_frame(kit, stand, 1.9, tint, String(Weapons.spec(gun)["label"]), str(Shop.GUNS[gun]))
	# Pegs in the board, and the cabinet of spare magazines below it.
	kit.batch = "glow"
	for row in 4:
		for i in 9:
			kit.box(Vector3(-0.72 + i * 0.18, 0.86 + row * 0.3, 0.112), Vector3(0.035, 0.035, 0.01), tint.darkened(0.28), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	kit.box(Vector3(0, 0.3, 0.22), Vector3(1.78, 0.46, 0.4), STEEL, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.55, 0.23), Vector3(1.86, 0.06, 0.46), INK, Basis.IDENTITY, 0.015)
	for i in 3:
		kit.box(Vector3(-0.58 + i * 0.58, 0.3, 0.43), Vector3(0.52, 0.34, 0.03), tint, Basis.IDENTITY, 0.0)
		kit.box(Vector3(-0.58 + i * 0.58, 0.37, 0.455), Vector3(0.2, 0.045, 0.03), CREAM, Basis.IDENTITY, 0.0)
	for i in 4:
		kit.box(Vector3(-0.62 + i * 0.17, 0.66, 0.27), Vector3(0.13, 0.16, 0.2), CREAM if i % 2 else GOLD, Basis.IDENTITY, 0.015)
	for i in 5:
		kit.tube(Vector3(0.36 + i * 0.09, 0.58, 0.27), Vector3(0.36 + i * 0.09, 0.71, 0.27), 0.03, CORAL if gun == "mossberg" else BRASS, 8)
	# The gun rests on two padded hooks.
	var shown := Node3D.new()
	shown.set_script(Rifle)
	stand.add_child(shown)
	shown.show_kind(gun)
	var box := _bounds(shown)
	var fit := minf(1.46 / box.size.x, 1.8)
	var middle := box.get_center() * fit
	shown.scale = Vector3.ONE * fit
	shown.position = Vector3(0, 1.38, 0.27) - middle
	for side: float in [-0.24, 0.24]:
		kit.box(Vector3(side * box.size.x * fit, 1.34, 0.17), Vector3(0.05, 0.05, 0.2), INK, Basis.IDENTITY, 0.0)
	_finish(kit, stand)
	_solid(stand, Vector3(0, 1.3, 0.2), Vector3(2.06, 2.6, 0.4))


static func _bounds(model: Node3D) -> AABB:
	var whole := AABB()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.visible:
			continue
		var place := Transform3D.IDENTITY
		var at: Node3D = part
		while at != model:
			place = at.transform * place
			at = at.get_parent()
		var box := place * part.mesh.get_aabb()
		whole = whole.merge(box) if whole.has_volume() else box
	return whole


func _ammo_crate(stand: Node3D) -> void:
	var kit := Kit.new()
	_frame(kit, stand, 1.5, CRATE, "AMMO", str(Shop.UPGRADES["ammo"]["price"]))
	# An open chest: four walls, corner irons, and a lid leaning on the board.
	var middle := Vector3(0, 0.36, 0.62)
	kit.box(middle + Vector3(0, -0.3, 0), Vector3(1.5, 0.12, 0.84), INK, Basis.IDENTITY, 0.02)
	for side: float in [-1.0, 1.0]:
		kit.box(middle + Vector3(0, 0, side * 0.38), Vector3(1.5, 0.62, 0.08), CRATE, Basis.IDENTITY, 0.02)
		kit.box(middle + Vector3(side * 0.71, 0, 0), Vector3(0.08, 0.62, 0.7), CRATE, Basis.IDENTITY, 0.02)
		for z: float in [-0.38, 0.38]:
			kit.box(middle + Vector3(side * 0.7, 0, z), Vector3(0.16, 0.66, 0.13), INK, Basis.IDENTITY, 0.02)
		kit.box(middle + Vector3(side * 0.77, 0.1, 0), Vector3(0.05, 0.06, 0.3), CREAM, Basis.IDENTITY, 0.0)
	kit.box(middle + Vector3(0, 0, 0.425), Vector3(1.2, 0.2, 0.02), GOLD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.98, 0.22), Vector3(1.5, 0.7, 0.08), CRATE.lightened(0.12), Basis(Vector3.RIGHT, -0.14), 0.02)
	kit.box(Vector3(0, 0.98, 0.268), Vector3(1.2, 0.42, 0.03), CRATE.darkened(0.25), Basis(Vector3.RIGHT, -0.14), 0.0)
	# Belts, boxes and shells inside.
	for i in 12:
		kit.tube(middle + Vector3(-0.6 + i * 0.05, 0.1, 0.12), middle + Vector3(-0.6 + i * 0.05, 0.36, 0.12), 0.021, BRASS, 6)
		kit.tube(middle + Vector3(-0.6 + i * 0.05, 0.36, 0.12), middle + Vector3(-0.6 + i * 0.05, 0.42, 0.12), 0.019, CORAL, 6, 0.005)
	for i in 3:
		kit.box(middle + Vector3(0.14 + i * 0.2, 0.24, 0.1), Vector3(0.17, 0.3, 0.32), [CORAL, CREAM, SKY][i], Basis.IDENTITY, 0.015)
	kit.box(middle + Vector3(-0.3, 0.2, -0.16), Vector3(0.66, 0.24, 0.26), CREAM, Basis.IDENTITY, 0.015)
	kit.box(middle + Vector3(0.34, 0.22, -0.18), Vector3(0.54, 0.28, 0.22), GOLD, Basis.IDENTITY, 0.015)
	_words(stand, "FULL REFILL", middle + Vector3(0, 0, 0.445), 30, INK)
	_finish(kit, stand)
	_solid(stand, Vector3(0, 0.36, 0.54), Vector3(1.6, 0.72, 1.06))
	_solid(stand, Vector3(0, 1.3, 0.18), Vector3(1.64, 2.6, 0.36))


func _armor_stand(stand: Node3D) -> void:
	var kit := Kit.new()
	_frame(kit, stand, 1.5, SKY, "ARMOR", str(Shop.UPGRADES["armor"]["price"]))
	var chest := Vector3(0, 1.3, 0.36)
	kit.tube(Vector3(0, 0.0, 0.42), Vector3(0, 0.09, 0.42), 0.36, INK, 18)
	kit.tube(Vector3(0, 0.09, 0.42), Vector3(0, 1.0, 0.42), 0.045, STEEL, 10)
	# The torso form, then the vest over it.
	kit.box(chest, Vector3(0.42, 0.62, 0.2), CREAM.darkened(0.2), Basis.IDENTITY, 0.08)
	kit.tube(chest + Vector3(0, 0.3, 0), chest + Vector3(0, 0.42, 0), 0.075, CREAM.darkened(0.2), 12)
	kit.box(chest + Vector3(0, -0.05, 0), Vector3(0.54, 0.5, 0.32), NAVY, Basis.IDENTITY, 0.07)
	kit.box(chest + Vector3(0, 0.05, 0.17), Vector3(0.38, 0.32, 0.07), NAVY.lightened(0.16), Basis.IDENTITY, 0.03)
	kit.box(chest + Vector3(0, 0.13, 0.21), Vector3(0.26, 0.09, 0.02), GOLD, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(chest + Vector3(side * 0.17, 0.25, 0.02), Vector3(0.12, 0.16, 0.3), NAVY, Basis(Vector3.BACK, side * -0.2), 0.03)
		kit.box(chest + Vector3(side * 0.31, 0.2, 0), Vector3(0.14, 0.18, 0.26), NAVY.lightened(0.08), Basis(Vector3.BACK, side * -0.35), 0.05)
		kit.box(chest + Vector3(side * 0.275, -0.1, 0), Vector3(0.03, 0.12, 0.34), CORAL, Basis.IDENTITY, 0.0)
	for i in 3:
		kit.box(chest + Vector3(-0.16 + i * 0.16, -0.2, 0.2), Vector3(0.135, 0.19, 0.1), CORAL, Basis.IDENTITY, 0.025)
		kit.box(chest + Vector3(-0.16 + i * 0.16, -0.125, 0.215), Vector3(0.14, 0.06, 0.1), CORAL.darkened(0.2), Basis.IDENTITY, 0.0)
	# Spare plates lean on either side.
	for side: float in [-1.0, 1.0]:
		for i in 2:
			kit.box(Vector3(side * (0.5 + i * 0.045), 0.32, 0.36 + i * 0.05), Vector3(0.05, 0.4, 0.32), CREAM if i else GOLD, Basis(Vector3.BACK, side * 0.12), 0.012)
	_finish(kit, stand)
	_solid(stand, Vector3(0, 1.3, 0.28), Vector3(1.64, 2.6, 0.56))


func _words(stand: Node3D, text: String, at: Vector3, points: int, tint: Color, side := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var words := Label3D.new()
	words.text = text
	words.position = at
	words.font_size = points
	words.pixel_size = 0.0042
	words.modulate = tint
	words.outline_size = 0
	words.horizontal_alignment = side
	words.double_sided = false
	stand.add_child(words)


static var _glow: StandardMaterial3D

## Light from the header on the floor in front. Real lamps are limited to eight on each mesh,
## and the maps use most of those themselves.
func _pool(stand: Node3D) -> void:
	if _glow == null:
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color(1.0, 0.82, 0.5, 0.34), Color(1.0, 0.75, 0.4, 0.12), Color(1.0, 0.7, 0.35, 0.0)])
		fade.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		var spread := GradientTexture2D.new()
		spread.gradient = fade
		spread.fill = GradientTexture2D.FILL_RADIAL
		spread.fill_from = Vector2(0.5, 0.5)
		spread.fill_to = Vector2(1.0, 0.5)
		_glow = StandardMaterial3D.new()
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glow.albedo_texture = spread
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(3.0, 2.2)
	var pool := MeshInstance3D.new()
	pool.mesh = sheet
	pool.material_override = _glow
	pool.position = Vector3(0, 0.035, 1.15)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(pool)
