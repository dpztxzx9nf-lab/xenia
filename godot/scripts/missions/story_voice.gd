extends Node
## Says the lines of the missions and writes them along the bottom of the screen as they are said.
## Each has its place in one recording, see story_clips.gd. A line that is not from here, such as a
## tape or a radio on a shelf, comes from where that stands.

const Lines := preload("res://scripts/missions/story_clips.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const InteractPrompt := preload("res://scripts/hud/interact_prompt.gd")
const Tuner := preload("res://scripts/radio/radio_tuner.gd")
const RECORDING := "res://audio/story/story.ogg"
const FADES := 0.3
const SINK := 140.0  # Pixels a second.
const AIR_GAP := 0.9  # Seconds of silence before a voice on a loop begins again.
const ROOM := 12.0  # Between the words and what a key prompt or a note says.
const RISE := 178.0  # Of the words over the bottom edge, clear of the hotbar.

var line := ""  # What is said now.
var spoken: Array[String] = []  # For the tests.

var _flat := AudioStreamPlayer.new()
var _placed := AudioStreamPlayer3D.new()
var _now := 0.0
var _foot := INF  # Where the lower edge of the words is.
var _wait: Array = []  # [seconds, line, where]
var _air := AudioStreamPlayer.new()  # A voice that is looked for on a set, and
var _hiss := AudioStreamPlayer.new()  # what it has to come through.
var _on_air := ""
var _air_now := 0.0
var _clear := 0.0
var _layer := CanvasLayer.new()
var _plate := PanelContainer.new()
var _who: Label
var _what: Label


func _ready() -> void:
	name = "StoryVoice"
	for voice: Node in [_flat, _placed, _air, _hiss]:
		voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
		add_child(voice)
	_placed.unit_size = 9.0
	_placed.max_distance = 45.0
	_placed.volume_db = 3.0
	_layer.layer = 9
	add_child(_layer)
	_plate.add_theme_stylebox_override("panel", Glass.pane(Glass.PANE, 18, Vector2(20, 10)))
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_layer.add_child(_plate)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	_plate.add_child(stack)
	_who = Sheet.words("", 15, Color("8FE3C8"), 600)
	_what = Sheet.words("", 19, Glass.INK, 500)
	for label in [_who, _what]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(label)
	_plate.visible = false


static func seconds_of(which: String) -> float:
	return float(Lines.CLIPS[which][1]) if Lines.CLIPS.has(which) else 0.0


## `from` is a place in the scene, or Vector3.INF for the player's own handheld.
func say(which: String, after := 0.0, from := Vector3.INF) -> void:
	if Lines.CLIPS.has(which):
		_wait = [after, which, from]


## A voice that goes round and round on the air. `clear` is how much of it comes through, from 0 to 1.
func tune(which: String, clear: float) -> void:
	_clear = clear
	if _on_air != which:
		stop()
		_on_air = which
		_air_now = fmod(Time.get_ticks_msec() / 1000.0, seconds_of(which))
		_foot = INF
		_who.text = Lines.CLIPS[which][2]
		if not WorldSfx.silent and ResourceLoader.exists(RECORDING):
			_air.stream = load(RECORDING)
			_air.play(float(Lines.CLIPS[which][0]) + _air_now)
			_hiss.stream = Tuner._static_noise()
			_hiss.play()
	_air.volume_db = lerpf(-46.0, 3.0, pow(clear, 0.45)) if _air_now < seconds_of(which) else -80.0
	_hiss.volume_db = lerpf(-13.0, -34.0, pow(clear, 0.7))


func off_air() -> void:
	_on_air = ""
	_air.stop()
	_hiss.stop()
	_plate.visible = false


func _tick_air(delta: float) -> void:
	_air_now += delta
	var long := seconds_of(_on_air)
	if _air_now >= long + AIR_GAP:
		_air_now = 0.0
		if _air.stream:
			_air.play(float(Lines.CLIPS[_on_air][0]))
	_write(_on_air, _air_now, clampf((_clear - 0.3) / 0.35, 0.0, 1.0) if _air_now < long else 0.0, delta)


func stop() -> void:
	off_air()
	_wait = []
	line = ""
	_flat.stop()
	_placed.stop()
	_plate.visible = false


func _start(which: String, from: Vector3) -> void:
	stop()
	line = which
	_now = 0.0
	_foot = INF
	spoken.append(which)
	_who.text = Lines.CLIPS[which][2]
	if WorldSfx.silent or not ResourceLoader.exists(RECORDING):
		return
	var begins := float(Lines.CLIPS[which][0])
	if from.is_finite():
		_placed.stream = load(RECORDING)
		_placed.global_position = from
		_placed.play(begins)
	else:
		_flat.stream = load(RECORDING)
		_flat.play(begins)


func _process(delta: float) -> void:
	if not _wait.is_empty():
		_wait[0] -= delta
		if _wait[0] <= 0.0:
			_start(_wait[1], _wait[2])
	if _on_air != "":
		_tick_air(delta)
	if line == "":
		return
	_now += delta
	var long := seconds_of(line)
	if _now >= long:
		stop()
		return
	_write(line, _now, clampf(minf(_now, long - _now) / FADES, 0.0, 1.0), delta)


## The words of `which` at `now` along the bottom of the screen.
func _write(which: String, now: float, seen: float, delta: float) -> void:
	var clip: Array = Lines.CLIPS[which]
	var said := ""
	for part: Array in clip[3]:
		if now >= float(part[0]):
			said = part[1]
	if _what.text != said:
		_what.text = said
		_plate.reset_size()
	_plate.visible = not Boot.map_open and seen > 0.0
	var view := _layer.get_viewport().get_visible_rect().size
	var foot := minf(view.y - RISE * HUD_PREFS.hud_scale(), InteractPrompt.of(self).top() - ROOM)
	# It makes way at once and sinks back slowly, as prompts come and go while walking.
	_foot = foot if foot < _foot else move_toward(_foot, foot, SINK * delta)
	_plate.modulate.a = seen
	_plate.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_plate.pivot_offset = Vector2(_plate.size.x * 0.5, _plate.size.y)
	_plate.position = Vector2((view.x - _plate.size.x) * 0.5, _foot - _plate.size.y)
