extends Node3D
## The player in deep water. Like a ladder or a zipline it takes hold of them (`player.traversal`),
## so the weapon is away, and moves them once a physics step until their feet find a floor again.
##
## On the surface they float with their head out. Crouch dives, jump comes up, and sprint swims hard
## for as long as the stamina lasts. Holding on under water costs breath, and without any it hurts.
## Swimming at a low deck climbs out onto it. All places in here are world metres.

signal entered(speed: float)
signal climbed_out
signal waded_out

const Sea := preload("res://scripts/water/sea.gd")
const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Meshes := preload("res://scripts/water/marine_meshes.gd")
const Audio := preload("res://scripts/water/water_audio.gd")

const FLOAT_AT := 1.36  # Feet this far under the surface leave the head and shoulders out.
const ENTER_AT := 1.24  # Feet under water by this much, in water at least ENTER_DEPTH deep.
const ENTER_DEPTH := 1.48
const STAND_DEPTH := 1.28
const EYES := 1.62
const STROKE_LIFT := 0.42  # The stroke lies flat at hip height, so the body is raised to the surface.
const WADE_FROM := 0.35
const WADE_SLOWEST := 1.7
const DRAGS_LEGS := 0.6  # The share of a flood's pace that gets hold of somebody on their feet.
const CRUISE := 2.3
const SPRINT := 3.8
const TIRED := 1.35
const DIVE := 1.9
const RISE := 2.2
const DRAG := 3.1
const DRIFT_UP := 0.75
const STAMINA_MOST := 100.0
const BREATH_MOST := 100.0
const SPRINT_COST := 11.0
const SWIM_COST := 1.8
const TREAD_GAIN := 9.0
const LAND_GAIN := 24.0
const WINDED_UNTIL := 22.0  # Spent right out, it takes this much to swim hard again.
const BREATH_COST := 6.0
const BREATH_GAIN := 42.0
const DROWN := 9.0  # Health a second.
const CLIMB_HIGH := 1.15  # The highest deck, over the water, that a swimmer can pull up onto.
const CLIMB_REACH := 0.78
const CLIMB_TIME := 0.55
const MOVED_BY_OTHERS := 3.0
const STROKE_EVERY := 0.95

var stamina := STAMINA_MOST
var breath := BREATH_MOST
var winded := false
var sprinting := false
var head_under := false
var climbing := false
## How deep the feet are, or 0 out of the water.
var immersion := 0.0
var strokes := 0
var splashes := 0

## The flooded drain they are in, as Flood.at() tells it, or nothing.
var flood := {}

var _zone: Node3D
var _player: CharacterBody3D
var _clock := 0.0
var _speed := Vector3.ZERO
var _heading := Vector3.FORWARD
var _left_at := Vector3.ZERO
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _climb_part := 0.0
var _pushed := 0.0
var _stroke_wait := 0.0
var _hurt_wait := 0.0
var _spray: CPUParticles3D
var _rings: Array[MeshInstance3D] = []
var _next_ring := 0
var _splash: AudioStreamPlayer3D
var _stroke: AudioStreamPlayer3D


func setup(zone: Node3D, player: CharacterBody3D) -> void:
	name = "Swimmer"
	_zone = zone
	_player = player


func _ready() -> void:
	_spray = Meshes.spray(26, 0.7)
	_spray.one_shot = true
	_spray.explosiveness = 0.95
	add_child(_spray)
	for i in 5:
		var ring := MeshInstance3D.new()
		ring.mesh = Meshes.ripple()
		ring.material_override = Meshes.wake_paint()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		_rings.append(ring)
	if not WorldSfx.silent:
		_splash = Audio.voice(self, "splash", 8.0, 55.0)
		_stroke = Audio.voice(self, "stroke", 5.0, 30.0)


func swimming() -> bool:
	return is_instance_valid(_player) and _player.traversal == self


