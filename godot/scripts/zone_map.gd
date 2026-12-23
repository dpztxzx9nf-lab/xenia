extends "res://scripts/zone_builder.gd"

## The first zone of the open world: a survivor camp and Main Street, in a basin ringed
## by hills. It lies on the planet's north pole, where straight up is +Y, so the built-up
## part can be level. The ground is at y = 0 here, and Main Street runs along X.

const RADIUS := 480.0
const GRID := 6.0
const LIFT := 0.3
const CAMP := Vector3(-96, 0, 6)
const CAMP_SIZE := 21.0
const SUPPLIES := CAMP + Vector3(-6.5, 0, -13.5)
const ARRIVALS: Array[Vector2] = [
	Vector2(3, 1), Vector2(1, 5), Vector2(3, -4), Vector2(-3, 4), Vector2(6, 4), Vector2(6, -2), Vector2(-4, 0), Vector2(0, -6),
]
## Where zombies gather: x, z, how far they spread, and how many.
const PACKS := [
	[14.0, 1.0, 7.0, 3], [44.0, -1.0, 8.0, 4], [74.0, 1.0, 8.0, 4], [104.0, 0.0, 9.0, 4],
	[29.0, -31.0, 6.0, 3], [67.0, 31.0, 6.0, 3], [-38.0, -34.0, 9.0, 3], [-30.0, 46.0, 10.0, 3],
	[24.0, 72.0, 12.0, 4], [50.0, -78.0, 12.0, 4], [142.0, 26.0, 12.0, 4], [128.0, -52.0, 11.0, 3],
	[-150.0, 58.0, 12.0, 3], [-128.0, -72.0, 12.0, 3],
]
const NAV := "res://mockup_assets/open_world/zone_nav.res"
const NAV_AREA := Rect2(-135, -62, 300, 124)

const BRICK := Color("A5684F")
const BRICK_DARK := Color("7C5145")
const STUCCO := Color("C7B79A")
const SAGE := Color("98A08C")
const TRIM := Color("CFC5B2")
const DARK := Color("191C1F")
const STEEL := Color("5C6163")
const TIMBER := Color("8A6E50")
const CEMENT := Color("A7A39A")
const PANE := Color("1C262B")

var nav_map := RID()
var ground_body: StaticBody3D
var _heights := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _rough := FastNoiseLite.new()


func _init() -> void:
	_rng.seed = 41
	_rough.seed = 5
	_rough.frequency = 0.012
	_rough.fractal_octaves = 4


func build() -> void:
	_terrain()
	_road()
	_street()
	_wrecks()
	_poles()
	_camp()
	_plants()
	finish()
	if ResourceLoader.exists(NAV):
		var region := NavigationRegion3D.new()
		region.navigation_mesh = load(NAV)
		add_child(region)
		nav_map = get_world_3d().navigation_map


func in_camp(spot: Vector3) -> bool:
	return Vector2(to_local(spot).x - CAMP.x, to_local(spot).z - CAMP.z).length() < CAMP_SIZE + 1.5


# Ground

func _between(spot: Vector2, a: Vector2, b: Vector2) -> float:
	return spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, a, b))


## Level around the camp and the street, then rolling grass, then a ring of hills.
func height_at(x: float, z: float) -> float:
	var spot := Vector2(x, z)
	var wild := smoothstep(44.0, 90.0, _between(spot, Vector2(-96, 4), Vector2(112, 0)))
	var out := spot.length()
	var angle_noise := _rough.get_noise_2d(x * 0.55 + 300.0, z * 0.55)
	var tall := 0.5 + 0.5 * _rough.get_noise_2d(x, z)
	var high := wild * tall * 2.2
	high += smoothstep(165.0, 300.0, out + angle_noise * 45.0) * (17.0 + 20.0 * angle_noise + 5.0 * _rough.get_noise_2d(x * 3.0, z * 3.0))
	return lerpf(high, -16.0, smoothstep(320.0, RADIUS, out))


