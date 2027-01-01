extends Node3D

## Everything a player sees and hears of a supply run: the cargo and its column of light,
## the case on someone's back, waypoints, the objective line, messages and sounds.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Run := preload("res://scripts/supply_run.gd")
const Drop := preload("res://scripts/supply_drop.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")

const CRATE := Color("FF6A1E")
const HOME := UiKit.GOOD
const DOWN := UiKit.BAD
const TALL := 140.0
const EMPTY_STAYS := 60.0  # Seconds that the case lies in the camp once it is open.
const EMPTY_SEEN := 150.0
const CHUTE_STEPS := 6  # Of the parachute, in each frame.
const PIN_REACH := 40.0  # Metres from the middle of the corner map to its edge, roughly.
const EDGE := Vector2(80, 120)
const LOAD := AABB(Vector3(-0.85, 0.0, -0.68), Vector3(1.7, 1.1, 1.36))  # The pallet and what is strapped to it.
const RING_COVER := 1 << 5  # The layer only the player walks on, see open_world.gd.
const CAMERA_COVER := 1 << 7  # The layer only the camera stops at, see orbit_camera.gd.
const FALLEN_IN_SIGHT := 7.0  # Metres. Closer than that, the ring and the red name show where they lie.


## A diamond over something in the world, or an arrow at the edge of the screen towards it.
class Waypoint extends Control:
	const WORDS_AT := 16.0
	const LINE := 24.0
	const BELOW_SEES := 150.0
	const HUD_BLOCK := &"waypoints_clear_of"  # Whoever is in it says what it covers, in the meta of that name.
	var tint := Color.WHITE
	var edge := EDGE  # How far from the sides of the screen the arrow stays.
	static var _all: Array[Waypoint] = []  # Those made first keep their place.
	var _label := Label.new()
	var _away := false
	var _angle := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		_label.position = Vector2(-110, WORDS_AT)
		_label.size = Vector2(220, LINE)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_theme_font_size_override("font_size", 17)
		_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		_label.add_theme_constant_override("shadow_offset_y", 1)
		add_child(_label)

	func _enter_tree() -> void:
		_all.append(self)

	func _exit_tree() -> void:
		_all.erase(self)

	## What the words cover, without the empty ends of the label.
	func words_rect() -> Rect2:
		var wide := _label.get_theme_font(&"font").get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _label.get_theme_font_size(&"font_size")).x
		return Rect2(position + Vector2(-wide * 0.5, _label.position.y) * scale, Vector2(wide, LINE) * scale)

	## Above whatever part of the HUD stands there, and with its words clear of the other waypoints'.
	func _keep_clear() -> void:
		_label.position.y = WORDS_AT
		var lifted := false
		for part: Control in get_tree().get_nodes_in_group(HUD_BLOCK):
			if part.is_visible_in_tree():
				var box: Rect2 = part.get_meta(HUD_BLOCK).call()
				var words := words_rect()
				if box.has_area() and box.intersects(words.merge(Rect2(position - Vector2(15, 15) * scale, Vector2(30, 30) * scale))):
					position.y -= words.end.y - box.position.y + 6.0
					lifted = true
		for tries in _all.size():
			var words := words_rect()
			var over := _all.filter(func(other: Waypoint) -> bool: return other != self and other.is_visible_in_tree() and other._label.text != "" and other.words_rect().intersects(words))
			over = over.filter(func(other: Waypoint) -> bool: return _all.find(other) < _all.find(self))
			if over.is_empty():
				return
			if lifted:
				# Below is the part it has just made way for.
				position.y -= words.end.y - (over[0].position.y - 15.0 * scale.y) + 1.0
				continue
			_label.position.y += (over[0].words_rect().end.y - words.position.y) / maxf(scale.y, 0.01) + 1.0

	func _draw() -> void:
		var shape := PackedVector2Array([Vector2(0, -11), Vector2(9, 0), Vector2(0, 11), Vector2(-9, 0)])
		if _away:
			shape = Transform2D(_angle, Vector2.ZERO) * PackedVector2Array([Vector2(15, 0), Vector2(-8, 11), Vector2(-3, 0), Vector2(-8, -11)])
		var back := PackedVector2Array()
		for corner in shape:
			back.append(corner * 1.4)
		draw_colored_polygon(back, Color(0.05, 0.04, 0.05, 0.75))
		draw_colored_polygon(shape, tint)

	func point(camera: Camera3D, spot: Vector3, text: String, color: Color) -> void:
		# Down in a drain only what is near helps. The rest is on the compass until the way back up.
		var here := camera.global_position
		visible = here.distance_squared_to(spot) < BELOW_SEES * BELOW_SEES or not WorldStimuli.buried.is_valid() or not WorldStimuli.buried.call(here)
		if not visible:
			return
		var room := get_viewport_rect().size
		var middle := room * 0.5
		var behind := camera.is_position_behind(spot)
		var place := camera.unproject_position(spot)
		var limit := middle - edge
		var off := place - middle
		if behind:
			# Mirrored behind the camera. Straight behind still has to pick a side.
			off = -off if off.length() > 1.0 else Vector2.DOWN
		var over := maxf(absf(off.x) / limit.x, absf(off.y) / limit.y)
		var away := behind or over > 1.0
		if away:
			off /= maxf(over, 0.0001)
		var angle := snappedf(off.angle(), 0.05) if away else 0.0
		if away != _away or angle != _angle or color != tint:
			_away = away
			_angle = angle
			tint = color
			queue_redraw()
		position = middle + off
		# Out of the way of the sights.
		modulate.a = 0.6 if not away and off.length() < 70.0 else 1.0
		text = Glass.calm(text)
		if _label.text != text:
			_label.text = text
		_keep_clear()


