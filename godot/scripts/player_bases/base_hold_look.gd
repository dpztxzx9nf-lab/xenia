extends RefCounted
## The pieces that make each hold look like itself: tent, campfire, stash crate, radio mast,
## vault hatch, fishing dock, claimed pump, traps, lamps, furniture and the trophy wall.
## Everything that looks usable is a solid somebody can walk into or use.

const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Hold := preload("res://scripts/player_bases/base_hold.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const CANVAS := Color("C9B98F")
const WOOD := Color("9A6B3E")
const STEEL := Color("59636E")
const DARK := Color("333B44")
const FIRE := Color("E07A2F")
const CONCRETE := Color("A8A59B")
const OLIVE := Color("66704A")
const RUST := Color("8A4A32")


static func raise_camp(trim: Color, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CampKit"
	var tent := _piece("tent|%s" % trim.to_html(), func(kit: Kit) -> void: _tent(kit, trim), Vector3(2.4, 1.8, 2.2))
	tent.position = Hold.TENT
	tent.set_meta(&"use", "tent")
	root.add_child(tent)
	var fire := _piece("campfire", _fire, Vector3(1.1, 0.45, 1.1))
	fire.position = Hold.FIRE
	fire.set_meta(&"use", "fire")
	root.add_child(fire)
	var crate := _piece("stash|%s" % trim.to_html(), func(kit: Kit) -> void: _crate(kit, trim), Vector3(1.2, 0.9, 0.8))
	crate.position = Hold.CRATE
	crate.set_meta(&"use", "crate")
	root.add_child(crate)
	return root


static func raise_radio(trim: Color, accent: Color) -> Node3D:
	var root := _piece("radio|%s|%s" % [trim.to_html(), accent.to_html()], func(kit: Kit) -> void: _radio(kit, trim, accent), Vector3(0.5, 7.2, 0.5))
	root.name = "RadioMast"
	root.position = Hold.RADIO
	root.set_meta(&"use", "radio")
	return root


static func raise_hatch() -> Node3D:
	var root := _piece("hatch", _hatch, Vector3(1.6, 0.2, 1.6))
	root.name = "VaultHatch"
	root.position = Hold.HATCH
	root.set_meta(&"use", "hatch")
	return root


static func raise_dock() -> Node3D:
	var root := _piece("dock", _dock, Vector3(2.4, 0.4, 5.2))
	root.name = "FishingDock"
	root.position = Hold.DOCK
	root.set_meta(&"use", "dock")
	return root


static func raise_pump() -> Node3D:
	var root := _piece("basepump", _pump, Vector3(0.7, 1.6, 0.5))
	root.name = "ClaimedPump"
	root.position = Hold.PUMP
	root.set_meta(&"use", "pump")
	return root


static func raise_sign(words: String, trim: Color) -> Node3D:
	var root := _piece("sign|%s|%s" % [words, trim.to_html()], func(kit: Kit) -> void: _sign(kit, words, trim), Vector3(1.6, 1.5, 0.12))
	root.name = "BaseSign"
	root.position = Hold.SIGN
	root.set_meta(&"use", "sign")
	return root


static func raise_trophy(rows: Array, trim: Color) -> Node3D:
	var key := "trophy|%s|%s" % [trim.to_html(), JSON.stringify(rows)]
	var root := _piece(key, func(kit: Kit) -> void: _trophy(kit, rows, trim), Vector3(2.2, 2.0, 0.2))
	root.name = "TrophyWall"
	root.position = Hold.TROPHY
	root.set_meta(&"use", "trophy")
	return root


static func raise_furniture(kind: String, trim: Color) -> Node3D:
	var root := _piece("furn|%s|%s" % [kind, trim.to_html()], func(kit: Kit) -> void: _furniture(kit, kind, trim), Vector3(1.2, 0.7, 0.6))
	root.name = "Furniture"
	root.set_meta(&"use", "furniture")
	return root


static func raise_trap(kind: String) -> Node3D:
	var root := _piece("trap|%s" % kind, func(kit: Kit) -> void: _trap(kit, kind), Vector3(1.4, 0.35, 0.5))
	root.name = "Trap"
	root.set_meta(&"use", "trap")
	return root


static func raise_lamp(kind: String, trim: Color) -> Node3D:
	var tall := 3.2 if kind == "flood" else 2.2
	var root := _piece("lamp|%s|%s" % [kind, trim.to_html()], func(kit: Kit) -> void: _lamp(kit, kind, trim), Vector3(0.25, tall, 0.25))
	root.name = "YardLamp"
	root.set_meta(&"use", "lamp")
	if not Look.solids_only:
		var light := OmniLight3D.new()
		light.light_color = Color("FFE2B0")
		light.light_energy = 2.2 if kind == "flood" else 1.2
		light.omni_range = 14.0 if kind == "flood" else 8.0
		light.shadow_enabled = false
		light.position.y = tall - 0.15
		root.add_child(light)
	return root


static func raise_shape(shape: String, trim: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "WallShape"
	if shape == "gatehouse":
		var house := _piece("gatehouse|%s" % trim.to_html(), func(kit: Kit) -> void:
			kit.box(Vector3(0, 1.6, 0), Vector3(3.4, 3.2, 2.2), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.04)
			kit.box(Vector3(0, 3.3, 0), Vector3(3.6, 0.18, 2.4), trim, Basis.IDENTITY, 0.02), Vector3(3.4, 3.4, 2.2))
		house.position = Vector3(0, 0, Catalog.COMPOUND - 0.4)
		root.add_child(house)
	elif shape == "saw":
		for i in 8:
			var tooth := _piece("sawtooth", func(kit: Kit) -> void:
				kit.box(Vector3(0, 0.7, 0), Vector3(0.18, 1.4, 0.18), _paint(STEEL), Basis.IDENTITY, 0.0), Vector3(0.2, 1.4, 0.2))
			var yaw := TAU * i / 8.0
			tooth.position = Vector3(sin(yaw), 0, cos(yaw)) * (Catalog.COMPOUND + 0.6)
			root.add_child(tooth)
	return root


static func raise_branch(kind: String, spec: String, trim: Color, accent: Color) -> Node3D:
	var root := _piece("branch|%s|%s|%s" % [kind, spec, trim.to_html()], func(kit: Kit) -> void: _branch(kit, kind, spec, trim, accent), Vector3(1.4, 1.4, 1.0))
	root.name = "Branch"
	return root


static func _piece(key: String, draw: Callable, size: Vector3) -> Node3D:
	var root := Node3D.new()
	Look._stand(root, key, draw)
	Look._solid(Look._body(root), size, Vector3(0, size.y * 0.5, 0))
	return root


static func _paint(tint: Color, kind := Surface.Kind.STEEL) -> Color:
	return Surface.marked(tint, kind)


static func _tent(kit: Kit, trim: Color) -> void:
	var cloth := _paint(trim.darkened(0.08), Surface.Kind.CANVAS)
	var pole := _paint(WOOD, Surface.Kind.WOOD)
	kit.tube(Vector3(0, 0, 0), Vector3(0, 1.7, 0), 0.04, pole, 6)
	kit.quad(Vector3(-1.15, 0.04, 1.05), Vector3(1.15, 0.04, 1.05), Vector3(0.08, 1.68, 0.0), Vector3(-0.08, 1.68, 0.0), Vector3.BACK, cloth)
	kit.quad(Vector3(1.15, 0.04, -1.05), Vector3(-1.15, 0.04, -1.05), Vector3(-0.08, 1.68, 0.0), Vector3(0.08, 1.68, 0.0), Vector3.FORWARD, cloth.darkened(0.08))
	kit.box(Vector3(0, 0.03, 0), Vector3(2.1, 0.05, 1.9), _paint(Color("4B5563"), Surface.Kind.CANVAS), Basis.IDENTITY, 0.01)
	kit.box(Vector3(0.55, 0.12, 0.2), Vector3(0.7, 0.18, 0.4), _paint(OLIVE, Surface.Kind.CANVAS), Basis.IDENTITY, 0.02)


static func _fire(kit: Kit) -> void:
	var stone := _paint(CONCRETE, Surface.Kind.AGED)
	for k in 7:
		var yaw := TAU * k / 7.0
		kit.box(Vector3(cos(yaw) * 0.42, 0.08, sin(yaw) * 0.42), Vector3(0.22, 0.16, 0.16), stone, Basis(Vector3.UP, yaw), 0.02)
	kit.tube(Vector3(-0.28, 0.1, 0.05), Vector3(0.3, 0.12, -0.08), 0.05, _paint(WOOD, Surface.Kind.WOOD), 6)
	kit.tube(Vector3(-0.1, 0.1, -0.26), Vector3(0.12, 0.14, 0.28), 0.045, _paint(WOOD.darkened(0.15), Surface.Kind.WOOD), 6)
	kit.batch = "lit"
	kit.tube(Vector3(0, 0.12, 0), Vector3(0, 0.42, 0), 0.12, FIRE, 8, 0.02)
	kit.batch = "main"


static func _crate(kit: Kit, trim: Color) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	kit.box(Vector3(0, 0.38, 0), Vector3(1.15, 0.76, 0.74), wood, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.78, 0), Vector3(1.18, 0.08, 0.78), trim, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.4, 0.38), Vector3(0.18, 0.12, 0.04), _paint(STEEL), Basis.IDENTITY, 0.0)


static func _radio(kit: Kit, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	kit.box(Vector3(0, 0.12, 0), Vector3(0.7, 0.24, 0.7), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.03)
	kit.tube(Vector3(0, 0.24, 0), Vector3(0, 6.6, 0), 0.06, steel, 8, 0.04)
	for n in 10:
		kit.tube(Vector3(-0.16, 0.8 + n * 0.55, 0), Vector3(0.16, 0.8 + n * 0.55, 0), 0.012, _paint(DARK), 5)
	kit.box(Vector3(0, 6.75, 0), Vector3(0.9, 0.08, 0.08), trim, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(0, 6.9, 0), Vector3.ONE * 0.1, accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"


static func _hatch(kit: Kit) -> void:
	kit.box(Vector3(0, 0.04, 0), Vector3(1.55, 0.08, 1.55), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.1, 0), Vector3(1.2, 0.06, 1.2), _paint(STEEL), Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0.35, 0.12, 0), Vector3(0.35, 0.22, 0), 0.04, _paint(DARK), 8)


static func _dock(kit: Kit) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	for k in 8:
		kit.box(Vector3(0, 0.12, -2.2 + k * 0.62), Vector3(2.2, 0.08, 0.55), wood.lightened(0.03 * (k % 2)), Basis.IDENTITY, 0.01)
	for x: float in [-0.95, 0.95]:
		kit.tube(Vector3(x, -0.6, -2.3), Vector3(x, 0.7, -2.3), 0.07, wood, 6)
		kit.tube(Vector3(x, -0.6, 2.3), Vector3(x, 0.7, 2.3), 0.07, wood, 6)
	kit.box(Vector3(0.7, 0.55, 1.8), Vector3(0.08, 0.7, 0.08), wood, Basis.IDENTITY, 0.0)


static func _pump(kit: Kit) -> void:
	kit.box(Vector3(0, 0.7, 0), Vector3(0.55, 1.4, 0.38), _paint(Color("C8443A")), Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 1.15, 0.2), Vector3(0.28, 0.22, 0.04), _paint(DARK), Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0.22, 0.9, 0.1), Vector3(0.42, 0.55, 0.28), 0.03, _paint(DARK), 6)
	kit.batch = "lit"
	kit.box(Vector3(0, 1.15, 0.23), Vector3(0.2, 0.12, 0.01), Color("9CFA63"), Basis.IDENTITY, 0.0)
	kit.batch = "main"


