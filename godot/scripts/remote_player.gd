extends Node3D

# The other online player, drawn from the poses their game sends.

const Shield := preload("res://scripts/riot_shield.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const INTERP_DELAY := 0.12
const TAG_CLEAR := 65.0
const TAG_GONE := 90.0
const TAG_CREAM := Color("FFF4D6")
const TAG_WELL := Color("8FD98B")
const TAG_AMBER := Color("FFBA73")
const TAG_CORAL := Color("FF7A66")
const TAG_SIZE := 0.0042  # Metres to a pixel of the name.
const TAG_NEAR := 9.0  # Metres at which that is the true size.
const TAG_MOST := 4.5  # Up to this many times larger far away, so they stay as large on the screen.
const BAR_WIDE := 0.92
const BAR_TALL := 0.042

var humanoid: Node3D
var label: Label3D
var _hp_back: MeshInstance3D
var _hp_fill: MeshInstance3D
var _health := 100.0
var _tag_fade := 1.0
var _tag_scale := 1.0
var _buf: Array[Dictionary] = []
var _weapon := ""
var _look := {}
var _look_applied := false
const Mount := preload("res://scripts/vehicles/gun_mount.gd")
const Bolt := preload("res://scripts/crossbow_bolt.gd")
const Arrow := preload("res://scripts/arrow.gd")
const Ammo := preload("res://scripts/ballistics/ammo_types.gd")
const CarryPose := preload("res://scripts/coop/carry_pose.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const CarPartMeshes := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const PartCarrier := preload("res://scripts/vehicle_gear/part_carrier.gd")
const PropaneMeshes := preload("res://scripts/flamethrower/propane_meshes.gd")
const Climb := preload("res://scripts/anim_climb.gd")
const Wits := preload("res://scripts/zombie_wits.gd")
const VISUAL_SHOTS := preload("res://scripts/visual_shot_fx.gd")
const PlayerEmotes := preload("res://scripts/player_emotes.gd")
const MoveTech := preload("res://scripts/anim_move_tech.gd")
const Melee := preload("res://scripts/melee.gd")
const SAW_STATES: Array[String] = ["", "idle", "rev", "cut"]  # As in player.gd.
const SMASH_LATE := 0.3  # Seconds in which a blow held back before a smash may still be told of.
const WinchCable := preload("res://scripts/vehicle_gear/winch_cable.gd")
const Lean := preload("res://scripts/siege_tactics/ads_lean_controller.gd")
const FriendHook := preload("res://scripts/friend_hook.gd")
const FriendLamp := preload("res://scripts/friend_lamp.gd")
const Cabin := preload("res://scripts/tunnel_transit/transit_cabin.gd")
var _visual_shots: VISUAL_SHOTS
var _flash: Node3D
var _tracers: Array[MeshInstance3D] = []
var _tracer_left := 0.0
var _queued_shots: Array[Dictionary] = []
var _reload_phase := -1.0
var _flames: Node3D
var _lamp: FriendLamp
var _hook: FriendHook
var _winch: WinchCable
var _winch_ends: Array[Vector3] = []
var _winch_rest := 0.0
var _leant := false
var _winch_frame := Vector3.ZERO
var _roped := false
var _wound_up := false
var _smash_left := 0.0
var _tank: Node3D  # A tank of propane that they carry, and what kind.
var _tank_held := 0
var _smooth_stride := Vector3.ZERO
var _audio: Node
var got_state := false
## Out of a round in a match, and lying there until it is over. No help is needed.
var fallen := false
## Their health in a match, or below 0 outside of one.
var match_health := -1.0
## A rival's name would give away where they are, through every wall.
var tag_hidden := false
## What their places have over the ones in this scene. The live world's origin floats.
var frame := Vector3.ZERO
## The pod that they ride in and their place in it, while it is under way. See tunnel_transit.gd.
var pod: Node3D
var pod_seat := Vector3.ZERO
var wall_gun: Node3D = null  # The gun on a base's wall that they work. See wall_gun.gd.
var ride_vehicle: Node3D = null  # The one they ride in beside the driver. See passenger_combat.gd.
var pod_pull := 0.0  # How hard it speeds up, along it.
var _cab := {}  # Where they are in it and whether they sit, if their game says so.
var _posed_sit := false
var net_crouching := false
var _move_tech_shown := ""
var _move_tech_shown_weight := 0.0
var _ledge := {}  # What they are climbing, if their game says so.
var _ledge_phase := 0.0
var net_speed := 0.0
var net_sprinting := false
var net_prone := false
var net_afoot := true  # Neither in a seat, on a ladder nor in the air.
## In how many frames, and how many times a second at most, they are posed. See open_world.gd.
var pose_pace := Vector2(1, 0)
var emote := ""
var _emote_t := 0.0
var _emote_rifle := true
const Wounds := preload("res://scripts/survival/wounds.gd")
const Poncho := preload("res://scripts/survival/gut_poncho.gd")
const CombatFx := preload("res://scripts/combat_fx.gd")
const DRIPS_SEEN := 40.0  # Metres.
var _drip := 0.0
var _walked := 0.0
var _air_from := NAN  # The highest they have been since they left the ground.


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 90
	humanoid = Node3D.new()
	humanoid.set_script(load("res://scripts/mockup_human.gd"))
	add_child(humanoid)
	humanoid.set_process(false)  # Posed from here, once its latest state is known.
	humanoid.setup(false)
	_audio = Node3D.new()
	_audio.set_script(load("res://scripts/gun_audio.gd"))
	_audio.spatial = true
	_audio.position = Vector3(0.0, 1.35, 0.0)
	add_child(_audio)
	label = Label3D.new()
	label.text = "FRIEND"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font = UiKit.far_font()
	label.font_size = 58
	label.pixel_size = TAG_SIZE
	label.modulate = TAG_CREAM
	label.outline_size = 18
	label.outline_modulate = Color(0.07, 0.08, 0.11, 0.92)
	label.no_depth_test = true
	label.position = Vector3(0.0, 2.18, 0.0)
	add_child(label)
	_hp_back = _bar_mesh(Color(0.08, 0.10, 0.13, 0.78), BAR_WIDE)
	_hp_fill = _bar_mesh(TAG_WELL, BAR_WIDE)
	_hp_back.position = Vector3(0.0, 2.02, 0.0)
	_hp_fill.position = _hp_back.position
	(_hp_fill.material_override as StandardMaterial3D).render_priority = 1  # Over the dark bar.
	add_child(_hp_back)
	add_child(_hp_fill)
	_paint_health()
	_visual_shots = VISUAL_SHOTS.new()
	_visual_shots.provider = _visual_anchor
	add_child(_visual_shots)


## Whether this player is lying on the ground, waiting for help.
## Down, but still shooting. They need help all the same.
func stands_last() -> bool:
	return is_down() and _buf[-1].get("ls", false) == true


func is_down() -> bool:
	return not _buf.is_empty() and _buf[-1].get("dn", false) == true


## The survivor this one is helping up, or 0.
func helping() -> int:
	return 0 if _buf.is_empty() else int(_buf[-1].get("rv", 0))


## The survivor who is down that this one carries, or 0.
func lifting() -> int:
	return 0 if _buf.is_empty() or not ClanPass.number(_buf[-1].get("lf", 0)) else int(_buf[-1].get("lf", 0))


## What can be told of their wounds by looking, in the numbers of wounds.gd.
func wounds_seen() -> int:
	return 0 if _buf.is_empty() else Wounds.heard(_buf[-1].get("wd", 0))


## They leave a trail for as long as a wound is open.
func _tick_wounds(delta: float) -> void:
	var seen := wounds_seen()
	humanoid.limp = Wounds.limp_of(seen)
	set_meta(&"masked", seen & Wounds.MASKED != 0)
	Poncho.wear(humanoid, seen & Wounds.MASKED != 0)
	if not seen & Wounds.BLEEDING:
		return
	_drip -= delta
	var camera := get_viewport().get_camera_3d()
	if _drip <= 0.0 and visible and camera and camera.global_position.distance_to(global_position) < DRIPS_SEEN:
		_drip = randf_range(0.35, 0.7)
		CombatFx.bleed_drop(self, global_position + Vector3.UP * 0.9)


## What they do with their fishing rod, as fishing.gd wrote it. Empty without one.
func rod_state() -> Array:
	var said: Variant = null if _buf.is_empty() else _buf[-1].get("rod")
	return said if said is Array else []


## The lock they have a pick in, as lock_work.gd wrote it. Empty while they are at none.
func lock_state() -> Array:
	var said: Variant = null if _buf.is_empty() else _buf[-1].get("lp")
	return said if said is Array else []


## Where they point the gun on a vehicle, and how far a new belt has come. Nothing without one.
func at_gun() -> Array:
	return [] if _buf.is_empty() else Mount.heard(_buf[-1].get("mg"))


## In a seat the vehicle moves them, so only their gun, their shots and their name are left to do.
func tick_seated() -> void:
	if _buf and humanoid:
		_hold(_buf[-1])
	_render_queued_shots(Time.get_ticks_msec() / 1000.0 - INTERP_DELAY)
	refresh_tag()


func _post() -> Node3D:
	if is_instance_valid(wall_gun):
		return wall_gun
	var ride: Variant = get("ride_vehicle")
	return ride.model.mount if is_instance_valid(ride) and ride.has_method("gunner") and ride.gunner() == self else null


func set_tag(text: String, tint: Color) -> void:
	label.text = text
	label.modulate = Color(tint, label.modulate.a)


func set_health(amount: float) -> void:
	_health = clampf(amount, 0.0, 100.0)
	_paint_health()


func health_now() -> float:
	if match_health >= 0.0:
		return match_health
	if _buf.is_empty():
		return _health
	return clampf(float(_buf[-1].get("hp", _health)), 0.0, 100.0)


func tag_alpha() -> float:
	return label.modulate.a if label else 0.0


func health_bar_shown() -> bool:
	return _hp_back != null and _hp_back.visible


## Readable through 65 m, then a smooth fade until the name is gone.
static func tag_fade(distance: float) -> float:
	if distance <= TAG_CLEAR:
		return 1.0
	return 1.0 - smoothstep(TAG_CLEAR, TAG_GONE, distance)


func refresh_tag() -> void:
	if label == null:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var gap := global_position.distance_to(camera.global_position) if camera else 0.0
	var fade := 0.0 if Boot.map_open or tag_hidden or (pod != null and gap > 40.0) else tag_fade(gap)
	label.modulate.a = fade
	label.visible = fade > 0.02
	_tag_fade = fade
	_tag_scale = clampf(gap / TAG_NEAR, 0.12, TAG_MOST)
	label.pixel_size = TAG_SIZE * _tag_scale
	label.position.y = 2.02 + 0.16 * _tag_scale
	set_health(health_now())
	var hurt := _health < 99.4
	_hp_back.visible = hurt and fade > 0.02
	_hp_fill.visible = _hp_back.visible
	_fade_bar(_hp_back, Color(0.08, 0.10, 0.13, 0.78 * fade))
	_paint_health()


func _bar_mesh(tint: Color, wide: float) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(wide, BAR_TALL)
	mesh.mesh = quad
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = tint
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.no_depth_test = true
	paint.disable_receive_shadows = true
	mesh.material_override = paint
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	return mesh


func _paint_health() -> void:
	if _hp_fill == null:
		return
	var ratio := clampf(_health / 100.0, 0.0, 1.0)
	# In the mesh, because a billboard turns to the eye and leaves out the scale of its node.
	var bar := _hp_fill.mesh as QuadMesh
	var whole := BAR_WIDE * _tag_scale
	(_hp_back.mesh as QuadMesh).size = Vector2(whole, BAR_TALL * _tag_scale)
	bar.size = Vector2(whole * maxf(ratio, 0.04), BAR_TALL * _tag_scale)
	bar.center_offset.x = (bar.size.x - whole) * 0.5
	var tint := TAG_WELL if ratio > 0.5 else (TAG_AMBER if ratio > 0.25 else TAG_CORAL)
	_fade_bar(_hp_fill, Color(tint, _tag_fade))


func _fade_bar(mesh: MeshInstance3D, tint: Color) -> void:
	if mesh == null:
		return
	var paint := mesh.material_override as StandardMaterial3D
	if paint:
		paint.albedo_color = tint


func apply_look(look: Dictionary) -> void:
	if _look_applied and _look.hash() == look.hash():
		return
	_look = look
	_look_applied = true
	var old_shirt := Boot.player_shirt
	var old_pants := Boot.player_pants
	Boot.player_shirt = Color(String(look.get("shirt", "1AA6B8")))
	Boot.player_pants = Color(String(look.get("pants", "2A1C2D")))
	if humanoid:
		humanoid.queue_free()
	humanoid = Node3D.new()
	humanoid.set_script(load("res://scripts/mockup_human.gd"))
	add_child(humanoid)
	humanoid.set_process(false)  # Posed from here, once its latest state is known.
	var skin_id := String(look.get("skin", ""))
	if skin_id not in ["drift", "pace"]:
		skin_id = ""
	humanoid.setup(bool(look.get("female", false)), false, skin_id, String(look.get("tint", "")))
	Boot.player_shirt = old_shirt
	Boot.player_pants = old_pants
	_weapon = ""
	if _buf.size() > 0:
		humanoid.set_weapon(String(_buf[-1].get("w", "")))


func push_state(s: Dictionary) -> void:
	got_state = true
	s["_t"] = Time.get_ticks_msec() / 1000.0
	_buf.append(s)
	while _buf.size() > 30:
		_buf.pop_front()


static func _v(a) -> Vector3:
	if typeof(a) != TYPE_ARRAY or a.size() < 3:
		return Vector3.ZERO
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _here(a) -> Vector3:
	return _v(a) - frame


## Whether they are on a bench in a pod, or on their way down to it.
func sits() -> bool:
	return int(_cab.get("sit", 0)) != Cabin.Sit.NO


## Where they are in their pod, across it and along it.
func spot_aboard() -> Vector2:
	return _cab.get("spot", Vector2(pod_seat.x, pod_seat.z))


# In a pod they are where they have walked to in there, wherever that is by now.
func _stand_in_pod(a: Dictionary, b: Dictionary, w: float, span: float) -> void:
	_cab = Cabin.between(a.get("cab"), b.get("cab"), w, span) if b.has("cab") else {}
	var riding := is_instance_valid(pod)
	humanoid.carrier = pod if riding else null
	if sits() or _posed_sit:
		_posed_sit = sits()
		Cabin.pose(humanoid, int(_cab.get("sit", 0)))
	if not riding:
		return
	# As the pod is drawn, between two steps. Their own game's word for it is always a little late.
	var frame_now := pod.get_global_transform_interpolated()
	if _cab.is_empty():
		global_position = frame_now * pod_seat
		_smooth_stride = Vector3.ZERO
		return
	global_transform = frame_now * Transform3D(Basis(Vector3.UP, _cab["yaw"]), Cabin.place(_cab["spot"]))
	_smooth_stride = frame_now.basis * Vector3(_cab["way"].x, 0, _cab["way"].y)
	var lean := Basis(Vector3.UP, -float(_cab["yaw"])) * Vector3(0, 0, pod_pull)
	humanoid.sway = Vector2(lean.z, -lean.x) * (0.4 if sits() else 1.0)


## Whether they hold the riot shield up, by what they said last.
func blocking() -> bool:
	return not _buf.is_empty() and _buf[-1].get("bl") == true and _buf[-1].get("w") == Shield.KIND


## Whether they work a flamethrower, by what they said last.
func spraying() -> bool:
	return not _buf.is_empty() and _buf[-1].get("fs") == true and _buf[-1].get("w") == "flamethrower" and not is_down()


## A tank of propane or a part for a vehicle in both arms, as they said last.
func _tick_tank() -> void:
	var said: Variant = _buf[-1].get("pt", 0)
	var held := clampi(int(said), 0, 99) if (said is float or said is int) and _weapon == "" and not is_down() else 0
	var part := CarParts.of_word(held)
	if held > 2 and part == "":
		held = 0
	if held != _tank_held:
		_tank_held = held
		if is_instance_valid(_tank):
			_tank.queue_free()
			humanoid.burden = Callable()
		_tank = null if held == 0 else PropaneMeshes.in_hands(held == 2) if part == "" else PartCarrier.in_hands(part)
		if _tank:
			_tank.top_level = true
			_tank.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(_tank)
	if _tank and not humanoid.burden.is_valid():
		humanoid.burden = CarryPose.hold.bind(_tank, PropaneMeshes.GRIPS if part == "" else CarPartMeshes.grips_of(part))


## Out of cover. Their shots come from out there, so their body is there as well, to be hit.
func _tick_lean(a: Dictionary, b: Dictionary, w: float) -> void:
	if pod != null:
		return  # The pod has its own say in how they stand.
	var tilt := lerpf(_lean_in(a), _lean_in(b), w)
	if tilt != 0.0 or _leant:
		humanoid.rotation.z = -Lean.BODY_TILT * tilt
	_leant = tilt != 0.0


static func _lean_in(state: Dictionary) -> float:
	var told: Variant = state.get("ln")
	return clampf(float(told), -1.0, 1.0) if (told is float or told is int) and is_finite(told) and not state.get("dn", false) == true else 0.0


## The cable of the winch that they let out, which goes on while they sit at the wheel.
func _tick_winch(delta: float) -> void:
	var told: Variant = _buf[-1].get("wc") if not _buf.is_empty() else null
	var on: bool = told is Array and told.size() in [6, 7] and told.all(func(part: Variant) -> bool: return (part is float or part is int) and is_finite(part))
	var from := _here(told.slice(0, 3)) if on else Vector3.ZERO
	var to := _here(told.slice(3, 6)) if on else Vector3.ZERO
	# As far as a winch reaches, and from a bumper that they are near.
	if not on or from.distance_to(to) > WinchCable.MAX_REACH + 5.0 or from.distance_to(global_position) > 12.0:
		_winch_ends.clear()
		if _winch and _winch.visible:
			_winch.visible = false
		return
	if _winch == null:
		_winch = WinchCable.new()
		add_child(_winch)
		_winch.visible = false
	if not _winch.visible:
		_winch_ends = [from, to]
		_winch_frame = frame
		_winch.visible = true
	if _winch_frame != frame:  # The world was moved under them.
		for i in _winch_ends.size():
			_winch_ends[i] += Vector3(_winch_frame - frame)
		_winch_frame = frame
	var ease := 1.0 - exp(-12.0 * delta)
	_winch_ends = [_winch_ends[0].lerp(from, ease), _winch_ends[1].lerp(to, ease)]
	_winch_rest = float(told[6]) if told.size() == 7 else 0.0
	_winch.show_between(_winch_ends[0], _winch_ends[1])


## [their end, the hook, the length at rest or 0] of the cable that they have out, or [].
func winch_told() -> Array:
	return [] if _winch_ends.is_empty() else [_winch_ends[0], _winch_ends[1], _winch_rest]


func winch_shown() -> WinchCable:
	return _winch


## Whoever takes a seat is moved by the vehicle and no longer by _process(). What they had going
## would stay behind where they got in.
func _physics_process(delta: float) -> void:
	_tick_winch(delta)
	if humanoid:
		humanoid.set_process(not is_processing())  # Nobody else would pose it in a seat.
	if is_processing():
		return
	if _lamp and _lamp.visible:
		_lamp.put_out()
	if _hook and _hook.visible:
		_hook.put_away()
	if _roped:
		_tick_rope(false)
	if _audio.saw_state() != "" or _wound_up:
		_tick_held_back(0.0, {})


## Their game says that they swing, and nothing of what they meet. What stands in the way is here as well.
func _land_blow(after: float) -> void:
	if WorldSfx.silent:
		return
	get_tree().create_timer(after, false).timeout.connect(_meet.bind(_weapon))


## What a blow of theirs meets is heard. Returns where, or Vector3.INF for thin air.
func _meet(kind: String) -> Vector3:
	if kind != _weapon or not is_processing():
		return Vector3.INF
	var moves := Melee.of(kind)
	var up := global_basis.y.normalized()
	var ahead := -global_basis.z.normalized()
	var chest := global_position + up * 1.2
	var reach := float(Weapons.spec(kind)["range"])
	var met := Vector3.INF
	for body: Node3D in get_tree().get_nodes_in_group("zombies"):
		var gap := body.global_position - global_position
		if body.get("dead") != true and gap.length() <= reach and (gap.slide(up).length() < 0.05 or ahead.angle_to(gap.slide(up)) <= deg_to_rad(float(moves["arc"]) * 0.5)):
			met = chest
			break
	if not met.is_finite():
		var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + ahead * reach, 1))
		met = wall.get("position", Vector3.INF)
	if met.is_finite():
		WorldSfx.play_melee_hit(kind, met)
	return met


