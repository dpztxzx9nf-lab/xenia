extends RefCounted
## The coast's weather: an overcast afternoon with a bright band over the ocean and salt haze.
## CONFIG is plain data that a streamer can blend towards. The functions turn it into nodes for
## a scene that has no sky of its own, such as the preview.

const HERE := "res://scripts/regions/coastal_harbor/"
const Kit := preload("res://scripts/regions/coastal_harbor/coastal_kit.gd")
const Props := preload("res://scripts/regions/coastal_harbor/coastal_props.gd")
const Layout := preload("res://scripts/regions/coastal_harbor/coastal_layout.gd")

const CONFIG := {
	"id": "pacific_overcast",
	"label": "Coastal overcast",
	"sky_shader": HERE + "overcast_sky.gdshader",
	"background_color": Color("bbc6c9"),
	"ambient_color": Color("aebdca"),
	"ambient_energy": 0.56,
	"sun_color": Color("fff0dc"),
	"sun_energy": 0.62,
	"sun_from": Vector3(-0.52, 0.66, 0.40),  # Towards the sun.
	"fog_color": Color("b4c1c6"),
	"fog_density": 0.0007,
	"fog_sky_affect": 0.0,
	"tonemap": Environment.TONE_MAPPER_FILMIC,
	"tonemap_white": 1.7,
	"exposure": 1.0,
	"saturation": 0.94,
	"contrast": 1.04,
	"sounds": ["ocean_surf", "gulls", "buoy_bell", "foghorn"],  # Hints only. No audio ships here.
}


static func environment() -> Environment:
	var air := Environment.new()
	var skin := ShaderMaterial.new()
	skin.shader = load(CONFIG["sky_shader"])
	skin.set_shader_parameter("sun_way", CONFIG["sun_from"])
	air.sky = Sky.new()
	air.sky.sky_material = skin
	air.sky.radiance_size = Sky.RADIANCE_SIZE_32
	air.background_mode = Environment.BG_SKY
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = CONFIG["ambient_color"]
	air.ambient_light_energy = CONFIG["ambient_energy"]
	air.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	air.tonemap_mode = CONFIG["tonemap"]
	air.tonemap_white = CONFIG["tonemap_white"]
	air.tonemap_exposure = CONFIG["exposure"]
	air.fog_enabled = true
	air.fog_light_color = CONFIG["fog_color"]
	air.fog_density = CONFIG["fog_density"]
	air.fog_sky_affect = CONFIG["fog_sky_affect"]
	air.adjustment_enabled = true
	air.adjustment_saturation = CONFIG["saturation"]
	air.adjustment_contrast = CONFIG["contrast"]
	return air


static func sun() -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = "CoastSun"
	light.light_color = CONFIG["sun_color"]
	light.light_energy = CONFIG["sun_energy"]
	light.basis = Basis.looking_at(-CONFIG["sun_from"], Vector3.UP)
	light.shadow_enabled = true
	light.shadow_bias = 0.05
	light.shadow_normal_bias = 1.4
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	light.directional_shadow_max_distance = 170.0
	light.directional_shadow_blend_splits = true
	return light


## Stand-in country around the region for a scene with nothing beside it: more coast to the
## north and south and dim ridges inland. The live world brings its own, so build_region()
## never makes this.
static func backdrop(parent: Node3D, land: Layout) -> void:
	var holder := Node3D.new()
	holder.name = "Backdrop"
	parent.add_child(holder)
	var kit := Kit.new(holder)
	var props := Props.new(kit)
	var luck := RandomNumberGenerator.new()
	luck.seed = 12
	var hills := FastNoiseLite.new()
	hills.seed = 3
	hills.frequency = 0.006
	var skin := ShaderMaterial.new()
	skin.shader = load(HERE + "ground.gdshader")
	for part: Array in [["soil_skin", "soil_albedo"], ["turf_skin", "grass_albedo"], ["rock_skin", "plaster_albedo"], ["rock_relief", "plaster_normal"], ["turf_relief", "soil_normal"]]:
		skin.set_shader_parameter(part[0], load(Kit.ART + part[1] + ".webp"))
	for side: float in [-1.0, 0.0, 1.0]:
		var columns := 34 if side != 0.0 else 26
		var rows := 34 if side != 0.0 else 78
		var spots: Array[PackedVector3Array] = []
		for j in rows + 1:
			var row := PackedVector3Array()
			for i in columns + 1:
				var x: float
				var z: float
				if side != 0.0:
					x = lerpf(4.0, 720.0, pow(float(i) / columns, 1.6))
					z = side * (Layout.HALF + 0.05 + j * 22.0 + j * j * 2.2)
				else:
					x = Layout.EAST + 0.05 + i * 26.0
					z = -Layout.HALF - 760.0 + j * 32.5
				var edge := land.soil_at(clampf(x, Layout.WEST, Layout.EAST - 0.1), clampf(z, -Layout.HALF, Layout.HALF - 0.1))
				var out := maxf(absf(z) - Layout.HALF, x - Layout.EAST)
				var rise := hills.get_noise_2d(x, z) * 34.0 * smoothstep(0.0, 160.0, out) * smoothstep(70.0, 190.0, x)
				var y := edge + rise + smoothstep(0.0, 560.0, x - 230.0) * 95.0 * smoothstep(0.0, 200.0, maxf(out, 0.0))
				if x < 34.0:
					y = minf(y, Layout.SEA - 3.0) if x < 26.0 else y
				# Coves and points, so the stand-in shore is not ruled straight.
				var cove := (hills.get_noise_1d(z * 0.9) * 95.0 - 14.0) * smoothstep(20.0, 260.0, absf(z) - Layout.HALF)
				x += clampf(cove, -60.0, 12.0) * (1.0 - smoothstep(30.0, 56.0, x))
				row.append(Vector3(x, y, z))
				if y > Layout.SEA + 6.0 and x > 78.0:
					for k in 2:
						var spot := Vector3(x + luck.randf_range(-11, 11), y - 1.5, z + luck.randf_range(-11, 11))
						if (absf(spot.z) > Layout.HALF + 6.0 or spot.x > Layout.EAST + 4.0) and x < 520.0:
							props.pine(spot, luck.randf() * TAU, luck.randf_range(13, 22), luck.randi() % 3, Color("41533f").darkened(luck.randf_range(0.0, 0.15)), false)
			spots.append(row)
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(0)
		for j in rows:
			for i in columns:
				var corners := [spots[j][i], spots[j][i + 1], spots[j + 1][i], spots[j + 1][i + 1]]
				for k: int in ([0, 2, 1, 1, 2, 3] if side < 0.0 else [0, 1, 2, 1, 3, 2]):
					var p: Vector3 = corners[k]
					tool.set_color(Color(0.9, 0.0, 0.0, 0.75 if p.x > 80.0 else 0.0))
					tool.set_uv(Vector2(p.x, p.z) * 0.1)
					tool.add_vertex(p)
		tool.generate_normals()
		tool.generate_tangents()
		var piece := MeshInstance3D.new()
		piece.mesh = tool.commit()
		piece.material_override = skin
		holder.add_child(piece)
	for side: float in [-1.0, 1.0]:
		var road := MeshInstance3D.new()
		var plate := PlaneMesh.new()
		plate.size = Vector2(Layout.HIGHWAY * 2.0, 3200.0)
		road.mesh = plate
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("565b62")
		road.material_override = paint
		road.position = Vector3(60, Layout.DECK, side * (Layout.HALF + 1600.0))
		holder.add_child(road)
	kit.finish()
