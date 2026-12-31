extends RefCounted
## Builds many shapes into a few merged meshes, so detailed maps stay cheap to draw.
## Shapes go into the current batch; commit() turns each batch into one mesh.

const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const BEVEL := 0.05

var batch := "main"
## Shapes standing on y = 0 darken slightly towards the ground.
var ground_shade := true
## The height that ground_shade treats as the ground, for sunken places.
var shade_floor := 0.0
## Moves and turns everything drawn, so a prop or half a map can be built once and placed twice.
var frame := Transform3D.IDENTITY
## Colours that are a real material when drawn with surface_pbr.gd's painted(), by its Kind.
var kinds: Dictionary[Color, int] = {}
var _grain := 0  # The way that the grain of a piece of wood runs: 0 for x, 1 for y, 2 for z.

var _verts: Dictionary = {}
var _normals: Dictionary = {}
var _colors: Dictionary = {}

static var _bevel_signs := PackedVector3Array()
static var _bevel_axes := PackedVector3Array()
static var _bevel_normals := PackedVector3Array()


static func _make_template() -> void:
	var units := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for axis in 3:
		var u: Vector3 = units[(axis + 1) % 3]
		var v: Vector3 = units[(axis + 2) % 3]
		var n: Vector3 = units[axis]
		for s: float in [-1.0, 1.0]:
			# One flat face, then the edges along this axis.
			var face := [n * s - u - v, n * s + u - v, n * s + u + v, n * s - u + v]
			for k: int in [0, 1, 2, 0, 2, 3]:
				_template_point(face[k], n, n * s)
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				var lo := u * su + v * sv - n
				var hi := u * su + v * sv + n
				var out := (u * su + v * sv).normalized()
				for point: Array in [[lo, u], [hi, u], [hi, v], [lo, u], [hi, v], [lo, v]]:
					_template_point(point[0], point[1], out)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var corner := Vector3(sx, sy, sz)
				for unit: Vector3 in units:
					_template_point(corner, unit, corner.normalized())
	# Godot draws clockwise triangles; turn any that face the wrong way.
	var probe := Vector3.ONE - Vector3.ONE * 0.2
	for i in range(0, _bevel_signs.size(), 3):
		var p: Array[Vector3] = []
		for k in 3:
			p.append(_bevel_signs[i + k] * (probe + _bevel_axes[i + k] * 0.2))
		if (p[1] - p[0]).cross(p[2] - p[0]).dot(_bevel_normals[i]) > 0.0:
			var held := [_bevel_signs[i + 1], _bevel_axes[i + 1]]
			_bevel_signs[i + 1] = _bevel_signs[i + 2]
			_bevel_axes[i + 1] = _bevel_axes[i + 2]
			_bevel_signs[i + 2] = held[0]
			_bevel_axes[i + 2] = held[1]


static func _template_point(corner: Vector3, axis: Vector3, normal: Vector3) -> void:
	_bevel_signs.append(corner)
	_bevel_axes.append(axis)
	_bevel_normals.append(normal)


func _point(at: Vector3, normal: Vector3, color: Color) -> void:
	if not _verts.has(batch):
		_verts[batch] = PackedVector3Array()
		_normals[batch] = PackedVector3Array()
		_colors[batch] = PackedColorArray()
	at = frame * at
	_verts[batch].append(at)
	_normals[batch].append(frame.basis * normal)
	if kinds.has(color):
		var kind := kinds[color]
		color = Surface.marked(color, kind + (_grain if kind == Surface.Kind.WOOD else 0))
	var lift := at.y - shade_floor
	if ground_shade and lift < 1.6:
		color = color.darkened(0.26 * (1.0 - clampf(lift / 1.6, 0.0, 1.0)))
	_colors[batch].append(color)


## A box with worked edges. Thin parts get a smaller bevel, or none.
func box(at: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY, bevel := BEVEL) -> void:
	if _bevel_signs.is_empty():
		_make_template()
	_grain = (frame.basis * turn * Vector3.RIGHT if size.x >= maxf(size.y, size.z) else frame.basis * turn * (Vector3.UP if size.y >= size.z else Vector3.BACK)).abs().max_axis_index()
	var half := size * 0.5
	var cut := minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.45)
	var small := cut < 0.018 or minf(size.x, minf(size.y, size.z)) < 0.1
	var inner := half - Vector3.ONE * (0.0 if small else cut)
	for i in _bevel_signs.size():
		var normal := _bevel_normals[i]
		# Without a bevel only the six faces are left.
		if small and absf(normal.x) + absf(normal.y) + absf(normal.z) > 1.01:
			continue
		var spot := _bevel_signs[i] * (inner + _bevel_axes[i] * (0.0 if small else cut))
		_point(at + turn * spot, turn * normal, color)


