extends "res://scripts/zone_landmarks.gd"

## The first zone of the open world: a survivor camp, Main Street and the country around
## them. It lies on the planet's north pole, where straight up is +Y, so the built-up parts
## can be level. The ground is at y = 0 here, and Main Street runs along X.
##
## zone_land.gd has the roads, the ground and the woods, zone_landmarks.gd what stands
## beside the roads. This file has the town, the camp and the order it is all built in.

const CAMP := Vector3(-96, 0, 6)
const CAMP_SIZE := 21.0
const SUPPLIES := CAMP + Vector3(-6.5, 0, -13.5)
const ARRIVALS: Array[Vector2] = [
	Vector2(3, 1), Vector2(1, 5), Vector2(3, -4), Vector2(-3, 4), Vector2(6, 4), Vector2(6, -2), Vector2(-4, 0), Vector2(0, -6),
]
## Where zombies gather: x, z, how far they spread, and how many. Packs wake in this order,
## so the places worth looting come before the streets between them.
const PACKS := [
	# The gas station, the barn and the crossroads.
	[-28.0, 111.0, 8.0, 4], [-26.0, 146.0, 8.0, 3], [10.0, 126.0, 7.0, 3],
	[-74.0, -140.0, 9.0, 4], [-97.0, -166.0, 9.0, 3], [-124.0, -140.0, 9.0, 3],
	[-34.0, 18.0, 7.0, 3],
	# A yard at every country house. See HOUSES.
	[-37.0, -68.0, 8.0, 3], [-63.0, 78.0, 8.0, 3], [10.0, -262.0, 8.0, 3], [159.0, -210.0, 8.0, 3],
	[252.0, -74.0, 8.0, 3], [278.0, 62.0, 8.0, 3], [186.0, 195.0, 8.0, 3], [-9.0, 250.0, 8.0, 3],
	[-215.0, 157.0, 8.0, 3], [-272.0, 8.0, 8.0, 3], [-226.0, -166.0, 8.0, 3], [70.0, 122.0, 8.0, 3],
	[44.0, 196.0, 8.0, 3], [178.0, -13.0, 8.0, 3], [214.0, 13.0, 8.0, 3],
	# Main Street and its yards.
	[14.0, 1.0, 7.0, 3], [44.0, -1.0, 8.0, 4], [74.0, 1.0, 8.0, 4], [104.0, 0.0, 9.0, 4],
	[29.0, -31.0, 6.0, 3], [57.0, 31.0, 6.0, 3],
]
const NAV := "res://mockup_assets/open_world/zone_nav.scn"
const NAV_AREA := Rect2(-330, -330, 660, 660)

var nav_map := RID()


func build(with_nav := true) -> void:
	_lay_out()
	_terrain()
	_pave()
	_road()
	_street()
	_wrecks()
	_poles()
	_camp()
	_landmarks()
	_roadside()
	_plants()
	finish()
	_attach_regions()
	if with_nav and ResourceLoader.exists(NAV):
		add_child(load(NAV).instantiate())
		nav_map = get_world_3d().navigation_map


func _attach_regions() -> void:
	streamer = Node.new()
	streamer.set_script(load("res://scripts/region_streamer.gd"))
	add_child(streamer)
	streamer.setup(self)


func in_camp(spot: Vector3) -> bool:
	return Vector2(to_local(spot).x - CAMP.x, to_local(spot).z - CAMP.z).length() < CAMP_SIZE + 1.5


func footstep_surface(spot: Vector3) -> String:
	var local := to_local(spot)
	var place := Vector2(local.x, local.z)
	if on_deck(place):
		return "dirt"
	for floor_area in wooden:
		if floor_area.has_point(place):
			return "wood"
	return "dirt" if in_camp(spot) or _worn(place) > 0.5 else "grass"


# Main Street

