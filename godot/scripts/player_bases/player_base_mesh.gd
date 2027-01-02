extends RefCounted
## What a compound is made of. Every piece is one merged mesh and one lit one, kept for the next
## base that wants the same, and the walls are one mesh drawn many times: a whole compound with
## everything in it costs about twenty draws. What can be seen is what is solid.
##
## +z is the front of every piece, and y = 0 the top of the ground or the pad it stands on. What
## goes down past the ground is there for slopes.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const Part := preload("res://scripts/player_bases/base_part.gd")
const Rooms := preload("res://scripts/player_bases/player_base_rooms.gd")
const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const Plants := preload("res://scripts/player_bases/player_base_plants.gd")
const Talents := preload("res://scripts/player_bases/base_talents.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const STEEL := Color("59636E")
const STEEL_DARK := Color("333B44")
const RUBBER := Color("23272C")
const CONCRETE := Color("A8A59B")
const WOOD := Color("9A6B3E")
const HAZARD := Color("E8AE2C")
const OLIVE := Color("66704A")
const PALE := Color("8B95A2")  # Steel that hands polish.
const CANVAS := Color("C9B98F")
const RED := Color("C8443A")
const FREE := Color("3DDC97")

const PAD := 3.2
const PAD_UP := 0.12
const GARAGE := Vector2(4.4, 5.2)
const RAMP := 1.7  # In front of the garage, for wheels.
const DEEP := 2.4  # How far down footings go.
const PANEL := 4.0
const GAP := 3.4  # Between the posts of the gate.
const LEAF := GAP * 0.5
const MOST_KEPT := 140
const MAST_TALL := 7.4  # Of a siren.
const MAST := 3.5  # How high the guns of a turret sit, over the roofs of the workshops.

static var _kept: Dictionary[String, Dictionary] = {}
## On the dedicated server a base is only what somebody can walk into. player_base_compound.gd says
## so before it raises one.
static var solids_only := false
static var _lit: StandardMaterial3D
static var _earth: ShaderMaterial
static var _pane: StandardMaterial3D


## Let go of the meshes and paints, so nothing outlives the renderer at exit.
static func clear() -> void:
	_kept.clear()
	_lit = null
	_earth = null
	_pane = null


# Making and keeping

static func _paint(tint: Color, kind := Surface.Kind.STEEL) -> Color:
	return Surface.marked(tint, kind)


## The meshes of a piece by batch: "main" is painted, "lit" glows.
static func _piece(key: String, draw: Callable) -> Dictionary:
	if not _kept.has(key):
		if _kept.size() >= MOST_KEPT:
			_kept.clear()
		var kit := Kit.new()
		kit.ground_shade = false
		draw.call(kit)
		var holder := Node3D.new()
		var raw := {}
		for batch: String in kit._verts:
			raw[batch] = [kit._verts[batch], kit._normals[batch], kit._colors[batch]]
		var made := kit.commit(holder, null)
		var meshes := {}
		for batch: String in made:
			meshes[batch] = (made[batch] as MeshInstance3D).mesh
			# To join it with others later without asking the card for it.
			meshes[batch].set_meta(&"raw", raw[batch])
		holder.free()
		_kept[key] = meshes
	return _kept[key]


## One mesh in the space of `root` out of pieces that `_stand` put up under its children.
static func joined(root: Node3D, parts: Array[MeshInstance3D]) -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for part in parts:
		var raw: Array = part.mesh.get_meta(&"raw")
		var frame := part.transform
		var up := part.get_parent() as Node3D
		while up != root:
			frame = up.transform * frame
			up = up.get_parent()
		points.append_array(frame * (raw[0] as PackedVector3Array))
		normals.append_array(Transform3D(frame.basis, Vector3.ZERO) * (raw[1] as PackedVector3Array))
		colors.append_array(raw[2])
	var mesh := ArrayMesh.new()
	if points.is_empty():
		return mesh
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


static func _coat(batch: String) -> Material:
	if batch == "glass":
		if _pane == null:
			_pane = Kit.painted()
			_pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_pane.cull_mode = BaseMaterial3D.CULL_DISABLED
			_pane.roughness = 0.12
			_pane.metallic_specular = 0.7
		return _pane
	if batch != "lit":
		return Surface.painted()
	if _lit == null:
		_lit = Kit.glowing(1.35)
	return _lit


static func _stand(parent: Node3D, key: String, draw: Callable, shadow := true) -> void:
	if solids_only:
		return
	var meshes := _piece(key, draw)
	for batch: String in meshes:
		var vis := MeshInstance3D.new()
		vis.mesh = meshes[batch]
		vis.material_override = _coat(batch)
		if not shadow or batch != "main":
			vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if batch == "lit":
			vis.set_meta(&"lit", true)
		parent.add_child(vis)


static func _row(parent: Node3D, key: String, draw: Callable, spots: Array[Transform3D], shadow := true) -> void:
	if solids_only:
		return
	var meshes := _piece(key, draw)
	for batch: String in meshes:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = meshes[batch]
		many.instance_count = spots.size()
		for i in spots.size():
			many.set_instance_transform(i, spots[i])
		var vis := MultiMeshInstance3D.new()
		vis.multimesh = many
		vis.material_override = _coat(batch)
		if not shadow or batch != "main":
			vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(vis)


## `key` is for what can be broken, in the base `keeper`.
static func _body(parent: Node3D, surface := "metal", keeper: Node3D = null, key := "") -> StaticBody3D:
	var body := StaticBody3D.new() if keeper == null else Part.new()
	if keeper:
		body.base = keeper
		body.key = key
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface", surface)
	parent.add_child(body)
	return body


## The part of a station that is worked, without the roof and the walls round it.
static func machine_box(kind: String) -> AABB:
	match kind:
		"armory": return AABB(Vector3(-1.25, 0.0, -1.35), Vector3(2.5, 1.7, 0.9))
		"generator": return AABB(Vector3(-1.15, 0.0, -0.75), Vector3(2.3, 1.7, 1.5))
		"turret": return AABB(Vector3(-0.75, 0.0, -0.75), Vector3(1.5, MAST + 0.5, 1.5))
		"gunsmith": return AABB(Vector3(-1.2, 0.0, -0.74), Vector3(2.4, 2.0, 1.14))
		"vault": return AABB(Vector3(-0.9, 0.0, -0.7), Vector3(1.8, 1.9, 1.4))
		"garage": return AABB(Vector3(-1.85, 0.0, -2.6), Vector3(3.7, 1.6, 0.6))
	return AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 1.2, 1.2))


static func _solid(body: StaticBody3D, size: Vector3, at: Vector3, turn := 0.0, pitch := 0.0) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation = Vector3(pitch, turn, 0.0)
	body.add_child(shape)


static func _bolt(kit: Kit, at: Vector3, tint: Color, out := Vector3.BACK) -> void:
	kit.box(at + out * 0.015, Vector3.ONE * 0.06 - out.abs() * 0.03, tint, Basis.IDENTITY, 0.0)


# The yard and the pads

static func earth() -> ShaderMaterial:
	if _earth == null:
		_earth = ShaderMaterial.new()
		_earth.shader = preload("res://scripts/player_bases/base_yard.gdshader")
		_earth.render_priority = -1
	return _earth


static func raise_yard(ground: Ground) -> MeshInstance3D:
	var vis := MeshInstance3D.new()
	vis.name = "Yard"
	vis.mesh = ground.yard(Catalog.COMPOUND)
	vis.material_override = earth()
	vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return vis


