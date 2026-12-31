extends Node3D
## One pod: a white shell with glass all round, a bench along either side and sliding doors. Both
## ends are the same, so it runs either way without turning. The end at -z always faces the hub: it
## opens onto the hub's platform, and the other one onto the platform at the stop. All pods share
## their meshes. Its floor is level with the platform.

const Kit := preload("res://scripts/map_kit.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const View := preload("res://scripts/world_gen/tunnel_vaults/vault_view.gd")

const SHELL := Color("E8ECEC")
const LINER := Color("CDD5D6")
const STEEL := Color("66727C")
const DARK := Color("2B333A")
const CYAN := Color("7FE0E6")
const WARM := Color("FFE7C4")
const AMBER := Color("E2A92A")
const SEAT := Color("2F6F78")

const PLAYERS_ONLY := 1 << 5  # The camera and shots pass, see orbit_camera.gd.
const SEEN := 90.0
const SWING := 0.45  # Seconds for the doors.
const SLIDE := 0.52
const LEAF := 0.61  # Half of the doorway.
const DOOR_TALL := 1.94
const SKIN := 0.05
const VIEW := AABB(Vector3(-0.9, 1.0, -2.75), Vector3(1.8, 0.95, 5.5))  # Where a camera may be: over the benches, under the rails.
const VIEW_ALONG := 0.5  # Half as wide as that is between the rails.

## The right half of its shape from below, and which stretch of it is glass.
const OUTLINE: Array[Vector2] = [
	Vector2(0.0, -0.55), Vector2(0.82, -0.55), Vector2(1.04, -0.36), Vector2(1.2, 0.05), Vector2(1.22, 0.3), Vector2(1.22, 0.78),
	Vector2(1.19, 1.7), Vector2(1.08, 2.02), Vector2(0.84, 2.27), Vector2(0.46, 2.4), Vector2(0.0, 2.42),
]
const GLASS_FROM := 5
const GLASS_TO := 7
## Along it, and how much narrower it is there.
const RIBS: Array[Vector2] = [Vector2(-3.1, 0.86), Vector2(-2.82, 0.95), Vector2(-2.4, 1.0), Vector2(-0.8, 1.0), Vector2(0.8, 1.0), Vector2(2.4, 1.0), Vector2(2.82, 0.95), Vector2(3.1, 0.86)]

static var _parts: Dictionary[String, Mesh] = {}
static var _glass: StandardMaterial3D
static var _glow: Material

var _leaves: Array[Node3D] = []  # Left and right at -z, and then at +z.
var _ends: Array[CollisionShape3D] = []  # What closes the doorway at -z and the one at +z.
var _signs: Array[Label3D] = []
var _solid: StaticBody3D


static func clear() -> void:
	_parts.clear()
	_glass = null
	_glow = null


func setup(goal: String) -> void:
	name = "Pod"
	if _parts.is_empty():
		_model()
	_show(self, "body", Surface.painted())
	_show(self, "lit", _glow)
	_show(self, "glass", _glass)
	for way: float in [-1.0, 1.0]:
		var pair := doors(self, way * (Sites.POD_LONG - 0.11))
		_leaves.append_array(pair)
	for way: float in [-1.0, 1.0]:
		var label := Label3D.new()
		label.font = View.face()
		label.font_size = 64
		label.outline_size = 0
		label.modulate = CYAN
		label.double_sided = false
		label.visibility_range_end = 12.0
		# Read from inside, over either door.
		label.transform = Transform3D(Basis(Vector3.UP, 0.0 if way < 0.0 else PI), Vector3(0, 2.13, way * 2.36))
		add_child(label)
		_signs.append(label)
		_show(label, "board", Surface.painted())
		(label.get_child(0) as Node3D).position.z = -0.04
	_light()
	tell(goal)
	_make_solid()


## Its own lamp, which goes along with it. In the middle, as far as can be from every wall.
func _light() -> void:
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, 1.25, 0)
	lamp.light_color = Color("F4F8F8")
	lamp.light_energy = 0.9
	lamp.light_specular = 0.2
	lamp.omni_range = 6.0
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 26.0
	lamp.distance_fade_length = 8.0
	add_child(lamp)


