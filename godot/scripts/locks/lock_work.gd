extends Node3D
## A player at a lock. A tap of the key goes at it with a pick, and holding the key forces it, which
## everything near hears. The world goes on all the while: walking off, a bite or the key again ends
## it, and the pins that were set stay set for a little.
##
##   lock_cylinder.gd  the lock itself
##   lock_view.gd      what is seen of it on the screen
##   lock_pose.gd      the hands and the tools
##
## Whatever can be locked has title(), and as its lock something with grade(), face() and force_time().
## Picks are an item in the field pack. How good somebody is at it is feel(), from 0 to 1.

## A lock was opened with a pick. Nothing else says so, since nothing else teaches anything.
signal picked(grade: int, at: Vector3)

const Cylinder := preload("res://scripts/locks/lock_cylinder.gd")
const View := preload("res://scripts/locks/lock_view.gd")
const Pose := preload("res://scripts/locks/lock_pose.gd")
const Sounds := preload("res://scripts/locks/lock_sounds.gd")
const Burden := preload("res://scripts/coop/burden.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")

const ITEM := "lockpick"
const BENT := 2  # Picks out of one raw salvage.
const TAP := 0.26  # Seconds. A key held longer than this is for force.
const KNOCK_EVERY := 0.8
const HEARD := 24.0  # Metres, by the infected, of a lock that is forced.
const STANDS := 0.78  # Metres from the lock while at it.
const STEPS := 2.2  # Metres a second on the way there.
const KEPT := 25.0  # Seconds that a lock keeps its pins after somebody left it.
const HURT := 3.0  # Health lost at once that takes the hands off it. Less is a wound or the cold.
const MASTERS := 25.0  # Plain padlocks until practice alone is worth all it can be.
const SEEN := 60.0  # Metres from which others are seen at it.
const NAMES: Array[String] = ["Simple lock", "Good lock", "Safe lock"]

static var MOUSE := 0.24  # Degrees for a pixel of the mouse.
static var STICK := 150.0  # Degrees a second with the stick all the way over.

var world: Node
var player: CharacterBody3D
var lock: Cylinder  # The one in hand, or null.
var view := View.new()
var burden := Burden.new()
var hold := Pose.Hold.new()

var _host: Object  # Whose lock it is.
var _box: Node3D
var _on: Node3D  # Under the crosshair, before anybody is at it.
var _asker: Object
var _counted := 0  # The frame that was last added to it. Some are asked twice in one.
var _held := -1.0  # Seconds that the key has been down.
var _knock := 0.0
var _forcing := false
var _play: Callable
var _tools: Node3D
var _eye_tools: Node3D
var _moved := 0.0  # Of the mouse, since the last frame.
var _rested := false  # Nobody walks any more.
var _fresh := 0.0
var _health := 0.0
var _shake_wait := 0.0
var _left: Dictionary[int, Array] = {}  # Lock -> [what was done, when].
var _others: Dictionary[int, Array] = {}  # Player -> [body, tools, how they hold them].