## A heavy blow held back, and the chainsaw.
func _tick_held_back(delta: float, pose: Dictionary) -> void:
	_smash_left = maxf(0.0, _smash_left - delta)
	var back: Variant = pose.get("wu")
	if (back is float or back is int) and is_finite(back) and Melee.has(_weapon) and not is_down():
		if _smash_left <= 0.0:
			_wound_up = true
			humanoid.wind_up(clampf(back, 0.0, 1.0))
	elif _wound_up:
		_wound_up = false
		humanoid.unwind()
	var runs: Variant = pose.get("sw")
	var saw := SAW_STATES[clampi(int(runs), 0, 3)] if (runs is float or runs is int) and is_finite(runs) and _weapon == "chainsaw" and not is_down() else ""
	_audio.set_saw(saw)
	humanoid.set_saw_running(saw in ["rev", "cut"])
	if saw in ["rev", "cut"]:
		humanoid.kick(0.035)


func _tick_rope(on: bool) -> void:
	if on or _roped:
		for ropes in get_tree().get_nodes_in_group(&"rappels"):
			if on:
				ropes.show_friend(self)
			else:
				ropes.drop_friend(self)
	_roped = on


func _tick_hook(delta: float, told: Array) -> void:
	var end := _here(told.slice(0, 3)) if not told.is_empty() else Vector3.INF
	# Nobody has that much cable.
	var on := end.is_finite() and is_visible_in_tree() and not is_down() and end.distance_to(global_position) < 60.0
	if _hook == null:
		if not on:
			return
		_hook = FriendHook.new()
		add_child(_hook)
	if on:
		_hook.reel(delta, self, humanoid, end, int(told[3]) == 1)
	elif _hook.visible:
		_hook.put_away()