var zone: Node3D
var player: CharacterBody3D
## Gives another survivor's body, or null.
var body_of: Callable
var name_of: Callable
## How far down the screen the objective and the messages start.
var top := 22.0
var state: Dictionary = {}
## A new player has something to do first. The run is not put before them until they join in.
var hushed := false

var _seen := -1
var _seen_phase := -1
var _down_at := -10000
var _cargo: Node3D
var _cargo_site := -1
var _chute: Node3D
var _chute_step := 0
var _chute_ground: Callable
var _cover: StaticBody3D
var _case: Node3D
var _case_rest := Transform3D.IDENTITY
var _case_at := Vector3.INF
var _beam: MeshInstance3D
var _paint: ShaderMaterial
var _pin: MeshInstance3D
var _pin_paint: StandardMaterial3D
var _layer: CanvasLayer
var _goal: Waypoint
var _mate: Waypoint
var _fallen: Array[Waypoint] = []
var _panel: Control
var _line: Label
var _title: Label
var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween


func _ready() -> void:
	# After the bodies have been posed (mockup_human.gd, 80) and vehicles have put their riders in
	# the saddle (90), so the case doesn't trail behind its carrier.
	process_priority = 95
	_case = Node3D.new()
	_case.set_script(Drop)
	# It is put where the body is drawn in every frame. Smoothed on top of that, it jumps back and forth.
	_case.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_case)
	_case.build_case()
	_case.visible = false
	_build_beam()
	_build_hud()
	# Made ahead of time, so no run starts with a slow frame.
	_place_cargo(0)
	_build_chute(Drop.chute_steps())
	_cargo.visible = false
	_cover.process_mode = Node.PROCESS_MODE_DISABLED


func _build_beam() -> void:
	_paint = ShaderMaterial.new()
	_paint.shader = load("res://shaders/supply_beacon.gdshader")
	_paint.set_shader_parameter("height", TALL)
	_paint.set_shader_parameter("tint", CRATE)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.7
	tube.bottom_radius = 0.7
	tube.height = TALL
	tube.radial_segments = 20
	tube.rings = 0
	tube.cap_top = false
	tube.cap_bottom = false
	_beam = MeshInstance3D.new()
	_beam.mesh = tube
	_beam.material_override = _paint
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)
	# Only the corner map's camera draws this layer.
	var ball := SphereMesh.new()
	ball.radius = 3.4
	ball.height = 6.8
	_pin_paint = Boot.unshaded(CRATE)
	_pin = MeshInstance3D.new()
	_pin.mesh = ball
	_pin.material_override = _pin_paint
	_pin.layers = 2
	_pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pin.visible = false
	add_child(_pin)


func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_goal = Waypoint.new()
	_mate = Waypoint.new()
	_layer.add_child(_goal)
	_layer.add_child(_mate)
	for i in 3:
		_fallen.append(Waypoint.new())
		_layer.add_child(_fallen[i])
	_panel = _centred(top)
	_title = _words(_panel, 0, 16, UiKit.AMBER)
	_line = _words(_panel, 18, 19, Color.WHITE)
	_banner = _centred(top + 128.0)
	_big = _words(_banner, 0, 24, Color.WHITE)
	_small = _words(_banner, 31, 17, UiKit.INK)
	_banner.modulate.a = 0.0
	TopBanners.join(_panel, TopBanners.Row.OBJECTIVE)
	TopBanners.join(_banner, TopBanners.Row.RUN)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _centred(top: float) -> Control:
	var group := Control.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.set_anchors_preset(Control.PRESET_CENTER_TOP)
	group.offset_top = top
	group.offset_bottom = top
	_layer.add_child(group)
	return group


