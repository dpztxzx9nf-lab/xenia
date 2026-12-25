extends Node3D
## Crossover Station. The same symmetric collision/nav layout is dressed per mode.
const FLOOR := Boot.PLANET_RADIUS
const BLUE := Color("75DCFF")
const ORANGE := Color("FFAA69")
const WHITE := Color("EEE8DD")
const WIDTH := 39.0
const LENGTH := 39.0
const MODE: Dictionary = {
	"team_deathmatch": ["01", "TEAM DEATHMATCH", Color("FFAA74"), Color("8B5166"), Color("526B87")],
	"domination": ["02", "DOMINATION", Color("E9BC65"), Color("8C7150"), Color("647965")],
	"hardpoint": ["03", "HARDPOINT", Color("79D9C8"), Color("4D8184"), Color("53748E")],
	"kill_confirmed": ["04", "KILL CONFIRMED", Color("F58D9C"), Color("884F68"), Color("695F89")],
	"search_destroy": ["05", "SEARCH & DESTROY", Color("B9BEF3"), Color("665E80"), Color("54667D")],
	"capture_flag": ["06", "CAPTURE THE FLAG", Color("C2DF8D"), Color("667B63"), Color("577D8D")],
}
const XS: Array[float] = [-15.0, 0.0, 15.0]
const ZS: Array[float] = [-15.0, -10.0, 0.0, 10.0, 15.0]
const SKY := """
shader_type sky;
void sky() {
	vec3 d=normalize(EYEDIR);
	vec3 light=normalize(vec3(-0.51,0.18,-0.85));
	float f=max(0.0,dot(light,d));
	float y=max(0.0,d.y);
	vec3 rim=mix(vec3(0.59,0.40,0.59),vec3(1.00,0.63,0.44),pow(f,5.0));
	vec3 sky=mix(rim,vec3(0.20,0.31,0.54),smoothstep(0.0,0.69,y));
	float b=sin(d.y*63.0+d.x*11.0+sin(d.x*5.0))*0.5+0.5;
	sky+=vec3(0.08,0.045,0.045)*pow(b,4.0)*smoothstep(0.06,0.10,y)*(1.0-smoothstep(0.15,0.26,y));
	sky+=vec3(0.91,0.47,0.22)*pow(f,130.0)*0.27;
	COLOR=mix(sky,vec3(1.52,1.07,0.64),smoothstep(0.99940,0.99965,f));
}
"""
var mode_id: String = "team_deathmatch"
var _id := "01"
var _title := "TEAM DEATHMATCH"
var _tone := ORANGE
var _trim: Material
var _shell: Material
var _cargo: Material
var _panels: Material
var _mark: Material
var _blue: Material
var _orange: Material
var _accent: Material
var _soil: Material
var _rail: Material


static func _world(point: Vector3) -> Vector3:
	return point + Vector3.UP * FLOOR


static func _points(flat: Array[Vector2]) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for at in flat:
		result.append(_world(Vector3(at.x,0.05,at.y)))
	return result


static func spawn_points(team: int) -> Array[Vector3]:
	var side := 1.0 if team == 0 else -1.0
	return _points([Vector2(-10.5,15.4 * side),Vector2(-3.8,15.2 * side),
		Vector2(3.8,15.2 * side),Vector2(10.5,15.4 * side)])


static func route_points() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for z in ZS:
		for x in XS:
			result.append(_world(Vector3(x,0.05,z)))
	return result


static func route_edges() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for row in ZS.size():
		for col in XS.size():
			var node := row * XS.size() + col
			if col < XS.size() - 1:
				result.append(Vector2i(node,node+1))
			if row < ZS.size() - 1:
				result.append(Vector2i(node,node+XS.size()))
	return result


static func zone_points() -> Array[Vector3]:
	return _points([Vector2(-14.5,0),Vector2(0,0),Vector2(14.5,0)])


