extends RefCounted
## What the pod network is built of: a length of tunnel, the bay that a pod waits in, and a whole
## station with its stairs and the house over them. The bay is the same in the Vault Hub and at
## every station, so that a pod can leave one and come into another without anybody seeing a seam.
##
## Everything that is drawn is also solid, by the same call. Bays and stations share their meshes.
## Spaces are those of transit_sites.gd.

const Kit := preload("res://scripts/map_kit.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const View := preload("res://scripts/world_gen/tunnel_vaults/vault_view.gd")

const LINING := Color("BCBFBC")
const WALL := Color("C9CBC6")
const WALL_LOW := Color("5E6D74")
const CEILING := Color("A9ADAA")
const CONCRETE := Color("A6A79F")
const CONCRETE_DARK := Color("7E827D")
const TILE := Color("9A9E9B")
const STEP := Color("8D918D")
const PANEL := Color("E6EAE8")
const LEAF := Color("567A3F")
const STEEL := Color("66727C")
const DARK := Color("2B333A")
const BOARD := Color("11181F")
const INK := Color("FFF4D6")
const SOFT := Color("AEB9BF")
const RUST := Color("9A5A34")
const TIMBER := Color("8A6240")
const AMBER := Color("E2A92A")
const CYAN := Color("7FE0E6")
const COOL := Color("EAF7F8")
const WARM := Color("FFF1D6")
const KINDS: Dictionary[Color, int] = {
	LINING: Surface.Kind.AGED, WALL: Surface.Kind.AGED, CEILING: Surface.Kind.AGED, CONCRETE: Surface.Kind.FORMED,
	CONCRETE_DARK: Surface.Kind.AGED, TILE: Surface.Kind.SLABS, STEP: Surface.Kind.AGED, STEEL: Surface.Kind.STEEL,
	DARK: Surface.Kind.STEEL, RUST: Surface.Kind.STEEL, TIMBER: Surface.Kind.WOOD,
}

const RING := 4.0  # Metres of tunnel in one piece.
const FIRST := 0.6  # Where the first begins, behind the concrete of the mouth.
const FACETS := 20
const LAMP_EVERY := RING * 3.0
const DECK := -0.82  # What the pods run on.
const PLAYERS_ONLY := 1 << 5  # The camera and shots pass, see orbit_camera.gd.
const SUNK := 0.015  # As in bunker_build.gd: people walk on the plane that transit_sites.gd gives.
const D := Sites.DEPTH
const ROOF := -Sites.DEPTH + Sites.TALL

const HOUSE_FRONT := -1.3
const HOUSE_BACK := 6.4
const HOUSE_TALL := 2.75
const TOTEM := Vector3(2.75, 0.0, -2.0)
const BEACON := 9.6
const SEEN_FROM := 900.0
const GLOW_SEEN := 2400.0

static var _meshes: Dictionary[String, Dictionary] = {}
static var _tints: Dictionary[Color, Material] = {}
static var _glass: StandardMaterial3D
static var _lit: Material
static var _beacon: ShaderMaterial
static var _solids: Array[Array] = []


static func clear() -> void:
	_meshes.clear()
	_profiles.clear()
	_tints.clear()
	_glass = null
	_lit = null
	_beacon = null


## For players who asked for fewer flashes.
static func hold_steady(calm: bool) -> void:
	if _beacon:
		_beacon.set_shader_parameter(&"calm", float(calm))


# The coats

static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.66, 0.86, 0.9, 0.14)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass.roughness = 0.1
	return _glass


static func lit() -> Material:
	if _lit == null:
		_lit = Kit.glowing(1.35)
	return _lit


static func lit_in(tint: Color) -> Material:
	if not _tints.has(tint):
		var coat := Kit.glowing(1.15)
		coat.albedo_color *= tint
		_tints[tint] = coat
	return _tints[tint]


## Draw something once: its meshes by batch.
static func _made(what: String, draw: Callable) -> Dictionary:
	if not _meshes.has(what):
		var kit := Kit.new()
		kit.ground_shade = false
		kit.kinds = KINDS
		draw.call(kit)
		var holder := Node3D.new()
		var parts := kit.commit(holder, null)
		var found := {}
		for part: String in parts:
			found[part] = (parts[part] as MeshInstance3D).mesh
		holder.free()
		_meshes[what] = found
	return _meshes[what]


static func _coat_of(batch: String, tint: Color) -> Material:
	match batch:
		"glass":
			return glass()
		"lit":
			return lit()
		"tint":
			return lit_in(tint)
	return Surface.painted()


static func _stand(parts: Dictionary, on: Node3D, tint: Color, seen := 0.0) -> void:
	for batch: String in parts:
		var piece := MeshInstance3D.new()
		piece.name = batch.capitalize()
		piece.mesh = parts[batch]
		piece.material_override = _coat_of(batch, tint)
		piece.visibility_range_end = seen
		if batch != "main" or seen == 0.0:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		on.add_child(piece)


static func write(on: Node3D, words: String, at: Transform3D, size: float, tint: Color, most := 0.0, seen := 0.0) -> Label3D:
	if most > 0.0:
		var long := View.face().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * View.LETTER * size / 64.0
		size *= minf(most / maxf(long, 0.01), 1.0)
	var label := Label3D.new()
	label.text = words
	label.font = View.face()
	label.font_size = 64
	label.pixel_size = View.LETTER * size / 64.0
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.visibility_range_end = seen if seen > 0.0 else clampf(size * 0.55, 9.0, 70.0)
	label.transform = at
	on.add_child(label)
	return label