## Two sliding leaves across a doorway, for the pods and for the screens on the platforms.
static func doors(on: Node3D, z: float) -> Array[Node3D]:
	if _parts.is_empty():
		_model()
	var pair: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(side * LEAF * 0.5, 0, z)
		on.add_child(leaf)
		_show(leaf, "leaf", Surface.painted())
		_show(leaf, "pane", _glass)
		pair.append(leaf)
	return pair


## Slide a pair of leaves. `share` is how wide open, from 0 to 1.
static func slide(pair: Array[Node3D], share: float) -> void:
	for k in 2:
		pair[k].position.x = (k * 2.0 - 1.0) * (LEAF * 0.5 + SLIDE * share)


## Where it goes, over its doors, and how far that still is.
func tell(goal: String, far := "") -> void:
	var words := goal.to_upper() + ("   " + far if far != "" else "")
	for label in _signs:
		if label.text != words:
			label.text = words
			label.pixel_size = minf(0.0021, 0.86 / ((goal.length() + (10 if far != "" else 0)) * 42.0))


## A camera at one end would have the sign over that door right before it, so that one goes.
## With no camera behind somebody in here, both are there.
func seen_from(at := Vector3.INF) -> void:
	var z := (global_transform.affine_inverse() * at).z if at.is_finite() else 0.0
	for k in 2:
		_signs[k].visible = z * (k * 2.0 - 1.0) < 1.9


## Nobody is stopped by a pod that is under way.
func set_solid(on: bool) -> void:
	_solid.collision_layer = PLAYERS_ONLY if on else 0


## Open the doors at one end, from 0 to 1. The others are shut.
func open(share: float, hub_end: bool) -> void:
	slide(_leaves.slice(0, 2), share if hub_end else 0.0)
	slide(_leaves.slice(2, 4), 0.0 if hub_end else share)
	_ends[0].disabled = hub_end and share > 0.0
	_ends[1].disabled = not hub_end and share > 0.0


func is_open(hub_end: bool) -> bool:
	return _leaves[1 if hub_end else 3].position.x > LEAF * 0.5 + SLIDE * 0.8


static func _show(on: Node3D, what: String, coat: Material) -> void:
	var piece := MeshInstance3D.new()
	piece.name = what.capitalize()
	piece.mesh = _parts[what]
	piece.material_override = coat
	piece.layers |= Sites.BAY_LIT
	piece.visibility_range_end = SEEN
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(piece)


func _make_solid() -> void:
	_solid = StaticBody3D.new()
	_solid.name = "Solid"
	_solid.collision_layer = PLAYERS_ONLY
	_solid.collision_mask = 0
	_solid.set_meta(&"surface", "metal")
	add_child(_solid)
	var long := Sites.POD_LONG
	var rows: Array[Array] = [[Vector3(0, 1.2, 0.1 - long), Vector3(1.4, 2.4, 0.16)], [Vector3(0, 1.2, long - 0.1), Vector3(1.4, 2.4, 0.16)]]
	for side: float in [-1.0, 1.0]:
		rows.append([Vector3(side * 1.2, 1.2, 0), Vector3(0.14, 2.4, long * 2.0)])
		for way: float in [-1.0, 1.0]:
			rows.append([Vector3(side * 0.9, 1.2, way * (long - 0.1)), Vector3(0.5, 2.4, 0.16)])
			rows.append([Vector3(side * 0.93, 0.25, way * 1.4), Vector3(0.4, 0.5, 1.7)])
	for row in rows:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = row[1]
		shape.shape = box
		shape.position = row[0]
		_solid.add_child(shape)
		if _ends.size() < 2:
			_ends.append(shape)


# Its shape

static func _steel(tint := STEEL) -> Color:
	return Surface.marked(tint, Surface.Kind.STEEL)


static func _at(k: int, rib: Vector2, side: float, inset := 0.0) -> Vector3:
	var spot := OUTLINE[k]
	var middle := Vector2(0.0, 1.0)
	spot = middle + (spot - middle) * (1.0 - inset / 1.2)
	return Vector3(spot.x * rib.y * side, 0.3 + (spot.y - 0.3) * rib.y if spot.y > 0.3 else spot.y, rib.x)