static func boot(host: Node, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "LockWork"
	made.world = host
	made.player = who
	return made


func _ready() -> void:
	process_priority = 60  # Before the burden and the body.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	burden.setup(player)
	burden.works = true
	burden.put_down.connect(leave)
	add_child(burden)
	add_child(view)
	_tools = Pose.tools()
	_tools.visible = false
	add_child(_tools)
	for id: String in Sounds.LONG:
		Sounds.cue(id)


func _exit_tree() -> void:
	if picking():
		leave()


func picking() -> bool:
	return lock != null


func busy(host: Object) -> bool:
	return picking() and _host == host


## How good this player is at it. Until the skill tree counts it itself: the old perk, and practice.
static func feel() -> float:
	if SkillTrees.DEFAULTS.has("lock_feel"):
		return clampf(SkillTrees.modifier("lock_feel"), 0.0, 1.0)
	return clampf((0.6 if SkillTrees.modifier("lock_picks_bonus") > 0.5 else 0.0) + 0.4 * minf(Career.locks_picked / MASTERS, 1.0), 0.0, 1.0)


func _pack() -> RefCounted:
	var goods: Variant = world.get("logistics")
	return goods.pack if is_instance_valid(goods) else null


func picks() -> int:
	var pack := _pack()
	return 99 if pack == null else pack.count(ITEM)  # The gym has no pack, and picks enough.


func _can_bend() -> bool:
	var pack := _pack()
	if pack == null or pack.count("salvage") < 1:
		return false
	return int(pack.slots[pack.find("salvage")]["n"]) == 1 or pack.room_for({"id": ITEM, "n": BENT}) >= BENT  # The last one leaves its slot to them.


# The key

## Every frame while `box` is under the crosshair, or in hand. True once it is open. `play` sounds a
## cue of the host's at a place.
func tick(host: Object, hud: Node, key: String, pressed: bool, box: Node3D, delta: float, play: Callable) -> bool:
	if picking():
		if host != _host:
			return false
		hud.offer("", "")
		if pressed:
			leave()
			return false
		if lock.is_open:
			_finish()
			return true
		return false
	if box != _on:
		_on = box
		_asker = host
		_held = -1.0
	var has := picks()
	var bends := has == 0 and _can_bend()
	var able: bool = (has > 0 or bends) and not player.hands_full
	var grade: int = box.lock.grade()
	var more := "%s. " % NAMES[grade - 1]
	if able:
		more += "Hold to force it, which is loud"
	elif has == 0 and not player.hands_full and _pack() != null and _pack().count("salvage") > 0:
		more += "It is loud. Make room in the backpack to bend picks out of salvage"
	else:
		more += "It is loud. A lock pick is quiet"
	hud.offer(key, "Pick the Lock" if able else "Hold to Force the Lock", hud.GOLD, more)
	if pressed:
		_held = 0.0
		_knock = 0.0
		_forcing = false
	elif _held >= 0.0 and not Input.is_action_pressed("interact"):
		var tapped: bool = _held < TAP
		_held = -1.0
		if tapped and able:
			if bends:
				_bend(hud)
			start(host, box, play)
			hud.offer("", "")
			return false
	if _held < 0.0:
		hud.progress(-1.0)
		return false
	if _counted == Engine.get_process_frames():
		return false
	_counted = Engine.get_process_frames()
	_held += delta
	if able and _held < TAP:
		return false
	_knock -= delta
	var at: Vector3 = box.lock.face().origin
	if _knock <= 0.0:
		_knock = KNOCK_EVERY
		play.call("knock", at)
		WorldStimuli.crash(at, HEARD, box)
	var whole: float = box.lock.force_time()
	hud.progress(_held / whole)
	if _held < whole:
		return false
	_held = -1.0
	play.call("door_bash", at)
	WorldStimuli.crash(at, HEARD, box)
	return true


## Nothing of this host's is under the crosshair.
func rest(host: Object) -> void:
	if busy(host):
		leave()
	elif _on and _asker == host and not picking():
		_on = null
		_held = -1.0


func _bend(hud: Node) -> void:
	var pack := _pack()
	if pack.spend("salvage"):
		pack.add(ITEM, BENT)
		hud.toast("Bent %d lock picks out of salvage" % BENT, hud.GOLD)


# At the lock

func start(host: Object, box: Node3D, play: Callable) -> void:
	_host = host
	_box = box
	_play = play
	var id := box.get_instance_id()
	var kept: Array = _left.get(id, [])
	_left.clear()
	if not kept.is_empty() and Time.get_ticks_msec() * 0.001 - float(kept[1]) < KEPT:
		lock = kept[0]
		lock.feel = feel()
		lock.turn = 0.0
	else:
		lock = Cylinder.new(box.lock.grade(), feel())
	for row: Array in [[lock.ticked, _on_tick], [lock.pin_set, _on_pin], [lock.snapped, _on_snap]]:
		if not row[0].is_connected(row[1]):
			row[0].connect(row[1])
	_rested = false
	_fresh = 0.0
	_moved = 0.0
	_health = player.health
	hold.face = box.lock.face()
	hold.angle = deg_to_rad(lock.angle)
	hold.turned = deg_to_rad(lock.turned())
	burden.take(_tools, 0.0, 0.0, _for_eyes, _hold_body, _hold_eyes)
	player.faces_view = true
	player.picking = true
	_tools.visible = true
	view.words = NAMES[lock.grade - 1]
	view.open(lock)
	Sounds.play("in", hold.face.origin)


## Hands off it, whoever wanted that.
func leave() -> void:
	if not picking():
		return
	if is_instance_valid(_box) and not lock.is_open:
		_left[_box.get_instance_id()] = [lock, Time.get_ticks_msec() * 0.001]
	lock = null
	_host = null
	_box = null
	view.close()
	player.picking = false
	player.faces_view = false
	burden.leave()
	_tools.visible = false
	_eye_tools = null


func _finish() -> void:
	var grade := lock.grade
	var at := hold.face.origin
	leave()
	Career.note_lock(grade)
	picked.emit(grade, at)


func _on_tick(near: float) -> void:
	var at := hold.face.origin
	if near <= 0.0:
		Sounds.play("tick", at, -22.0, randf_range(0.94, 1.06), 7.0)
	else:
		Sounds.play("near", at, lerpf(-20.0, -9.0, near), lerpf(0.8, 1.3, near), 9.0)
	_rumble(0.10 + 0.45 * near * near, 0.0, 0.04)


func _on_pin(left: int) -> void:
	view.flash()
	Sounds.play("open" if left == 0 else "set", hold.face.origin, -6.0)
	_rumble(0.3, 0.7, 0.14)
	view.words = NAMES[lock.grade - 1] if left != 1 else "One pin left"


func _on_snap() -> void:
	Sounds.play("snap", hold.face.origin, -5.0)
	_rumble(0.8, 0.6, 0.2)
	view.broke()
	var pack := _pack()
	if pack:
		pack.spend(ITEM)
	if picks() <= 0:
		if _can_bend():
			_bend(world.get("no_fake").hud if world.get("no_fake") else null)
		else:
			var hud: Variant = _host.get("hud") if _host else null
			leave()
			if hud is Node and hud.has_method("toast"):
				hud.toast("That was your last lock pick", Color("FF6A58"))


func _input(event: InputEvent) -> void:
	if picking() and event is InputEventMouseMotion and not _paused() and not Input.is_action_pressed("weapon_aim"):
		_moved += event.screen_relative.x
		get_viewport().set_input_as_handled()


## A screen is over the game. The lock waits.
func _paused() -> bool:
	return Boot.map_open or player.chat_controls_locked or player.overlay_locked or player.match_controls_locked


func _process(delta: float) -> void:
	_show_others()
	if not picking():
		return
	if not is_instance_valid(_box) or not _box.locked() or player.dying or _health - player.health >= HURT:
		leave()  # Somebody else got it open, or something got at the player.
		return
	_health = player.health
	_fresh += delta
	if _walks_off():
		leave()
		return
	hold.face = _box.lock.face()
	_step_up(delta)
	_look_at_it(delta)
	var by := 0.0
	var press := 0.0
	if not _paused() and _fresh > 0.12:
		by = _moved * MOUSE
		press = Input.get_action_strength("attack")
		if not Input.is_action_pressed("weapon_aim"):
			by += _stick() * STICK * delta
	_moved = 0.0
	lock.work(by, press, delta)
	if not picking():
		return  # That was the last pick.
	hold.angle = lerp_angle(hold.angle, deg_to_rad(lock.angle), 1.0 - exp(-delta * 24.0))
	hold.turned = lerpf(hold.turned, deg_to_rad(lock.turned()), 1.0 - exp(-delta * 20.0))
	hold.shake = 1.0 if lock.shaking else 0.0
	_shake_wait -= delta
	if lock.shaking and _shake_wait <= 0.0:
		_shake_wait = 0.075
		Sounds.play("shake", hold.face.origin, lerpf(-16.0, -6.0, lock.strain), lerpf(0.9, 1.35, lock.strain), 9.0)
		_rumble(0.25 + 0.5 * lock.strain, 0.15 + 0.5 * lock.strain, 0.09)
	_say_keys()


## The stick, finer near the middle.
static func _stick() -> float:
	var most := 0.0
	for pad in Input.get_connected_joypads():
		var x := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X)
		if absf(x) > absf(most):
			most = x
	var inner := clampf(float(Settings.get_value("pad_deadzone_min")), 0.05, 0.6)
	var part := clampf((absf(most) - inner) / (0.97 - inner), 0.0, 1.0)
	return signf(most) * pow(part, 1.8)


