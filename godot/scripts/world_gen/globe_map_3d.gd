extends Control
## Planet Xenia on the full map: the live open world as it really lies, wrapped on one side of
## a ball, with made-up continents and oceans over the rest of it.
##
## The planet's frame is the world's own. +y is up at the middle of the open world, -z is north
## and +x is east, so WorldAtmosphere.sun_direction() lights the ball without any conversion and
## the edge of night crosses the map when it crosses the game. A world place lies in its true
## direction from the middle, `distance / BALL` radians away.
##
## Drag spins it, the wheel zooms to the pointer, a click on a landmark travels or goes nearer,
## a click on open land puts the one waypoint there. full_map.gd owns the choice between this
## and world_map.gd, which stays the source for what is where.

signal place_picked(id: StringName)

const Places := preload("res://scripts/world_gen/live_places.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const WorldMap := preload("res://scripts/world_gen/world_map.gd")
const Signs := preload("res://scripts/vehicles/highway_map.gd")
const Heatmaps := preload("res://scripts/world_gen/globe_heatmaps.gd")

const BALL := 7900.0  # World metres to the globe's radius.
const REACH := 8200.0  # Metres from the middle to the edge of the open world's own picture.
# The land stands this much taller than life: near the ground, and from orbit, where a tall
# ridge would only make the edge of the ball ragged.
const LIFT := 1.6
const ORBIT_LIFT := 0.8
const TALLEST := 500.0
const HOME_PIXELS := 896
const HOME_STRIPS := 64
const PLANET_SIZE := Vector2i(768, 384)
const PLANET_STRIPS := 32
const ROAD_REACH := 120.0  # Metres from a road that the picture remembers.

const FOV := 36.0
const NEAREST := 0.4
const FARTHEST := 3.6
const ORBIT := 2.8
const CLOSE := 0.62
const MOST_NORTH := 1.35
const TILT := 0.98
const LEAN_BACK := 0.3  # Look from a little south, so the pins stand up.
const DRAG := 6.0
const HIT := 17.0
const SPIN_FADE := 2.6
const KEY_SPIN := 1.3
const DRAINS_FROM := 1.3  # As the plates of unclaimed bases.
const LARGEST_VIEW := 1920.0

const AMBER := Color("FFB52E")
const CRIMSON := Color("FF2E3A")
const NIGHT_LAMP := Color("FFA436")

var map: WorldMap
var hovered: StringName = &""

var _view: TextureRect
var _signs: Control
var _vp: SubViewport
var _cam: Camera3D
var _ball: MeshInstance3D
var _paints: Dictionary[StringName, ShaderMaterial] = {}
var _places: Dictionary[StringName, Dictionary] = {}
var _me: Dictionary
var _drop: Dictionary
var _air_drop: Dictionary
var _convoy: Dictionary
var _event: Dictionary
var _extracts: Array[Dictionary] = []
var _vaults: Array[Dictionary] = []
var _drains: Array[Dictionary] = []
var _raids: Array[Dictionary] = []
var _bosses: Array[Dictionary] = []
var _bases: Array[Dictionary] = []
var _trade: Dictionary
var _flag: Dictionary
var _packs: Array[Dictionary] = []
var _cars: Array[Dictionary] = []
var _pings: Array[Dictionary] = []
var _grid: Array[Dictionary] = []
var _grid_lines: MeshInstance3D
var _sun := Vector3.UP

var _look := Vector2.ZERO  # Longitude east and latitude north of what is in the middle.
var _far := ORBIT
var _want_far := ORBIT
var _lift := ORBIT_LIFT
var _ground := 0.0  # Metres, under the middle of the view.
var _goal := Vector2.ZERO
var _going := false
var _spin := Vector2.ZERO
var _moved := Vector2.ZERO
var _pressing := false
var _dragged := false
var _from := Vector2.ZERO
var _pointer := Vector2.INF
var _seconds := 0.0
var _note := ""
var _note_left := 0.0
var _taken: Array[Rect2] = []
var _task := -1
var _joining := -1
var _box := StyleBoxFlat.new()

static var _strips: Array[Array] = []
static var _images: Array[Image] = []
static var _textures: Array[ImageTexture] = []
static var _sheets: Array[ImageTexture] = []  # Those handed over so far.
static var _grain: ImageTexture
static var _grain_picture: Image
static var _stop := false
static var _shapes: Dictionary[StringName, Mesh] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_box.set_corner_radius_all(5)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.positional_shadow_atlas_size = 0
	add_child(_vp)
	_view = TextureRect.new()
	_view.name = "GlobeView"
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_signs = Control.new()
	_signs.set_anchors_preset(Control.PRESET_FULL_RECT)
	_signs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signs.draw.connect(_draw_signs)
	add_child(_signs)
	visibility_changed.connect(_on_shown)
	_build()
	Heatmaps.attach_toggles(self, Vector2(18, 72))
	if DisplayServer.get_name() != "headless":
		if _textures.is_empty():
			survey()
		else:
			_dress()
	_on_shown()


func _exit_tree() -> void:
	_stop = true
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	if _joining >= 0:
		WorkerThreadPool.wait_for_task_completion(_joining)
		_joining = -1
	_stop = false
	if _textures.is_empty():
		_strips.clear()
		_images.clear()
		_sheets.clear()


# The planet

func _build() -> void:
	var world := Node3D.new()
	_vp.add_child(world)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.02
	_cam.far = 100.0
	_cam.current = true
	world.add_child(_cam)
	var holder := WorldEnvironment.new()
	holder.environment = Environment.new()
	holder.environment.background_mode = Environment.BG_COLOR
	holder.environment.background_color = Color.BLACK
	world.add_child(holder)
	# The mesh's pole is the middle of the open world, where its triangles are smallest.
	_ball = _shell(world, &"surface", 1.0, 256, 176)
	_ball.extra_cull_margin = 0.2
	_ball.visible = false
	_shell(world, &"clouds", 1.075, 96, 48)
	_shell(world, &"atmosphere", 1.2, 96, 48)
	_shell(world, &"space", 60.0, 48, 24)
	var stars := MeshInstance3D.new()
	stars.mesh = _star_mesh()
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.vertex_color_use_as_albedo = true
	shine.cull_mode = BaseMaterial3D.CULL_DISABLED
	stars.material_override = shine
	world.add_child(stars)
	_paints[&"surface"].set_shader_parameter("ball", BALL)
	_paints[&"surface"].set_shader_parameter("reach", REACH)
	_paints[&"atmosphere"].set_shader_parameter("top", 1.2)
	for id in Places.PLACES:
		var pin := _pin(world, Places.PLACES[id]["tint"], &"ball", 8.0, 38.0, 30.0)
		_plant(pin, Places.flat([id, 0.0, 0.0]))
		_places[id] = pin
	_me = _pin(world, Pins.HERE, &"arrow", 12.0, 62.0, 46.0)
	_drop = _pin(world, AMBER, &"gem", 9.0, 48.0, 58.0)
	_air_drop = _pin(world, Color("FF8A2A"), &"gem", 9.0, 48.0, 58.0)
	_convoy = _pin(world, Color("E23A3A"), &"gem", 9.0, 48.0, 58.0)
	_event = _pin(world, Color("FFB03A"), &"gem", 9.0, 48.0, 58.0)
	_trade = _pin(world, Pins.TRADE, &"gem", 8.0, 42.0, 52.0)
	_flag = _pin(world, Pins.GOLD, &"drop", 10.0, 30.0, 26.0)
	_grid_lines = MeshInstance3D.new()
	_grid_lines.name = "GridCorridors"
	world.add_child(_grid_lines)


func _shell(world: Node3D, named: StringName, radius: float, around: int, rings: int) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = around
	mesh.rings = rings
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/globe_%s.gdshader" % named)
	_paints[named] = paint
	var shell := MeshInstance3D.new()
	shell.mesh = mesh
	shell.material_override = paint
	world.add_child(shell)
	return shell


## The same sky every time, in one draw.
static func _star_mesh() -> Mesh:
	if _shapes.has(&"stars"):
		return _shapes[&"stars"]
	var luck := RandomNumberGenerator.new()
	luck.seed = 1717
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	for i in 6500:
		var way := Vector3(luck.randfn(), luck.randfn(), luck.randfn()).normalized()
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var top := way.cross(side)
		var shine := pow(luck.randf(), 6.0)
		var size := lerpf(0.026, 0.066, shine)
		var tint := Color("9CC4FF").lerp(Color("FFE2B8"), luck.randf()) * lerpf(0.42, 1.0, shine)
		tint.a = 1.0
		# A diamond stays crisp at two pixels, where a square turns into a block.
		for corner: Vector3 in [side, top, -side, side, -side, -top]:
			points.append(way * 40.0 + corner * size)
			tints.append(tint)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = tints
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shapes[&"stars"] = mesh
	return mesh


## Hand the finished pictures to the planet.
func _dress() -> void:
	if _grain == null:
		_grain = ImageTexture.create_from_image(_grain_picture)
	for named: StringName in [&"surface", &"clouds", &"space"]:
		_paints[named].set_shader_parameter("grain", _grain)
	var names: Array[String] = ["land", "relief", "planet", "planet_relief"]
	for i in names.size():
		_paints[&"surface"].set_shader_parameter(names[i], _textures[i])
	_ball.visible = true


# The pictures, made in the background so opening the map never stalls a frame

func survey() -> void:
	_strips.resize(HOME_STRIPS + PLANET_STRIPS)
	Places.field()
	_task = WorkerThreadPool.add_group_task(_paint_strip, _strips.size(), 3, false, "Globe map")


func is_painted() -> bool:
	return not _textures.is_empty()


func _finish_survey() -> void:
	if _task >= 0 and WorkerThreadPool.is_group_task_completed(_task):
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
		_joining = WorkerThreadPool.add_task(_join, false, "Globe map pictures")
	elif _joining >= 0 and WorkerThreadPool.is_task_completed(_joining):
		WorkerThreadPool.wait_for_task_completion(_joining)
		_joining = -1
	elif _joining < 0 and not _images.is_empty():
		# One a frame: each is megabytes on their way to the graphics card.
		_sheets.append(ImageTexture.create_from_image(_images.pop_front()))
		if _images.is_empty():
			_textures.assign(_sheets)
			_sheets.clear()
			_dress()


static func _join() -> void:
	for sheet in 4:
		var bytes := PackedByteArray()
		var first := 0 if sheet < 2 else HOME_STRIPS
		for i in (HOME_STRIPS if sheet < 2 else PLANET_STRIPS):
			bytes.append_array(_strips[first + i][sheet % 2])
		var size := Vector2i(HOME_PIXELS, HOME_PIXELS) if sheet < 2 else PLANET_SIZE
		var image := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, bytes)
		if sheet == 0:
			image.generate_mipmaps()
		_images.append(image)
	_strips.clear()
	if _grain_picture == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = 77
		noise.frequency = 0.016
		noise.fractal_octaves = 5
		_grain_picture = noise.get_seamless_image(256, 256)
		_grain_picture.generate_mipmaps()