static func _model() -> void:
	_glow = Kit.glowing(1.35)
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.62, 0.86, 0.9, 0.13)
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glass.roughness = 0.08
	_glass.metallic_specular = 0.7
	var kit := Kit.new()
	kit.ground_shade = false
	_draw_shell(kit)
	_draw_ends(kit)
	_draw_inside(kit)
	_draw_leaf(kit, "leaf", "pane")
	var holder := Node3D.new()
	var made := kit.commit(holder, null)
	for part: String in made:
		_parts[part] = (made[part] as MeshInstance3D).mesh
	holder.free()


static func _draw_shell(kit: Kit) -> void:
	for side: float in [-1.0, 1.0]:
		for k in OUTLINE.size() - 1:
			for n in RIBS.size() - 1:
				var a := RIBS[n]
				var b := RIBS[n + 1]
				var windowed := k >= GLASS_FROM and k < GLASS_TO and n > 0 and n < RIBS.size() - 2
				var out := (_at(k, a, side) + _at(k + 1, b, side)) * 0.5 - Vector3(0, 1.0, (a.x + b.x) * 0.5)
				if windowed:
					kit.batch = "glass"
					kit.quad(_at(k, a, side), _at(k, b, side), _at(k + 1, b, side), _at(k + 1, a, side), out, Color.WHITE)
					continue
				kit.batch = "body"
				var tint := _steel(DARK) if k < 3 else SHELL
				kit.quad(_at(k, a, side), _at(k, b, side), _at(k + 1, b, side), _at(k + 1, a, side), out, tint)
				if k >= 3:
					kit.quad(_at(k, a, side, SKIN), _at(k, b, side, SKIN), _at(k + 1, b, side, SKIN), _at(k + 1, a, side, SKIN), -out, LINER)
		kit.batch = "body"
		# The frames between the windows, and the sill and rail along them.
		for n in range(1, RIBS.size() - 1):
			for k in range(GLASS_FROM, GLASS_TO):
				var low := _at(k, RIBS[n], side, 0.02)
				var high := _at(k + 1, RIBS[n], side, 0.02)
				kit.box((low + high) * 0.5, Vector3(0.07, low.distance_to(high) + 0.03, 0.09), _steel(DARK), Basis(Vector3.BACK, -side * (high - low).angle_to(Vector3.UP) * signf(low.x * side - high.x * side) * -1.0), 0.0)
		for k: int in [GLASS_FROM, GLASS_TO]:
			for n in range(1, RIBS.size() - 2):
				var a := _at(k, RIBS[n], side, 0.02)
				var b := _at(k, RIBS[n + 1], side, 0.02)
				kit.box((a + b) * 0.5, Vector3(0.07, 0.06, a.distance_to(b)), _steel(DARK), Basis(Vector3.UP, atan2(b.x - a.x, b.z - a.z)), 0.0)
		# A band of the network's colour under the windows.
		for n in range(1, RIBS.size() - 2):
			var a := Vector3(side * 1.225 * RIBS[n].y, 0.52, RIBS[n].x)
			var b := Vector3(side * 1.225 * RIBS[n + 1].y, 0.52, RIBS[n + 1].x)
			kit.box((a + b) * 0.5, Vector3(0.02, 0.09, a.distance_to(b)), CYAN.darkened(0.25), Basis(Vector3.UP, atan2(b.x - a.x, b.z - a.z)), 0.0)
	# What it runs on.
	for way: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.7, -0.62, way * 1.9), Vector3(0.24, 0.24, 1.1), _steel(), Basis.IDENTITY, 0.03)
			for n in 2:
				kit.tube(Vector3(side * 0.58, -0.66, way * (1.55 + n * 0.7)), Vector3(side * 0.82, -0.66, way * (1.55 + n * 0.7)), 0.16, DARK, 14)


