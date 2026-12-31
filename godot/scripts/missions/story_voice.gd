extends Node
## Says the lines of the missions and writes them along the bottom of the screen as they are said.
## Each has its place in one recording, see story_clips.gd. A line that is not from here, such as a
## tape or a radio on a shelf, comes from where that stands.

const Lines := preload("res://scripts/missions/story_clips.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const InteractPrompt := preload("res://scripts/hud/interact_prompt.gd")
const RECORDING := "res://audio/story/story.ogg"
const FADES := 0.3
const SINK := 140.0  # Pixels a second.
const ROOM := 12.0  # Between the words and what a key prompt or a note says.
const RISE := 178.0  # Of the words over the bottom edge, clear of the hotbar.

var line := ""  # What is said now.
var spoken: Array[String] = []  # For the tests.

var _flat := AudioStreamPlayer.new()
var _placed := AudioStreamPlayer3D.new()
var _now := 0.0
var _foot := 0.0  # Where the lower edge of the words is.
var _wait: Array = []  # [seconds, line, where]
var _layer := CanvasLayer.new()
var _plate := PanelContainer.new()
var _who: Label
var _what: Label


func _ready() -> void:
	name = "StoryVoice"
	for voice: Node in [_flat, _placed]:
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


func stop() -> void:
	_wait = []
	line = ""
	_flat.stop()
	_placed.stop()
	_plate.visible = false


func _start(which: String, from: Vector3) -> void:
	stop()
	line = which
	_now = 0.0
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
	if line == "":
		return
	_now += delta
	var clip: Array = Lines.CLIPS[line]
	if _now >= float(clip[1]):
		stop()
		return
	var said := ""
	for part: Array in clip[3]:
		if _now >= float(part[0]):
			said = part[1]
	if _what.text != said:
		_what.text = said
		_plate.reset_size()
	_plate.visible = not Boot.map_open
	var view := _layer.get_viewport().get_visible_rect().size
	var foot := minf(view.y - RISE * HUD_PREFS.hud_scale(), InteractPrompt.of(self).top() - ROOM)
	# It makes way at once and sinks back slowly, as prompts come and go while walking.
	_foot = foot if foot < _foot or _plate.modulate.a <= 0.0 else move_toward(_foot, foot, SINK * delta)
	_plate.modulate.a = clampf(minf(_now, float(clip[1]) - _now) / FADES, 0.0, 1.0)
	_plate.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_plate.pivot_offset = Vector2(_plate.size.x * 0.5, _plate.size.y)
	_plate.position = Vector2((view.x - _plate.size.x) * 0.5, _foot - _plate.size.y)