func _words(into: Control, top: float, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.position = Vector2(-450, top)
	label.size = Vector2(900, size + 10)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("shadow_offset_y", 2)
	into.add_child(label)
	return label


func _apply_settings() -> void:
	var groups: Array = [_panel, _banner, _goal, _mate]
	groups.append_array(_fallen)
	for group: Control in groups:
		group.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	# The strip above grows with the size of the HUD, so these move down with it.
	for row: Array in [[_panel, top], [_banner, top + 128.0]]:
		row[0].offset_top = row[1] * HUD_PREFS.hud_scale()
		row[0].offset_bottom = row[0].offset_top
	for label: Label in [_title, _line, _big, _small]:
		HUD_PREFS.contrast_label(label)


## A message across the top of the view, with its sound.
func announce(big: String, small: String, tint: Color, cue := "") -> void:
	if hushed and cue == "run_start":
		return
	_big.text = big
	_big.add_theme_color_override("font_color", tint)
	_small.text = small
	if _fade:
		_fade.kill()
	_banner.modulate.a = 1.0 if HUD_PREFS.reduced_flashes() else 0.0
	_fade = create_tween()
	_fade.tween_property(_banner, "modulate:a", 1.0, 0.15)
	_fade.tween_interval(3.0)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.5)
	if cue != "" and player and player._audio:
		player._audio.play_cue(cue)
	if cue == "pickup":
		WorldSfx.play_pickup(player.global_position if player else Vector3.ZERO)


## Take in the latest state. Returns true once, when a run this player helped with gets home.
func follow(next: Dictionary) -> bool:
	state = next
	if next.is_empty():
		return false
	var rewarded := false
	var phase: int = next["phase"]
	var by: int = next["carrier"]
	var fresh: bool = next["number"] != _seen
	if phase == Run.Phase.REST and Net.local_id in next["crew"]:
		rewarded = not fresh and _seen_phase != phase
	if _out_of_the_way() and not rewarded:
		pass  # Somebody else's, kilometres off.
	elif fresh and phase != Run.Phase.REST:
		var info: Dictionary = Run.drop_info(int(next.get("site", 0)))
		var cache := String(info.get("cache", "THE CACHE"))
		var contract := String(info.get("contract", "SUPPLY RUN"))
		announce("SUPPLY RUN", "A crate is down at %s (%s). It pays %s." % [cache.capitalize(), contract.capitalize(), _pay_words()] if phase == Run.Phase.FIND else "%s has the crate. Help get it home." % name_of.call(by), CRATE, "run_start")
	elif not fresh and phase != _seen_phase:
		match phase:
			Run.Phase.CARRY:
				if by == Net.local_id:
					announce("YOU HAVE THE CRATE", "Carry it back to camp", CRATE, "pickup")
				else:
					announce("CRATE PICKED UP", "Cover %s on the way back to camp" % name_of.call(by), CRATE, "pickup")
			Run.Phase.FIND:
				if Time.get_ticks_msec() - _down_at < 1500:
					add_note("They dropped the crate. Help them up and pick it up")
				else:
					announce("CRATE DROPPED", "Anyone can pick it up", DOWN, "put_down")
			Run.Phase.REST:
				_leave_case(next["at"])
				announce("SUPPLIES DELIVERED", "The crate is open at the camp" if not rewarded else "", HOME, "extract")
	_seen = next["number"]
	_seen_phase = phase
	return rewarded


## The case lies where it was brought, on its side, with what was in it round about.
func _leave_case(at: Vector3) -> void:
	if player == null or zone == null or player.global_position.distance_to(zone.to_global(at)) > EMPTY_SEEN:
		return
	var from: Vector3 = zone.to_global(at) + Vector3.UP * 0.8
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * 6.0, 1))
	var empty := Node3D.new()
	empty.set_script(Drop)
	add_child(empty)
	empty.build_case()
	empty.global_transform = Transform3D(Basis(Vector3.UP, at.x) * Basis(Vector3.RIGHT, PI * 0.5), (hit["position"] if hit else zone.to_global(at)) + Vector3.UP * 0.12)
	empty.create_tween().tween_callback(empty.queue_free).set_delay(EMPTY_STAYS)


