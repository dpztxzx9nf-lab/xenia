extends Node3D
## The Marguerite, the boat of "Low Water". She lies off the lighthouse and blinks until somebody
## answers with the lamp, then says over and over where to meet. At Gull Cove she waits off the end
## of the pier, and leaves once her crate is open. In "Night Watch" she comes back there, and in "The Horn" she comes out of the fog off the lighthouse. Every game shows her as its own player has it.

const Plan := preload("res://scripts/missions/story_plan.gd")

const OFF_LIGHT := Vector3(2990.0, 0.0, 6031.0)  # Beyond the edge of the bluff, as it is seen from the lamp.
const OFF_PIER := Vector3(-232.0, 0.0, 3987.0)
const SEEN := 1300.0  # Metres.
const SHORT := 0.32  # Seconds of light,
const LONG := 1.15
const DARK := 0.55  # and between two of them,
const REST := 3.4  # and before she says it again.
const CALLS := 5.2  # From one blink to the next while nobody has answered.
const AWAY := 3.4  # Metres a second.
const GONE := 420.0
const HEARS := 50.0  # Seconds that the horn still has to sound when she is first seen.
const LEAVES := 700.0

var stories: Node3D
var mission := -1
var later := -1  # Night Watch, in which she comes back.
var horn := -1  # The leg of the horn that brings her in.
var past := false  # She has heard it, and is off the light.
var lit := false

var _glow: MeshInstance3D
var _bulb: StandardMaterial3D
var _card: QuadMesh
var _clock := 0.0
var _where := Vector3.INF
var _way := 0.0  # She has gone so far.
var _swell := 0.0


func setup(owner_of: Node3D) -> void:
	name = "StoryBoat"
	stories = owner_of
	mission = Plan.MISSIONS.find_custom(func(row: Dictionary) -> bool: return row["id"] == &"low_water")
	later = Plan.MISSIONS.find_custom(func(row: Dictionary) -> bool: return row["id"] == &"night_watch")
	horn = Plan.leg_of(Plan.MISSIONS.find_custom(func(row: Dictionary) -> bool: return row["id"] == &"fog_horn"), 4)
	visible = false


## Where she is for a player who is at `step`, or nowhere.
static func berth(step: int) -> Vector3:
	return OFF_LIGHT if step in [0, 1] else OFF_PIER if step == 2 else Vector3.INF


## She has come for what Henry Okafor left.
func back() -> bool:
	return stories.is_started(later) and not stories.is_done(later) and stories.step_at(later) >= 1


## Every now and then: whether she is to be seen from here, and where.
func mind(here: Vector3) -> void:
	var blown: Array = stories.boards.get(horn, [])
	if not blown.is_empty() and blown[1] > 0.0 and blown[1] < HEARS:
		past = true
	elif Vector2(here.x, here.z).distance_to(Vector2(Plan.at_of(horn).origin.x, Plan.at_of(horn).origin.z)) > LEAVES:
		past = false
	if not stories.is_started(mission) and not past:
		visible = false
		return
	var step: int = stories.step_at(mission)
	var spot := berth(step)
	if step == 2 and here.distance_to(OFF_LIGHT) < SEEN:
		spot = OFF_LIGHT  # She has not left yet, and still says where.
	if back():
		spot = OFF_PIER
	if step > 2 and not back() and _way > 0.0 and _way < GONE:
		spot = _where
	elif step > 2 and not back() and _where == OFF_PIER and _way == 0.0:
		spot = OFF_PIER
		_way = 0.01
	if past:
		spot = OFF_LIGHT
		_way = 0.0
	var seen := spot.is_finite() and here.distance_to(spot) < SEEN
	if seen and get_child_count() == 0:
		_build()
	if spot != _where:
		_where = spot
		_way = 0.0
		_clock = 0.0
		if seen:
			_card.size = Vector2.ONE * (64.0 if spot == OFF_LIGHT else 12.0)
	visible = seen
	if seen and _way == 0.0:
		_lie(0.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_swell += delta
	_clock += delta
	if _way > 0.0:
		_way += delta * AWAY * clampf(_way / 6.0, 0.15, 1.0)
	_lie(_way)
	var on := _way == 0.0 and (_where == OFF_LIGHT and _says(_clock) or _where == OFF_PIER)
	if on != lit:
		lit = on
		_glow.visible = on
		_bulb.emission_energy_multiplier = 8.0 if on else 0.0


func _lie(gone: float) -> void:
	var out := Basis(Vector3.UP, -0.32) * Vector3(0, 0, 1)
	position = _where + out * gone + Vector3.UP * (sin(_swell * 0.9) * 0.12 - 0.05)
	# Broadside to the light, and with her bow to the sea off the pier.
	var yaw := 0.9 + PI * 0.5 if _where == OFF_LIGHT else lerpf(-1.1, -0.32, clampf(gone / 12.0, 0.0, 1.0))
	basis = Basis.from_euler(Vector3(sin(_swell * 0.7) * 0.025, yaw, sin(_swell * 1.1) * 0.04))


## Whether her lamp is lit at this second of her message.
func _says(now: float) -> bool:
	if past:
		return true
	if stories.step_at(mission) < 2:
		return fmod(now, CALLS) < LONG
	return is_lit(Plan.BOAT_ANSWER, now)


static func is_lit(marks: Array[int], now: float) -> bool:
	var whole := REST
	for mark in marks:
		whole += (LONG if mark else SHORT) + DARK
	now = fmod(now, whole)
	for mark in marks:
		var long := LONG if mark else SHORT
		if now < long:
			return true
		now -= long + DARK
		if now < 0.0:
			return false
	return false


func _build() -> void:
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	PoiKitCove._boat(b, Color("2F5E6E"))
	for part in [PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		var drawn := PoiStreamer._make_tier(b, part)
		for piece in drawn.find_children("*", "GeometryInstance3D", true, false):
			(piece as GeometryInstance3D).visibility_range_end = SEEN if part == PoiBuilder.DRAW_SHELL else 160.0
		add_child(drawn)
	_bulb = StandardMaterial3D.new()
	_bulb.albedo_color = Color("6A675C")
	_bulb.emission_enabled = true
	_bulb.emission = Color("FFE9B8")
	_bulb.emission_energy_multiplier = 0.0
	var ball := SphereMesh.new()
	ball.radius = 0.2
	ball.height = 0.4
	ball.radial_segments = 12
	ball.rings = 6
	var bulb := MeshInstance3D.new()
	bulb.mesh = ball
	bulb.material_override = _bulb
	bulb.position = Vector3(0, 4.2, 1.7)
	add_child(bulb)
	# A light that is aimed at one is far brighter than its size, and fog hardly takes it away.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 0.3, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1), Color(1.0, 0.94, 0.76, 0.95), Color(1.0, 0.84, 0.5, 0.2), Color(1.0, 0.8, 0.4, 0.0)])
	var round := GradientTexture2D.new()
	round.gradient = fade
	round.fill = GradientTexture2D.FILL_RADIAL
	round.fill_from = Vector2(0.5, 0.5)
	round.fill_to = Vector2(1.0, 0.5)
	round.width = 64
	round.height = 64
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.disable_fog = true
	paint.render_priority = 20  # After the sea, which is see-through itself.
	paint.albedo_texture = round
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = 6.0
	paint.distance_fade_max_distance = 90.0
	var card := QuadMesh.new()
	card.size = Vector2.ONE * 15.0
	_card = card
	_glow = MeshInstance3D.new()
	_glow.mesh = card
	_glow.material_override = paint
	_glow.position = bulb.position
	_glow.visible = false
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)