## The pads of the ring, and the corners. `tops` is how high each stands, `garage` the bay that has
## the wide one, and `lots` what stands in each corner, "" for nothing yet.
static func raise_pads(tops: PackedFloat32Array, garage: int, trim: Color, lots: Array[String], open: Array = []) -> Node3D:
	var root := Node3D.new()
	root.name = "Bays"
	var body := _body(root, "stone")
	var spots: Array[Transform3D] = []
	for i in Catalog.RING:
		if i == garage:
			continue
		if not open.is_empty() and i not in open:
			continue
		var turn := Catalog.bay_turn(i)
		var at := Catalog.bay_offset(i) + Vector3.UP * tops[i]
		spots.append(Transform3D(Basis(Vector3.UP, turn), at))
		_solid(body, Vector3(PAD, DEEP, PAD), at + Vector3.DOWN * DEEP * 0.5, turn)
	_row(root, "pad|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_pad(kit, Vector2(PAD, PAD), trim), spots)
	var free: Array[Transform3D] = []
	var bare: Array[Transform3D] = []
	for k in lots.size():
		var i := Catalog.RING + k
		var at := Catalog.bay_offset(i) + Vector3.UP * tops[i]
		if lots[k] == "-":
			continue
		if lots[k] == "":
			(free if Catalog.is_lot(i) else bare).append(Transform3D(Basis.IDENTITY, at))
			continue
		var size := Vector2.ONE * (Catalog.PLOT_SIZE if i >= Catalog.PLOTS else Catalog.LOT_SIZE if lots[k] in ["home", "bunkhouse"] else 3.7)
		_solid(body, Vector3(size.x, DEEP, size.y), at + Vector3.DOWN * DEEP * 0.5)
		var slab := Node3D.new()
		slab.position = at
		root.add_child(slab)
		_stand(slab, "slab|%s" % size.x, func(kit: Kit) -> void: kit.box(Vector3(0, -DEEP * 0.5 - 0.005, 0), Vector3(size.x, DEEP, size.y), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.05))
	if not free.is_empty():
		_row(root, "lot", func(kit: Kit) -> void: Rooms.draw_lot(kit, Catalog.LOT_SIZE * 0.5), free, false)
	if not bare.is_empty():
		_row(root, "plot", func(kit: Kit) -> void: Plants.draw_plot(kit, Catalog.PLOT_SIZE * 0.5), bare, false)
	return root


## A slope of concrete in front of a door that stands higher than the ground. Its top edge is where
## it is put, and it goes down by `drop` toward +z.
static func raise_ramp(wide: float, drop: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Ramp"
	var long := drop * 2.1
	_stand(root, "ramp|%.2f|%.1f" % [wide, drop], func(kit: Kit) -> void:
		var stone := _paint(CONCRETE, Surface.Kind.FORMED)
		var half := wide * 0.5
		kit.quad(Vector3(-half, 0, 0), Vector3(half, 0, 0), Vector3(half, -drop, long), Vector3(-half, -drop, long), Vector3.UP, stone)
		kit.quad(Vector3(-half, -drop, long), Vector3(half, -drop, long), Vector3(half, -drop - 0.6, long), Vector3(-half, -drop - 0.6, long), Vector3.BACK, stone)
		for side: float in [-1.0, 1.0]:
			kit.quad(Vector3(side * half, 0, 0), Vector3(side * half, -drop, long), Vector3(side * half, -drop - 0.6, long), Vector3(side * half, -drop - 0.6, 0), Vector3(side, 0, 0), stone.darkened(0.08))
		for k in floori(long / 0.45):
			kit.box(Vector3(0, -(k + 0.6) * 0.45 / 2.1 + 0.012, (k + 0.6) * 0.45), Vector3(wide - 0.3, 0.02, 0.06), stone.darkened(0.25), Basis(Vector3.RIGHT, atan(1.0 / 2.1)), 0.0), false)
	var hull := PackedVector3Array()
	for x: float in [-wide * 0.5, wide * 0.5]:
		for spot: Vector2 in [Vector2.ZERO, Vector2(-drop, long), Vector2(-drop - 0.6, 0.0), Vector2(-drop - 0.6, long)]:
			hull.append(Vector3(x, spot.x, spot.y))
	var slope := ConvexPolygonShape3D.new()
	slope.points = hull
	var shape := CollisionShape3D.new()
	shape.shape = slope
	_body(root, "stone").add_child(shape)
	return root


static func _draw_pad(kit: Kit, size: Vector2, trim: Color) -> void:
	var stone := _paint(CONCRETE, Surface.Kind.AGED)
	var half := size * 0.5
	kit.box(Vector3(0, -DEEP * 0.5, 0), Vector3(size.x, DEEP, size.y), stone, Basis.IDENTITY, 0.06)
	# A steel edge let into the slab, and painted corners.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * (half.x - 0.2), 0.004, 0), Vector3(0.07, 0.012, size.y - 0.4), _paint(STEEL), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 0.004, side * (half.y - 0.2)), Vector3(size.x - 0.4, 0.012, 0.07), _paint(STEEL), Basis.IDENTITY, 0.0)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(side * (half.x - 0.48), 0.006, way * (half.y - 0.32)), Vector3(0.46, 0.014, 0.12), trim, Basis.IDENTITY, 0.0)
			kit.box(Vector3(side * (half.x - 0.32), 0.006, way * (half.y - 0.48)), Vector3(0.12, 0.014, 0.46), trim, Basis.IDENTITY, 0.0)


# The core and what comes with it

static func raise_core(trim: Color, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "BaseCore"
	_stand(root, "core|%s|%s" % [trim.to_html(), accent.to_html()], func(kit: Kit) -> void: _draw_core(kit, trim, accent))
	var body := _body(root)
	_solid(body, Vector3(1.5, 1.7, 1.5), Vector3(0, 0.85, 0))
	var foot := CollisionShape3D.new()
	var drum := CylinderShape3D.new()
	drum.radius = 1.15
	drum.height = 1.0
	foot.shape = drum
	foot.position.y = 0.22 - 0.5
	body.add_child(foot)
	var lamp := OmniLight3D.new()
	lamp.name = "CoreLamp"
	lamp.light_color = accent
	lamp.light_energy = 1.6
	lamp.omni_range = 13.0
	lamp.shadow_enabled = false
	lamp.position = Vector3(0, 2.6, 0)
	root.add_child(lamp)
	var alarm := Node3D.new()
	alarm.name = "Alarm"
	alarm.position = Vector3(-0.32, 1.72, -0.28)
	root.add_child(alarm)
	_stand(alarm, "alarm", func(kit: Kit) -> void:
		kit.tube(Vector3.ZERO, Vector3(0, 0.06, 0), 0.13, _paint(STEEL_DARK), 10)
		kit.tube(Vector3(0, 0.06, 0), Vector3(0, 0.22, 0), 0.1, _paint(RED, Surface.Kind.PLAIN), 10, 0.07))
	return root


static func _draw_core(kit: Kit, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var coat := trim
	kit.tube(Vector3(0, -DEEP, 0), Vector3(0, 0.16, 0), 1.15, _paint(CONCRETE, Surface.Kind.AGED), 16)
	kit.tube(Vector3(0, 0.16, 0), Vector3(0, 0.22, 0), 1.12, _paint(CONCRETE, Surface.Kind.AGED), 16, 1.05)
	kit.tube(Vector3(0, 0.22, 0), Vector3(0, 0.34, 0), 0.9, dark, 16, 0.78)
	kit.tube(Vector3(0, 0.34, 0), Vector3(0, 1.46, 0), 0.6, steel, 12)
	kit.tube(Vector3(0, 1.46, 0), Vector3(0, 1.58, 0), 0.72, coat, 12)
	kit.tube(Vector3(0, 1.58, 0), Vector3(0, 1.72, 0), 0.72, dark, 12, 0.4)
	for k in 4:
		var turn := Basis(Vector3.UP, TAU * k / 4.0)
		var slant := Basis(Vector3.UP, TAU * (k + 0.5) / 4.0)
		# A screen on every side, between four painted ribs.
		kit.box(turn * Vector3(0, 0.98, 0.6), Vector3(0.66, 0.74, 0.16), dark, turn, 0.03)
		kit.box(slant * Vector3(0, 0.84, 0.66), Vector3(0.2, 1.2, 0.2), coat, slant, 0.03)
		kit.box(slant * Vector3(0, 0.3, 0.86), Vector3(0.26, 0.16, 0.36), steel, slant, 0.03)
		kit.batch = "lit"
		kit.box(turn * Vector3(0, 1.06, 0.685), Vector3(0.5, 0.4, 0.012), accent.darkened(0.55), turn, 0.0)
		for n in 4:
			kit.box(turn * Vector3(-0.15 + n * 0.1, 0.93 + 0.03 * ((n * 7 + k) % 4), 0.694), Vector3(0.06, 0.1 + 0.06 * ((n * 7 + k) % 4), 0.01), accent, turn, 0.0)
		kit.box(turn * Vector3(0, 1.2, 0.694), Vector3(0.4, 0.03, 0.01), accent.lightened(0.4), turn, 0.0)
		kit.batch = "main"
		for n in 3:
			kit.box(turn * Vector3(-0.16 + n * 0.16, 0.74, 0.69), Vector3(0.09, 0.05, 0.03), [coat, steel, _paint(RED)][n], turn, 0.0)
	kit.tube(Vector3(0.2, 1.7, 0), Vector3(0.2, 2.9, 0), 0.022, dark, 6)
	kit.tube(Vector3(-0.16, 1.7, 0.1), Vector3(-0.16, 2.3, 0.1), 0.016, dark, 6)
	for k in 3:
		kit.box(Vector3(0.2, 2.25 + k * 0.2, 0), Vector3(0.5 - k * 0.12, 0.02, 0.02), dark, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.tube(Vector3(0, 1.4, 0), Vector3(0, 1.45, 0), 0.63, accent, 12, -1.0, false)
	kit.box(Vector3(0.2, 2.93, 0), Vector3.ONE * 0.07, accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"


## What the compound rank puts round the core: a camp, then a radio mast, then a vault hatch.
## Walls of that rank are raised with the rest of the perimeter.
static func raise_rank(rank: int, trim: Color, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "RankLook"
	if rank <= 2:
		var camp := Node3D.new()
		camp.name = "Camp"
		root.add_child(camp)
		_stand(camp, "camp|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_camp(kit, trim))
		var body := _body(camp, "wood")
		_solid(body, Vector3(3.1, 2.15, 2.8), Vector3(-3.3, 1.05, 2.5))
		_solid(body, Vector3(1.45, 1.05, 1.05), Vector3(-2.5, 0.52, -2.5))
		var fire := OmniLight3D.new()
		fire.name = "Campfire"
		fire.light_color = Color("FFB15A")
		fire.light_energy = 1.35
		fire.omni_range = 8.0
		fire.shadow_enabled = false
		fire.position = Vector3(2.7, 0.55, 2.3)
		camp.add_child(fire)
	if rank >= 4:
		var radio := Node3D.new()
		radio.name = "RadioTower"
		radio.position = Vector3(-4.4, 0.0, -3.6)
		root.add_child(radio)
		_stand(radio, "radio|%s|%s" % [trim.to_html(), accent.to_html()], func(kit: Kit) -> void: _draw_radio(kit, trim, accent))
		var mast := _body(radio)
		_solid(mast, Vector3(0.7, 10.2, 0.7), Vector3(0, 5.1, 0))
		var posts := Node3D.new()
		posts.name = "WatchPosts"
		root.add_child(posts)
		_stand(posts, "watch|%s|%s" % [trim.to_html(), accent.to_html()], func(kit: Kit) -> void: _draw_watch_posts(kit, trim, accent))
		var cover := _body(posts)
		for corner: Vector3 in [Vector3(15.4, 0.0, 15.4), Vector3(-15.4, 0.0, 15.4), Vector3(15.4, 0.0, -15.4), Vector3(-15.4, 0.0, -15.4)]:
			_solid(cover, Vector3(0.7, 2.4, 0.7), corner + Vector3(0, 1.2, 0))
	if rank >= 5:
		var hatch := Node3D.new()
		hatch.name = "VaultHatch"
		hatch.position = Vector3(0.0, 0.0, 3.4)
		root.add_child(hatch)
		_stand(hatch, "hatch|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_hatch(kit, trim))
		var lid := _body(hatch, "stone")
		_solid(lid, Vector3(2.9, 0.34, 2.9), Vector3(0, 0.17, 0))
	return root


static func _draw_camp(kit: Kit, trim: Color) -> void:
	var canvas := _paint(CANVAS, Surface.Kind.PLAIN)
	var wood := _paint(WOOD, Surface.Kind.AGED)
	var dark := _paint(STEEL_DARK)
	var hide := trim.darkened(0.15)
	# Tent: two canvas slopes on a ridge pole, with a door flap.
	kit.tube(Vector3(-3.3, 0.08, 1.2), Vector3(-3.3, 0.08, 3.8), 0.06, wood, 6)
	kit.tube(Vector3(-3.3, 2.05, 2.5), Vector3(-3.3, 2.05, 2.5), 0.05, wood, 6)
	kit.tube(Vector3(-4.7, 0.06, 2.5), Vector3(-3.3, 2.05, 2.5), 0.04, wood, 5)
	kit.tube(Vector3(-1.9, 0.06, 2.5), Vector3(-3.3, 2.05, 2.5), 0.04, wood, 5)
	kit.box(Vector3(-4.0, 1.02, 2.5), Vector3(0.1, 1.95, 2.55), canvas, Basis(Vector3.FORWARD, 0.62), 0.02)
	kit.box(Vector3(-2.6, 1.02, 2.5), Vector3(0.1, 1.95, 2.55), canvas, Basis(Vector3.FORWARD, -0.62), 0.02)
	kit.box(Vector3(-3.3, 0.88, 3.72), Vector3(0.9, 1.45, 0.05), hide, Basis.IDENTITY, 0.01)
	# Campfire: stones, two logs, a low flame.
	for n in 7:
		var turn := TAU * n / 7.0
		kit.box(Vector3(2.7 + cos(turn) * 0.55, 0.1, 2.3 + sin(turn) * 0.55), Vector3(0.24, 0.18, 0.18), _paint(CONCRETE, Surface.Kind.AGED), Basis(Vector3.UP, turn), 0.02)
	kit.tube(Vector3(2.28, 0.14, 2.12), Vector3(3.12, 0.2, 2.48), 0.07, wood, 6)
	kit.tube(Vector3(2.36, 0.16, 2.52), Vector3(3.08, 0.14, 2.1), 0.065, wood, 6)
	kit.batch = "lit"
	kit.box(Vector3(2.7, 0.38, 2.3), Vector3(0.32, 0.42, 0.32), Color("FF8A2A"), Basis.IDENTITY, 0.0)
	kit.box(Vector3(2.7, 0.68, 2.3), Vector3(0.18, 0.32, 0.18), Color("FFD27A"), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	# Stash crate: boards, iron straps, a lid that stays shut.
	kit.box(Vector3(-2.5, 0.48, -2.5), Vector3(1.35, 0.92, 1.0), wood, Basis.IDENTITY, 0.03)
	kit.box(Vector3(-2.5, 0.98, -2.5), Vector3(1.44, 0.1, 1.08), wood.darkened(0.12), Basis.IDENTITY, 0.02)
	kit.box(Vector3(-2.5, 0.48, -2.02), Vector3(1.38, 0.1, 0.06), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-2.5, 0.48, -2.98), Vector3(1.38, 0.1, 0.06), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-1.88, 0.62, -2.5), Vector3(0.1, 0.12, 0.14), _paint(HAZARD), Basis.IDENTITY, 0.0)


static func _draw_radio(kit: Kit, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.22, 0), 0.55, _paint(CONCRETE, Surface.Kind.AGED), 10)
	kit.tube(Vector3(0, 0.22, 0), Vector3(0, 9.8, 0), 0.11, steel, 8, 0.07)
	for k in 4:
		var y := 2.4 + k * 1.7
		kit.box(Vector3(0, y, 0), Vector3(1.45 - k * 0.14, 0.06, 0.06), dark, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, y, 0), Vector3(0.06, 0.06, 1.45 - k * 0.14), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.34, 1.25, 0), Vector3(0.5, 0.65, 0.34), trim, Basis.IDENTITY, 0.02)
	kit.batch = "lit"
	kit.box(Vector3(0, 9.9, 0), Vector3.ONE * 0.16, accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"


static func _draw_watch_posts(kit: Kit, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	for corner: Vector3 in [Vector3(15.4, 0.0, 15.4), Vector3(-15.4, 0.0, 15.4), Vector3(15.4, 0.0, -15.4), Vector3(-15.4, 0.0, -15.4)]:
		kit.tube(corner + Vector3(0, 0.05, 0), corner + Vector3(0, 2.35, 0), 0.12, steel, 6)
		kit.box(corner + Vector3(0, 2.42, 0), Vector3(0.85, 0.1, 0.85), trim, Basis.IDENTITY, 0.02)
		kit.box(corner + Vector3(0, 1.15, 0), Vector3(0.55, 0.08, 0.55), dark, Basis.IDENTITY, 0.0)
		kit.batch = "lit"
		kit.box(corner + Vector3(0, 2.52, 0), Vector3.ONE * 0.12, accent, Basis.IDENTITY, 0.0)
		kit.batch = "main"


static func _draw_hatch(kit: Kit, trim: Color) -> void:
	var stone := _paint(CONCRETE, Surface.Kind.FORMED)
	var steel := _paint(STEEL)
	kit.box(Vector3(0, 0.08, 0), Vector3(3.05, 0.16, 3.05), stone, Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, 0.2, 0), Vector3(2.4, 0.12, 2.4), steel, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.28, 0), Vector3(0.7, 0.05, 0.14), trim, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.92, 0.26, 0), Vector3(0.12, 0.08, 0.12), _paint(STEEL_DARK), Basis.IDENTITY, 0.0)


## A cot on duckboards.
static func raise_bunk(trim: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "RespawnBunk"
	_stand(root, "bunk|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_bunk(kit, trim, true))
	_solid(_body(root, "wood"), Vector3(2.0, 0.55, 0.9), Vector3(0, 0.28, 0))
	return root


## What the first survivor sleeps on, before there is a bunkhouse: a mat, a sleeping bag and a pack
## for a pillow, with the head at +x.
## A scaffold to look over the wall from: planks as high as `high`, a rail and a ladder at the back.
static func raise_perch(high: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Perch"
	_stand(root, "perch|%.2f" % high, func(kit: Kit) -> void:
		var wood := _paint(WOOD, Surface.Kind.WOOD)
		var dark := _paint(WOOD.darkened(0.2), Surface.Kind.WOOD)
		for x: float in [-0.62, 0.62]:
			for z: float in [-0.42, 0.42]:
				kit.box(Vector3(x, high * 0.5 - 0.15, z), Vector3(0.09, high + 0.2, 0.09), wood, Basis.IDENTITY, 0.0)
			kit.box(Vector3(x, high * 0.5, 0), Vector3(0.05, 0.1, 1.0), dark, Basis(Vector3.RIGHT, atan2(high, 0.84) * 0.6), 0.0)
		for k in 4:
			kit.box(Vector3(0, high - 0.03, -0.375 + k * 0.25), Vector3(1.44, 0.06, 0.23), wood.lightened(0.05 * (k % 2)), Basis.IDENTITY, 0.01)
		for x: float in [-0.2, 0.2]:
			kit.box(Vector3(x, high * 0.5 + 0.1, -0.56), Vector3(0.06, high + 0.5, 0.06), dark, Basis.IDENTITY, 0.0)
		for k in ceili(high / 0.32):
			kit.tube(Vector3(-0.2, 0.25 + k * 0.32, -0.56), Vector3(0.2, 0.25 + k * 0.32, -0.56), 0.022, dark, 6))
	var body := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, high, 1.0)
	hull.shape = box
	hull.position.y = high * 0.5
	body.add_child(hull)
	root.add_child(body)
	return root


static func raise_bedroll() -> Node3D:
	var root := Node3D.new()
	root.name = "Bedroll"
	_stand(root, "bedroll", func(kit: Kit) -> void:
		var bag := _paint(Color("55683F"), Surface.Kind.CANVAS)
		kit.box(Vector3(0, 0.02, 0), Vector3(2.0, 0.05, 0.84), _paint(Color("4B5563"), Surface.Kind.CANVAS), Basis.IDENTITY, 0.02)
		kit.box(Vector3(-0.2, 0.075, 0), Vector3(1.5, 0.1, 0.72), bag, Basis.IDENTITY, 0.045)
		kit.box(Vector3(0.5, 0.09, 0), Vector3(0.2, 0.1, 0.74), bag.lightened(0.25), Basis.IDENTITY, 0.045)
		kit.pillow(Vector3(0.78, 0.13, 0), Vector3(0.34, 0.22, 0.5), _paint(Color("7A5A3A"), Surface.Kind.CANVAS))
		kit.tube(Vector3(0.7, 0.0, 0.66), Vector3(0.7, 0.2, 0.66), 0.06, _paint(STEEL), 8))
	return root


static func _draw_bunk(kit: Kit, trim: Color, outside: bool) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	for x: float in [-0.92, 0.92]:
		for z: float in [-0.4, 0.4]:
			var high := 0.84 if x > 0.0 else 0.52
			var deep := 1.1 if outside else 0.0
			kit.box(Vector3(x, (high - deep) * 0.5, z), Vector3(0.1, high + deep, 0.1), wood, Basis.IDENTITY, 0.02)
			kit.tube(Vector3(x, high, z), Vector3(x, high + 0.05, z), 0.062, wood.darkened(0.15), 10, 0.03)
	for z: float in [-0.42, 0.42]:
		kit.box(Vector3(0, 0.3, z), Vector3(1.8, 0.14, 0.05), wood, Basis.IDENTITY, 0.0)
	# Two boards and a rail at the head, one board at the foot.
	for y: float in [0.46, 0.64]:
		kit.box(Vector3(0.93, y, 0), Vector3(0.04, 0.14, 0.74), wood.darkened(0.06), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.93, 0.78, 0), Vector3(0.07, 0.07, 0.74), wood, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.92, 0.42, 0), Vector3(0.04, 0.16, 0.74), wood.darkened(0.06), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.44, 0), Vector3(1.78, 0.17, 0.78), CANVAS, Basis.IDENTITY, 0.06)
	# The blanket lies over the mattress and hangs down both sides, folded back at the pillow.
	var fold: Array[Vector2] = [Vector2(-0.475, 0.24), Vector2(-0.465, 0.42), Vector2(-0.43, 0.515), Vector2(-0.34, 0.555), Vector2(0.0, 0.575), Vector2(0.34, 0.555), Vector2(0.43, 0.515), Vector2(0.465, 0.42), Vector2(0.475, 0.24)]
	for part: Array in [[-0.86, 0.3, 0.0, trim.darkened(0.12)], [0.26, 0.46, 0.018, trim.lightened(0.25)]]:
		for k in fold.size() - 1:
			var a: Vector2 = fold[k] * (1.0 + part[2])
			var b: Vector2 = fold[k + 1] * (1.0 + part[2])
			var out := Vector3(0, b.x - a.x, a.y - b.y)
			kit.quad(Vector3(part[0], a.y, a.x), Vector3(part[1], a.y, a.x), Vector3(part[1], b.y, b.x), Vector3(part[0], b.y, b.x), out, part[3])
			for edge: Array in [[part[0], Vector3.LEFT], [part[1], Vector3.RIGHT]]:
				kit.quad(Vector3(edge[0], a.y, a.x), Vector3(edge[0], b.y, b.x), Vector3(edge[0], b.y * 0.9, b.x * 0.9), Vector3(edge[0], a.y * 0.9, a.x * 0.9), edge[1], part[3].darkened(0.1))
	kit.pillow(Vector3(0.67, 0.585, 0), Vector3(0.4, 0.18, 0.64), Color("EFE8D8"))
	if not outside:
		return
	# Duckboards to keep it off the mud. Nothing goes over it, where it would hide the player.
	for k in 9:
		kit.box(Vector3(-1.2 + k * 0.3, 0.02, 0.08), Vector3(0.26, 0.06, 1.5), wood.darkened(0.05 * (k % 3)), Basis.IDENTITY, 0.0)
	for z: float in [-0.5, 0.66]:
		kit.box(Vector3(0, -0.2, z), Vector3(2.7, 0.4, 0.1), wood.darkened(0.2), Basis.IDENTITY, 0.0)


## What a skill path of the clan put up here, see base_talents.gd.
static func raise_talent(path: String, rank: int, trim: Color) -> Node3D:
	var root := Node3D.new()
	root.name = String(Talents.TITLES[path]).replace(" ", "")
	_stand(root, "talent|%s|%d|%s" % [path, rank, trim.to_html()], func(kit: Kit) -> void: Talents.draw(kit, path, rank, trim, func(tint: Color, wood := false) -> Color: return _paint(tint, Surface.Kind.WOOD if wood else Surface.Kind.STEEL)))
	var body := _body(root, "wood" if path == "fighter" else "metal")
	for part: Array in Talents.solids(path):
		_solid(body, part[0], part[1])
	return root


static func raise_banner(trim: Color, accent: Color, tag: String) -> Node3D:
	var root := Node3D.new()
	root.name = "ClanBanner"
	_stand(root, "banner|%s|%s" % [trim.to_html(), accent.to_html()], func(kit: Kit) -> void: _draw_banner(kit, trim, accent))
	if tag != "":
		for side: float in [-1.0, 1.0]:
			var letters := Label3D.new()
			letters.text = tag
			letters.font_size = 96
			letters.pixel_size = 0.0042
			letters.outline_size = 0
			letters.modulate = Color("20262E") if trim.get_luminance() > 0.35 else Color("FFF3E6")
			letters.double_sided = false
			letters.position = Vector3(0.86, 3.24, side * 0.1)
			letters.rotation.y = 0.0 if side > 0.0 else PI
			letters.visibility_range_end = 60.0
			root.add_child(letters)
	root.set_meta("tag", tag)
	return root


static func _draw_banner(kit: Kit, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	kit.tube(Vector3(0, -DEEP * 0.5, 0), Vector3(0, 0.16, 0), 0.28, _paint(CONCRETE, Surface.Kind.AGED), 10)
	kit.tube(Vector3(0, 0.16, 0), Vector3(0, 3.95, 0), 0.05, steel, 8, 0.035)
	kit.box(Vector3(0, 4.0, 0), Vector3.ONE * 0.13, _paint(accent), Basis(Vector3.UP, PI * 0.25), 0.03)
	for k in 8:
		var x0 := 0.05 + k * 0.2
		var x1 := x0 + 0.2
		var z0 := 0.07 * sin(k * 0.9) * k / 8.0
		var z1 := 0.07 * sin((k + 1) * 0.9) * (k + 1) / 8.0
		for band: Array in [[2.76, 2.9, accent], [2.9, 3.62, trim], [3.62, 3.76, accent]]:
			for facing: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
				kit.quad(Vector3(x0, band[0], z0), Vector3(x1, band[0], z1), Vector3(x1, band[1], z1), Vector3(x0, band[1], z0), facing, band[2])


# The stations

static func raise_station(kind: String, tier: int, trim: Color, accent: Color, keeper: Node3D = null, part := "", branch := "") -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	var t := clampi(tier, 1, 5)
	var key := "%s|%d|%s|%s|%s" % [kind, t, trim.to_html(), accent.to_html(), branch]
	var body := _body(root, "metal", keeper, part)
	if Rooms.has_shop(kind):
		_stand(root, "shop|" + key, func(kit: Kit) -> void: Rooms.draw_shop(kit, kind, t, trim, accent))
	var deck := Catalog.tier_stat("tower", "deck", t)
	var built := Rooms.solids(kind, t, deck)
	for wall: Array in built["walls"]:
		_solid(body, wall[0], wall[1], 0.0, wall[2])
	if not built["plain"].is_empty():
		var plain := _body(root, "wood" if kind in ["home", "bunkhouse"] else "metal")
		for slab: Array in built["plain"]:
			_solid(plain, slab[0], slab[1], 0.0, slab[2])
	match kind:
		"home":
			body.set_meta(&"surface", "wood" if t < 3 else "stone")
			_stand(root, key, func(kit: Kit) -> void:
				Rooms.draw_home(kit, t, trim, accent)
				kit.frame = Transform3D(Basis.IDENTITY, Vector3(-1.25, 0.0, -1.8))
				_draw_bunk(kit, trim, false)
				kit.frame = Transform3D.IDENTITY)
			_solid(_body(root, "stone"), Vector3(1.9, 1.4, 1.0), Vector3(Rooms.DOOR.x, -0.7, Rooms.HALF + 0.5))
			_raise_door(root, trim)
			if t > 1 and not solids_only:
				var fridge := Node3D.new()
				fridge.name = "FridgeDoor"
				fridge.position = Rooms.FRIDGE + Vector3(-Rooms.FRIDGE_SIZE.x * 0.5, 0.0, -Rooms.FRIDGE_SIZE.z * 0.5)
				root.add_child(fridge)
				_stand(fridge, "fridge_door", Rooms.draw_fridge_door)
		"bunkhouse":
			body.set_meta(&"surface", "wood")
			_stand(root, key, func(kit: Kit) -> void: Rooms.draw_bunkhouse(kit, t, trim, accent))
			_solid(_body(root, "stone"), Vector3(1.9, 1.4, 1.0), Vector3(Rooms.DOOR.x, -0.7, Rooms.HALF + 0.5))
			_raise_door(root, trim)
		"tower":
			_stand(root, key, func(kit: Kit) -> void: Rooms.draw_tower(kit, t, trim, deck))
			if t > 1:
				var beam := Node3D.new()
				beam.name = "Beam"
				beam.position.y = deck + 2.85
				root.add_child(beam)
				_stand(beam, "beam|%s|%s" % [trim.to_html(), accent.to_html()], func(kit: Kit) -> void: Rooms.draw_beam(kit, trim, accent))
		"armory":
			_stand(root, key, func(kit: Kit) -> void: Rooms.draw_armory(kit, t, trim, accent))
			_solid(body, Vector3(2.5, 1.0, 0.9), Vector3(0, 0.5, -0.9))
		"garden":
			body.set_meta(&"surface", "wood")
			_stand(root, "garden|%d" % t, func(kit: Kit) -> void: Plants.draw_garden(kit, t))
			for i in Farm.beds_of(kind, t):
				var box := Farm.bed_box(kind, i)
				_solid(body, box.size, box.get_center())
		"greenhouse":
			_stand(root, "greenhouse|%d|%s" % [t, trim.to_html()], func(kit: Kit) -> void: Plants.draw_greenhouse(kit, t, trim))
			for i in Farm.beds_of(kind, t):
				var box := Farm.bed_box(kind, i)
				_solid(body, box.size, box.get_center())
			for wall: Array in Plants.greenhouse_walls():
				_solid(body, wall[0], wall[1])
		"water":
			_stand(root, "water|%d|%s" % [t, trim.to_html()], func(kit: Kit) -> void: Plants.draw_water(kit, t, trim))
			for barrel: Vector3 in Plants.barrels(t):
				_solid(body, Vector3(0.62, 0.96, 0.62), barrel + Vector3.UP * 0.48)
			if t > 2:
				_solid(body, Vector3(0.4, 1.2, 0.4), Plants.PUMP + Vector3.UP * 0.6)
		"generator":
			_stand(root, key, func(kit: Kit) -> void: _draw_generator(kit, t, trim, accent))
			_solid(body, Vector3(2.3, 1.7, 1.5), Vector3(0, 0.85, 0))
		"turret":
			_stand(root, key, func(kit: Kit) -> void: _draw_nest(kit, t, trim))
			_solid(body, Vector3(1.5, 0.75, 1.5), Vector3(0, 0.37, 0))
			_solid(body, Vector3(0.5, MAST, 0.5), Vector3(0, MAST * 0.5, 0))
			var head := Node3D.new()
			head.name = "Head"
			head.position.y = MAST
			root.add_child(head)
			_stand(head, key + "|head", func(kit: Kit) -> void: _draw_gun(kit, t, trim, accent))
		"gunsmith":
			_stand(root, key, func(kit: Kit) -> void: _draw_bench(kit, t, trim, accent))
			_solid(body, Vector3(2.4, 1.0, 1.1), Vector3(0, 0.5, -0.15))
			_solid(body, Vector3(2.4, 2.0, 0.16), Vector3(0, 1.0, -0.66))
		"vault":
			_stand(root, key, func(kit: Kit) -> void: _draw_vault(kit, t, trim, accent))
			_solid(body, Vector3(1.8, 1.7 + 0.1 * t, 1.4), Vector3(0, 0.85 + 0.05 * t, 0))
			var door := Node3D.new()
			door.name = "VaultDoor"
			door.position = Vector3(-0.68, 0.0, 0.66)
			root.add_child(door)
			_stand(door, key + "|door", func(kit: Kit) -> void:
				kit.frame = Transform3D(Basis.IDENTITY, -door.position)
				_draw_vault_door(kit, t, trim, accent)
				kit.frame = Transform3D.IDENTITY)
		"garage":
			body.set_meta(&"surface", "stone")
			_stand(root, key, func(kit: Kit) -> void: _draw_garage(kit, t, trim, accent))
			_solid(body, Vector3(GARAGE.x, DEEP, GARAGE.y), Vector3(0, -DEEP * 0.5, 0))
			var slope := ConvexPolygonShape3D.new()
			var hull := PackedVector3Array()
			for x: float in [-GARAGE.x * 0.5, GARAGE.x * 0.5]:
				for spot: Vector2 in [Vector2(0.0, GARAGE.y * 0.5), Vector2(-RAMP * 0.35, GARAGE.y * 0.5 + RAMP), Vector2(-DEEP, GARAGE.y * 0.5), Vector2(-DEEP, GARAGE.y * 0.5 + RAMP)]:
					hull.append(Vector3(x, spot.x, spot.y))
			slope.points = hull
			var ramp := CollisionShape3D.new()
			ramp.shape = slope
			body.add_child(ramp)
			for side: float in [-1.0, 1.0]:
				_solid(body, Vector3(0.24, 2.7, 0.24), Vector3(side * 2.0, 1.35, -2.3))
			_solid(body, Vector3(0.62, 1.1, 0.5), Vector3(-1.5, 0.55, -2.3))
			_solid(body, Vector3(1.0, 1.0, 0.5), Vector3(1.25, 0.5, -2.3))
		_:
			_solid(body, Vector3(1.2, 1.2, 1.2), Vector3(0, 0.6, 0))
	if t > 3 or branch != "":
		_stand(root, "rise|" + key, func(kit: Kit) -> void: _draw_rise(kit, kind, t, branch, trim, accent))
	_stand(root, "board|" + key, func(kit: Kit) -> void: _draw_board(kit, t, branch, trim, accent))
	_solid(body, Vector3(0.42, 1.15, 0.08), Vector3(1.42, 0.72, 1.18))
	return root


## Extra real kit that comes with the later levels, and with a chosen branch.
static func _draw_rise(kit: Kit, kind: String, t: int, branch: String, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	if t > 3:
		kit.box(Vector3(-1.15, 0.18, 1.05), Vector3(0.55, 0.36, 0.4), dark, Basis.IDENTITY, 0.02)
		kit.box(Vector3(-1.15, 0.4, 1.05), Vector3(0.5, 0.08, 0.36), steel, Basis.IDENTITY, 0.0)
	if t > 4:
		kit.box(Vector3(1.15, 0.22, -1.05), Vector3(0.48, 0.44, 0.38), _paint(OLIVE), Basis.IDENTITY, 0.02)
		kit.batch = "lit"
		kit.box(Vector3(1.15, 0.46, -1.05), Vector3(0.28, 0.04, 0.08), accent, Basis.IDENTITY, 0.0)
		kit.batch = "main"
	match branch:
		"solar":
			for k in 3:
				kit.box(Vector3(-0.7 + k * 0.7, 2.55, -0.15), Vector3(0.62, 0.04, 1.15), Color("1C3A5A"), Basis(Vector3.RIGHT, -0.45), 0.0)
				kit.box(Vector3(-0.7 + k * 0.7, 2.28, 0.28), Vector3(0.06, 0.5, 0.06), steel, Basis.IDENTITY, 0.0)
		"fuel":
			kit.tube(Vector3(-1.05, 0.0, -0.85), Vector3(-1.05, 1.35, -0.85), 0.28, _paint(RED), 12)
			kit.tube(Vector3(-1.05, 1.35, -0.85), Vector3(-1.05, 1.48, -0.85), 0.3, dark, 12)
			kit.box(Vector3(-1.05, 0.7, -0.55), Vector3(0.08, 0.08, 0.4), steel, Basis.IDENTITY, 0.0)
		"ammo_press":
			kit.box(Vector3(0.95, 1.05, 0.15), Vector3(0.42, 0.08, 0.5), dark, Basis.IDENTITY, 0.0)
			for x: float in [0.8, 1.1]:
				kit.tube(Vector3(x, 1.08, 0.05), Vector3(x, 1.62, 0.05), 0.028, steel, 6)
			kit.box(Vector3(0.95, 1.62, 0.05), Vector3(0.4, 0.12, 0.24), _paint(OLIVE), Basis.IDENTITY, 0.02)
			for k in 3:
				kit.box(Vector3(-0.9 + k * 0.28, 1.08, 0.28), Vector3(0.22, 0.12, 0.16), _paint(HAZARD), Basis.IDENTITY, 0.0)
		"attachment_lab":
			kit.box(Vector3(-0.95, 1.55, -0.58), Vector3(0.7, 0.7, 0.06), steel, Basis.IDENTITY, 0.0)
			for k in 4:
				kit.box(Vector3(-1.15 + k * 0.14, 1.55, -0.54), Vector3(0.08, 0.28, 0.04), dark, Basis.IDENTITY, 0.0)
			kit.box(Vector3(0.9, 1.08, 0.22), Vector3(0.5, 0.16, 0.28), _paint(PALE), Basis.IDENTITY, 0.02)
		"vehicle_shop":
			kit.box(Vector3(0, 2.55, -0.4), Vector3(2.6, 0.12, 0.18), steel, Basis.IDENTITY, 0.02)
			kit.tube(Vector3(0, 2.5, -0.4), Vector3(0, 1.7, -0.4), 0.03, dark, 6)
			kit.box(Vector3(0, 1.62, -0.4), Vector3(0.28, 0.16, 0.22), _paint(HAZARD), Basis.IDENTITY, 0.02)
		"fuel_depot":
			for x: float in [-1.55, 1.55]:
				kit.tube(Vector3(x, 0.0, -1.7), Vector3(x, 1.55, -1.7), 0.32, _paint(RED), 12)
				kit.tube(Vector3(x, 1.55, -1.7), Vector3(x, 1.68, -1.7), 0.34, dark, 12)
		"vault":
			kit.box(Vector3(0, 2.15, -0.55), Vector3(1.7, 0.18, 1.2), steel, Basis.IDENTITY, 0.03)
			kit.box(Vector3(0, 1.05, -0.68), Vector3(1.86, 1.9, 0.08), dark, Basis.IDENTITY, 0.0)
		"trade_post":
			kit.box(Vector3(0, 0.92, 0.85), Vector3(1.7, 0.08, 0.55), _paint(WOOD, Surface.Kind.WOOD), Basis.IDENTITY, 0.02)
			kit.box(Vector3(-0.55, 0.46, 0.85), Vector3(0.1, 0.92, 0.1), steel, Basis.IDENTITY, 0.0)
			kit.box(Vector3(0.55, 0.46, 0.85), Vector3(0.1, 0.92, 0.1), steel, Basis.IDENTITY, 0.0)
			kit.box(Vector3(0.35, 1.05, 0.85), Vector3(0.28, 0.18, 0.22), _paint(HAZARD), Basis.IDENTITY, 0.02)
			kit.box(Vector3(-0.3, 1.08, 0.85), Vector3(0.34, 0.22, 0.26), _paint(OLIVE), Basis.IDENTITY, 0.02)


## The board at the bay that opens its upgrade sheet. A steel plate, a lamp, and the level.
static func _draw_board(kit: Kit, t: int, branch: String, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	kit.box(Vector3(1.42, 0.55, 1.18), Vector3(0.06, 1.1, 0.06), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(1.42, 1.05, 1.18), Vector3(0.42, 0.55, 0.05), steel, Basis.IDENTITY, 0.02)
	kit.box(Vector3(1.42, 1.05, 1.21), Vector3(0.36, 0.48, 0.02), trim.darkened(0.25), Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	for k in t:
		kit.box(Vector3(1.28 + k * 0.07, 1.18, 1.225), Vector3(0.05, 0.08, 0.01), accent, Basis.IDENTITY, 0.0)
	if branch != "":
		kit.box(Vector3(1.42, 0.9, 1.225), Vector3(0.28, 0.06, 0.01), accent.lightened(0.2), Basis.IDENTITY, 0.0)
	kit.batch = "main"


## What a farm piece looks like only changes with this.
static func growth_key(kind: String, tier: int, row: Dictionary) -> String:
	if kind == "water":
		return "water|%d|%d|%d" % [tier, ceili(float(row["water"]) / Farm.holds(tier) * 6.0), ceili(float(row["food"]) / Farm.BOWL * 4.0)]
	var words := PackedStringArray([kind, str(tier)])
	for bed: Array in row["beds"]:
		words.append("%d.%d.%d" % [bed[0], Farm.stage(bed), 1 if bed[2] > 0.0 else 0])
	for nip: float in row.get("nip", []):
		words.append(str(Farm.nipped(nip)))
	words.append("%s%s" % ["c" if row.get("cloth", false) else "", "w" if row.get("warm", false) else ""])
	return "|".join(words)


static func raise_growth(kind: String, tier: int, row: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Growth"
	_stand(root, "growth|" + growth_key(kind, tier, row), func(kit: Kit) -> void: Plants.draw_growth(kit, kind, tier, row))
	return root


static func _draw_generator(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var coat := _paint(Color("C48A2A"))
	for z: float in [-0.58, 0.58]:
		kit.box(Vector3(0, 0.1, z), Vector3(2.3, 0.2, 0.18), dark, Basis.IDENTITY, 0.03)
	kit.box(Vector3(-0.2, 0.78, 0), Vector3(1.8, 1.12, 1.24), coat, Basis.IDENTITY, 0.07)
	kit.box(Vector3(-0.2, 1.38, 0), Vector3(1.88, 0.1, 1.32), dark, Basis.IDENTITY, 0.03)
	# Louvres on both long sides, and the radiator with its fan at the end.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(-0.62, 0.82, side * 0.625), Vector3(0.78, 0.74, 0.03), dark, Basis.IDENTITY, 0.0)
		for k in 6:
			kit.box(Vector3(-0.62, 0.54 + k * 0.112, side * 0.65), Vector3(0.74, 0.05, 0.05), coat, Basis(Vector3.RIGHT, side * 0.6), 0.0)
	kit.box(Vector3(0.92, 0.78, 0), Vector3(0.44, 1.06, 1.16), dark, Basis.IDENTITY, 0.05)
	kit.tube(Vector3(1.12, 0.8, 0), Vector3(1.17, 0.8, 0), 0.46, steel, 16)
	kit.tube(Vector3(1.17, 0.8, 0), Vector3(1.18, 0.8, 0), 0.4, _paint(RUBBER, Surface.Kind.PLAIN), 16)
	for k in 6:
		var turn := Basis(Vector3.RIGHT, TAU * k / 6.0)
		kit.box(Vector3(1.185, 0.8, 0) + turn * Vector3(0, 0.2, 0), Vector3(0.02, 0.36, 0.1), steel, turn, 0.0)
	# The panel somebody reads: gauges, switches and what it pays.
	kit.box(Vector3(0.18, 0.92, 0.65), Vector3(0.62, 0.62, 0.1), steel, Basis.IDENTITY, 0.02)
	kit.batch = "lit"
	kit.box(Vector3(0.18, 1.06, 0.705), Vector3(0.48, 0.2, 0.012), accent.darkened(0.5), Basis.IDENTITY, 0.0)
	for k in t + 1:
		kit.box(Vector3(0.02 + k * 0.1, 1.06, 0.714), Vector3(0.06, 0.12, 0.01), accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"
	for k in 3:
		kit.tube(Vector3(0.02 + k * 0.16, 0.8, 0.7), Vector3(0.02 + k * 0.16, 0.8, 0.735), 0.045, [_paint(RED), _paint(HAZARD), dark][k], 8)
	kit.box(Vector3(-0.62, 0.3, 0.66), Vector3(0.7, 0.08, 0.02), HAZARD, Basis.IDENTITY, 0.0)
	# One more stack and one more tank on the roof for each tier.
	for k in t:
		var x := -0.92 + k * 0.32
		kit.tube(Vector3(x, 1.42, -0.3), Vector3(x, 2.05, -0.3), 0.09, steel, 10)
		kit.tube(Vector3(x, 2.05, -0.3), Vector3(x + 0.12, 2.2, -0.3), 0.09, steel, 10, 0.1)
		kit.tube(Vector3(x, 1.6, -0.3), Vector3(x, 1.86, -0.3), 0.13, dark, 10)
	kit.tube(Vector3(-0.98, 1.62, 0.3), Vector3(0.0 + 0.16 * t, 1.62, 0.3), 0.19, _paint(RED), 12)
	for x: float in [-0.8, -0.1]:
		kit.box(Vector3(x, 1.6, 0.3), Vector3(0.06, 0.42, 0.44), dark, Basis.IDENTITY, 0.0)


static func _draw_nest(kit: Kit, t: int, trim: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.3, 0), 0.62, _paint(CONCRETE, Surface.Kind.AGED), 12, 0.54)
	# A square mast of lattice, plated from the second tier on, with the cable up one side.
	kit.lattice(Vector3(0, 0.28, 0), Vector3(0, MAST - 0.24, 0), 0.5, 0.36, 0.04, steel, 5)
	if t > 1:
		kit.box(Vector3(0, 1.1, 0), Vector3(0.62, 1.5, 0.62), _paint(OLIVE), Basis.IDENTITY, 0.03)
		kit.box(Vector3(0, 1.1, 0), Vector3(0.66, 0.12, 0.66), dark, Basis.IDENTITY, 0.0)
	if t > 2:
		kit.box(Vector3(0, 2.4, 0), Vector3(0.54, 0.9, 0.54), _paint(OLIVE).darkened(0.08), Basis.IDENTITY, 0.03)
	kit.tube(Vector3(0.2, 0.3, 0.2), Vector3(0.14, MAST - 0.2, 0.14), 0.022, _paint(RUBBER, Surface.Kind.PLAIN), 5)
	kit.tube(Vector3(0, MAST - 0.26, 0), Vector3(0, MAST - 0.12, 0), 0.34, trim, 12)
	for k in 4:
		var way := Vector3(0, 0, 1).rotated(Vector3.UP, TAU * (k + 0.5) / 4.0)
		kit.tube(way * 0.56 + Vector3.UP * 0.3, way * 0.3 + Vector3.UP * 1.3, 0.045, dark, 6)
	# Sandbags round the foot, in the bond of a wall. They leave the back open to load it.
	for row in 2:
		for k in 11 if row == 0 else 9:
			var a := PI * 0.24 + (k + row * 0.5 + (0.5 if row else 0.0)) * PI * 1.52 / 10.0 + PI
			var out := Vector3(sin(a), 0, cos(a))
			kit.pillow(out * (1.12 - row * 0.03) + Vector3.UP * (0.13 + row * 0.23), Vector3(0.48, 0.27, 0.34), CANVAS.darkened(0.06 * ((k + row) % 3)), Basis(Vector3.UP, a), 10, 4)
	kit.box(Vector3(0.44, 0.44, -0.62), Vector3(0.44, 0.3, 0.26), _paint(OLIVE), Basis(Vector3.UP, 0.3), 0.02)
	if t > 1:
		kit.box(Vector3(-0.42, 0.44, -0.66), Vector3(0.44, 0.3, 0.26), _paint(OLIVE), Basis(Vector3.UP, -0.4), 0.02)


## The part that turns. The barrels look along +z.
static func _draw_gun(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	kit.box(Vector3(0, 0.14, -0.06), Vector3(0.4, 0.34, 0.66), steel, Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, 0.33, -0.1), Vector3(0.3, 0.08, 0.46), trim, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0.33, 0.1, -0.1), Vector3(0.26, 0.3, 0.42), _paint(OLIVE), Basis.IDENTITY, 0.03)
	for x: float in ([0.0] if t == 1 else [-0.1, 0.1]):
		kit.tube(Vector3(x, 0.14, 0.26), Vector3(x, 0.14, 0.98 + 0.1 * t), 0.034, dark, 8)
		kit.tube(Vector3(x, 0.14, 0.27), Vector3(x, 0.14, 0.62), 0.058, steel, 8)
		kit.tube(Vector3(x, 0.14, 0.9 + 0.1 * t), Vector3(x, 0.14, 1.02 + 0.1 * t), 0.05, dark, 8)
	if t > 2:
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.42, 0.16, 0.26), Vector3(0.46, 0.62, 0.05), _paint(OLIVE), Basis(Vector3.UP, side * 0.42), 0.0)
	kit.box(Vector3(-0.27, 0.2, 0.12), Vector3(0.14, 0.18, 0.28), dark, Basis.IDENTITY, 0.02)
	kit.batch = "lit"
	kit.tube(Vector3(-0.27, 0.22, 0.262), Vector3(-0.27, 0.22, 0.272), 0.05, accent, 8)
	kit.box(Vector3(0, 0.2, -0.4), Vector3(0.2, 0.04, 0.012), accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"


static func _draw_bench(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	var coat := _paint(OLIVE)
	kit.box(Vector3(0, 0.94, -0.1), Vector3(2.4, 0.1, 1.0), wood, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.86, -0.1), Vector3(2.3, 0.08, 0.92), dark, Basis.IDENTITY, 0.0)
	for x: float in [-1.1, 1.1]:
		for z: float in [-0.5, 0.3]:
			kit.box(Vector3(x, 0.42, z), Vector3(0.1, 0.84, 0.1), steel, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.2, -0.1), Vector3(2.2, 0.05, 0.8), steel, Basis.IDENTITY, 0.0)
	# Drawers on one side, and cases of rounds under the other.
	kit.box(Vector3(0.68, 0.52, -0.1), Vector3(0.7, 0.62, 0.8), coat, Basis.IDENTITY, 0.02)
	for k in 3:
		kit.box(Vector3(0.68, 0.32 + k * 0.2, 0.31), Vector3(0.62, 0.17, 0.02), coat.lightened(0.12), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0.68, 0.34 + k * 0.2, 0.335), Vector3(0.22, 0.025, 0.03), dark, Basis.IDENTITY, 0.0)
	for k in 2:
		kit.box(Vector3(-0.72 + k * 0.56, 0.36, -0.1), Vector3(0.46, 0.26, 0.56), _paint(OLIVE), Basis.IDENTITY, 0.02)
	# The board behind with the hand tools on it.
	kit.box(Vector3(0, 1.5, -0.66), Vector3(2.4, 1.06, 0.06), steel, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.02, -0.64), Vector3(2.46, 0.07, 0.12), coat, Basis.IDENTITY, 0.0)
	for x: float in [-1.16, 1.16]:
		kit.box(Vector3(x, 1.1, -0.66), Vector3(0.09, 2.0, 0.1), dark, Basis.IDENTITY, 0.0)
	for k in 5:
		var x := -0.98 + k * 0.17
		var long := 0.3 + 0.05 * (k % 3)
		kit.box(Vector3(x, 1.62, -0.61), Vector3(0.03, long, 0.02), dark, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x, 1.62 + long * 0.5, -0.61), Vector3(0.08, 0.07, 0.025), dark, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x, 1.62 - long * 0.36, -0.605), Vector3(0.045, 0.13, 0.03), _paint(RED if k % 2 else HAZARD), Basis.IDENTITY, 0.0)
	for row in 2:
		for k in 5:
			kit.box(Vector3(0.2 + k * 0.19, 1.3 + row * 0.2, -0.56), Vector3(0.16, 0.12, 0.14), [_paint(RED), _paint(HAZARD), coat][(k + row) % 3], Basis.IDENTITY, 0.0)
	# A vice, a mat to work on and a lamp over it.
	kit.box(Vector3(-0.86, 1.05, 0.2), Vector3(0.22, 0.12, 0.26), dark, Basis.IDENTITY, 0.02)
	kit.box(Vector3(-0.86, 1.16, 0.12), Vector3(0.24, 0.12, 0.06), steel, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.86, 1.16, 0.26), Vector3(0.24, 0.12, 0.06), steel, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(-0.86, 1.1, 0.3), Vector3(-0.86, 1.1, 0.46), 0.022, steel, 6)
	kit.box(Vector3(0.1, 0.996, 0.04), Vector3(1.2, 0.012, 0.5), _paint(Color("2F5E57"), Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0.1, 2.02, -0.62), Vector3(0.1, 2.22, -0.2), 0.022, dark, 6)
	kit.box(Vector3(0.1, 2.2, -0.12), Vector3(0.9, 0.06, 0.18), dark, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(0.1, 2.165, -0.12), Vector3(0.82, 0.014, 0.12), accent.lightened(0.4), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	# A press from the second tier on.
	if t > 1:
		kit.box(Vector3(0.94, 1.02, 0.0), Vector3(0.34, 0.06, 0.4), dark, Basis.IDENTITY, 0.0)
		for x: float in [0.82, 1.06]:
			kit.tube(Vector3(x, 1.04, -0.08), Vector3(x, 1.5, -0.08), 0.026, steel, 6)
		kit.box(Vector3(0.94, 1.5, -0.08), Vector3(0.34, 0.1, 0.2), coat, Basis.IDENTITY, 0.02)
		kit.tube(Vector3(0.94, 1.2, -0.08), Vector3(0.94, 1.5, -0.08), 0.05, dark, 8)


static func _draw_vault(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var coat := _paint(PALE)
	var tall := 1.7 + 0.1 * t
	var mid := tall * 0.5 + 0.03
	for x: float in [-0.74, 0.74]:
		for z: float in [-0.52, 0.52]:
			kit.box(Vector3(x, 0.05, z), Vector3(0.24, 0.1, 0.24), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, mid, -0.04), Vector3(1.8, tall - 0.08, 1.3), dark, Basis.IDENTITY, 0.09)
	for y: float in [0.16, tall - 0.12]:
		kit.box(Vector3(0, y, -0.04), Vector3(1.86, 0.12, 1.36), coat, Basis.IDENTITY, 0.03)
	# The door stands a little out of its frame, with bolts all round and a wheel to turn.
	kit.box(Vector3(0, mid, 0.62), Vector3(1.44, tall - 0.4, 0.08), steel, Basis.IDENTITY, 0.02)
	# What is behind it, for once it hangs open: dark, with two shelves.
	kit.box(Vector3(0.02, mid, 0.664), Vector3(1.2, tall - 0.62, 0.008), Color("15181C"), Basis.IDENTITY, 0.0)
	for y: float in [mid - 0.25, mid + 0.2]:
		kit.box(Vector3(0.02, y, 0.672), Vector3(1.18, 0.035, 0.012), steel, Basis.IDENTITY, 0.0)
	for k in 3 + t:
		var y := lerpf(0.36, tall - 0.3, k / (2.0 + t))
		for x: float in [-0.66, 0.68]:
			_bolt(kit, Vector3(x, y, 0.66), steel.lightened(0.2))
	for y: float in [0.42, tall - 0.4]:
		kit.tube(Vector3(-0.68, y - 0.12, 0.7), Vector3(-0.68, y + 0.12, 0.7), 0.055, dark, 8)
	# A bank of lockboxes on the roof for every tier after the first.
	for k in mini(t - 1, 3):
		kit.box(Vector3(-0.42 + k * 0.84, tall + 0.14, 0), Vector3(0.76, 0.3, 0.84), steel, Basis.IDENTITY, 0.03)
		for n in 3:
			kit.box(Vector3(-0.66 + k * 0.84 + n * 0.24, tall + 0.14, 0.43), Vector3(0.2, 0.2, 0.02), coat, Basis.IDENTITY, 0.0)
	if t > 4:
		kit.box(Vector3(0, tall + 0.46, 0), Vector3(1.5, 0.28, 0.8), steel, Basis.IDENTITY, 0.03)


static func _draw_vault_door(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var coat := _paint(PALE)
	var tall := 1.7 + 0.1 * t
	var mid := tall * 0.5 + 0.03
	kit.box(Vector3(0.02, mid, 0.73), Vector3(1.24, tall - 0.58, 0.1), coat, Basis.IDENTITY, 0.04)
	kit.tube(Vector3(0.1, mid, 0.76), Vector3(0.1, mid, 0.86), 0.07, dark, 10)
	for k in 12:
		var a := TAU * k / 12.0
		var b := TAU * (k + 1) / 12.0
		kit.tube(Vector3(0.1 + cos(a) * 0.23, mid + sin(a) * 0.23, 0.86), Vector3(0.1 + cos(b) * 0.23, mid + sin(b) * 0.23, 0.86), 0.022, steel.lightened(0.25), 5, -1.0, false)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		kit.tube(Vector3(0.1, mid, 0.86), Vector3(0.1 + cos(a) * 0.23, mid + sin(a) * 0.23, 0.86), 0.018, steel.lightened(0.25), 5, -1.0, false)
	kit.box(Vector3(0.44, mid + 0.36, 0.79), Vector3(0.24, 0.3, 0.05), dark, Basis.IDENTITY, 0.0)
	for k in 9:
		kit.box(Vector3(0.38 + (k % 3) * 0.06, mid + 0.26 + (k / 3) * 0.055, 0.82), Vector3(0.04, 0.035, 0.02), steel.lightened(0.3), Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(0.44, mid + 0.46, 0.817), Vector3(0.18, 0.06, 0.01), accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"


## What is on the shelves of the pantry and in the fridge, each 0 to 4.
static func fill_larder(root: Node3D, goods: int, cold: int) -> void:
	for part: Array in [["PantryGoods", goods, "goods", Rooms.draw_goods], ["FridgeGoods", cold, "cold", Rooms.draw_cold]]:
		var held := root.get_node_or_null(NodePath(part[0])) as Node3D
		if held and held.get_meta(&"level") == part[1]:
			continue
		if held:
			root.remove_child(held)
			held.queue_free()
		held = Node3D.new()
		held.name = part[0]
		held.set_meta(&"level", part[1])
		root.add_child(held)
		if part[1] > 0:
			_stand(held, "%s|%d" % [part[2], part[1]], (part[3] as Callable).bind(part[1]), false)
			for vis: GeometryInstance3D in held.get_children():
				vis.visibility_range_end = 45.0


## The door of a home, on its hinge. It opens for whoever comes, see player_base_compound.gd.
static func _raise_door(root: Node3D, trim: Color) -> void:
	if solids_only:
		return
	var door := Node3D.new()
	door.name = "Door"
	door.position = Vector3(Rooms.DOOR.x - Rooms.DOOR.y * 0.5, 0.0, Rooms.HALF - Rooms.WALL * 0.5)
	root.add_child(door)
	var tint := trim.darkened(0.45) if trim.get_luminance() > 0.35 else trim.lightened(0.3)
	_stand(door, "door|%s" % tint.to_html(), func(kit: Kit) -> void:
		var wide := Rooms.DOOR.y - 0.04
		var tall := Rooms.DOOR.z - 0.05
		var coat := _paint(tint, Surface.Kind.WOOD)
		kit.box(Vector3(wide * 0.5 + 0.02, tall * 0.5 + 0.03, 0), Vector3(wide, tall, 0.06), coat, Basis.IDENTITY, 0.0)
		for face: float in [-1.0, 1.0]:
			for row: Array in [[0.55, 0.7], [1.5, 0.85]]:
				for x: float in [0.3, 0.75]:
					kit.box(Vector3(x, row[0], face * 0.033), Vector3(0.32, row[1], 0.014), coat.lightened(0.1), Basis.IDENTITY, 0.0)
			kit.tube(Vector3(wide - 0.08, 1.02, face * 0.03), Vector3(wide - 0.08, 1.02, face * 0.09), 0.014, _paint(HAZARD), 6)
			kit.tube(Vector3(wide - 0.08, 1.02, face * 0.09), Vector3(wide - 0.08, 1.02, face * 0.12), 0.034, _paint(HAZARD), 8))


static func _draw_garage(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var coat := trim
	var stone := _paint(CONCRETE, Surface.Kind.AGED)
	_draw_pad(kit, GARAGE, trim)
	var front := GARAGE.y * 0.5
	var low := -RAMP * 0.35
	var wide := GARAGE.x * 0.5
	kit.quad(Vector3(-wide, 0, front), Vector3(wide, 0, front), Vector3(wide, low, front + RAMP), Vector3(-wide, low, front + RAMP), Vector3.UP, stone.darkened(0.08))
	kit.quad(Vector3(-wide, low, front + RAMP), Vector3(wide, low, front + RAMP), Vector3(wide, -DEEP, front + RAMP), Vector3(-wide, -DEEP, front + RAMP), Vector3.BACK, stone.darkened(0.12))
	for side: float in [-1.0, 1.0]:
		kit.quad(Vector3(side * wide, 0, front), Vector3(side * wide, low, front + RAMP), Vector3(side * wide, -DEEP, front + RAMP), Vector3(side * wide, -DEEP, front), Vector3(side, 0, 0), stone.darkened(0.12))
		# Two wheel tracks with a grip, and the painted bay.
		for k in 9:
			kit.box(Vector3(side * 1.0, 0.006, -1.7 + k * 0.5), Vector3(0.46, 0.014, 0.12), HAZARD if k % 2 else _paint(RUBBER, Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 2.0, 1.35, -2.3), Vector3(0.24, 2.7, 0.24), coat, Basis.IDENTITY, 0.03)
		kit.box(Vector3(side * 2.0, 0.08, -2.3), Vector3(0.42, 0.16, 0.42), dark, Basis.IDENTITY, 0.02)
		kit.tube(Vector3(side * 1.95, 2.1, -2.3), Vector3(side * 1.4, 2.62, -2.3), 0.05, dark, 6)
		for k in 3:
			kit.box(Vector3(side * 2.0, 0.42 + k * 0.24, -2.3), Vector3(0.26, 0.11, 0.26), HAZARD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.72, -2.3), Vector3(4.3, 0.22, 0.26), coat, Basis.IDENTITY, 0.03)
	kit.batch = "lit"
	for k in t + 1:
		var x := (k - t * 0.5) * 3.0 / (t + 1)
		kit.box(Vector3(x, 2.6, -2.2), Vector3(0.8, 0.05, 0.12), accent.lightened(0.45), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	# The pump that fills it, with its hose, and the chest of tools that mends it.
	kit.box(Vector3(-1.5, 0.05, -2.3), Vector3(0.68, 0.1, 0.56), dark, Basis.IDENTITY, 0.02)
	kit.box(Vector3(-1.5, 0.58, -2.3), Vector3(0.6, 0.98, 0.48), _paint(RED), Basis.IDENTITY, 0.05)
	kit.box(Vector3(-1.5, 1.1, -2.3), Vector3(0.66, 0.08, 0.54), dark, Basis.IDENTITY, 0.03)
	kit.box(Vector3(-1.5, 0.36, -2.055), Vector3(0.44, 0.42, 0.02), _paint(RED).darkened(0.16), Basis.IDENTITY, 0.0)
	kit.box(Vector3(-1.19, 0.84, -2.2), Vector3(0.05, 0.24, 0.16), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-1.5, 0.84, -2.05), Vector3(0.44, 0.34, 0.03), dark, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(-1.5, 0.89, -2.032), Vector3(0.34, 0.14, 0.01), accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"
	var hose: Array[Vector3] = [Vector3(-1.2, 0.95, -2.2), Vector3(-1.08, 0.6, -2.1), Vector3(-1.02, 0.25, -2.06), Vector3(-1.1, 0.2, -2.0), Vector3(-1.18, 0.5, -2.02), Vector3(-1.2, 0.72, -2.08)]
	for k in hose.size() - 1:
		kit.tube(hose[k], hose[k + 1], 0.026, _paint(RUBBER, Surface.Kind.PLAIN), 6, -1.0, false)
	kit.box(Vector3(1.25, 0.5, -2.3), Vector3(1.0, 1.0, 0.48), coat, Basis.IDENTITY, 0.04)
	for k in 4:
		kit.box(Vector3(1.25, 0.2 + k * 0.2, -2.055), Vector3(0.9, 0.17, 0.02), steel, Basis.IDENTITY, 0.0)
		kit.box(Vector3(1.25, 0.22 + k * 0.2, -2.035), Vector3(0.4, 0.024, 0.03), dark, Basis.IDENTITY, 0.0)
	for k in 1 + t:
		_tire(kit, Vector3(0.2 + 0.02 * (k % 2), 0.11 + k * 0.2, -2.24))


## A tire lying flat: round shoulders, a tread that stands out, and a hole through the middle.
static func _tire(kit: Kit, at: Vector3) -> void:
	var rubber := _paint(RUBBER, Surface.Kind.PLAIN)
	for part: Array in [[-0.1, 0.2, -0.085, 0.29], [-0.085, 0.29, -0.05, 0.33], [-0.05, 0.33, 0.05, 0.33], [0.05, 0.33, 0.085, 0.29], [0.085, 0.29, 0.1, 0.2]]:
		kit.tube(at + Vector3.UP * part[0], at + Vector3.UP * part[2], part[1], rubber, 16, part[3], false)
	# The inside of it, down to the dark.
	for k in 16:
		var a := Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0)) * 0.2
		var b := Vector3(cos(TAU * (k + 1) / 16.0), 0, sin(TAU * (k + 1) / 16.0)) * 0.2
		kit.quad(at + a + Vector3.UP * 0.1, at + b + Vector3.UP * 0.1, at + b - Vector3.UP * 0.1, at + a - Vector3.UP * 0.1, -a - b, rubber.darkened(0.3))
		if k % 2 == 0:
			kit.box(at + (a + b).normalized() * 0.33, Vector3(0.05, 0.1, 0.02), rubber.darkened(0.2), Basis(Vector3.UP, PI * 0.5 - TAU * (k + 0.5) / 16.0), 0.0)


# The walls

## The walls stand in panels, each as high as the ground under it asks for, with a post at every
## joint. The gate takes the place of the middle panel in the +z side and slides open behind the
## panels next to it. `was_locked` is how the gate stood before, for it to move from there.
## `worn` says which sections are battered (1) or broken down (2) in the base `keeper`. Where one is
## down there is a gap between the posts, and what is left of it on the ground.
static func raise_walls(ground: Ground, tier: int, trim: Color, accent: Color, locked: bool, was_locked: bool, worn := {}, keeper: Node3D = null, gate_side := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Perimeter"
	var t := clampi(tier, 1, 5)
	var tall := wall_height(t)
	var thick := wall_thickness(t)
	var half := Catalog.COMPOUND
	var count := roundi(half * 2.0 / PANEL)
	var panels: Array[Array] = [[], [], []]  # By how worn they are.
	var posts: Array[Transform3D] = []
	var gate_floor := 0.0
	for side in 4:
		var turn := side * PI * 0.5
		var basis := Basis(Vector3.UP, turn)
		var tops := PackedFloat32Array()
		for k in count:
			var at := basis * Vector3(-half + (k + 0.5) * PANEL, 0, half)
			tops.append(ground.span(at, Vector2(PANEL * 0.5, thick * 0.5), turn).y)
			if side == gate_side and k == Catalog.GATE:
				gate_floor = tops[k]
				continue
			var state: int = worn.get(side * count + k, 0)
			# What is left of one lies on the ground itself, not as high as the wall stood.
			at.y = tops[k] if state < 2 else ground.height(at.x, at.z)
			panels[state].append(Transform3D(basis, at))
			if state < 2:
				_solid(_body(root, "metal", keeper, "w%d" % (side * count + k)), Vector3(PANEL, tall + DEEP, thick), at + Vector3.UP * (tall - DEEP) * 0.5, turn)
		for k in count:
			# The corner at the start of this side, and the joints along it.
			var at := basis * Vector3(-half + k * PANEL, 0, half)
			at.y = tops[k]
			if k > 0:
				at.y = maxf(tops[k], tops[k - 1])
			else:
				var before := Basis(Vector3.UP, turn - PI * 0.5) * Vector3(half - PANEL * 0.5, 0, half)
				at.y = maxf(at.y, ground.span(before, Vector2(PANEL * 0.5, thick * 0.5), turn - PI * 0.5).y)
			if side == gate_side and (k == Catalog.GATE or k == Catalog.GATE + 1):
				continue
			posts.append(Transform3D(basis, at))
			# Blows at a post go to a section beside it that still stands.
			var next := side * count + k
			if worn.get(next, 0) == 2:
				next = posmod(next - 1, count * 4)
			_solid(_body(root, "metal", keeper, "w%d" % next), Vector3(0.42, tall + 0.3 + DEEP, 0.42), at + Vector3.UP * (tall + 0.3 - DEEP) * 0.5, turn)
	var coat := "%d|%s" % [t, trim.to_html()]
	for state in 3:
		if not panels[state].is_empty():
			var spots: Array[Transform3D] = []
			spots.assign(panels[state])
			_row(root, "wall%d|%s" % [state, coat], func(kit: Kit) -> void: _draw_panel(kit, t, trim) if state == 0 else _draw_battered(kit, t, trim) if state == 1 else _draw_rubble(kit, t, trim), spots)
	_row(root, "post|" + coat, func(kit: Kit) -> void: _draw_post(kit, t, trim), posts)
	if t > 1:
		# A lamp on the inside of every other post.
		var lamps: Array[Transform3D] = []
		for k in range(1, posts.size(), 2):
			lamps.append(posts[k])
		_row(root, "postlamp|%d|%s" % [t, accent.to_html()], func(kit: Kit) -> void: _draw_post_lamp(kit, tall, accent), lamps, false)
	var gate := Node3D.new()
	gate.name = "Gate"
	var turn := gate_side * PI * 0.5
	gate.transform = Transform3D(Basis(Vector3.UP, turn), Vector3(0, gate_floor, half).rotated(Vector3.UP, turn))
	root.add_child(gate)
	_stand(gate, "gate|%s|%s|%s" % [coat, accent.to_html(), locked], func(kit: Kit) -> void: _draw_gate_posts(kit, t, trim, accent if locked else FREE))
	var gate_key := gate_side * count + Catalog.GATE
	var gate_state: int = worn.get(gate_key, 0)
	var frame := _body(gate, "metal", keeper, "w%d" % gate_key)
	for side: float in [-1.0, 1.0]:
		_solid(frame, Vector3(PANEL * 0.5 - LEAF + 0.1, tall + 0.4 + DEEP, 0.46), Vector3(side * (LEAF + (PANEL * 0.5 - LEAF + 0.1) * 0.5), (tall + 0.4 - DEEP) * 0.5, 0))
		var leaf := Node3D.new()
		leaf.name = "Left" if side < 0.0 else "Right"
		leaf.scale.x = side  # The handles meet in the middle.
		var shut := Vector3(side * LEAF * 0.5, 0, -0.02)
		var away := Vector3(side * (LEAF * 1.5 + 0.1), 0, -thick * 0.5 - 0.2)
		leaf.position = shut if was_locked else away
		_stand(leaf, "leaf|" + coat, func(kit: Kit) -> void: _draw_leaf(kit, t, trim))
		gate.add_child(leaf)
		if gate_state == 2:
			# Torn off the rail, flat on the ground inside.
			var fallen := Basis(Vector3.UP, gate_side * PI * 0.5) * Vector3(side * LEAF * 0.62, 0.0, half - 1.5)
			leaf.position = Vector3(side * LEAF * 0.62, ground.height(fallen.x, fallen.z) - gate_floor + 0.1, -0.35 - 0.3 * side)
			leaf.rotation = Vector3(-PI * 0.5 + 0.03, 0.16 * side, 0)
		elif gate_state == 1:
			leaf.rotation.z = 0.035 * side
			_stand(leaf, "torn|%d" % t, func(kit: Kit) -> void: _draw_gouges(kit, LEAF * 0.7, wall_height(t) * 0.55, 0.05, 11))
		if locked != was_locked and gate_state < 2:
			leaf.set_meta(&"goes", shut if locked else away)
	if locked and gate_state < 2:
		_solid(frame, Vector3(GAP, tall - 0.1 + DEEP, thick), Vector3(0, (tall - 0.1 - DEEP) * 0.5, 0))
	return root


## Coils of razor wire on pickets round the wall, one row or two, with the way to the gate left open.
static func raise_wire(ground: Ground, tier: int, gate_side := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Wire"
	var half := Catalog.COMPOUND + Catalog.WIRE_OUT
	var count := roundi(half * 2.0 / PANEL)
	var long := half * 2.0 / count
	var spots: Array[Transform3D] = []
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		for k in count:
			var x := -half + (k + 0.5) * long
			if side == gate_side and absf(x) - long * 0.5 < Catalog.WIRE_GAP - 0.1:
				continue
			var from := turn * Vector3(x - long * 0.5, 0, half)
			var to := turn * Vector3(x + long * 0.5, 0, half)
			from.y = ground.height(from.x, from.z)
			to.y = ground.height(to.x, to.z)
			# It leans with the slope, but its pickets stay upright.
			spots.append(Transform3D(Basis((to - from) / long, Vector3.UP, turn.z), (from + to) * 0.5))
	_row(root, "wire%d" % tier, func(kit: Kit) -> void: _draw_wire(kit, long, tier), spots, false)
	return root


static func _draw_wire(kit: Kit, long: float, tier: int) -> void:
	var bright := _paint(Color("9AA3AB"))
	var rust := _paint(Color("6E5A48"))
	var wound := 0.42
	for row in tier:
		var turns := 11
		var steps := 9
		var before := Vector3.INF
		for n in turns * steps + 1:
			var part := float(n) / (turns * steps)
			var angle := n * TAU / steps
			var at := Vector3(-long * 0.5 + part * long, 0.44 + row * 0.66 + sin(angle) * wound, cos(angle) * wound)
			if before.is_finite():
				kit.tube(before, at, 0.011, bright if n % 4 else rust, 3, -1.0, false)
				if n % 2 == 0:
					# Blades, in pairs across the wire.
					var along := (at - before).normalized()
					var out := Vector3(0, sin(angle), cos(angle))
					for face: float in [-1.0, 1.0]:
						kit.box(at + out * 0.02 * face, Vector3(0.05, 0.016, 0.006), bright, Basis(along, out, along.cross(out)), 0.0)
			before = at
	var tall := 0.75 + 0.62 * tier
	for x: float in [-long * 0.5, 0.0]:
		kit.tube(Vector3(x, -0.4, 0), Vector3(x, tall, 0), 0.024, rust, 5)
		kit.box(Vector3(x, tall, 0), Vector3(0.07, 0.03, 0.07), rust, Basis.IDENTITY, 0.0)
	for y: float in [0.44, tall - 0.08]:
		kit.tube(Vector3(-long * 0.5, y, 0), Vector3(long * 0.5, y, 0), 0.006, bright, 3, -1.0, false)


## A horn on a mast, high enough to be heard over the hills.
static func raise_siren(trim: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "SirenMast"
	_stand(root, "siren|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_siren(kit, trim))
	_solid(_body(root), Vector3(0.24, MAST_TALL + DEEP, 0.24), Vector3(0, (MAST_TALL - DEEP) * 0.5, 0))
	return root


static func _draw_siren(kit: Kit, trim: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	kit.box(Vector3(0, (0.24 - DEEP) * 0.5, 0), Vector3(0.62, DEEP + 0.24, 0.62), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, 0.27, 0), Vector3(0.36, 0.05, 0.36), steel, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0, 0.24, 0), Vector3(0, MAST_TALL, 0), 0.075, steel, 10, 0.055)
	for n in 14:
		# Rungs for whoever has to mend it.
		var y := 0.9 + n * 0.4
		kit.tube(Vector3(-0.2, y, 0), Vector3(0.2, y, 0), 0.013, dark, 5)
	# The box with the switch, and the cable up to the motor.
	kit.box(Vector3(0, 1.35, 0.15), Vector3(0.3, 0.42, 0.16), trim, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0.06, 1.4, 0.245), Vector3(0.05, 0.12, 0.04), _paint(RED), Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0.085, 1.5, 0.05), Vector3(0.07, MAST_TALL - 0.1, 0.03), 0.014, _paint(RUBBER), 5)
	# The motor, and a horn to either side of it.
	kit.box(Vector3(0, MAST_TALL + 0.16, 0), Vector3(0.34, 0.34, 0.34), trim, Basis.IDENTITY, 0.04)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.15, MAST_TALL + 0.16, 0), Vector3(side * 0.42, MAST_TALL + 0.18, 0), 0.09, steel, 12, 0.12, false)
		kit.tube(Vector3(side * 0.42, MAST_TALL + 0.18, 0), Vector3(side * 0.8, MAST_TALL + 0.2, 0), 0.12, trim.darkened(0.1), 14, 0.34, false)
		kit.tube(Vector3(side * 0.8, MAST_TALL + 0.2, 0), Vector3(side * 0.44, MAST_TALL + 0.18, 0), 0.33, dark, 14, 0.1, false)
	kit.box(Vector3(0, MAST_TALL + 0.38, 0), Vector3(0.5, 0.05, 0.42), dark, Basis.IDENTITY, 0.01)
	# Wires that keep it straight.
	for n in 3:
		var way := Vector3.BACK.rotated(Vector3.UP, n * TAU / 3.0)
		kit.tube(Vector3(0, MAST_TALL * 0.72, 0), way * 0.95 + Vector3.UP * 0.05, 0.007, steel, 3, -1.0, false)


static func wall_height(tier: int) -> float:
	return 2.1 + 0.35 * tier


static func wall_thickness(tier: int) -> float:
	return 0.28 + 0.06 * tier


static func _draw_panel(kit: Kit, t: int, trim: Color) -> void:
	var tall := wall_height(t)
	var thick := wall_thickness(t)
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var coat := trim
	var foot := 0.4
	kit.box(Vector3(0, (foot - DEEP) * 0.5, 0), Vector3(PANEL, DEEP + foot, thick + 0.12), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.05)
	var sheet := tall - foot
	var mid := foot + sheet * 0.5
	if t == 1:
		# Ribbed sheets on a steel frame.
		kit.box(Vector3(0, mid, 0), Vector3(PANEL - 0.2, sheet, 0.08), coat, Basis.IDENTITY, 0.0)
		for k in 12:
			kit.box(Vector3(-1.76 + k * 0.32, mid, 0), Vector3(0.14, sheet - 0.1, 0.2), coat.lightened(0.05) if k % 4 else coat.darkened(0.08), Basis.IDENTITY, 0.0)
		for y: float in [foot + 0.1, mid]:
			kit.box(Vector3(0, y, 0), Vector3(PANEL - 0.2, 0.1, 0.26), steel, Basis.IDENTITY, 0.0)
	else:
		# Plates bolted over one another, with bars across them at the last tier.
		kit.box(Vector3(0, mid, 0), Vector3(PANEL - 0.2, sheet, thick * 0.5), dark, Basis.IDENTITY, 0.0)
		for k in 3:
			var x := (k - 1) * 1.24
			for face: float in [-1.0, 1.0]:
				kit.box(Vector3(x, mid + 0.02, face * thick * 0.33), Vector3(1.17, sheet - 0.16, thick * 0.3), coat.lightened(0.03 * k) if face > 0.0 else coat.darkened(0.1), Basis.IDENTITY, 0.04)
				for y: float in [foot + 0.24, tall - 0.26]:
					for off: float in [-0.46, 0.46]:
						_bolt(kit, Vector3(x + off, y, face * thick * 0.48), steel, Vector3(0, 0, face))
		if t >= 3:
			for y: float in [foot + 0.55, tall - 0.6]:
				for face: float in [-1.0, 1.0]:
					kit.box(Vector3(0, y, face * thick * 0.5), Vector3(PANEL - 0.2, 0.16, 0.1), steel, Basis.IDENTITY, 0.0)
			for k in 8:
				kit.box(Vector3(-1.75 + k * 0.5, tall + 0.17, 0.1), Vector3(0.07, 0.42, 0.05), steel, Basis(Vector3.RIGHT, 0.5), 0.0)
		if t >= 4:
			for face: float in [-1.0, 1.0]:
				kit.box(Vector3(0, mid, face * thick * 0.55), Vector3(PANEL - 0.3, 0.12, 0.08), steel, Basis.IDENTITY, 0.0)
		if t >= 5:
			kit.box(Vector3(0, tall + 0.08, 0), Vector3(PANEL - 0.1, 0.1, thick + 0.1), dark, Basis.IDENTITY, 0.02)
			for k in 10:
				kit.box(Vector3(-1.8 + k * 0.4, tall + 0.28, 0.08), Vector3(0.06, 0.36, 0.05), steel, Basis(Vector3.RIGHT, 0.45), 0.0)
	kit.box(Vector3(0, tall - 0.03, 0), Vector3(PANEL, 0.12, thick + 0.06), steel, Basis.IDENTITY, 0.03)
	# Braces on the inside.
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 1.72, foot, -thick * 0.5 - 0.02), Vector3(side * 0.1, tall - 0.14, -thick * 0.5 - 0.02), 0.045, dark, 5)