# The tunnel

## So many rings of it, from the mouth on.
static func tunnel(on: Node3D, rings: int) -> void:
	var parts := _made("ring", _draw_ring)
	for batch: String in parts:
		_repeat(on, parts[batch], rings, RING, _coat_of(batch, CYAN))
	var lamps := _made("lamp", _draw_lamp)
	for batch: String in lamps:
		_repeat(on, lamps[batch], ceili(rings / 3.0), LAMP_EVERY, _coat_of(batch, CYAN))
	# The dark that it goes on into.
	var end := MeshInstance3D.new()
	end.name = "End"
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * Sites.TUBE * 2.0
	end.mesh = sheet
	end.material_override = Boot.unshaded(Color("0A1115"))
	end.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, Sites.TUBE_RISE, FIRST + rings * RING - 0.05))
	on.add_child(end)


static func _repeat(on: Node3D, mesh: Mesh, count: int, every: float, coat: Material) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	for k in count:
		many.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(0, 0, FIRST + k * every)))
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.material_override = coat
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(shown)


static func _draw_ring(kit: Kit) -> void:
	var middle := Vector3(0, Sites.TUBE_RISE, 0)
	var on := Vector3(0, 0, RING)
	for k in FACETS:
		var a := TAU * k / FACETS
		var b := TAU * (k + 1) / FACETS
		var one := middle + Vector3(cos(a), sin(a), 0) * Sites.TUBE
		var two := middle + Vector3(cos(b), sin(b), 0) * Sites.TUBE
		if minf(one.y, two.y) < DECK - 0.4:
			continue
		kit.quad(one, two, two + on, one + on, middle - (one + two) * 0.5, LINING)
		# A steel rib where two pieces of lining meet.
		var turn := Basis(Vector3.BACK, (a + b) * 0.5)
		kit.box(middle + turn * Vector3(Sites.TUBE - 0.05, 0, 0.12), Vector3(0.12, one.distance_to(two) + 0.02, 0.24), STEEL, turn, 0.0)
	kit.box(Vector3(0, DECK - 0.1, RING * 0.5), Vector3(3.3, 0.2, RING), CONCRETE_DARK, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.98, DECK + 0.07, RING * 0.5), Vector3(0.12, 0.14, RING), STEEL, Basis.IDENTITY, 0.0)
		# Along the wall: the mains, a cable and a painted line.
		kit.tube(Vector3(side * 2.24, 0.42, 0), Vector3(side * 2.24, 0.42, RING), 0.07, RUST if side > 0.0 else DARK, 8, -1.0, false)
		kit.tube(Vector3(side * 2.32, 0.64, 0), Vector3(side * 2.32, 0.64, RING), 0.035, DARK, 6, -1.0, false)
		kit.box(Vector3(side * 2.2, 0.5, 2.0), Vector3(0.2, 0.46, 0.06), STEEL, Basis.IDENTITY, 0.0)
		kit.batch = "lit"
		kit.box(Vector3(side * 1.66, Sites.TUBE_RISE + 1.75, RING * 0.5 + 0.12), Vector3(0.13, 0.05, RING - 0.9), CYAN.lightened(0.5), Basis(Vector3.BACK, side * -0.75), 0.0)
		kit.batch = "main"


static func _draw_lamp(kit: Kit) -> void:
	kit.box(Vector3(0, Sites.TUBE_RISE + 2.36, 0.12), Vector3(1.0, 0.12, 0.34), DARK, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(0, Sites.TUBE_RISE + 2.29, 0.12), Vector3(0.86, 0.04, 0.22), COOL, Basis.IDENTITY, 0.0)


# The long tunnels between the bays are drawn as one cross-section along the way: see transit_ride.gd.

static var _profiles: Dictionary[String, Dictionary] = {}


## Its lines, each from one spot to the next with its own normal and tint: {spots, normals, tints}.
static func _outline(what: String, draw: Callable) -> Dictionary:
	if not _profiles.has(what):
		var shape := {"spots": PackedVector2Array(), "normals": PackedVector2Array(), "tints": PackedColorArray()}
		draw.call(func(a: Vector2, b: Vector2, look: Vector2, tint: Color) -> void:
			# Godot shows the side from which the corners go clockwise.
			if (b - a).orthogonal().dot(look) < 0.0:
				var swap := a
				a = b
				b = swap
			var normal := (b - a).orthogonal().normalized()
			shape["spots"].append_array([a, b])
			shape["normals"].append_array([normal, normal])
			shape["tints"].append_array([tint, tint]))
		_profiles[what] = shape
	return _profiles[what]


static func _bar(line: Callable, middle: Vector2, size: Vector2, tint: Color) -> void:
	var h := size * 0.5
	for look: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var along := look.orthogonal().abs() * h
		line.call(middle + look * h - along, middle + look * h + along, look, tint)