## The highway itself runs through town. Here are its crossings, kerbs and pavements.
func _road() -> void:
	# Worn dirt from the end of the paving to the camp gate.
	patch(PackedVector2Array([Vector2(-65.8, -HIGHWAY - VERGE), Vector2(-65.8, HIGHWAY + VERGE), Vector2(-74.5, 9.6), Vector2(-79, 9.2), Vector2(-79, 2.8), Vector2(-73, -1.5)]), 0.016, DIRT)
	for x: float in [-21.5, 45.5, 117.5]:
		for i in 7:
			box("flat", Vector3(x, 0.038, -3.45 + i * 1.15), Vector3(2.6, 0.006, 0.6), LINE_WHITE)
	for side: float in [-1.0, 1.0]:
		var pieces := [[-26.0, 122.0]] if side < 0.0 else [[-26.0, 50.9], [63.1, 122.0]]
		for piece: Array in pieces:
			var x: float = piece[0]
			while x < piece[1] - 0.1:
				var length := minf(3.0, piece[1] - x)
				box("concrete", Vector3(x + length * 0.5, 0.0, side * 6.75), Vector3(length - 0.02, 0.18 - _rng.randf() * 0.015, 2.5), CEMENT.darkened(_rng.randf() * 0.12))
				x += length
			var middle: float = (piece[0] + piece[1]) * 0.5
			solid(Vector3(middle, -0.005, side * 6.75), Vector3(piece[1] - piece[0], 0.18, 2.5))
			box("concrete", Vector3(middle, 0.0, side * 5.4), Vector3(piece[1] - piece[0], 0.2, 0.2), CEMENT.lightened(0.05))
			solid(Vector3(middle, 0.0, side * 5.4), Vector3(piece[1] - piece[0], 0.2, 0.2))


func _street() -> void:
	# North side, facing south. Then the south side, facing north.
	_block(-24.0, -8.0, 0.0, [
		{"wide": 13.0, "deep": 12.0, "floors": 2, "wall": "brick", "tint": BRICK, "shop": "HARDWARE", "open": true},
		{"wide": 10.0, "deep": 11.0, "floors": 3, "wall": "plaster", "tint": STUCCO, "shop": "PHARMACY", "blade": "RX"},
		{"wide": 14.0, "deep": 12.0, "floors": 2, "wall": "brick", "tint": BRICK_DARK, "shop": "DINER", "open": true},
		{"gap": 5.0},
		{"wide": 16.0, "deep": 13.0, "floors": 3, "wall": "brick", "tint": Color("9A7A60"), "shop": "HOTEL GRAND", "blade": "HOTEL", "tank": true},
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
		{"wide": 11.0, "deep": 11.0, "floors": 3, "wall": "brick", "tint": BRICK_DARK, "shop": "BOOKS", "tank": true},
		{"gap": 16.0},
		{"wide": 14.0, "deep": 12.0, "floors": 2, "wall": "brick", "tint": Color("9A6A52"), "shop": "TAVERN", "open": true, "blade": "BAR"},
		{"gap": 8.0},
		{"wide": 11.0, "deep": 9.0, "floors": 2, "wall": "boards", "tint": Color("A89A80"), "house": true},
	])


func _block(from: float, front: float, yaw: float, row: Array) -> void:
	var x := from
	for index in row.size():
		var item: Dictionary = row[index]
		var wide: float = item.get("wide", item.get("gap", 0.0))
		if item.has("wide"):
			# Which ends can be seen, left and right as you face the shop from inside.
			var before: bool = index == 0 or row[index - 1].has("gap")
			var after: bool = index == row.size() - 1 or row[index + 1].has("gap")
			item["ends"] = [before, after] if yaw == 0.0 else [after, before]
			var setback := 4.0 if item.has("house") else 0.0
			var spot := Vector3(x + wide * 0.5, 0, front + signf(front) * setback)
			within(spot, yaw, _house.bind(item) if item.has("house") else _shop.bind(item))
		x += wide