## Long dark scratches down both faces, where hands and nails have been at it.
static func _draw_gouges(kit: Kit, wide: float, high: float, off: float, seed_value: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var bare := Color("2A2320")
	var blood := Color("5E1F1A")
	for face: float in [-1.0, 1.0]:
		for n in 3:
			var x := dice.randf_range(-wide, wide) * 0.5
			var y := high * dice.randf_range(0.75, 1.25)
			var lean := dice.randf_range(-0.35, 0.35)
			for k in 4:
				kit.box(Vector3(x + k * 0.075, y - 0.05 * absf(k - 1.5), face * off), Vector3(0.02, dice.randf_range(0.35, 0.6), 0.012), bare if n < 2 or k % 2 else blood, Basis(Vector3.BACK, lean), 0.0)


## A section that has taken a beating and still holds: sheets bent out of line or gone, scratched.
static func _draw_battered(kit: Kit, t: int, trim: Color) -> void:
	var tall := wall_height(t)
	var thick := wall_thickness(t)
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var foot := 0.4
	var sheet := tall - foot
	var mid := foot + sheet * 0.5
	kit.box(Vector3(0, (foot - DEEP) * 0.5, 0), Vector3(PANEL, DEEP + foot, thick + 0.12), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, mid, 0), Vector3(PANEL - 0.2, sheet, 0.08 if t == 1 else thick * 0.5), dark, Basis.IDENTITY, 0.0)
	if t == 1:
		for k in 12:
			if k in [3, 4, 8]:
				continue
			var bend := Basis(Vector3.BACK, 0.16 if k in [2, 9] else -0.1 if k == 5 else 0.0)
			kit.box(Vector3(-1.76 + k * 0.32, mid, 0), Vector3(0.28, sheet - 0.12, 0.16), trim.darkened(0.06 * (k % 4)), bend, 0.0)
	else:
		for face: float in [-1.0, 1.0]:
			for k in 3:
				if k == 1 and face > 0.0:
					continue
				var bend := Basis(Vector3.BACK, [0.09, 0.03, -0.05][k] * face) * Basis(Vector3.RIGHT, 0.05 * face)
				kit.box(Vector3((k - 1) * 1.24, mid - 0.03 * k, face * thick * 0.4), Vector3(1.15, sheet - 0.24, thick * 0.26), trim.darkened(0.08 + 0.05 * k), bend, 0.04)
	for y: float in [foot + 0.1, mid]:
		kit.box(Vector3(0, y, 0), Vector3(PANEL - 0.2, 0.09, thick * 0.9), steel, Basis(Vector3.BACK, 0.02), 0.0)
	kit.box(Vector3(-0.95, tall - 0.05, 0), Vector3(PANEL * 0.5, 0.12, thick + 0.06), steel, Basis(Vector3.BACK, -0.05), 0.03)
	kit.box(Vector3(0.95, tall - 0.07, 0), Vector3(PANEL * 0.5, 0.12, thick + 0.06), steel, Basis(Vector3.BACK, 0.07), 0.03)
	_draw_gouges(kit, PANEL - 0.6, mid, thick * 0.56, 5)


