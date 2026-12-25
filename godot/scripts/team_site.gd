extends Node3D
## Base for team maps that own their layout. Each map fills in its spawns, objectives,
## bot routes and flag lanes, then draws itself with a merged-mesh Kit.
## Positions are map-local: y 0 is the main ground, blue starts at +z, orange at -z.

const Kit := preload("res://scripts/map_kit.gd")
const FLOOR := Boot.PLANET_RADIUS
const BLUE := Color("75DCFF")
const ORANGE := Color("FFAA69")
const TITLES := {
	"team_deathmatch": "TEAM DEATHMATCH", "domination": "DOMINATION", "hardpoint": "HARDPOINT",
	"kill_confirmed": "KILL CONFIRMED", "search_destroy": "SEARCH & DESTROY", "capture_flag": "CAPTURE THE FLAG",
}

var map_id := ""
var mode_id := "team_deathmatch"

# --- Layout, filled in by each map ----------------------------------------------------
var spawns: Array = [[], []]
var zones: Array = []
var hills: Array = []
var sites: Array = []
var flags: Array = []
## Named places bots walk between, and which of them connect.
var places: Dictionary = {}
var links: Array = []
## Flag runner lanes as [blue left, blue right, orange left, orange right].
var lanes: Array = []
var holds: Array = []

var _kit: Kit


func _lift(spots: Array) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for at: Vector3 in spots:
		out.append(at + Vector3.UP * (FLOOR + 0.05))
	return out


func spawn_points(team: int) -> Array[Vector3]:
	return _lift(spawns[team])


func route_points() -> Array[Vector3]:
	return _lift(places.values())


func route_edges() -> Array[Vector2i]:
	var names := places.keys()
	var out: Array[Vector2i] = []
	for pair: Array in links:
		out.append(Vector2i(names.find(pair[0]), names.find(pair[1])))
	return out


func zone_points() -> Array[Vector3]:
	return _lift(zones)


func hill_points() -> Array[Vector3]:
	return _lift(hills)


func site_points() -> Array[Vector3]:
	return _lift(sites)


func flag_points() -> Array[Vector3]:
	return _lift(flags)


func flag_lane(team: int, left: bool) -> Array[Vector3]:
	return _lift(lanes[team * 2 + (0 if left else 1)])


func hold_point(team: int) -> Vector3:
	return _lift(holds)[team]


## The same place seen from the other team's side: a half turn around the middle.
static func twin(at: Vector3) -> Vector3:
	return Vector3(-at.x, at.y, -at.z)


# --- Building -------------------------------------------------------------------------

func _ready() -> void:
	position.y = FLOOR
	_kit = Kit.new()
	_light()
	_build()
	_objective_pads()
	var made := _kit.commit(self, Kit.painted(), ["floor", "far", "glow", "water", "fine"])
	if made.has("glow"):
		made["glow"].material_override = Kit.glowing(1.25)
	_dress(made)
	Kit.hold_effects(self)


func _light() -> void: pass
func _build() -> void: pass
## Lets a map give its own materials to named batches.
func _dress(_made: Dictionary) -> void: pass


func _sky(path: String, settings := {}) -> ShaderMaterial:
	var dome := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 900.0
	ball.height = 1800.0
	ball.radial_segments = 48
	ball.rings = 24
	dome.mesh = ball
	var paint := ShaderMaterial.new()
	paint.shader = load(path)
	for key: String in settings:
		paint.set_shader_parameter(key, settings[key])
	dome.material_override = paint
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	return paint


func _air(back: Color, fill: Color, strength: float, haze: Color, thickness: float) -> void:
	var node := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = back
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = fill
	air.ambient_light_energy = strength
	air.fog_enabled = thickness > 0.0
	air.fog_light_color = haze
	air.fog_density = thickness
	air.fog_sky_affect = 0.0
	WorldGrade.apply(air)
	node.environment = air
	add_child(node)


func _sun(way: Vector3, tint: Color, energy: float, reach: float) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.light_color = tint
	sun.light_energy = energy
	sun.basis = Basis.looking_at(-way.normalized(), Vector3.UP)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = reach
	add_child(sun)
	Kit.smooth_shadows(self, sun)
	return sun