func _tick_lamp(delta: float, pitch: float) -> void:
	var on: bool = get_meta("lamp") and is_visible_in_tree() and not is_down()
	if _lamp == null:
		if not on:
			return
		_lamp = FriendLamp.new()
		add_child(_lamp)
	if not on:
		_lamp.put_out()
		return
	var anchor := _visual_anchor() if humanoid.told_side().ends_with("light") else {}
	_lamp.shine(delta, self, pitch, anchor.get("position"))


func _tick_flame(delta: float) -> void:
	var on := spraying() and _weapon == "flamethrower" and visible
	if _flames == null:
		if not on:
			return
		_flames = preload("res://scripts/flamethrower/flame_stream.gd").new()
		add_child(_flames)
	var anchor := _visual_anchor() if on else {}
	if anchor.is_empty():
		_flames.feed(delta, false, _flames.global_position, Vector3.FORWARD)
		return
	var from: Vector3 = anchor["position"]
	_flames.feed(delta, true, from, anchor["direction"], preload("res://scripts/flamethrower/flamer.gd").blocked(self, from, anchor["direction"]))


func _process(delta: float) -> void:
	_tracer_left = maxf(_tracer_left - delta, 0.0)
	if _tracer_left <= 0.0:
		for t in _tracers:
			t.visible = false
	var now := Time.get_ticks_msec() / 1000.0 - INTERP_DELAY
	if _buf.is_empty() or humanoid == null:
		_render_queued_shots(now)
		refresh_tag()
		return
	while _buf.size() >= 3 and float(_buf[1]["_t"]) <= now:
		_buf.pop_front()
	var a: Dictionary = _buf[0]
	var b: Dictionary = _buf[mini(1, _buf.size() - 1)]
	var span := float(b["_t"]) - float(a["_t"])
	var w := 1.0 if span <= 0.0001 else clampf((now - float(a["_t"])) / span, 0.0, 1.0)
	if _buf.size() == 1:
		w = 1.0
		b = a
	var pa := _here(a.get("p"))
	var pb := _here(b.get("p"))
	if pa.distance_to(pb) > 40.0:
		pa = pb
	var stride := (pb - pa) / span if span > 0.0001 else Vector3.ZERO
	_smooth_stride = _smooth_stride.lerp(stride, 1.0 - exp(-14.0 * delta))
	global_position = pa.lerp(pb, w)
	visible = pod == null or pod.visible
	var qa := _q(a.get("q"))
	var qb := _q(b.get("q"))
	global_transform.basis = Basis(qa.slerp(qb, w))
	_stand_in_pod(a, b, w, span)
	humanoid.set_downed(b.get("dn", false) == true and not stands_last() or fallen)
	_hold(b)
	var kind := _weapon
	_tick_held_back(delta, b)
	_tick_lean(a, b, w)
	var speed := float(b.get("s", 0.0))
	var tac := bool(b.get("tac", false))
	var raising := bool(b.get("raise", false))
	humanoid.set_sprint_style(tac, raising)
	humanoid.blocking = blocking()
	var reload := float(b.get("rl", -1.0))
	var started := float(a.get("rl", -1.0))
	if started >= 0.0 and started < reload and a.get("rd", 0) == b.get("rd", 0):
		reload = lerpf(started, reload, w)
	elif kind == "bow" and started < 0.0 and reload < 0.0:
		reload = lerpf(started, reload, w) if reload >= started else reload  # How far it is drawn.
	if kind != "" and reload >= 0.0:
		var how := int(b.get("rd", 0))
		var rounds := clampi(how >> 1, 0, 24)
		humanoid.set_reload(how & 1 == 1, rounds)
		_audio.follow_reload(kind, _reload_phase if _reload_phase <= reload else -1.0, reload, how & 1 == 1, rounds)
	elif _reload_phase >= 0.0:
		humanoid.set_reload(false)
	_reload_phase = reload
	humanoid.set_weapon_pose(reload, lerpf(float(a.get("pitch", 0.0)), float(b.get("pitch", 0.0)), w))
	var sprinting := bool(b.get("spr", false))
	var grounded := bool(b.get("fl", true))
	var crouching := bool(b.get("cr", false))
	set_meta("lamp", is_same(b.get("lamp"), true))
	humanoid.set_told_laser(is_same(b.get("lz"), true))
	set_meta(&"unseen", Wits.heard_unseen(b.get("un")))
	net_crouching = crouching
	net_speed = speed
	net_sprinting = sprinting
	net_prone = b.get("pr", false) == true
	net_afoot = grounded and String(b.get("mt", "")) in ["", "prone"]
	_tick_wounds(delta)
	humanoid.set_player_stance(crouching, _smooth_stride, grounded and (not sprinting or raising))
	humanoid.animate(delta, speed, sprinting, grounded, crouching, kind != "")
	_apply_move_tech(a, b, w)
	if humanoid.actions:
		humanoid.actions.follow(b)
	_hold_on(a, b, w)
	# What is laid over a pose afterwards needs a fresh one under it in every frame.
	var hooked := FriendHook.is_told(b.get("gh"))
	var whole: bool = hooked or emote != "" or not _ledge.is_empty() or is_down()
	humanoid.pose_every = 1 if whole else int(pose_pace.x)
	humanoid.pose_rate = 0.0 if whole else pose_pace.y
	humanoid._process(delta)
	if not _ledge.is_empty():
		humanoid.warp_climb(_ledge, _ledge_phase)
	_tick_rope(b.get("mt") is String and b["mt"] == "rope" and not is_down())
	_tick_hook(delta, b.get("gh") if hooked else [])
	_tick_steps(delta, b, grounded, crouching, sprinting, w < 1.0)
	_tick_emote(delta, sprinting, raising)
	_tick_flame(delta)
	_tick_lamp(delta, lerpf(float(a.get("pitch", 0.0)), float(b.get("pitch", 0.0)), w))
	_tick_tank()
	_render_queued_shots(now)
	refresh_tag()