## What is left once it is down: low enough to walk over.
static func _draw_rubble(kit: Kit, t: int, trim: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var stone := _paint(CONCRETE, Surface.Kind.FORMED)
	var dice := RandomNumberGenerator.new()
	dice.seed = 71
	for k in 9:
		var size := dice.randf_range(0.14, 0.34)
		kit.box(Vector3(-1.7 + k * 0.42, size * 0.22, dice.randf_range(-0.3, 0.3)), Vector3(size * 1.5, size, size), stone.darkened(0.04 * (k % 3)), Basis(Vector3(0.4, 1.0, 0.2).normalized(), dice.randf_range(0.0, TAU)), 0.03)
	# Its sheets, thrown inwards.
	for k in 3:
		var turn := Basis(Vector3.UP, [0.3, -0.22, 0.55][k]) * Basis(Vector3.RIGHT, [0.06, -0.05, 0.08][k])
		kit.box(Vector3((k - 1) * 1.1, 0.07 + 0.03 * k, -0.9 - 0.35 * (k % 2)), Vector3(1.05, 0.05 + 0.015 * t, 1.5), trim.darkened(0.1 + 0.06 * k), turn, 0.02)
		kit.box(Vector3((k - 1) * 1.1, 0.12 + 0.03 * k, -0.8 - 0.35 * (k % 2)), Vector3(1.1, 0.06, 0.08), dark, turn, 0.0)
	# Bent rods that still stick out by the posts.
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var from := Vector3(side * (1.72 - k * 0.16), -0.2, 0.08 * (k - 1))
			kit.tube(from, from + Vector3(-side * 0.1 * k, 0.55 + 0.16 * k, 0), 0.02, steel, 5)
			kit.tube(from + Vector3(-side * 0.1 * k, 0.55 + 0.16 * k, 0), from + Vector3(-side * (0.2 + 0.1 * k), 0.72 + 0.1 * k, -0.18), 0.02, steel, 5)


static func _draw_post(kit: Kit, t: int, trim: Color) -> void:
	var tall := wall_height(t) + 0.3
	var steel := _paint(STEEL)
	kit.box(Vector3(0, (0.52 - DEEP) * 0.5, 0), Vector3(0.6, DEEP + 0.52, 0.6), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, tall * 0.5, 0), Vector3(0.36, tall, 0.36), steel, Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, tall - 0.02, 0), Vector3(0.46, 0.12, 0.46), trim.darkened(0.15), Basis.IDENTITY, 0.03)
	for y: float in [0.6, tall * 0.55]:
		kit.box(Vector3(0, y, 0), Vector3(0.42, 0.1, 0.42), _paint(STEEL_DARK), Basis.IDENTITY, 0.0)


