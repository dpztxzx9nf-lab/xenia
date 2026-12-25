extends Node3D

const FLOOR := Boot.PLANET_RADIUS
const IDS := ["courier_yard", "skybridge", "arcade"]
var map_id := "courier_yard"
var _inks := {}


func _ready() -> void:
	match map_id:
		"skybridge":
			_skybridge()
		"arcade":
			_arcade()
		_:
			_courier()


func _world(tone: Color, ambient: Color, light: Color, angle: Vector3, floor_color: Color, edge_color: Color, wall_height: float) -> void:
	var env := WorldEnvironment.new()
	var look := Environment.new()
	look.background_mode = Environment.BG_COLOR
	look.background_color = tone
	look.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color = ambient
	look.ambient_light_energy = 0.63
	WorldGrade.apply(look)
	env.environment = look
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = angle
	sun.light_color = light
	sun.light_energy = 0.94
	sun.shadow_enabled = true
	add_child(sun)
	_box(Vector3(0,-0.35,0),Vector3(22,0.7,29),floor_color,true)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side*10.8,wall_height*0.5,0),Vector3(0.45,wall_height,28),edge_color,true)
		_box(Vector3(0,wall_height*0.5,side*13.8),Vector3(22,wall_height,0.45),edge_color,true)
		_box(Vector3(0,0.016,side*9.5),Vector3(3.8,0.025,0.12),Color("85D9F0") if side > 0.0 else Color("FFAE77"))


func _courier() -> void:
	var asphalt := Color("5A656D")
	var pale := Color("DCCCAF")
	var copper := Color("BC533A")
	var pigment := Color("498F86")
	_world(Color("D2AC8D"),Color("E8CAB5"),Color("FFE1B7"),Vector3(-52,-36,0),asphalt,Color("364751"),4.3)
	for side: float in [-1.0,1.0]:
		# Both teams see equivalent cover around the offset cargo island.
		_container(Vector3(side*2.1,0,side*3.25),Vector3(3.0,2.7,4.75),copper if side > 0 else pigment)
		_container(Vector3(side*6.35,0,-side*3.65),Vector3(2.1,1.7,2.75),pigment if side > 0 else copper)
		_box(Vector3(-side*5.0,0.38,side*7.3),Vector3(1.6,0.76,3.0),Color("87988F"),true)
		_box(Vector3(-side*5.0,0.8,side*7.3),Vector3(1.66,0.08,3.04),pale)
		for z in [-12.4,-8.8,-5.2,-1.6,2.0,5.6,9.2,12.8]:
			_box(Vector3(side*8.7,0.008,z),Vector3(0.12,0.012,1.85),pale)
		_box(Vector3(0,2.48,side*13.53),Vector3(9.3,1.15,0.10),Color("222E37"))
		_sign("COURIER  /  YARD",Vector3(0,2.52,side*13.46),0.0 if side < 0.0 else PI,pale)
		for i in 3:
			_box(Vector3(side*(9.4+float(i)*4.1),3.45,-side*17.1),Vector3(3.8,6.9-float(i)*0.9,5.0),Color("735F53"))
		_gantry(side)
	for i in 9:
		_box(Vector3(-1.85 + float(i)*0.46,0.013,0),Vector3(0.24,0.024,1.7),Color("C5A86F"))


func _container(at: Vector3, size: Vector3, paint: Color) -> void:
	_box(at+Vector3.UP*size.y*0.5,size,paint,true)
	for face: float in [-1.0,1.0]:
		for h in 8:
			var z := at.z + (float(h)-3.5)*size.z/8.0
			_box(Vector3(at.x+face*size.x*0.505,at.y+size.y*0.50,z),Vector3(0.065,size.y*0.85,0.10),paint.darkened(0.22))
		for corner: float in [-1.0,1.0]:
			_box(Vector3(at.x+face*size.x*0.48,at.y+size.y*0.50,at.z+corner*size.z*0.493),Vector3(0.12,size.y*1.01,0.18),paint.lightened(0.28))


func _gantry(side: float) -> void:
	var stone := Color("6B5C56")
	var y := 7.0
	var x := side*12.7
	_box(Vector3(x,y*0.5,-10.6),Vector3(0.43,y,0.56),stone)
	_box(Vector3(x,y,-4.1),Vector3(0.42,0.48,13.4),stone)
	for step in 7:
		_box(Vector3(x,y+0.36,-10.1+float(step)*1.85),Vector3(0.22,0.75,0.13),stone)
	_box(Vector3(x,y+0.7,-4.1),Vector3(0.25,0.19,13.4),Color("A47A52"))