func _shop(item: Dictionary) -> void:
	var wide: float = item["wide"]
	var deep: float = item["deep"]
	var floors: int = item["floors"]
	var kind: String = item["wall"]
	var tint: Color = item["tint"]
	var ground := 3.7
	var tall := ground + (floors - 1) * 3.1
	var paint: Color = [Color("2F5A4A"), Color("7E3329"), Color("2C4A6B"), Color("8C6428")][_rng.randi() % 4]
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
	box("concrete", Vector3(0, tall + 0.05, 0.12), Vector3(wide + 0.1, 0.2, 0.46), TRIM.darkened(0.06))
	box("concrete", Vector3(0, tall + 0.24, 0.2), Vector3(wide + 0.24, 0.18, 0.76), TRIM)
	box(kind, Vector3(0, tall + 0.55, -0.15), Vector3(wide, 0.7, 0.3), tint)
	box("concrete", Vector3(0, tall + 0.95, -0.12), Vector3(wide + 0.08, 0.12, 0.44), TRIM)
	for side: float in [-1.0, 1.0]:
		box(kind, Vector3(side * (wide * 0.5 - 0.12), tall + 0.3, -deep * 0.5), Vector3(0.24, 0.6, deep), tint)
	box("asphalt", Vector3(0, tall + 0.03, -deep * 0.5), Vector3(wide - 0.4, 0.06, deep - 0.4), Color("55534F"))
	box("sheet", Vector3(wide * 0.2, tall + 0.6, -deep * 0.55), Vector3(1.8, 1.2, 1.3), Color("9DA09D"))
	rod("sheet", Vector3(-wide * 0.3, tall, -deep * 0.7), Vector3(-wide * 0.3, tall + 1.5, -deep * 0.7), 0.16, 0.16, STEEL)
	rod("metal", Vector3(wide * 0.5 - 0.14, 0.1, 0.19), Vector3(wide * 0.5 - 0.14, tall, 0.19), 0.055, 0.055, STEEL.darkened(0.1), 6)
	_shop_front(wide, ground, paint, open)
	# The name board, lit by the sky only.
	box("boards", Vector3(0, ground - 0.42, 0.06), Vector3(wide - 0.5, 0.72, 0.12), paint)
	box("boards", Vector3(0, ground - 0.02, 0.1), Vector3(wide - 0.4, 0.09, 0.22), paint.lightened(0.12))
	box("boards", Vector3(0, ground - 0.8, 0.09), Vector3(wide - 0.4, 0.07, 0.18), paint.lightened(0.12))
	words(item["shop"], Vector3(0, ground - 0.43, 0.125), 0.58, Color("F2E6C8"))
	_shop_trim(item, tall, ground, paint)
	if _rng.randf() < 0.55:
		_awning(wide - 1.4, ground - 0.95, paint.lightened(0.18))
	if open:
		_shop_inside(wide, deep, ground, kind, tint, item["shop"])


## The bold shapes of a front: corner piers, floor bands, brackets, and what hangs off it.
## None of it can be bumped into: it is flat on the wall or above head height.
func _shop_trim(item: Dictionary, tall: float, ground: float, paint: Color) -> void:
	var wide: float = item["wide"]
	var deep: float = item["deep"]
	var floors: int = item["floors"]
	var kind: String = item["wall"]
	var tint: Color = item["tint"]
	for side: float in [-1.0, 1.0]:
		box(kind, Vector3(side * (wide * 0.5 - 0.25), (ground + tall) * 0.5, 0.05), Vector3(0.5, tall - ground, 0.14), tint.lightened(0.07))
	for i in floors - 1:
		box("concrete", Vector3(0, ground + 0.1 + i * 3.1, 0.06), Vector3(wide, 0.2, 0.2), TRIM.darkened(0.04))
	var brackets := roundi(wide / 1.1)
	for i in brackets:
		box("concrete", Vector3((i + 0.5) / brackets * wide - wide * 0.5, tall - 0.14, 0.16), Vector3(0.18, 0.3, 0.3), TRIM.darkened(0.1))
	if floors == 2:
		box(kind, Vector3(0, tall + 1.2, -0.15), Vector3(wide * 0.42, 0.62, 0.32), tint.lightened(0.04))
		box("concrete", Vector3(0, tall + 1.56, -0.12), Vector3(wide * 0.42 + 0.16, 0.14, 0.48), TRIM)
	for end in 2:
		if item["ends"][end]:
			_side_wall(-1.0 if end == 0 else 1.0, item, tall, ground)
	# The yard side: a door unless there is a way through, a downpipe and a cooler.
	within(Vector3(0, 0, -deep), 180.0, func() -> void:
		if not item.get("open", false):
			box("boards", Vector3(wide * 0.24, 1.2, 0.03), Vector3(1.35, 2.4, 0.08), TRIM.darkened(0.2))
			box("metal", Vector3(wide * 0.24, 1.12, 0.06), Vector3(1.05, 2.2, 0.08), paint)
		box("concrete", Vector3(wide * 0.24 * (-1.0 if item.get("open", false) else 1.0), 2.62, 0.4), Vector3(1.9, 0.12, 0.8), CEMENT)
		rod("metal", Vector3(-wide * 0.5 + 0.3, 0.1, 0.08), Vector3(-wide * 0.5 + 0.3, tall, 0.08), 0.06, 0.06, STEEL, 6)
		box(kind, Vector3(0, tall + 0.3, -0.14), Vector3(wide, 0.6, 0.24), tint)
		box("concrete", Vector3(0, tall + 0.62, -0.1), Vector3(wide + 0.06, 0.12, 0.36), TRIM.darkened(0.1))
		bevel("metal", Vector3(0, ground + 0.7, 0.3), Vector3(1.0, 0.7, 0.6), Color("A9ADA8"), 0.05)
		box("flat", Vector3(0, ground + 0.7, 0.605), Vector3(0.78, 0.48, 0.02), Color("3A3E3F"))
	)
	if item.has("blade"):
		_blade_sign(item["blade"], Vector3(-wide * 0.5 + 0.55, minf(tall - 0.5, ground + 4.6), 0.0), paint)
	if item.get("tank", false):
		_roof_tank(Vector3(-wide * 0.2, tall, -deep * 0.6))


