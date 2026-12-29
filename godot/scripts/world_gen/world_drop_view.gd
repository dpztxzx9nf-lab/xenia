extends Node3D
## What a field supply drop looks like: a sculpted crate under a parachute, a tall smoke
## column, a night beacon, and the banner that tells the world where it is coming down.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Events := preload("res://scripts/world_gen/world_events.gd")

const ORANGE := Color("E36A1F")
const CREAM := Color("E9DEC4")
const OLIVE := Color("5F6644")
const SMOKE := Color("F08A32")
const COLUMN := 110.0
const GORES := 16

var zone: Node3D
var player: Node3D
var state: Dictionary = {}
var hot: Array[Dictionary] = []

var _crate: Node3D
var _chute: Node3D
var _lid: MeshInstance3D
var _column: MeshInstance3D
var _column_paint: StandardMaterial3D
var _smoke: GPUParticles3D
var _beacon: OmniLight3D
var _cover: StaticBody3D
var _layer: CanvasLayer
var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween
var _seen_id := -1
var _seen_phase := -1
var _smoke_on := false
var _shown_fall := 1.0


func _ready() -> void:
	name = "WorldDropView"
	_build_crate()
	_build_smoke()
	_build_hud()
	visible = false


func follow_drop(next: Dictionary) -> void:
	state = next
	if next.is_empty() or int(next.get("phase", Events.DropPhase.IDLE)) == Events.DropPhase.IDLE:
		_hide()
		_seen_phase = Events.DropPhase.IDLE
		return
	visible = true
	var phase: int = next["phase"]
	var fresh: bool = int(next["id"]) != _seen_id
	if fresh and phase == Events.DropPhase.INCOMING:
		announce("SUPPLY DROP INBOUND", "Near %s" % Places.place_name(Places.poi_ids()[int(next["poi"])]), ORANGE, "run_start")
	elif not fresh and phase != _seen_phase:
		match phase:
			Events.DropPhase.LANDED:
				announce("SUPPLY DROP LANDED", "Race to %s and claim the crate" % Places.place_name(Places.poi_ids()[int(next["poi"])]), ORANGE, "run_start")
			Events.DropPhase.CLAIMED:
				var who := String(next.get("name", "A survivor"))
				announce("SUPPLY DROP CLAIMED", "%s took the crate" % who, Color("6FE07F"), "pickup")
			Events.DropPhase.EXPIRED:
				announce("SUPPLY DROP EXPIRED", "The crate was left too long", Color("FF5A4A"))
	_seen_id = int(next["id"])
	_seen_phase = phase
	var fall := float(next.get("fall", 1.0))
	if fresh or phase != Events.DropPhase.INCOMING:
		_shown_fall = fall
	else:
		_shown_fall = maxf(_shown_fall, fall)
	_place()


func follow_hot(rows: Array[Dictionary]) -> void:
	hot = rows


func announce(big: String, small: String, tint: Color, cue := "") -> void:
	_big.text = big
	_big.add_theme_color_override("font_color", tint)
	_small.text = small
	if _fade:
		_fade.kill()
	_banner.modulate.a = 1.0 if HUD_PREFS.reduced_flashes() else 0.0
	_fade = create_tween()
	_fade.tween_property(_banner, "modulate:a", 1.0, 0.15)
	_fade.tween_interval(3.2)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.5)
	if cue != "" and player and player.get("_audio"):
		player._audio.play_cue(cue)
	if cue == "pickup" and player:
		WorldSfx.play_pickup(player.global_position)


func crate_world() -> Vector3:
	if state.is_empty() or zone == null:
		return Vector3.ZERO
	var at: Vector3 = state["at"]
	var fall := _shown_fall if int(state.get("phase", 0)) == Events.DropPhase.INCOMING else float(state.get("fall", 1.0))
	var y: float = at.y + Events.ALTITUDE * (1.0 - fall)
	return zone.to_global(Vector3(at.x, y, at.z))


## It has landed and nobody has claimed it.
func waits() -> bool:
	return not state.is_empty() and int(state.get("phase", 0)) == Events.DropPhase.LANDED


func near_crate(spot: Vector3, reach := Events.CLAIM_RANGE) -> bool:
	if state.is_empty() or int(state.get("phase", 0)) != Events.DropPhase.LANDED or zone == null:
		return false
	var here: Vector3 = zone.to_local(spot)
	var at: Vector3 = state["at"]
	return Vector2(here.x - at.x, here.z - at.z).length() <= reach and absf(here.y - at.y) < 3.2


func drop_map_spot() -> Vector2:
	if state.is_empty() or int(state.get("phase", 0)) == Events.DropPhase.IDLE:
		return Vector2.INF
	var at: Vector3 = state["at"]
	return Vector2(at.x, at.z)


func hotspots_for_map() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for row in hot:
		if float(row.get("cool", 0.0)) > 0.0:
			continue
		var at := Places.field_site(Places.poi_ids()[int(row["poi"])])
		spots.append(Vector2(at.x, at.z))
	return spots