## Lining, track, rails and mains, as in the rings.
static func profile() -> Dictionary:
	return _outline("tunnel", func(line: Callable) -> void:
		var middle := Vector2(0, Sites.TUBE_RISE)
		var lining := Surface.marked(LINING, KINDS[LINING])
		var steel := Surface.marked(STEEL, KINDS[STEEL])
		for k in FACETS:
			var a := middle + Vector2.from_angle(TAU * k / FACETS) * Sites.TUBE
			var b := middle + Vector2.from_angle(TAU * (k + 1) / FACETS) * Sites.TUBE
			if minf(a.y, b.y) >= DECK - 0.4:
				line.call(a, b, middle - (a + b) * 0.5, lining)
		line.call(Vector2(-1.65, DECK), Vector2(1.65, DECK), Vector2(0, 1), Surface.marked(CONCRETE_DARK, KINDS[CONCRETE_DARK]))
		for side: float in [-1.0, 1.0]:
			_bar(line, Vector2(side * 0.98, DECK + 0.07), Vector2(0.12, 0.14), steel)
			_bar(line, Vector2(side * 2.24, 0.42), Vector2(0.13, 0.13), Surface.marked(RUST if side > 0.0 else DARK, Surface.Kind.STEEL))
			_bar(line, Vector2(side * 2.32, 0.64), Vector2(0.07, 0.07), Surface.marked(DARK, Surface.Kind.STEEL)))


static func strip_profile() -> Dictionary:
	return _outline("strips", func(line: Callable) -> void:
		for side: float in [-1.0, 1.0]:
			var middle := Vector2(side * 1.62, Sites.TUBE_RISE + 1.72)
			var look := Vector2(-side * 0.68, -0.73)
			var along := look.orthogonal() * 0.075
			line.call(middle - along, middle + along, look, CYAN.lightened(0.5)))


## A lit hoop round the bore.
static func hoop(on: Node3D, at: Transform3D, tint: Color) -> void:
	var holder := Node3D.new()
	holder.transform = at
	on.add_child(holder)
	_stand(_made("hoop", _draw_hoop), holder, tint)


static func _draw_hoop(kit: Kit) -> void:
	for k in FACETS:
		var turn := Basis(Vector3.BACK, TAU * (k + 0.5) / FACETS)
		var at := Vector3(0, Sites.TUBE_RISE, 0) + turn * Vector3(Sites.TUBE - 0.1, 0, 0)
		if at.y < DECK + 0.1:
			continue
		kit.batch = "main"
		kit.box(at, Vector3(0.2, 0.8, 0.9), STEEL, turn, 0.0)
		kit.batch = "tint"
		kit.box(at - turn * Vector3(0.11, 0, 0), Vector3(0.03, 0.8, 0.34), Color.WHITE, turn, 0.0)


# A bay

## Everything that stands still in a bay. `goal` is the stop its pod goes to.
static func bay(on: Node3D, tint: Color, goal: String, draw: bool) -> void:
	var walls := StaticBody3D.new()
	walls.name = "BaySolid"
	walls.collision_layer = 1
	walls.collision_mask = 0
	walls.set_meta(&"surface", "stone")
	on.add_child(walls)
	_block(walls, Vector3(0, -0.2 - SUNK, 0.6), Vector3(Sites.TUBE * 1.8, 0.4, 1.4))
	var screen := StaticBody3D.new()
	screen.name = "Screen"
	screen.collision_layer = PLAYERS_ONLY
	screen.collision_mask = 0
	screen.set_meta(&"surface", "glass")
	on.add_child(screen)
	for side: float in [-1.0, 1.0]:
		_block(screen, Vector3(side * 1.63, 1.6, Sites.SCREEN), Vector3(1.75, 3.2, 0.1))
	if not draw:
		return
	# For the camera alone: nobody gets in here on foot.
	var reach := Sites.TUNNEL + 6.0
	for k in 8:
		var turn := Basis(Vector3.BACK, TAU * k / 8.0)
		_block(walls, Vector3(0, Sites.TUBE_RISE, 1.2 + reach * 0.5) + turn * Vector3(Sites.TUBE + 0.1, 0, 0), Vector3(0.3, 2.2, reach), turn)
	_stand(_made("bay", _draw_bay), on, tint)
	var turned := Basis(Vector3.UP, PI)
	write(on, goal.to_upper(), Transform3D(turned, Vector3(0, 2.34, Sites.SCREEN - 0.075)), 38, INK, 1.5)
	# The lamp over the mouth. It lights the bay and the front of its pod and nothing else, or the
	# long shell of the hub would have more lamps on it than the renderer can count.
	_lamp(on, Vector3(0, 2.7, -0.9), COOL, 1.7, 6.5, 40.0)
	(on.get_child(-1) as OmniLight3D).light_cull_mask = Sites.BAY_LIT
	for one: Node in on.get_children():
		if one is MeshInstance3D:
			one.layers |= Sites.BAY_LIT
	var far := Node3D.new()
	far.name = "Tunnel"
	on.add_child(far)
	tunnel(far, roundi(Sites.TUNNEL / RING))