## The gun in their hands, as it is fitted.
func _hold(pose: Dictionary) -> void:
	var kind := String(pose.get("w", ""))
	if kind != _weapon:
		_weapon = kind
		_reload_phase = -1.0
		humanoid.set_told_build(kind, _build_told(pose))
		humanoid.set_weapon(kind)
		_audio.ready_weapon(kind)
	elif kind != "":
		humanoid.set_told_build(kind, _build_told(pose))


static func _build_told(pose: Dictionary) -> String:
	var said: Variant = pose.get("gb", "")
	return said if said is String and said.length() <= WeaponBuild.TOLD_MOST else ""


func play_emote(kind: String) -> void:
	emote = PlayerEmotes.clean_kind(kind)
	_emote_t = 0.0
	if emote == "":
		_show_emote_rifle(false)


func follow_emote(kind: String) -> void:
	kind = PlayerEmotes.clean_kind(kind)
	if kind == emote:
		return
	play_emote(kind)


func _tick_emote(delta: float, sprinting: bool, raising: bool) -> void:
	if emote == "":
		return
	if sprinting or raising or is_down():
		play_emote("")
		return
	_emote_t += delta
	if _emote_t >= PlayerEmotes.LIFE:
		play_emote("")
		return
	_show_emote_rifle(true)
	PlayerEmotes.apply_to(humanoid, emote, _emote_t, 1.0)