func _lamp(at: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = _kit.frame * at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	add_child(lamp)


# --- Solids. They follow the Kit's frame, like everything drawn. ------------------------

func _body(shape: Shape3D, place: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 3
	body.collision_mask = 0
	body.transform = _kit.frame * place
	var hit := CollisionShape3D.new()
	hit.shape = shape
	body.add_child(hit)
	add_child(body)


## A solid block between two corners, without any drawing.
func _block(low: Vector3, high: Vector3) -> void:
	_solid((low + high) * 0.5, (high - low).abs())


func _solid(at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var form := BoxShape3D.new()
	form.size = size
	_body(form, Transform3D(turn, at))


func _pillar(foot: Vector3, radius: float, tall: float) -> void:
	var form := CylinderShape3D.new()
	form.radius = radius
	form.height = tall
	_body(form, Transform3D(Basis.IDENTITY, foot + Vector3.UP * tall * 0.5))


func _hull(points: PackedVector3Array) -> void:
	var form := ConvexPolygonShape3D.new()
	form.points = points
	_body(form, Transform3D.IDENTITY)


## A full wedge from a low edge to a high edge; side is the half-width direction.
func _wedge(low: Vector3, high: Vector3, side: Vector3, depth := 0.0) -> void:
	var foot := Vector3(high.x, low.y - depth, high.z)
	var toe := low - Vector3.UP * depth
	_hull(PackedVector3Array([low - side, low + side, high - side, high + side, foot - side, foot + side, toe - side, toe + side]))


# --- Drawing --------------------------------------------------------------------------

func _brick(low: Vector3, high: Vector3, color: Color, bevel := 0.05) -> void:
	_kit.box((low + high) * 0.5, (high - low).abs(), color, Basis.IDENTITY, bevel)


## Drawn and solid at once.
func _mass(low: Vector3, high: Vector3, color: Color, bevel := 0.05) -> void:
	_block(low, high)
	_brick(low, high, color, bevel)


func _flat(x0: float, z0: float, x1: float, z1: float, y: float, color: Color) -> void:
	_kit.quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, color)


func _words(text: String, at: Vector3, yaw: float, size: int, color: Color, lying := false) -> Label3D:
	var words := Label3D.new()
	words.text = text
	words.font_size = size
	words.pixel_size = 0.006
	words.modulate = color
	words.outline_size = 0
	words.double_sided = false
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	if lying:
		turn = turn * Basis(Vector3.RIGHT, -PI * 0.5)
	words.transform = _kit.frame * Transform3D(turn, at)
	add_child(words)
	return words


## Sweeps a cross-section along a path. Each profile point is (across, up); each strip has a colour.
func _sweep(path: PackedVector3Array, profile: PackedVector2Array, colors: Array) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in path.size():
		var ahead := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		var side := Vector3(-ahead.z, 0, ahead.x).normalized()
		var row := PackedVector3Array()
		for p in profile:
			row.append(path[i] + side * p.x + Vector3.UP * p.y)
		rows.append(row)
	for i in rows.size() - 1:
		var ahead := path[i + 1] - path[i]
		var side := Vector3(-ahead.z, 0, ahead.x).normalized()
		for k in profile.size() - 1:
			var edge := profile[k + 1] - profile[k]
			# The profile runs clockwise seen along the path, so outside is on its left.
			var out := side * -edge.y + Vector3.UP * edge.x
			_kit.quad(rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k + 1], out, colors[k])


# --- Objective pads -------------------------------------------------------------------

func _objective_pads() -> void:
	_kit.frame = Transform3D.IDENTITY
	_kit.ground_shade = false
	var spots: Array = []
	var names: Array = []
	match mode_id:
		"domination":
			spots = zones
			names = ["A", "B", "C"]
		"hardpoint":
			spots = hills
			names = ["1", "2", "3", "4"]
		"search_destroy":
			spots = sites
			names = ["A", "B"]
		"capture_flag":
			spots = flags
			names = ["", ""]
	for i in spots.size():
		var tint := Color("FFF1CF")
		if mode_id == "capture_flag":
			tint = BLUE if i == 0 else ORANGE
		_pad(spots[i], tint, names[i])
	_kit.ground_shade = true


## A painted ring with corner ticks. Flat enough to walk over, clear from any side.
func _pad(at: Vector3, tint: Color, letter: String) -> void:
	_kit.batch = "fine"
	for i in 28:
		if i % 7 == 0:
			continue
		var a := TAU * (i - 0.42) / 28.0
		var b := TAU * (i + 0.42) / 28.0
		var p := at + Vector3.UP * 0.032
		_kit.quad(p + Vector3(cos(a), 0, sin(a)) * 1.95, p + Vector3(cos(b), 0, sin(b)) * 1.95, p + Vector3(cos(b), 0, sin(b)) * 2.2, p + Vector3(cos(a), 0, sin(a)) * 2.2, Vector3.UP, tint)
	if letter != "":
		_words(letter, at + Vector3.UP * 0.036, 0.0, 260, tint, true)
