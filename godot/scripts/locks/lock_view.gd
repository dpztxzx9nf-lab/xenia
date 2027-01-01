extends CanvasLayer
## The lock up close: a small round plate beside the middle of the screen, so that the hands at the
## lock and whatever comes up to them stay in view.
## The core turns, the pick leans and trembles as it nears the spot, and goes red before it snaps.

const Glass := preload("res://scripts/hud/glass.gd")
const Cylinder := preload("res://scripts/locks/lock_cylinder.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const ROUND := 96.0
const CORE := 40.0
const BESIDE := Vector2(272, 44)  # From the middle of the screen.
const EDGE := 290.0  # Half of how wide the line of keys is.
const BRASS := Color("C29A52")
const BRASS_DARK := Color("7C6031")
const STEEL := Color("DDE3E8")
const SLOT := Color("17121C")

var lock: Cylinder
var picks := 0
var words := ""
var keys: Array[Array] = []  # [key, what it does]
var _page := Control.new()
var _shown := 0.0
var _core := 0.0
var _lit := 0.0  # A pin has just set.
var _broke := 0.0
var _clock := 0.0


func _init() -> void:
	name = "LockView"
	layer = 8
	visible = false
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_draw_it)
	add_child(_page)


func open(on: Cylinder) -> void:
	lock = on
	_core = lock.turned()
	_shown = 0.0
	visible = true


func close() -> void:
	visible = false
	lock = null


func flash() -> void:
	_lit = 1.0


func broke() -> void:
	_broke = 1.0


func _process(delta: float) -> void:
	if not visible or lock == null:
		return
	_clock += delta
	_shown = move_toward(_shown, 1.0, delta * 7.0)
	_core = lerpf(_core, lock.turned(), 1.0 - exp(-delta * 22.0))
	_lit = move_toward(_lit, 0.0, delta * 2.6)
	_broke = move_toward(_broke, 0.0, delta * 2.2)
	_page.queue_redraw()


func _draw_it() -> void:
	if lock == null:
		return
	var size := HUD_PREFS.hud_scale()
	var screen := _page.size
	var middle := screen * 0.5 + BESIDE * size
	middle.x = maxf(screen.x * 0.5, minf(middle.x, screen.x - EDGE * size))
	var ease_in := 1.0 - pow(1.0 - _shown, 3.0)
	_page.modulate.a = ease_in
	_page.draw_set_transform(middle, 0.0, Vector2.ONE * size * lerpf(0.86, 1.0, ease_in))
	_page.draw_circle(Vector2(0, 3), ROUND + 1.0, Color(0, 0, 0, 0.28), true, -1.0, true)
	_page.draw_circle(Vector2.ZERO, ROUND, Color(Glass.PANE, 0.8), true, -1.0, true)
	_page.draw_arc(Vector2.ZERO, ROUND, 0.0, TAU, 72, Color(1, 1, 1, 0.12), 1.2, true)
	_draw_pins()
	_draw_core()
	_draw_pick()
	_draw_words()


## One short arc for each pin round the rim.
func _draw_pins() -> void:
	var count := lock.pins()
	var wide := 0.34
	for i in count:
		var at := PI * 0.5 + (i - (count - 1) * 0.5) * -(wide + 0.1)
		var done := i < lock.done
		var tint := Glass.GREEN if done else Color(1, 1, 1, 0.24)
		if done and i == lock.done - 1:
			tint = tint.lerp(Color.WHITE, _lit)
		_page.draw_arc(Vector2.ZERO, ROUND - 11.0, at - wide * 0.5, at + wide * 0.5, 14, tint, 4.0, true)


func _draw_core() -> void:
	var rim := BRASS_DARK if lock.grade < 3 else Color("4B5B57")
	var face := BRASS if lock.grade < 3 else Color("8FA39C")
	_page.draw_circle(Vector2.ZERO, CORE + 9.0, rim, true, -1.0, true)
	_page.draw_circle(Vector2.ZERO, CORE + 1.5, SLOT, true, -1.0, true)
	_page.draw_circle(Vector2.ZERO, CORE, face.lerp(Color.WHITE, _lit * 0.35), true, -1.0, true)
	_page.draw_arc(Vector2.ZERO, CORE - 3.0, PI * 1.1, PI * 1.75, 20, Color(1, 1, 1, 0.3), 2.0, true)
	var turn := deg_to_rad(_core)
	if lock.shaking:
		turn += sin(_clock * 88.0) * 0.05
	# The keyhole, and the wrench in the foot of it.
	var slot := PackedVector2Array()
	for spot: Vector2 in [Vector2(-5, -24), Vector2(5, -24), Vector2(5, -8), Vector2(2.4, -4), Vector2(5, 4), Vector2(5, 25), Vector2(-5, 25), Vector2(-5, 8), Vector2(-2, 2), Vector2(-5, -6)]:
		slot.append(spot.rotated(turn))
	_page.draw_colored_polygon(slot, SLOT)
	var foot := Vector2(0, 21).rotated(turn)
	var end := Vector2(0, 70).rotated(turn)
	_page.draw_line(foot, end, Color(0, 0, 0, 0.35), 9.0, true)
	_page.draw_line(foot, end, Color("98A2AC"), 6.0, true)


func _draw_pick() -> void:
	var near := lock.near()
	var lean := deg_to_rad(lock.angle)
	# It trembles as it nears the spot, so those who play without sound see what others hear.
	lean += sin(_clock * 61.0) * 0.016 * near * near
	if lock.shaking:
		lean += sin(_clock * 97.0) * 0.035
	var way := Vector2.UP.rotated(lean)
	var across := way.orthogonal()
	var bend := lock.strain * 15.0 * (1.0 if lock.angle >= 0.0 else -1.0)
	var tint := STEEL.lerp(Glass.RED, smoothstep(0.25, 0.95, lock.strain))
	var line := PackedVector2Array()
	for i in 13:
		var part := i / 12.0
		line.append(way * lerpf(4.0, 76.0, part) + across * sin(part * PI) * bend)
	_page.draw_polyline(line, Color(0, 0, 0, 0.4), 6.5, true)
	_page.draw_polyline(line, tint, 3.6, true)
	_page.draw_line(way * 74.0, way * 105.0, Color(0, 0, 0, 0.4), 11.0, true)
	_page.draw_line(way * 74.0, way * 104.0, Color("3C4652").lerp(Glass.RED, _broke), 8.0, true)


func _draw_words() -> void:
	var y := ROUND + 26.0
	if words != "":
		var left := "%s  ·  %d %s" % [words, picks, "pick" if picks == 1 else "picks"] if picks >= 0 else words
		var across := Glass.wide(left, 17) + 28.0
		Glass.fill(_page, Rect2(-across * 0.5, -ROUND - 45.0, across, 31.0), Glass.PANE)
		Glass.write(_page, Vector2(0, -ROUND - 24.0), left, 17, Glass.RED if _broke > 0.0 else Glass.INK, 0.5)
	var wide := 0.0
	for row in keys:
		wide += Glass.key_wide(row[0]) + 7.0 + Glass.wide(row[1], 15) + 20.0
	if keys.is_empty():
		return
	var x := -(wide - 20.0) * 0.5
	Glass.fill(_page, Rect2(x - 16.0, y - 18.0, wide + 12.0, 36.0), Glass.PANE)  # A floor in the sun is as light as the words.
	for row: Array in keys:
		x += Glass.key(_page, Vector2(x, y), row[0]) + 7.0
		x += Glass.write(_page, Vector2(x, y + 5.0), row[1], 15, Glass.SOFT) + 20.0