func _side_wall(side: float, item: Dictionary, tall: float, ground: float) -> void:
	var wide: float = item["wide"]
	var deep: float = item["deep"]
	var kind: String = item["wall"]
	var tint: Color = item["tint"]
	var keep := _rng
	_rng = _dress
	within(Vector3(side * wide * 0.5, 0, -deep * 0.5), side * 90.0, func() -> void:
		for i in int(item["floors"]) - 1:
			box("concrete", Vector3(0, ground + 0.1 + i * 3.1, 0.02), Vector3(deep, 0.2, 0.12), TRIM.darkened(0.12))
			for across: float in [-0.25, 0.25]:
				_window(Vector3(across * deep, ground + i * 3.1 + 1.65, 0.2), Vector2(1.1, 1.6))
		for edge: float in [-1.0, 1.0]:
			box(kind, Vector3(edge * (deep * 0.5 - 0.25), tall * 0.5, 0.02), Vector3(0.5, tall, 0.1), tint.lightened(0.07))
		box("concrete", Vector3(0, 0.25, 0.02), Vector3(deep, 0.5, 0.1), CEMENT.darkened(0.12))
		box("concrete", Vector3(0, tall + 0.62, -0.1), Vector3(deep, 0.12, 0.36), TRIM.darkened(0.1))
	)
	_rng = keep


## A tall sign standing out from the wall, read from up and down the street.
func _blade_sign(text: String, spot: Vector3, paint: Color) -> void:
	var letters := text.length()
	var high := letters * 0.62 + 0.3
	var middle := spot + Vector3(0, -high * 0.5 + 0.2, 0.86)
	box("metal", middle, Vector3(0.2, high, 0.86), paint)
	box("metal", middle, Vector3(0.14, high + 0.12, 0.98), TRIM)
	for end: float in [-0.36, 0.36]:
		rod("metal", Vector3(middle.x, middle.y + end * high, 0.0), Vector3(middle.x, middle.y + end * high, 0.45), 0.035, 0.035, STEEL.darkened(0.3), 5)
	for i in letters:
		for face: float in [-1.0, 1.0]:
			words(text[i], Vector3(middle.x + face * 0.115, middle.y + ((letters - 1) * 0.5 - i) * 0.62, middle.z), 0.62, Color("F6E7BE"), face * 90.0)