## The drawn triangle under a spot, as a plane in the zone's space.
func ground_plane(x: float, z: float) -> Plane:
	var count := int(RADIUS * 2.0 / GRID) + 1
	var column := clampi(int((x + RADIUS) / GRID), 0, count - 2)
	var row := clampi(int((z + RADIUS) / GRID), 0, count - 2)
	var near := (x + RADIUS) / GRID - column + (z + RADIUS) / GRID - row < 1.0
	var corners: Array[Vector3] = []
	for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)] if near else [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
		var at := Vector2i(column, row) + step
		corners.append(Vector3(at.x * GRID - RADIUS, _heights[at.y * count + at.x], at.y * GRID - RADIUS))
	var under := Plane(corners[0], corners[1], corners[2])
	return under if under.normal.y > 0.0 else -under


func _terrain() -> void:
	var count := int(RADIUS * 2.0 / GRID) + 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in count:
		for i in count:
			var x := i * GRID - RADIUS
			var z := j * GRID - RADIUS
			var y := height_at(x, z)
			_heights.append(y)
			var slope := absf(height_at(x + 2.0, z) - y) + absf(height_at(x, z + 2.0) - y)
			var worn := _between(Vector2(x, z), Vector2(-96, 4), Vector2(112, 0))
			var grass := smoothstep(14.0, 34.0, worn + _rough.get_noise_2d(x * 4.0, z * 4.0) * 16.0) * (1.0 - smoothstep(0.55, 1.3, slope))
			tool.set_color(Color(grass, 0, 0))
			tool.set_uv(Vector2(x, z) / 5.0)
			tool.add_vertex(Vector3(x, y, z))
	for j in count - 1:
		for i in count - 1:
			if Vector2(i + 0.5, j + 0.5).distance_to(Vector2.ONE * (count - 1) * 0.5) * GRID > RADIUS:
				continue
			var a := j * count + i
			for step: int in [0, 1, count, count, 1, count + 1]:
				tool.add_index(a + step)
	tool.generate_normals()
	tool.generate_tangents()
	var mesh := tool.commit()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/zone_ground.gdshader")
	for kind: String in ["soil", "grass"]:
		for layer: String in ["albedo", "normal"]:
			paint.set_shader_parameter("%s_%s" % [kind, layer], load("%s%s_%s.webp" % [ART, kind, layer]))
	var ground := MeshInstance3D.new()
	ground.mesh = mesh
	ground.material_override = paint
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	ground_body = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	ground_body.add_child(shape)
	add_child(ground_body)


# Main Street

func _road() -> void:
	# The road is laid in short lengths, so patches and tone vary along it.
	for i in 26:
		var x := -70.0 + i * 8.0
		var tone := Color("6B6A69").darkened(_rng.randf() * 0.10)
		box("asphalt", Vector3(x, -0.04, 0), Vector3(8.02, 0.12, 9.4), tone, true)
		if i % 2 == 0 or _rng.randf() < 0.4:
			box("flat", Vector3(x + _rng.randf_range(-1, 1), 0.023, 0), Vector3(2.6, 0.006, 0.13), Color("9B8A52"))
	for i in 9:
		box("asphalt", Vector3(_rng.randf_range(-60, 120), 0.022, _rng.randf_range(-3, 3)), Vector3(_rng.randf_range(1.2, 3.4), 0.006, _rng.randf_range(1.0, 2.2)), Color("4A4A4B"))
	# A side street leads south between the shops.
	box("asphalt", Vector3(67, -0.045, 27.0), Vector3(7.0, 0.12, 45.0), Color("626160"), true)
	for side: float in [-1.0, 1.0]:
		var pieces := [[-26.0, 122.0]] if side < 0.0 else [[-26.0, 63.4], [70.6, 122.0]]
		for piece: Array in pieces:
			var x: float = piece[0]
			while x < piece[1] - 0.1:
				var length := minf(3.0, piece[1] - x)
				box("concrete", Vector3(x + length * 0.5, 0.0, side * 6.35), Vector3(length - 0.02, 0.18 - _rng.randf() * 0.015, 3.3), CEMENT.darkened(_rng.randf() * 0.12))
				x += length
			var middle: float = (piece[0] + piece[1]) * 0.5
			solid(Vector3(middle, -0.005, side * 6.35), Vector3(piece[1] - piece[0], 0.18, 3.3))
			box("concrete", Vector3(middle, 0.0, side * 4.62), Vector3(piece[1] - piece[0], 0.2, 0.2), CEMENT.lightened(0.05))


func _street() -> void:
	# North side, facing south. Then the south side, facing north.
	_block(-24.0, -8.0, 0.0, [
		{"wide": 13.0, "deep": 12.0, "floors": 2, "wall": "brick", "tint": BRICK, "shop": "HARDWARE", "open": true},
		{"wide": 10.0, "deep": 11.0, "floors": 3, "wall": "plaster", "tint": STUCCO, "shop": "PHARMACY"},
		{"wide": 14.0, "deep": 12.0, "floors": 2, "wall": "brick", "tint": BRICK_DARK, "shop": "DINER", "open": true},
		{"gap": 5.0},
		{"wide": 16.0, "deep": 13.0, "floors": 3, "wall": "brick", "tint": Color("9A7A60"), "shop": "HOTEL GRAND"},
		{"wide": 11.0, "deep": 11.0, "floors": 2, "wall": "plaster", "tint": SAGE, "shop": "BARBER"},
		{"gap": 4.0},
		{"wide": 15.0, "deep": 12.0, "floors": 2, "wall": "brick", "tint": BRICK, "shop": "GENERAL STORE", "open": true},
		{"gap": 9.0},
		{"wide": 11.0, "deep": 9.0, "floors": 2, "wall": "boards", "tint": Color("B9B3A4"), "house": true},
		{"gap": 9.0},
		{"wide": 10.0, "deep": 9.0, "floors": 1, "wall": "boards", "tint": Color("8C9BA0"), "house": true},
	])
	_block(-19.0, 8.0, 180.0, [
		{"wide": 15.0, "deep": 12.0, "floors": 2, "wall": "plaster", "tint": Color("B79E86"), "shop": "AUTO PARTS", "open": true},
		{"wide": 12.0, "deep": 12.0, "floors": 3, "wall": "brick", "tint": Color("8F5F50"), "shop": "FIRST BANK"},
		{"gap": 4.0},
		{"wide": 14.0, "deep": 11.0, "floors": 2, "wall": "brick", "tint": Color("A98465"), "shop": "LAUNDRY"},
		{"wide": 12.0, "deep": 12.0, "floors": 2, "wall": "plaster", "tint": Color("A8A79C"), "shop": "GROCER", "open": true},
		{"wide": 11.0, "deep": 11.0, "floors": 3, "wall": "brick", "tint": BRICK_DARK, "shop": "BOOKS"},
		{"gap": 16.0},
		{"wide": 14.0, "deep": 12.0, "floors": 2, "wall": "brick", "tint": Color("9A6A52"), "shop": "TAVERN", "open": true},
		{"gap": 8.0},
		{"wide": 11.0, "deep": 9.0, "floors": 2, "wall": "boards", "tint": Color("A89A80"), "house": true},
	])


func _block(from: float, front: float, yaw: float, row: Array) -> void:
	var x := from
	for item: Dictionary in row:
		var wide: float = item.get("wide", item.get("gap", 0.0))
		if item.has("wide"):
			var setback := 4.0 if item.has("house") else 0.0
			var spot := Vector3(x + wide * 0.5, 0, front + signf(front) * setback)
			within(spot, yaw, _house.bind(item) if item.has("house") else _shop.bind(item))
		x += wide


func _window(middle: Vector3, size: Vector2, sound := false) -> void:
	# The opening is 0.24 deep; the glass sits at its back.
	var trim := TRIM.darkened(0.12)
	var broken := not sound and _rng.randf() < 0.3
	box("flat" if broken else "glass", middle + Vector3(0, 0, -0.2), Vector3(size.x, size.y, 0.04), Color("0C0E10") if broken else PANE)
	for side: float in [-1.0, 1.0]:
		box("boards", middle + Vector3(side * (size.x * 0.5 - 0.04), 0, -0.12), Vector3(0.08, size.y, 0.12), trim)
		box("boards", middle + Vector3(0, side * (size.y * 0.5 - 0.04), -0.12), Vector3(size.x, 0.08, 0.12), trim)
	box("boards", middle + Vector3(0, 0.05, -0.13), Vector3(size.x, 0.06, 0.09), trim)
	if not broken:
		box("boards", middle + Vector3(0, 0, -0.14), Vector3(0.05, size.y, 0.07), trim)
	box("concrete", middle + Vector3(0, -size.y * 0.5 - 0.07, 0.05), Vector3(size.x + 0.24, 0.14, 0.26), CEMENT)
	if not sound and _rng.randf() < 0.28:
		for i in 3:
			turned("boards", middle + Vector3(0, (i - 1) * size.y * 0.29, 0.05), Vector3(size.x + 0.36, 0.2, 0.04), Vector3(0, 0, _rng.randf_range(-9, 9)), TIMBER.darkened(_rng.randf() * 0.3))


## Wall with a row of windows, `front` at z = 0 and 0.25 thick.
func _wall_row(kind: String, tint: Color, wide: float, foot: float, tall: float, sill: float, glass: Vector2) -> void:
	var bays := maxi(1, roundi(wide / 2.7))
	var bay := wide / bays
	box(kind, Vector3(0, foot + sill * 0.5, -0.125), Vector3(wide, sill, 0.25), tint)
	var over := tall - sill - glass.y
	box(kind, Vector3(0, foot + tall - over * 0.5, -0.125), Vector3(wide, over, 0.25), tint)
	for i in bays + 1:
		var thick := (bay - glass.x) * (0.5 if i in [0, bays] else 1.0)
		var x := -wide * 0.5 + i * bay + (thick * 0.5 if i == 0 else (-thick * 0.5 if i == bays else 0.0))
		box(kind, Vector3(x, foot + sill + glass.y * 0.5, -0.125), Vector3(thick, glass.y, 0.25), tint)
	for i in bays:
		var x := -wide * 0.5 + (i + 0.5) * bay
		_window(Vector3(x, foot + sill + glass.y * 0.5, 0), glass)
		box("concrete", Vector3(x, foot + sill + glass.y + 0.11, 0.025), Vector3(glass.x + 0.3, 0.22, 0.07), TRIM.darkened(0.05))


func _shop(item: Dictionary) -> void:
	var wide: float = item["wide"]
	var deep: float = item["deep"]
	var floors: int = item["floors"]
	var kind: String = item["wall"]
	var tint: Color = item["tint"]
	var ground := 3.7
	var tall := ground + (floors - 1) * 3.1
	var paint: Color = [Color("33473F"), Color("4B2F2B"), Color("2D3B4C"), Color("51452F")][_rng.randi() % 4]
	var open: bool = item.get("open", false)
	# Upper floors are one closed block behind the front wall.
	var foot := ground if open else 0.0
	box(kind, Vector3(0, (foot + tall) * 0.5, -deep * 0.5 - 0.125), Vector3(wide, tall - foot, deep - 0.25), tint, true)
	for i in floors - 1:
		_wall_row(kind, tint, wide, ground + i * 3.1, 3.1, 0.8, Vector2(1.15, 1.65))
		# Back windows, seen from the yards.
		for back in 2:
			within(Vector3((back - 0.5) * wide * 0.5, ground + i * 3.1 + 1.6, -deep + 0.06), 180.0, _window.bind(Vector3(0, 0, 0.27), Vector2(1.1, 1.5)))
	solid(Vector3(0, (ground + tall) * 0.5, -0.125), Vector3(wide, tall - ground, 0.25))
	# Cornice, parapet and roof.
	box("concrete", Vector3(0, tall + 0.12, 0.1), Vector3(wide + 0.1, 0.24, 0.5), TRIM)
	box(kind, Vector3(0, tall + 0.55, -0.15), Vector3(wide, 0.7, 0.3), tint)
	box("concrete", Vector3(0, tall + 0.95, -0.12), Vector3(wide + 0.08, 0.12, 0.44), TRIM)
	for side: float in [-1.0, 1.0]:
		box(kind, Vector3(side * (wide * 0.5 - 0.12), tall + 0.3, -deep * 0.5), Vector3(0.24, 0.6, deep), tint)
	box("asphalt", Vector3(0, tall + 0.03, -deep * 0.5), Vector3(wide - 0.4, 0.06, deep - 0.4), Color("55534F"))
	box("sheet", Vector3(wide * 0.2, tall + 0.6, -deep * 0.55), Vector3(1.8, 1.2, 1.3), Color("9DA09D"))
	rod("sheet", Vector3(-wide * 0.3, tall, -deep * 0.7), Vector3(-wide * 0.3, tall + 1.5, -deep * 0.7), 0.16, 0.16, STEEL)
	rod("metal", Vector3(wide * 0.5 - 0.14, 0.1, 0.09), Vector3(wide * 0.5 - 0.14, tall, 0.09), 0.055, 0.055, STEEL.darkened(0.1), 6)
	_shop_front(wide, ground, paint, open)
	# The name board, lit by the sky only.
	box("boards", Vector3(0, ground - 0.42, 0.06), Vector3(wide - 0.5, 0.72, 0.12), paint)
	box("boards", Vector3(0, ground - 0.02, 0.1), Vector3(wide - 0.4, 0.09, 0.22), paint.lightened(0.12))
	words(item["shop"], Vector3(0, ground - 0.43, 0.125), 0.5, Color("D9CDB0"))
	if _rng.randf() < 0.55:
		_awning(wide - 1.4, ground - 0.85, paint.lightened(0.18))
	if open:
		_shop_inside(wide, deep, ground, kind, tint, item["shop"])


func _shop_front(wide: float, ground: float, paint: Color, open: bool) -> void:
	var door := 1.7
	var high := ground - 0.8
	var side_wide := (wide - door) * 0.5
	for side: float in [-1.0, 1.0]:
		var x := side * (door + side_wide) * 0.5
		box("boards", Vector3(x, 0.36, -0.12), Vector3(side_wide, 0.72, 0.26), paint)
		box("boards", Vector3(side * (wide * 0.5 - 0.2), ground * 0.5, -0.1), Vector3(0.4, ground, 0.32), paint.darkened(0.1))
		box("boards", Vector3(side * (door * 0.5 + 0.08), high * 0.5, -0.1), Vector3(0.16, high, 0.24), paint)
		box("boards", Vector3(x, (0.72 + high) * 0.5, -0.12), Vector3(0.09, high - 0.72, 0.12), paint)
		if open:
			solid(Vector3(x, 0.36, -0.12), Vector3(side_wide, 0.72, 0.26))
			solid(Vector3(side * (wide * 0.5 - 0.2), ground * 0.5, -0.1), Vector3(0.4, ground, 0.32))
			# What is left of the display windows.
			for i in 5:
				var chip := _rng.randf_range(0.12, 0.5)
				var where := x + _rng.randf_range(-0.45, 0.45) * (side_wide - 0.8)
				taper("glass", Vector3(where, 0.72, -0.12), Vector2(chip, 0.012), Vector2(chip * 0.15, 0.01), chip * 0.6, Color("2A3639"), Vector2(_rng.randf_range(-0.4, 0.4) * chip, 0))
		else:
			var panes := Vector3(x, (0.72 + high) * 0.5, -0.2)
			box("glass", panes, Vector3(side_wide - 0.3, high - 0.72, 0.03), PANE)
			if _rng.randf() < 0.6:
				for i in 4:
					turned("boards", panes + Vector3(0, (i - 1.5) * 0.5, 0.26), Vector3(side_wide - 0.1, 0.26, 0.04), Vector3(0, 0, _rng.randf_range(-3, 3)), TIMBER.darkened(_rng.randf() * 0.25))
	box("boards", Vector3(0, high + 0.4, -0.12), Vector3(wide, 0.8, 0.24), paint.darkened(0.15))
	if open:
		solid(Vector3(0, high + 0.4, -0.12), Vector3(wide, 0.8, 0.24))
		# The door hangs open, inside.
		turned("boards", Vector3(-door * 0.5 + 0.06, 1.2, -0.65), Vector3(0.05, 2.2, 0.85), Vector3(0, 12, 0), paint.lightened(0.08))
	else:
		box("boards", Vector3(0, high * 0.5, -0.22), Vector3(door, high, 0.06), paint.lightened(0.06))
		box("glass", Vector3(0, high * 0.62, -0.18), Vector3(door - 0.5, high * 0.42, 0.03), PANE)
		solid(Vector3(0, ground * 0.5, -0.125), Vector3(wide, ground, 0.25))


func _awning(wide: float, high: float, tint: Color) -> void:
	turned("canvas", Vector3(0, high, 0.72), Vector3(wide, 0.03, 1.45), Vector3(22, 0, 0), tint)
	for i in 7:
		if _rng.randf() < 0.8:
			box("canvas", Vector3((float(i) - 3.0) / 7.0 * wide, high - 0.4, 1.39), Vector3(wide / 7.0 - 0.03, 0.26, 0.02), tint.darkened(0.12))
	for side: float in [-1.0, 1.0]:
		rod("metal", Vector3(side * wide * 0.48, high - 0.27, 1.36), Vector3(side * wide * 0.48, high - 0.4, 0.05), 0.02, 0.02, STEEL, 5)


func _shop_inside(wide: float, deep: float, ground: float, kind: String, tint: Color, trade: String) -> void:
	var inner := Color("B3A78F") if _rng.randf() < 0.5 else Color("8FA099")
	box("concrete", Vector3(0, 0.045, -deep * 0.5), Vector3(wide - 0.1, 0.1, deep - 0.1), Color("77716A"), true)
	box("plaster", Vector3(0, ground - 0.06, -deep * 0.5), Vector3(wide - 0.3, 0.1, deep - 0.3), Color("8D877B"))
	for side: float in [-1.0, 1.0]:
		var x := side * (wide * 0.5 - 0.15)
		box(kind, Vector3(x + side * 0.05, ground * 0.5, -deep * 0.5), Vector3(0.2, ground, deep), tint, true)
		box("plaster", Vector3(x - side * 0.08, ground * 0.5, -deep * 0.5), Vector3(0.06, ground, deep - 0.3), inner)
	# The back wall has a doorway to the yard, so every open shop can be run through.
	var gap := 1.6
	var gap_x := wide * 0.24
	for piece: Array in [[-wide * 0.5, gap_x - gap * 0.5], [gap_x + gap * 0.5, wide * 0.5]]:
		var length: float = piece[1] - piece[0]
		var x: float = piece[0] + length * 0.5
		box(kind, Vector3(x, ground * 0.5, -deep + 0.1), Vector3(length, ground, 0.2), tint, true)
		box("plaster", Vector3(x, ground * 0.5, -deep + 0.23), Vector3(length, ground, 0.06), inner)
	box(kind, Vector3(gap_x, ground - 0.65, -deep + 0.12), Vector3(gap, 1.3, 0.24), tint, true)
	# Counter on the left, shelves on the right and along the back.
	box("boards", Vector3(-wide * 0.27, 0.62, -deep * 0.52), Vector3(0.75, 1.05, deep * 0.36), TIMBER.darkened(0.2), true)
	box("boards", Vector3(-wide * 0.27, 1.18, -deep * 0.52), Vector3(0.9, 0.07, deep * 0.36 + 0.15), TIMBER)
	if trade in ["DINER", "TAVERN"]:
		for i in 4:
			rod("metal", Vector3(-wide * 0.27 + 0.95, 0.1, -deep * (0.38 + i * 0.09)), Vector3(-wide * 0.27 + 0.95, 0.8, -deep * (0.38 + i * 0.09)), 0.04, 0.04, STEEL, 6)
			rod("canvas", Vector3(-wide * 0.27 + 0.95, 0.78, -deep * (0.38 + i * 0.09)), Vector3(-wide * 0.27 + 0.95, 0.88, -deep * (0.38 + i * 0.09)), 0.19, 0.19, Color("6E2B26"), 10)
		for i in 2:
			var spot := Vector3(wide * 0.26, 0, -deep * (0.3 + i * 0.3))
			box("boards", spot + Vector3(0, 0.82, 0), Vector3(1.5, 0.06, 0.8), TIMBER, false)
			solid(spot + Vector3(0, 0.45, 0), Vector3(1.4, 0.8, 0.7))
			rod("metal", spot + Vector3(0, 0.09, 0), spot + Vector3(0, 0.8, 0), 0.06, 0.06, STEEL, 6)
			for side: float in [-1.0, 1.0]:
				box("canvas", spot + Vector3(0, 0.36, side * 0.78), Vector3(1.4, 0.5, 0.5), Color("6E2B26"))
				box("canvas", spot + Vector3(0, 0.75, side * 1.0), Vector3(1.4, 0.8, 0.12), Color("6E2B26").darkened(0.12))
	else:
		_shelf(Vector3(wide * 0.14, 0.1, -deep * 0.42), deep * 0.42, 90.0)
		_shelf(Vector3(wide * 0.36, 0.1, -deep * 0.42), deep * 0.42, 90.0)
	_shelf(Vector3(-wide * 0.2, 0.1, -deep + 0.6), wide * 0.42, 0.0)
	for i in 14:
		turned("canvas" if i % 2 else "flat", Vector3(_rng.randf_range(-0.42, 0.42) * wide, 0.115, -_rng.randf_range(0.08, 0.9) * deep), Vector3(_rng.randf_range(0.1, 0.4), 0.02, _rng.randf_range(0.1, 0.32)), Vector3(0, _rng.randf() * 180.0, 0), Color("A89F8C").darkened(_rng.randf() * 0.5))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("FFD2A0")
	lamp.light_energy = 0.75
	lamp.omni_range = maxf(wide, deep) * 0.75
	lamp.position = at * Vector3(0, ground - 0.7, -deep * 0.45)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 45.0
	lamp.distance_fade_length = 12.0
	add_child(lamp)


func _shelf(spot: Vector3, length: float, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		solid(Vector3(0, 0.95, 0), Vector3(length, 1.9, 0.5))
		box("metal", Vector3(0, 0.95, 0), Vector3(length, 1.9, 0.04), Color("8E8F88"))
		for level in 4:
			box("metal", Vector3(0, 0.12 + level * 0.52, 0), Vector3(length, 0.04, 0.5), Color("A3A49C"))
			for side: float in [-1.0, 1.0]:
				var x := -length * 0.5 + 0.2
				while x < length * 0.5 - 0.2:
					var wide := _rng.randf_range(0.1, 0.26)
					# Most of it was taken long ago.
					if _rng.randf() < 0.3:
						var tall := _rng.randf_range(0.14, 0.3)
						box("flat", Vector3(x, 0.14 + level * 0.52 + tall * 0.5, side * 0.14), Vector3(wide * 0.9, tall, 0.17), Color.from_hsv(_rng.randf_range(0.0, 0.13) if _rng.randf() < 0.8 else 0.55, _rng.randf_range(0.15, 0.5), _rng.randf_range(0.2, 0.55)))
					x += wide
	)


func _house(item: Dictionary) -> void:
	var wide: float = item["wide"]
	var deep: float = item["deep"]
	var tint: Color = item["tint"]
	var tall: float = 0.5 + item["floors"] * 2.9
	box("concrete", Vector3(0, 0.25, -deep * 0.5), Vector3(wide + 0.1, 0.5, deep + 0.1), CEMENT.darkened(0.15))
	box("boards", Vector3(0, (0.5 + tall) * 0.5, -deep * 0.5 - 0.125), Vector3(wide, tall - 0.5, deep - 0.25), tint)
	solid(Vector3(0, tall * 0.5, -deep * 0.5), Vector3(wide, tall, deep))
	for i in int(item["floors"]):
		_wall_row("boards", tint, wide, 0.5 + i * 2.9, 2.9, 0.85, Vector2(1.05, 1.45))
	# Door, steps and porch.
	box("boards", Vector3(0, 1.6, 0.03), Vector3(1.3, 2.3, 0.12), TRIM)
	box("boards", Vector3(0, 1.55, 0.1), Vector3(1.0, 2.1, 0.06), Color("5A3A33"))
	box("boards", Vector3(0, 0.42, 1.1), Vector3(wide * 0.8, 0.12, 2.2), TIMBER.darkened(0.15))
	solid(Vector3(0, 0.24, 1.1), Vector3(wide * 0.8, 0.48, 2.2))
	for i in 3:
		box("boards", Vector3(0, 0.36 - i * 0.12, 2.35 + i * 0.3), Vector3(1.8, 0.08, 0.32), TIMBER)
	for i in 4:
		box("boards", Vector3((i - 1.5) * wide * 0.25, 1.65, 2.05), Vector3(0.14, 2.4, 0.14), TRIM)
	turned("sheet", Vector3(0, 3.0, 1.15), Vector3(wide * 0.86, 0.06, 2.6), Vector3(10, 0, 0), Color("6F5F55"))
	# A gable roof.
	var peak := 2.6
	for side: float in [-1.0, 1.0]:
		var slope := Vector2(deep * 0.5 + 0.5, peak)
		turned("boards", Vector3(0, tall + peak * 0.5 - 0.15, -deep * 0.5 + side * slope.x * 0.5), Vector3(wide + 0.7, 0.12, slope.length()), Vector3(side * rad_to_deg(atan2(slope.y, slope.x)), 0, 0), Color("4B4540"))
	for side: float in [-1.0, 1.0]:
		var x := side * (wide * 0.5 - 0.02)
		var a := Vector3(x, tall, -deep + 0.05)
		var b := Vector3(x, tall, -0.05)
		var top := Vector3(x, tall + peak - 0.25, -deep * 0.5)
		if side > 0.0:
			quad("boards", b, a, top, top, tint)
		else:
			quad("boards", a, b, top, top, tint)
	box("brick", Vector3(wide * 0.28, tall + peak * 0.7, -deep * 0.7), Vector3(0.8, peak * 1.4, 0.7), BRICK_DARK)


# Street furniture

func _wrecks() -> void:
	_car(Vector3(-6, 0.02, 2.6), 8.0, Color("6C7F86"))
	_car(Vector3(20, 0.02, -2.7), 176.0, Color("8B3A31"))
	_car(Vector3(37, 0.02, 1.4), 58.0, Color("B9B4A6"))
	_car(Vector3(58, 0.02, -2.9), 184.0, Color("2B2724"), true)
	_car(Vector3(84, 0.02, 2.9), -6.0, Color("51604C"))
	_car(Vector3(112, 0.02, -1.6), 140.0, Color("36495C"))
	_car(Vector3(68, 0.02, 34), 98.0, Color("7B6B4E"))
	_bus(Vector3(92, 0.02, -1.0), 63.0)
	for spot: Array in [[24, 0.4, 0], [26.2, 1.4, 12], [49, -3.2, 80], [51, -1.0, 96], [-22, 2.2, 90], [-22, -1.4, 84]]:
		_barrier(Vector3(spot[0], 0, spot[1]), spot[2])
	for spot: Array in [[16.5, -18.5, 90.0], [20.0, 19.5, 0.0], [51.5, -20.0, 90.0], [71.8, 16.0, 90.0]]:
		_dumpster(Vector3(spot[0], 0, spot[1]), spot[2])
	for i in 26:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		_rubbish(Vector3(_rng.randf_range(-24, 118), 0.09, side * _rng.randf_range(5.6, 7.4)))
	_rubble(Vector3(33, 0.02, -10.5), 2.4)
	_rubble(Vector3(12.5, 0.02, 12.5), 1.8)


func _wheel(spot: Vector3, flat := false) -> void:
	var out := Vector3(0, 0, signf(spot.z))
	var low := 0.05 if flat else 0.0
	rod("flat", spot - out * 0.11 - Vector3(0, low, 0), spot + out * 0.11 - Vector3(0, low, 0), 0.33, 0.33, Color("1B1A19"), 14)
	rod("metal", spot + out * 0.1 - Vector3(0, low, 0), spot + out * 0.125 - Vector3(0, low, 0), 0.19, 0.17, Color("8A8881"), 10)


func _car(spot: Vector3, yaw: float, tint: Color, burnt := false) -> void:
	within(spot, yaw, func() -> void:
		var kind := "sheet" if burnt else "metal"
		# Body: sills, a wider belt, bonnet and boot that fall away at the ends.
		taper(kind, Vector3(0, 0.24, 0), Vector2(4.05, 1.62), Vector2(4.4, 1.76), 0.3, tint)
		taper(kind, Vector3(0, 0.54, 0), Vector2(4.4, 1.76), Vector2(4.2, 1.6), 0.3, tint)
		taper(kind, Vector3(1.35, 0.84, 0), Vector2(1.5, 1.58), Vector2(1.36, 1.42), 0.07, tint)
		taper(kind, Vector3(-1.75, 0.84, 0), Vector2(0.72, 1.58), Vector2(0.62, 1.42), 0.08, tint)
		# Cabin: dark glass, then the roof and pillars around it.
		taper("flat" if burnt else "glass", Vector3(-0.38, 0.84, 0), Vector2(2.3, 1.5), Vector2(1.36, 1.2), 0.5, Color("0E1113") if burnt else PANE, Vector2(-0.1, 0))
		taper(kind, Vector3(-0.48, 1.33, 0), Vector2(1.42, 1.24), Vector2(1.24, 1.06), 0.08, tint)
		for side: float in [-1.0, 1.0]:
			rod(kind, Vector3(0.78, 0.84, side * 0.74), Vector3(0.21, 1.35, side * 0.6), 0.045, 0.04, tint, 5)
			rod(kind, Vector3(-1.54, 0.84, side * 0.74), Vector3(-1.16, 1.35, side * 0.6), 0.07, 0.05, tint, 5)
			rod(kind, Vector3(-0.42, 0.84, side * 0.76), Vector3(-0.42, 1.35, side * 0.61), 0.04, 0.035, tint, 5)
			for x: float in [1.38, -1.36]:
				rod("flat", Vector3(x, 0.37, side * 0.62), Vector3(x, 0.37, side * 0.865), 0.41, 0.41, Color("0D0D0D"), 14)
				_wheel(Vector3(x, 0.33, side * 0.79), _rng.randf() < 0.5)
			box("flat", Vector3(2.17, 0.66, side * 0.6), Vector3(0.08, 0.14, 0.34), Color("C9C6B8") if not burnt else Color("1A1A1A"))
			box("flat", Vector3(-2.17, 0.68, side * 0.62), Vector3(0.07, 0.13, 0.3), Color("6B1C18"))
			box("flat", Vector3(-0.4, 0.62, side * 0.872), Vector3(0.012, 0.5, 0.012), Color("151515"))
			box(kind, Vector3(0.62, 0.92, side * 0.88), Vector3(0.12, 0.12, 0.2), tint.darkened(0.2))
		for end: float in [-1.0, 1.0]:
			box("metal", Vector3(end * 2.2, 0.42, 0), Vector3(0.14, 0.18, 1.66), Color("4E4F4E"))
		box("flat", Vector3(2.2, 0.62, 0), Vector3(0.05, 0.16, 0.8), Color("141414"))
		solid(Vector3(0, 0.5, 0), Vector3(4.4, 0.9, 1.76))
		solid(Vector3(-0.45, 1.15, 0), Vector3(1.7, 0.5, 1.35))
	)


func _bus(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var tint := Color("B28A34")
		box("metal", Vector3(0, 0.95, 0), Vector3(9.6, 1.1, 2.4), tint)
		box("glass", Vector3(-0.1, 1.95, 0), Vector3(9.2, 0.95, 2.3), PANE)
		taper("metal", Vector3(0, 2.4, 0), Vector2(9.6, 2.42), Vector2(9.3, 2.0), 0.32, tint.lightened(0.05))
		taper("metal", Vector3(5.4, 0.42, 0), Vector2(1.5, 2.1), Vector2(1.3, 1.9), 1.0, tint)
		for i in 10:
			for side: float in [-1.0, 1.0]:
				box("metal", Vector3(-4.6 + i * 1.02, 1.95, side * 1.17), Vector3(0.13, 0.95, 0.06), tint)
		for side: float in [-1.0, 1.0]:
			for y: float in [0.72, 1.12]:
				box("flat", Vector3(0, y, side * 1.215), Vector3(9.4, 0.07, 0.02), Color("171614"))
			for x: float in [-2.9, 4.9]:
				rod("flat", Vector3(x, 0.5, side * 0.9), Vector3(x, 0.5, side * 1.225), 0.56, 0.56, Color("0D0D0D"), 14)
				rod("flat", Vector3(x, 0.46, side * 0.95), Vector3(x, 0.46, side * 1.24), 0.46, 0.46, Color("1B1A19"), 14)
				rod("metal", Vector3(x, 0.46, side * 1.23), Vector3(x, 0.46, side * 1.26), 0.24, 0.22, Color("8A7F6A"), 10)
			box("flat", Vector3(6.1, 0.95, side * 0.75), Vector3(0.06, 0.2, 0.28), Color("C9C6B8"))
		box("metal", Vector3(6.2, 0.55, 0), Vector3(0.16, 0.24, 2.3), Color("222222"))
		solid(Vector3(0, 1.4, 0), Vector3(9.6, 2.7, 2.4))
		solid(Vector3(5.4, 0.8, 0), Vector3(1.6, 1.3, 2.1))
	)


func _barrier(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var tint := CEMENT.darkened(_rng.randf() * 0.12)
		taper("concrete", Vector3.ZERO, Vector2(0.62, 2.6), Vector2(0.58, 2.6), 0.12, tint)
		taper("concrete", Vector3(0, 0.12, 0), Vector2(0.58, 2.6), Vector2(0.28, 2.58), 0.22, tint)
		taper("concrete", Vector3(0, 0.34, 0), Vector2(0.28, 2.58), Vector2(0.18, 2.56), 0.52, tint)
		solid(Vector3(0, 0.43, 0), Vector3(0.42, 0.86, 2.6))
	)


func _dumpster(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var tint := Color("3F5547")
		taper("metal", Vector3(0, 0.12, 0), Vector2(1.9, 0.95), Vector2(2.0, 1.2), 1.0, tint)
		turned("metal", Vector3(0, 1.2, -0.02), Vector3(2.04, 0.06, 1.26), Vector3(5, 0, 0), tint.darkened(0.3))
		for i in 4:
			box("metal", Vector3(-0.75 + i * 0.5, 0.65, 0.55), Vector3(0.07, 0.9, 0.12), tint.darkened(0.15))
		solid(Vector3(0, 0.62, 0), Vector3(2.0, 1.24, 1.2))
	)


func _rubbish(spot: Vector3) -> void:
	for i in _rng.randi_range(1, 3):
		var where := spot + Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.4, 0.4))
		if _rng.randf() < 0.5:
			taper("canvas", where, Vector2(0.52, 0.46), Vector2(0.2, 0.18), 0.44, Color("23262A"), Vector2(0.05, 0.03))
		else:
			turned("boards", where + Vector3(0, 0.17, 0), Vector3(0.45, 0.34, 0.36), Vector3(0, _rng.randf() * 90.0, 0), Color("9B7C55").darkened(_rng.randf() * 0.2))