static func _block(body: StaticBody3D, at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(turn, at)
	body.add_child(shape)


# How high the bore is over some place across it.
static func _bore_at(x: float) -> float:
	return Sites.TUBE_RISE + sqrt(maxf(0.0, Sites.TUBE * Sites.TUBE - x * x)) - 0.02


static func _draw_bay(kit: Kit) -> void:
	var z := Sites.SCREEN
	# The last of the platform, and its edge.
	kit.box(Vector3(0, -0.15, 0.91), Vector3(4.5, 0.3, 0.64), TILE, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -0.7, 1.16), Vector3(4.0, 0.9, 0.08), DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.003, 1.13), Vector3(1.7, 0.012, 0.14), AMBER, Basis.IDENTITY, 0.0)
	# Raised dots to feel with a foot before the doors.
	for i in 9:
		for j in 3:
			kit.box(Vector3((i - 4) * 0.17, 0.004, 0.34 + j * 0.13), Vector3(0.09, 0.014, 0.07), AMBER.darkened(0.08), Basis.IDENTITY, 0.0)
	# The screen: steel round the doorway, glass on either side and over it.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.8, 1.25, z), Vector3(0.1, 2.5, 0.12), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 1.55, 0.06, z), Vector3(1.4, 0.12, 0.1), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 1.55, 1.04, z), Vector3(1.6, 0.05, 0.07), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 1.62, 1.35, z), Vector3(0.05, 2.7, 0.07), STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.34, z), Vector3(1.7, 0.36, 0.14), DARK, Basis.IDENTITY, 0.0)
	var stops: Array[float] = [-2.4, -2.1, -1.7, -1.2, -0.8, -0.4, 0.0, 0.4, 0.8, 1.2, 1.7, 2.1, 2.4]
	kit.batch = "glass"
	for k in stops.size() - 1:
		var a := stops[k]
		var b := stops[k + 1]
		var low := 2.52 if maxf(absf(a), absf(b)) <= 0.81 else 0.1
		kit.quad(Vector3(a, low, z), Vector3(b, low, z), Vector3(b, _bore_at(b), z), Vector3(a, _bore_at(a), z), Vector3.FORWARD, Color.WHITE)
	# Light round the mouth in the colour of the stop, and on either side of the doorway.
	kit.batch = "tint"
	for k in 22:
		var a := lerpf(-0.4, PI + 0.4, k / 22.0)
		var b := lerpf(-0.4, PI + 0.4, (k + 1) / 22.0)
		var one := Vector3(cos(a), sin(a), 0) * (Sites.TUBE - 0.07)
		var two := Vector3(cos(b), sin(b), 0) * (Sites.TUBE - 0.07)
		kit.box((one + two) * 0.5 + Vector3(0, Sites.TUBE_RISE, z - 0.12), Vector3(0.07, one.distance_to(two) + 0.01, 0.09), Color.WHITE, Basis(Vector3.BACK, (a + b) * 0.5), 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.8, 1.15, z - 0.065), Vector3(0.035, 1.9, 0.014), Color.WHITE, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.18, z - 0.075), Vector3(1.5, 0.03, 0.014), Color.WHITE, Basis.IDENTITY, 0.0)


# A station

## The house over the stairs, which is seen from afar, goes on `over`. The rest goes on `under`.
static func station(over: Node3D, under: Node3D, i: int, tint: Color) -> void:
	_stand(_made("house", _draw_house), over, tint, SEEN_FROM)
	_stand(_made("station", _draw_station), under, tint)
	if not Sites.Vaults.STATIONS[i].get("market", false):
		_stand(_made("bench", func(kit: Kit) -> void: _bench(kit, 4.55, 17.3)), under, tint)
	_name_house(over, i, tint)
	_name_hall(under, i, tint)
	if _beacon == null:
		_beacon = ShaderMaterial.new()
		_beacon.shader = load("res://scripts/world_gen/tunnel_vaults/vault_beacon.gdshader")
		_beacon.set_shader_parameter(&"tint", CYAN)
		hold_steady(bool(Settings.get_value("reduced_flashes")))
	var glow := MeshInstance3D.new()
	glow.name = "Beacon"
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * 3.0
	glow.mesh = sheet
	glow.material_override = _beacon
	glow.position = TOTEM + Vector3(0, BEACON, 0)
	glow.visibility_range_end = GLOW_SEEN
	glow.extra_cull_margin = 60.0  # It grows with distance, well past its own box.
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	over.add_child(glow)
	_lamp(over, Vector3(0, 2.3, -0.7), COOL, 1.5, 7.0, 40.0)
	_lamp(under, Vector3(0, -2.5, 6.6), COOL, 1.5, 7.5)
	for z: float in [14.9, 19.4]:
		_lamp(under, Vector3(0, ROOF - 0.9, z), COOL, 2.5, 8.5)


static func _lamp(on: Node3D, at: Vector3, tint: Color, strong: float, reach: float, fades := 0.0) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = strong
	lamp.omni_range = reach
	lamp.shadow_enabled = false
	lamp.position = at
	if fades > 0.0:
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = fades
		lamp.distance_fade_length = 10.0
	on.add_child(lamp)


## The body that a station is solid with.
static func solid(i: int) -> StaticBody3D:
	if _solids.is_empty():
		_build_house(null)
		_build_station(null)
	var body := StaticBody3D.new()
	body.name = "StationConcrete"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface", "stone")
	for row in _solids:
		if row.size() == 1:
			var hull := ConvexPolygonShape3D.new()
			hull.points = row[0]
			var shape := CollisionShape3D.new()
			shape.shape = hull
			body.add_child(shape)
		else:
			_block(body, row[0], row[1], row[2])
	if not Sites.Vaults.STATIONS[i].get("market", false):
		_block(body, Vector3(4.55, -D + 0.24, 17.3), Vector3(0.56, 0.48, 3.0))
	return body


static func _slab(kit: Kit, at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, sunk := 0.0) -> void:
	if kit:
		kit.box(at, size, tint, turn, 0.0)
	else:
		_solids.append([at - turn.y * sunk, size, turn])


# From x to x, z to z and y to y.
static func _wall(kit: Kit, x0: float, x1: float, z0: float, z1: float, low := -D, high := ROOF, tint := WALL) -> void:
	_slab(kit, Vector3((x0 + x1) * 0.5, (low + high) * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, high - low, z1 - z0), tint)