static func _draw_post_lamp(kit: Kit, tall: float, accent: Color) -> void:
	kit.box(Vector3(0, tall - 0.16, -0.24), Vector3(0.2, 0.08, 0.2), _paint(STEEL_DARK), Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(0, tall - 0.28, -0.24), Vector3(0.14, 0.16, 0.14), accent.lightened(0.5), Basis.IDENTITY, 0.0)
	kit.batch = "main"


static func _draw_gate_posts(kit: Kit, t: int, trim: Color, light: Color) -> void:
	var tall := wall_height(t) + 0.4
	var steel := _paint(STEEL)
	for side: float in [-1.0, 1.0]:
		var x := side * (LEAF + 0.2)
		kit.box(Vector3(x, (0.3 - DEEP) * 0.5, 0), Vector3(0.52, DEEP + 0.3, 0.6), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.05)
		kit.box(Vector3(x, tall * 0.5, 0), Vector3(0.4, tall, 0.46), steel, Basis.IDENTITY, 0.04)
		kit.box(Vector3(x, tall, 0), Vector3(0.5, 0.12, 0.56), trim, Basis.IDENTITY, 0.03)
		for k in 4:
			kit.box(Vector3(x, 0.5 + k * 0.26, 0), Vector3(0.42, 0.13, 0.48), HAZARD if k % 2 == 0 else _paint(RUBBER, Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
		for face: float in [-1.0, 1.0]:
			kit.box(Vector3(x, tall - 0.34, face * 0.25), Vector3(0.24, 0.24, 0.06), _paint(STEEL_DARK), Basis.IDENTITY, 0.0)
			kit.batch = "lit"
			kit.box(Vector3(x, tall - 0.34, face * 0.285), Vector3(0.16, 0.16, 0.02), light, Basis.IDENTITY, 0.0)
			kit.batch = "main"
	# The lock, on the post that somebody walks up to from either side.
	for face: float in [-1.0, 1.0]:
		kit.box(Vector3(LEAF + 0.2, 1.62, face * 0.26), Vector3(0.22, 0.32, 0.08), _paint(STEEL_DARK), Basis.IDENTITY, 0.02)
		kit.batch = "lit"
		kit.box(Vector3(LEAF + 0.2, 1.7, face * 0.306), Vector3(0.14, 0.08, 0.012), light, Basis.IDENTITY, 0.0)
		kit.batch = "main"
	# The rail that the leaves run on.
	kit.box(Vector3(0, 0.0, -0.04), Vector3(GAP, 0.05, 0.12), _paint(STEEL_DARK), Basis.IDENTITY, 0.0)


## The leaf for the +x side. Mirrored, it is the other one.
static func _draw_leaf(kit: Kit, t: int, trim: Color) -> void:
	var tall := wall_height(t) - 0.1
	var steel := _paint(STEEL)
	var dark := _paint(STEEL_DARK)
	var coat := trim.darkened(0.12)
	var wide := LEAF - 0.02
	kit.box(Vector3(0, -0.5, 0), Vector3(wide, 1.1, 0.08), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, tall * 0.5 + 0.04, 0), Vector3(wide - 0.1, tall - 0.16, 0.07), coat, Basis.IDENTITY, 0.0)
	for y: float in [0.1, tall * 0.5, tall - 0.06]:
		kit.box(Vector3(0, y, 0), Vector3(wide, 0.14, 0.14), steel, Basis.IDENTITY, 0.02)
	for x: float in [-wide * 0.5 + 0.07, wide * 0.5 - 0.07]:
		kit.box(Vector3(x, tall * 0.5 + 0.02, 0), Vector3(0.14, tall - 0.04, 0.14), steel, Basis.IDENTITY, 0.02)
	for half: Array in [[0.17, tall * 0.5 - 0.07], [tall * 0.5 + 0.07, tall - 0.13]]:
		for face: float in [-1.0, 1.0]:
			kit.tube(Vector3(-wide * 0.5 + 0.14, half[0], face * 0.045), Vector3(wide * 0.5 - 0.14, half[1], face * 0.045), 0.032, steel, 5)
	for face: float in [-1.0, 1.0]:
		kit.box(Vector3(-wide * 0.5 + 0.08, 1.16, face * 0.1), Vector3(0.1, 0.36, 0.06), dark, Basis.IDENTITY, 0.0)