func _rubble(spot: Vector3, spread: float) -> void:
	for i in 34:
		var out := sqrt(_rng.randf()) * spread
		var turn := _rng.randf() * TAU
		var size := _rng.randf_range(0.12, 0.42)
		turned("brick" if i % 3 else "concrete", spot + Vector3(cos(turn) * out, size * 0.3 + (spread - out) * 0.22, sin(turn) * out), Vector3(size * 1.5, size * 0.7, size), Vector3(_rng.randf_range(-35, 35), _rng.randf() * 180.0, _rng.randf_range(-35, 35)), BRICK if i % 3 else CEMENT)


func _poles() -> void:
	var tops: Array[Vector3] = []
	for i in 8:
		var x := -62.0 + i * 25.0
		var foot := Vector3(x, 0, -8.6 if x < -26.0 else -5.0)
		var lean := Vector3(_rng.randf_range(-0.25, 0.25), 0, _rng.randf_range(-0.15, 0.15))
		rod("boards", foot, foot + lean + Vector3(0, 8.6, 0), 0.15, 0.11, TIMBER.darkened(0.35), 8)
		box("boards", foot + lean * 0.95 + Vector3(0, 8.0, 0), Vector3(0.12, 0.14, 2.1), TIMBER.darkened(0.3))
		solid(foot + Vector3(0, 2, 0), Vector3(0.28, 4, 0.28))
		tops.append(foot + lean * 0.95 + Vector3(0, 8.12, 0))
	for i in tops.size() - 1:
		for wire: float in [-0.9, 0.0, 0.9]:
			if i == 4 and wire > 0.5:
				continue
			var before := tops[i] + Vector3(0, 0, wire)
			for step in 8:
				var t := (step + 1) / 8.0
				var next := tops[i].lerp(tops[i + 1], t) + Vector3(0, -4.0 * t * (1.0 - t) * 0.85, wire)
				rod("flat", before, next, 0.014, 0.014, Color("17181A"), 4)
				before = next
	for i in 5:
		var x := -12.0 + i * 30.0
		var foot := Vector3(x, 0.09, 5.1)
		rod("metal", foot, foot + Vector3(0, 0.5, 0), 0.13, 0.1, STEEL.darkened(0.25), 8)
		rod("metal", foot, foot + Vector3(0, 5.6, 0), 0.07, 0.05, STEEL.darkened(0.2), 8)
		rod("metal", foot + Vector3(0, 5.55, 0), foot + Vector3(0, 5.85, -1.5), 0.04, 0.035, STEEL.darkened(0.2), 6)
		box("metal", foot + Vector3(0, 5.85, -1.75), Vector3(0.28, 0.12, 0.65), STEEL.darkened(0.1))
		solid(foot + Vector3(0, 1.5, 0), Vector3(0.2, 3, 0.2))
		if i in [1, 3]:
			box("glow", foot + Vector3(0, 5.785, -1.75), Vector3(0.2, 0.02, 0.5), Color("FFE2AE"))
			_lamp(foot + Vector3(0, 5.5, -1.8), Color("FFC98A"), 2.2, 13.0)