func _roof_tank(spot: Vector3) -> void:
	for x: float in [-0.75, 0.75]:
		for z: float in [-0.75, 0.75]:
			rod("metal", spot + Vector3(x, 0, z), spot + Vector3(x * 0.9, 1.5, z * 0.9), 0.07, 0.07, STEEL.darkened(0.3), 5)
	box("metal", spot + Vector3(0, 1.5, 0), Vector3(1.9, 0.12, 1.9), STEEL.darkened(0.25))
	lathe("boards", spot + Vector3(0, 1.56, 0), [Vector2(1.05, 0), Vector2(1.05, 1.9)], TIMBER.darkened(0.1), 14)
	lathe("sheet", spot + Vector3(0, 3.44, 0), [Vector2(1.2, 0), Vector2(0.02, 0.75)], Color("6F7672"), 14)
	for y: float in [1.95, 2.95]:
		lathe("metal", spot + Vector3(0, y, 0), [Vector2(1.08, 0), Vector2(1.08, 0.08)], STEEL.darkened(0.35), 14)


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
	var cream := Color("E6DCC2")
	within(Vector3.ZERO, 0.0, func() -> void:
		at = at * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(22.0)), Vector3(0, high, 0.72))
		for i in 7:
			turned("canvas", Vector3((float(i) - 3.0) / 7.0 * wide, 0, 0), Vector3(wide / 7.0, 0.05, 1.45), Vector3.ZERO, cream if i % 2 else tint)
	)
	for i in 7:
		if _rng.randf() < 0.8:
			box("canvas", Vector3((float(i) - 3.0) / 7.0 * wide, high - 0.4, 1.39), Vector3(wide / 7.0, 0.28, 0.03), cream.darkened(0.08) if i % 2 else tint.darkened(0.1))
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


func _wrecks() -> void:
	_car(Vector3(-6, 0.02, 2.6), 8.0, Color("6F93A3"))
	_car(Vector3(20, 0.02, -2.7), 176.0, Color("B23A2C"))
	_car(Vector3(37, 0.02, 3.0), 18.0, Color("D6D0BF"))
	_car(Vector3(58, 0.02, -2.9), 184.0, Color("4A423C"), true)
	_car(Vector3(78, 0.02, 2.9), -6.0, Color("5C7A55"))
	_car(Vector3(112, 0.02, -1.6), 140.0, Color("3C628A"))
	_car(Vector3(55.2, 0.02, 34), 98.0, Color("A88A55"))
	_bus(Vector3(92, 0.02, -2.6), 4.0)
	for spot: Array in [[28, 1.8, 0], [30.2, 2.8, 12], [49, -3.2, 80], [51, -1.0, 96], [-22, 2.2, 90], [-22, 4.4, 84]]:
		_barrier(Vector3(spot[0], 0, spot[1]), spot[2])
	for spot: Array in [[16.5, -18.5, 90.0], [20.0, 19.5, 0.0], [51.5, -20.0, 90.0], [71.8, 16.0, 90.0]]:
		_dumpster(Vector3(spot[0], 0, spot[1]), spot[2])
	for i in 26:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var spot := Vector3(_rng.randf_range(-24, 118), 0.09, side * _rng.randf_range(5.9, 7.4))
		if not on_deck(Vector2(spot.x, spot.z)):
			_rubbish(spot)
	_rubble(Vector3(33, 0.02, -10.5), 2.4)
	_rubble(Vector3(12.5, 0.02, 12.5), 1.8)


