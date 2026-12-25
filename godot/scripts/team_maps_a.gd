extends Node3D
## Three symmetric arenas share a vetted bot graph, but have different cover geometry.
const FLOOR := Boot.PLANET_RADIUS
const TEAM_MODE := {
	"team_deathmatch": "TEAM DEATHMATCH", "domination": "DOMINATION", "hardpoint": "HARDPOINT",
	"kill_confirmed": "KILL CONFIRMED", "search_destroy": "SEARCH & DESTROY", "capture_flag": "CAPTURE THE FLAG",
}
const XS: Array[float] = [-15.0,0.0,15.0]
const ZS: Array[float] = [-15.0,-10.0,0.0,10.0,15.0]
const BLUE := Color("72D7F3")
const ORANGE := Color("FF9B69")
const SKY := """
shader_type sky;
uniform vec3 horizon;
uniform vec3 top_color;
uniform vec3 sun_dir;
uniform vec3 glow;
void sky() {
	vec3 d=normalize(EYEDIR);
	float y=max(0.0,d.y);
	float f=max(0.0,dot(d,normalize(sun_dir)));
	vec3 h=mix(horizon,glow,pow(f,7.0)*0.66);
	vec3 col=mix(h,top_color,smoothstep(0.012,0.66,y));
	float w=sin(d.y*89.0+d.x*7.0+sin(d.x*4.0))*0.5+0.5;
	col+=glow*0.106*pow(w,5.0)*smoothstep(0.025,0.09,y)*(1.0-smoothstep(0.13,0.47,y));
	col+=glow*pow(f,190.0)*0.24;
	COLOR=mix(col,vec3(1.56,1.19,0.81),smoothstep(0.99943,0.99965,f));
}
"""
const WATER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
varying vec3 world_position;
void vertex() { world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
	vec2 p=world_position.xz;
	vec2 q=p-CAMERA_POSITION_WORLD.xz;
	float w=sin(p.y*0.48+p.x*0.14+sin(p.x*0.23)*0.43+TIME*0.54)*0.67;
	w+=sin(p.y*1.08-p.x*0.21+TIME*0.33)*0.29;
	float wave=smoothstep(0.09,0.98,w);
	float far=length(q);
	float reflect_sun=pow(max(0.0,dot(normalize(q+vec2(0.0001)),normalize(vec2(-0.6,-0.8)))),58.0);
	vec3 col=mix(vec3(0.12,0.28,0.36),vec3(0.23,0.44,0.50),wave);
	col=mix(col,vec3(0.63,0.49,0.50),smoothstep(80.0,650.0,far)*0.85);
	ALBEDO=col+vec3(0.49,0.24,0.08)*reflect_sun*wave;
}
"""
var map_id: String = "harbor"
var mode_id: String = "team_deathmatch"
var _main: Material
var _dark: Material
var _accent: Material
var _side_a: Material
var _side_b: Material
var _ground: Material
var _line: Material
var _blue: Material
var _orange: Material
var _tone := Color.WHITE


static func _world(p: Vector3) -> Vector3:
	return p + Vector3.UP * FLOOR


static func _points(flat: Array[Vector2]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in flat:
		out.append(_world(Vector3(p.x,0.05,p.y)))
	return out


static func spawn_points(team: int) -> Array[Vector3]:
	var side := 1.0 if team == 0 else -1.0
	return _points([Vector2(-10.5,15.4*side),Vector2(-3.8,15.2*side),Vector2(3.8,15.2*side),Vector2(10.5,15.4*side)])


static func route_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for z in ZS:
		for x in XS:
			out.append(_world(Vector3(x,0.05,z)))
	return out


static func route_edges() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for row in ZS.size():
		for col in XS.size():
			var idx := row*XS.size()+col
			if col<XS.size()-1:
				out.append(Vector2i(idx,idx+1))
			if row<ZS.size()-1:
				out.append(Vector2i(idx,idx+XS.size()))
	return out


static func zone_points() -> Array[Vector3]:
	return _points([Vector2(-14.5,0), Vector2(0,0), Vector2(14.5,0)])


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
	_blue = Boot.unshaded(BLUE)
	_orange = Boot.unshaded(ORANGE)
	match map_id:
		"courtyard":
			_palette("D4BAA3","674C53","FFCB83","A17064","638278","AD9690","E3CEC2")
			_atmosphere(Vector3(0.89,0.64,0.60),Vector3(0.36,0.45,0.68),Vector3(0.98,0.76,0.59),Vector3(-0.75,0.2,-0.63),Color("FFD1A4"),0.85)
			_common_floor(true)
			_courtyard()
		"metro":
			_palette("BDD4D5","2E5462","BCEFE2","6CAEB6","D3AA74","657D88","A1BFC9")
			_atmosphere(Vector3(0.70,0.82,0.86),Vector3(0.26,0.48,0.69),Vector3(0.99,0.81,0.59),Vector3(-0.44,0.34,-0.86),Color("FFE4BE"),1.04)
			_common_floor(true)
			_metro()
		_:
			_palette("8B9CA2","263B4A","FFCB72","B26150","527A85","626E76","B6B3A2")
			_atmosphere(Vector3(0.86,0.51,0.38),Vector3(0.25,0.34,0.58),Vector3(1.0,0.65,0.39),Vector3(-0.59,0.16,-0.79),Color("FFC99D"),0.93)
			_common_floor(false)
			_harbor()
	_objective_dressing()


func _palette(main: String,dark: String,tone: String,a: String,b: String,ground: String,line: String) -> void:
	_main=Boot.matte(Color(main))
	_dark=Boot.matte(Color(dark))
	_tone=Color(tone)
	_accent=Boot.unshaded(_tone)
	_side_a=Boot.matte(Color(a))
	_side_b=Boot.matte(Color(b))
	_ground=Boot.matte(Color(ground))
	_line=Boot.matte(Color(line))


func _atmosphere(horizon: Vector3,high: Vector3,glow: Vector3,light_dir: Vector3,tint: Color,energy: float) -> void:
	var world:=WorldEnvironment.new()
	var look:=Environment.new()
	look.background_mode=Environment.BG_SKY
	var sky:=Sky.new()
	var program:=Shader.new()
	program.code=SKY
	var material:=ShaderMaterial.new()
	material.shader=program
	material.set_shader_parameter("horizon",horizon)
	material.set_shader_parameter("top_color",high)
	material.set_shader_parameter("sun_dir",light_dir)
	material.set_shader_parameter("glow",glow)
	sky.sky_material=material
	sky.process_mode=Sky.PROCESS_MODE_QUALITY
	look.sky=sky
	look.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color=Color("DAE3F1")
	look.ambient_light_energy=0.73
	WorldGrade.apply(look)
	world.environment=look
	add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.position.y=FLOOR+9.0
	sun.light_energy=energy
	sun.light_color=tint
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=100.0
	add_child(sun)
	sun.look_at(sun.global_position-Vector3(light_dir.x,maxf(light_dir.y,0.54),light_dir.z))


func _common_floor(wall: bool) -> void:
	_box(Vector3(0,-0.52,0),Vector3(39,1.04,39),_ground,true)
	var h:=3.6 if wall else 1.18
	for side: float in [-1.0,1.0]:
		_box(Vector3(side*19.40,h*0.5,0),Vector3(0.43,h,39),_dark,true)
		_box(Vector3(0,h*0.5,side*19.40),Vector3(39,h,0.43),_dark,true)
		_box(Vector3(side*19.38,h-0.11,0),Vector3(0.47,0.097,39),_main)
		_box(Vector3(0,h-0.11,side*19.38),Vector3(39,0.097,0.47),_main)
		var home:=_blue if side>0.0 else _orange
		for x: float in [-13.0,0.0,13.0]:
			_box(Vector3(x,0.019,side*17.4),Vector3(8.7,0.038,0.065),home)
		for z: float in [-12.0,-6.0,0.0,6.0,12.0]:
			_box(Vector3(side*18.0,0.012,z),Vector3(0.08,0.024,1.6),_line)


func _harbor() -> void:
	var waves:=Shader.new()
	waves.code=WATER
	var water_mat:=ShaderMaterial.new()
	water_mat.shader=waves
	var plane:=PlaneMesh.new()
	plane.size=Vector2(1750,1750)
	var sea:=_mesh(self,_world(Vector3(0,-5.5,0)),plane,water_mat)
	sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(Vector3(0,-1.20,0),Vector3(39.4,0.28,39.4),_main)
	for z: float in [-17.0,-8.0,0.0,8.0,17.0]:
		for x: float in [-18.8,18.8]:
			_cylinder(Vector3(x,-3.25,z),0.42,5.0,_dark)
	for s: float in [-1.0,1.0]:
		for flank: float in [-1.0,1.0]:
			var p:=Vector3(flank*8.6,0,s*5.1)
			_wharf_shed(p,s*flank>0.0)
			_box(Vector3(flank*3.5,0.59,s*7.0),Vector3(1.8,1.18,1.28),_main,true)
			_box(Vector3(flank*3.5,1.10,s*7.0),Vector3(1.86,0.16,1.32),_accent)
			_box(Vector3(flank*17.35,0.012,s*5.85),Vector3(0.10,0.024,4.5),_accent)
		_flooress("PIER  /  07",Vector3(0,0.035,s*13.65),0.0 if s>0.0 else PI,106,_tone)
	for x: float in [-2.2,2.2]:
		_box(Vector3(x,0.013,0),Vector3(0.085,0.026,35.0),_line)
	_crane(-26.1,-7.4,1.0)
	_crane(25.7,9.4,-1.0)
	_box(Vector3(-42,-4.4,-8),Vector3(18.5,2.2,45.5),_dark)
	_box(Vector3(-42,-3.15,-8),Vector3(18.0,0.38,45.0),_main)
	_box(Vector3(68,-4.1,-59),Vector3(48.0,2.2,100.0),_dark)
	_box(Vector3(68,-1.4,-59),Vector3(36.0,4.0,75.0),_side_a)
	_box(Vector3(-23.4,9.46,-3.03),Vector3(10.3,0.95,0.24),_dark)
	_label("HARBOR  /  QUAY 07",Vector3(-23.4,9.46,-2.90),0.0,68,_tone)


func _wharf_shed(at: Vector3, alternate: bool) -> void:
	var color:=_side_a if alternate else _side_b
	_box(at+Vector3.UP*1.51,Vector3(4.25,3.02,7.25),color,true)
	_box(at+Vector3.UP*3.01,Vector3(4.46,0.18,7.53),_dark)
	for side: float in [-1,1]:
		for rib in range(-5,6):
			_box(at+Vector3(side*2.144,1.45,float(rib)*0.57),Vector3(0.09,2.5,0.09),_main)
		_box(at+Vector3(0,1.50,side*3.642),Vector3(3.80,2.65,0.068),_dark)
		for i in 5:
			_box(at+Vector3(0,0.49+float(i)*0.48,side*3.69),Vector3(3.57,0.049,0.044),_main)
		_label("QUAY 07",at+Vector3(0,2.35,side*3.716),0 if side>0.0 else PI,43,_tone)


func _crane(x: float,z: float,direction: float) -> void:
	for side: float in [-1,1]:
		for xoff: float in [-1.9,1.9]:
			_box(Vector3(x+xoff,2.75,z+side*4.3),Vector3(0.49,13.0,0.49),_main)
		_box(Vector3(x+direction*3.0,9.23,z+side*4.3),Vector3(13.7,0.66,0.62),_accent)
		_box(Vector3(x+direction*4.9,8.75,z+side*4.3),Vector3(9.3,0.37,0.43),_dark)
		for j in range(5):
			var block:=_box(Vector3(x+direction*(float(j)*2.48-1.3),9.73,z+side*4.3),Vector3(0.11,0.90,0.38),_main)
			block.rotation.z=(-0.52 if j%2==0 else 0.52)
	_box(Vector3(x+direction*4.5,8.62,z),Vector3(1.4,0.6,8.8),_dark)
	for side: float in [-1,1]:
		_box(Vector3(x+direction*4.5,5.58,z+side*1.33),Vector3(0.052,5.9,0.052),_dark)
	_box(Vector3(x+direction*4.5,2.61,z),Vector3(1.24,0.12,4.15),_main)


func _courtyard() -> void:
	for x: float in [-11.0,-6.0,0.0,6.0,11.0]:
		for z: float in [-12.5,-8.0,-3.7,3.7,8.0,12.5]:
			_box(Vector3(x,0.008,z),Vector3(4.6,0.016,3.67),_main)
	for n in 12:
		var a:=TAU*float(n)/12.0
		var tile:=_box(Vector3(sin(a)*3.84,0.024,cos(a)*3.84),Vector3(1.27,0.041,0.11),_line)
		tile.rotation.y=a
	var leaf_a:=Boot.matte(Color("60806C"))
	var leaf_b:=Boot.matte(Color("809874"))
	for s: float in [-1,1]:
		for side: float in [-1,1]:
			var p:=Vector3(side*5.9,0,s*3.9)
			_cylinder(p+Vector3.UP*0.61,1.91,1.22,_side_a,true)
			_cylinder(p+Vector3.UP*1.18,2.03,0.18,_main)
			_cylinder(p+Vector3.UP*1.28,1.85,0.10,_dark)
			_cylinder(p+Vector3.UP*2.0,0.18,1.52,_dark,true)
			_tree_top(p+Vector3(0.0,3.06,0),1.21,leaf_a)
			_tree_top(p+Vector3(-0.47,3.02,0.48),0.91,leaf_b)
			_tree_top(p+Vector3(0.60,3.18,-0.11),0.87,leaf_b)
			var bench:=_box(Vector3(side*10.45,0.53,s*7.13),Vector3(3.10,1.06,1.1),_side_b,true)
			bench.get_parent().rotation.y=side*s*0.37
			var cap:=_box(Vector3(side*10.45,1.02,s*7.13),Vector3(3.22,0.13,1.21),_main)
			cap.rotation.y=side*s*0.37
			_arcades(side*20.2,s*7.5)
		_box(Vector3(0,3.94,s*19.35),Vector3(10.6,1.19,0.40),_dark)
		_label("VIA  /  AUREA",Vector3(0,3.95,s*19.13),0 if s<0.0 else PI,88,_tone)
		_flooress("COURTYARD",Vector3(0,0.05,s*13.56),0 if s>0.0 else PI,86,_tone)
	_city_shell(47.0,5.5)
	_box(Vector3(0,-1.8,0),Vector3(150,0.25,150),_side_a)


func _tree_top(at: Vector3,r: float,material: Material) -> void:
	var crown:=SphereMesh.new()
	crown.radius=r
	crown.height=r*1.70
	crown.radial_segments=9
	crown.rings=5
	_mesh(self,_world(at),crown,material)


func _arcades(x: float,z: float) -> void:
	for side: float in [-1,1]:
		_box(Vector3(x,2.80,z+side*3.7),Vector3(2.2,5.6,0.72),_main)
	_box(Vector3(x,5.21,z),Vector3(2.2,0.82,8.35),_main)
	_box(Vector3(x,5.65,z),Vector3(2.6,0.16,8.56),_side_a)
	for phase in 5:
		_box(Vector3(x,5.92,z-3.3+float(phase)*1.63),Vector3(1.7,0.56,0.72),_side_a)
	_box(Vector3(x*0.989,3.96,z),Vector3(1.9,0.079,7.5),_accent)


func _metro() -> void:
	var glazing:=Boot.matte(Color("7699AC"))
	var ivory:=Boot.matte(Color("D3E1DB"))
	for s: float in [-1,1]:
		for side: float in [-1,1]:
			var at:=Vector3(side*7.85,0,s*5.55)
			_train(at,s*side>0.0,glazing,ivory)
			for z: float in [11.45,14.12]:
				_box(Vector3(side*6.4,0.012,s*z),Vector3(10.8,0.024,0.09),_line)
			_box(Vector3(side*17.8,0.017,s*7.9),Vector3(0.10,0.032,12.0),_accent)
		_box(Vector3(0,4.02,s*19.34),Vector3(14,1.20,0.38),_dark)
		_label("METRO  /  PLATFORM "+("2" if s<0.0 else "1"),Vector3(0,4.06,s*19.135),0 if s<0.0 else PI,73,_tone)
		for a: float in [-1,1]:
			_box(Vector3(a*17.35,0.74,s*12.7),Vector3(1.37,1.48,1.25),_side_b,true)
			_box(Vector3(a*17.35,1.45,s*12.7),Vector3(1.48,0.14,1.37),_main)
	for x: float in [-17.1,17.1]:
		for z: float in [-13.7,13.7]:
			_box(Vector3(x,3.0,z),Vector3(0.43,6.0,0.43),_dark,true)
	for z: float in [-14,-9,-4,4,9,14]:
		_beam(Vector3(-17.35,5.40,z),Vector3(0,7.25,z),0.21,_dark)
		_beam(Vector3(0,7.25,z),Vector3(17.35,5.40,z),0.21,_dark)
	for x: float in [-13.8,-7.4,0.0,7.4,13.8]:
		var y:=7.25-absf(x)*0.105
		_box(Vector3(x,y,0),Vector3(0.15,0.14,29.0),_main)
		_box(Vector3(x,y-0.14,0),Vector3(0.10,0.056,28.7),_accent)
	for side: float in [-1,1]:
		var cladding:=_box(Vector3(side*13.70,5.85,0),Vector3(6.50,0.11,29.6),glazing)
		cladding.rotation.z=-side*0.106
		_box(Vector3(side*17.55,5.55,0),Vector3(0.35,0.42,30),_dark)
	_city_shell(50.0,6.5)
	_box(Vector3(0,-2.35,0),Vector3(170,0.3,170),_side_b)


func _train(at: Vector3, alternate: bool,glass: Material, ivory: Material) -> void:
	_box(at+Vector3.UP*1.16,Vector3(11.13,2.32,2.55),_side_a if alternate else _side_b,true)
	_box(at+Vector3.UP*2.29,Vector3(11.18,0.22,2.58),ivory)
	for side: float in [-1,1]:
		_box(at+Vector3(0,0.37,side*1.287),Vector3(11.10,0.33,0.052),_dark)
		_box(at+Vector3(0,0.68,side*1.30),Vector3(11.15,0.061,0.057),_accent)
		for x: float in [-4.30,-2.85,-0.75,0.75,2.85,4.30]:
			_box(at+Vector3(x,1.61,side*1.303),Vector3(1.11,0.76,0.066),_dark)
			_box(at+Vector3(x,1.66,side*1.348),Vector3(0.95,0.56,0.027),glass)
		_box(at+Vector3(side*5.58,1.54,0),Vector3(0.075,0.87,1.85),glass)
		for k: float in [-0.8,0.8]:
			_box(at+Vector3(side*5.60,0.64,k),Vector3(0.078,0.13,0.18),_accent)


func _city_shell(radius: float, bias: float) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=216
	for i in 25:
		var t:=TAU*float(i)/25.0
		var rad:=radius+rng.randf_range(-7,9)
		var w:=rng.randf_range(5.8,11.9)
		var d:=rng.randf_range(6.7,10.3)
		var h:=bias+rng.randf_range(1.3,13.1)
		var at:=Vector3(cos(t)*rad,-4.0+h*0.5,sin(t)*rad)
		_box(at,Vector3(w,h,d),_side_a if i%2==0 else _main)
		_box(at+Vector3.UP*h*0.5,Vector3(w+0.3,0.32,d+0.3),_dark)
		for s: float in [-1,1]:
			for level in 3:
				for column in 2:
					if (level+column+i)%4==0:
						continue
					var p:=at+Vector3((float(column)-0.5)*w*0.39,h*0.43-float(level)*2.1,s*d*0.5)
					_box(p,Vector3(w*0.14,0.68,0.052),_accent if (level+i)%4==0 else _dark)


func _objective_dressing() -> void:
	var at: Array[Vector3] = []
	var titles: PackedStringArray = []
	match mode_id:
		"domination":
			at=zone_points()
			titles=["A","B","C"]
		"hardpoint":
			at=hill_points()
			titles=["01","02","03","04"]
		"search_destroy":
			at=site_points()
			titles=["A","B"]
		"capture_flag":
			at=flag_points()
			titles=["N","S"]
		"kill_confirmed":
			at=_points([Vector2.ZERO])
			titles=["ID"]
		_:
			at=_points([Vector2.ZERO])
			titles=["X"]
	for i in at.size():
		var p:=at[i]-Vector3.UP*(FLOOR+0.02)
		_box(p,Vector3(2.4,0.022,2.40),_dark)
		var material:=_accent
		var t:=_tone
		if mode_id=="capture_flag":
			material=_blue if i==0 else _orange
			t=BLUE if i==0 else ORANGE
		for s: float in [-1,1]:
			_box(p+Vector3(s*1.18,0.017,0),Vector3(0.080,0.020,2.43),material)
			_box(p+Vector3(0,0.017,s*1.18),Vector3(2.43,0.020,0.08),material)
		_flooress(titles[i],p+Vector3.UP*0.024,0,98,t)
	var text := String(TEAM_MODE.get(mode_id,"TEAM DEATHMATCH"))
	for side: float in [-1,1]:
		_flooress(text,Vector3(0,0.035,side*18.20),0 if side>0.0 else PI,45,_tone)


func _flooress(value: String, at: Vector3, yaw: float, size: int, tint: Color) -> void:
	var label:=_label(value,at,yaw,size,tint)
	label.rotation.x=-PI*0.5


func _label(value: String,at: Vector3,yaw: float,size: int,tint: Color) -> Label3D:
	var label:=Label3D.new()
	label.text=value
	label.position=_world(at)
	label.rotation.y=yaw
	label.pixel_size=0.011
	label.font_size=size
	label.outline_size=0
	label.modulate=tint
	add_child(label)
	return label


func _beam(a: Vector3,b: Vector3,width: float,material: Material) -> void:
	var box:=_box((a+b)*0.5,Vector3(a.distance_to(b),width,width),material)
	box.rotation.z=atan2(b.y-a.y,b.x-a.x)


func _cylinder(at: Vector3,r: float,h: float,material: Material,solid: bool=false) -> MeshInstance3D:
	var shape:=CylinderMesh.new()
	shape.top_radius=r
	shape.bottom_radius=r
	shape.height=h
	shape.radial_segments=24
	shape.rings=0
	if not solid:
		return _mesh(self,_world(at),shape,material)
	var bounds:=CylinderShape3D.new()
	bounds.radius=r
	bounds.height=h
	return _solid(at,shape,bounds,material)


func _box(at: Vector3,size: Vector3,material: Material,solid: bool=false) -> MeshInstance3D:
	var shape:=BoxMesh.new()
	shape.size=size
	if not solid:
		return _mesh(self,_world(at),shape,material)
	var bounds:=BoxShape3D.new()
	bounds.size=size
	return _solid(at,shape,bounds,material)


func _solid(at: Vector3, shape: Mesh, bounds: Shape3D, material: Material) -> MeshInstance3D:
	var node:=StaticBody3D.new()
	node.position=_world(at)
	node.collision_layer=3
	node.collision_mask=0
	var hit:=CollisionShape3D.new()
	hit.shape=bounds
	node.add_child(hit)
	add_child(node)
	return _mesh(node,Vector3.ZERO,shape,material)


func _mesh(parent: Node3D, at: Vector3, shape: Mesh, material: Material) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=shape
	node.material_override=material
	node.position=at
	parent.add_child(node)
	return node