func _lamp(spot: Vector3, tint: Color, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.position = at * spot
	add_child(lamp)
	return lamp


# Camp

func _camp() -> void:
	within(CAMP, 0.0, func() -> void:
		# A wall of scrap sheets on posts, open towards the street.
		var parts := 30
		for i in parts:
			var turn := TAU * (i + 0.5) / parts
			if cos(turn) > 0.965:
				continue
			var spot := Vector3(cos(turn), 0, sin(turn)) * CAMP_SIZE
			within(spot, 90.0 - rad_to_deg(turn), _camp_wall.bind(i))
		for side: float in [-1.0, 1.0]:
			_sandbags(Vector3(CAMP_SIZE + 0.4, 0, side * 6.6), 90.0, 3.4)
			_sandbags(Vector3(CAMP_SIZE + 5.0, 0, side * 5.0), 90.0, 3.0)
			box("boards", Vector3(CAMP_SIZE - 0.6, 2.3, side * 4.75), Vector3(0.3, 4.6, 0.3), TIMBER.darkened(0.3), true)
		box("boards", Vector3(CAMP_SIZE - 0.6, 4.4, 0), Vector3(0.24, 0.3, 9.8), TIMBER.darkened(0.3))
		box("sheet", Vector3(CAMP_SIZE - 0.45, 3.75, 0), Vector3(0.05, 0.95, 5.0), Color("7F8A84"))
		words("SURVIVOR CAMP", Vector3(CAMP_SIZE - 0.41, 3.75, 0), 0.5, Color("E4DCC6"), 90.0)
		words("STAY QUIET.  STAY TOGETHER.", Vector3(CAMP_SIZE - 0.49, 3.75, 0), 0.3, Color("E4DCC6"), -90.0)
		_tent(Vector3(-11, 0, 6), 62.0)
		_tent(Vector3(-4, 0, 13), 12.0)
		_tent(Vector3(8, 0, 13.4), -22.0)
		_supply()
		_fire(Vector3(-2.5, 0, 0.5))
		_tower(Vector3(12.0, 0, -12.5))
		_generator(Vector3(4.0, 0, -15.5))
		_car(Vector3(-13.5, 0, -6.5), 74.0, Color("5E6247"))
		for spot: Vector3 in [Vector3(-13.5, 0, 0.5), Vector3(1.5, 0, 16.8), Vector3(14.5, 0, 9.5)]:
			_crates(spot)
	)


func _camp_wall(index: int) -> void:
	var wide := TAU * CAMP_SIZE / 30.0 + 0.12
	var tall := 2.7 + 0.35 * sin(index * 2.4)
	for side: float in [-0.5, 0.5]:
		box("boards", Vector3(side * wide * 0.96, tall * 0.5 + 0.1, 0.12), Vector3(0.14, tall + 0.4, 0.14), TIMBER.darkened(0.35))
	for y: float in [0.7, 2.0]:
		box("boards", Vector3(0, y, 0.1), Vector3(wide, 0.12, 0.08), TIMBER.darkened(0.2))
	if index % 5 == 3:
		for i in 9:
			var tone := TIMBER.darkened(_rng.randf() * 0.3)
			box("boards", Vector3((i - 4) * wide / 9.0, tall * 0.5 + _rng.randf_range(-0.1, 0.1), 0), Vector3(wide / 9.0 - 0.02, tall, 0.05), tone)
	else:
		var tint: Color = [Color("8B8F8C"), Color("7C6A5D"), Color("6F7F83"), Color("8F8570")][index % 4]
		turned("sheet", Vector3(-wide * 0.24, tall * 0.5, 0), Vector3(wide * 0.56, tall, 0.04), Vector3(0, 0, _rng.randf_range(-1.5, 1.5)), tint)
		turned("sheet", Vector3(wide * 0.24, tall * 0.5 - 0.08, 0.05), Vector3(wide * 0.56, tall - 0.12, 0.04), Vector3(0, 0, _rng.randf_range(-1.5, 1.5)), tint.darkened(0.12))
	solid(Vector3(0, 2.0, 0), Vector3(wide, 4.0, 0.3))


func _sandbags(spot: Vector3, yaw: float, length: float) -> void:
	within(spot, yaw, func() -> void:
		for row in 4:
			var count := int(length / 0.55)
			for i in count:
				var x := (i - (count - 1) * 0.5 + (0.5 if row % 2 else 0.0)) * 0.55
				var tone := Color("9A8A69").darkened(_rng.randf() * 0.18)
				taper("canvas", Vector3(x, row * 0.21, 0), Vector2(0.5, 0.34), Vector2(0.56, 0.4), 0.1, tone)
				taper("canvas", Vector3(x, row * 0.21 + 0.1, 0), Vector2(0.56, 0.4), Vector2(0.42, 0.28), 0.12, tone)
		solid(Vector3(0, 0.43, 0), Vector3(length, 0.86, 0.42))
	)


func _tent(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var tint := Color("6A6B4E").darkened(_rng.randf() * 0.1)
		var half := 2.0
		var long := 4.6
		var eave := 1.15
		var peak := 2.45
		for side: float in [-1.0, 1.0]:
			box("canvas", Vector3(side * half, eave * 0.5, 0), Vector3(0.04, eave, long), tint)
			solid(Vector3(side * half, 1.0, 0), Vector3(0.12, 2.0, long))
			var run := Vector2(half + 0.2, peak - eave)
			turned("canvas", Vector3(side * run.x * 0.5, eave + run.y * 0.5 - 0.02, 0), Vector3(run.length(), 0.04, long + 0.3), Vector3(0, 0, -side * rad_to_deg(atan2(run.y, run.x))), tint.lightened(0.05))
			for end: float in [-1.0, 1.0]:
				rod("flat", Vector3(side * half, eave, end * long * 0.45), Vector3(side * (half + 1.2), 0, end * long * 0.55), 0.012, 0.012, Color("B7AD94"), 4)
		# Closed at the back, tied open at the front.
		for face: float in [0.0, 1.0]:
			var a := Vector3(-half, 0, -long * 0.5)
			var b := Vector3(half, 0, -long * 0.5)
			var up := Vector3(0, eave, 0)
			var top := Vector3(0, peak, -long * 0.5)
			if face > 0.5:
				quad("canvas", a, b, b + up, a + up, tint.darkened(0.2))
				quad("canvas", a + up, b + up, top, top, tint.darkened(0.2))
			else:
				quad("canvas", b, a, a + up, b + up, tint)
				quad("canvas", b + up, a + up, top, top, tint)
		solid(Vector3(0, 1.0, -long * 0.5), Vector3(half * 2.0, 2.0, 0.12))
		rod("metal", Vector3(0, 0, long * 0.5), Vector3(0, peak, long * 0.5), 0.04, 0.04, STEEL, 6)
		for side: float in [-1.0, 1.0]:
			turned("canvas", Vector3(side * (half - 0.35), 0.95, long * 0.5), Vector3(0.7, 1.9, 0.04), Vector3(0, side * 24.0, 0), tint.darkened(0.08))
			box("metal", Vector3(side * 1.15, 0.34, -0.5), Vector3(0.75, 0.05, 1.95), STEEL)
			box("canvas", Vector3(side * 1.15, 0.42, -0.5), Vector3(0.7, 0.13, 1.9), Color("77705F") if side > 0.0 else Color("5D6A70"))
			box("canvas", Vector3(side * 1.15, 0.53, -1.2), Vector3(0.5, 0.12, 0.34), Color("B8B09C"))
	)


func _supply() -> void:
	within(SUPPLIES - CAMP, 0.0, func() -> void:
		# A tarp over a counter of ammunition.
		for x: float in [-2.2, 2.2]:
			for z: float in [-1.3, 1.4]:
				rod("boards", Vector3(x, 0, z), Vector3(x, 2.75 - z * 0.22, z), 0.06, 0.05, TIMBER.darkened(0.2), 6)
		turned("canvas", Vector3(0, 2.76, 0.05), Vector3(5.0, 0.04, 3.4), Vector3(-12.0 * -1.0, 0, 0), Color("4F6169"))
		box("boards", Vector3(0, 0.5, 0.4), Vector3(3.6, 1.0, 0.75), TIMBER.darkened(0.15), true)
		box("boards", Vector3(0, 1.03, 0.4), Vector3(3.8, 0.07, 0.95), TIMBER)
		for i in 6:
			box("metal", Vector3(-1.5 + i * 0.6, 1.17, 0.35 + 0.1 * (i % 2)), Vector3(0.3, 0.2, 0.17), Color("56603F").darkened(0.1 * (i % 3)))
		for i in 5:
			turned("boards", Vector3(-1.8 + i * 0.9, 0.3 + 0.55 * (i % 2), -0.9), Vector3(0.85, 0.5, 0.6), Vector3(0, _rng.randf_range(-8, 8), 0), Color("6E6B45").darkened(0.15 * (i % 2)))
		box("boards", Vector3(0, 0.6, 0.79), Vector3(1.7, 0.42, 0.03), Color("3A3D33"))
		words("AMMO", Vector3(0, 0.6, 0.81), 0.34, Color("E4DCC6"))
		_lamp(Vector3(0, 2.2, 0.6), Color("FFD9A0"), 1.2, 6.0)
	)


func _fire(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		for i in 11:
			var turn := TAU * i / 11.0
			turned("concrete", Vector3(cos(turn) * 0.62, 0.1, sin(turn) * 0.62), Vector3(0.3, 0.24, 0.24), Vector3(_rng.randf_range(-15, 15), _rng.randf() * 180.0, 10), Color("6F6A63").darkened(_rng.randf() * 0.3))
		for i in 5:
			var turn := TAU * i / 5.0
			rod("boards", Vector3(cos(turn) * 0.42, 0.06, sin(turn) * 0.42), Vector3(-cos(turn) * 0.06, 0.4, -sin(turn) * 0.06), 0.06, 0.05, Color("2C221C"), 6)
		for i in 3:
			var turn := TAU * (i + 0.2) / 3.0
			var middle := Vector3(cos(turn), 0, sin(turn)) * 2.1
			var side := Vector3(-sin(turn), 0, cos(turn)) * 0.95
			rod("boards", middle - side + Vector3(0, 0.24, 0), middle + side + Vector3(0, 0.24, 0), 0.24, 0.22, TIMBER.darkened(0.35), 9)
			solid(middle + Vector3(0, 0.22, 0), Vector3(0.7, 0.44, 0.7))
	)
	var flames := CPUParticles3D.new()
	flames.position = at * (spot + Vector3(0, 0.18, 0))
	flames.amount = 26
	flames.lifetime = 0.75
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.2
	flames.direction = Vector3.UP
	flames.spread = 12.0
	flames.gravity = Vector3(0, 1.4, 0)
	flames.initial_velocity_min = 0.5
	flames.initial_velocity_max = 1.1
	flames.scale_amount_min = 0.5
	flames.scale_amount_max = 1.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.7))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1, 0.0))
	flames.scale_amount_curve = shrink
	var heat := Gradient.new()
	heat.set_color(0, Color(1.0, 0.72, 0.30, 0.75))
	heat.set_color(1, Color(0.75, 0.14, 0.03, 0.0))
	flames.color_ramp = heat
	var puff := QuadMesh.new()
	puff.size = Vector2(0.42, 0.6)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.vertex_color_use_as_albedo = true
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.55)
	soft.fill_to = Vector2(0.5, 0.02)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color(1, 1, 1, 1))
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	paint.albedo_texture = soft
	puff.material = paint
	flames.mesh = puff
	add_child(flames)
	_lamp(spot + Vector3(0, 0.9, 0), Color("FF9A4A"), 2.4, 10.0)