func _poles() -> void:
	var tops: Array[Vector3] = []
	for i in 8:
		var x := -62.0 + i * 25.0
		var foot := Vector3(x, 0, -8.6 if x < -26.0 else -5.9)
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
		var foot := Vector3(x, 0.09, 5.8)
		lathe("metal", foot, [Vector2(0.2, 0), Vector2(0.2, 0.12), Vector2(0.13, 0.2), Vector2(0.11, 0.75), Vector2(0.08, 0.85)], STEEL.darkened(0.3), 10)
		rod("metal", foot, foot + Vector3(0, 5.6, 0), 0.07, 0.05, STEEL.darkened(0.2), 8)
		rod("metal", foot + Vector3(0, 5.55, 0), foot + Vector3(0, 5.85, -1.5), 0.04, 0.035, STEEL.darkened(0.2), 6)
		box("metal", foot + Vector3(0, 5.85, -1.75), Vector3(0.28, 0.12, 0.65), STEEL.darkened(0.1))
		solid(foot + Vector3(0, 1.5, 0), Vector3(0.2, 3, 0.2))
		if i in [1, 3]:
			box("glow", foot + Vector3(0, 5.785, -1.75), Vector3(0.2, 0.02, 0.5), Color("FFE2AE"))
			_lamp(foot + Vector3(0, 5.5, -1.8), Color("FFC98A"), 2.2, 13.0)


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
			solid(Vector3(CAMP_SIZE - 0.6, 2.3, side * 4.75), Vector3(0.3, 4.6, 0.3))
			bevel("boards", Vector3(CAMP_SIZE - 0.6, 2.5, side * 4.75), Vector3(0.46, 5.0, 0.46), TIMBER.darkened(0.25), 0.05)
			bevel("concrete", Vector3(CAMP_SIZE - 0.6, 0.3, side * 4.75), Vector3(0.62, 0.6, 0.62), CEMENT, 0.06)
			box("metal", Vector3(CAMP_SIZE - 0.6, 5.05, side * 4.75), Vector3(0.54, 0.1, 0.54), STEEL.darkened(0.2))
			rod("boards", Vector3(CAMP_SIZE - 0.6, 3.3, side * 4.6), Vector3(CAMP_SIZE - 0.6, 4.4, side * 3.4), 0.09, 0.09, TIMBER.darkened(0.2), 6)
			box("metal", Vector3(CAMP_SIZE - 0.92, 3.0, side * 4.75), Vector3(0.18, 0.34, 0.22), STEEL.darkened(0.4))
			box("glow", Vector3(CAMP_SIZE - 1.02, 2.98, side * 4.75), Vector3(0.03, 0.22, 0.14), Color("FFE0A0"))
		bevel("boards", Vector3(CAMP_SIZE - 0.6, 4.6, 0), Vector3(0.36, 0.42, 10.4), TIMBER.darkened(0.2), 0.05)
		box("boards", Vector3(CAMP_SIZE - 0.45, 3.72, 0), Vector3(0.08, 1.24, 6.3), TIMBER.darkened(0.35))
		box("metal", Vector3(CAMP_SIZE - 0.45, 3.72, 0), Vector3(0.12, 1.06, 6.1), Color("2F5A4A"))
		words("SURVIVOR CAMP", Vector3(CAMP_SIZE - 0.38, 3.72, 0), 0.72, Color("F6EBCB"), 90.0)
		words("STAY QUIET.  STAY TOGETHER.", Vector3(CAMP_SIZE - 0.52, 3.72, 0), 0.4, Color("F6EBCB"), -90.0)
		_tent(Vector3(-11, 0, 6), 62.0)
		_tent(Vector3(-4, 0, 13), 12.0)
		_tent(Vector3(8, 0, 13.4), -22.0)
		_supply()
		_fire(Vector3(-2.5, 0, 0.5))
		_tower(Vector3(12.0, 0, -12.5))
		_generator(Vector3(4.0, 0, -15.5))
		_car(Vector3(-13.5, 0, -6.5), 74.0, Color("5E6247"))
		# Lights strung overhead, from the gate to the watchtower and across to the tents.
		_string_lights(Vector3(CAMP_SIZE - 0.6, 4.9, -4.75), Vector3(13.3, 5.4, -11.2))
		_string_lights(Vector3(10.7, 5.4, -11.2), Vector3(-4.3, 2.9, -12.2))
		_string_lights(Vector3(CAMP_SIZE - 0.6, 4.9, 4.75), Vector3(8.0, 2.6, 13.4))
		for spot: Vector3 in [Vector3(-13.5, 0, 0.5), Vector3(1.5, 0, 16.8), Vector3(14.5, 0, 9.5)]:
			_crates(spot)
	)


func _string_lights(from: Vector3, to: Vector3) -> void:
	var before := from
	var count := roundi(from.distance_to(to) / 1.3)
	for i in count:
		var t := (i + 1.0) / count
		var next := from.lerp(to, t) - Vector3(0, 3.2 * t * (1.0 - t), 0)
		rod("flat", before, next, 0.012, 0.012, Color("1B1C1E"), 3, false)
		if i < count - 1:
			lathe("glow", next - Vector3(0, 0.16, 0), [Vector2(0.01, 0), Vector2(0.055, 0.05), Vector2(0.03, 0.13)], Color("FFDFA0"), 6)
		before = next


