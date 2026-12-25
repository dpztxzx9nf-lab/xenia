extends "res://scripts/team_map.gd"
## Three 4v4 venues sharing the established coordinate contract, not the cover layouts.
var map_id := "foundry"
var _floor_mat: Material
var _stone: Material
var _detail: Material
var _hot: Material
var _glass: Material
var _sky_top := Color("4C536D")
var _sky_low := Color("E99B6E")
var _warm := Color("FFD3A8")
var _fill := Color("BCCDEE")
var _venue := "FOUNDRY"
const SKY_B := """
shader_type sky;
uniform vec4 top : source_color;
uniform vec4 horizon : source_color;
uniform vec3 sun_dir;
void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(0.0, d.y);
	float disk = max(0.0, dot(d, normalize(sun_dir)));
	float cloud = sin(d.y * 52.0 + sin(d.x * 8.0)*2.0) * sin(d.y * 123.0 + d.x * 6.0);
	vec3 base = mix(horizon.rgb,top.rgb,smoothstep(0.0,0.66,h));
	base += vec3(0.11,0.09,0.07) * max(0.0,cloud) * smoothstep(0.07,0.19,h) * (1.0-smoothstep(0.22,0.55,h));
	base += vec3(0.75,0.37,0.17) * pow(disk,38.0) * 0.28;
	COLOR = mix(base,vec3(2.0,1.63,1.02),smoothstep(0.9992,0.99965,disk));
}
"""

func _ready() -> void:
	var spec: Array = MODE.get(mode_id, MODE["team_deathmatch"])
	_title = spec[1]
	_tone = spec[2]
	_id = spec[0]
	_trim = Boot.matte(Color("2C3445"))
	_accent = Boot.unshaded(_tone)
	_blue = Boot.unshaded(BLUE)
	_orange = Boot.unshaded(ORANGE)
	match map_id:
		"terminal":
			_set_theme("TERMINAL  /  APRON 07",["88848A","66858F","454E65","80EDFF","6B9EAE"],["7D91B6","F8CFA2","FFF0DF","C6D8EC"])
		"canals":
			_set_theme("CANALS  /  VECCHIA",["8F8F7D","A38A70","576871","F7D08D","397D90"],["4D6E91","F3B28E","FFD2AB","CADBE9"])
		_:
			_set_theme("FOUNDRY  /  MILL 09",["786B66","80564F","433F4C","FFAD58","615967"],["555C76","FFA977","FFD1AA","B6CBDC"])
	_scenery_environment()
	_box(Vector3(0,-0.51,0),Vector3(39.0,1.02,39.0),_floor_mat,true)
	_box(Vector3(0,-2.46,0),Vector3(39.1,2.9,39.1),_trim)
	match map_id:
		"terminal":
			_terminal()
		"canals":
			_canals()
		_:
			_foundry()
	_team_gates()
	_mode_dressing()

func _set_theme(title: String, mats: Array, palette: Array) -> void:
	_venue = title
	_floor_mat = Boot.matte(Color(mats[0]))
	_stone = Boot.matte(Color(mats[1]))
	_detail = Boot.matte(Color(mats[2]))
	_hot = Boot.unshaded(Color(mats[3]))
	_glass = Boot.matte(Color(mats[4]))
	_sky_top = Color(palette[0])
	_sky_low = Color(palette[1])
	_warm = Color(palette[2])
	_fill = Color(palette[3])

func _scenery_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = _fill
	env.ambient_light_energy = 0.71
	var shader := Shader.new()
	shader.code = SKY_B
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("top",_sky_top)
	material.set_shader_parameter("horizon",_sky_low)
	var dir := Vector3(-0.68,0.28,-0.52).normalized()
	if map_id == "terminal":
		dir = Vector3(0.21,0.42,-0.62).normalized()
	elif map_id == "canals":
		dir = Vector3(0.70,0.20,-0.52).normalized()
	material.set_shader_parameter("sun_dir",dir)
	var sky := Sky.new()
	sky.sky_material = material
	env.sky = sky
	var env_node := WorldEnvironment.new()
	WorldGrade.apply(env)
	env_node.environment = env
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.light_color = _warm
	sun.light_energy = 0.90
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	sun.position = _world(Vector3(0,12,0))
	sun.look_at(sun.global_position - dir)