static func hill_points() -> Array[Vector3]:
	return _points([Vector2(0,0),Vector2(-14.7,-8.2),Vector2(14.7,7.8),Vector2(0,-12.9)])


static func site_points() -> Array[Vector3]:
	return _points([Vector2(-13.9,-6.9),Vector2(13.9,-6.9)])


static func flag_points() -> Array[Vector3]:
	return _points([Vector2(0,16.9),Vector2(0,-16.9)])


## The lane points a flag runner passes on the way to the enemy flag.
static func flag_lane(team: int, left: bool) -> Array[Vector3]:
	var side := 1.0 if team == 0 else -1.0
	var x := -15.0 if left else 15.0
	return _points([Vector2(x,15.0 * side),Vector2(x,-15.0 * side)])


## Where a supporting fighter waits when nobody threatens the team's half.
static func hold_point(team: int) -> Vector3:
	return _world(Vector3(0,0.05,3.5 if team == 0 else -3.5))


func _ready() -> void:
	var spec: Array = MODE.get(mode_id,MODE["team_deathmatch"])
	_id = spec[0]
	_title = spec[1]
	_tone = spec[2]
	_trim = Boot.matte(Color("252F44"))
	_shell = Boot.matte(spec[3])
	_cargo = Boot.matte(spec[4])
	_panels = Boot.matte(Color("626F82"))
	_mark = Boot.matte(Color("A1A7A7"))
	_blue = Boot.unshaded(BLUE)
	_orange = Boot.unshaded(ORANGE)
	_accent = Boot.unshaded(_tone)
	_soil = Boot.matte(Color("777686"))
	_rail = Boot.matte(Color("3B4A65"))
	_environment()
	_geometry()
	_backdrop()
	_mode_dressing()


func _environment() -> void:
	var environment := WorldEnvironment.new()
	var look := Environment.new()
	look.background_mode = Environment.BG_SKY
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SKY
	material.shader = shader
	var sky := Sky.new()
	sky.sky_material = material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	look.sky = sky
	look.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color = Color("D6E0FB")
	look.ambient_light_energy = 0.69
	WorldGrade.apply(look)
	environment.environment = look
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.position.y = FLOOR + 10.0
	sun.light_color = Color("FFD3A8")
	sun.light_energy = 0.83
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	add_child(sun)
	sun.look_at(sun.global_position - Vector3(-0.45,0.62,-0.65))


