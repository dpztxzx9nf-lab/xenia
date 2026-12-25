extends Node3D
## The lobby's backdrop: one wallpaper from lobby_wallpapers.gd, painted behind the character.
##
## Each wallpaper is a wide picture rendered from the lobby camera's own position, so the ground in the
## picture is the ground the character stands on. A second picture says how near everything is, which
## gives the backdrop depth when the pointer moves. The sky is separate, so clouds drift behind the scenery.

const Wallpapers := preload("res://scripts/lobby_wallpapers.gd")
const FOLDER := "res://assets/wallpapers/"
const STAND := Vector3(1.4, 0.0, 0.0)
const FADE_SECONDS := 1.6

const PICTURE := """
uniform sampler2D plate_a : source_color, filter_linear, repeat_disable;
uniform sampler2D plate_b : source_color, filter_linear, repeat_disable;
uniform sampler2D sky_a : source_color, filter_linear, repeat_disable;
uniform sampler2D sky_b : source_color, filter_linear, repeat_disable;
uniform sampler2D depth_a : filter_linear, repeat_disable;
uniform sampler2D depth_b : filter_linear, repeat_disable;
uniform sampler2D haze : filter_linear, repeat_enable;
// x: open sky, y: drifting mist, z: moving water
uniform vec4 look_a;
uniform vec4 look_b;
uniform vec3 mist_a : source_color;
uniform vec3 mist_b : source_color;
uniform float fade = 0.0;
uniform vec2 sway = vec2(0.0);

const float PLATE_ASPECT = 2560.0 / 1066.0;
const float STAND_NEAR = 0.757;

vec3 picture(sampler2D plate, sampler2D sky, sampler2D depth, vec4 look, vec3 mist, vec2 at) {
	vec2 near_water = texture(depth, at).rg;
	vec2 uv = at + sway * (near_water.r - STAND_NEAR);
	near_water = texture(depth, uv).rg;
	uv = at + sway * (near_water.r - STAND_NEAR);
	if (look.z > 0.0) {
		vec2 ripple = texture(haze, vec2(uv.x * 5.0 + TIME * 0.012, uv.y * 22.0 - TIME * 0.05)).rg - 0.5;
		uv += ripple * near_water.g * look.z * vec2(0.004, 0.010) * clamp(near_water.r * 6.0 + 0.12, 0.0, 1.0);
	}
	vec4 scene = texture(plate, uv);
	vec3 color = scene.rgb;
	if (look.x > 0.0 && scene.a < 0.999) {
		vec2 up = vec2((uv.x - 0.5) / 1.10 + 0.5, uv.y * 2.0);
		up.x += 0.036 * sin(TIME * 0.011) * (1.0 - 0.6 * up.y);
		color = mix(texture(sky, up).rgb, color, scene.a);
	}
	if (look.y > 0.0) {
		float bank = texture(haze, vec2(uv.x * 0.9 - TIME * 0.0045, uv.y * 1.8)).r
				* texture(haze, vec2(uv.x * 1.7 + TIME * 0.0030, uv.y * 3.1 + 0.4)).r;
		float far = smoothstep(0.16, 0.012, near_water.r) * scene.a * smoothstep(0.16, 0.36, uv.y);
		color = mix(color, mist, clamp(look.y * far * smoothstep(0.12, 0.42, bank), 0.0, 0.85));
	}
	return color;
}

vec3 wallpaper(vec2 screen, vec2 size) {
	float aspect = size.x / size.y;
	vec2 at = screen - 0.5;
	at.x *= aspect / PLATE_ASPECT;
	// Hide the picture's border, which the sway would otherwise bring into view.
	at *= 0.990 / max(1.0, aspect / PLATE_ASPECT);
	vec3 color = picture(plate_a, sky_a, depth_a, look_a, mist_a, at + 0.5);
	if (fade > 0.0) {
		color = mix(color, picture(plate_b, sky_b, depth_b, look_b, mist_b, at + 0.5), fade);
	}
	vec2 edge = (screen - vec2(0.56, 0.48)) * vec2(1.55, 1.75);
	return color * (1.0 - 0.42 * smoothstep(0.55, 1.45, length(edge)));
}
"""
const BACKDROP := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
%s
void fragment() {
	ALBEDO = wallpaper(SCREEN_UV, VIEWPORT_SIZE);
}
"""
## The same picture on a real floor around the stage, so its shadow falls into it. The sun
## carries part of the picture's own brightness, and a shadow is where that part is missing.
const FLOOR := """
shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
%s
uniform float shadow = 0.5;
uniform vec3 stand;
varying vec3 ground;
void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float away = length(ground.xz - stand.xz);
	vec3 shown = wallpaper(SCREEN_UV, VIEWPORT_SIZE);
	float share = shadow * smoothstep(4.8, 3.0, away);
	EMISSION = shown * (1.0 - share);
	ALBEDO = shown * share;
}
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += vec3(ATTENUATION);
	}
}
"""

signal shown(entry: Dictionary)

var current := ""
var _materials: Array[ShaderMaterial] = []
var _environment: Environment
var _sun: DirectionalLight3D
var _extras: Node3D
var _lamps: Array[Dictionary] = []
var _cars: Array[Dictionary] = []
var _glow: Texture2D
var _wanted := ""
var _loading := ""
var _next := ""
var _fade := 0.0
var _age := 0.0
var _sway := Vector2.ZERO


func _ready() -> void:
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = Color.BLACK
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 12.0
	_sun.shadow_blur = 1.6
	add_child(_sun)

	# Far behind everything, and wide enough for any screen. The picture itself follows the screen.
	var backdrop := QuadMesh.new()
	backdrop.size = Vector2(18000.0, 7000.0)
	_surface(backdrop, BACKDROP).position = Vector3(0.86, -300.0, -3700.0)
	var ground := PlaneMesh.new()
	ground.size = Vector2(10.0, 10.0)
	# The picture follows the screen, so this only has to sit below the stage in lobby_stage.gd.
	_surface(ground, FLOOR).position = STAND + Vector3.DOWN * 0.26
	_set_all("haze", _haze_texture())
	_set_all("stand", STAND)
	_glow = _glow_texture()


func _surface(mesh: Mesh, code: String) -> MeshInstance3D:
	var shader := Shader.new()
	shader.code = code % PICTURE
	var material := ShaderMaterial.new()
	material.shader = shader
	_materials.append(material)
	var surface := MeshInstance3D.new()
	surface.mesh = mesh
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	return surface


func _set_all(key: StringName, value: Variant) -> void:
	for material in _materials:
		material.set_shader_parameter(key, value)


## Show a wallpaper. The first appears at once; later ones load in the background and fade in.
func show_wallpaper(id: String) -> void:
	_wanted = id
	if current.is_empty():
		_fill("a", id)
		_arrive(id)


static func _files(id: String) -> Array[String]:
	var files: Array[String] = [FOLDER + id + ".webp", FOLDER + id + "_depth.webp"]
	if Wallpapers.entry(id)["sky"]:
		files.append(FOLDER + id + "_sky.webp")
	return files


func _fill(slot: String, id: String) -> void:
	var entry := Wallpapers.entry(id)
	var files := _files(id)
	_set_all("plate_" + slot, load(files[0]))
	_set_all("depth_" + slot, load(files[1]))
	_set_all("sky_" + slot, load(files[2]) if entry["sky"] else null)
	_set_all("look_" + slot, Vector4(1.0 if entry["sky"] else 0.0, entry.get("mist", 0.0), entry.get("water", 0.0), 0.0))
	_set_all("mist_" + slot, entry.get("mist_color", Color.WHITE))


func _process(delta: float) -> void:
	_age += delta
	_follow_pointer(delta)
	_load_next()
	if not _next.is_empty():
		_fade = minf(_fade + delta / FADE_SECONDS, 1.0)
		var eased := smoothstep(0.0, 1.0, _fade)
		_set_all("fade", eased)
		_blend_light(Wallpapers.entry(current), Wallpapers.entry(_next), eased)
		if _fade >= 1.0:
			_fill("a", _next)
			_set_all("fade", 0.0)
			# Let go of the old pictures; each one is large.
			for key: String in ["plate_b", "depth_b", "sky_b"]:
				_set_all(key, null)
			var arrived := _next
			_next = ""
			_fade = 0.0
			_arrive(arrived)
	_animate_extras()


func _load_next() -> void:
	if not _next.is_empty():
		return
	if _loading.is_empty():
		if _wanted != current:
			_loading = _wanted
			for file in _files(_loading):
				ResourceLoader.load_threaded_request(file)
		return
	for file in _files(_loading):
		if ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	# Collect every request, even when the player has already picked another one.
	var ready: Array[Resource] = []
	for file in _files(_loading):
		ready.append(ResourceLoader.load_threaded_get(file))
	if _loading == _wanted and not ready.has(null):
		_next = _loading
		_fill("b", _next)
		_clear_extras()
	elif _loading == _wanted:
		_wanted = current
	_loading = ""


func _arrive(id: String) -> void:
	current = id
	var entry := Wallpapers.entry(id)
	_blend_light(entry, entry, 0.0)
	_clear_extras()
	_extras = Node3D.new()
	add_child(_extras)
	for lamp: Dictionary in entry.get("lamps", []):
		var node := _glow_quad(lamp["color"], lamp["size"])
		node.position = lamp["at"]
		_lamps.append({"node": node, "lamp": lamp})
	for lane: Dictionary in entry.get("traffic", []):
		for i in int(lane["count"]):
			_cars.append({"node": _glow_quad(lane["color"], 1.0), "lane": lane, "start": (i + 0.37 * sin(i * 2.4)) / float(lane["count"])})
	if entry.has("motes"):
		_add_motes(entry["motes"])
	shown.emit(entry)


func _clear_extras() -> void:
	_lamps.clear()
	_cars.clear()
	if is_instance_valid(_extras):
		_extras.queue_free()
	_extras = null


func _blend_light(from: Dictionary, to: Dictionary, amount: float) -> void:
	_environment.ambient_light_color = from["ambient"].lerp(to["ambient"], amount)
	_environment.ambient_light_energy = lerpf(from["ambient_energy"], to["ambient_energy"], amount)
	_sun.light_color = from["sun_color"].lerp(to["sun_color"], amount)
	_sun.light_energy = lerpf(from["sun_energy"], to["sun_energy"], amount)
	var toward: Vector3 = from["sun"].normalized().slerp(to["sun"].normalized(), amount)
	_sun.basis = Basis.looking_at(-toward, Vector3.UP)
	_set_all("shadow", lerpf(from["shadow"], to["shadow"], amount))


## A light on the character that suits the wallpaper; lobby.gd owns the lamp itself.
func fill_light() -> Dictionary:
	var from := Wallpapers.entry(current)
	var to := Wallpapers.entry(_next if not _next.is_empty() else current)
	var amount := smoothstep(0.0, 1.0, _fade)
	return {"color": from["fill"].lerp(to["fill"], amount), "energy": lerpf(from["fill_energy"], to["fill_energy"], amount)}


## The warm light that catches the character's edges from behind, whatever the wallpaper.
func rim_light() -> Color:
	return _sun.light_color.lerp(Color("FF9A45"), 0.55)


## How far the lobby camera should drift, in metres, to match the way the picture is swaying.
func camera_drift() -> Vector2:
	return Vector2(_sway.x, -_sway.y) * 15.0


func _follow_pointer(delta: float) -> void:
	var view := get_viewport()
	var size := view.get_visible_rect().size
	var aim := Vector2.ZERO
	if get_window().has_focus() and size.x > 0.0 and size.y > 0.0:
		aim = (view.get_mouse_position() / size * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	aim = aim * Vector2(0.0050, 0.0028) + Vector2(sin(_age * 0.23), sin(_age * 0.31) * 0.5) * 0.0016
	_sway = _sway.lerp(aim, 1.0 - exp(-2.6 * delta))
	_set_all("sway", _sway)


func _animate_extras() -> void:
	var steady := bool(Settings.get_value("reduced_flashes"))
	for item in _lamps:
		var lamp: Dictionary = item["lamp"]
		var strength := 1.0
		if lamp.get("blink", false):
			strength = 0.7 if steady else pow(0.5 + 0.5 * sin(_age * 2.1 + float(lamp.get("phase", 0.0))), 3.0)
		elif not steady:
			strength = 0.90 + 0.06 * sin(_age * 2.3 + item["node"].position.x) + 0.04 * sin(_age * 7.1)
		_glow_strength(item["node"], lamp["color"], strength)
	for item in _cars:
		var lane: Dictionary = item["lane"]
		var path: PackedVector3Array = lane["path"]
		var way := fposmod(float(item["start"]) + _age / float(lane["seconds"]), 1.0)
		var along := way * (path.size() - 1)
		var index := mini(int(along), path.size() - 2)
		var node: MeshInstance3D = item["node"]
		node.position = path[index].lerp(path[index + 1], along - index)
		# Far traffic is smaller than a pixel, so it never shrinks below a visible glint.
		node.scale = Vector3.ONE * maxf(1.2, absf(node.position.z) * float(lane["size"]))
		_glow_strength(node, lane["color"], smoothstep(0.0, 0.18, way) * smoothstep(1.0, 0.82, way))


func _glow_quad(color: Color, size: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = _glow
	material.albedo_color = color
	quad.material = material
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_extras.add_child(node)
	return node


func _glow_strength(node: MeshInstance3D, color: Color, strength: float) -> void:
	var lit := color
	lit.a *= strength
	((node.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = lit


## Specks of dust or pollen hanging in the air around the character.
func _add_motes(color: Color) -> void:
	var air := CPUParticles3D.new()
	air.amount = 46
	air.lifetime = 14.0
	air.preprocess = 14.0
	air.position = Vector3(1.3, 1.3, -1.6)
	air.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	air.emission_box_extents = Vector3(3.6, 1.4, 2.2)
	air.direction = Vector3(1.0, 0.15, 0.2)
	air.spread = 40.0
	air.gravity = Vector3.ZERO
	air.initial_velocity_min = 0.03
	air.initial_velocity_max = 0.11
	air.scale_amount_min = 0.4
	air.scale_amount_max = 1.0
	var life := Gradient.new()
	life.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	life.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	air.color_ramp = life
	var speck := _glow_quad(color, 0.022)
	air.mesh = speck.mesh
	speck.queue_free()
	var material := (air.mesh as QuadMesh).material as StandardMaterial3D
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_extras.add_child(air)


func _glow_texture() -> Texture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.4, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


func _haze_texture() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.022
	noise.fractal_octaves = 4
	return ImageTexture.create_from_image(noise.get_seamless_image(128, 128))
