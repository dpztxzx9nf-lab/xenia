extends RefCounted
## The desert's light and air. The region never adds a sky or a sun to the world by itself:
## the world has one of each, and it can blend towards `config()` as a player drives in.
##
## A scene of its own can use `make_environment()` and `make_sun()`, as the QA scene does.

const SKY := preload("res://scripts/regions/desert_airfield/shaders/desert_sky.gdshader")
## The way sunlight travels. This is the live world's own sun, so shadows never jump.
const SUN_TRAVELS := Vector3(0.74, -0.62, -0.36)

const SUN_COLOR := Color("FFE9C4")
const SUN_ENERGY := 1.12
const AMBIENT := Color("C9C3D6")
const AMBIENT_ENERGY := 0.50
const FOG := Color("E3C3A2")
const FOG_DENSITY := 0.00038
const EXPOSURE := 1.4
const SATURATION := 1.35
const ZENITH := Color("215CB8")
const MIDDLE := Color("66A8E0")
const HORIZON := Color("EDD1B3")


## Everything a world needs to look like the desert, as plain values it can blend.
static func config() -> Dictionary:
	return {
		"id": "red_rock_desert",
		"sun_direction": SUN_TRAVELS.normalized(), "sun_color": SUN_COLOR, "sun_energy": SUN_ENERGY,
		"ambient_color": AMBIENT, "ambient_energy": AMBIENT_ENERGY,
		"fog_color": FOG, "fog_density": FOG_DENSITY, "fog_sky_affect": 0.0,
		"sky_shader": SKY.resource_path, "sky_zenith": ZENITH, "sky_middle": MIDDLE, "sky_horizon": HORIZON,
		"tonemap": Environment.TONE_MAPPER_AGX, "tonemap_white": WorldGrade.WHITE, "exposure": EXPOSURE, "saturation": SATURATION,
		"dust_color": Color("D9A37A"), "blend_metres": 120.0,
	}


static func make_sky() -> Sky:
	var paint := ShaderMaterial.new()
	paint.shader = SKY
	paint.set_shader_parameter("zenith", ZENITH)
	paint.set_shader_parameter("middle", MIDDLE)
	paint.set_shader_parameter("horizon", HORIZON)
	paint.set_shader_parameter("sun_way", -SUN_TRAVELS)
	var noise := FastNoiseLite.new()
	noise.seed = 12
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 40.0
	paint.set_shader_parameter("wisps", ImageTexture.create_from_image(_with_mipmaps(noise.get_seamless_image(256, 256))))
	var sky := Sky.new()
	sky.sky_material = paint
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	return sky


static func make_environment() -> Environment:
	var air := Environment.new()
	air.background_mode = Environment.BG_SKY
	air.sky = make_sky()
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = AMBIENT
	air.ambient_light_energy = AMBIENT_ENERGY
	WorldGrade.apply(air, EXPOSURE, SATURATION)
	air.fog_enabled = true
	air.fog_light_color = FOG
	air.fog_density = FOG_DENSITY
	air.fog_sky_affect = 0.0
	return air


static func make_sun(shadow_reach := 110.0) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "DesertSun"
	sun.light_color = SUN_COLOR
	sun.light_energy = SUN_ENERGY
	sun.basis = Basis.looking_at(SUN_TRAVELS)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = shadow_reach
	return sun


static func _with_mipmaps(image: Image) -> Image:
	image.generate_mipmaps()
	return image
