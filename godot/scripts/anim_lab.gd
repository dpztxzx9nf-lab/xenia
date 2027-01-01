extends Node3D
## The Measure Court: a developer scene that plays the real player and zombie bodies over a
## calibrated floor and measures what their feet, hips and hands do. The motion gym has a button for
## it, and Escape or B on a controller goes there.
##   godot --path godot -- --anim-lab

const Human := preload("res://scripts/mockup_human.gd")
const ZombieHuman := preload("res://scripts/zombie_human.gd")
const Crew := preload("res://scripts/zombie_crew.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Player := preload("res://scripts/player.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
const Probe := preload("res://scripts/anim_lab_probe.gd")
const Hud := preload("res://scripts/anim_lab_hud.gd")

const LIME := Color("A6FF2E")
const CYAN := Color("2EE6FF")
const DRIFT := Color("FF8A1F")

const FRAME := 1.0 / 60.0
const SPEEDS: Array[float] = [1.0, 0.5, 0.25]
const HISTORY := 600  # Frames that can be stepped back through.
const PRINTS := 100
const DRIFT_SHOWN := 0.01  # Meters of drag before a print gets its bar.
const WRAP := 12.0  # The court moves by this much under an actor that walks this far.

const PLAYER_STATES: Array[String] = ["Idle", "Walk", "Strafe", "Sprint", "Crouch", "Jump/Land", "ADS", "Hold/Recoil",
	"Slide", "Dive/Prone", "Vault/Mantle", "Turn-in-Place", "Reload/Equip"]
const MOVE_STATES: Array[String] = ["Slide", "Dive/Prone", "Vault/Mantle", "Turn-in-Place", "Reload/Equip"]
const SLIDE_CYCLE := 3.0
const DIVE_CYCLE := 3.6
const VAULT_CYCLE := 3.2
const LEDGE_AHEAD := 2.4  # Metres ahead of where a vault starts.
const LEDGE_HEIGHT := 0.95  # Waist high.
const LEDGE_DEEP := 0.42
const TURN_SWEEP := 1.25  # Radians either way.
const RELOAD_CYCLE := 2.4
const SWAP_EVERY := 4.8
const ZOMBIE_STATES: Array[String] = ["Walk", "Run", "Crawler", "Armored", "Lurker", "Lunge"]
const WAYS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const WAY_TIME := 1.6
const WEAPONS: Array[String] = ["m4", "ak", "mpx", "mossberg", "rpg", "glock", ""]
# How fast each zombie comes in the open world.
const WALKER_PACE := 2.3
const RUNNER_PACE := 4.9
const JUMP_EVERY := 1.5
const LUNGE_EVERY := 1.9
const LURK := 1.6  # Seconds a lurker lies still before it gets up.

# yaw, pitch, distance, height looked at. Yaw 0 looks from behind.
const VIEWS := {
	1: ["REAR 3/4", -40.0, 20.0, 5.2, 0.85],
	2: ["SIDE", 90.0, 5.0, 3.7, 0.92],
	3: ["FEET", 68.0, 7.0, 1.75, 0.22],
	4: ["GRIP", 152.0, 4.0, 1.65, 1.30],
}

var zombies := false
var state := "Idle"
var way := 0
var way_cycles := true
var weapon := "m4"
var pace := 1.0
var paused := false
## Another zombie state on the body that is already here, to see one blend into the other.
var same_body := false

var actor: Node3D
var body: Node3D
var probe := Probe.new()
var frame := 0
var shown := 0  # The frame on screen. Behind `frame` after stepping back.
var state_time := 0.0
var grip := Vector2(-1.0, -1.0)  # Meters from each hand to its place on the gun. Below zero: not held.

var _velocity := Vector3.ZERO
var _phase := 0.0
var _shot_wait := 0.0
var _swing_in := -1.0
var _pistol_miss := -1.0
var _history: Array[Dictionary] = []
var _prints: Array[Dictionary] = []
var _open_print := {"l": -1, "r": -1}
var _print_count := 0
var _print_mesh: MultiMeshInstance3D
var _drift_mesh: MultiMeshInstance3D
var _marks := {}
var _hud: Hud
var _camera: Camera3D
var _yaw := 0.0
var _pitch := 0.0
var _distance := 1.0
var _look_height := 0.0


func _ready() -> void:
	Boot.flat_world = true
	_build_court()
	_build_ledge()
	_build_marks()
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.near = 0.05
	add_child(_camera)
	_camera.make_current()
	_hud = Hud.new()
	_hud.lab = self
	add_child(_hud)
	choose(false, "Walk")
	use_view(1)


func _exit_tree() -> void:
	Boot.flat_world = false


func _process(delta: float) -> void:
	if not paused:
		# In slow motion the poses are still new every frame, just closer together.
		advance(minf(delta, 1.0 / 30.0) * pace)
	_aim_camera()
	_hud.refresh()


# --- Playback -------------------------------------------------------------------------

## Go on by this many seconds. Recorded frames are shown again before new ones are made.
func advance(delta: float) -> void:
	if shown < frame:
		_show_frame(shown + 1)
		return
	_simulate(delta)
	_record()
	_draw_prints()
	_draw_marks()


## One frame of a sixtieth of a second, forwards or back.
func step(direction: int) -> void:
	paused = true
	if direction > 0:
		advance(FRAME)
	elif shown > frame - _history.size() + 1:
		_show_frame(shown - 1)


func toggle_pause() -> void:
	paused = not paused


func cycle_pace() -> void:
	pace = SPEEDS[(SPEEDS.find(pace) + 1) % SPEEDS.size()]


func _record() -> void:
	frame += 1
	shown = frame
	var skeleton: Skeleton3D = body._dst
	var turns: Array[Quaternion] = []
	var places := PackedVector3Array()
	for bone in skeleton.get_bone_count():
		turns.append(skeleton.get_bone_pose_rotation(bone))
		places.append(skeleton.get_bone_pose_position(bone))
	var gun: Node3D = body.get("_rifle")
	_history.append({
		"actor": actor.transform, "body": body.transform, "rig": skeleton.transform, "turns": turns, "places": places,
		"gun": gun.global_transform if gun and gun.get_parent() == body else null, "data": _figures(),
	})
	if _history.size() > HISTORY:
		_history.pop_front()


func _show_frame(number: int) -> void:
	shown = clampi(number, frame - _history.size() + 1, frame)
	var past: Dictionary = _history[_history.size() - 1 - (frame - shown)]
	actor.transform = past["actor"]
	body.transform = past["body"]
	var skeleton: Skeleton3D = body._dst
	skeleton.transform = past["rig"]
	for bone in skeleton.get_bone_count():
		skeleton.set_bone_pose_rotation(bone, past["turns"][bone])
		skeleton.set_bone_pose_position(bone, past["places"][bone])
	if past["gun"] != null:
		body._rifle.global_transform = past["gun"]
	_draw_prints()
	_draw_marks()


## The figures of the frame on screen.
func telemetry() -> Dictionary:
	if _history.is_empty():
		return {}
	return _history[_history.size() - 1 - (frame - shown)]["data"]


func _figures() -> Dictionary:
	var made := {
		"clip": "Hand over hand" if probe.on_hands else body._clip, "cycle": _cycle(), "speed": probe.speed, "turn": probe.turn_rate, "hip": probe.hip, "pop": probe.hip_pop,
		"snap": probe.snap, "blend": _blend_figures(), "grip": grip, "time": state_time, "hands": probe.on_hands,
		"average": probe.average_slide(), "worst": probe.worst_slide(), "way": way,
	}
	for side: String in probe.limbs:
		var limb: Probe.Limb = probe.limbs[side]
		made[side] = {"clear": limb.clear, "planted": limb.planted, "slide": limb.slide, "reach": limb.reach, "at": limb.points[0], "toe": limb.points[-1]}
	return made


func _cycle() -> float:
	if probe.on_hands:
		return fposmod(body._crawl_phase / TAU, 1.0)
	var player: Variant = body._anim  # A player's AnimationPlayer, or the clips of an infected.
	return player.current_animation_position / maxf(player.current_animation_length, 0.01) if player.is_playing() else 0.0


# How long the present blend takes and how far it has come.
func _blend_figures() -> Vector2:
	if not zombies:
		return Vector2(body._blend_time * 1000.0, body._blend)
	var length: float = body.get("BLEND_TIME") if body.get("BLEND_TIME") != null else 0.12
	return Vector2(length * 1000.0, clampf(state_time / length, 0.0, 1.0))


# --- The actor ------------------------------------------------------------------------

func states() -> Array[String]:
	return ZOMBIE_STATES if zombies else PLAYER_STATES


func choose(as_zombie: bool, name_of_state: String) -> void:
	var new_body := actor == null or as_zombie != zombies or (as_zombie and not same_body)
	if shown != frame:
		_show_frame(frame)
	zombies = as_zombie
	state = name_of_state
	state_time = 0.0
	_phase = 0.0
	_shot_wait = 0.4
	if new_body:
		_make_actor()
	if _ledge:
		_ledge.visible = not zombies and state == "Vault/Mantle"
	if actor and not zombies:
		actor.rotation = Vector3.ZERO
		if state in MOVE_STATES:
			actor.position = Vector3(0.0, 0.0, 1.2 if state == "Vault/Mantle" else 0.0)
			_velocity = Vector3.ZERO
		if body.has_method("set_move_tech_pose"):
			body.set_move_tech_pose("", 0.0)
			body.set_move_tech_phase(0.5)
	if zombies:
		_dress_zombie()
	probe.on_hands = zombies and state == "Crawler"
	probe.restart()
	clear_prints()


func cycle_state(by: int) -> void:
	var all := states()
	choose(zombies, all[posmod(all.find(state) + by, all.size())])


func choose_way(which: int) -> void:
	way_cycles = false
	way = posmod(which, WAYS.size())
	if state != "Strafe" or zombies:
		choose(false, "Strafe")
	probe.restart()
	clear_prints()


func cycle_weapon() -> void:
	weapon = WEAPONS[(WEAPONS.find(weapon) + 1) % WEAPONS.size()]
	if not zombies:
		_arm()


func _make_actor() -> void:
	if actor:
		actor.queue_free()
	actor = Node3D.new()
	add_child(actor)
	_velocity = Vector3.ZERO
	_swing_in = -1.0
	_history.clear()
	frame = 0
	shown = 0
	body = Node3D.new()
	body.set_script(ZombieHuman if zombies else Human)
	actor.add_child(body)
	if zombies:
		var kind: int = {"Run": 1, "Lunge": 1}.get(state, 0)
		var sort: int = {"Crawler": Zombie.Variants.CRAWLER, "Armored": Zombie.Variants.ARMORED, "Lurker": Zombie.Variants.LURKER}.get(state, 0)
		# The number decides the person and the clothes, as it does in the game.
		var number: int = {"Run": 4, "Crawler": 9, "Armored": 12, "Lurker": 6, "Lunge": 5}.get(state, 3)
		body.setup(Zombie.look_for(kind, number, sort), number, false, kind)
		if state == "Armored":
			body.wear(Gear.outfit_for(number))
	else:
		body.setup(Boot.player_female, false, Boot.player_skin, Boot.player_tint)
		_arm()
		_hold(body._hold_anim)
		_hold(body._anim)
	# The court poses it, so that it can stop, slow down and step.
	body.set_process(false)
	probe.watch(body._dst)


func _dress_zombie() -> void:
	body.crawling = state == "Crawler"
	body.wound_legs(1.0 if state == "Crawler" else 0.0)
	body.lying = state == "Lurker"
	if state_time == 0.0 and not same_body:
		body.settle()


func _hold(player: AnimationPlayer) -> void:
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func _arm() -> void:
	body.set_weapon(weapon)
	_pistol_miss = -1.0
	grip = Vector2(-1.0, -1.0)


func _simulate(delta: float) -> void:
	state_time += delta
	var before := _phase
	_phase += delta
	if zombies:
		_drive_zombie(delta, before)
	else:
		_drive_player(delta, before)
	actor.position += _velocity * delta
	actor.position.y = maxf(actor.position.y, 0.0)
	_wrap()
	if not zombies:
		body._anim.advance(delta)
		body._hold_anim.advance(delta)
	body._process(delta)
	if zombies:
		Crew.now()
	if not zombies:
		_measure_grip()
	probe.sample(actor, delta)
	_stamp()


# The same calls, speeds and acceleration as player.gd.
func _drive_player(delta: float, before: float) -> void:
	if state in MOVE_STATES:
		_drive_move_state(delta)
		return
	var forward := 0.0 if state in ["Idle", "Hold/Recoil"] else 1.0
	var wish := Vector3(0.0, 0.0, -forward)
	if state == "Strafe":
		if way_cycles and floorf(before / WAY_TIME) != floorf(_phase / WAY_TIME):
			way = (way + 1) % WAYS.size()
		wish = Vector3.FORWARD.rotated(Vector3.UP, -way * PI / 4.0)
	var crouching := state == "Crouch"
	var sprinting := state == "Sprint"
	var raising := state in ["ADS", "Hold/Recoil"] and weapon != ""
	var speed := Player.CROUCH_SPEED if crouching else (Player.SPRINT_SPEED if sprinting else Player.WALK_SPEED)
	var grounded := actor.position.y <= 0.001
	var flat := Vector3(_velocity.x, 0.0, _velocity.z).move_toward(wish * speed, (Player.ACCEL if grounded else Player.AIR_ACCEL) * delta)
	var rise := 0.0 if grounded else _velocity.y - Player.GRAVITY * delta
	if state == "Jump/Land" and grounded and floorf(before / JUMP_EVERY) != floorf(_phase / JUMP_EVERY):
		rise = Player.JUMP_VELOCITY
		grounded = false
	_velocity = flat + Vector3.UP * rise
	if state == "Hold/Recoil" and weapon != "":
		_shot_wait -= delta
		if _shot_wait <= 0.0:
			_shot_wait = maxf(Weapons.cycle_time(weapon), 0.1)
			body.fire()
			body.kick(float(Weapons.DEFS[weapon].get("kick", 0.1)))
	body.set_sprint_style(false, raising)
	body.set_player_stance(crouching, flat, weapon != "" and grounded and (not sprinting or raising))
	body.set_weapon_pose(-1.0, 0.0)
	body.animate(delta, flat.length(), sprinting, grounded, crouching, weapon != "")


# The new Measure Court states: each one loops the real player calls through a tactical move.
func _drive_move_state(delta: float) -> void:
	var kind := ""
	var weight := 0.0
	var phase := 0.5
	var crouching := false
	var sprinting := false
	var grounded := true
	var raising := false
	var reload := -1.0
	var wish_speed := 0.0
	var moving := true
	match state:
		"Slide":
			var t := fposmod(state_time, SLIDE_CYCLE)
			if t < 0.7:
				sprinting = true
				wish_speed = Player.SPRINT_SPEED
			elif t < 1.65:
				kind = "slide"
				var into := (t - 0.7) / 0.08
				weight = clampf(into, 0.0, 1.0)
				crouching = true
				wish_speed = lerpf(Player.SPRINT_SPEED * 1.15, 2.4, (t - 0.7) / 0.95)
			elif t < 2.25:
				kind = "slide"
				weight = clampf(1.0 - (t - 1.65) / 0.25, 0.0, 1.0)
				crouching = t < 1.95
				wish_speed = Player.WALK_SPEED
			else:
				wish_speed = Player.WALK_SPEED
		"Dive/Prone":
			var t := fposmod(state_time, DIVE_CYCLE)
			if t < 0.6:
				sprinting = true
				wish_speed = Player.SPRINT_SPEED
			elif t < 1.15:
				# Forward launch: the body flies level, then drops onto the belly.
				var fly := (t - 0.6) / 0.55
				kind = "dive"
				weight = clampf(fly / 0.25, 0.0, 1.0)
				phase = fly
				grounded = false
				wish_speed = Player.SPRINT_SPEED
				actor.position.y = 0.55 * sin(fly * PI) * 0.9
			elif t < 2.3:
				kind = "prone"
				weight = 1.0
				wish_speed = lerpf(Player.SPRINT_SPEED, 0.0, clampf((t - 1.15) / 0.45, 0.0, 1.0))
				actor.position.y = 0.0
			elif t < 2.75:
				kind = "prone"
				weight = 1.0 - (t - 2.3) / 0.45
				wish_speed = Player.WALK_SPEED * 0.5
			else:
				wish_speed = Player.WALK_SPEED
		"Vault/Mantle":
			var t := fposmod(state_time, VAULT_CYCLE)
			var start_z := 1.2
			var face := -LEDGE_AHEAD + LEDGE_DEEP * 0.5
			if t < 0.05:
				actor.position.z = start_z
			if t < 0.75:
				sprinting = true
				wish_speed = Player.SPRINT_SPEED
			elif t < 1.35:
				var over := (t - 0.75) / 0.6
				kind = "vault" if fposmod(state_time, VAULT_CYCLE * 2.0) < VAULT_CYCLE else "mantle"
				weight = 1.0
				phase = over
				grounded = false
				moving = false
				_velocity = Vector3.ZERO
				# Even travel across, feet up over the top and down past the far side.
				var from_z := face + 0.75
				var to_z := face - LEDGE_DEEP - 0.75
				actor.position.z = lerpf(from_z, to_z, over)
				var lift := LEDGE_HEIGHT + 0.08 - 0.55
				actor.position.y = maxf(lift, 0.0) * sin(over * PI) + 0.0
				if kind == "mantle":
					actor.position.y = maxf(lift + 0.25, 0.0) * sin(over * PI)
			elif t < 2.4:
				wish_speed = Player.SPRINT_SPEED * 0.8
				sprinting = true
				actor.position.y = 0.0
			else:
				moving = false
				_velocity = Vector3.ZERO
				actor.position.z = start_z
				actor.position.y = 0.0
		"Turn-in-Place":
			moving = false
			_velocity = Vector3.ZERO
			actor.rotation.y = sin(state_time * 1.6) * TURN_SWEEP
		"Reload/Equip":
			moving = false
			_velocity = Vector3.ZERO
			var swap := int(floorf(state_time / SWAP_EVERY))
			var guns: Array[String] = ["m4", "ak", "mpx", "mossberg", "glock"]
			var want: String = guns[swap % guns.size()]
			if weapon != "" and String(body.get("_weapon")) != want:
				body.set_weapon(want)
			var t := fposmod(state_time, RELOAD_CYCLE)
			if t > 0.5 and t < 2.1:
				reload = (t - 0.5) / 1.6
			raising = true
	if moving:
		var flat := Vector3(_velocity.x, 0.0, _velocity.z).move_toward(Vector3(0.0, 0.0, -wish_speed), Player.ACCEL * delta)
		_velocity = flat
	if state != "Dive/Prone" and state != "Vault/Mantle":
		actor.position.y = 0.0
	var flat_speed := Vector3(_velocity.x, 0.0, _velocity.z).length()
	body.set_sprint_style(false, raising)
	body.set_player_stance(crouching, Vector3(_velocity.x, 0.0, _velocity.z), weapon != "" and grounded and (not sprinting or raising))
	body.set_weapon_pose(reload, 0.0)
	body.animate(delta, flat_speed, sprinting, grounded, crouching, weapon != "")
	body.set_move_tech_phase(phase)
	body.set_move_tech_pose(kind, weight)


# The same calls, speeds and timing as zombie.gd.
func _drive_zombie(delta: float, before: float) -> void:
	var runs: bool = body.gait == ZombieHuman.Gait.RUNNER
	var speed := RUNNER_PACE if state in ["Run", "Lunge"] else WALKER_PACE
	var hurry := Zombie.ACCEL
	if state == "Crawler":
		speed = Zombie.CRAWL_SPEED
	elif state == "Lurker":
		body.lying = _phase < LURK
		speed = 0.0 if _phase < LURK + body.rise_time() else WALKER_PACE
	elif state == "Lunge":
		if floorf(before / LUNGE_EVERY) != floorf(_phase / LUNGE_EVERY):
			body.attack()
			_swing_in = float(ZombieHuman.ATTACK_LANDS[body.gait])
		if _swing_in >= 0.0:
			var leaping := _swing_in < Zombie.LUNGE_STARTS
			speed = Zombie.LUNGE_SPEED if leaping else speed * 0.35
			hurry *= 4.0 if leaping else 1.0
			_swing_in -= delta
	_velocity = _velocity.move_toward(Vector3.FORWARD * speed, hurry * delta)
	var now := _velocity.length()
	body.animate(delta, now, runs or now > 4.2, true)


# Bring the actor back by whole meters, with its footprints, so the lane never ends.
func _wrap() -> void:
	var by := Vector3.ZERO
	for axis in [0, 2]:
		if absf(actor.position[axis]) > WRAP:
			by[axis] = -signf(actor.position[axis]) * WRAP
	if by == Vector3.ZERO:
		return
	actor.position += by
	probe.shift(by)
	for made in _prints:
		made["at"] += by
		made["from"] += by
	for past in _history:
		past["actor"] = Transform3D((past["actor"] as Transform3D).basis, (past["actor"] as Transform3D).origin + by)
		if past["gun"] != null:
			past["gun"] = Transform3D((past["gun"] as Transform3D).basis, (past["gun"] as Transform3D).origin + by)
		for side: String in ["l", "r"]:
			past["data"][side]["at"] += by
			past["data"][side]["toe"] += by


# --- Hands on the gun -----------------------------------------------------------------

# From each wrist to where it belongs on the gun, worked out here from the gun's own points.
func _measure_grip() -> void:
	grip = Vector2(-1.0, -1.0)
	if weapon == "" or body._rifle == null or not body._rifle.visible:
		return
	# Mid-swap the body still holds the old weapon for a moment.
	if String(body.get("_weapon")) != weapon:
		return
	if body.is_pistol():
		# This gun is fixed to the right hand. The solver moves the left one after this frame.
		var solver: SkeletonModifier3D = body._l_ik
		if solver and not solver.modification_processed.is_connected(_read_support_hand):
			solver.modification_processed.connect(_read_support_hand)
		var palm: Transform3D = body._bone_xf_world("hand_r")
		var held: Vector3 = palm.basis.orthonormalized() * (Human.PISTOL_GRIP_R[weapon] as Vector3)
		grip = Vector2(held.distance_to(palm.basis * (body._rifle.position as Vector3)), _pistol_miss)
		return
	if not Human.LONG_GUNS.has(weapon):
		return
	var points: Array = Human.LONG_GUNS[weapon]
	var size: float = Human.WEAPON_SCALE.get(weapon, 1.0)
	var gun: Transform3D = body._rifle.global_transform
	var right: Vector3 = _flat(points[1]) + Human.GRIP_TO_WRIST / size
	var left: Vector3 = _flat(points[2]) + body._rifle.pump_offset() + Vector3(0.0, 0.0, Human.SUPPORT_SIDE / size)
	if weapon == "rpg" or body._rifle.has_meta("grip_hold"):
		var front: Vector3 = body._rifle.get_meta("grip_hold", _flat(points[2]))
		left = front + Vector3(Human.GRIP_TO_WRIST.x, Human.GRIP_TO_WRIST.y, -Human.GRIP_TO_WRIST.z) / size
	elif body._rifle.has_meta("grip_rest"):
		left = (body._rifle.get_meta("grip_rest") as Vector3) + (Human.CRADLE_TO_WRIST + Vector3(0.0, 0.0, Human.SUPPORT_SIDE)) / size
	grip = Vector2((gun * right).distance_to(probe.bone_at("hand_r")), (gun * left).distance_to(probe.bone_at("hand_l")))


func _flat(point: Vector2) -> Vector3:
	return Vector3(point.x, point.y, 0.0)


func _read_support_hand() -> void:
	_pistol_miss = probe.bone_at("hand_l").distance_to(body._l_target.global_position)


# --- Footprints -----------------------------------------------------------------------

func clear_prints() -> void:
	_prints.clear()
	_open_print = {"l": -1, "r": -1}
	_draw_prints()


func _stamp() -> void:
	for side: String in probe.limbs:
		var limb: Probe.Limb = probe.limbs[side]
		if limb.landed or (limb.planted and int(_open_print[side]) < 0):
			_print_count += 1
			_open_print[side] = _print_count
			_prints.append({"id": _print_count, "frame": frame + 1, "left": side == "l", "at": limb.at, "from": limb.at, "yaw": limb.yaw, "hand": probe.on_hands})
			if _prints.size() > PRINTS:
				_prints.pop_front()
		elif limb.planted:
			for made in _prints:
				if made["id"] == _open_print[side]:
					made["from"] = limb.from
					made["at"] = limb.at
		else:
			_open_print[side] = -1


func _draw_prints() -> void:
	var feet := _print_mesh.multimesh
	var bars := _drift_mesh.multimesh
	var n := 0
	var d := 0
	for made in _prints:
		if int(made["frame"]) > shown:
			continue
		var at: Vector3 = made["from"]
		var tint: Color = LIME if made["left"] else CYAN
		var turn := Basis(Vector3.UP, float(made["yaw"]))
		if made["hand"]:
			turn = turn.scaled_local(Vector3(1.0, 1.0, 0.55))
		feet.set_instance_transform(n, Transform3D(turn, Vector3(at.x, 0.004, at.z)))
		feet.set_instance_color(n, tint)
		n += 1
		var drag: Vector3 = (made["at"] as Vector3) - at
		drag.y = 0.0
		if drag.length() < DRIFT_SHOWN:
			continue
		# A bar as long as the foot was dragged, pointing the way it went.
		var along := Basis(drag.normalized().cross(Vector3.UP), Vector3.UP, -drag.normalized())
		bars.set_instance_transform(d, Transform3D(along.scaled_local(Vector3(1.0, 1.0, drag.length())), Vector3(at.x, 0.008, at.z) + drag * 0.5))
		bars.set_instance_color(d, DRIFT)
		d += 1
	feet.visible_instance_count = n
	bars.visible_instance_count = d


func _draw_marks() -> void:
	var data := telemetry()
	for side: String in ["l", "r"]:
		var limb: Dictionary = data[side]
		var ball: MeshInstance3D = _marks[side][0]
		var ring: MeshInstance3D = _marks[side][1]
		ball.position = limb["at"]
		ring.position = Vector3(limb["toe"].x, 0.012, limb["toe"].z)
		# The ring closes on the toe as it comes down, and is full while it bears weight.
		var down: bool = limb["planted"]
		ring.scale = Vector3.ONE * (1.0 if down else 1.0 + clampf(float(limb["clear"]) * 4.0, 0.0, 1.2))
		ring.transparency = 0.0 if down else 0.65


# --- Building -------------------------------------------------------------------------

func _build_court() -> void:
	var sky := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("14171B")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("C9D4E4")
	air.ambient_light_energy = 0.75
	air.fog_enabled = true
	air.fog_light_color = Color("14171B")
	air.fog_mode = Environment.FOG_MODE_DEPTH
	air.fog_depth_begin = 14.0
	air.fog_depth_end = 42.0
	sky.environment = air
	add_child(sky)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 16.0
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24.0, -140.0, 0.0)
	fill.light_color = Color("BFD4FF")
	fill.light_energy = 0.45
	add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100.0, 100.0)
	floor_mesh.mesh = plane
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/measure_court.gdshader")
	floor_mesh.material_override = paint
	add_child(floor_mesh)
	for meter in range(-24, 25):
		_tick(Vector3(0.06, 0.006, meter), "%d m" % -meter, Color("8FB4FF"))
		if meter != 0:
			_tick(Vector3(meter + 0.06, 0.006, 0.0), "%d m" % meter, Color("FF9C92"))


