extends Node3D
## How a survivor looks: one of the people of survivor_people.gd, with a name over them for those who
## are near and what they say above that. Whoever owns it says how they move, with `hold`.

const Human := preload("res://scripts/mockup_human.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const Tag := preload("res://scripts/hud/world_tag.gd")
const Audio := preload("res://scripts/gun_audio.gd")

const LINE_FOR := 4.2
const TINT := Color("BFE8D2")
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
	_line.width = 520.0
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_line)


func says(what: String) -> void:
	if what == "":
		return
	said = what
	_line.text = what
	_line_left = LINE_FOR


## `clip` is what they are busy with where they stand, and "" is nothing.
func hold(delta: float, pace: float, crouched: bool, on_floor := true, clip := "", once := false, rate := 1.0) -> void:
	low = crouched
	_pace = pace
	_line_left = maxf(0.0, _line_left - delta)
	_line.visible = _line_left > 0.0
	var tall: float = 0.75 if down else NAMED[low]
	_name_tag.position.y = move_toward(_name_tag.position.y, tall, delta * 2.0)
	_line.position.y = _name_tag.position.y + 0.42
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