static func _paint_strip(strip: int) -> void:
	if strip < HOME_STRIPS:
		_strips[strip] = _paint_home(strip)
	else:
		_strips[strip] = _paint_planet(strip - HOME_STRIPS)


## The open world itself: [colour, (slope east, slope south, height, how near a road is)].
static func _paint_home(strip: int) -> Array[PackedByteArray]:
	var rows := HOME_PIXELS / HOME_STRIPS
	var colours := PackedByteArray()
	var shapes := PackedByteArray()
	colours.resize(HOME_PIXELS * rows * 4)
	shapes.resize(HOME_PIXELS * rows * 4)
	var field := Places.field()
	var step := REACH * 2.0 / HOME_PIXELS
	var corner := -REACH + step * 0.5
	var wide := HOME_PIXELS + 1
	var heights := PackedFloat32Array()
	heights.resize(wide * (rows + 1))
	for j in rows + 1:
		if _stop:
			break
		for i in wide:
			heights[j * wide + i] = field.graded_at(corner + i * step, corner + (strip * rows + j) * step)
	var roads := _near_roads(field.roads, strip * rows, rows, corner, step)
	for j in rows:
		if _stop:
			break
		var z := corner + (strip * rows + j) * step
		var river := field.river_x(z) if WorldField.has_river(z) else INF
		for i in HOME_PIXELS:
			var x := corner + i * step
			var h := heights[j * wide + i]
			var tint := _tint(field.biome_weights(x, z), h, 0.0)
			if h > 0.0 and absf(x - river) < 60.0:
				tint = tint.lerp(Color("2E9CC2"), 1.0 - smoothstep(14.0, 34.0, absf(x - river)))
			var at := (j * HOME_PIXELS + i) * 4
			_put(colours, at, tint.r8, tint.g8, tint.b8, 255)
			_put(shapes, at, _lean((heights[j * wide + i + 1] - h) / step), _lean((heights[(j + 1) * wide + i] - h) / step),
				_code(h), roundi(roads[j * HOME_PIXELS + i] / ROAD_REACH * 255.0))
	return [colours, shapes]