func _tower(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		for x: float in [-1.3, 1.3]:
			for z: float in [-1.3, 1.3]:
				rod("boards", Vector3(x * 1.2, 0, z * 1.2), Vector3(x, 5.6, z), 0.12, 0.1, TIMBER.darkened(0.3), 7)
				solid(Vector3(x * 1.1, 2, z * 1.1), Vector3(0.3, 4, 0.3))
		for side: float in [-1.0, 1.0]:
			rod("boards", Vector3(-1.5, 0.5, side * 1.5), Vector3(1.3, 3.6, side * 1.35), 0.05, 0.05, TIMBER, 5)
			rod("boards", Vector3(side * 1.5, 0.5, 1.5), Vector3(side * 1.35, 3.6, -1.3), 0.05, 0.05, TIMBER, 5)
			box("boards", Vector3(0, 4.55, side * 1.4), Vector3(2.9, 0.8, 0.06), TIMBER.darkened(0.1))
			box("boards", Vector3(side * 1.4, 4.55, 0), Vector3(0.06, 0.8, 2.9), TIMBER.darkened(0.15))
		box("boards", Vector3(0, 4.0, 0), Vector3(3.1, 0.14, 3.1), TIMBER.darkened(0.2), true)
		turned("sheet", Vector3(0, 5.75, 0), Vector3(3.8, 0.05, 3.8), Vector3(7, 0, 0), Color("7A7F7A"))
	)