func _team_gates() -> void:
	for side: float in [-1.0,1.0]:
		var accent := _blue if side > 0.0 else _orange
		var tint := BLUE if side > 0.0 else ORANGE
		var yaw := 0.0 if side < 0.0 else PI
		_box(Vector3(0,0.83,side * 19.34),Vector3(39.0,1.66,0.36),_detail,true)
		_box(Vector3(0,1.66,side * 19.29),Vector3(39.0,0.10,0.43),accent)
		_box(Vector3(0,3.36,side * 18.97),Vector3(11.3,0.75,0.29),_trim)
		_sign(_venue,Vector3(0,3.35,side * 18.80),yaw,56,tint)
		for x: float in [-5.48,5.48]:
			_box(Vector3(x,1.78,side * 19.2),Vector3(0.30,3.56,0.36),_detail)
		for x: float in [-12.4,12.4]:
			_box(Vector3(x,0.022,side * 17.72),Vector3(8.8,0.035,0.075),accent)
		for n in 5:
			_box(Vector3((float(n)-2.0)*0.55,0.019,side * 17.9),Vector3(0.29,0.035,0.80),accent)
	for x: float in [-19.32,19.32]:
		_box(Vector3(x,0.74,0),Vector3(0.45,1.48,39.0),_detail,true)

func _foundry() -> void:
	var iron := Boot.matte(Color("383A47"))
	var rust := Boot.matte(Color("A4543C"))
	var soot := Boot.matte(Color("5D4E54"))
	var rail := Boot.matte(Color("A1948A"))
	_box(Vector3(0,-3.55,0),Vector3(160,0.22,160),soot)
	for side: float in [-1.0,1.0]:
		# Tall plant exterior with chimneys, sawtooth glazing, and cool metal frames.
		_box(Vector3(side*25.6,3.1,0),Vector3(10.5,12.0,42.0),_stone)
		for i in 6:
			var z := (float(i) - 2.5) * 7.2
			_box(Vector3(side*20.27,3.8,z),Vector3(0.24,6.9,0.75),iron)
			_box(Vector3(side*20.18,6.65,z),Vector3(0.18,0.52,5.3),_hot)
			_box(Vector3(side*23.9,10.2,z),Vector3(7.0,2.3,6.0),soot).rotation.z = side*0.17
		for z: float in [-14.0,1.0,14.0]:
			_cylinder(Vector3(side*26.1,15.53,z),1.48,16.2,rust)
			_cylinder(Vector3(side*26.1,23.55,z),1.66,0.43,iron)
			for y: float in [10.5,13.6,20.5,22.05]:
				_cylinder(Vector3(side*26.1,y,z),1.56,0.34,rail)
		# The long train of furnaces is cover, independent of the perpendicular ingot racks.
		var x := side*8.0
		var z := side*5.65
		_box(Vector3(x,1.42,z),Vector3(7.0,2.84,3.64),iron,true)
		_box(Vector3(x,2.92,z),Vector3(7.16,0.26,3.78),rust)
		for offset: float in [-2.22,0.0,2.22]:
			_box(Vector3(x+offset,1.45,z-1.841),Vector3(1.65,1.45,0.07),rust)
			_box(Vector3(x+offset,1.51,z-1.884),Vector3(1.27,0.80,0.05),_hot)
			_box(Vector3(x+offset,2.33,z+0.49),Vector3(1.25,0.36,2.1),_stone)
		var rack := Vector3(-side*8.3,0,side*5.37)
		_box(rack+Vector3.UP*0.87,Vector3(4.44,1.74,3.4),_stone,true)
		for i in 5:
			_box(rack+Vector3((float(i)-2.0)*0.88,1.82,0),Vector3(0.70,0.21,3.45),rust)
		var loading := Vector3(side*5.30,0,-side*11.86)
		_box(loading+Vector3.UP*0.68,Vector3(3.7,1.36,1.47),iron,true)
		_box(loading+Vector3.UP*1.39,Vector3(3.82,0.11,1.52),rail)
		for z_mark: float in [-8.7,8.7]:
			_box(Vector3(side*7.7,0.016,z_mark),Vector3(10.1,0.031,0.07),_hot)
	# Two heavy gantry rails visually tie buildings without interrupting lanes.
	for z: float in [-9.2,9.2]:
		_box(Vector3(0,7.75,z),Vector3(42.0,0.48,0.56),rail)
		_box(Vector3(0,7.42,z+0.18),Vector3(41.8,0.16,0.11),_hot)
	_box(Vector3(0,6.9,9.2),Vector3(5.64,0.70,3.08),rust)
	_box(Vector3(0,6.3,9.2),Vector3(3.7,0.55,0.51),iron)

