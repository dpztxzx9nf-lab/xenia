extends Node3D
## How a survivor looks: one of the people of survivor_people.gd, with a name over them for those who
## are near and what they say above that. Whoever owns it says how they move, with `hold`.

const Human := preload("res://scripts/mockup_human.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const Tag := preload("res://scripts/hud/world_tag.gd")
const Audio := preload("res://scripts/gun_audio.gd")

const Shots := preload("res://scripts/visual_shot_fx.gd")

const LINE_FOR := 4.2
const TINT := Color("BFE8D2")
const SIGHT := 0.2  # Seconds between two looks at whether their head is in view.
const NAMED := {false: 1.96, true: 1.35}  # How high the name is, standing and low.

var person: Dictionary = {}
var humanoid: Node3D
var low := false
var down := false
var said := ""
var _name_tag: Label3D
var _line: Label3D
var _line_left := 0.0
var _audio: Node3D
var _pace := 0.0
var in_front := false:  # Whether their words lie over whatever stands between.
	set(on):
		in_front = on
		for tag: Label3D in [_name_tag, _line]:
			tag.no_depth_test = on
			tag.render_priority = 3 if on else 0
			tag.outline_render_priority = 2 if on else -1
var always_in_front := false
var _look_in := 0.0
var _shots: Shots
var _gun := ""


func setup(number: int) -> void:
	person = People.of(number)
	name = "Survivor%d" % number


func _ready() -> void:
	humanoid = Node3D.new()
	humanoid.set_script(Human)
	add_child(humanoid)
	humanoid.setup(true, true, "drift", person["skin"])
	humanoid.set_weapon("")
	_audio = Node3D.new()
	_audio.set_script(Audio)
	_audio.spatial = true
	_audio.spatial_movement = true
	_audio.position.y = 0.2
	add_child(_audio)
	humanoid.foot_contact.connect(func(left: bool) -> void:
		if not down and visible and _pace > 0.55:
			_audio.play_footstep(left, _pace, low, _pace > 4.0))
	_name_tag = Tag.over(self, "%s\n%s" % [person["name"], person["title"]], Vector3(0, NAMED[false], 0), TINT)
	_name_tag.font_size = 34
	_name_tag.visibility_range_end = 9.0
	_line = Label3D.new()
	Tag.dress(_line)
	_line.modulate = Color("FFF3DC")
	_line.visible = false
	_line.visibility_range_end = 26.0
	_line.font_size = 50
	_line.width = 800.0
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_line)


## As with players, for whoever looks for somebody to fight.
func is_down() -> bool:
	return down


func says(what: String) -> void:
	if what == "":
		return
	said = what
	_line.text = what
	_line_left = maxf(LINE_FOR, 1.2 + what.length() * 0.055)  # Long enough to read.


## `clip` is what they are busy with where they stand, and "" is nothing.
func hold(delta: float, pace: float, crouched: bool, on_floor := true, clip := "", once := false, rate := 1.0) -> void:
	low = crouched
	_pace = pace
	_line_left = maxf(0.0, _line_left - delta)
	_line.visible = _line_left > 0.0
	_look(delta)
	var tall: float = 0.75 if down else NAMED[low]
	_name_tag.position.y = move_toward(_name_tag.position.y, tall, delta * 2.0)
	# Whoever kneels beside somebody who is down has their name where the words would be.
	# However long it is, it grows away from the name.
	_line.vertical_alignment = VERTICAL_ALIGNMENT_TOP if down else VERTICAL_ALIGNMENT_BOTTOM
	_line.position.y = _name_tag.position.y + (-0.26 if down else 0.24)
	if _line.visible:
		_line.modulate.a = minf(_line_left / 0.4, 1.0)
	if down:
		return
	humanoid.pose_clip = clip if pace < 0.2 else ""
	humanoid.pose_once = once
	humanoid.pose_clip_rate = rate
	if humanoid._anim2:
		humanoid._anim2.speed_scale = rate if clip != "" else 1.0  # The body itself only paces the other set of clips.
	humanoid.animate(delta, pace, pace > 4.4, on_floor, crouched, false)


## With a gun in hand, or none.
func arm(gun: String) -> void:
	if gun == _gun:
		return
	_gun = gun
	humanoid.set_weapon(gun)
	if gun == "":
		humanoid._player_stance = false  # Back to how everybody else moves.
	if _shots == null:
		_shots = Shots.new()
		_shots.provider = func() -> Dictionary: return Shots.model_anchor(humanoid._rifle, _gun)
		add_child(_shots)


## Whoever can see their face can read their words whole, and a stove, a bunk or the corner of a wall cuts
## nothing off. From behind a wall they stay hidden, so that nobody is given away.
func _look(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = SIGHT
	var seen := always_in_front
	var camera := get_viewport().get_camera_3d()
	if not seen and camera and visible:
		var head := to_global(Vector3(0, 0.35 if down else 1.1 if low else 1.6, 0))
		if camera.global_position.distance_to(head) < _line.visibility_range_end and not camera.is_position_behind(head):
			seen = _clear(camera.global_position, head)
	if seen != in_front:
		in_front = seen


## People and cars hide nobody for long, so only what stands still counts. There may be a wall behind them.
func _clear(from: Vector3, to: Vector3) -> bool:
	var ask := PhysicsRayQueryParameters3D.create(from, to, 1)
	var space := get_world_3d().direct_space_state
	for i in 4:
		var hit := space.intersect_ray(ask)
		if hit.is_empty():
			return true
		if not hit["collider"] is CharacterBody3D:
			return false
		ask.exclude = ask.exclude + [hit["rid"]]
	return false


## On their feet and ready, looking so far up or down.
func aim(delta: float, pitch: float) -> void:
	_line_left = maxf(0.0, _line_left - delta)
	_line.visible = _line_left > 0.0
	_look(delta)
	humanoid.pose_clip = ""
	humanoid.set_sprint_style(false, true)
	humanoid.set_player_stance(false, Vector3.ZERO, true)
	humanoid.set_weapon_pose(-1.0, pitch)
	humanoid.animate(delta, 0.0, false, true, false, true)


## One round, to where it ends in the scene.
func shoot(end: Vector3) -> void:
	_audio.play_shot(_gun)
	humanoid.fire()
	humanoid.kick(float(Weapons.spec(_gun)["kick"]))
	_shots.enqueue([end], WeaponHandling.flash_size(_gun), _gun)


## The further off, the fewer poses.
func thin_out(gap: float) -> void:
	humanoid.pose_rate = 0.0 if gap < 10.0 else 30.0 if gap < 22.0 else 15.0


func set_down(on: bool) -> void:
	if down != on:
		down = on
		humanoid.set_downed(on)


## The room they take up, for whoever aims at them.
func bulk() -> AABB:
	if down:
		return AABB(Vector3(-0.8, 0.0, -0.8), Vector3(1.6, 0.6, 1.6))
	return AABB(Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 1.15 if low else 1.8, 0.7))