## A box whose edges are always cut, however small it is.
func worked(at: Vector3, size: Vector3, tint: Color, cut := 0.012, turn := Basis.IDENTITY) -> void:
	if _bevel_signs.is_empty():
		_make_template()
	var half := size * 0.5
	cut = minf(cut, half[half.min_axis_index()] * 0.8)
	var inner := half - Vector3.ONE * cut
	for i in _bevel_signs.size():
		_point(at + turn * (_bevel_signs[i] * (inner + _bevel_axes[i] * cut)), turn * _bevel_normals[i], tint)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	if normal.dot(facing) < 0.0:
		normal = -normal
	var order := [a, c, b, a, d, c] if (b - a).cross(c - a).dot(normal) > 0.0 else [a, b, c, a, c, d]
	for p: Vector3 in order:
		_point(p, normal, color)


## A round bar or cone between two points, with smooth sides and flat ends.
func tube(a: Vector3, b: Vector3, radius: float, color: Color, sides := 8, end_radius := -1.0, caps := true) -> void:
	var along := (b - a).normalized()
	_grain = (frame.basis * along).abs().max_axis_index()
	var u := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var v := along.cross(u)
	var top := radius if end_radius < 0.0 else end_radius
	for i in sides:
		var d0 := u * cos(TAU * i / sides) + v * sin(TAU * i / sides)
		var d1 := u * cos(TAU * (i + 1) / sides) + v * sin(TAU * (i + 1) / sides)
		var p := [a + d0 * radius, a + d1 * radius, b + d1 * top, b + d0 * top]
		var n := [d0, d1, d1, d0]
		for k: int in [0, 2, 1, 0, 3, 2]:
			_point(p[k], n[k], color)
		if caps:
			_tri(a, p[1], p[0], -along, color)
			_tri(b, p[3], p[2], along, color)


## Something soft and stuffed: a sandbag, a pillow, a full bin bag. Round all over, a little flat
## on top and below, and as wide as `size` at its middle.
func pillow(at: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY, sides := 12, rows := 5) -> void:
	var half := size * 0.5
	var spot := func(i: int, j: int) -> Array:
		var a := TAU * i / sides
		var up := PI * (float(j) / rows - 0.5)
		var way := Vector3(_soft(cos(a)) * _soft(cos(up)), _soft(sin(up)), _soft(sin(a)) * _soft(cos(up)))
		var out := Vector3(cos(a) * cos(up) / half.x, sin(up) / half.y, sin(a) * cos(up) / half.z).normalized()
		return [at + turn * (way * half), turn * out]
	for j in rows:
		for i in sides:
			var p: Array = [spot.call(i, j), spot.call(i + 1, j), spot.call(i + 1, j + 1), spot.call(i, j + 1)]
			# The first and last rows come to a point, so they are one triangle each.
			var order := [0, 2, 3] if j == 0 else ([0, 1, 2] if j == rows - 1 else [0, 1, 2, 0, 2, 3])
			for k: int in order:
				_point(p[k][0], p[k][1], color)


static func _soft(part: float) -> float:
	return signf(part) * pow(absf(part), 0.62)


func _tri(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var held := b
		b = c
		c = held
	for p: Vector3 in [a, b, c]:
		_point(p, normal, color)


## A flat shape seen from above, raised between two heights. Points must form a convex outline.
func plate(outline: PackedVector2Array, low: float, high: float, color: Color, sides := true) -> void:
	for i in range(1, outline.size() - 1):
		_tri(Vector3(outline[0].x, high, outline[0].y), Vector3(outline[i].x, high, outline[i].y), Vector3(outline[i + 1].x, high, outline[i + 1].y), Vector3.UP, color)
	if not sides:
		return
	var middle := Vector2.ZERO
	for p in outline:
		middle += p / outline.size()
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var out := (a + b) * 0.5 - middle
		quad(Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, high, b.y), Vector3(a.x, high, a.y), Vector3(out.x, 0, out.y), color)


## A four-legged lattice mast or beam between two points, tapering from one width to another.
func lattice(a: Vector3, b: Vector3, width: float, end_width: float, bar: float, color: Color, bays := 0) -> void:
	var along := b - a
	var u := along.normalized().cross(Vector3.RIGHT if absf(along.normalized().x) < 0.8 else Vector3.UP).normalized()
	var v := along.normalized().cross(u)
	var count := bays if bays > 0 else maxi(2, roundi(along.length() / maxf(width * 1.15, 0.2)))
	var corners := [u + v, u - v, -u - v, -u + v]
	for corner: Vector3 in corners:
		tube(a + corner * width * 0.5, b + corner * end_width * 0.5, bar, color, 4, -1.0, false)
	for i in count:
		var t0 := float(i) / count
		var t1 := float(i + 1) / count
		var w0 := lerpf(width, end_width, t0) * 0.5
		var w1 := lerpf(width, end_width, t1) * 0.5
		for k in 4:
			var c0: Vector3 = corners[k]
			var c1: Vector3 = corners[(k + 1) % 4]
			if (i + k) % 2 == 0:
				tube(a + along * t0 + c0 * w0, a + along * t1 + c1 * w1, bar * 0.62, color, 4, -1.0, false)
			else:
				tube(a + along * t0 + c1 * w0, a + along * t1 + c0 * w1, bar * 0.62, color, 4, -1.0, false)
			tube(a + along * t1 + c0 * w1, a + along * t1 + c1 * w1, bar * 0.62, color, 4, -1.0, false)


