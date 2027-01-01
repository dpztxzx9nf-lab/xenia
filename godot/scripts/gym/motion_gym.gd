extends "res://scripts/play.gd"
## The motion gym: a room to get moving, aiming, shooting and the animations right in. It runs the
## real player, camera, guns and infected on this computer only, with sliders for how they feel.
## Nothing done here counts for the career, and the sliders change nothing outside of this room.
##
## The owner opens it from the lobby. A development build also takes `-- --gym`.

const Feel := preload("res://scripts/gym/feel_values.gd")
const Presets := preload("res://scripts/gym/gym_presets.gd")
const Course := preload("res://scripts/gym/gym_course.gd")
const Dummies := preload("res://scripts/gym/gym_dummies.gd")
const Figures := preload("res://scripts/gym/gym_figures.gd")
const Locks := preload("res://scripts/gym/gym_locks.gd")
const GymPanel := preload("res://scripts/gym/gym_panel.gd")
const Replay := preload("res://scripts/gym/gym_replay.gd")
const Probe := preload("res://scripts/anim_lab_probe.gd")
const PACES: Array[float] = [1.0, 0.5, 0.25, 0.1]
const HIDDEN_BODY := 1 << 19  # LOCAL_AVATAR_OCCLUDED_LAYER of orbit_camera.gd: the game's camera leaves it out.
const HIDDEN_ARMS := 1 << 17  # And these are for the game's camera alone.

const CAR_TRACK := 14  # In the stations. The one after it is the drift area.

var course: Course
var dummies: Dummies
var locks := Locks.new()
var figures := Figures.new()
var panel: GymPanel
var replay: Replay
var pace := 1.0
var foot_drag := -1.0
var _probe := Probe.new()
var _probed: Skeleton3D
var _feet_rested := true
var _on_foot := 0.0
var _reclad: Dictionary[GeometryInstance3D, int] = {}
var _was_flat := false


func _ready() -> void:
	process_priority = 120  # After the body has been posed.
	_was_flat = Boot.flat_world
	Boot.flat_world = true
	Career.practice = true
	Feel.enter()
	Presets.fetch()
	super()
	Joining.close()
	player.manual_respawn = true
	player.enable_field_moves()
	player.equip_weapon("m4")
	player.camera_rig.on_escape = _on_escape
	_count_label.hide()
	replay = Replay.new()
	replay.player = player
	replay.done.connect(stop_replay)
	add_child(replay)
	dummies = Dummies.new()
	dummies.player = player
	add_child(dummies)
	panel = GymPanel.new()
	panel.gym = self
	add_child(panel)
	course.track.park(player)
	locks.setup(self, player)
	locks.position = Course.LOCKS
	locks.rotation.y = PI
	add_child(locks)
	if "--track" in OS.get_cmdline_user_args():
		go_to(CAR_TRACK)


func _exit_tree() -> void:
	super()
	Engine.time_scale = 1.0
	Career.practice = false
	Feel.leave()
	Boot.flat_world = _was_flat


func _make_world() -> void:
	course = Course.new()
	add_child(course)


func _initial_spawn() -> Vector3:
	return Vector3(0, 0.05, 0)


# No map, nobody else and nobody to talk to in here.
func _build_minimap() -> void:
	pass


func _setup_online() -> void:
	player.flat_ground = true


func _build_world_chat() -> void:
	pass


func _set_map_open(_open: bool) -> void:
	set_panel(not panel.open)


# --- Getting about --------------------------------------------------------------------

func go_to(which: int) -> void:
	var station: Array = Course.STATIONS[which]
	var car: Node3D = course.track.car_of(player)
	if which >= CAR_TRACK:
		course.track.line_up(which - CAR_TRACK, car)
		if car:
			set_panel(false)
			return
	elif car:
		car.exit_vehicle(player)
	if is_instance_valid(player.traversal):
		player.let_go(Vector3.ZERO)
	player.movement_tech.reset()
	player.velocity = Vector3.ZERO
	player.global_position = (station[1] as Vector3) + Vector3.UP * 0.05
	player.reset_physics_interpolation()
	var rig: Node3D = player.camera_rig
	rig.yaw = deg_to_rad(station[2])
	player.look_yaw = rig.yaw
	figures.forget()
	set_panel(false)


func set_pace(to: float) -> void:
	pace = to
	Engine.time_scale = to
	panel.light_pace(to)


func set_dummies(mode: String) -> void:
	dummies.set_mode(mode)


## On to the next of what is being compared: the real game, what is not saved yet, and the presets.
func compare_next() -> void:
	var was := Presets.current()
	var now := Presets.step()
	var row := Presets.stops()
	if row.is_empty() or row.size() == 1 and now == was:
		panel.say("Tick more presets to compare" if Presets.only_ticked else "Nothing to compare yet. Move a slider or save a preset")
	else:
		panel.say("%s   %d of %d" % [panel.name_of(now), row.find(now) + 1, row.size()])
	panel.compared()


## Between what was tuned here and the game as everyone has it.
func compare(real: bool) -> void:
	Feel.compare(real)
	panel.say("REAL GAME" if real else "YOUR CHANGES")
	panel.refresh()


func set_panel(on: bool) -> void:
	if replay.open or panel.open == on:
		return
	panel.set_open(on)
	player.overlay_locked = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Boot.gameplay_mouse_mode()
	if not on:
		Feel.save()