## What it pays, in words.
func _pay_words() -> String:
	var pay := Run.pay_of(int(state.get("site", 0)))
	return "%d hardware and %d scrap" % [pay.x, pay.y]


## Too far off to be a goal for this player, who has no hand in it.
func _out_of_the_way() -> bool:
	if player == null or zone == null or state.is_empty() or Net.local_id in state["crew"] or state["phase"] == Run.Phase.CARRY and state["carrier"] == Net.local_id:
		return false  # Alone this player is number 0, and so is nobody.
	var off: Vector3 = zone.to_local(player.global_position) - state["at"]
	return Vector2(off.x, off.z).length() > Run.FAR


## The floating origin moved, and everything here with it.
func shift_world(by: Vector3) -> void:
	position += by
	_case_rest.origin += by
	_case_at = Vector3.INF


func announce_down(who: String, shot_by_me := false) -> void:
	_down_at = Time.get_ticks_msec()
	announce("%s IS DOWN" % who.to_upper(), "You took them down" if shot_by_me else "Get to them and help them up", DOWN, "ally_down")


## The second line of the message on screen.
func add_note(text: String) -> void:
	_small.text = text


## Bodies are id -> body, for everyone lying on the ground nearby.
func mark_fallen(bodies: Dictionary) -> void:
	var camera := get_viewport().get_camera_3d()
	var ids := bodies.keys()
	for i in _fallen.size():
		if camera == null or i >= ids.size() or Boot.map_open:
			_fallen[i].visible = false
			continue
		var spot: Vector3 = bodies[ids[i]].global_position
		var far := spot.distance_to(player.global_position)
		if far < FALLEN_IN_SIGHT:
			_fallen[i].visible = false
			continue
		_fallen[i].point(camera, spot + Vector3.UP * 1.1, "%s DOWN  %d m" % [name_of.call(ids[i]).to_upper(), roundi(far)], DOWN)


func _process(_delta: float) -> void:
	if player == null or zone == null:
		return
	var phase: int = state.get("phase", Run.Phase.REST)
	var live := not state.is_empty() and phase != Run.Phase.REST and not _out_of_the_way()
	# Between two drops, and down in the tunnels, there is nothing to do about it.
	var here := zone.to_local(player.global_position)
	var below: bool = Vaults.inside(here) or Transit.inside(here) >= 0
	var mine: bool = live and phase == Run.Phase.CARRY and state["carrier"] == Net.local_id
	# Somebody on their first steps has a line of their own, also while they ride.
	_panel.visible = live and not below and not Boot.map_open and (mine or not hushed)
	_banner.visible = not Boot.map_open
	_mate.visible = false
	if not live:
		_goal.visible = false
		_beam.visible = false
		_pin.visible = false
		_case.visible = false
		_show_cargo(false)
		return
	if state["site"] != _cargo_site:
		_place_cargo(state["site"])
	_build_chute(CHUTE_STEPS)
	_show_cargo(true)
	var camera := get_viewport().get_camera_3d()
	var gap := 0.0
	var goal := Vector3.ZERO
	if phase == Run.Phase.CARRY:
		var holder: Node3D = player if mine else body_of.call(state["carrier"])
		_wear(holder, mine)
		goal = zone.to_global(Run.gate())
		gap = goal.distance_to(player.global_position)
		_light(zone.to_global(Run.camp()), HOME)
		_say("SUPPLY RUN", "CARRY THE CRATE TO CAMP  ·  %s" % _pay_words().to_upper() if mine else "COVER %s BACK TO CAMP" % String(name_of.call(state["carrier"])).to_upper())
		if camera and not mine and holder and not below and not Boot.map_open:
			_mate.point(camera, holder.global_position + Vector3.UP * 2.5, "CRATE  %d m" % roundi(holder.global_position.distance_to(player.global_position)), CRATE)
	else:
		_rest_case()
		goal = _case.global_position
		gap = goal.distance_to(player.global_position)
		_light(goal, CRATE)
		_say("SUPPLY RUN", "PICK UP THE CRATE  ·  %s" % _pay_words().to_upper())
	if camera and not below and not Boot.map_open and (mine or not hushed):
		_goal.point(camera, goal + Vector3.UP * (2.0 if phase == Run.Phase.CARRY else 1.3), "%s  %d m" % ["CAMP" if phase == Run.Phase.CARRY else "CRATE", roundi(gap)], HOME if phase == Run.Phase.CARRY else CRATE)
	else:
		_goal.visible = false
	var out := goal - player.global_position
	out.y = 0.0
	_pin.visible = true
	_pin.global_position = player.global_position + out.limit_length(PIN_REACH) + Vector3.UP * 5.0