func here() -> Vector3:
	return _zone.to_local(_player.global_position)


## In the water in any way: the HUD shows its bars, and wading is slower.
func wet() -> bool:
	return swimming() or immersion > 0.05


## Where the water stands here on the whole, and where it is just now with its swell.
func level() -> float:
	return Sea.LEVEL if flood.is_empty() else float(flood["top"])


func top_at(spot: Vector3) -> float:
	return Sea.top(spot.x, spot.z, _clock) if flood.is_empty() else float(flood["top"]) + Sea.wave(spot.x, spot.z, _clock) * 0.5


# Getting in and out

## Once a physics step after the player's own, with `aboard` while they sit in something.
func tick(delta: float, clock: float, aboard: bool) -> void:
	_clock = clock
	var spot := here()
	flood = Flood.at(spot)
	immersion = maxf(top_at(spot) - spot.y, 0.0) if not flood.is_empty() or spot.y < Sea.LEVEL + 0.2 else 0.0
	if aboard:
		immersion = 0.0
	elif flood.is_empty() and immersion > 0.0 and _zone.field.height_at(spot.x, spot.z) >= Sea.LEVEL:
		immersion = 0.0  # A cellar or a drain below sea level is dry.
	if swimming():
		return
	stamina = minf(stamina + LAND_GAIN * delta, STAMINA_MOST)
	breath = minf(breath + BREATH_GAIN * delta, BREATH_MOST)
	winded = winded and stamina < WINDED_UNTIL
	head_under = false
	sprinting = false
	if aboard or immersion <= 0.0:
		return
	if _player.dying:
		_float_fallen(spot)
		return
	if _player.traversal != null or not _player.is_physics_processing() or _player.movement_tech.climbing():
		return
	if immersion > ENTER_AT and _depth_at(spot) > ENTER_DEPTH:
		begin()
	elif immersion > WADE_FROM and _player.is_on_floor():
		_wade(delta)


func begin() -> bool:
	var fall: Vector3 = _player.velocity
	_player.movement_tech.reset()
	if not _player.hold_to(self):
		return false
	_speed = Vector3(fall.x, maxf(fall.y, -9.0), fall.z) * 0.62
	_heading = -_player.global_basis.z
	_left_at = here()
	climbing = false
	_pushed = 0.0
	_stroke_wait = 0.2
	splash(_left_at, clampf(absf(fall.y) / 9.0, 0.25, 1.0))
	entered.emit(fall.length())
	return true


func leave(push := Vector3.ZERO) -> void:
	climbing = false
	head_under = false
	sprinting = false
	if swimming():
		_player.let_go(push)
	_show_clip("")


## Legs through water: the deeper, the slower.
func _wade(delta: float) -> void:
	var up: float = _player.velocity.y
	var most := lerpf(_player.SPRINT_SPEED, WADE_SLOWEST, smoothstep(WADE_FROM, ENTER_AT, immersion))
	# The player's own step speeds up by this much again before it moves them.
	var flat := Vector3(_player.velocity.x, 0, _player.velocity.z).limit_length(maxf(most - _player.ACCEL * delta, 0.0))
	_player.velocity = Vector3(flat.x, up, flat.z)
	if not flood.is_empty():
		# It pulls at their legs, whether they walk or stand.
		_player.move_and_collide(flood["flow"] * smoothstep(WADE_FROM, ENTER_AT, immersion) * DRAGS_LEGS * delta)
	_stroke_wait -= delta * flat.length() * 0.5
	if _stroke_wait <= 0.0:
		_stroke_wait = 0.8
		_ripple(here(), 1.1)


## Someone who goes down in the water stays on top of it, where a friend can reach them.
func _float_fallen(spot: Vector3) -> void:
	var surface := top_at(spot) - 0.24
	if _depth_at(spot) > ENTER_DEPTH and spot.y < surface:
		_player.global_position.y += surface - spot.y
		_player.velocity.y = maxf(_player.velocity.y, 0.0)