func _geometry() -> void:
	_box(Vector3(0,-0.48,0),Vector3(WIDTH,0.96,LENGTH),_soil,true)
	_box(Vector3(0,-2.40,0),Vector3(38.9,3.0,38.9),_trim)
	for x: float in [-19.35,19.35]:
		_box(Vector3(x,2.5,0),Vector3(0.46,5.0,39.0),_panels,true)
		_box(Vector3(x * 0.985,4.18,0),Vector3(0.04,0.25,38.0),_trim)
		_box(Vector3(x * 0.982,4.24,0),Vector3(0.042,0.08,38.0),_accent)
		for z: float in [-13.5,-4.5,4.5,13.5]:
			_box(Vector3(x * 0.981,2.40,z),Vector3(0.27,4.78,0.78),_trim)
		for z: float in [-14,-7,0,7,14]:
			_box(Vector3(x * 0.920,0.012,z),Vector3(0.07,0.025,2.1),_mark)
	for s: float in [-1,1]:
		var z0 := s * 19.35
		var accent := _blue if s > 0.0 else _orange
		var tint := BLUE if s > 0.0 else ORANGE
		_box(Vector3(0,2.52,z0),Vector3(39.0,5.04,0.5),_panels,true)
		_box(Vector3(0,3.04,z0 - s * 0.26),Vector3(38.2,0.31,0.05),_trim)
		_box(Vector3(0,3.08,z0 - s * 0.29),Vector3(37.6,0.072,0.04),accent)
		_box(Vector3(0,1.93,z0 - s * 0.28),Vector3(11.5,2.6,0.08),_trim)
		_sign("%s  /  ARRIVALS" % ("NORTHBOUND" if s < 0.0 else "SOUTHBOUND"), Vector3(0,2.32,z0 - s * 0.34),0.0 if s < 0.0 else PI,62,tint)
		for side: float in [-1.0,1.0]:
			_box(Vector3(side * 14.0,0.015,s * 16.5),Vector3(8.7,0.03,0.12),accent)
			_box(Vector3(side * 7.40,0.019,s * 17.86),Vector3(7.1,0.04,0.12),accent)
		for side: float in [-1,1]:
			_container(Vector3(side * 8.1,0,s * 5.3),s * side > 0.0)
			# Low luggage crates offset from route segments and mirrors.
			_cart(Vector3(side * 6.6,0,s * 12.6),s * side > 0.0)
			_cart(Vector3(side * 17.1,0,s * 5.9),s * side > 0.0)
		for x: float in [-2.65,2.65]:
			_box(Vector3(x,0.011,s * 6.45),Vector3(0.10,0.022,13.0),_mark)
		for x: float in [-12.4,12.4]:
			_box(Vector3(x,0.010,s * 9.25),Vector3(0.075,0.020,17.4),_mark)
	# Bridged terminal sign above combat sightlines, supported on existing cargo.
	for x: float in [-8.10,8.10]:
		_box(Vector3(x,4.10,4.1),Vector3(0.43,2.60,0.5),_trim)
	_box(Vector3(0,5.50,4.10),Vector3(17.20,0.53,0.52),_rail)
	_box(Vector3(0,5.13,4.10),Vector3(13.6,0.19,0.34),_accent)
	_box(Vector3(0,5.97,4.10),Vector3(13.15,1.26,0.48),_trim)
	_sign("CROSSOVER  /  STATION",Vector3(0,5.97,4.36),0.0,76,_tone)
	_sign("CROSSOVER  /  STATION",Vector3(0,5.97,3.84),PI,76,_tone)


func _container(at: Vector3, alternate: bool) -> void:
	var color := _cargo if alternate else _shell
	_box(at + Vector3.UP * 1.44,Vector3(5.9,2.88,4.74),color,true)
	_box(at + Vector3.UP * 2.86,Vector3(6.0,0.16,4.78),_trim)
	for side: float in [-1,1]:
		_box(at+Vector3(0,0.21,side * 2.375),Vector3(5.9,0.23,0.05),_trim)
		for rib in range(-6,7):
			_box(at+Vector3(float(rib)*0.44,1.44,side * 2.39),Vector3(0.085,2.35,0.10),_rail)
		_box(at+Vector3(side * 2.98,1.44,0),Vector3(0.10,2.67,4.73),_trim)
		for end: float in [-1,1]:
			_box(at+Vector3(side * 2.96,1.44,end * 2.34),Vector3(0.13,2.94,0.12),_panels)
		_box(at+Vector3(0,2.17,side * 2.455),Vector3(2.74,0.50,0.035),color)
		_sign("CARGO   "+_id,at+Vector3(0,2.18,side * 2.485),0.0 if side > 0.0 else PI,38,WHITE)


func _cart(at: Vector3, alternate: bool) -> void:
	_box(at+Vector3.UP * 0.66,Vector3(2.78,1.32,1.34),_cargo if alternate else _shell,true)
	_box(at+Vector3.UP * 1.27,Vector3(2.81,0.18,1.39),_trim)
	_box(at+Vector3.UP * 0.17,Vector3(2.83,0.17,1.39),_trim)
	for side: float in [-1,1]:
		_box(at+Vector3(side*1.18,0.62,0),Vector3(0.08,0.77,1.4),_rail)
		_box(at+Vector3(0,1.00,side*0.69),Vector3(2.1,0.055,0.04),_accent)


