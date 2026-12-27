extends Node3D
## The landmarks after dark. WorldAtmosphere says how dark it is, and everything that is a lamp
## follows it: shop and forecourt lights, signs, streetlamps and the lighthouse beams.
##
## Streetlamps are many and real lights are few, so each has a painted glow and only the ones
## nearest the player light anything up.

const Places := preload("res://scripts/world_gen/live_places.gd")
const PowerFeed := preload("res://scripts/world_gen/poi_power_feed.gd")
const DARK_SIGN := Color(0.34, 0.35, 0.4)
const REAL_LIGHTS := 4
const REAL_REACH := 52.0
const LOOK_EVERY := 0.25
const BEAM_LONG := 320.0
const BEAM_TURN := 11.0  # Seconds for a whole turn.
const POOL_WIDE := 16.5
const HALO_WIDE := 3.4
## Sodium streetlight, warmer than the pale lamp glass so a pool reads across open ground.
const SODIUM := Color("ffc46b")

## How far the lamps are up, from 0 by day to 1 at night.
var power := 0.0
## Optional. Called with a place in world metres, says whether the power is on there.
var fed: Callable
## Optional. What the main breaker and the generator of each landmark let through; see
## poi_power_feed.gd.
var feed: PowerFeed
## Optional. Called when the windows of a landmark have their own light back.
var redim: Callable

var _zone: Node3D
var _player: Node3D
var _wait := 0.0
var _pool_paint: ShaderMaterial
var _halo_paint: ShaderMaterial
var _beam_paint: ShaderMaterial
var _lights: Array[OmniLight3D] = []
var _beams: Array[Node3D] = []
var _panes: Dictionary[StringName, Array] = {}  # The paint of a landmark that is not at full power.
var _was_busy := false


func setup(zone: Node3D, player: Node3D) -> void:
	name = "NightLights"
	_zone = zone
	_player = player
	_pool_paint = _paint("lamp_glow")
	_halo_paint = _paint("lamp_glow")
	_pool_paint.set_shader_parameter("tint", SODIUM)
	_halo_paint.set_shader_parameter("tint", SODIUM)
	_halo_paint.set_shader_parameter("facing", true)
	_beam_paint = _paint("light_beam")
	for i in REAL_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = SODIUM
		light.omni_range = 15.0
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lights.append(light)


func _exit_tree() -> void:
	PoiMaterials.skin(PoiMaterials.Coat.GLOW).albedo_color = Color.WHITE
	PoiMaterials.skin(PoiMaterials.Coat.PANE).emission_energy_multiplier = 0.0