static func _sign(kit: Kit, words: String, trim: Color) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	kit.tube(Vector3(0, 0, 0), Vector3(0, 1.35, 0), 0.05, wood, 6)
	kit.box(Vector3(0, 1.15, 0.04), Vector3(1.5, 0.55, 0.06), trim, Basis.IDENTITY, 0.02)
	# The letters are a row of marks; the prompt says the words.
	var n := mini(words.length(), 10)
	for i in n:
		kit.box(Vector3(-0.55 + i * 0.12, 1.15, 0.08), Vector3(0.07, 0.18, 0.02), _paint(DARK), Basis.IDENTITY, 0.0)


static func _trophy(kit: Kit, rows: Array, trim: Color) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	kit.box(Vector3(0, 1.0, 0), Vector3(2.1, 2.0, 0.1), wood, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 1.0, 0.02), Vector3(1.95, 1.85, 0.04), trim.darkened(0.2), Basis.IDENTITY, 0.01)
	for i in mini(rows.size(), 8):
		var x := -0.7 + (i % 4) * 0.46
		var y := 1.45 - (i / 4) * 0.7
		var kind := String(rows[i][0]) if rows[i] is Array else "find"
		var tint := Color("C8443A") if kind == "infected" else Color("8A5A32") if kind == "pelt" else Color("E2B02A")
		kit.box(Vector3(x, y, 0.06), Vector3(0.32, 0.38, 0.04), _paint(tint, Surface.Kind.PLAIN), Basis.IDENTITY, 0.01)