## Whoever still walks as they begin has to let go of the keys once first.
func _walks_off() -> bool:
	if _paused():
		return false
	var walks := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.4
	if not walks:
		_rested = true
	return walks and (_rested or _fresh > 0.9) or Input.is_action_just_pressed("jump")


## Up to the lock, if nothing is in between.
func _step_up(delta: float) -> void:
	if _fresh > 0.7 or not player.is_on_floor():
		return
	var to := hold.face.origin + hold.face.basis.z * STANDS - player.global_position
	to.y = 0.0
	if to.length() > 0.04 and to.length() < 2.6:
		player.move_and_collide(to.limit_length(STEPS * delta))


## The view comes round to the lock as the hands do, and then it is left alone.
func _look_at_it(delta: float) -> void:
	var rig: Node3D = player.camera_rig
	var camera := get_viewport().get_camera_3d()
	if _fresh > 0.45 or not is_instance_valid(rig) or camera == null or Input.is_action_pressed("weapon_aim"):
		return
	var eyes: bool = rig.in_eye_view()
	var way := hold.face.origin - (camera.global_position if eyes else player.global_position)
	var looks := -camera.global_basis.z
	var part := 1.0 - exp(-delta * 9.0)
	rig.yaw = wrapf(rig.yaw + wrapf(atan2(-way.x, -way.z) - atan2(-looks.x, -looks.z), -PI, PI) * part, -PI, PI)
	player.look_yaw = rig.yaw
	if eyes:
		rig.pitch += (asin(clampf(way.normalized().y, -1.0, 1.0)) - asin(clampf(looks.y, -1.0, 1.0))) * part