func _skybridge() -> void:
	var graphite := Color("344C5E")
	var outline := Color("5287A7")
	var ice := Color("9BDDEA")
	var obsidian := Color("213544")
	_world(Color("92BEDD"),Color("D7ECFD"),Color("E3F4FF"),Vector3(-39,37,0),Color("61798A"),graphite,1.16)
	_box(Vector3(0,-1.04,0),Vector3(18.8,0.72,27.4),obsidian)
	for side: float in [-1.0,1.0]:
		# Paired turbines split mid while the two edge paths remain open.
		_box(Vector3(side*3.5,1.23,side*0.8),Vector3(2.55,2.46,6.2),graphite,true)
		_box(Vector3(side*3.5,2.51,side*0.8),Vector3(2.63,0.11,6.27),outline)
		for bar in 7:
			_box(Vector3(side*2.196,1.50,side*0.8-2.4+float(bar)*0.8),Vector3(0.07,0.66,0.16),obsidian)
		_box(Vector3(side*6.2,0.58,-side*6.65),Vector3(2.6,1.16,1.25),outline,true)
		_box(Vector3(side*6.2,1.17,-side*6.65),Vector3(2.58,0.08,0.17),ice)
		_box(Vector3(side*10.8,1.21,0),Vector3(0.56,0.09,28),ice)
		_box(Vector3(0,1.21,side*13.8),Vector3(22,0.09,0.56),ice)
		for i in 6:
			var z := -11.3+float(i)*4.45
			_box(Vector3(side*10.59,1.9,z),Vector3(0.16,1.6,0.17),graphite)
		for i in 5:
			var x := side*(13.1+float(i)*3.7)
			var z := -19.0+float(i)*6.8
			var top := 2.4+sin(float(i)*1.3)*3.0
			_box(Vector3(x,top-5.0,z),Vector3(2.65,10.0,3.6),Color("50748E").lightened(float(i)*0.07))
			_box(Vector3(x,top+0.03,z),Vector3(2.71,0.11,3.65),Color("9ED8E4"))
		_box(Vector3(0,0.9,side*13.51),Vector3(7.8,0.48,0.10),obsidian)
		_sign("SKYBRIDGE",Vector3(0,0.94,side*13.45),0.0 if side < 0 else PI,ice,0.009)
	for i in 7:
		_box(Vector3(0,0.015,-9.0+float(i)*3.0),Vector3(0.12,0.02,0.78),ice)
	_box(Vector3(0,7.2,0.0), Vector3(22,0.32,0.42), graphite)
	for side: float in [-1.0,1.0]:
		_box(Vector3(side*10.65,3.65,0.0), Vector3(0.26,7.3,0.28), graphite)


func _arcade() -> void:
	var wall := Color("51415F")
	var pink := Color("E37FAF")
	var teal := Color("64CECF")
	var grape := Color("8F75A8")
	var carpet := Color("6A5776")
	_world(Color("322438"),Color("E8DDEB"),Color("F7E8F4"),Vector3(-58,22,0),carpet,wall,4.7)
	for side: float in [-1.0,1.0]:
		# Booth islands make shorter curved routes instead of container lanes.
		_box(Vector3(side*4.8,1.34,0),Vector3(2.55,2.68,5.25),grape,true)
		_box(Vector3(side*4.8,2.72,0),Vector3(2.62,0.13,5.3),pink if side > 0 else teal)
		for i in 4:
			var z := float(i)*1.3-1.95
			_box(Vector3(side*3.507,1.85,z),Vector3(0.09,0.58,0.9),Color("25203B"))
			_box(Vector3(side*3.456,1.87,z),Vector3(0.035,0.40,0.62),pink if i % 2 else teal)
		_box(Vector3(side*1.9,1.02,side*4.35),Vector3(4.05,2.04,0.62),Color("685282"),true)
		_box(Vector3(side*1.9,2.07,side*4.35),Vector3(4.08,0.10,0.68),teal if side > 0 else pink)
		_box(Vector3(side*8.5,0.58,side*6.35),Vector3(1.4,1.16,1.8),grape,true)
		_box(Vector3(side*10.47,2.66,0),Vector3(0.12,0.16,27.8),teal if side > 0 else pink)
		_box(Vector3(0,2.9,side*13.53),Vector3(8.8,1.15,0.10),Color("241C32"))
		_sign("ARCADE  /  CLUB",Vector3(0,2.91,side*13.46),0.0 if side < 0 else PI,pink if side > 0 else teal)
		for i in 6:
			var z := -11.25+float(i)*4.5
			_box(Vector3(side*10.55,2.22,z),Vector3(0.15,4.45,0.42),Color("533B66"))
	for i in 7:
		for j in 4:
			_box(Vector3(-2.7+float(j)*1.8,0.014,-8.2+float(i)*2.7),Vector3(0.74,0.016,0.34),Color("907999") if (i+j)%2 == 0 else Color("796688"))
	_box(Vector3(0,6.05,0),Vector3(21.8,0.22,28),Color("352541"))
	for along in [-8.0, 0.0, 8.0]:
		var fill := OmniLight3D.new()
		fill.position = Vector3(0.0, FLOOR + 5.44, along)
		fill.omni_range = 14.0
		fill.omni_attenuation = 0.9
		fill.light_color = Color("F7E8FC")
		fill.light_energy = 0.78
		fill.shadow_enabled = false
		add_child(fill)
	for i in 6:
		var z := -10.8+float(i)*4.3
		_box(Vector3(0,5.71,z),Vector3(16.8,0.11,0.18),teal if i%2 == 0 else pink)


func _box(at: Vector3, size_: Vector3, color: Color, solid := false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size_
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	if not _inks.has(color):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = color
		surface.roughness = 0.9
		_inks[color] = surface
	visual.material_override = _inks[color]
	if not solid:
		if size_.y <= 0.025:
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.position = at + Vector3.UP*FLOOR
		add_child(visual)
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at + Vector3.UP*FLOOR
	var shape := CollisionShape3D.new()
	var collision := BoxShape3D.new()
	collision.size = size_
	shape.shape = collision
	body.add_child(shape)
	body.add_child(visual)
	add_child(body)


func _sign(value: String, at: Vector3, yaw: float, ink: Color, px := 0.011) -> void:
	var title := Label3D.new()
	title.text = value
	title.position = at + Vector3.UP*FLOOR
	title.rotation.y = yaw
	title.font_size = 76
	title.pixel_size = px
	title.outline_size = 0
	title.modulate = ink
	title.shaded = false
	add_child(title)