func _generator(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		box("metal", Vector3(0, 0.6, 0), Vector3(1.7, 0.9, 0.9), Color("8A6A2E"), true)
		box("flat", Vector3(0, 0.12, 0), Vector3(1.85, 0.1, 1.0), Color("1C1C1C"))
		for i in 6:
			box("flat", Vector3(-0.5 + i * 0.13, 0.62, 0.455), Vector3(0.05, 0.5, 0.01), Color("1B1B1B"))
		rod("metal", Vector3(0.6, 1.0, 0), Vector3(0.6, 1.5, 0), 0.05, 0.05, STEEL, 6)
		for i in 2:
			rod("metal", Vector3(2.0 + i * 0.75, 0, 0.1), Vector3(2.0 + i * 0.75, 0.86, 0.1), 0.29, 0.29, Color("6B2F27") if i else Color("3D5566"), 14)
			solid(Vector3(2.0 + i * 0.75, 0.43, 0.1), Vector3(0.55, 0.86, 0.55))
	)


func _crates(spot: Vector3) -> void:
	for i in 3:
		var where: Vector3 = spot + [Vector3(0, 0.42, 0), Vector3(0.98, 0.42, 0.12), Vector3(0.4, 1.2, 0.05)][i]
		turned("boards", where, Vector3(0.88, 0.8, 0.8), Vector3(0, _rng.randf_range(-12, 12), 0), TIMBER.darkened(0.08 * i), true)