func _say_keys() -> void:
	view.picks = picks() if _pack() else -1
	var pad := Controller.in_hand()
	view.keys.assign([
		["RS" if pad else "Mouse", "Feel"],
		[_name_of("attack", pad), "Turn"],
		[_name_of("weapon_aim", pad), "Look around"],
		[_name_of("interact", pad), "Stop"],
	])


static func _name_of(action: String, pad: bool) -> String:
	return Settings.pad_binding_label(action, Settings.values) if pad else Settings.binding_label(action, Settings.values)


static func _rumble(weak: float, strong: float, seconds: float) -> void:
	if Controller.in_hand():
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


# The hands

func _for_eyes() -> Node3D:
	_eye_tools = Pose.tools()
	return _eye_tools


func _hold_body(h: Node3D) -> void:
	Pose.hold_it(h, _tools, hold)


func _hold_eyes(eyes: Node3D) -> Array[Transform3D]:
	return Pose.in_view(eyes, _eye_tools, hold)


# Other players

## For this player's state: where the lock is, which way it faces, the pick and the core. Empty when
## nobody is at one.
func told(frame := Vector3.ZERO) -> Array:
	if not picking():
		return []
	var at := hold.face.origin + frame
	var out := hold.face.basis.z
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(atan2(out.x, out.z), 0.01), snappedf(hold.angle, 0.05), snappedf(hold.turned, 0.05), 1 if lock.shaking else 0]


func _show_others() -> void:
	var bodies: Variant = world.get("remotes")
	if bodies is not Dictionary:
		return
	for id: int in _others.keys():
		if not is_instance_valid(bodies.get(id)) or bodies[id] != _others[id][0]:
			_drop_other(id)
	for id: int in bodies:
		var body: Variant = bodies[id]
		if not is_instance_valid(body) or not body.has_method("lock_state"):
			continue
		var said := heard(body.lock_state(), world.get("_frame") if world.get("_frame") is Vector3 else Vector3.ZERO)
		if said == null or said.face.origin.distance_to(body.global_position) > 4.0 or body.global_position.distance_to(player.global_position) > SEEN:
			if _others.has(id):
				_drop_other(id)
			continue
		if not _others.has(id):
			if not is_instance_valid(body.get("humanoid")) or body.humanoid.burden.is_valid():
				continue
			var tools := Pose.tools()
			tools.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(tools)
			_others[id] = [body, tools, said]
			body.humanoid.burden = func(h: Node3D) -> void:
				if _others.has(id):
					Pose.hold_it(h, _others[id][1], _others[id][2])
		var now: Pose.Hold = _others[id][2]
		now.face = said.face
		now.angle = lerpf(now.angle, said.angle, 0.25)
		now.turned = lerpf(now.turned, said.turned, 0.25)
		now.shake = said.shake


func _drop_other(id: int) -> void:
	var row: Array = _others[id]
	_others.erase(id)
	if is_instance_valid(row[0]) and is_instance_valid(row[0].get("humanoid")):
		row[0].humanoid.burden = Callable()
	row[1].queue_free()


## What another player's game said, or null if it makes no sense. Anybody could have made it up.
static func heard(said: Variant, frame := Vector3.ZERO) -> Pose.Hold:
	if said is not Array or said.size() != 7 or not said.all(ClanPass.number):
		return null
	var made := Pose.Hold.new()
	made.face = Transform3D(Basis(Vector3.UP, float(said[3])), Vector3(said[0], said[1], said[2]) - frame)
	made.angle = clampf(said[4], -PI * 0.5, PI * 0.5)
	made.turned = clampf(said[5], 0.0, PI * 0.5)
	made.shake = clampf(said[6], 0.0, 1.0)
	return made