func _depth_at(spot: Vector3) -> float:
	if not flood.is_empty():
		var hit := Sea.ray(_zone, spot + Vector3.UP * 0.9, spot + Vector3.DOWN * 3.0, [_player.get_rid()] as Array[RID])
		return level() - (float(flood["floor"]) if hit.is_empty() else _zone.to_local(hit["position"]).y)
	return Sea.LEVEL - Sea.floor_under(_zone, Vector3(spot.x, minf(spot.y + 0.9, Sea.LEVEL), spot.z), 0.0, 4.0, [_player.get_rid()] as Array[RID])


# Every physics step, from the player

func footed() -> bool:
	return false


func carry(delta: float) -> Vector3:
	var spot := here()
	if spot.distance_to(_left_at) > MOVED_BY_OTHERS:
		leave()  # A fast travel, a respawn or a server put them somewhere else.
		return _heading
	if climbing:
		return _tick_climb(delta)
	flood = Flood.at(spot)
	if flood.is_empty() and _zone.field.height_at(spot.x, spot.z) >= Sea.LEVEL:
		leave()  # It has run off from under them, or they have come up out of it.
		return _heading
	var free: bool = not _player.chat_controls_locked and not _player.overlay_locked
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if free else Vector2.ZERO
	var down := free and Input.is_action_pressed("crouch")
	var rise := free and Input.is_action_pressed("jump")
	var surface := top_at(spot)
	var rest := surface - FLOAT_AT
	var wish := _wish(stick, spot.y < rest - 0.35)
	sprinting = free and wish.length() > 0.1 and Input.is_action_pressed("sprint") and not winded and stamina > 0.0
	var pace := SPRINT if sprinting else (TIRED if winded else CRUISE)
	var drag := 1.0 - exp(-DRAG * delta)
	var goal := wish * pace
	if not flood.is_empty():
		goal += flood["flow"]
	_speed.x = lerpf(_speed.x, goal.x, drag)
	_speed.z = lerpf(_speed.z, goal.z, drag)
	if breath <= 0.0:
		down = false
		rise = true
	if down:
		_speed.y = lerpf(_speed.y, -DIVE, drag)
	elif spot.y < rest - 0.35:
		# The deeper parts of the way up are swum. The rest comes by itself.
		_speed.y = lerpf(_speed.y, RISE if rise else DRIFT_UP + goal.y, drag)
	else:
		# Buoyancy: pushed up when low in the water, pulled down when high, and slowed by both.
		_speed.y += ((rest - spot.y) * 17.0 - _speed.y * 5.2) * delta
	_player.velocity = _speed
	_player.move_and_slide()
	_speed = _player.velocity
	spot = here()
	_left_at = spot
	_spend(delta, spot, top_at(spot), wish.length() > 0.1 or down)
	_show_clip("Swim_Fwd_Loop" if Vector2(_speed.x, _speed.z).length() > 0.55 or down else "Swim_Idle_Loop")
	_make_ripples(delta, spot, wish.length() > 0.1)
	var ahead := Vector3(wish.x, 0, wish.z)
	if ahead.length() < 0.1:
		ahead = _flat_view()
	_heading = _heading.slide(Vector3.UP).normalized()
	_heading = _heading.rotated(Vector3.UP, _heading.signed_angle_to(ahead, Vector3.UP) * (1.0 - exp(-7.0 * delta)))
	if breath <= 0.0 and _hurt_wait <= 0.0 and not Net.using_dedicated:
		_hurt_wait = 1.0
		_player.take_damage(DROWN)
		if not swimming():
			return _heading
	_hurt_wait = maxf(0.0, _hurt_wait - delta)
	if not _try_climb(delta, spot, wish, rise):
		_try_stand(spot, down)
	return _heading


func _flat_view() -> Vector3:
	var ahead: Vector3 = _player.cam_forward.slide(Vector3.UP)
	return ahead.normalized() if ahead.length() > 0.01 else _heading


