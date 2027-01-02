extends RefCounted
## How a snap-grid frame looks and what of it is solid. Intact pieces of one material
## are one merged mesh. Far off, the small fittings hide and the shell stays.

const Frame := preload("res://scripts/player_bases/base_frame.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const DETAIL_NEAR := 72.0
const LIGHTS_MOST := 4


static func raise_all(ground: Ground, frame: Array, keeper: Node3D, lamps_on: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Frame"
	if frame.is_empty():
		return root
	var shell := Node3D.new()
	shell.name = "Shell"
	root.add_child(shell)
	var detail := Node3D.new()
	detail.name = "Detail"
	root.add_child(detail)
	if not Look.solids_only:
		_merge(shell, ground, frame, keeper)
	var lit := 0
	for i in frame.size():
		var row: Dictionary = frame[i]
		var spot: Array = Frame.spot_of(row)
		var at: Vector3 = spot[0]
		at.y += ground.height(at.x, at.z)
		var piece := Node3D.new()
		piece.name = "f%d" % i
		piece.position = at
		piece.rotation.y = spot[1]
		piece.set_meta(&"frame", i)
		root.add_child(piece)
		var worn: int = keeper.stage_of(Frame.part_of(i)) if keeper else 0
		_solid(piece, row, keeper, Frame.part_of(i), worn)
		if String(row["kind"]) == "lamp" and row.get("on") != false and worn < 2 and not Look.solids_only:
			lit += 1
			if lit <= LIGHTS_MOST and lamps_on:
				_lamp(detail, at + Vector3(0, 2.05, 0))
		if String(row["kind"]) in ["window", "port"] and worn < 2 and not Look.solids_only:
			_glass(detail, at, float(spot[1]), String(row["kind"]))
	return root


static func lod(root: Node3D, gap: float) -> void:
	var detail := root.get_node_or_null(^"Frame/Detail") as Node3D
	if detail:
		detail.visible = gap <= DETAIL_NEAR


static func _merge(shell: Node3D, ground: Ground, frame: Array, keeper: Node3D) -> void:
	var kits := {}
	for mat: String in Frame.MATS:
		var kit := Kit.new()
		kit.ground_shade = false
		kits[mat] = kit
	var wood := Kit.new()
	wood.ground_shade = false
	for i in frame.size():
		var row: Dictionary = frame[i]
		var worn: int = keeper.stage_of(Frame.part_of(i)) if keeper else 0
		var spot: Array = Frame.spot_of(row)
		var at: Vector3 = spot[0]
		at.y += ground.height(at.x, at.z)
		var turn := Basis(Vector3.UP, float(spot[1]))
		var kind := String(row["kind"])
		var mat := String(row.get("mat", "wood"))
		if kind in Frame.INSIDE:
			if worn < 2:
				_draw_inside(wood, kind, at, turn)
			continue
		var kit: Kit = kits.get(mat, kits["wood"])
		if worn >= 2:
			_draw_rubble(kit, kind, at, turn, mat)
		else:
			_draw_shell(kit, row, at, turn)
	for mat: String in kits:
		var kit: Kit = kits[mat]
		if kit._verts.is_empty():
			continue
		kit.commit(shell, Surface.painted())
	if not wood._verts.is_empty():
		wood.commit(shell, Surface.painted())


static func _tint(mat: String) -> Color:
	match mat:
		"sheet":
			return Look._paint(Look.STEEL, Surface.Kind.STEEL)
		"concrete":
			return Look._paint(Look.CONCRETE, Surface.Kind.FORMED)
		_:
			return Look._paint(Look.WOOD, Surface.Kind.WOOD)


static func _draw_shell(kit: Kit, row: Dictionary, at: Vector3, turn: Basis) -> void:
	var kind := String(row["kind"])
	var tint := _tint(String(row.get("mat", "wood")))
	var wide := Frame.CELL
	var tall := Frame.WALL_TALL
	var thick := Frame.WALL_THICK
	match kind:
		"floor":
			kit.box(at + Vector3(0, 0.06, 0), Vector3(wide - 0.04, 0.12, wide - 0.04), tint, Basis.IDENTITY, 0.02)
		"roof":
			kit.box(at + Vector3(0, Frame.STORY - 0.08, 0), Vector3(wide + 0.12, 0.14, wide + 0.12), tint, Basis.IDENTITY, 0.02)
		"stair":
			for step in Frame.STEPS:
				var top := Frame.FLOOR_TOP + Frame.STORY * float(step + 1) / float(Frame.STEPS)
				var along := -wide * 0.5 + (float(step) + 0.5) * wide / float(Frame.STEPS)
				kit.box(at + turn * Vector3(0, top * 0.5, along), Vector3(1.15, top, wide / float(Frame.STEPS) + 0.02), tint, turn, 0.01)
		"wall":
			kit.box(at + Vector3(0, tall * 0.5, 0), Vector3(wide, tall, thick), tint, turn, 0.02)
			_posts(kit, at, turn, tall)
		"door":
			kit.box(at + turn * Vector3(-0.72, tall * 0.5, 0), Vector3(0.52, tall, thick), tint, turn, 0.02)
			kit.box(at + turn * Vector3(0.72, tall * 0.5, 0), Vector3(0.52, tall, thick), tint, turn, 0.02)
			kit.box(at + Vector3(0, tall - 0.16, 0), Vector3(wide, 0.32, thick), tint, turn, 0.02)
			_posts(kit, at, turn, tall)
		"window":
			kit.box(at + Vector3(0, 0.52, 0), Vector3(wide, 1.04, thick), tint, turn, 0.02)
			kit.box(at + Vector3(0, tall - 0.28, 0), Vector3(wide, 0.56, thick), tint, turn, 0.02)
			kit.box(at + turn * Vector3(-0.78, 1.42, 0), Vector3(0.4, 0.78, thick), tint, turn, 0.02)
			kit.box(at + turn * Vector3(0.78, 1.42, 0), Vector3(0.4, 0.78, thick), tint, turn, 0.02)
			_posts(kit, at, turn, tall)
		"port":
			kit.box(at + Vector3(0, 0.62, 0), Vector3(wide, 1.24, thick), tint, turn, 0.02)
			kit.box(at + Vector3(0, tall - 0.42, 0), Vector3(wide, 0.84, thick), tint, turn, 0.02)
			kit.box(at + turn * Vector3(-0.62, 1.4, 0), Vector3(0.72, 0.32, thick), tint, turn, 0.02)
			kit.box(at + turn * Vector3(0.62, 1.4, 0), Vector3(0.72, 0.32, thick), tint, turn, 0.02)
			_posts(kit, at, turn, tall)
		"gate":
			_posts(kit, at, turn, tall)
			kit.box(at + Vector3(0, tall - 0.12, 0), Vector3(wide, 0.22, thick), tint, turn, 0.02)
			if row.get("on") != false:
				kit.box(at + Vector3(0, (tall - 0.22) * 0.5, 0), Vector3(wide - 0.28, tall - 0.28, thick * 0.7), tint, turn, 0.02)


static func _posts(kit: Kit, at: Vector3, turn: Basis, tall: float) -> void:
	var post := Look._paint(Look.STEEL_DARK, Surface.Kind.STEEL)
	for x: float in [-Frame.CELL * 0.5, Frame.CELL * 0.5]:
		kit.box(at + turn * Vector3(x, tall * 0.5, 0), Vector3(0.1, tall + 0.08, 0.1), post, turn, 0.01)


static func _draw_rubble(kit: Kit, kind: String, at: Vector3, turn: Basis, mat: String) -> void:
	var tint := _tint(mat).darkened(0.18)
	if kind in ["floor", "roof"]:
		kit.box(at + Vector3(0, 0.05, 0), Vector3(Frame.CELL * 0.7, 0.08, Frame.CELL * 0.55), tint, turn, 0.01)
		return
	kit.box(at + Vector3(0, 0.22, 0), Vector3(Frame.CELL * 0.8, 0.4, 0.28), tint, turn, 0.02)


static func _draw_inside(kit: Kit, kind: String, at: Vector3, turn: Basis) -> void:
	var wood := Look._paint(Look.WOOD, Surface.Kind.WOOD)
	var steel := Look._paint(Look.STEEL, Surface.Kind.STEEL)
	match kind:
		"store":
			kit.box(at + Vector3(0, 0.7, 0), Vector3(1.3, 1.4, 0.45), wood, turn, 0.02)
			kit.box(at + Vector3(0, 1.15, 0.02), Vector3(1.15, 0.06, 0.4), steel, turn, 0.0)
		"bench":
			kit.box(at + Vector3(0, 0.86, 0), Vector3(1.5, 0.08, 0.7), wood, turn, 0.015)
			for x: float in [-0.6, 0.6]:
				kit.box(at + turn * Vector3(x, 0.42, 0), Vector3(0.08, 0.84, 0.6), steel, turn, 0.01)
		"bed":
			kit.box(at + Vector3(0, 0.28, 0), Vector3(0.95, 0.22, 1.9), wood, turn, 0.02)
			kit.box(at + Vector3(0, 0.46, 0), Vector3(0.9, 0.14, 1.8), Look._paint(Look.CANVAS, Surface.Kind.CANVAS), turn, 0.01)
		"lamp":
			kit.box(at + Vector3(0, 1.05, 0), Vector3(0.08, 2.1, 0.08), steel, Basis.IDENTITY, 0.0)
			kit.box(at + Vector3(0, 2.12, 0), Vector3(0.22, 0.12, 0.22), Look._paint(Color("FFE9C0")), Basis.IDENTITY, 0.0)
		"bay":
			kit.box(at + Vector3(0, 0.04, 0), Vector3(1.7, 0.06, 1.7), Look._paint(Look.CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.01)


static func _solid(piece: Node3D, row: Dictionary, keeper: Node3D, key: String, worn: int) -> void:
	var kind := String(row["kind"])
	var body := Look._body(piece, "wood" if String(row.get("mat", "wood")) == "wood" else "metal", keeper, key)
	if worn >= 2:
		if kind in Frame.EDGES or kind in ["floor", "stair"]:
			Look._solid(body, Vector3(Frame.CELL * 0.7, 0.35, 0.3), Vector3(0, 0.18, 0))
		return
	match kind:
		"floor":
			Look._solid(body, Vector3(Frame.CELL, 0.12, Frame.CELL), Vector3(0, 0.06, 0))
		"roof":
			Look._solid(body, Vector3(Frame.CELL, 0.14, Frame.CELL), Vector3(0, Frame.STORY - 0.08, 0))
		"stair":
			for step in Frame.STEPS:
				var top := Frame.FLOOR_TOP + Frame.STORY * float(step + 1) / float(Frame.STEPS)
				var along := -Frame.CELL * 0.5 + (float(step) + 0.5) * Frame.CELL / float(Frame.STEPS)
				Look._solid(body, Vector3(1.15, top, Frame.CELL / float(Frame.STEPS) + 0.02), Vector3(0, top * 0.5, along))
		"wall":
			Look._solid(body, Vector3(Frame.CELL, Frame.WALL_TALL, Frame.WALL_THICK), Vector3(0, Frame.WALL_TALL * 0.5, 0))
		"door":
			Look._solid(body, Vector3(0.52, Frame.WALL_TALL, Frame.WALL_THICK), Vector3(-0.72, Frame.WALL_TALL * 0.5, 0))
			Look._solid(body, Vector3(0.52, Frame.WALL_TALL, Frame.WALL_THICK), Vector3(0.72, Frame.WALL_TALL * 0.5, 0))
			Look._solid(body, Vector3(Frame.CELL, 0.32, Frame.WALL_THICK), Vector3(0, Frame.WALL_TALL - 0.16, 0))
		"window":
			Look._solid(body, Vector3(Frame.CELL, 1.04, Frame.WALL_THICK), Vector3(0, 0.52, 0))
			Look._solid(body, Vector3(Frame.CELL, 0.56, Frame.WALL_THICK), Vector3(0, Frame.WALL_TALL - 0.28, 0))
			Look._solid(body, Vector3(0.4, 0.78, Frame.WALL_THICK), Vector3(-0.78, 1.42, 0))
			Look._solid(body, Vector3(0.4, 0.78, Frame.WALL_THICK), Vector3(0.78, 1.42, 0))
		"port":
			Look._solid(body, Vector3(Frame.CELL, 1.24, Frame.WALL_THICK), Vector3(0, 0.62, 0))
			Look._solid(body, Vector3(Frame.CELL, 0.84, Frame.WALL_THICK), Vector3(0, Frame.WALL_TALL - 0.42, 0))
			Look._solid(body, Vector3(0.72, 0.32, Frame.WALL_THICK), Vector3(-0.62, 1.4, 0))
			Look._solid(body, Vector3(0.72, 0.32, Frame.WALL_THICK), Vector3(0.62, 1.4, 0))
		"gate":
			Look._solid(body, Vector3(0.12, Frame.WALL_TALL, 0.12), Vector3(-Frame.CELL * 0.5, Frame.WALL_TALL * 0.5, 0))
			Look._solid(body, Vector3(0.12, Frame.WALL_TALL, 0.12), Vector3(Frame.CELL * 0.5, Frame.WALL_TALL * 0.5, 0))
			if row.get("on") != false:
				Look._solid(body, Vector3(Frame.CELL - 0.28, Frame.WALL_TALL - 0.2, Frame.WALL_THICK), Vector3(0, (Frame.WALL_TALL - 0.2) * 0.5, 0))
		"store", "bench", "bed":
			Look._solid(body, Vector3(1.2, 0.9, 0.7), Vector3(0, 0.45, 0))
		"lamp":
			Look._solid(body, Vector3(0.12, 2.1, 0.12), Vector3(0, 1.05, 0))
		"bay":
			Look._solid(body, Vector3(1.7, 0.08, 1.7), Vector3(0, 0.04, 0))


static func _glass(detail: Node3D, at: Vector3, yaw: float, kind: String) -> void:
	var pane := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.15, 0.72, 0.03) if kind == "window" else Vector3(0.55, 0.22, 0.03)
	pane.mesh = box
	pane.material_override = Look._coat("glass")
	pane.position = at + Vector3(0, 1.42 if kind == "window" else 1.4, 0)
	pane.rotation.y = yaw
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	detail.add_child(pane)


static func _lamp(detail: Node3D, at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.omni_range = 8.0
	light.light_energy = 1.1
	light.light_color = Color("FFE6B8")
	light.shadow_enabled = false
	detail.add_child(light)