## Waist-high hurdle on the court, shown only while the Vault/Mantle state plays.
var _ledge: Node3D


func _build_ledge() -> void:
	_ledge = Node3D.new()
	_ledge.name = "VaultLedge"
	var block := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.8, LEDGE_HEIGHT, LEDGE_DEEP)
	block.mesh = box
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("8C7A5B")
	paint.roughness = 0.9
	block.material_override = paint
	block.position = Vector3(0.0, LEDGE_HEIGHT * 0.5, 0.0)
	_ledge.add_child(block)
	var lip := MeshInstance3D.new()
	var top := BoxMesh.new()
	top.size = Vector3(1.84, 0.04, LEDGE_DEEP + 0.04)
	lip.mesh = top
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color("C9B58C")
	lip.material_override = edge
	lip.position = Vector3(0.0, LEDGE_HEIGHT - 0.02, 0.0)
	_ledge.add_child(lip)
	_ledge.position = Vector3(0.0, 0.0, -LEDGE_AHEAD)
	_ledge.visible = false
	add_child(_ledge)


func _tick(at: Vector3, words: String, tint: Color) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 40
	label.pixel_size = 0.0028
	label.modulate = tint
	label.outline_size = 0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.rotation.x = -PI * 0.5
	label.position = at
	add_child(label)