## Where the stick points. Under water it goes along the view, up and down as well.
func _wish(stick: Vector2, deep: bool) -> Vector3:
	var ahead := _flat_view()
	var side := ahead.cross(Vector3.UP).normalized()
	var camera := get_viewport().get_camera_3d()
	if deep and camera:
		ahead = -camera.global_basis.z
	return (side * stick.x - ahead * stick.y).limit_length(1.0)


func _spend(delta: float, spot: Vector3, surface: float, working: bool) -> void:
	head_under = spot.y + EYES < surface - 0.02
	if sprinting:
		stamina -= SPRINT_COST * delta
	elif working:
		stamina -= SWIM_COST * delta
	elif not head_under:
		stamina += TREAD_GAIN * delta
	stamina = clampf(stamina, 0.0, STAMINA_MOST)
	if stamina <= 0.0:
		winded = true
	elif stamina >= WINDED_UNTIL:
		winded = false
	breath = clampf(breath + (-BREATH_COST if head_under else BREATH_GAIN) * delta, 0.0, BREATH_MOST)


## Shallow enough to stand: hand them back on their own feet, still moving.
func _try_stand(spot: Vector3, down: bool) -> void:
	if down or _depth_at(spot) >= STAND_DEPTH:
		return
	var floor_y := level() - _depth_at(spot)
	if spot.y < floor_y:
		_player.global_position.y += floor_y - spot.y + 0.02
	leave(Vector3(_speed.x, 0, _speed.z))
	waded_out.emit()


# Climbing out

## Swimming at a low deck for a moment, or jumping at it, pulls up onto it.
func _try_climb(delta: float, spot: Vector3, wish: Vector3, rise: bool) -> bool:
	var ahead := Vector3(wish.x, 0, wish.z)
	if ahead.length() < 0.3 or spot.y < level() - FLOAT_AT - 0.6:
		_pushed = 0.0
		return false
	var ledge := find_ledge(spot, ahead.normalized())
	if not ledge.is_finite():
		_pushed = 0.0
		return false
	_pushed += delta
	if _pushed < 0.16 and not rise:
		return false
	climbing = true
	_climb_from = spot
	_climb_to = ledge
	_climb_part = 0.0
	_speed = Vector3.ZERO
	return true


## The top of something fixed and low just ahead, with room to stand on it, or INF.
func find_ledge(spot: Vector3, way: Vector3) -> Vector3:
	var skip: Array[RID] = [_player.get_rid()]
	for reach: float in [0.5, CLIMB_REACH]:
		var over := spot + way * reach
		over.y = level() + CLIMB_HIGH + 0.05
		var hit := Sea.ray(_zone, over, over + Vector3.DOWN * (CLIMB_HIGH + 0.15), skip)
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7 or hit["collider"] is not StaticBody3D or hit["collider"] is AnimatableBody3D:
			continue
		var top := _zone.to_local(hit["position"])
		var stand := Vector3(top.x, top.y, top.z) + way * 0.36
		var person := CapsuleShape3D.new()
		person.radius = 0.3
		person.height = 1.65
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = person
		room.collision_mask = 1
		room.exclude = skip
		for at: Vector3 in [stand, top]:
			room.transform = Transform3D(Basis.IDENTITY, _zone.to_global(at + Vector3.UP * 0.95))
			var under := Sea.ray(_zone, at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.3, skip)
			if not under.is_empty() and get_world_3d().direct_space_state.intersect_shape(room, 1).is_empty():
				return at + Vector3.UP * 0.03
	return Vector3.INF