static func _paint(named: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://scripts/world_gen/%s.gdshader" % named)
	return paint


func _process(delta: float) -> void:
	if _zone == null:
		return
	_wait -= delta
	var busy := feed != null and feed.busy()
	if _wait <= 0.0 or busy or _was_busy:
		_wait = LOOK_EVERY
		refresh()
	_was_busy = busy
	var turn: float = fposmod(_zone.atmosphere._seconds, BEAM_TURN) / BEAM_TURN * TAU
	_beams = _beams.filter(func(beam: Variant) -> bool: return is_instance_valid(beam))
	for beam in _beams:
		beam.visible = power > 0.02 and share_at(beam.get_meta(&"place"), beam.global_position) > PowerFeed.LENS_FROM
		beam.rotation.y = turn


## Bring every lamp that is up to the hour.
func refresh() -> void:
	power = _zone.atmosphere.get_light_trigger_factor()
	# Lit signs and lamp glass are only pale by day.
	var glow := lerpf(0.74, 1.38, power)
	PoiMaterials.skin(PoiMaterials.Coat.GLOW).albedo_color = Color(glow, glow, glow)
	PoiMaterials.skin(PoiMaterials.Coat.PANE).emission_energy_multiplier = power * 0.92
	_pool_paint.set_shader_parameter("power", power * 0.56)
	_halo_paint.set_shader_parameter("power", power * 1.52)
	_beam_paint.set_shader_parameter("power", power)
	var heads: Array[Array] = []  # [place, how much of its light it gives]
	for id: StringName in Places.PLACES:
		var place: Node3D = _zone.pois.node_of(id)
		if place == null:
			continue
		var skyline := place.get_node_or_null(^"Skyline")
		if skyline and not skyline.has_node(^"Beams"):
			_raise_beams(skyline, id)
		_tint_windows(place, id)
		var detail := place.get_node_or_null(^"Detail") as Node3D
		if detail == null:
			continue
		if not detail.has_node(^"NightGlow"):
			_dress(detail)
		for lamp: OmniLight3D in detail.get_node(^"NightGlow").get_meta(&"lamps"):
			lamp.light_energy = float(lamp.get_meta(&"full")) * lerpf(0.25, 1.85, power) * share_at(id, lamp.global_position, lamp.get_index())
		var spots: PackedVector3Array = detail.get_meta(&"lamp_heads", PackedVector3Array())
		for i in spots.size():
			var head := detail.global_transform * spots[i]
			var share := share_at(id, head, i)
			var on := share > PowerFeed.LENS_FROM
			_switch(detail.get_node(^"NightGlow"), spots, i, on)
			if share > 0.0:
				heads.append([head, share])
	_light_nearest(heads)


## How much of its light a lamp of this landmark gives just now, from 0 to 1. `at` is its place in
## the scene. A generator carries it whatever the town's lines do.
func share_at(id: StringName, at: Vector3, number := 0) -> float:
	var share := feed.share(id, number) if feed else 1.0
	if share <= 0.0 or feed and feed.backed(id):
		return share
	if ReclamationGrid.live and not ReclamationGrid.live.town_powered(id):
		return 0.0
	return share if _is_fed(at) else 0.0


## Lit windows and signs share one paint for the whole world. A landmark whose lamps are out or
## only coming up wears one of its own until they burn steadily again.
func _tint_windows(place: Node3D, id: StringName) -> void:
	var share := feed.share(id) if feed else 1.0
	if share >= 1.0 and not place.has_meta(&"own_panes"):
		return
	var glow := PoiMaterials.skin(PoiMaterials.Coat.GLOW)
	var pane := PoiMaterials.skin(PoiMaterials.Coat.PANE)
	if share < 1.0:
		if not _panes.has(id):
			_panes[id] = [glow.duplicate(), pane.duplicate()]
		_panes[id][0].albedo_color = DARK_SIGN.lerp(glow.albedo_color, share)
		_panes[id][1].emission_energy_multiplier = pane.emission_energy_multiplier * share
		place.set_meta(&"own_panes", true)
	else:
		place.remove_meta(&"own_panes")
	for tier: NodePath in [^"Skyline", ^"Shell", ^"Detail"]:
		for k in 2:
			var piece := place.get_node_or_null(NodePath("%s/%s" % [tier, ["Glow", "Pane"][k]])) as MeshInstance3D
			if piece:
				piece.material_override = _panes[id][k] if share < 1.0 else null
	if share >= 1.0 and redim.is_valid():
		redim.call()


func _is_fed(at: Vector3) -> bool:
	return not fed.is_valid() or bool(fed.call(_zone.to_local(at)))


## Take the painted glow off one streetlamp, or put it back.
func _switch(glow: Node, spots: PackedVector3Array, i: int, on: bool) -> void:
	var out: Dictionary = glow.get_meta(&"out", {})
	if out.has(i) != on:
		return
	if on:
		out.erase(i)
	else:
		out[i] = true
	glow.set_meta(&"out", out)
	for crowd: Node in glow.get_children():
		var size := Basis.IDENTITY if on else Basis.from_scale(Vector3.ONE * 0.0001)
		crowd.multimesh.set_instance_transform(i, Transform3D(size, spots[i] + crowd.get_meta(&"off")))


func _light_nearest(heads: Array[Array]) -> void:
	var here := _player.global_position
	heads.sort_custom(func(a: Array, b: Array) -> bool: return a[0].distance_squared_to(here) < b[0].distance_squared_to(here))
	for i in _lights.size():
		var gap: float = heads[i][0].distance_to(here) if i < heads.size() else INF
		_lights[i].visible = power > 0.02 and gap < REAL_REACH
		if _lights[i].visible:
			_lights[i].global_position = heads[i][0] + Vector3.DOWN * 0.4
			_lights[i].light_energy = 1.95 * power * float(heads[i][1]) * (1.0 - smoothstep(REAL_REACH * 0.55, REAL_REACH, gap))


## A halo round each streetlamp and a pool of light under it.
func _dress(detail: Node3D) -> void:
	var glow := Node3D.new()
	glow.name = "NightGlow"
	var lamps: Array[OmniLight3D] = []
	for child in detail.get_children():
		if child is OmniLight3D:
			child.set_meta(&"full", child.light_energy)
			lamps.append(child)
	glow.set_meta(&"lamps", lamps)
	detail.add_child(glow)
	var heads: PackedVector3Array = detail.get_meta(&"lamp_heads", PackedVector3Array())
	if heads.is_empty():
		return
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * POOL_WIDE
	glow.add_child(_crowd(flat, heads, Vector3.DOWN * 4.72, _pool_paint))
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * HALO_WIDE
	glow.add_child(_crowd(disc, heads, Vector3.ZERO, _halo_paint))


static func _crowd(mesh: Mesh, spots: PackedVector3Array, off: Vector3, paint: Material) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i] + off))
	var crowd := MultiMeshInstance3D.new()
	crowd.multimesh = many
	crowd.set_meta(&"off", off)
	crowd.material_override = paint
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return crowd


func _raise_beams(skyline: Node, id: StringName) -> void:
	var holder := Node3D.new()
	holder.name = "Beams"
	skyline.add_child(holder)
	for spot: Vector3 in skyline.get_meta(&"beacons", PackedVector3Array()):
		var hub := Node3D.new()
		hub.position = spot
		hub.set_meta(&"place", id)
		holder.add_child(hub)
		_beams.append(hub)
		for side: float in [-1.0, 1.0]:
			var tube := CylinderMesh.new()
			tube.top_radius = 11.0
			tube.bottom_radius = 0.7
			tube.height = BEAM_LONG
			tube.radial_segments = 20
			tube.rings = 1
			tube.cap_top = false
			tube.cap_bottom = false
			var beam := MeshInstance3D.new()
			beam.mesh = tube
			beam.material_override = _beam_paint
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.rotation.z = -side * PI * 0.5
			beam.position.x = side * BEAM_LONG * 0.5
			hub.add_child(beam)