func _show_emote_rifle(hide: bool) -> void:
	if humanoid == null:
		return
	var rifle = humanoid.get("_rifle")
	if rifle == null:
		return
	if hide:
		_emote_rifle = rifle.visible
		rifle.visible = false
	else:
		rifle.visible = _emote_rifle and _weapon != ""


static func _q(a) -> Quaternion:
	if typeof(a) != TYPE_ARRAY or a.size() < 4:
		return Quaternion.IDENTITY
	var q := Quaternion(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
	if q.length() < 0.001:
		return Quaternion.IDENTITY
	return q.normalized()


func show_shot(data: Dictionary) -> void:
	# Use the same presentation clock as the received poses, so a new shot
	# isn't drawn through the older, still-turning avatar.
	_queued_shots.append({"time": Time.get_ticks_msec() / 1000.0, "data": data})
	if _queued_shots.size() > 32:
		_queued_shots.pop_front()


func _render_queued_shots(now: float) -> void:
	while not _queued_shots.is_empty() and float(_queued_shots[0]["time"]) <= now:
		_render_shot(_queued_shots.pop_front()["data"])


func _visual_anchor() -> Dictionary:
	var post := _post()
	if post:
		return post.anchor()
	if not is_instance_valid(humanoid) or _weapon.is_empty():
		return {}
	return VISUAL_SHOTS.model_anchor(humanoid._rifle, _weapon)


func _render_shot(data: Dictionary) -> void:
	var from := _here(data.get("from"))
	var ends: Array = data.get("ends", [])
	if bool(data.get("swing", false)):
		if humanoid and data.get("kick", false) == true:
			humanoid.kick_out()
		elif humanoid and Melee.has(_weapon) and str(data.get("hv")) in ["1", "1.0"]:
			humanoid.smash()
			_wound_up = false
			_smash_left = SMASH_LATE
			_land_blow(Melee.smash_contact(_weapon))
		elif humanoid and humanoid.has_method("swing"):
			humanoid.swing()
			if Melee.has(_weapon):
				_land_blow(Melee.contact(_weapon))
		return
	var post := _post()
	if post:
		post.kick()
		_audio.play_shot(String(post.gun["sound"]))
		WorldSfx.far_shots(global_position, false)
		_visual_shots.enqueue(ends.map(_here), WeaponHandling.flash_size(post.gun["like"]), post.gun["like"], true)
		return
	if humanoid and humanoid.has_method("fire"):
		humanoid.fire()
	if _weapon != "" and _weapon not in ["chainsaw", "flamethrower"]:
		var late := WorldSfx.sound_delay(global_position)
		if late > 0.0:
			get_tree().create_timer(late, false).timeout.connect(_sound_shot.bind(_weapon, data))
		else:
			_sound_shot(_weapon, data)
	if not ends.is_empty():
		var visual_ends: Array = []
		for at in ends:
			visual_ends.append(_here(at))
		_visual_shots.enqueue(visual_ends, WeaponHandling.flash_size(_weapon) * (WeaponBuild.flash_scale(_weapon, _heard_build()) if data.get("q", 0) != 1 else 0.16), _weapon, String(Weapons.spec(_weapon).get("mode", "")) not in ["rocket", "crossbow", "bow"])
	if _weapon in ["crossbow", "bow"] and not ends.is_empty() and get_parent():
		var bolt: Node3D = Bolt.new() if _weapon == "crossbow" else Arrow.new()
		get_parent().add_child(bolt)
		bolt.launch_remote(_visual_anchor().get("position", from), _here(ends[0]))
	if String(Weapons.spec(_weapon).get("mode", "")) == "rocket":
		if not ends.is_empty() and get_parent():
			var rocket := Node3D.new()
			rocket.set_script(load("res://scripts/rocket.gd" if _weapon == "rpg" else "res://scripts/grenade_round.gd"))
			get_parent().add_child(rocket)
			var dir := (_here(ends[0]) - from).normalized()
			rocket.launch_remote(from + dir * 0.35, dir, get_parent().get("player"))
		ends = []


## What is on the gun in their hands.
func _heard_build() -> Dictionary:
	var words := "" if _buf.is_empty() else _build_told(_buf[-1])
	return WeaponBuild.heard(_weapon, words)


func _sound_shot(kind: String, data: Dictionary) -> void:
	var hushed: bool = kind in WeaponBuild.SILENCED or data.get("q", 0) == 1
	var build := _heard_build() if kind == _weapon else {"muzzle": ""}
	_audio.play_shot(kind, hushed, String(build.get("muzzle", "")) in WeaponBuild.LOUD, Ammo.hush_said(data))
	if kind not in ["crossbow", "bow"] and not hushed:  # A string and a bolt do not carry.
		WorldSfx.far_shots(global_position, false)


# Their feet on the floor. A ladder, a seat or the water has no steps in it.
func _tick_steps(delta: float, pose: Dictionary, grounded: bool, crouching: bool, sprinting: bool, moving: bool) -> void:
	if WorldSfx.silent:
		return
	if pose.get("dn", false) == true or String(pose.get("mt", "")) not in ["", "prone"]:
		_walked = 0.0
		_air_from = NAN
		return
	if not grounded:
		_air_from = global_position.y if is_nan(_air_from) else maxf(_air_from, global_position.y)
		return
	if not is_nan(_air_from):
		var fell := _air_from - global_position.y
		_air_from = NAN
		if fell > 0.35:
			humanoid.land(smoothstep(2.4, 11.5, sqrt(2.0 * 9.8 * fell)), crouching)
			WorldSfx.other_land(global_position, sqrt(2.0 * 9.8 * fell), WorldSfx.ground_at(global_position))
	if not moving:  # Drawn at their last known place until the next message.
		return
	var low: bool = crouching or pose.get("pr", false) == true
	# In a vehicle or a boat they move, but not on their own feet.
	var pace := _smooth_stride.slide(Vector3.UP).length() if net_speed >= WorldSfx.STEP_LEAST else 0.0
	if is_instance_valid(pod):
		_walked += pace * delta
		if _walked > 1.5:
			_walked = 0.0
			var ear := get_viewport().get_camera_3d()
			var off := ear.global_position.distance_to(global_position) if ear else INF
			if off < 8.0:
				WorldSfx.step_aboard(pace, off)
		return
	_walked = WorldSfx.walk(_walked, global_position, pace, delta, low, sprinting)


## Hands and feet on the same ladder, rope or zipline as theirs.
func _hold_on(a: Dictionary, b: Dictionary, w: float) -> void:
	var kind := String(b.get("mt", ""))
	if kind in Climb.KINDS and not is_down():
		humanoid.put_away()
		humanoid.hold_on(kind, Climb.between(a.get("mp") if a.get("mt", "") == kind else null, b.get("mp"), w, kind))


const MOVE_TECH_KINDS: Array[String] = ["slide", "dive", "prone", "vault", "mantle"]


## Show the same slide, dive, prone, vault or mantle the other player is doing.
func _apply_move_tech(a: Dictionary, b: Dictionary, w: float) -> void:
	if not humanoid.has_method("set_move_tech_pose"):
		return
	# The body is still on its way between the two, so a climb runs from its very start to its end.
	var before := MoveTech.read_ledge(a.get("ml"), frame, global_position)
	_ledge = MoveTech.read_ledge(b.get("ml"), frame, global_position)
	if before.is_empty() and not _ledge.is_empty():
		a = a.merged({"mt": b.get("mt", ""), "mw": 1.0, "mp": 0.0}, true)
	elif _ledge.is_empty() and not before.is_empty() and b.get("dn", false) != true:
		b = b.merged({"mt": a.get("mt", ""), "mw": 0.0, "mp": 1.0}, true)
		_ledge = before
	var kind := String(b.get("mt", ""))
	var weight := float(b.get("mw", 1.0)) if typeof(b.get("mw", 1.0)) in [TYPE_INT, TYPE_FLOAT] else 1.0
	if kind == "" and b.get("pr", false) == true:
		kind = "prone"  # Older builds only said whether they were prone.
	if b.get("dn", false) == true and not stands_last() or kind not in MOVE_TECH_KINDS:
		kind = ""
		weight = 0.0
	elif String(a.get("mt", "")) == kind and typeof(a.get("mw")) in [TYPE_INT, TYPE_FLOAT]:
		weight = lerpf(float(a["mw"]), weight, w)
	if kind != "":
		_move_tech_shown = kind
	else:
		# Ease out of the last move instead of snapping upright.
		kind = _move_tech_shown
		weight = move_toward(_move_tech_shown_weight, 0.0, get_process_delta_time() / 0.14)
		if weight <= 0.001:
			_move_tech_shown = ""
	_move_tech_shown_weight = weight
	if kind in ["vault", "mantle"] and humanoid.has_method("set_move_tech_phase"):
		# Once it is over, it eases out from where it got to.
		var sent: Variant = b.get("mp", 0.5 if b.has("mt") else _ledge_phase)
		var phase := float(sent) if typeof(sent) in [TYPE_INT, TYPE_FLOAT] else 0.5
		if String(a.get("mt", "")) == kind and typeof(a.get("mp")) in [TYPE_INT, TYPE_FLOAT] and float(a["mp"]) <= phase:
			phase = lerpf(float(a["mp"]), phase, w)
		humanoid.set_move_tech_phase(phase)
		_ledge_phase = phase
		if not _ledge.is_empty():
			weight *= smoothstep(0.0, 0.15, phase)  # As quickly as they got into it themselves.
			if kind == "mantle":
				weight *= 1.0 - smoothstep(0.78, 1.0, phase)  # And out of it.
	else:
		_ledge = {}
	humanoid.set_move_tech_pose(kind, weight)