static func _furniture(kit: Kit, kind: String, trim: Color) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	match kind:
		"bench":
			kit.box(Vector3(0, 0.42, 0), Vector3(1.3, 0.08, 0.38), wood, Basis.IDENTITY, 0.02)
			for x: float in [-0.52, 0.52]:
				kit.box(Vector3(x, 0.2, 0), Vector3(0.08, 0.4, 0.32), wood, Basis.IDENTITY, 0.0)
		"table":
			kit.box(Vector3(0, 0.72, 0), Vector3(1.1, 0.07, 0.7), wood, Basis.IDENTITY, 0.02)
			kit.box(Vector3(0, 0.36, 0), Vector3(0.1, 0.72, 0.1), wood, Basis.IDENTITY, 0.0)
		"cot":
			kit.box(Vector3(0, 0.28, 0), Vector3(1.8, 0.1, 0.7), _paint(OLIVE, Surface.Kind.CANVAS), Basis.IDENTITY, 0.02)
			kit.box(Vector3(0, 0.16, 0), Vector3(1.85, 0.08, 0.74), wood, Basis.IDENTITY, 0.01)
		_:
			kit.box(Vector3(0, 0.28, 0), Vector3(0.7, 0.56, 0.5), trim, Basis.IDENTITY, 0.03)