func start_replay() -> void:
	if course.track.car_of(player):
		panel.say("Get out of the car first")
		return
	if not replay.start():
		return
	if panel.open:
		panel.set_open(false)
	panel.show_replay(true)
	_show_hud(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func stop_replay() -> void:
	replay.stop()
	panel.show_replay(false)
	_show_hud(true)
	player.overlay_locked = false
	Input.mouse_mode = Boot.gameplay_mouse_mode()


func _show_hud(on: bool) -> void:
	for part: Control in [_hud_left, _hud_right, _crosshair]:
		part.visible = on


func open_court() -> void:
	_go("res://scenes/anim_lab.tscn")


func leave() -> void:
	_go("res://scenes/lobby.tscn")


func _go(scene: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(scene)


func _on_escape() -> bool:
	set_panel(not panel.open)
	return true


# --- Every frame ----------------------------------------------------------------------

func _process(delta: float) -> void:
	super(delta)
	_show_body()
	_measure_feet(delta)


# The second camera sees the body in first person too, where the game itself hides it, and not the
# arms and the gun that hang in front of the game's camera.
func _show_body() -> void:
	var rig: Node3D = player.camera_rig
	# The game's camera puts the body away too while it is close to it, and keeps what to give back.
	var put_away: Dictionary = rig._occluded_mesh_layers
	if panel.side == "Off" or not rig.in_eye_view():
		if not _reclad.is_empty():
			for mesh in _reclad:
				if not is_instance_valid(mesh):
					continue
				if put_away.has(mesh):
					put_away[mesh] = _reclad[mesh]
					mesh.layers = HIDDEN_BODY
				else:
					mesh.layers = _reclad[mesh]
			_reclad.clear()
			rig.camera.cull_mask &= ~HIDDEN_ARMS
			rig._update_player_visibility()
		return
	player.humanoid.visible = true
	rig.camera.cull_mask |= HIDDEN_ARMS
	for row: Array in [[player.humanoid, HIDDEN_BODY], [rig._view_preview, HIDDEN_ARMS]]:
		for each: Node in row[0].find_children("*", "GeometryInstance3D", true, false):
			var mesh := each as GeometryInstance3D
			if not _reclad.has(mesh):
				_reclad[mesh] = put_away.get(mesh, mesh.layers)
			mesh.layers = row[1]


func _measure_feet(delta: float) -> void:
	var rig: Skeleton3D = player.humanoid._dst
	if rig != _probed:
		_probed = rig
		_probe.watch(rig)
	# It takes the ground for level and at nought, so it only looks while that is so.
	if player.is_on_floor() and player.global_position.y < 0.03 and figures.state in ["Walking", "Sprinting", "Tactical sprint", "Crouched"]:
		# The body is still getting up out of the slide or the landing.
		_on_foot += delta
		if _on_foot < 0.4:
			return
		if _feet_rested:
			# A step that began in a slide or in the air is not one to judge.
			_feet_rested = false
			var kept := _probe.slides.duplicate()
			_probe.restart()
			_probe.slides = kept
		_probe.sample(player.humanoid.get_parent(), delta)
		if _probe.slides.size() > 12:
			_probe.slides = _probe.slides.slice(-12)
		foot_drag = _probe.average_slide() if not _probe.slides.is_empty() else -1.0
	else:
		_feet_rested = true
		_on_foot = 0.0


func _physics_process(delta: float) -> void:
	figures.note(player, delta)
	course.ladder.try_walk_up(player)
	course.track.look_after()
	# Nobody dies in here or runs out of rounds. A rocket at one's own feet can still get that far.
	if player.dying:
		player.revive(player.max_health)
	player.health = maxf(player.health, player.max_health * 0.35)
	if player.hurt_flash <= 0.0:
		player.health = minf(player.health + 25.0 * delta, player.max_health)
	var bag: Dictionary = player._ammo.get(player.weapon, {})
	if bag.has("reserve"):
		bag["reserve"] = maxi(int(bag["reserve"]), int(Weapons.spec(player.weapon).get("reserve", 0)))
	if player.global_position.y < -8.0:
		go_to(0)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and panel.typing():
		return  # It is for the name.
	super(event)
	if event is InputEventKey and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed and _press(event.physical_keycode):
		get_viewport().set_input_as_handled()
	elif not panel.open and not replay.open and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_LEFT_SHOULDER and course.track.car_of(player):
		compare_next()  # A driver has no other use for it.
		get_viewport().set_input_as_handled()
	elif panel.open and event.is_action_pressed("ui_cancel"):
		set_panel(false)
		get_viewport().set_input_as_handled()
	elif not panel.open and event.is_action_pressed("interact"):
		var near: Node3D = course.ladder if course.ladder.gap_to(player) < course.zipline.gap_to(player) else course.zipline
		if player.traversal == null and near.attach(player):
			get_viewport().set_input_as_handled()


func _press(key: Key) -> bool:
	match key:
		KEY_TAB:
			set_panel(not panel.open)
		KEY_B:
			start_replay()
		KEY_N:
			set_pace(PACES[(PACES.find(pace) + 1) % PACES.size()])
		KEY_G:
			panel.next_side()
		KEY_X:
			compare_next()
		KEY_H:
			if course.track.car_of(player):
				return false  # The horn.
			go_to(0)
		KEY_R:
			if course.track.car_of(player) == null:
				return false
			course.track.set_right(course.track.car_of(player))
		_:
			return false
	return true