static func _build_house(kit: Kit) -> void:
	var half := Sites.STAIR_HALF
	for side: float in [-1.0, 1.0]:
		var inner := side * half
		var outer := side * (half + 0.3)
		_wall(kit, minf(inner, outer), maxf(inner, outer), -0.25, HOUSE_BACK, -0.3, 0.95, CONCRETE)
		if kit == null:
			_wall(null, minf(inner, outer), maxf(inner, outer), -0.25, HOUSE_BACK, 0.95, HOUSE_TALL)
			_slab(null, Vector3(side * (half + 0.15), HOUSE_TALL * 0.5, HOUSE_FRONT + 0.12), Vector3(0.18, HOUSE_TALL, 0.18), STEEL)
		# Two posts that let people through but no vehicles.
		_slab(kit, Vector3(side * 0.72, 0.42, -2.3), Vector3(0.18, 0.92, 0.18), STEEL)
	_wall(kit, -half, half, 6.0, HOUSE_BACK, -0.75, HOUSE_TALL, CONCRETE)
	_slab(kit, Vector3(0, HOUSE_TALL + 0.13, (HOUSE_FRONT + HOUSE_BACK) * 0.5), Vector3(half * 2.0 + 1.3, 0.26, HOUSE_BACK - HOUSE_FRONT + 0.7), CONCRETE)
	_slab(kit, TOTEM + Vector3(0, 2.4, 0), Vector3(0.62, 4.8, 0.26), DARK)


static func _build_station(kit: Kit) -> void:
	var run := Sites.RUN
	var half := Sites.STAIR_HALF
	var slope := atan2(D, run)
	var lean := Basis(Vector3.RIGHT, slope)
	# The way down.
	if kit == null:
		_slab(null, Vector3(0, -D * 0.5, run * 0.5) - lean.y * 0.15, Vector3(half * 2.0, 0.3, sqrt(D * D + run * run)), STEP, lean, SUNK)
	for side: float in [-1.0, 1.0]:
		var edge := side * half
		_wall(kit, minf(edge, edge + side * 0.4), maxf(edge, edge + side * 0.4), 0.0, run, -D, -0.02)
	# Its roof slopes with it once it is under the ground.
	var from := 5.3
	var to := run - 0.02
	_slab(kit, Vector3(0, -(from + to) * 0.5 * D / run + 2.95, (from + to) * 0.5) + lean.y * 0.15, Vector3(half * 2.0, 0.3, (to - from) / cos(slope)), CEILING, lean)
	# The platform.
	var hall := Sites.HALL
	var far := hall.end.y
	_slab(kit, Vector3(0, -D - 0.2, hall.get_center().y), Vector3(hall.size.x + 0.8, 0.4, hall.size.y + 0.4), TILE, Basis.IDENTITY, SUNK)
	_slab(kit, Vector3(0, ROOF + 0.15, hall.get_center().y), Vector3(hall.size.x + 0.8, 0.3, hall.size.y + 0.8), CEILING)
	for side: float in [-1.0, 1.0]:
		var edge := side * hall.end.x
		_wall(kit, minf(edge, edge + side * 0.4), maxf(edge, edge + side * 0.4), hall.position.y - 0.4, far + 0.6)
		_wall(kit, minf(side * half, side * 5.4), maxf(side * half, side * 5.4), hall.position.y - 0.4, hall.position.y)
	_wall(kit, -half, half, hall.position.y - 0.3, hall.position.y, -D + 2.75, ROOF)
	# The wall round the mouth of the bay, and the concrete that goes in a little way.
	var rise := -D + Sites.TUBE_RISE
	var foot := asin(-Sites.TUBE_RISE / Sites.TUBE)
	for k in 18:
		var a := lerpf(foot, PI - foot, k / 18.0)
		var b := lerpf(foot, PI - foot, (k + 1) / 18.0)
		var one := Vector3(cos(a) * Sites.TUBE, rise + sin(a) * Sites.TUBE, far)
		var two := Vector3(cos(b) * Sites.TUBE, rise + sin(b) * Sites.TUBE, far)
		var in_deep := Vector3(0, 0, FIRST)
		# Out to the side walls below the shoulder, and up to the ceiling over it.
		var out := func(at: Vector3, angle: float) -> Vector3:
			if angle < 0.62:
				return Vector3(hall.end.x, at.y if angle > foot + 0.001 else -D, far) if angle < 0.4 else Vector3(hall.end.x, ROOF, far)
			if angle > PI - 0.62:
				return Vector3(-hall.end.x, at.y if angle < PI - foot - 0.001 else -D, far) if angle > PI - 0.4 else Vector3(-hall.end.x, ROOF, far)
			return Vector3(at.x, ROOF, far)
		var three: Vector3 = out.call(two, b)
		var four: Vector3 = out.call(one, a)
		if kit:
			kit.quad(one, two, three, four, Vector3.FORWARD, WALL)
			kit.quad(one, two, two + in_deep, one + in_deep, Vector3(0, rise, far) - (one + two) * 0.5, LINING)
		else:
			var hull := PackedVector3Array()
			for corner: Vector3 in [one, two, three, four]:
				hull.append(corner)
				hull.append(corner + in_deep)
			_solids.append([hull])
	if kit:
		kit.box(Vector3(0, -D - 0.15, far + 0.3), Vector3(4.5, 0.3, 0.6), TILE, Basis.IDENTITY, 0.0)
	_slab(kit, Vector3(-4.55, -D + 0.42, 15.0), Vector3(0.5, 0.84, 1.7), WALL_LOW)  # Planter.