func _terminal() -> void:
	var glass_light := Boot.matte(Color("98B4BD"))
	var concrete := Boot.matte(Color("CAB9AB"))
	var navy := Boot.matte(Color("354B64"))
	var yellow := Boot.unshaded(Color("FFE596"))
	_box(Vector3(0,-3.55,0),Vector3(170.0,0.24,175.0),_detail)
	# Jet bridge and departure concourse form the terminal's recognizable outline.
	_box(Vector3(-27.2,2.2,-3.0),Vector3(13.4,8.75,49.0),concrete)
	for i in 12:
		var z := (float(i)-5.5)*4.08
		_box(Vector3(-20.39,3.73,z-3.0),Vector3(0.11,3.42,3.78),_glass)
		_box(Vector3(-20.26,5.35,z-3.0),Vector3(0.15,0.22,3.80),_hot)
		_box(Vector3(-20.18,3.72,z-1.12),Vector3(0.15,3.30,0.10),navy)
	_box(Vector3(-25.2,7.25,-3),Vector3(17.9,1.25,51.0),navy).rotation.z = 0.08
	_box(Vector3(3.2,7.95,-8.8),Vector3(46.5,2.62,2.6),navy)
	_box(Vector3(3.2,8.12,-7.46),Vector3(45.2,1.35,0.078),glass_light)
	for i in 18:
		_box(Vector3((float(i)-8.5)*2.52+3.2,8.09,-7.38),Vector3(0.10,1.44,0.09),_detail)
	_sign("GATE  07    /    BAGGAGE",Vector3(-5.0,7.48,-7.32),0.0,72,Color("DCFAFF"))
	_box(Vector3(28,1.3,-13.0),Vector3(5.2,10.0,5.2),concrete)
	_box(Vector3(28,7.6,-13.0),Vector3(7.3,2.8,7.3),glass_light)
	_box(Vector3(28,9.14,-13.0),Vector3(8.0,0.35,7.8),navy)
	_cylinder(Vector3(28,11.3,-13.0),0.13,4.0,_hot)
	# Apron cargo containers stand crosswise to foundry ovens; ULD carts are separate low cover.
	for side: float in [-1.0,1.0]:
		var x := side*9.12
		var z := -side*5.30
		_box(Vector3(x,1.36,z),Vector3(3.05,2.72,6.40),navy,true)
		_box(Vector3(x,2.78,z),Vector3(3.19,0.20,6.49),glass_light)
		for i in 8:
			_box(Vector3(x-1.546,1.38,z+(float(i)-3.5)*0.73),Vector3(0.069,2.09,0.15),glass_light)
		_sign("XNA / 07",Vector3(x,1.72,z+3.26),0.0,33,Color("D5F4FF"))
		for offset: float in [-1.3,1.30]:
			var at := Vector3(side*5.8,0,side*5.4+offset*0.82)
			_box(at+Vector3.UP*0.60,Vector3(3.0,1.2,1.50),concrete,true)
			_box(at+Vector3.UP*1.19,Vector3(3.1,0.12,1.55),navy)
			_box(at+Vector3.UP*0.42+Vector3(0,0,0.77),Vector3(2.85,0.12,0.03),yellow)
		var kiosk := Vector3(side*10.9,0,side*11.97)
		_box(kiosk+Vector3.UP*0.81,Vector3(3.8,1.62,1.85),glass_light,true)
		_box(kiosk+Vector3.UP*1.63,Vector3(3.97,0.17,1.99),navy)
		for i in 6:
			_box(Vector3(side*2.39,0.018,(float(i)-2.5)*5.75),Vector3(0.13,0.035,2.7),yellow)
	# Distant simplified parked aircraft, beyond the playable perimeter.
	_cylinder(Vector3(32.3,-0.10,7.7),1.38,18.7,concrete).rotation.x = PI*0.5
	_box(Vector3(32.3,0.35,8.6),Vector3(15.9,0.24,3.4),concrete).rotation.y = -0.14
	_box(Vector3(32.3,1.55,15.0),Vector3(0.34,3.3,3.15),navy).rotation.x = -0.19