func _camp_wall(index: int) -> void:
	var wide := TAU * CAMP_SIZE / 30.0 + 0.12
	var tall := 2.9
	# Heavy posts and rails first, so the wall reads as one built thing from afar.
	bevel("boards", Vector3(-wide * 0.5, tall * 0.5 + 0.15, 0.02), Vector3(0.26, tall + 0.3, 0.3), TIMBER.darkened(0.3), 0.04)
	box("metal", Vector3(-wide * 0.5, tall + 0.33, 0.02), Vector3(0.32, 0.07, 0.36), STEEL.darkened(0.2))
	box("metal", Vector3(0, tall + 0.04, 0.02), Vector3(wide, 0.1, 0.14), STEEL.darkened(0.15))
	for y: float in [0.6, 1.9]:
		for face: float in [-0.08, 0.12]:
			box("boards", Vector3(0, y, face), Vector3(wide, 0.16, 0.07), TIMBER.darkened(0.12))
	if index % 5 == 3:
		for i in 9:
			var tone := TIMBER.lightened(0.05).darkened(_rng.randf() * 0.16)
			box("boards", Vector3((i - 4) * wide / 9.0, tall * 0.5 + _rng.randf_range(-0.1, 0.1) * 0.3, 0), Vector3(wide / 9.0 - 0.03, tall, 0.06), tone)
	else:
		# Longer runs of one colour, a few panels each.
		var tint: Color = [Color("A7AFAC"), Color("5F8291"), Color("A9694A")][(index / 5) % 3]
		for half: float in [-0.25, 0.25]:
			turned("sheet", Vector3(half * wide, tall * 0.5, 0), Vector3(wide * 0.5, tall, 0.05), Vector3(0, 0, _rng.randf_range(-1.5, 1.5) * 0.25), tint if half < 0.0 else tint.darkened(0.07))
	solid(Vector3(0, 2.0, 0), Vector3(wide, 4.0, 0.3))


func _tent(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var tint := Color("7C8259").darkened(_rng.randf() * 0.1)
		var half := 2.0
		var long := 4.6
		var eave := 1.15
		var peak := 2.45
		for side: float in [-1.0, 1.0]:
			box("canvas", Vector3(side * half, eave * 0.5, 0), Vector3(0.04, eave, long), tint)
			solid(Vector3(side * half, 1.0, 0), Vector3(0.12, 2.0, long))
			box("canvas", Vector3(side * half, 0.12, 0), Vector3(0.1, 0.24, long + 0.06), tint.darkened(0.35))
			for seam in 4:
				box("canvas", Vector3(side * half, eave * 0.5, (seam - 1.5) * long / 3.2), Vector3(0.09, eave, 0.08), tint.darkened(0.18))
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
		rod("boards", Vector3(0, peak + 0.02, -long * 0.5 - 0.3), Vector3(0, peak + 0.02, long * 0.5 + 0.3), 0.05, 0.05, TIMBER, 6)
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
		turned("canvas", Vector3(0, 2.76, 0.05), Vector3(5.0, 0.04, 3.4), Vector3(-12.0 * -1.0, 0, 0), Color("2F6F8A"))
		box("canvas", Vector3(0, 2.32, 1.72), Vector3(5.0, 0.34, 0.04), Color("E6DCC2"))
		box("boards", Vector3(0, 0.5, 0.4), Vector3(3.6, 1.0, 0.75), TIMBER.darkened(0.15), true)
		box("boards", Vector3(0, 1.03, 0.4), Vector3(3.8, 0.07, 0.95), TIMBER)
		for i in 6:
			box("metal", Vector3(-1.5 + i * 0.6, 1.17, 0.35 + 0.1 * (i % 2)), Vector3(0.3, 0.2, 0.17), Color("56603F").darkened(0.1 * (i % 3)))
		for i in 5:
			turned("boards", Vector3(-1.8 + i * 0.9, 0.3 + 0.55 * (i % 2), -0.9), Vector3(0.85, 0.5, 0.6), Vector3(0, _rng.randf_range(-8, 8), 0), Color("6E6B45").darkened(0.15 * (i % 2)))
		box("boards", Vector3(0, 0.58, 0.79), Vector3(2.2, 0.62, 0.04), Color("B23A2C"))
		words("AMMO", Vector3(0, 0.58, 0.82), 0.52, Color("F6EBCB"))
		_lamp(Vector3(0, 2.2, 0.6), Color("FFD9A0"), 1.2, 6.0)
	)