## Metres to the nearest road for each pixel of a strip, no more than ROAD_REACH.
static func _near_roads(roads: WorldRoadSplines, top: int, rows: int, corner: float, step: float) -> PackedFloat32Array:
	var near := PackedFloat32Array()
	near.resize(HOME_PIXELS * rows)
	near.fill(ROAD_REACH)
	var span := ceili(ROAD_REACH / step)
	for k in roads.px.size():
		var i := roundi((roads.px[k] - corner) / step)
		var j := roundi((roads.pz[k] - corner) / step)
		if j < top - span or j >= top + rows + span:
			continue
		for row in range(maxi(j - span, top), mini(j + span + 1, top + rows)):
			var dz := corner + row * step - roads.pz[k]
			for col in range(maxi(i - span, 0), mini(i + span + 1, HOME_PIXELS)):
				var dx := corner + col * step - roads.px[k]
				var at := (row - top) * HOME_PIXELS + col
				near[at] = minf(near[at], sqrt(dx * dx + dz * dz))
	return near


## The rest of the planet by longitude and latitude, home at the middle:
## [colour and town lights, (slope east, slope north, height)].
static func _paint_planet(strip: int) -> Array[PackedByteArray]:
	var rows := PLANET_SIZE.y / PLANET_STRIPS
	var colours := PackedByteArray()
	var shapes := PackedByteArray()
	colours.resize(PLANET_SIZE.x * rows * 4)
	shapes.resize(PLANET_SIZE.x * rows * 4)
	var field := Places.field()
	var broad := _noise(9001, 0.95, 5)
	var ridge := _noise(9002, 2.1, 4)
	var climate := _noise(9003, 1.3, 3)
	var wide := PLANET_SIZE.x + 1
	var heights := PackedFloat32Array()
	heights.resize(wide * (rows + 1))
	var turn := TAU / PLANET_SIZE.x
	for j in rows + 1:
		if _stop:
			break
		var south := ((strip * rows + j + 0.5) / PLANET_SIZE.y - 0.5) * PI
		var tall := minf(BALL * PI / PLANET_SIZE.y, 200.0)
		for i in wide:
			var east := (i + 0.5) * turn - PI
			var way := Vector3(sin(east) * cos(south), cos(east) * cos(south), sin(south))
			var round_part := Vector2(way.x, way.z)
			var spot := round_part.normalized() * acos(clampf(way.y, -1.0, 1.0)) * BALL
			var edge := maxf(absf(spot.x), absf(spot.y))
			var away := acos(clampf(way.y, -1.0, 1.0))
			# Round home: mountains run on north, desert east, valley west and open sea south.
			var home := 1.0 - smoothstep(1.25, 2.1, away)
			var down := round_part.normalized().y
			var n := broad.get_noise_3dv(way) * 1.5
			n = lerpf(n - 0.02, n * 0.6 + 0.34 - 1.05 * smoothstep(0.1, 0.6, down), home)
			var peaks := 1.0 - absf(ridge.get_noise_3dv(way)) * 2.2
			var high := smoothstep(0.35, 0.95, peaks) * smoothstep(0.06, 0.24, n)
			high = maxf(high, home * smoothstep(0.45, 0.8, -down) * smoothstep(0.1, 0.8, peaks))
			var h := maxf(n * 150.0, -45.0)
			if n > 0.0:
				h = 1.0 + minf(n, 0.5) * 120.0 + high * peaks * 330.0
			var dry := smoothstep(0.02, 0.2, climate.get_noise_3dv(way) + 0.1 * (1.0 - absf(way.z)) - 0.03)
			dry = lerpf(dry, smoothstep(0.45, 0.8, round_part.normalized().x), home)
			var shore := 1.0 - smoothstep(0.0, 0.05, n)
			var weights := Vector4((1.0 - high) * (1.0 - dry) * (1.0 - shore), high * (1.0 - shore), (1.0 - high) * dry * (1.0 - shore), shore)
			if edge < REACH + 2600.0 and edge > REACH - 900.0:
				# The country goes on for a while past the edge of the map before it changes.
				var known := 1.0 - smoothstep(REACH, REACH + 2600.0, edge + climate.get_noise_3dv(way * 5.0) * 1500.0)
				h = lerpf(h, field.graded_at(spot.x, spot.y), known)
				weights = weights.lerp(field.biome_weights(spot.x, spot.y), known)
			heights[j * wide + i] = h
			if j == rows or i == wide - 1:
				continue
			var ice := smoothstep(0.80, 0.9, absf(way.z) + climate.get_noise_3dv(way * 2.0) * 0.16)
			var tint := _tint(weights, h, ice)
			var at := (j * PLANET_SIZE.x + i) * 4
			var lights := (1.0 - ice) * (1.0 - weights.y) * (1.0 - 0.7 * weights.z) if h > 0.0 else 0.0
			_put(colours, at, tint.r8, tint.g8, tint.b8, roundi(lights * 255.0))
			shapes[at + 2] = _code(h)
			shapes[at + 3] = 255
		if j == 0:
			continue
		for i in PLANET_SIZE.x:
			var at := ((j - 1) * PLANET_SIZE.x + i) * 4
			var h := maxf(heights[(j - 1) * wide + i], 0.0)
			var along := turn * BALL * maxf(cos(south), 0.15)
			shapes[at] = _lean((maxf(heights[(j - 1) * wide + i + 1], 0.0) - h) / along * 1.6)
			shapes[at + 1] = _lean((h - maxf(heights[j * wide + i], 0.0)) / tall * 1.6)
	return [colours, shapes]