static func _draw_house(kit: Kit) -> void:
	_build_house(kit)
	var half := Sites.STAIR_HALF
	var deep := HOUSE_BACK - HOUSE_FRONT + 0.7
	var middle := (HOUSE_FRONT + HOUSE_BACK) * 0.5
	# The ground before it.
	kit.box(Vector3(0, 0.0, -1.35), Vector3(4.6, 0.05, 2.7), CONCRETE_DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.024, -0.2), Vector3(half * 2.0, 0.012, 0.28), AMBER, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		var x := side * (half + 0.15)
		kit.box(Vector3(x, HOUSE_TALL * 0.5, HOUSE_FRONT + 0.12), Vector3(0.16, HOUSE_TALL, 0.16), STEEL, Basis.IDENTITY, 0.0)
		for k in 5:
			kit.box(Vector3(x, (0.95 + HOUSE_TALL) * 0.5, -0.2 + k * 1.63), Vector3(0.09, HOUSE_TALL - 0.95, 0.09), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x, 0.98, 3.07), Vector3(0.34, 0.07, 6.7), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x, HOUSE_TALL - 0.05, 3.07), Vector3(0.14, 0.1, 6.7), STEEL, Basis.IDENTITY, 0.0)
		# Bands round the posts.
		kit.box(Vector3(side * 0.72, 0.7, -2.3), Vector3(0.19, 0.12, 0.19), AMBER, Basis.IDENTITY, 0.0)
		# A gutter pipe at the back corners.
		kit.tube(Vector3(side * (half + 0.36), 0.0, HOUSE_BACK - 0.2), Vector3(side * (half + 0.36), HOUSE_TALL, HOUSE_BACK - 0.2), 0.05, STEEL, 8)
	# The edge of the roof, and the sign on the front of it.
	kit.box(Vector3(0, HOUSE_TALL + 0.29, middle), Vector3(half * 2.0 + 1.36, 0.06, deep + 0.06), STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, HOUSE_TALL + 0.24, HOUSE_FRONT - 0.42), Vector3(4.1, 0.74, 0.16), DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, HOUSE_TALL + 0.24, HOUSE_FRONT - 0.505), Vector3(4.0, 0.64, 0.02), BOARD, Basis.IDENTITY, 0.0)
	# The pylon beside it: a pod in a ring on top, and the mast of the light that shows from afar.
	var top := TOTEM + Vector3(0, 4.8, 0)
	kit.box(TOTEM + Vector3(0, 0.08, 0), Vector3(0.9, 0.2, 0.54), CONCRETE_DARK)
	kit.tube(top, TOTEM + Vector3(0, BEACON - 0.2, 0), 0.07, STEEL, 10, 0.045)
	kit.tube(TOTEM + Vector3(0, BEACON - 0.2, 0), TOTEM + Vector3(0, BEACON - 0.14, 0), 0.18, DARK, 12)
	kit.batch = "lit"
	kit.tube(TOTEM + Vector3(0, BEACON - 0.14, 0), TOTEM + Vector3(0, BEACON + 0.18, 0), 0.12, CYAN, 12, 0.09)
	kit.box(Vector3(0, HOUSE_TALL - 0.03, 2.6), Vector3(0.24, 0.04, 6.6), COOL, Basis.IDENTITY, 0.0)
	for face: float in [-1.0, 1.0]:
		_roundel(kit, TOTEM + Vector3(0, 4.2, face * 0.135), face)
	kit.batch = "tint"
	kit.box(Vector3(0, HOUSE_TALL - 0.09, HOUSE_FRONT - 0.505), Vector3(4.0, 0.05, 0.022), Color.WHITE, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(TOTEM + Vector3(side * 0.316, 2.4, 0), Vector3(0.014, 4.5, 0.12), Color.WHITE, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * (half * 2.0 + 1.38) * 0.5, HOUSE_TALL + 0.13, middle), Vector3(0.02, 0.06, deep - 0.4), Color.WHITE, Basis.IDENTITY, 0.0)
	kit.batch = "glass"
	for side: float in [-1.0, 1.0]:
		var x := side * (half + 0.15)
		kit.quad(Vector3(x, 1.0, -0.2), Vector3(x, 1.0, HOUSE_BACK), Vector3(x, HOUSE_TALL, HOUSE_BACK), Vector3(x, HOUSE_TALL, -0.2), Vector3.RIGHT * side, Color.WHITE)


# The network's own mark: the end of a pod in its tunnel.
static func _roundel(kit: Kit, at: Vector3, face: float) -> void:
	for k in 20:
		var a := TAU * k / 20.0
		var b := TAU * (k + 1) / 20.0
		var one := Vector3(cos(a), sin(a), 0)
		var two := Vector3(cos(b), sin(b), 0)
		kit.quad(at + one * 0.19, at + two * 0.19, at + two * 0.24, at + one * 0.24, Vector3(0, 0, face), CYAN)
	kit.box(at + Vector3(0, 0.01, 0), Vector3(0.2, 0.2, 0.008), COOL, Basis.IDENTITY, 0.0)
	kit.box(at + Vector3(0, -0.12, 0), Vector3(0.12, 0.025, 0.008), CYAN, Basis.IDENTITY, 0.0)