func _process(delta: float) -> void:
	if not visible or zone == null:
		return
	if int(state.get("phase", 0)) == Events.DropPhase.INCOMING:
		_shown_fall = minf(1.0, _shown_fall + delta / Events.FALL_TIME)
	_place()
	_tick_night(delta)
	_banner.visible = not Boot.map_open


func _place() -> void:
	if state.is_empty() or zone == null:
		return
	var at: Vector3 = state["at"]
	var fall := _shown_fall if int(state["phase"]) == Events.DropPhase.INCOMING else float(state.get("fall", 1.0))
	var phase: int = state["phase"]
	var sway := sin(Time.get_ticks_msec() * 0.0017) * 1.4 * (1.0 - fall)
	var y: float = at.y + Events.ALTITUDE * (1.0 - fall)
	global_position = zone.to_global(Vector3(at.x + sway, y, at.z + sway * 0.4))
	_chute.visible = phase == Events.DropPhase.INCOMING
	_chute.rotation.y += 0.15 * get_process_delta_time()
	_lid.rotation.x = -1.15 if phase == Events.DropPhase.CLAIMED else 0.0
	var smoking := phase in [Events.DropPhase.INCOMING, Events.DropPhase.LANDED]
	_set_smoke(smoking)
	_column.visible = smoking
	_cover.process_mode = Node.PROCESS_MODE_INHERIT if phase != Events.DropPhase.INCOMING else Node.PROCESS_MODE_DISABLED
	_cover.global_position = zone.to_global(Vector3(at.x, at.y, at.z))


func _tick_night(_delta: float) -> void:
	var night := 0.0
	if zone and zone.get("atmosphere"):
		night = WorldAtmosphere.light_trigger_at(zone.atmosphere.time_of_day)
	var pulse := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.006)
	_beacon.visible = night > 0.2 and visible
	_beacon.light_energy = night * pulse * 4.2
	if _column_paint:
		_column_paint.albedo_color = Color(SMOKE, 0.42 + 0.2 * night)


func _hide() -> void:
	visible = false
	_set_smoke(false)
	_column.visible = false
	_beacon.visible = false
	if _cover:
		_cover.process_mode = Node.PROCESS_MODE_DISABLED


func _set_smoke(on: bool) -> void:
	if _smoke_on == on:
		return
	_smoke_on = on
	_smoke.emitting = on
	if not on:
		_smoke.restart()
		_smoke.emitting = false


func _build_crate() -> void:
	_crate = Node3D.new()
	add_child(_crate)
	_box(_crate, Vector3(0, 0.08, 0), Vector3(1.55, 0.16, 1.2), Color("8A6A45"))
	_box(_crate, Vector3(0, 0.62, 0), Vector3(1.48, 0.92, 1.12), OLIVE)
	for x: float in [-0.46, 0.46]:
		_box(_crate, Vector3(x, 0.62, 0), Vector3(0.1, 0.96, 1.16), ORANGE)
	_box(_crate, Vector3(0, 0.64, 0.57), Vector3(0.7, 0.28, 0.02), CREAM)
	_lid = _box(_crate, Vector3(0, 1.1, 0), Vector3(1.5, 0.08, 1.14), OLIVE.lightened(0.08))
	_lid.position = Vector3(0, 1.1, -0.57)
	_chute = Node3D.new()
	_chute.position = Vector3(0, 8.6, 0)
	add_child(_chute)
	_build_chute()
	_cover = StaticBody3D.new()
	_cover.collision_layer = 1
	_cover.collision_mask = 0
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.6, 1.15, 1.25)
	shape.shape = block
	shape.position.y = 0.58
	_cover.add_child(shape)
	add_child(_cover)


func _build_chute() -> void:
	var radius := 8.6
	var canopy := MeshInstance3D.new()
	canopy.mesh = _canopy_mesh(radius, 3.5, false)
	canopy.material_override = _canopy_paint()
	canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chute.add_child(canopy)
	var lining := MeshInstance3D.new()
	lining.mesh = _canopy_mesh(radius * 0.97, 3.28, true)
	lining.material_override = _canopy_paint()
	lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chute.add_child(lining)
	var rim := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.12
	ring.outer_radius = radius + 0.08
	ring.rings = 20
	ring.ring_segments = 10
	rim.mesh = ring
	rim.material_override = Boot.unshaded(Color("C45316"))
	rim.rotation.x = PI * 0.5
	_chute.add_child(rim)
	var vent := MeshInstance3D.new()
	var hole := CylinderMesh.new()
	hole.top_radius = 0.42
	hole.bottom_radius = 0.55
	hole.height = 0.16
	vent.mesh = hole
	vent.material_override = Boot.unshaded(CREAM)
	vent.position = Vector3(0, 3.42, 0)
	_chute.add_child(vent)
	var corners: Array[Vector3] = [
		Vector3(-0.62, -7.42, -0.48), Vector3(0.62, -7.42, -0.48),
		Vector3(-0.62, -7.42, 0.48), Vector3(0.62, -7.42, 0.48),
	]
	for gore in 8:
		var mid := TAU * float(gore) / 8.0
		var rim_at := Vector3(cos(mid) * radius * 0.96, 0.08, sin(mid) * radius * 0.96)
		_cord(_chute, rim_at, corners[gore % 4])