static func _noise(noise_seed: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = noise_seed
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	return noise


## The ground's own colour. The shader adds the sea, the light and the shade.
static func _tint(weights: Vector4, h: float, ice: float) -> Color:
	var low := Color("529640").lerp(Color("96A94A"), smoothstep(45.0, 130.0, h))
	var high := Color("3F8A4A").lerp(Color("7F8794"), smoothstep(170.0, 285.0, h))
	high = high.lerp(Color("FAFDFF"), smoothstep(WorldField.SNOWLINE - 55.0, WorldField.SNOWLINE - 5.0, h))
	var dry := Color("E8925A").lerp(Color("C24F2E"), smoothstep(66.0, 190.0, h))
	var shore := Color("F2DC9E").lerp(Color("6CA548"), smoothstep(3.0, 16.0, h))
	var tint := low * weights.x + high * weights.y + dry * weights.z + shore * weights.w
	return tint.lerp(Color("F2F8FF"), ice).clamp()


static func _put(bytes: PackedByteArray, at: int, r: int, g: int, b: int, a: int) -> void:
	bytes[at] = r
	bytes[at + 1] = g
	bytes[at + 2] = b
	bytes[at + 3] = a


## A slope as a byte, as the shader reads it back.
static func _lean(slope: float) -> int:
	return roundi(clampf(slope / 1.25 * 0.5 + 0.5, 0.0, 1.0) * 255.0)


## A height as a byte, finest near the sea, where the coast is drawn from it.
static func _code(h: float) -> int:
	return roundi((0.5 + 0.5 * signf(h) * sqrt(minf(absf(h) / TALLEST, 1.0))) * 255.0)


# Places on the ball

static func way_of(spot: Vector2) -> Vector3:
	var far := spot.length()
	if far < 0.001:
		return Vector3.UP
	var out := spot / far * sin(far / BALL)
	return Vector3(out.x, cos(far / BALL), out.y)


static func spot_of(way: Vector3) -> Vector2:
	return Vector2(way.x, way.z).normalized() * acos(clampf(way.y, -1.0, 1.0)) * BALL


static func look_of(way: Vector3) -> Vector2:
	return Vector2(atan2(way.x, way.y), asin(clampf(-way.z, -1.0, 1.0)))


static func is_known(spot: Vector2) -> bool:
	return maxf(absf(spot.x), absf(spot.y)) <= WorldMap.HALF


## Metres of land over the sea, on the map or off it.
static func _land(spot: Vector2) -> float:
	return maxf(Places.field().graded_at(spot.x, spot.y), 0.0) if is_known(spot) else 0.0


## How far from the planet's middle that is.
func _radius(land: float) -> float:
	return 1.0 + land / BALL * _lift


# Pins. Each is built in pixels and scaled so that it keeps its size on the screen.

func _pin(world: Node3D, tint: Color, head: StringName, size_px: float, stem_px: float, pool_px: float) -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	world.add_child(root)
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/globe_pin.gdshader")
	paint.set_shader_parameter("tint", tint)
	var top := MeshInstance3D.new()
	top.mesh = _shape(head)
	top.material_override = paint
	top.scale = Vector3.ONE * size_px
	top.position.y = stem_px
	root.add_child(top)
	if stem_px > 6.0:
		var stem := MeshInstance3D.new()
		stem.mesh = _shape(&"stem")
		stem.material_override = paint
		stem.scale = Vector3(1.0, stem_px, 1.0)
		root.add_child(stem)
	var light := ShaderMaterial.new()
	light.shader = load("res://shaders/globe_pulse.gdshader")
	light.set_shader_parameter("tint", tint)
	var pool := MeshInstance3D.new()
	pool.mesh = _shape(&"pool")
	pool.material_override = light
	pool.scale = Vector3.ONE * pool_px
	pool.position.y = 0.5
	pool.visible = pool_px > 0.0
	root.add_child(pool)
	return {"root": root, "head": top, "light": light, "spot": Vector2.INF, "way": Vector3.UP, "land": 0.0,
		"tall": stem_px, "seen": 0.0, "tip": Vector2.INF, "base": Vector2.INF}


static func _shape(named: StringName) -> Mesh:
	if _shapes.has(named):
		return _shapes[named]
	var mesh: Mesh
	match named:
		&"ball", &"gem":
			var ball := SphereMesh.new()
			ball.radius = 1.0
			ball.height = 2.0 if named == &"ball" else 2.8
			ball.radial_segments = 24 if named == &"ball" else 4
			ball.rings = 12 if named == &"ball" else 1
			mesh = ball
		&"stem":
			var stem := CylinderMesh.new()
			stem.top_radius = 1.7
			stem.bottom_radius = 0.9
			stem.height = 1.0
			stem.radial_segments = 8
			stem.rings = 0
			mesh = _moved_up(stem, 0.5)
		&"drop":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.92
			cone.bottom_radius = 0.0
			cone.height = 1.9
			cone.radial_segments = 20
			cone.rings = 0
			var tool := SurfaceTool.new()
			var ball := SphereMesh.new()
			ball.radius = 1.0
			ball.height = 2.0
			ball.radial_segments = 20
			ball.rings = 10
			tool.append_from(cone, 0, Transform3D(Basis.IDENTITY, Vector3(0, -1.3, 0)))
			tool.append_from(ball, 0, Transform3D.IDENTITY)
			mesh = tool.commit()
		&"arrow":
			# A thick arrowhead, nose to the north.
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			var rim: Array[Vector3] = [Vector3(0, 0, -1.35), Vector3(0.95, 0, 0.95), Vector3(0, 0, 0.45), Vector3(-0.95, 0, 0.95)]
			var peak := Vector3(0, 0.5, 0.05)
			for i in 4:
				for corner: Vector3 in [rim[i], rim[(i + 1) % 4], peak, rim[(i + 1) % 4], rim[i], -peak * 0.6]:
					tool.add_vertex(corner)
			tool.generate_normals()
			mesh = tool.commit()
		&"pool":
			var pool := PlaneMesh.new()
			pool.size = Vector2(2, 2)
			mesh = pool
	_shapes[named] = mesh
	return mesh


static func _moved_up(from: Mesh, by: float) -> Mesh:
	var tool := SurfaceTool.new()
	tool.append_from(from, 0, Transform3D(Basis.IDENTITY, Vector3(0, by, 0)))
	return tool.commit()


## Stand a pin on a world place, turned to `yaw` as things in the game are.
func _plant(pin: Dictionary, spot: Vector2, yaw := 0.0) -> void:
	if not (pin["spot"] as Vector2).is_equal_approx(spot):
		pin["spot"] = spot
		pin["way"] = way_of(spot)
		pin["land"] = _land(spot)
	var way: Vector3 = pin["way"]
	# The way north from here is the way the map's own -z runs over the ball.
	var north := (way_of(spot + Vector2(0, -20.0)) - way).slide(way).normalized()
	(pin["root"] as Node3D).basis = Basis(north.cross(way), way, -north) * Basis(Vector3.UP, yaw)


## Bring a pin to its size for this view and see whether the ball hides it.
func _settle(pin: Dictionary, shown: bool) -> void:
	var root: Node3D = pin["root"]
	var foot: Vector3 = pin["way"] * _radius(pin["land"])
	pin["seen"] = smoothstep(0.0, 0.06, (pin["way"] as Vector3).dot(_cam.position) - 1.0) if shown and is_painted() else 0.0
	root.visible = pin["seen"] > 0.0
	if not root.visible:
		pin["tip"] = Vector2.INF
		return
	var turned := root.basis.orthonormalized()
	var size_now := foot.distance_to(_cam.position) * _per_pixel()
	root.transform = Transform3D(turned.scaled(Vector3.ONE * size_now), foot)
	pin["base"] = _on_view(foot)
	pin["tip"] = _on_view(foot + turned.y * float(pin["tall"]) * size_now)


## The sine of the sun's height at a place, as globe_surface.gdshader reckons it.
func _sun_over(way: Vector3) -> float:
	return (way + Vector3(0, 0.9 * smoothstep(-0.2, 0.6, way.y), 0)).normalized().dot(_sun)


func _on_view(at: Vector3) -> Vector2:
	return _cam.unproject_position(at) * _view.size / Vector2(_vp.size)


## How much of the view, a unit away, one pixel covers.
func _per_pixel() -> float:
	return 2.0 * tan(deg_to_rad(FOV) * 0.5) / maxf(size.y, 1.0)


func _tend_pins() -> void:
	var beat := _seconds * 0.55
	for id in _places:
		var pin := _places[id]
		_settle(pin, true)
		var dark := 1.0 - smoothstep(-0.12, 0.08, _sun_over(pin["way"]))
		var light: ShaderMaterial = pin["light"]
		var chosen: bool = id == hovered or id == map.selected
		light.set_shader_parameter("tint", (Places.PLACES[id]["tint"] as Color).lerp(NIGHT_LAMP, dark))
		light.set_shader_parameter("pool", lerpf(0.5, 1.7, dark))
		light.set_shader_parameter("rings", 0.9 if chosen else 0.0)
		light.set_shader_parameter("beat", beat)
		(pin["head"] as Node3D).scale = Vector3.ONE * (10.5 if chosen else 8.0)
	var me := map.player_spot()
	if me.is_finite():
		var nose := map.player_nose()
		_plant(_me, me, atan2(-nose.x, -nose.z))
	_settle(_me, me.is_finite())
	(_me["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 0.8)
	var crate := map.drop_spot()
	if crate.is_finite():
		_plant(_drop, crate)
		(_drop["head"] as Node3D).rotation.y = _seconds * 1.4
	_settle(_drop, crate.is_finite())
	(_drop["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.3)
	var air := map.air_drop_spot()
	if air.is_finite():
		_plant(_air_drop, air)
		(_air_drop["head"] as Node3D).rotation.y = _seconds * 1.5
	_settle(_air_drop, air.is_finite())
	(_air_drop["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.4)
	var ambush := map.convoy_spot()
	if ambush.is_finite():
		_plant(_convoy, ambush)
		(_convoy["head"] as Node3D).rotation.y = _seconds * 1.7
	_settle(_convoy, ambush.is_finite())
	(_convoy["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.55)
	var live_event := map.event_spot()
	if live_event.is_finite():
		_plant(_event, live_event)
		(_event["head"] as Node3D).rotation.y = _seconds * 1.6
	_settle(_event, live_event.is_finite())
	(_event["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.5)
	var trade := map.trade_spot()
	if trade.is_finite():
		_plant(_trade, trade)
		(_trade["head"] as Node3D).rotation.y = _seconds * 1.2
	_settle(_trade, trade.is_finite())
	(_trade["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.1)
	var bosses: Array[Vector2] = map.world_boss_spots() if map.has_method("world_boss_spots") else []
	while _bosses.size() < bosses.size():
		_bosses.append(_pin(_ball.get_parent(), Color("FF6A2A"), &"gem", 9.0, 48.0, 58.0))
	for i in _bosses.size():
		if i < bosses.size():
			_plant(_bosses[i], bosses[i])
			(_bosses[i]["head"] as Node3D).rotation.y = _seconds * 1.85
		_settle(_bosses[i], i < bosses.size())
		(_bosses[i]["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.7 + i * 0.15)
	var raids: Array[Vector2] = map.raid_spots() if map.has_method("raid_spots") else []
	while _raids.size() < raids.size():
		_raids.append(_pin(_ball.get_parent(), Pins.RAID, &"gem", 8.0, 42.0, 52.0))
	for i in _raids.size():
		if i < raids.size():
			_plant(_raids[i], raids[i])
			(_raids[i]["head"] as Node3D).rotation.y = _seconds * 1.9
		_settle(_raids[i], i < raids.size())
		(_raids[i]["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.8 + i * 0.2)
	var lifts := map.extract_spots()
	while _extracts.size() < lifts.size():
		_extracts.append(_pin(_ball.get_parent(), Pins.EXTRACT, &"gem", 8.0, 42.0, 52.0))
	for i in _extracts.size():
		if i < lifts.size():
			_plant(_extracts[i], lifts[i])
			(_extracts[i]["head"] as Node3D).rotation.y = _seconds * 1.8
		_settle(_extracts[i], i < lifts.size())
		(_extracts[i]["light"] as ShaderMaterial).set_shader_parameter("beat", beat * 1.7 + i * 0.2)
	var vaults := map.vault_rows()
	while _vaults.size() < vaults.size():
		_vaults.append(_pin(_ball.get_parent(), Pins.TRADE, &"gem", 6.0, 24.0, 34.0))
	for i in _vaults.size():
		var pin := _vaults[i]
		if i < vaults.size():
			_plant(pin, vaults[i]["at"])
			((pin["head"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("tint", vaults[i]["tint"])
			(pin["light"] as ShaderMaterial).set_shader_parameter("tint", vaults[i]["tint"])
			(pin["light"] as ShaderMaterial).set_shader_parameter("beat", beat * (2.4 if vaults[i]["phase"] == 2 else 0.9) + i * 0.17)
		_settle(pin, i < vaults.size())
	# Small and low, and only once the globe is close enough to tell them apart.
	var drains := map.drain_rows()
	while _drains.size() < drains.size():
		_drains.append(_pin(_ball.get_parent(), drains[0]["tint"], &"gem", 3.4, 12.0, 0.0))
	for i in _drains.size():
		if i < drains.size():
			_plant(_drains[i], drains[i]["at"])
		_settle(_drains[i], i < drains.size() and _far < DRAINS_FROM)
	var held := map.base_marks()
	while _bases.size() < held.size():
		_bases.append(_pin(_ball.get_parent(), Pins.CLAN, &"gem", 6.0, 24.0, 40.0))
	for i in _bases.size():
		if i < held.size():
			_plant(_bases[i], held[i]["at"])
			var paint := (_bases[i]["head"] as MeshInstance3D).material_override as ShaderMaterial
			paint.set_shader_parameter("tint", held[i]["tint"])
			var glow: ShaderMaterial = _bases[i]["light"]
			glow.set_shader_parameter("tint", held[i]["tint"])
			glow.set_shader_parameter("pool", 1.5 if held[i]["power"] else 0.3)
			glow.set_shader_parameter("rings", 0.8 if held[i]["power"] else 0.0)
			glow.set_shader_parameter("beat", beat + i * 0.23)
		_settle(_bases[i], i < held.size())
	if Pins.has_waypoint():
		_plant(_flag, Vector2(Pins.waypoint().x, Pins.waypoint().z))
	_settle(_flag, Pins.has_waypoint())
	(_flag["light"] as ShaderMaterial).set_shader_parameter("rings", 0.0)
	var packs := map.hotspots()
	while _packs.size() < packs.size():
		_packs.append(_pin(_ball.get_parent(), CRIMSON, &"gem", 5.0, 7.0, 54.0))
	for i in _packs.size():
		if i < packs.size():
			_plant(_packs[i], packs[i])
		_settle(_packs[i], i < packs.size())
		(_packs[i]["light"] as ShaderMaterial).set_shader_parameter("beat", beat + i * 0.31)
	var cars := map.vehicle_spots()
	while _cars.size() < cars.size():
		_cars.append(_pin(_ball.get_parent(), Pins.VEHICLE, &"ball", 4.0, 3.0, 0.0))
	for i in _cars.size():
		if i < cars.size():
			_plant(_cars[i], cars[i])
		_settle(_cars[i], i < cars.size())
	var pings: Array = map.ping_spots() if map and map.has_method("ping_spots") else []
	while _pings.size() < pings.size():
		_pings.append(_pin(_ball.get_parent(), Color("F4F7FA"), &"gem", 7.0, 28.0, 36.0))
	for i in _pings.size():
		if i < pings.size():
			_plant(_pings[i], pings[i][0])
			var kind := String(pings[i][1])
			var tint := Color("F4F7FA")
			match kind:
				"hostile", "danger":
					tint = Color("FF3B3B")
				"loot":
					tint = Color("F7B317")
				"vehicle":
					tint = Color("3FD6FF")
				"objective":
					tint = Color("5CDB6A")
			if pings[i].size() > 2 and pings[i][2] is Color:
				tint = pings[i][2]
			(_pings[i]["light"] as ShaderMaterial).set_shader_parameter("tint", tint)
		_settle(_pings[i], i < pings.size())
	_tend_grid(beat)


func _tend_grid(beat: float) -> void:
	if map == null:
		return
	var rows: Array[Dictionary] = map.grid_rows() if map.has_method("grid_rows") else []
	while _grid.size() < rows.size():
		_grid.append(_pin(_ball.get_parent(), Color("2FBF6A"), &"gem", 6.0, 22.0, 28.0))
	for i in _grid.size():
		var pin := _grid[i]
		if i < rows.size():
			_plant(pin, rows[i]["at"])
			var on: bool = rows[i]["online"]
			var tint := Color("2FBF6A") if on else Color("E23A3A")
			((pin["head"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("tint", tint)
			(pin["light"] as ShaderMaterial).set_shader_parameter("tint", tint)
			(pin["light"] as ShaderMaterial).set_shader_parameter("pool", 1.6 if on else 0.25)
			(pin["light"] as ShaderMaterial).set_shader_parameter("beat", beat * (1.4 if on else 0.4) + i * 0.11)
		_settle(pin, i < rows.size())
	_draw_corridors()


func _draw_corridors() -> void:
	if _grid_lines == null or map == null or not map.has_method("grid_corridors"):
		return
	var mesh := ImmediateMesh.new()
	var live_paint := StandardMaterial3D.new()
	live_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	live_paint.albedo_color = Color("7CFFB2")
	live_paint.emission_enabled = true
	live_paint.emission = Color("7CFFB2")
	var dark_paint := StandardMaterial3D.new()
	dark_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark_paint.albedo_color = Color("5A2424")
	for row in map.grid_corridors():
		mesh.surface_begin(Mesh.PRIMITIVE_LINES, live_paint if row["live"] else dark_paint)
		mesh.surface_add_vertex(_on_ball(row["from"]))
		mesh.surface_add_vertex(_on_ball(row["to"]))
		mesh.surface_end()
	_grid_lines.mesh = mesh


func _on_ball(spot: Vector2) -> Vector3:
	return way_of(spot) * _radius(_land(spot))

# The view

func _on_shown() -> void:
	var on := is_visible_in_tree()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_pressing = false
	hovered = &""
	if not on or map == null:
		return
	# Come in from a little further out and to the west, and settle over the player.
	var me := map.player_spot()
	_spin = Vector2.ZERO
	_goal = look_of(way_of(me if me.is_finite() else Vector2.ZERO)) * 0.55 - Vector2(0, LEAN_BACK)
	_look = _goal - Vector2(0.55, 0.0)
	_going = true
	_want_far = ORBIT
	_far = FARTHEST


## Turn to a world place and come close.
func go_to(spot: Vector2, close := CLOSE) -> void:
	_goal = look_of(way_of(spot))
	_going = true
	_spin = Vector2.ZERO
	_want_far = minf(_want_far, close)


func go_to_place(id: StringName) -> void:
	go_to(Places.flat([id, 0.0, 0.0]))


## Finish every ease now, for a still.
func snap() -> void:
	if _going:
		_look = _goal
	_going = false
	_far = _want_far
	_ground = _land(spot_of(_front()))


func _front() -> Vector3:
	return Vector3(cos(_look.y) * sin(_look.x), cos(_look.y) * cos(_look.x), -sin(_look.y))


func _process(delta: float) -> void:
	_finish_survey()
	if not is_visible_in_tree() or map == null:
		return
	_seconds += delta
	_note_left = maxf(_note_left - delta, 0.0)
	_fit()
	_steer(delta)
	var high := smoothstep(0.75, 1.9, _far)
	_lift = lerpf(LIFT, ORBIT_LIFT, high)
	_place_camera()
	if map.zone:
		_sun = WorldAtmosphere.sun_direction(map.zone.atmosphere.time_of_day)
	var drift := _seconds * 0.0035
	for named in _paints:
		_paints[named].set_shader_parameter("sun", _sun)
	for named: StringName in [&"surface", &"clouds"]:
		_paints[named].set_shader_parameter("drift", drift)
	_paints[&"surface"].set_shader_parameter("pixel", _far * _per_pixel() * BALL)
	_paints[&"surface"].set_shader_parameter("lift", _lift)
	_paints[&"surface"].set_shader_parameter("clouds", high)
	_paints[&"clouds"].set_shader_parameter("shown", high)
	_paints[&"space"].set_shader_parameter("moon", -_sun)
	_tend_pins()
	if Heatmaps.live:
		Heatmaps.live.paint_globe(self)
	hovered = _place_at(_pointer) if _pointer.is_finite() and not _dragged else &""
	_signs.queue_redraw()


func _fit() -> void:
	# In real pixels, so the globe is as sharp as the screen it is on.
	var wide := size * get_viewport().get_screen_transform().get_scale()
	wide *= minf(1.0, LARGEST_VIEW / maxf(maxf(wide.x, wide.y), 1.0))
	var want := Vector2i(wide.round()).maxi(16)
	if _vp.size != want:
		_vp.size = want
	_vp.scaling_3d_scale = get_tree().root.scaling_3d_scale


func _steer(delta: float) -> void:
	var push := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), -Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
		push += stick if stick.length() > 0.2 else Vector2.ZERO
		var pull := Input.get_joy_axis(pads[0], JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pads[0], JOY_AXIS_TRIGGER_LEFT)
		if absf(pull) > 0.1:
			_want_far = clampf(_want_far * exp(-pull * delta * 1.6), NEAREST, FARTHEST)
	if push != Vector2.ZERO:
		_going = false
		_spin = _spin.lerp(push * KEY_SPIN * minf(_far * 0.6, 1.0), 1.0 - exp(-delta * 9.0))
	_far = lerpf(_far, _want_far, 1.0 - exp(-delta * 6.5))
	if _pressing:
		_look += _moved
		if delta > 0.0:
			_spin = _spin.lerp(_moved / delta, 1.0 - exp(-delta * 18.0))
		_moved = Vector2.ZERO
	elif _going:
		var gap := Vector2(wrapf(_goal.x - _look.x, -PI, PI), _goal.y - _look.y)
		_look += gap * (1.0 - exp(-delta * 4.5))
		_going = gap.length() > 0.0005
	else:
		_look += _spin * delta
		_spin *= exp(-delta * SPIN_FADE)
	_look = Vector2(wrapf(_look.x, -PI, PI), clampf(_look.y, -MOST_NORTH, MOST_NORTH))
	_ground = lerpf(_ground, _land(spot_of(_front())), 1.0 - exp(-delta * 5.0))


## Straight down from orbit, leaning over to the horizon on the way in.
func _place_camera() -> void:
	var front := _front()
	var north := Vector3(-sin(_look.y) * sin(_look.x), -sin(_look.y) * cos(_look.x), -cos(_look.y))
	var lean := TILT * (1.0 - smoothstep(0.45, 1.9, _far))
	var at := front * _radius(_ground)
	_cam.look_at_from_position(at + (front * cos(lean) - north * sin(lean)) * _far, at, north)


# The pointer

func handle(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(event.position, 0.84 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.19)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_from = event.position
				_dragged = false
				_going = false
				_spin = Vector2.ZERO
				_moved = Vector2.ZERO
			elif _pressing and not _dragged:
				_click(event.position)
			_pressing = event.pressed
			_dragged = _dragged and event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			Pins.clear_waypoint()
	elif event is InputEventMouseMotion:
		_pointer = event.position if Rect2(Vector2.ZERO, size).has_point(event.position) else Vector2.INF
		if not _pressing:
			return
		_dragged = _dragged or event.position.distance_to(_from) > DRAG
		if _dragged:
			var turn := _far * _per_pixel()
			_moved += Vector2(-event.relative.x / maxf(cos(_look.y), 0.25), event.relative.y) * turn


func _zoom_at(screen: Vector2, by: float) -> void:
	var before := _want_far
	_want_far = clampf(_want_far * by, NEAREST, FARTHEST)
	_spin = Vector2.ZERO
	if by >= 1.0:
		return
	# What is under the pointer stays about there.
	var hit := _hit(screen, _radius(_ground))
	if hit == Vector3.ZERO:
		return
	var from := _goal if _going else _look
	var under := look_of(hit.normalized())
	_goal = from + Vector2(wrapf(under.x - from.x, -PI, PI), under.y - from.y) * (1.0 - _want_far / before)
	_goal.y = clampf(_goal.y, -MOST_NORTH, MOST_NORTH)
	_going = true


func _click(screen: Vector2) -> void:
	if _on_pin(_flag, screen):
		Pins.clear_waypoint()
		return
	var id := _place_at(screen)
	if id != &"":
		place_picked.emit(id)
		return
	var way := land_at(screen)
	if way == Vector3.ZERO:
		return
	var spot := spot_of(way)
	if not is_known(spot):
		_note = "UNCHARTED  Waypoints stay inside the open world"
		_note_left = 2.4
		return
	Pins.set_waypoint(Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y))


func _place_at(screen: Vector2) -> StringName:
	var found: StringName = &""
	var nearest := HIT
	for id in _places:
		var gap := _gap(_places[id], screen)
		if gap < nearest:
			nearest = gap
			found = id
	return found


func _on_pin(pin: Dictionary, screen: Vector2) -> bool:
	return _gap(pin, screen) < HIT * 0.8


func _gap(pin: Dictionary, screen: Vector2) -> float:
	if pin["seen"] < 0.3 or not (pin["tip"] as Vector2).is_finite():
		return INF
	return Geometry2D.get_closest_point_to_segment(screen, pin["base"], pin["tip"]).distance_to(screen)


## Where a line of sight first meets a ball of this radius, or zero.
func _hit(screen: Vector2, radius: float) -> Vector3:
	var pixel := screen * Vector2(_vp.size) / size
	var from := _cam.project_ray_origin(pixel)
	var way := _cam.project_ray_normal(pixel)
	var along := from.dot(way)
	var inside := along * along - from.length_squared() + radius * radius
	if inside < 0.0 or along > 0.0:
		return Vector3.ZERO
	return from + way * (-along - sqrt(inside))


## The direction of the land under the pointer, hills and all, or zero for open space.
func land_at(screen: Vector2) -> Vector3:
	var last := _hit(screen, 1.0)
	if last == Vector3.ZERO:
		return Vector3.ZERO
	var first := _hit(screen, _radius(TALLEST))
	var low := 0.0
	var high := 1.0
	for i in 48:
		var at := first.lerp(last, (i + 1) / 48.0)
		if _is_under(at):
			low = i / 48.0
			high = (i + 1) / 48.0
			break
	for i in 6:
		var half := (low + high) * 0.5
		if _is_under(first.lerp(last, half)):
			high = half
		else:
			low = half
	return first.lerp(last, high).normalized()


func _is_under(at: Vector3) -> bool:
	return at.length() < _radius(_land(spot_of(at.normalized())))


# Names. Plain plates, no outlines.

func _draw_signs() -> void:
	if not is_painted():
		_words(size * 0.5, "CHARTING PLANET XENIA", 20, Pins.INK, true)
		return
	_taken.clear()
	Heatmaps.draw_header(_signs, Vector2(18, 28))
	for id in _places:
		_keep_clear(_places[id])
	_keep_clear(_me)
	_keep_clear(_flag)
	var me := map.player_spot()
	if _far > 0.8:
		for row in WorldMap.COUNTRY_NAMES:
			_country(row[1], row[0])
	if _seen(_flag):
		var far := "WAYPOINT"
		if me.is_finite():
			far += "  " + Pins.metres(me.distance_to(_flag["spot"]))
		_plate(_flag, far, "", Pins.GOLD, Pins.SLATE, "", true)
	if _seen(_me):
		_plate(_me, "YOU", "", Pins.SLATE, Pins.HERE, "", true)
	for id: StringName in [hovered, map.selected]:
		if id != &"" and _seen(_places[id]):
			var tint: Color = Places.PLACES[id]["tint"]
			_plate(_places[id], Places.PLACES[id]["name"], map.place_note(id), tint, Pins.SLATE, "", true)
		if map.selected == hovered:
			break
	if _seen(_drop):
		_plate(_drop, "SUPPLY DROP", "", Pins.SLATE, AMBER, "", false)
	if _seen(_air_drop):
		_plate(_air_drop, "SUPPLY DROP", "", Pins.SLATE, Color("FF8A2A"), "", false)
	if _seen(_convoy):
		_plate(_convoy, "CONVOY", "", Pins.SLATE, Color("E23A3A"), "", false)
	if _seen(_event):
		_plate(_event, "EVENT", "", Pins.SLATE, Color("FFB03A"), "", false)
	for pin in _bosses:
		if _seen(pin):
			_plate(pin, "BOSS", "", Pins.SLATE, Color("FF6A2A"), "", false)
	var held := map.base_marks()
	for i in mini(_bases.size(), held.size()):
		if held[i]["claimed"] and _seen(_bases[i]):
			var note := String(held[i]["status"])
			if held[i].has("emblem") and String(held[i]["emblem"]) != "":
				note = "%s  ·  %s" % [note, String(held[i]["emblem"]).capitalize()]
			_plate(_bases[i], held[i]["name"], note, Pins.SLATE, (held[i]["tint"] as Color).lightened(0.25), "", false)
	for id in _places:
		if id != hovered and id != map.selected and _seen(_places[id]):
			var look := Places.PLACES[id]
			_plate(_places[id], look["name"], "", Pins.SLATE, (look["tint"] as Color).lightened(0.25), look["icon"], false)
	var vaults := map.vault_rows()
	for i in mini(_vaults.size(), vaults.size()):
		if _seen(_vaults[i]):
			_plate(_vaults[i], vaults[i]["name"], vaults[i]["status"], Pins.SLATE, vaults[i]["tint"], "", false)
	if _far < 1.3:
		for i in mini(_bases.size(), held.size()):
			if not held[i]["claimed"] and _seen(_bases[i]):
				_plate(_bases[i], held[i]["name"], held[i]["status"], Pins.SLATE, Pins.CLAN, "", false)
		for pin in _packs:
			if _seen(pin):
				_plate(pin, "HOTSPOT", "", Pins.SLATE, Color("FF8A84"), "", false)
	if _note_left > 0.0:
		var shown := minf(_note_left * 2.5, 1.0)
		var font := get_theme_default_font()
		var wide := font.get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		_fill(Rect2(size.x * 0.5 - wide * 0.5 - 14.0, size.y - 66.0, wide + 28.0, 32.0), Color(Pins.SLATE, 0.92 * shown))
		_words(Vector2(size.x * 0.5, size.y - 44.0), _note, 16, Color(Pins.INK, shown), true)


func _seen(pin: Dictionary) -> bool:
	return pin["seen"] > 0.5 and Rect2(Vector2.ZERO, size).grow(-8.0).has_point(pin["tip"])


func _keep_clear(pin: Dictionary) -> void:
	if _seen(pin):
		_taken.append(Rect2(pin["tip"], Vector2.ZERO).grow(9.0))


## Large and quiet, on the land it names.
func _country(spot: Vector2, named: String) -> void:
	var way := way_of(spot)
	var seen := smoothstep(0.25, 0.6, way.dot(_cam.position.normalized()) - 1.0 / _cam.position.length() + 0.25)
	var at := _on_view(way * 1.02)
	var half := get_theme_default_font().get_string_size(named, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x * 0.5 + 8.0
	if seen > 0.05 and at.x > half and at.x < size.x - half:
		_words(at, named, 17, Color(Pins.INK, 0.8 * seen), true)


## A name beside its pin, on the first side with room. One with none waits, unless it must show.
func _plate(pin: Dictionary, title: String, under: String, back: Color, ink: Color, icon: String, must: bool) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	if under != "":
		wide = maxf(wide, font.get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	var before := 27.0 if icon != "" else 0.0
	var room := Vector2(wide + 18.0 + before, 43.0 if under != "" else 25.0)
	var tip: Vector2 = pin["tip"]
	var best := Rect2()
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(1, -0.9), Vector2(-1, -0.9), Vector2(1, 0.9), Vector2(-1, 0.9), Vector2(0, 1)]:
		var middle := tip + side * (room * 0.5 + Vector2(14, 13))
		var box := Rect2(middle - room * 0.5, room)
		if not Rect2(Vector2.ZERO, size).encloses(box) or _taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
			continue
		best = box
		break
	if not best.has_area():
		if not must:
			return
		best = Rect2((tip + Vector2(14, -room.y * 0.5)).clamp(Vector2.ZERO, size - room), room)
	_taken.append(best.grow(2.0))
	var seen: float = pin["seen"]
	_fill(best, Color(back, 0.9 * seen))
	if icon != "":
		Signs.badge(_signs, icon, best.position + Vector2(14.0, 12.5), ink)
	_signs.draw_string(font, best.position + Vector2(9.0 + before, 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(ink, seen))
	if under != "":
		_signs.draw_string(font, best.position + Vector2(9.0, 35.0), under, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(ink, 0.85 * seen))


func _fill(box: Rect2, tint: Color) -> void:
	_box.bg_color = tint
	_signs.draw_style_box(_box, box)


func _words(at: Vector2, text: String, size_px: int, tint: Color, centred: bool) -> void:
	var font := get_theme_default_font()
	if centred:
		at.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x * 0.5
	_signs.draw_string(font, at + Vector2(1, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(0, 0.02, 0.05, 0.55 * tint.a))
	_signs.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, tint)