static func _bench(kit: Kit, x: float, z: float) -> void:
	for k in 4:
		kit.box(Vector3(x + (k - 1.5) * 0.14, -D + 0.46, z), Vector3(0.12, 0.05, 3.0), TIMBER, Basis.IDENTITY, 0.0)
	for k in 3:
		kit.box(Vector3(x, -D + 0.21, z + (k - 1) * 1.2), Vector3(0.48, 0.42, 0.1), STEEL, Basis.IDENTITY, 0.0)


## A long leaf that bends over, drawn on both sides.
static func _blade(kit: Kit, root: Vector3, turn: float, tall: float, tint: Color) -> void:
	var out := Vector3(cos(turn), 0, sin(turn))
	var wide := out.cross(Vector3.UP) * 0.034
	var at := root
	for k in 3:
		var next: Vector3 = root + out * tall * [0.1, 0.3, 0.62][k] + Vector3.UP * tall * [0.45, 0.86, 0.98][k]
		var a: Vector3 = wide * [0.7, 1.0, 0.8][k]
		var b: Vector3 = wide * [1.0, 0.8, 0.05][k]
		for face: float in [-1.0, 1.0]:
			kit.quad(at - a, at + a, next + b, next - b, (Vector3.UP * 0.4 - out) * face, tint.darkened(0.1 * (2 - k)))
		at = next


static func _draw_station(kit: Kit) -> void:
	_build_station(kit)
	var run := Sites.RUN
	var half := Sites.STAIR_HALF
	var hall := Sites.HALL
	var steps := 38
	for k in steps:
		var z := (k + 0.5) * run / steps
		kit.box(Vector3(0, Sites.ramp_at(z) - 0.2, z), Vector3(half * 2.0, 0.4, run / steps), STEP, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, Sites.ramp_at(z) + 0.002, z - run / steps * 0.5 + 0.03), Vector3(half * 2.0 - 0.2, 0.006, 0.05), AMBER.darkened(0.2), Basis.IDENTITY, 0.0)
	var along := Vector3(0, -D / run, 1.0)
	for side: float in [-1.0, 1.0]:
		var top := Vector3(side * (half - 0.09), 0.95, 0.3)
		kit.tube(top, top + along * (run - 0.3), 0.026, STEEL, 8)
		for k in 6:
			kit.tube(top + along * (0.7 + k * 2.2), top + along * (0.7 + k * 2.2) + Vector3(side * 0.1, 0, 0), 0.016, DARK, 6)
	# Bands of darker tile round the hall, and ribs across it.
	for side: float in [-1.0, 1.0]:
		var x := side * hall.end.x
		kit.box(Vector3(x - side * 0.015, -D + 0.5, hall.get_center().y), Vector3(0.04, 1.0, hall.size.y), WALL_LOW, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x - side * 0.03, -D + 1.02, hall.get_center().y), Vector3(0.07, 0.05, hall.size.y), STEEL, Basis.IDENTITY, 0.0)
		for z: float in [13.0, 15.9, 18.75, 21.6]:
			kit.box(Vector3(x - side * 0.09, (ROOF - D) * 0.5, z), Vector3(0.2, Sites.TALL, 0.3), CEILING, Basis.IDENTITY, 0.0)
			kit.box(Vector3(x - side * 0.5, ROOF - 0.32, z), Vector3(1.1, 0.24, 0.3), CEILING, Basis(Vector3.BACK, side * -0.6), 0.0)
		# White panels between the ribs, and either side of the stairs.
		for bay: Vector2 in [Vector2(13.17, 15.73), Vector2(16.07, 18.58), Vector2(18.92, 21.43)]:
			for k in 2:
				var wide := (bay.y - bay.x) * 0.5 - 0.02
				kit.box(Vector3(x - side * 0.02, -D + 2.02, bay.x + (k + 0.5) * (bay.y - bay.x) * 0.5), Vector3(0.05, 1.92, wide), PANEL, Basis.IDENTITY, 0.0)
		for k in 2:
			kit.box(Vector3(side * (2.64 + k * 1.5), -D + 2.02, hall.position.y + 0.02), Vector3(1.47, 1.92, 0.05), PANEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 3.4, -D + 0.5, hall.position.y + 0.015), Vector3(3.1, 1.0, 0.04), WALL_LOW, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 3.4, -D + 1.02, hall.position.y + 0.03), Vector3(3.1, 0.05, 0.07), STEEL, Basis.IDENTITY, 0.0)
		# The tray that the lights hang from.
		kit.box(Vector3(side * 2.1, ROOF - 0.16, hall.get_center().y), Vector3(0.5, 0.1, hall.size.y - 0.6), DARK, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 1.72, -D + 1.36, hall.position.y + 0.01), Vector3(0.16, 2.72, 0.06), STEEL, Basis.IDENTITY, 0.0)
	for z: float in [13.0, 15.9, 18.75, 21.6]:
		kit.box(Vector3(0, ROOF - 0.1, z), Vector3(hall.size.x, 0.2, 0.3), CEILING, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 3.45, ROOF - 0.34, hall.position.y), Vector3(side * 3.45, ROOF - 0.34, hall.end.y), 0.1, STEEL, 12)
	# Steel round the mouth.
	var rise := -D + Sites.TUBE_RISE
	var foot := asin(-Sites.TUBE_RISE / Sites.TUBE)
	for k in 24:
		var a := lerpf(foot, PI - foot, k / 24.0)
		var b := lerpf(foot, PI - foot, (k + 1) / 24.0)
		var one := Vector3(cos(a), sin(a), 0) * (Sites.TUBE + 0.09)
		var two := Vector3(cos(b), sin(b), 0) * (Sites.TUBE + 0.09)
		kit.box((one + two) * 0.5 + Vector3(0, rise, hall.end.y - 0.05), Vector3(0.2, one.distance_to(two) + 0.02, 0.16), STEEL, Basis(Vector3.BACK, (a + b) * 0.5), 0.0)
	# The two boards: over the bay, and over the stairs.
	kit.box(Vector3(0, ROOF - 0.42, hall.end.y - 0.2), Vector3(4.5, 0.62, 0.22), DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, ROOF - 0.42, hall.end.y - 0.32), Vector3(4.4, 0.52, 0.02), BOARD, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -D + 3.35, hall.position.y + 0.1), Vector3(3.9, 0.7, 0.16), DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -D + 3.35, hall.position.y + 0.19), Vector3(3.8, 0.6, 0.02), BOARD, Basis.IDENTITY, 0.0)
	# The names on the walls.
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 4.97, -D + 2.3, 17.3), Vector3(0.06, 0.8, 2.4), BOARD, Basis.IDENTITY, 0.0)
	# Green stuff in the planter, the one thing alive down here.
	kit.box(Vector3(-4.55, -D + 0.85, 15.0), Vector3(0.4, 0.03, 1.6), Color("4A3D31"), Basis.IDENTITY, 0.0)
	for k in 26:
		_blade(kit, Vector3(-4.55 + sin(k * 2.4) * 0.1, -D + 0.85, 14.3 + k * 0.056), k * 2.39, 0.42 + absf(sin(k * 1.7)) * 0.3, LEAF.lightened(0.07 * (k % 3)))
	# A line on the floor from the stairs to the pod.
	kit.batch = "tint"
	kit.box(Vector3(0, -D + 0.005, hall.get_center().y - 0.1), Vector3(0.14, 0.01, hall.size.y - 0.9), Color.WHITE, Basis.IDENTITY, 0.0)
	for turn: float in [-1.0, 1.0]:
		kit.box(Vector3(turn * 0.17, -D + 0.005, hall.end.y - 0.75), Vector3(0.52, 0.01, 0.14), Color.WHITE, Basis(Vector3.UP, turn * PI * 0.25), 0.0)
		kit.box(Vector3(turn * 4.93, -D + 1.93, 17.3), Vector3(0.05, 0.06, 2.4), Color.WHITE, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * (hall.end.x - 0.03), -D + 3.04, hall.get_center().y), Vector3(0.05, 0.08, hall.size.y), Color.WHITE, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, ROOF - 0.7, hall.end.y - 0.32), Vector3(4.4, 0.045, 0.03), Color.WHITE, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -D + 3.03, hall.position.y + 0.19), Vector3(3.8, 0.045, 0.03), Color.WHITE, Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	for side: float in [-1.0, 1.0]:
		for k in 3:
			kit.box(Vector3(side * 2.1, ROOF - 0.22, 14.45 + k * 2.87), Vector3(0.24, 0.04, 2.3), COOL, Basis.IDENTITY, 0.0)
	var lean := Basis(Vector3.RIGHT, atan2(D, run))
	for k in 3:
		var z := 6.6 + k * 2.3
		kit.box(Vector3(0, Sites.ramp_at(z) + 2.92, z), Vector3(0.9, 0.04, 0.2), COOL, lean, 0.0)