func _mode_dressing() -> void:
	var points: Array[Vector3] = []
	var names: PackedStringArray = []
	match mode_id:
		"domination":
			points = zone_points()
			names = ["A","B","C"]
		"hardpoint":
			points = hill_points()
			names = ["01","02","03","04"]
		"search_destroy":
			points = site_points()
			names = ["A","B"]
		"capture_flag":
			points = flag_points()
			names = ["BLUE","ORANGE"]
		"kill_confirmed":
			points = _points([Vector2(0,0)])
			names = ["ID"]
		_:
			points = _points([Vector2(0,0)])
			names = ["X"]
	for i in points.size():
		var local := points[i] - Vector3.UP * FLOOR
		local.y = 0.026
		var mark_color := _tone
		var mat := _accent
		if mode_id == "capture_flag":
			mark_color = BLUE if i == 0 else ORANGE
			mat = _blue if i == 0 else _orange
		_box(local - Vector3.UP * 0.016,Vector3(2.6,0.020,2.6),_trim)
		for a: float in [-1.0,1.0]:
			_box(local + Vector3(a*1.28,0,0),Vector3(0.068,0.022,2.65),mat)
			_box(local + Vector3(0,0,a*1.28),Vector3(2.65,0.022,0.068),mat)
		var label := _sign(names[i],local + Vector3.UP * 0.018,0.0,90,mark_color)
		label.rotation.x = -PI * 0.5
	_sign(_title,Vector3(0,4.15,-19.08),0.0,60,_tone)
	_sign(_title,Vector3(0,4.15,19.08),PI,60,_tone)


func _backdrop() -> void:
	var layers: Array[Material] = [
		Boot.matte(Color("586789")),Boot.matte(Color("665F80")),Boot.matte(Color("786B87")),
	]
	var high := Boot.matte(Color("485673"))
	var light := Boot.unshaded(Color("EBAA78"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 711
	_box(Vector3(0,-5.0,0),Vector3(260,0.3,260),layers[0])
	for row in 2:
		for i in 22:
			var theta := TAU*float(i)/22.0 + float(row)*0.14
			var ring := 36.0+float(row)*21.0+rng.randf_range(-5.0,4.75)
			var x := cos(theta)*ring
			var z := sin(theta)*ring
			var y := rng.randf_range(2.0,13.7)+row*2.0
			var wid := rng.randf_range(4.9,9.7)
			var dep := rng.randf_range(4.5,8.8)
			_box(Vector3(x,(y-9.0)*0.5,z),Vector3(wid,y+9.0,dep),layers[i%layers.size()])
			_box(Vector3(x,y-0.06,z),Vector3(wid+0.3,0.38,dep+0.3),high)
			if i%3 == 1:
				_box(Vector3(x+0.35,y+0.78,z),Vector3(wid*0.67,1.65,dep*0.69),high)
			if row==0:
				var facing := 1.0 if z<0 else -1.0
				for win in 6:
					var offset := (float(win%3)-1.0)*wid*0.24
					var h := y-1.7-floorf(float(win)/3.0)*1.7
					_box(Vector3(x+offset,h,z + dep*0.51*facing),Vector3(wid*0.126,0.48,0.04),light)


func _sign(value: String, at: Vector3, yaw: float, size: int, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.position = _world(at)
	label.rotation.y = yaw
	label.font_size = size
	label.outline_size = 0
	label.pixel_size = 0.01
	label.modulate = tint
	add_child(label)
	return label


func _box(at: Vector3, size: Vector3, material: Material, solid: bool = false) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material
	if not solid:
		node.position = _world(at)
		add_child(node)
		return node
	var body := StaticBody3D.new()
	body.position = _world(at)
	body.collision_layer = 3
	body.collision_mask = 0
	var hit := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = size
	hit.shape = volume
	body.add_child(hit)
	body.add_child(node)
	add_child(body)
	return node