## Turns every batch into one mesh under root and returns them by name.
func commit(root: Node3D, material: Material, shadowless: Array = []) -> Dictionary:
	var made: Dictionary = {}
	for key: String in _verts:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = _verts[key]
		data[Mesh.ARRAY_NORMAL] = _normals[key]
		data[Mesh.ARRAY_COLOR] = _colors[key]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		var node := MeshInstance3D.new()
		node.name = "Merged_" + key
		node.mesh = mesh
		node.material_override = material
		if key in shadowless:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		made[key] = node
	_verts.clear()
	_normals.clear()
	_colors.clear()
	return made


## Call once per map. Bullet puffs and sparks each make a throwaway material, and Godot
## drops a shader when its last user goes. These maps use none of that kind themselves, so
## without a copy held here every shot would rebuild it and stall a frame for about 18 ms.
static func hold_effects(root: Node3D) -> void:
	for paint: StandardMaterial3D in [Boot.matte(Color.BLACK), Boot.unshaded(Color.BLACK)]:
		var speck := SphereMesh.new()
		speck.radius = 0.004
		speck.height = 0.008
		speck.radial_segments = 4
		speck.rings = 2
		speck.material = paint
		var puff := CPUParticles3D.new()
		puff.name = "EffectWarmup"
		puff.mesh = speck
		puff.amount = 1
		puff.lifetime = 1.5
		puff.one_shot = true
		puff.gravity = Vector3.ZERO
		puff.initial_velocity_max = 0.0
		puff.position = Vector3(0, -4.5, 0)
		puff.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 60, 120))
		root.add_child(puff)


## Smooth shadow edges: two larger shadow slices and the best edge filter, for as long as
## the map is loaded. The filter is a global setting, so it goes back when the map leaves.
static func smooth_shadows(root: Node3D, sun: DirectionalLight3D, bias := 2.0) -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_normal_bias = bias
	sun.shadow_blur = 1.3
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	root.tree_exiting.connect(func() -> void:
		RenderingServer.directional_soft_shadow_filter_set_quality(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)))


static func painted() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.88
	paint.metallic_specular = 0.2
	return paint


## An uneven, rounded patch around a middle point, such as a puddle or bare earth.
func blob(middle: Vector3, reach: Vector2, seed_value: int, color: Color, grow := 1.0, sides := 22) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var waves := []
	for n in 4:
		waves.append([n + 2, dice.randf() * TAU, dice.randf_range(0.05, 0.17)])
	var rim: Array[Vector3] = []
	var turn := Basis(Vector3.UP, dice.randf() * TAU)
	for i in sides:
		var way := TAU * i / sides
		var far := 1.0
		for wave: Array in waves:
			far += sin(way * wave[0] + wave[1]) * wave[2]
		rim.append(middle + turn * Vector3(cos(way) * reach.x, 0, sin(way) * reach.y) * far * grow)
	for i in sides:
		_tri(middle, rim[i], rim[(i + 1) % sides], Vector3.UP, color)


## A quiet looping background sound that follows the Effects and Master volume settings.
static func ambience(root: Node, path: String, level_db: float, looped := true) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	var sound := load(path) as AudioStreamWAV
	if looped:
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = int(sound.get_length() * sound.mix_rate)
	voice.stream = sound
	voice.volume_db = level_db
	if AudioServer.get_bus_index("Effects") >= 0:
		voice.bus = "Effects"
	voice.autoplay = looped
	root.add_child(voice)
	return voice


## Joins two matching rows of points with flat panels, such as two ribs of a ship's hull.
## Each strip between neighbouring points takes the colour at the same place in the list.
func skin(first: PackedVector3Array, second: PackedVector3Array, middle: Vector3, colors: Array) -> void:
	for i in first.size() - 1:
		var centre := (first[i] + first[i + 1] + second[i] + second[i + 1]) * 0.25
		quad(first[i], second[i], second[i + 1], first[i + 1], centre - middle, colors[i])


## Above 1 it is brighter than white, and blooms. See world_grade.gd.
static func glowing(power := 1.0) -> StandardMaterial3D:
	var light := painted()
	light.albedo_color = WorldGrade.hot(Color.WHITE, power)
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return light