func _fire(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		for i in 11:
			var turn := TAU * i / 11.0
			turned("concrete", Vector3(cos(turn) * 0.62, 0.1, sin(turn) * 0.62), Vector3(0.3, 0.24, 0.24), Vector3(_rng.randf_range(-15, 15), _rng.randf() * 180.0, 10), Color("9A948A").darkened(_rng.randf() * 0.2))
		for i in 5:
			var turn := TAU * i / 5.0
			rod("boards", Vector3(cos(turn) * 0.42, 0.06, sin(turn) * 0.42), Vector3(-cos(turn) * 0.06, 0.4, -sin(turn) * 0.06), 0.06, 0.05, Color("2C221C"), 6)
		for i in 3:
			var turn := TAU * (i + 0.2) / 3.0
			var middle := Vector3(cos(turn), 0, sin(turn)) * 2.1
			var side := Vector3(-sin(turn), 0, cos(turn)) * 0.95
			rod("boards", middle - side + Vector3(0, 0.24, 0), middle + side + Vector3(0, 0.24, 0), 0.24, 0.22, TIMBER.darkened(0.15), 10)
			for end: float in [-1.0, 1.0]:
				rod("flat", middle + side * end * 0.98 + Vector3(0, 0.24, 0), middle + side * end * 1.012 + Vector3(0, 0.24, 0), 0.2, 0.2, Color("D1AE7C"), 10)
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
		turned("sheet", Vector3(0, 5.85, 0), Vector3(4.0, 0.08, 4.0), Vector3(9, 0, 0), Color("A9694A"))
		for i in 9:
			box("boards", Vector3(0, 0.35 + i * 0.42, 1.62 - i * 0.012), Vector3(0.6, 0.06, 0.06), TIMBER)
		for side: float in [-1.0, 1.0]:
			rod("boards", Vector3(side * 0.32, 0, 1.64), Vector3(side * 0.32, 4.7, 1.52), 0.045, 0.045, TIMBER.darkened(0.15), 6)
			box("boards", Vector3(0, 3.86, side * 1.5), Vector3(3.3, 0.24, 0.14), TIMBER.darkened(0.3))
			box("boards", Vector3(0, 4.98, side * 1.42), Vector3(3.0, 0.1, 0.12), TIMBER.lightened(0.05))
			box("boards", Vector3(side * 1.42, 4.98, 0), Vector3(0.12, 0.1, 3.0), TIMBER.lightened(0.05))
	)


func _generator(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		bevel("metal", Vector3(0, 0.6, 0), Vector3(1.7, 0.9, 0.9), Color("D79A2B"), 0.06, true)
		box("flat", Vector3(0, 0.12, 0), Vector3(1.85, 0.1, 1.0), Color("1C1C1C"))
		for i in 6:
			box("flat", Vector3(-0.5 + i * 0.13, 0.62, 0.455), Vector3(0.05, 0.5, 0.01), Color("1B1B1B"))
		rod("metal", Vector3(0.6, 1.0, 0), Vector3(0.6, 1.5, 0), 0.05, 0.05, STEEL, 6)
		for i in 2:
			lathe("metal", Vector3(2.0 + i * 0.75, 0, 0.1), [Vector2(0.28, 0), Vector2(0.28, 0.27), Vector2(0.305, 0.29), Vector2(0.28, 0.31), Vector2(0.28, 0.56), Vector2(0.305, 0.58), Vector2(0.28, 0.6), Vector2(0.28, 0.86)], Color("B23A2C") if i else Color("2C5F86"), 14)
			rod("metal", Vector3(2.0 + i * 0.75, 0.82, 0.1), Vector3(2.0 + i * 0.75, 0.845, 0.1), 0.275, 0.275, STEEL.darkened(0.3), 14)
			solid(Vector3(2.0 + i * 0.75, 0.43, 0.1), Vector3(0.55, 0.86, 0.55))
	)