# Plants

func _plants() -> void:
	var trees: Array[Transform3D] = []
	var tries := 0
	while trees.size() < 150 and tries < 3000:
		tries += 1
		var spot := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 330.0
		if _between(spot, Vector2(-96, 4), Vector2(112, 0)) < 36.0 or _rough.get_noise_2dv(spot * 1.8) < -0.05:
			continue
		trees.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.75, 1.35)), Vector3(spot.x, height_at(spot.x, spot.y) - 0.1, spot.y)))
	# In patches, so only the trees in view are drawn.
	var groves: Dictionary = {}
	for i in trees.size():
		var patch := [i % 3, floori(trees[i].origin.x / 130.0), floori(trees[i].origin.z / 130.0)]
		groves[patch] = groves.get(patch, []) + [trees[i]]
	var kinds: Array[Mesh] = [_tree(0), _tree(1), _tree(2)]
	for patch: Array in groves:
		_scatter(kinds[patch[0]], surface("boards"), groves[patch], 0.0, true)
	var trunks := StaticBody3D.new()
	add_child(trunks)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.24
	trunk.height = 5.0
	for where in trees:
		var shape := CollisionShape3D.new()
		shape.shape = trunk
		shape.position = where.origin + Vector3(0, 2.4, 0)
		trunks.add_child(shape)
	var blades := StandardMaterial3D.new()
	blades.albedo_texture = load(ART + "tuft_albedo.webp")
	blades.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	blades.alpha_scissor_threshold = 0.4
	blades.roughness = 1.0
	blades.albedo_color = Color("B9AE92")
	var patches: Dictionary = {}
	for i in 15000:
		var spot := Vector2(_rng.randf_range(-190, 190), _rng.randf_range(-150, 150))
		var worn := _between(spot, Vector2(-96, 4), Vector2(112, 0))
		if worn < (23.5 if spot.x < -72.0 else 21.0) or _rough.get_noise_2dv(spot * 5.0) < -0.18:
			continue
		var cell := Vector2i((spot / 40.0).floor())
		if not patches.has(cell):
			patches[cell] = []
		var size := _rng.randf_range(0.6, 1.25)
		patches[cell].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.7, 1.1), size)), Vector3(spot.x, height_at(spot.x, spot.y) - 0.04, spot.y)))
	var tuft := _tuft()
	for cell in patches:
		_scatter(tuft, blades, patches[cell], 95.0, false)


