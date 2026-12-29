extends Control
## The crosshair as it will look in play, over a day and a night in the open world. It goes round
## by itself: standing, walking, firing, and settling again, with the damage numbers as chosen.

const Style := preload("res://scripts/hud/crosshair_style.gd")
const CombatHud := preload("res://scripts/combat_hud.gd")
const HitFeedback := preload("res://scripts/hit_feedback.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const DAY := preload("res://assets/crosshair/day.jpg")
const NIGHT := preload("res://assets/crosshair/night.jpg")
const TALL := 190.0
const LOOP := 6.0
const STEPS := [[0.0, "Standing"], [1.6, "Running"], [3.2, "Firing"], [4.6, "Settling"]]
const SPREAD := 6.0  # About a rifle from the hip.
const RUN := 13.0
const KICK := 5.5
const SHOTS := [3.2, 3.38, 3.56, 3.74, 3.92, 4.1]
const HEAD_SHOT := 5

var style: Dictionary
var numbers := "Add up"
var _clock := 0.0
var _bloom := 0.0
var _heat := 0.0


func _ready() -> void:
	custom_minimum_size.y = TALL
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var before := _clock
	_clock = fmod(_clock + delta, LOOP * 2.0)
	var now := fmod(_clock, LOOP)
	for at: float in SHOTS:
		if fmod(before, LOOP) < at and now >= at:
			_heat += KICK
	_heat *= exp(-6.5 * delta)
	var goal := _heat + (RUN if now >= 1.6 and now < 3.0 else 0.0)
	_bloom = lerpf(_bloom, goal, 1.0 - exp(-(30.0 if goal > _bloom else 15.0) * delta))
	queue_redraw()


func _draw() -> void:
	if style.is_empty():
		return
	var by_night := _clock >= LOOP
	var now := fmod(_clock, LOOP)
	var shown: Texture2D = NIGHT if by_night else DAY
	# Fills the box from the middle of the picture, whatever shape the box has.
	var share := maxf(size.x / shown.get_width(), size.y / shown.get_height())
	var part := size / share
	draw_texture_rect_region(shown, Rect2(Vector2.ZERO, size), Rect2((shown.get_size() - part) * 0.5, part))
	var center := size * 0.5
	Style.paint(self, center, style, Style.gap_of(style, SPREAD, _bloom))
	_draw_numbers(center, now)
	var word := ""
	for step: Array in STEPS:
		if now >= step[0]:
			word = step[1]
	Glass.write(self, Vector2(18, size.y - 16), word, 17)
	Glass.write(self, Vector2(size.x - 18, size.y - 16), "Night" if by_night else "Day", 17, Glass.SOFT, 1.0)


func _draw_numbers(center: Vector2, now: float) -> void:
	if numbers == "Off":
		return
	var sum := 0.0
	var latest := -1
	for i in SHOTS.size():
		if now < SHOTS[i]:
			break
		var hurt := 0.68 if i == HEAD_SHOT else 0.34
		sum += hurt
		latest = i
		if numbers == "Each hit":
			_number(center, i, hurt, now, Vector2([0.0, 18.0, 6.0][i % 3], [0.0, -12.0, 12.0][i % 3]))
	if numbers == "Add up" and latest >= 0:
		_number(center, latest, sum, now, Vector2.ZERO)


func _number(center: Vector2, shot: int, amount: float, now: float, aside: Vector2) -> void:
	var age: float = now - SHOTS[shot]
	if age < CombatHud.NUMBER_TIME:
		CombatHud.paint_number(self, center, Weapons.damage_words(amount), HitFeedback.TINTS[HitFeedback.Kind.HEAD if shot == HEAD_SHOT else HitFeedback.Kind.BODY], age, Prefs.reduced_flashes(), aside)