func _canals() -> void:
	var water := Boot.matte(Color("407D8B"))
	var plaster := Boot.matte(Color("C5A489"))
	var tile := Boot.matte(Color("854F4B"))
	var shade := Boot.matte(Color("4C5B64"))
	var ivory := Boot.matte(Color("CABDA6"))
	_box(Vector3(0,-2.8,0),Vector3(170.0,0.24,160.0),water)
	for side: float in [-1.0,1.0]:
		for i in 8:
			var z := (float(i)-3.5)*5.4
			_box(Vector3(side*26.9,1.22,z),Vector3(7.2,7.30,5.22),plaster if i%2==0 else _stone)
			_roof(Vector3(side*26.9,5.0,z),Vector3(7.72,2.2,5.50),tile)
			for y: float in [0.8,2.8,4.05]:
				for off: float in [-1.27,1.27]:
					_box(Vector3(side*23.23,y,z+off),Vector3(0.16,1.25,0.89),shade)
					_box(Vector3(side*23.117,y-0.25,z+off),Vector3(0.10,0.47,0.64),_hot)
			for j in 3:
				_box(Vector3(side*21.5,-2.60,z+(float(j)-1)*1.25),Vector3(2.7-j*0.52,0.04,0.024),ivory)
		# Piazza cover: low stone traverse breaks and a separate tall arcade kiosk.
		var arcade := Vector3(side*9.35,0,side*5.72)
		_box(arcade+Vector3.UP*1.39,Vector3(2.55,2.78,5.20),plaster,true)
		_roof(arcade+Vector3.UP*2.78,Vector3(3.12,1.0,5.56),tile)
		for offset: float in [-1.73,0.0,1.73]:
			_box(arcade+Vector3(-1.29,1.14,offset),Vector3(0.07,1.57,0.90),shade)
			_box(arcade+Vector3(-1.33,1.15,offset),Vector3(0.05,0.92,0.63),_hot)
		# The fountain surrounds are solid; no navigable water or hidden floor holes.
		var basin := Vector3(side*7.45,0,-side*5.62)
		_box(basin+Vector3.UP*0.60,Vector3(6.05,1.20,2.78),plaster,true)
		_box(basin+Vector3.UP*1.224,Vector3(5.70,0.05,2.43),water)
		for t: float in [-1.0,1.0]:
			_box(basin+Vector3(0,1.27,t*1.37),Vector3(6.14,0.16,0.14),ivory)
			_box(basin+Vector3(t*3.01,1.27,0),Vector3(0.14,0.16,2.75),ivory)
		_cylinder(basin+Vector3.UP*1.52,0.40,0.72,ivory)
		_cylinder(basin+Vector3.UP*1.86,0.66,0.14,ivory)
		var market := Vector3(side*7.05,0,side*12.18)
		_box(market+Vector3.UP*0.64,Vector3(4.70,1.28,1.61),_stone,true)
		_box(market+Vector3.UP*1.31,Vector3(4.76,0.16,1.69),ivory)
		for i in 5:
			for j in 3:
				_box(Vector3(side*(2.9+float(j)*0.92),0.015,(float(i)-2.0)*3.25+side*1.62),Vector3(0.83,0.029,0.41),ivory)
		# Outside the colliding parapets, arch bridges read across the water.
		for z: float in [-11.2,11.2]:
			var arch_mid := side*21.80
			for i in 9:
				var t := (float(i)-4)/4.0
				var y := -0.95+(1.0-t*t)*1.24
				_box(Vector3(arch_mid+t*3.25,y,z),Vector3(0.89,0.42,2.44),ivory)
			_box(Vector3(side*22.5,-0.08,z-1.18),Vector3(5.40,0.15,0.12),tile)

func _cylinder(at: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 16
	var mesh := MeshInstance3D.new()
	mesh.mesh = cyl
	mesh.position = _world(at)
	mesh.material_override = mat
	add_child(mesh)
	return mesh

func _roof(at: Vector3,size: Vector3,mat: Material) -> void:
	for side: float in [-1.0,1.0]:
		var slope := _box(at + Vector3(side*size.x*0.25,size.y*0.25,0),Vector3(Vector2(size.x*0.52,size.y*0.53).length(),0.16,size.z),mat)
		slope.rotation.z = -side*atan2(size.y,size.x)