func _tick_climb(delta: float) -> Vector3:
	_climb_part = minf(_climb_part + delta / CLIMB_TIME, 1.0)
	# Up first, then in over the edge.
	var up := smoothstep(0.0, 0.72, _climb_part)
	var over := smoothstep(0.45, 1.0, _climb_part)
	var at := Vector3(lerpf(_climb_from.x, _climb_to.x, over), lerpf(_climb_from.y, _climb_to.y + 0.05 * (1.0 - over), up), lerpf(_climb_from.z, _climb_to.z, over))
	_player.global_position = _zone.to_global(at)
	_player.velocity = Vector3.ZERO
	_left_at = at
	head_under = false
	var way := Vector3(_climb_to.x - _climb_from.x, 0, _climb_to.z - _climb_from.z)
	if way.length() > 0.05:
		_heading = way.normalized()
	if _climb_part >= 1.0:
		leave()
		_drip(at)
		climbed_out.emit()
	return _heading


# What it looks and sounds like

func _show_clip(clip: String) -> void:
	if is_instance_valid(_player.humanoid):
		show_on(_player.humanoid, clip, get_physics_process_delta_time())


## Puts a body in a swimming pose, at the right height for it, or "" for its own two feet.
static func show_on(body: Node3D, clip: String, delta: float) -> void:
	if clip == "" and body.pose_clip == "" and body.position.y == 0.0:
		return
	body.pose_clip = clip
	var lift := STROKE_LIFT if clip == "Swim_Fwd_Loop" else 0.0
	body.position.y = 0.0 if clip == "" else lerpf(body.position.y, lift, 1.0 - exp(-7.0 * delta))


func splash(at: Vector3, force: float) -> void:
	splashes += 1
	var spot := Vector3(at.x, level() + 0.08, at.z)
	_spray.position = spot
	_spray.initial_velocity_min = 1.4 + 1.6 * force
	_spray.initial_velocity_max = 2.4 + 3.6 * force
	_spray.direction = Vector3.UP
	_spray.restart()
	_spray.emitting = true
	_ripple(at, 1.6 + 2.4 * force)
	WorldStimuli.sound(WorldStimuli.Kind.FOOTSTEP, _zone.to_global(spot), lerpf(8.0, 22.0, force) * WorldStimuli.step_scale(), _player)
	if _splash:
		_splash.position = spot
		_splash.volume_db = lerpf(-14.0, -3.0, force)
		_splash.pitch_scale = randf_range(0.92, 1.08) * lerpf(1.2, 0.9, force)
		_splash.play()


func _make_ripples(delta: float, spot: Vector3, moving: bool) -> void:
	_stroke_wait -= delta * (1.7 if sprinting else (1.0 if moving else 0.55))
	if _stroke_wait > 0.0:
		return
	_stroke_wait = STROKE_EVERY
	strokes += 1
	if head_under:
		return
	_ripple(spot, 2.2 if moving else 1.5)
	if not moving:
		return
	WorldStimuli.footstep(_zone.to_global(spot), not sprinting, false, _player)
	if _stroke:
		_stroke.position = Vector3(spot.x, level(), spot.z)
		_stroke.volume_db = -9.0 if sprinting else -15.0
		_stroke.pitch_scale = randf_range(0.9, 1.12)
		_stroke.play()


func _drip(at: Vector3) -> void:
	if _stroke:
		_stroke.position = at
		_stroke.volume_db = -12.0
		_stroke.play()


func _ripple(at: Vector3, wide: float) -> void:
	var ring := _rings[_next_ring]
	_next_ring = (_next_ring + 1) % _rings.size()
	ring.position = Vector3(at.x, level() + 0.03, at.z)
	ring.scale = Vector3(0.5, 1, 0.5)
	ring.visible = true
	var paint: StandardMaterial3D = ring.material_override
	paint.albedo_color = Color(0.92, 0.99, 1.0, 0.65)
	var grow := ring.create_tween().set_parallel()
	grow.tween_property(ring, "scale", Vector3(wide, 1, wide), 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	grow.tween_property(paint, "albedo_color:a", 0.0, 1.1)
	grow.chain().tween_callback(ring.hide)