func _say(title: String, line: String) -> void:
	if _title.text != title:
		_title.text = title
	if _line.text != line:
		_line.text = line


func _light(foot: Vector3, tint: Color) -> void:
	_beam.visible = true
	_beam.global_position = foot + Vector3.UP * (TALL * 0.5 - 1.0)
	# Wide enough to find from the far end of the street.
	var far := clampf(foot.distance_to(player.global_position) / 45.0, 1.0, 4.0)
	_beam.scale = Vector3(far, 1.0, far)
	if _pin_paint.albedo_color != tint:
		_pin_paint.albedo_color = tint
		_paint.set_shader_parameter("tint", tint)


func _ground(x: float, z: float) -> float:
	if zone.has_method("height_at"):
		return zone.height_at(x, z)  # The slope costs four times as much, and the plane meets this very spot.
	var under: Plane = zone.ground_plane(x, z)
	return (under.d - under.normal.x * x - under.normal.z * z) / under.normal.y


func _place_cargo(site: int) -> void:
	_cargo_site = site
	if _cargo == null:
		_cargo = Node3D.new()
		_cargo.set_script(Drop)
		add_child(_cargo)
		_cargo.build_cargo()
	if _chute:
		_chute.queue_free()
	var spot: Vector3 = Run.drop_spot(site)
	spot.y = _ground(spot.x, spot.z) - 0.02
	_cargo.global_position = zone.to_global(spot)
	_chute = Node3D.new()
	_chute.set_script(Drop)
	_cargo.add_child(_chute)
	_chute_step = 0
	_chute_ground = func(at: Vector3) -> float: return _ground(spot.x + at.x, spot.z + at.z) - spot.y
	_case_rest = Transform3D(Basis(Vector3.UP, 0.3), _cargo.global_position + Drop.CASE_SPOT)
	_case_at = Vector3.INF
	if _cover == null:
		_cover = StaticBody3D.new()
		_cover.collision_layer = RING_COVER | CAMERA_COVER
		_cover.collision_mask = 0
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = Vector3(1.7, 1.1, 1.3)
		shape.shape = block
		shape.position.y = 0.55
		_cover.add_child(shape)
		add_child(_cover)
	_cover.global_position = _cargo.global_position


## For aim_use.gd: the case wherever it lies, and the load it came down on while it is still there.
## The parachute beside it is no part of either.
func weigh(look: RefCounted, what: Variant) -> void:
	look.thing(what, _case)
	if _case.global_position.distance_to(_case_rest.origin) < 0.05:
		look.area(what, _cargo.global_transform, LOAD, look.REACH, _cargo)


## The cloth has to follow the ground it fell on, which takes too long for a single frame.
func _build_chute(steps: int) -> void:
	for i in mini(steps, Drop.chute_steps() - _chute_step):
		_chute.build_chute(_chute_step, _chute_ground)
		_chute_step += 1


func _show_cargo(on: bool) -> void:
	if _cargo.visible == on:
		return
	_cargo.visible = on
	_cover.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _rest_case() -> void:
	_case.visible = true
	var at: Vector3 = state["at"]
	if at == _case_at:
		return
	_case_at = at
	if at.distance_to(Run.drop_spot(state["site"])) < 0.05:
		_case.global_transform = _case_rest
		return
	# Set down in the open or indoors, on whatever is underfoot.
	var from: Vector3 = zone.to_global(at) + Vector3.UP * 0.8
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * 6.0, 1))
	_case.global_transform = Transform3D(Basis(Vector3.UP, at.x), hit["position"] if hit else zone.to_global(at))


## On the back of whoever has it, following the spine as they run and turn.
func _wear(holder: Node3D, mine: bool) -> void:
	_case_at = Vector3.INF
	_case.visible = holder != null and is_instance_valid(holder.humanoid) and not (mine and player.camera_rig.in_eye_view())
	if not _case.visible:
		return
	var low: Vector3 = holder.humanoid._bone_xf_world("spine_01").origin
	var high: Vector3 = holder.humanoid._bone_xf_world("neck_01").origin
	var up := (high - low).normalized()
	var back := (holder.humanoid as Node3D).global_basis.z.slide(up).normalized()
	_case.global_transform = Transform3D(Basis(up.cross(back), up, back), low.lerp(high, 0.45) + back * 0.24 - up * 0.21)
