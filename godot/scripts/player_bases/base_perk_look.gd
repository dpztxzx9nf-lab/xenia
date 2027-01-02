extends RefCounted
## The dock, the solar panels, the woodpile, the fuel drum and the workbench: real pieces that
## stand because of where the base is and what it makes. Nothing here is a painted dummy.

const Kit := preload("res://scripts/map_kit.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Perks := preload("res://scripts/player_bases/base_perks.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const WOOD := Color("9A6B3E")
const WOOD_DARK := Color("6B4A2A")
const STEEL := Color("59636E")
const STEEL_DARK := Color("333B44")
const PANEL := Color("1A3358")
const PANEL_LINE := Color("8BB4D8")
const DRUM := Color("C48A2A")
const BENCH := Color("8B6A3E")


static func raise_all(base: Node3D) -> void:
	if base._root == null:
		return
	var perks: Dictionary = base.perks()
	if perks.get("water") == true:
		_raise_dock(base, perks)
	if perks.get("desert") == true:
		_raise_solar(base)
	if perks.get("forest") == true:
		_raise_wood(base)
	if String(perks.get("station", "")) != "":
		_raise_pumps(base)
	_raise_bench(base)
	_raise_board(base)


static func _raise_dock(base: Node3D, perks: Dictionary) -> void:
	var plan := Perks.dock_of(base._at, base._yaw, perks)
	if plan.is_empty():
		return
	var root := Node3D.new()
	root.name = "Dock"
	root.position = plan["at"]
	root.rotation.y = plan["yaw"]
	base._root.add_child(root)
	var kit := Kit.new()
	var wood := WOOD
	var dark := WOOD_DARK
	var long: float = plan["long"]
	# A short walk from the wall out onto the dock, so it is joined to the compound.
	for i in 4:
		kit.box(Vector3(0, 0.08, -1.6 + float(i) * 0.5), Vector3(1.7, 0.08, 0.48), wood if i % 2 == 0 else wood.darkened(0.08), Basis.IDENTITY, 0.01)
	var boards := maxi(4, roundi(long / 0.55))
	for i in boards:
		var z := 0.3 + float(i) * (long / float(boards))
		kit.box(Vector3(0, 0.08, z), Vector3(1.7, 0.08, 0.48), wood if i % 2 == 0 else wood.darkened(0.08), Basis.IDENTITY, 0.01)
	for side: float in [-0.78, 0.78]:
		kit.box(Vector3(side, 0.42, long * 0.5), Vector3(0.08, 0.08, long), dark, Basis.IDENTITY, 0.01)
		for i in range(0, boards, 2):
			var z := 0.3 + float(i) * (long / float(boards))
			kit.box(Vector3(side, 0.22, z), Vector3(0.08, 0.44, 0.08), dark, Basis.IDENTITY, 0.01)
	# Posts down into the water or the bank.
	for z: float in [0.6, long * 0.5, long - 0.2]:
		for side: float in [-0.7, 0.7]:
			var world: Vector3 = base._at + (plan["at"] as Vector3).rotated(Vector3.UP, base._yaw) + Vector3(side, 0, z).rotated(Vector3.UP, base._yaw + float(plan["yaw"]))
			var ground := Places.height_at(world.x, world.z)
			var drop := maxf(base._at.y - ground, 0.4)
			kit.tube(Vector3(side, 0.08, z), Vector3(side, -drop, z), 0.07, dark, 8)
	if not base.solids_only:
		kit.commit(root, Kit.painted())
	var body := Look._body(root, "wood")
	Look._solid(body, Vector3(1.7, 0.16, long + 2.0), Vector3(0, 0.08, long * 0.5 - 1.0))
	root.set_meta(&"perk", "dock")


static func _raise_solar(base: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Solar"
	var bay: int = base._bay_with("generator")
	var at := Catalog.bay_offset(bay) if bay >= 0 else Vector3(3.4, 0.0, -3.4)
	at += Vector3(0.0, 0.0, 2.4).rotated(Vector3.UP, Catalog.bay_turn(bay) if bay >= 0 else 0.0)
	root.position = at + Vector3.UP * base._ground.span(at, Vector2(1.4, 1.0)).y
	root.rotation.y = Catalog.bay_turn(bay) if bay >= 0 else 0.0
	base._root.add_child(root)
	var kit := Kit.new()
	kit.box(Vector3(0, 0.08, 0), Vector3(2.4, 0.12, 1.5), STEEL_DARK, Basis.IDENTITY, 0.02)
	for i in 2:
		var x := -0.55 + float(i) * 1.1
		kit.box(Vector3(x, 0.95, 0), Vector3(1.05, 0.07, 1.45), PANEL, Basis(Vector3.RIGHT, -0.55), 0.01)
		for k in 4:
			kit.box(Vector3(x, 0.98, -0.52 + k * 0.34), Vector3(1.0, 0.015, 0.03), PANEL_LINE, Basis(Vector3.RIGHT, -0.55), 0.0)
		kit.tube(Vector3(x, 0.12, 0.45), Vector3(x, 0.72, 0.12), 0.045, STEEL, 8)
	if not base.solids_only:
		kit.commit(root, Kit.painted())
	var body := Look._body(root, "metal")
	Look._solid(body, Vector3(2.4, 1.1, 1.5), Vector3(0, 0.55, 0))
	root.set_meta(&"perk", "solar")


static func _raise_wood(base: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Woodpile"
	var at := Vector3(7.4, 0.0, 7.6)
	root.position = at + Vector3.UP * base._ground.height(at.x, at.z)
	base._root.add_child(root)
	var kit := Kit.new()
	kit.box(Vector3(0, 0.08, 0), Vector3(1.8, 0.1, 1.1), WOOD_DARK, Basis.IDENTITY, 0.02)
	for row in 3:
		for i in 4:
			var x := -0.6 + float(i) * 0.4
			kit.tube(Vector3(x, 0.22 + row * 0.22, -0.35), Vector3(x, 0.22 + row * 0.22, 0.35), 0.1, WOOD if (i + row) % 2 == 0 else WOOD.lightened(0.08), 8)
	if not base.solids_only:
		kit.commit(root, Kit.painted())
	var body := Look._body(root, "wood")
	Look._solid(body, Vector3(1.8, 0.9, 1.1), Vector3(0, 0.45, 0))
	root.set_meta(&"perk", "wood")


static func _raise_pumps(base: Node3D) -> void:
	var root := Node3D.new()
	root.name = "FuelDrum"
	var bay: int = base._bay_with("generator")
	var at := Catalog.bay_offset(bay) if bay >= 0 else Vector3(-3.2, 0.0, 3.2)
	at += Vector3(1.8, 0.0, 0.0).rotated(Vector3.UP, Catalog.bay_turn(bay) if bay >= 0 else 0.0)
	root.position = at + Vector3.UP * (base._tops[bay] if bay >= 0 else base._ground.height(at.x, at.z))
	base._root.add_child(root)
	var kit := Kit.new()
	kit.tube(Vector3(0, 0.0, 0), Vector3(0, 0.95, 0), 0.32, DRUM, 12)
	kit.tube(Vector3(0, 0.95, 0), Vector3(0, 1.02, 0), 0.34, STEEL_DARK, 12)
	kit.tube(Vector3(0.32, 0.7, 0), Vector3(0.7, 0.7, 0), 0.04, STEEL, 8)
	kit.box(Vector3(0.78, 0.55, 0), Vector3(0.12, 0.28, 0.18), STEEL, Basis.IDENTITY, 0.01)
	if not base.solids_only:
		kit.commit(root, Kit.painted())
	var body := Look._body(root, "metal")
	Look._solid(body, Vector3(0.7, 1.05, 0.7), Vector3(0, 0.52, 0))
	root.set_meta(&"perk", "pumps")


static func _raise_bench(base: Node3D) -> void:
	if base.tier_of("gunsmith") > 0:
		return  # The gunsmith bay is the bench.
	var root := Node3D.new()
	root.name = "Workbench"
	var at := Vector3(2.6, 0.0, 2.2)
	root.position = at + Vector3.UP * base._ground.span(at, Vector2(0.9, 0.5)).y
	base._root.add_child(root)
	var kit := Kit.new()
	kit.box(Vector3(0, 0.78, 0), Vector3(1.6, 0.08, 0.7), BENCH, Basis.IDENTITY, 0.02)
	for x: float in [-0.68, 0.68]:
		for z: float in [-0.26, 0.26]:
			kit.box(Vector3(x, 0.38, z), Vector3(0.08, 0.76, 0.08), WOOD_DARK, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0.4, 0.86, 0.1), Vector3(0.28, 0.08, 0.18), STEEL, Basis.IDENTITY, 0.01)
	if not base.solids_only:
		kit.commit(root, Kit.painted())
	var body := Look._body(root, "wood")
	Look._solid(body, Vector3(1.6, 0.86, 0.7), Vector3(0, 0.43, 0))
	root.set_meta(&"perk", "bench")


static func _raise_board(base: Node3D) -> void:
	var root := Node3D.new()
	root.name = "StatusBoard"
	var at := Vector3(-1.6, 0.0, 1.4)
	root.position = at + Vector3.UP * base._ground.height(at.x, at.z)
	base._root.add_child(root)
	var kit := Kit.new()
	kit.box(Vector3(0, 0.7, 0), Vector3(0.08, 1.4, 0.08), WOOD_DARK, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 1.25, 0.04), Vector3(0.7, 0.5, 0.04), Color("E8DCC0"), Basis.IDENTITY, 0.01)
	if not base.solids_only:
		kit.commit(root, Kit.painted())
	var body := Look._body(root, "wood")
	Look._solid(body, Vector3(0.7, 1.5, 0.2), Vector3(0, 0.75, 0))
	root.set_meta(&"perk", "board")