static func _name_house(on: Node3D, i: int, tint: Color) -> void:
	var turned := Basis(Vector3.UP, PI)
	var z := HOUSE_FRONT - 0.52
	write(on, Sites.name_of(i).to_upper(), Transform3D(turned, Vector3(0, HOUSE_TALL + 0.32, z)), 72, INK, 3.7, 120.0)
	write(on, "POD STATION  ·  DIRECT TO THE VAULT HUB", Transform3D(turned, Vector3(0, HOUSE_TALL + 0.05, z)), 26, tint.lightened(0.25), 3.7, 45.0)
	for face: float in [-1.0, 1.0]:
		var spin := turned if face < 0.0 else Basis.IDENTITY
		write(on, "PODS", Transform3D(spin * Basis(Vector3.BACK, -PI * 0.5), TOTEM + Vector3(0, 2.9, face * 0.136)), 92, INK, 1.8, 90.0)


static func _name_hall(on: Node3D, i: int, tint: Color) -> void:
	var turned := Basis(Vector3.UP, PI)
	var hall := Sites.HALL
	write(on, "VAULT HUB", Transform3D(turned, Vector3(0, ROOF - 0.35, hall.end.y - 0.335)), 74, INK, 4.0)
	write(on, "RETURN POD  ·  %s" % Sites.Vaults.far_words(i, true), Transform3D(turned, Vector3(0, ROOF - 0.6, hall.end.y - 0.335)), 28, tint.lightened(0.25), 4.0)
	write(on, "UP TO %s" % Sites.name_of(i).to_upper(), Transform3D(Basis.IDENTITY, Vector3(0, -D + 3.43, hall.position.y + 0.205)), 62, INK, 3.6)
	write(on, "STAIRS TO THE SURFACE", Transform3D(Basis.IDENTITY, Vector3(0, -D + 3.16, hall.position.y + 0.205)), 28, tint.lightened(0.25), 3.6)
	for side: float in [-1.0, 1.0]:
		write(on, Sites.name_of(i).to_upper(), Transform3D(Basis(Vector3.UP, side * -PI * 0.5), Vector3(side * 4.93, -D + 2.36, 17.3)), 64, INK, 2.2)
