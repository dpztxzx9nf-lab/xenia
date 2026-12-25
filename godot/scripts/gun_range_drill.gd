extends Node3D
## The 30-second target drill in the walkable range: a console to start it, pop-up steel in the
## lane, a panel at the top of the screen, and the personal best.

signal started
signal ended(completed: bool)

enum { IDLE, COUNT, LIVE, DONE }

const Kit := preload("res://scripts/map_kit.gd")
const POPUP := preload("res://scripts/range_popup.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const LENGTH := 30.0
const COUNT_IN := 3.0
const SHOW_RESULT := 7.0
## How long a target waits to be hit, and the pause before the next one takes its place.
const STAY := 2.6
const GAP := 0.22
const UP_AT_ONCE := 2
const BODY_POINTS := 100
const HEAD_POINTS := 150
const REACH := 1.9
## Clear of the walking lane, between the bench and the back posts.
const CONSOLE := Vector3(3.05, 0.0, 2.45)
const SPOTS: Array[Vector2] = [
	Vector2(-3.6, -7.4), Vector2(0.4, -6.6), Vector2(3.4, -7.4), Vector2(-1.6, -8.6), Vector2(2.0, -8.5),
	Vector2(-5.4, -9.6), Vector2(5.5, -9.6), Vector2(-7.0, -13.4), Vector2(7.2, -14.0),
]
const NAVY := Color("172636")
const ROW := Color("22384D")
const STEEL := Color("37536B")
const AMBER := Color("FFC23D")
const RED := Color("E2553A")
const GREEN := Color("4FC98A")
const QUIET := Color("8FA6B8")

var ping: AudioStreamWAV
var best_file := "user://local_game_bests.cfg"
var state := IDLE
var left := 0.0
var hits := 0
var heads := 0
var shots := 0
var best := 0
var popups: Array[POPUP] = []
## The name of the key that cancels, kept up to date by the range.
var cancel_key := "E"
var hud: Control

var _points := 0
var _shot_hits := 0
var _hit_frame := -1
var _clock := 0.0
var _ages := PackedFloat32Array()
var _order: Array[int] = []
var _next_in := 0.0
var _shown := -1
var _dice := RandomNumberGenerator.new()
var _panel: PanelContainer
var _title: Label
var _time: Label
var _stats: Label
var _screen_title: Label3D
var _screen_big: Label3D
var _screen_note: Label3D


func _ready() -> void:
	_dice.randomize()
	_build_console()
	for spot in SPOTS:
		var target := POPUP.new()
		target.ping = ping
		target.returns = 0.0
		target.starts_down = true
		target.position = Vector3(spot.x, target.height, spot.y)
		target.damaged.connect(_on_hit)
		add_child(target)
		target._voice.pitch_scale = 1.06
		popups.append(target)
	_ages.resize(popups.size())
	load_best()


func load_best() -> void:
	var save := ConfigFile.new()
	save.load(best_file)
	best = maxi(0, int(save.get_value("range_drill", "score", 0)))
	_show_ready()


# --- Running it -----------------------------------------------------------------------------------

func running() -> bool:
	return state == COUNT or state == LIVE


func accuracy() -> float:
	return minf(1.0, float(_shot_hits) / maxf(1.0, shots))


## Points for every target hit, scaled by accuracy, so spraying does not pay.
func score() -> int:
	return roundi(_points * accuracy())


func start() -> void:
	_fold_all()
	hits = 0
	heads = 0
	shots = 0
	_points = 0
	_shot_hits = 0
	_hit_frame = -1
	_order.clear()
	_next_in = 0.0
	left = LENGTH
	state = COUNT
	_clock = COUNT_IN
	_shown = -1
	_panel.show()
	_title.text = "GET TO THE LINE"
	_title.modulate = AMBER
	_stats.text = "HIT %d   HEAD %d   SCORE x ACCURACY" % [BODY_POINTS, HEAD_POINTS]
	_screen("DRILL RUNNING", "GO", "PRESS TO CANCEL", RED)
	started.emit()


func cancel() -> void:
	if not running():
		return
	_fold_all()
	state = DONE
	_clock = 1.6
	_title.text = "TARGET DRILL"
	_title.modulate = QUIET
	_time.text = "CANCELLED"
	_time.modulate = Color.WHITE
	_stats.text = "NO SCORE SAVED"
	_show_ready()
	ended.emit(false)


## Only runs while practice does, so an open menu stops the clock.
func advance(delta: float) -> void:
	match state:
		COUNT:
			_clock -= delta
			if _clock <= 0.0:
				state = LIVE
				_title.text = "TARGET DRILL     %s  CANCELS" % cancel_key
				_title.modulate = Color.WHITE
				_show_stats()
			_show_time(ceili(_clock) if state == COUNT else int(LENGTH))
		LIVE:
			left = maxf(0.0, left - delta)
			_show_time(ceili(left))
			_run_targets(delta)
			if left <= 0.0:
				_finish()
		DONE:
			_clock -= delta
			if _clock <= 0.0:
				state = IDLE
				_panel.hide()


func _run_targets(delta: float) -> void:
	var up := 0
	for i in popups.size():
		if not popups[i].is_up:
			continue
		_ages[i] += delta
		if _ages[i] >= STAY:
			popups[i].drop()
			_next_in = GAP
		else:
			up += 1
	_next_in -= delta
	if up >= UP_AT_ONCE or _next_in > 0.0:
		return
	var pick := _deal()
	_ages[pick] = 0.0
	popups[pick].stand_up()
	_next_in = GAP


## Every spot comes up once before any repeats, and never the one that just fell.
func _deal() -> int:
	if _order.is_empty():
		for i in popups.size():
			_order.append(i)
		for i in range(_order.size() - 1, 0, -1):
			var k := _dice.randi_range(0, i)
			var held := _order[i]
			_order[i] = _order[k]
			_order[k] = held
	for i in range(_order.size() - 1, -1, -1):
		if not popups[_order[i]].is_up:
			var pick := _order[i]
			_order.remove_at(i)
			return pick
	return 0


func count_shots(fired: int) -> void:
	if state == LIVE and fired > 0:
		shots += fired
		_show_stats()


func _on_hit(_amount: float, zone: String) -> void:
	if state != LIVE:
		return
	hits += 1
	if zone == "HEADSHOT":
		heads += 1
	_points += HEAD_POINTS if zone == "HEADSHOT" else BODY_POINTS
	# One shell can drop two targets, but it is still one shot on target.
	var frame := Engine.get_physics_frames()
	if frame != _hit_frame:
		_hit_frame = frame
		_shot_hits += 1
	_next_in = minf(_next_in, GAP)
	_show_stats()


func _finish() -> void:
	_fold_all()
	state = DONE
	_clock = SHOW_RESULT
	var result := score()
	var record := result > best
	if record:
		best = result
		var save := ConfigFile.new()
		save.load(best_file)
		save.set_value("range_drill", "score", best)
		save.save(best_file)
	var percent := roundi(accuracy() * 100.0)
	_title.text = "NEW PERSONAL BEST" if record else "DRILL COMPLETE"
	_title.modulate = AMBER if record else Color.WHITE
	_time.text = str(result)
	_time.modulate = _title.modulate
	_stats.text = "HITS %d   HEADSHOTS %d   ACCURACY %d%%   PB %d" % [hits, heads, percent, best]
	_screen("NEW PB" if record else "LAST RUN", str(result), "%d HITS   %d%%   PB %d" % [hits, percent, best], AMBER if record else GREEN)
	ended.emit(true)


func _fold_all() -> void:
	for target in popups:
		target.drop()


# --- What it shows --------------------------------------------------------------------------------

func build_hud(layer: CanvasLayer) -> Array[Label]:
	hud = HUD_PREFS.anchored_group(layer, Control.PRESET_CENTER_TOP, Vector2(0, 22))
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(NAVY, 0.90)
	style.set_corner_radius_all(6)
	style.border_width_top = 4
	style.border_color = AMBER
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 8
	style.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", style)
	_panel.custom_minimum_size.x = 480
	_panel.position.x = -240
	hud.add_child(_panel)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", -2)
	_panel.add_child(col)
	_title = _line(col, 17)
	_time = _line(col, 46)
	_stats = _line(col, 18)
	_panel.hide()
	return [_title, _time, _stats]


func _line(col: VBoxContainer, size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	col.add_child(label)
	return label


func _show_time(seconds: int) -> void:
	if seconds == _shown:
		return
	_shown = seconds
	_time.text = str(seconds)
	_time.modulate = RED.lightened(0.25) if state == LIVE and seconds <= 5 else Color.WHITE
	if state == LIVE:
		_screen_big.text = str(seconds)


func _show_stats() -> void:
	_stats.text = "HITS %d   ACCURACY %d%%   SCORE %d   PB %s" % [hits, roundi(accuracy() * 100.0) if shots + _shot_hits > 0 else 100, score(), str(best) if best > 0 else "--"]


func _show_ready() -> void:
	_screen("TARGET DRILL", "30 s", "PB %d" % best if best > 0 else "NO PB YET", GREEN)


func _screen(title: String, big: String, note: String, tint: Color) -> void:
	_screen_title.text = title
	_screen_title.modulate = tint
	_screen_big.text = big
	_screen_note.text = note


## A steel pedestal with a sloped screen and one big button, facing the concourse.
func _build_console() -> void:
	var kit := Kit.new()
	kit.frame = Transform3D(Basis.IDENTITY, CONSOLE)
	kit.box(Vector3(0, 0.05, 0), Vector3(0.78, 0.10, 0.56), STEEL, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.46, -0.03), Vector3(0.50, 0.76, 0.34), NAVY, Basis.IDENTITY, 0.04)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 0.27, 0.46, -0.03), Vector3(0.06, 0.78, 0.40), AMBER, Basis.IDENTITY, 0.02)
	var slope := Basis(Vector3.RIGHT, -0.62)
	var head := Vector3(0, 1.06, -0.02)
	kit.box(head, Vector3(0.92, 0.58, 0.14), AMBER, slope, 0.04)
	kit.box(head + slope * Vector3(0, 0.0, 0.055), Vector3(0.84, 0.50, 0.06), STEEL, slope, 0.0)
	# The start button stands on a shelf under the screen.
	kit.box(Vector3(0, 0.75, 0.24), Vector3(0.44, 0.10, 0.24), STEEL, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0, 0.80, 0.25), Vector3(0, 0.825, 0.25), 0.095, AMBER, 20)
	kit.tube(Vector3(0, 0.825, 0.25), Vector3(0, 0.875, 0.25), 0.070, RED, 20, 0.062)
	kit.batch = "glow"
	kit.ground_shade = false
	kit.box(head + slope * Vector3(0, 0, 0.088), Vector3(0.78, 0.44, 0.012), NAVY, slope, 0.0)
	var made := kit.commit(self, Kit.painted(), ["glow"])
	made["glow"].material_override = Kit.glowing()
	var face := Transform3D(slope, CONSOLE + head + slope * Vector3(0, 0, 0.10))
	_screen_title = _screen_line(face, 0.155, 44)
	_screen_big = _screen_line(face, 0.0, 116)
	_screen_note = _screen_line(face, -0.16, 38)

	var body := StaticBody3D.new()
	body.name = "RangeSteel"
	body.collision_layer = 3
	body.collision_mask = 0
	body.position = CONSOLE + Vector3(0, 0.62, 0)
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.92, 1.24, 0.60)
	hit.shape = box
	body.add_child(hit)
	add_child(body)


func _screen_line(face: Transform3D, y: float, size: int) -> Label3D:
	var label := Label3D.new()
	label.font_size = size
	label.pixel_size = 0.0017
	label.outline_size = 0
	label.double_sided = false
	label.transform = face * Transform3D(Basis.IDENTITY, Vector3(0, y, 0))
	label.visibility_range_end = 18.0
	add_child(label)
	return label


## Where someone stands to use it, in world space.
func near(at: Vector3) -> bool:
	return at.distance_to(global_position + CONSOLE + Vector3(0, 0, 0.4)) <= REACH