func _canopy_paint() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.albedo_color = Color.WHITE
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 1.0
	return paint


func _canopy_mesh(radius: float, height: float, lining: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 7
	for gore in GORES:
		var tint := CREAM if lining else (ORANGE if gore % 2 == 0 else CREAM)
		if lining and gore % 2 == 0:
			tint = Color("D9C7A4")
		for ring in rings:
			var a := _canopy_point(gore, ring, rings, radius, height)
			var b := _canopy_point(gore + 1, ring, rings, radius, height)
			var c := _canopy_point(gore + 1, ring + 1, rings, radius, height)
			var d := _canopy_point(gore, ring + 1, rings, radius, height)
			_tri(tool, a, b, c, tint)
			_tri(tool, a, c, d, tint)
	tool.generate_normals()
	return tool.commit()


func _canopy_point(gore: int, ring: int, rings: int, radius: float, height: float) -> Vector3:
	var t := float(ring) / float(rings)
	var angle := TAU * float(gore) / float(GORES)
	var reach := radius * sin(t * PI * 0.5)
	var y := height * cos(t * PI * 0.5)
	# A shallow scallop on each gore keeps the canopy from reading as a balloon.
	if ring == rings:
		y -= 0.18 if gore % 2 == 0 else 0.04
	return Vector3(cos(angle) * reach, y, sin(angle) * reach)


func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	tool.set_color(tint)
	tool.add_vertex(a)
	tool.set_color(tint)
	tool.add_vertex(b)
	tool.set_color(tint)
	tool.add_vertex(c)


func _cord(into: Node3D, from: Vector3, to: Vector3) -> void:
	var cord := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.035
	rod.bottom_radius = 0.035
	rod.height = from.distance_to(to)
	cord.mesh = rod
	cord.material_override = Boot.unshaded(Color("E6DCC4"))
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(cord)
	cord.global_position = into.to_global((from + to) * 0.5)
	var axis := (to - from).normalized()
	if absf(axis.dot(Vector3.UP)) > 0.98:
		cord.quaternion = Quaternion.IDENTITY
	else:
		cord.quaternion = Quaternion(Vector3.UP, axis)


func _build_smoke() -> void:
	_column_paint = Boot.unshaded(Color(SMOKE, 0.48))
	_column_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_column_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_column_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tube := CylinderMesh.new()
	tube.top_radius = 2.4
	tube.bottom_radius = 0.85
	tube.height = COLUMN
	tube.radial_segments = 14
	tube.cap_top = false
	tube.cap_bottom = false
	_column = MeshInstance3D.new()
	_column.mesh = tube
	_column.material_override = _column_paint
	_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_column.position = Vector3(0.8, COLUMN * 0.5, 0.2)
	add_child(_column)

	_smoke = GPUParticles3D.new()
	_smoke.amount = 28
	_smoke.lifetime = 4.2
	_smoke.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, COLUMN + 8, 16))
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var draw := QuadMesh.new()
	draw.size = Vector2(2.4, 2.4)
	_smoke.draw_pass_1 = draw
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 8.0
	mat.initial_velocity_min = 3.4
	mat.initial_velocity_max = 5.6
	mat.gravity = Vector3(0.15, 0.4, 0.05)
	mat.scale_min = 0.7
	mat.scale_max = 1.8
	mat.color = Color(SMOKE, 0.55)
	_smoke.process_material = mat
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.albedo_color = Color(SMOKE, 0.5)
	paint.vertex_color_use_as_albedo = true
	_smoke.material_override = paint
	_smoke.emitting = false
	_smoke.position = Vector3(0.8, 1.2, 0.2)
	add_child(_smoke)

	_beacon = OmniLight3D.new()
	_beacon.light_color = ORANGE
	_beacon.omni_range = 28.0
	_beacon.shadow_enabled = false
	_beacon.position = Vector3(0, 2.4, 0)
	_beacon.visible = false
	add_child(_beacon)


func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 118.0
	_banner.offset_bottom = 118.0
	_layer.add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.AIR_DROP)
	_big = _words(0, 40, Color.WHITE)
	_small = _words(48, 20, Color("FFF4D6"))
	_banner.modulate.a = 0.0
	_banner.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _words(top: float, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.position = Vector2(-450, top)
	label.size = Vector2(900, size + 10)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("shadow_offset_y", 2)
	HUD_PREFS.contrast_label(label)
	_banner.add_child(label)
	return label


func _box(into: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = Boot.matte(tint)
	into.add_child(piece)
	return piece