func _scatter(mesh: Mesh, paint: Material, places: Array, reach: float, shadows: bool) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	var middle := Vector3.ZERO
	for where: Transform3D in places:
		middle += where.origin / places.size()
	for i in places.size():
		many.set_instance_transform(i, Transform3D(places[i].basis, places[i].origin - middle))
	var field := MultiMeshInstance3D.new()
	field.multimesh = many
	field.position = middle
	field.material_override = paint
	field.visibility_range_end = reach
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)


static func _tuft() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 2:
		var side := Vector3.RIGHT.rotated(Vector3.UP, i * PI * 0.5) * 0.45
		var corners := [-side, side, side + Vector3.UP * 0.7, -side + Vector3.UP * 0.7]
		var spots := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for step: int in [0, 2, 1, 0, 3, 2, 0, 1, 2, 0, 2, 3]:
			# Both sides are drawn, and both are lit like the ground it grows from.
			tool.set_normal(Vector3.UP)
			tool.set_uv(spots[step])
			tool.add_vertex(corners[step])
	return tool.commit()


## A bare tree, grown branch by branch with the same tools as the street.
func _tree(kind: int) -> ArrayMesh:
	var grower := new_builder()
	var dice := RandomNumberGenerator.new()
	dice.seed = 100 + kind
	_grow(grower, dice, Vector3.ZERO, Vector3(dice.randf_range(-0.1, 0.1), 1, dice.randf_range(-0.1, 0.1)).normalized(), 2.6, 0.24, 0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var all := Batch.new()
	for part: Batch in grower._batches.values():
		var first := all.points.size()
		all.points.append_array(part.points)
		all.normals.append_array(part.normals)
		all.tangents.append_array(part.tangents)
		all.uvs.append_array(part.uvs)
		all.tints.append_array(part.tints)
		for index in part.order:
			all.order.append(first + index)
	arrays[Mesh.ARRAY_VERTEX] = all.points
	arrays[Mesh.ARRAY_NORMAL] = all.normals
	arrays[Mesh.ARRAY_TANGENT] = all.tangents
	arrays[Mesh.ARRAY_TEX_UV] = all.uvs
	arrays[Mesh.ARRAY_COLOR] = all.tints
	arrays[Mesh.ARRAY_INDEX] = all.order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	grower.free()
	return mesh


static func new_builder() -> Node3D:
	return load("res://scripts/zone_builder.gd").new()


static func _grow(grower: Node3D, dice: RandomNumberGenerator, from: Vector3, along: Vector3, length: float, thick: float, depth: int) -> void:
	var to := from + along * length
	grower.rod("boards", from, to, thick, thick * 0.68, Color("5B4F45"), maxi(3, 7 - depth * 2), false)
	if depth >= 4:
		return
	var forks := 2 if depth == 0 else 3
	for i in forks:
		var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.7 else Vector3.FORWARD).normalized().rotated(along, TAU * (i + dice.randf() * 0.6) / forks)
		var next := (along + side * dice.randf_range(0.45, 0.85) + Vector3.UP * 0.18).normalized()
		_grow(grower, dice, from.lerp(to, 1.0 if i == 0 else dice.randf_range(0.6, 1.0)), next, length * dice.randf_range(0.6, 0.82), thick * 0.62, depth + 1)