func _build_marks() -> void:
	_print_mesh = _many(_sole_mesh(), PRINTS)
	var bar := BoxMesh.new()
	bar.size = Vector3(0.022, 0.004, 1.0)
	_drift_mesh = _many(bar, PRINTS)
	for side: String in ["l", "r"]:
		var paint := Boot.unshaded(LIME if side == "l" else CYAN)
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var ball := MeshInstance3D.new()
		var round_mesh := SphereMesh.new()
		round_mesh.radius = 0.028
		round_mesh.height = 0.056
		ball.mesh = round_mesh
		var on_top := paint.duplicate() as StandardMaterial3D
		on_top.no_depth_test = true
		on_top.albedo_color.a = 0.85
		ball.material_override = on_top
		add_child(ball)
		var ring := MeshInstance3D.new()
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.105
		hoop.outer_radius = 0.120
		ring.mesh = hoop
		ring.material_override = paint
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_marks[side] = [ball, ring]


func _many(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var made := MultiMeshInstance3D.new()
	made.multimesh = MultiMesh.new()
	made.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	made.multimesh.use_colors = true
	made.multimesh.mesh = mesh
	made.multimesh.instance_count = count
	made.multimesh.visible_instance_count = 0
	var paint := Boot.unshaded(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	made.material_override = paint
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made)
	return made


# A flat shoe sole around the point that touched down, with a gap in front of the heel.
func _sole_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[Vector2(0.0, -0.10), Vector2(0.052, 0.090)], [Vector2(0.0, 0.055), Vector2(0.040, 0.048)]]:
		var middle: Vector2 = part[0]
		var size: Vector2 = part[1]
		for i in 20:
			var points: Array[Vector2] = [middle, middle + Vector2.from_angle(TAU * i / 20.0) * size, middle + Vector2.from_angle(TAU * (i + 1) / 20.0) * size]
			for point in points:
				tool.set_normal(Vector3.UP)
				tool.set_color(Color.WHITE)
				tool.add_vertex(Vector3(point.x, 0.0, point.y))
	return tool.commit()