static func _trap(kit: Kit, kind: String) -> void:
	match kind:
		"spikes":
			for k in 5:
				kit.tube(Vector3(-0.5 + k * 0.25, 0.02, 0), Vector3(-0.5 + k * 0.25, 0.32, 0), 0.025, _paint(STEEL), 5, 0.004)
		"wire":
			kit.tube(Vector3(-0.7, 0.18, 0), Vector3(0.7, 0.18, 0), 0.02, _paint(STEEL), 6)
			kit.tube(Vector3(-0.7, 0.32, 0), Vector3(0.7, 0.32, 0), 0.02, _paint(STEEL), 6)
		_:
			kit.box(Vector3(0, 0.08, 0), Vector3(0.28, 0.12, 0.28), _paint(OLIVE), Basis.IDENTITY, 0.02)
			kit.tube(Vector3(0, 0.14, 0), Vector3(0, 0.22, 0), 0.03, _paint(DARK), 6)


static func _lamp(kit: Kit, kind: String, trim: Color) -> void:
	var tall := 3.2 if kind == "flood" else 2.2
	kit.tube(Vector3(0, 0, 0), Vector3(0, tall, 0), 0.045, _paint(STEEL), 8)
	kit.box(Vector3(0, tall, 0.08), Vector3(0.28 if kind == "flood" else 0.18, 0.16, 0.22), trim, Basis.IDENTITY, 0.02)
	kit.batch = "lit"
	kit.box(Vector3(0, tall - 0.02, 0.18), Vector3(0.16, 0.1, 0.02), Color("FFF1D0"), Basis.IDENTITY, 0.0)
	kit.batch = "main"