# The flat face round the doorway at either end.
static func _draw_ends(kit: Kit) -> void:
	for way: float in [-1.0, 1.0]:
		var rib := RIBS[0] if way < 0.0 else RIBS[RIBS.size() - 1]
		kit.batch = "body"
		for side: float in [-1.0, 1.0]:
			for k in OUTLINE.size() - 1:
				var low := _at(k, rib, side)
				var high := _at(k + 1, rib, side)
				# Each piece of the edge reaches in to the nearest part of the doorway.
				var one: Vector3 = _door_edge(low, side, rib.x)
				var two: Vector3 = _door_edge(high, side, rib.x)
				for look: float in [way, -way]:
					kit.quad(low, high, two, one, Vector3(0, 0, look), (_steel(DARK) if k < 3 else SHELL) if look == way else LINER)
			kit.box(Vector3(side * LEAF, DOOR_TALL * 0.5, rib.x), Vector3(0.05, DOOR_TALL, 0.1), _steel(DARK), Basis.IDENTITY, 0.0)
			kit.batch = "lit"
			kit.box(Vector3(side * 0.8, 0.42, rib.x + way * 0.02), Vector3(0.16, 0.1, 0.03), Color("F4FBFF"), Basis.IDENTITY, 0.0)
			kit.box(Vector3(side * (LEAF + 0.05), 1.0, rib.x + way * 0.02), Vector3(0.025, 1.7, 0.02), CYAN, Basis.IDENTITY, 0.0)
			kit.batch = "body"
		kit.box(Vector3(0, DOOR_TALL + 0.02, rib.x), Vector3(LEAF * 2.0 + 0.1, 0.05, 0.12), _steel(DARK), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 0.004, rib.x), Vector3(LEAF * 2.0, 0.012, 0.16), AMBER, Basis.IDENTITY, 0.0)


static func _door_edge(spot: Vector3, side: float, z: float) -> Vector3:
	if spot.y <= 0.0:
		return Vector3(clampf(absf(spot.x), 0.0, LEAF) * side, -0.02, z)
	if spot.y >= DOOR_TALL:
		return Vector3(clampf(absf(spot.x), 0.0, LEAF) * side, DOOR_TALL, z)
	return Vector3(LEAF * side, spot.y, z)


static func _draw_leaf(kit: Kit, solid: String, pane: String) -> void:
	kit.batch = solid
	var half := LEAF * 0.5
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * (half - 0.025), DOOR_TALL * 0.5, 0), Vector3(0.05, DOOR_TALL - 0.02, 0.045), _steel(), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, DOOR_TALL - 0.04, 0), Vector3(LEAF - 0.1, 0.06, 0.045), _steel(), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.17, 0), Vector3(LEAF - 0.1, 0.32, 0.045), SHELL, Basis.IDENTITY, 0.0)
	kit.batch = pane
	kit.quad(Vector3(-half, 0.34, 0), Vector3(half, 0.34, 0), Vector3(half, DOOR_TALL - 0.07, 0), Vector3(-half, DOOR_TALL - 0.07, 0), Vector3.BACK, Color.WHITE)


static func _draw_inside(kit: Kit) -> void:
	kit.batch = "body"
	kit.box(Vector3(0, -0.035, 0), Vector3(2.3, 0.06, 6.1), Color("4A545B"), Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.93, 0.44, way * 1.4), Vector3(0.44, 0.09, 1.7), SEAT, Basis.IDENTITY, 0.03)
			kit.box(Vector3(side * 1.1, 0.68, way * 1.4), Vector3(0.09, 0.42, 1.7), SEAT, Basis.IDENTITY, 0.03)
			kit.box(Vector3(side * 0.98, 0.2, way * 1.4), Vector3(0.26, 0.4, 1.5), _steel(DARK), Basis.IDENTITY, 0.0)
			# A rail to hold on to at the end of every bench.
			kit.tube(Vector3(side * 0.74, 0.0, way * 0.45), Vector3(side * 0.74, 2.3, way * 0.45), 0.02, AMBER, 8, -1.0, false)
		kit.tube(Vector3(side * 0.74, 2.08, -2.2), Vector3(side * 0.74, 2.08, 2.2), 0.018, AMBER, 8, -1.0, false)
	kit.batch = "lit"
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.42, 2.33, 0), Vector3(0.12, 0.02, 4.4), WARM, Basis(Vector3.BACK, side * -0.2), 0.0)
		kit.box(Vector3(side * 1.08, 0.02, 0), Vector3(0.03, 0.02, 5.0), CYAN, Basis.IDENTITY, 0.0)
	kit.batch = "board"
	kit.box(Vector3.ZERO, Vector3(0.94, 0.2, 0.06), DARK, Basis.IDENTITY, 0.0)