# --- Camera and keys ------------------------------------------------------------------

func use_view(which: int) -> void:
	var view: Array = VIEWS[which]
	_yaw = view[1]
	_pitch = view[2]
	_distance = view[3]
	_look_height = view[4]


func _aim_camera() -> void:
	var height := _look_height
	if zombies and state == "Crawler":
		height = minf(height, 0.35)
	var middle := Vector3(actor.position.x, height + actor.position.y * 0.7, actor.position.z)
	var turn := Basis(Vector3.UP, deg_to_rad(_yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-_pitch))
	var at := middle + turn * Vector3(0.0, 0.0, _distance)
	at.y = maxf(at.y, 0.06)
	_camera.position = at
	_camera.look_at(middle)


# Everywhere else F10 opens the settings, so take it before they see it.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_F10:
		if event.pressed and not event.echo:
			cycle_pace()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		_yaw -= event.relative.x * 0.35
		_pitch = clampf(_pitch + event.relative.y * 0.30, -4.0, 88.0)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(_distance * 0.9, 0.6)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(_distance * 1.1, 16.0)
	elif event.is_action_pressed("pad_back"):
		_leave()
	elif event is InputEventKey and event.pressed:
		_press(event)


func _leave() -> void:
	get_tree().change_scene_to_file("res://scenes/motion_gym.tscn")


func _press(event: InputEventKey) -> void:
	# Only stepping repeats while a key is held.
	match event.keycode:
		KEY_PAGEUP:
			step(-1)
			return
		KEY_PAGEDOWN:
			step(1)
			return
	if event.echo:
		return
	var number := event.physical_keycode - KEY_1
	if number >= 0 and number < 8:
		if event.shift_pressed:
			if number < states().size():
				choose(zombies, states()[number])
		elif number < 4:
			use_view(number + 1)
		return
	match event.keycode:
		KEY_ESCAPE:
			_leave()
		KEY_SPACE, KEY_INSERT:
			toggle_pause()
		KEY_BRACKETLEFT:
			cycle_state(-1)
		KEY_BRACKETRIGHT:
			cycle_state(1)
		KEY_TAB:
			choose(not zombies, "Walk")
		KEY_COMMA:
			choose_way(way - 1)
		KEY_PERIOD:
			choose_way(way + 1)
		KEY_G:
			cycle_weapon()
		KEY_B:
			same_body = not same_body
		KEY_C:
			clear_prints()