static func _branch(kit: Kit, kind: String, spec: String, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	match spec:
		"press":
			kit.box(Vector3(0.85, 0.7, 1.15), Vector3(0.7, 1.4, 0.55), steel, Basis.IDENTITY, 0.03)
			kit.box(Vector3(0.85, 1.45, 1.15), Vector3(0.5, 0.12, 0.4), trim, Basis.IDENTITY, 0.02)
		"lab":
			kit.box(Vector3(-0.15, 0.85, 1.2), Vector3(1.4, 0.08, 0.55), _paint(WOOD, Surface.Kind.WOOD), Basis.IDENTITY, 0.02)
			kit.box(Vector3(-0.15, 1.35, 1.35), Vector3(1.2, 0.9, 0.08), trim, Basis.IDENTITY, 0.02)
			for n in 4:
				kit.box(Vector3(-0.55 + n * 0.28, 1.15, 1.4), Vector3(0.1, 0.4, 0.05), steel, Basis.IDENTITY, 0.0)
		"shop":
			kit.box(Vector3(0, 0.55, -1.4), Vector3(1.6, 1.1, 0.4), steel, Basis.IDENTITY, 0.03)
		"depot":
			kit.tube(Vector3(1.5, 0, 1.1), Vector3(1.5, 1.3, 1.1), 0.38, _paint(RUST), 10)
			kit.tube(Vector3(1.5, 1.3, 1.1), Vector3(1.5, 1.42, 1.1), 0.12, steel, 8)
		"solar":
			kit.box(Vector3(0, 1.05, 2.15), Vector3(2.4, 0.08, 1.4), _paint(Color("2A4A6A"), Surface.Kind.PLAIN), Basis(Vector3.RIGHT, -0.5), 0.01)
			kit.tube(Vector3(-0.9, 0, 2.15), Vector3(-0.9, 0.75, 2.15), 0.05, steel, 6)
			kit.tube(Vector3(0.9, 0, 2.15), Vector3(0.9, 1.25, 2.15), 0.05, steel, 6)
		"fuel":
			kit.tube(Vector3(1.7, 0, 0.9), Vector3(1.7, 1.35, 0.9), 0.36, _paint(Color("3D6B3A")), 10)
			kit.tube(Vector3(1.7, 1.35, 0.9), Vector3(1.7, 1.5, 0.9), 0.1, steel, 8)
		"safe":
			kit.box(Vector3(0, 0.08, 0.9), Vector3(1.1, 0.12, 1.1), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.02)
		"trade":
			kit.box(Vector3(0, 0.95, 0.85), Vector3(1.6, 0.08, 0.45), _paint(WOOD, Surface.Kind.WOOD), Basis.IDENTITY, 0.02)
			kit.batch = "lit"
			kit.box(Vector3(0, 1.35, 0.85), Vector3(0.4, 0.08, 0.04), accent, Basis.IDENTITY, 0.0)
			kit.batch = "main"
		_:
			kit.box(Vector3(0, 0.4, 0), Vector3(0.4, 0.8, 0.4), trim, Basis.IDENTITY, 0.02)
