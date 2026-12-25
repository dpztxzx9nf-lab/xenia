extends "res://scripts/arena_hud.gd"
## The Zombie Rounds display: round badge, zombies left, points, health and armor, round
## banners, short callouts when plates break or a howler rallies the dead, the Riot
## Commander's plates and health, timers for what the dead dropped, and the weapon's tier.

const Backing := preload("res://scripts/hud_backing.gd")
const Drops := preload("res://scripts/zrounds_drops.gd")
const Upgrades := preload("res://scripts/zrounds_upgrades.gd")
const FILL := Color(0.045, 0.07, 0.10, 0.86)
const TRACK := Color(1, 1, 1, 0.13)
const ORANGE := Color("F56B1A")
const LOW := Color("F0402E")
const ARMOR := Color("4DB8F5")
const SOFT := Color("C9D3DE")
const NOTE := Color("FFE9C4")
const BAR := 280.0
const PLATE := 30.0
const CALLOUT_TIME := 1.9
const MOST_CALLOUTS := 3
const COMMAND_BAR := 520.0
const BOOST := Vector2(238, 54)

var _score: Control
var _number: Label
var _left: Label
var _wave_fill: Panel
var _vitals: Control
var _health_text: Label
var _health_bar: Panel
var _health_skin: StyleBoxFlat
var _armor_row: Control
var _armor_text: Label
var _plate_slots: Array[Panel] = []
var _plate_fills: Array[Panel] = []
var _banner: Control
var _banner_title: Label
var _banner_line: ColorRect
var _banner_note: Label
var _banner_plate: Panel
var _banner_tween: Tween
var _callouts: VBoxContainer
var _command: Control
var _command_armor: Panel
var _command_health: Panel
var _boost_row: Control
var _boosts: Array[Dictionary] = []
var _tier_badge: Panel
var _tier_mark: Label
var _tier_skin: StyleBoxFlat


func _ready() -> void:
	super._ready()
	_round.hide()
	_score = HUD_PREFS.anchored_group(self, Control.PRESET_TOP_LEFT, Vector2(24, 24))
	_panel(_score, Rect2(0, 0, 330, 92), FILL, 12)
	_panel(_score, Rect2(0, 0, 92, 92), ORANGE, 12)
	_text(_score, "ROUND", 14, Color.WHITE, Rect2(0, 9, 92, 20), HORIZONTAL_ALIGNMENT_CENTER)
	_number = _text(_score, "", 46, Color.WHITE, Rect2(0, 23, 92, 62), HORIZONTAL_ALIGNMENT_CENTER)
	for label: Label in [_points, _gain, _team]:
		label.reparent(_score, false)
	_points.position = Vector2(108, 4)
	_team.position = Vector2(4, 102)
	_left = _text(_score, "", 15, SOFT, Rect2(108, 49, 210, 22))
	_panel(_score, Rect2(108, 75, 208, 6), TRACK, 3)
	_wave_fill = _panel(_score, Rect2(108, 75, 208, 6), GOLD, 3)
	_build_vitals()
	_build_banner()
	_build_command()
	_build_boosts()
	_callouts = VBoxContainer.new()
	_callouts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callouts.add_theme_constant_override("separation", 6)
	_callouts.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_callouts.offset_left = -300
	_callouts.offset_right = 300
	_callouts.offset_top = 262
	add_child(_callouts)
	Backing.behind([_prompt] as Array[Control], false, Vector2(16, 8))
	Backing.behind([_phase] as Array[Control], true, Vector2(16, 6))
	_apply_settings()


func _build_vitals() -> void:
	_vitals = HUD_PREFS.anchored_group(self, Control.PRESET_BOTTOM_LEFT, Vector2(36, -24))
	_text(_vitals, "HEALTH", 14, SOFT, Rect2(0, -82, 120, 20))
	_health_text = _text(_vitals, "", 20, Color.WHITE, Rect2(BAR - 120, -89, 120, 28), HORIZONTAL_ALIGNMENT_RIGHT)
	_panel(_vitals, Rect2(0, -59, BAR, 16), FILL, 5)
	_health_bar = _panel(_vitals, Rect2(0, -59, BAR, 16), ORANGE, 5)
	_health_skin = _health_bar.get_theme_stylebox("panel")
	_armor_row = Control.new()
	_armor_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals.add_child(_armor_row)
	_text(_armor_row, "ARMOR", 14, SOFT, Rect2(0, -126, 120, 20))
	_armor_text = _text(_armor_row, "", 20, ARMOR, Rect2(BAR - 120, -133, 120, 28), HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 3:
		var slot := Rect2(i * (BAR + 6.0) / 3.0, -103, (BAR - 12.0) / 3.0, 10)
		_plate_slots.append(_panel(_armor_row, slot, FILL, 4))
		_plate_fills.append(_panel(_armor_row, slot, ARMOR, 4))


func _build_banner() -> void:
	_banner = HUD_PREFS.anchored_group(self, Control.PRESET_CENTER_TOP, Vector2(0, 118))
	_banner_title = _text(_banner, "", 62, Color.WHITE, Rect2(-450, 0, 900, 84), HORIZONTAL_ALIGNMENT_CENTER)
	_banner_line = ColorRect.new()
	_banner_line.color = ORANGE
	_banner_line.position = Vector2(-90, 84)
	_banner_line.size = Vector2(180, 4)
	_banner_line.pivot_offset = Vector2(90, 2)
	_banner_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(_banner_line)
	_banner_plate = _panel(_banner, Rect2(0, 95, 0, 34), FILL, 8)
	_banner_note = _text(_banner, "", 20, NOTE, Rect2(-450, 97, 900, 30), HORIZONTAL_ALIGNMENT_CENTER)
	_banner.modulate.a = 0.0


func _apply_settings() -> void:
	if _callouts == null:
		return  # The base display calls this before the rest is built.
	var factor := Vector2.ONE * HUD_PREFS.hud_scale()
	for group: Control in [_score, _vitals, _banner, _command, _boost_row]:
		group.scale = factor
	for label: Label in [_phase, _prompt]:
		label.pivot_offset = Vector2(330, 0)
		label.scale = factor
	_callouts.pivot_offset = Vector2(300, 0)
	_callouts.scale = factor
	for label: Label in find_children("*", "Label", true, false):
		# Text straight on the scene needs an edge. On a panel it does not.
		HUD_PREFS.contrast_label(label, 8 if label == _banner_title else (4 if label in [_team, _gain] else 0))


## Everything that belongs to a run in progress, or nothing before it starts.
func set_wave(number: int, left: int, total: int, kills: int) -> void:
	_score.visible = number > 0
	_vitals.visible = number > 0
	_number.text = str(number)
	_left.text = "%d LEFT   /   %d %s" % [left, kills, "KILL" if kills == 1 else "KILLS"]
	_fill(_wave_fill, 208.0, float(left) / maxi(total, 1))


func set_vitals(health: float, most: float, plates: float, level: int) -> void:
	_health_text.text = str(ceili(health))
	var share := clampf(health / maxf(most, 1.0), 0.0, 1.0)
	_fill(_health_bar, BAR, share)
	_health_skin.bg_color = LOW if share <= 0.3 else ORANGE
	_armor_row.visible = level > 0
	_armor_text.text = str(ceili(plates))
	for i in 3:
		_plate_slots[i].visible = i < level
		_fill(_plate_fills[i], (BAR - 12.0) / 3.0, clampf(plates / PLATE - i, 0.0, 1.0))


# Plates over health, across the top while the Commander stands.
func _build_command() -> void:
	_command = HUD_PREFS.anchored_group(self, Control.PRESET_CENTER_TOP, Vector2(0, 20))
	var left := -COMMAND_BAR * 0.5
	_panel(_command, Rect2(left - 14, 0, COMMAND_BAR + 28, 78), FILL, 10)
	_panel(_command, Rect2(left - 14, 0, 6, 78), LOW, 3)
	_text(_command, "ARMORED RIOT COMMANDER", 19, Color.WHITE, Rect2(left, 5, 360, 26))
	_text(_command, "ARMOR  /  HEALTH", 13, SOFT, Rect2(left + COMMAND_BAR - 160, 10, 160, 20), HORIZONTAL_ALIGNMENT_RIGHT)
	_panel(_command, Rect2(left, 35, COMMAND_BAR, 12), TRACK, 3)
	_command_armor = _panel(_command, Rect2(left, 35, COMMAND_BAR, 12), ARMOR, 3)
	for i in range(1, 8):
		_panel(_command, Rect2(left + COMMAND_BAR * i / 8.0 - 1.5, 35, 3, 12), Color(FILL, 1.0), 0)
	_panel(_command, Rect2(left, 53, COMMAND_BAR, 15), TRACK, 3)
	_command_health = _panel(_command, Rect2(left, 53, COMMAND_BAR, 15), LOW, 3)
	_command.hide()


## The bar from the base display makes way for this one. Below zero there is no boss.
func set_boss(amount: float) -> void:
	_boss_box.hide()
	if _command == null:
		return
	_command.visible = amount >= 0.0
	_fill(_command_health, COMMAND_BAR, clampf(amount, 0.0, 1.0))


func set_boss_armor(share: float) -> void:
	_fill(_command_armor, COMMAND_BAR, clampf(share, 0.0, 1.0))


func _build_boosts() -> void:
	_boost_row = HUD_PREFS.anchored_group(self, Control.PRESET_CENTER_BOTTOM, Vector2(0, -30))
	for row: Array in [[Drops.Kind.DOUBLE, "2X", Drops.DOUBLE_TIME], [Drops.Kind.INSTA, "1HIT", Drops.INSTA_TIME]]:
		var tint: Color = Drops.TINTS[row[0]]
		var pill := Control.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boost_row.add_child(pill)
		_panel(pill, Rect2(Vector2(0, -BOOST.y), BOOST), FILL, 9)
		_panel(pill, Rect2(0, -BOOST.y, 54, BOOST.y), tint, 9)
		_text(pill, row[1], 24 if row[1] == "2X" else 17, Color("1B2130") if row[0] == Drops.Kind.DOUBLE else Color.WHITE, Rect2(0, -BOOST.y + (9 if row[1] == "2X" else 14), 54, 30), HORIZONTAL_ALIGNMENT_CENTER)
		_text(pill, Drops.TITLES[row[0]], 14, Color.WHITE, Rect2(64, -BOOST.y + 11, 126, 20))
		var clock := _text(pill, "", 24, tint, Rect2(182, -BOOST.y + 3, 48, 32), HORIZONTAL_ALIGNMENT_RIGHT)
		_panel(pill, Rect2(64, -13, 164, 5), TRACK, 2)
		_boosts.append({"pill": pill, "clock": clock, "bar": _panel(pill, Rect2(64, -13, 164, 5), tint, 2), "whole": row[2]})


## Seconds left of Double Points and Insta-Kill.
func set_boosts(double_left: float, insta_left: float) -> void:
	var lefts := [double_left, insta_left]
	var shown := int(double_left > 0.0) + int(insta_left > 0.0)
	var x := -0.5 * (shown * BOOST.x + maxi(0, shown - 1) * 12.0)
	for i in 2:
		var it := _boosts[i]
		var left: float = lefts[i]
		it["pill"].visible = left > 0.0
		if left <= 0.0:
			continue
		it["pill"].position.x = x
		x += BOOST.x + 12.0
		it["clock"].text = str(ceili(left))
		_fill(it["bar"], 164.0, clampf(left / float(it["whole"]), 0.0, 1.0))
		# The last seconds pulse.
		it["pill"].modulate.a = 1.0 if left > 5.0 or HUD_PREFS.reduced_flashes() else 0.72 + 0.28 * cos(left * TAU)


## Stands after the name of the weapon in hand. The first tier has no badge.
func set_tier(beside: Label, tier: int) -> void:
	if _tier_badge == null:
		_tier_badge = _panel(beside, Rect2(0, -1, 72, 24), Color.WHITE, 6)
		_tier_skin = _tier_badge.get_theme_stylebox("panel")
		_tier_mark = _text(_tier_badge, "", 15, Color("10151F"), Rect2(0, 1, 72, 22), HORIZONTAL_ALIGNMENT_CENTER)
	_tier_badge.visible = tier > Upgrades.FIRST
	if not _tier_badge.visible:
		return
	_tier_mark.text = Upgrades.MARKS[tier]
	_tier_skin.bg_color = Upgrades.TINTS[tier]
	var wide := beside.get_theme_font("font").get_string_size(beside.text, HORIZONTAL_ALIGNMENT_LEFT, -1, beside.get_theme_font_size("font_size")).x
	_tier_badge.position.x = wide + 10.0


func show_banner(title: String, note: String, tint := ORANGE) -> void:
	if _banner_tween:
		_banner_tween.kill()
	_banner_title.text = title
	_banner_note.text = note
	var wide := _banner_note.get_theme_font("font").get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 32.0
	_banner_plate.position.x = -wide * 0.5
	_banner_plate.size.x = wide
	_banner_line.color = tint
	var calm := HUD_PREFS.reduced_flashes()
	_banner.offset_top = 118.0 if calm else 96.0
	_banner_line.scale.x = 1.0 if calm else 0.0
	_banner_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.3)
	_banner_tween.parallel().tween_property(_banner, "offset_top", 118.0, 0.45)
	_banner_tween.parallel().tween_property(_banner_line, "scale:x", 1.0, 0.6)
	_banner_tween.tween_interval(2.6)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.5)


func callout(text: String, tint: Color) -> void:
	while _callouts.get_child_count() >= MOST_CALLOUTS:
		var oldest := _callouts.get_child(0)
		_callouts.remove_child(oldest)
		oldest.queue_free()
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var skin := _skin(FILL, 8)
	skin.border_color = tint
	skin.border_width_left = 5
	skin.content_margin_left = 16
	skin.content_margin_right = 14
	skin.content_margin_top = 4
	skin.content_margin_bottom = 5
	pill.add_theme_stylebox_override("panel", skin)
	var words := Label.new()
	words.text = text
	words.add_theme_font_size_override("font_size", 18)
	HUD_PREFS.contrast_label(words, 0)
	pill.add_child(words)
	_callouts.add_child(pill)
	var fade := pill.create_tween()
	fade.tween_interval(CALLOUT_TIME)
	fade.tween_property(pill, "modulate:a", 0.0, 0.35)
	fade.tween_callback(pill.queue_free)


## Clear whatever the last run left on screen.
func restart() -> void:
	super.restart()
	for pill in _callouts.get_children():
		pill.queue_free()


func set_points(value: int) -> void:
	super.set_points(value)
	_gain.position = Vector2(118.0 + _points.get_theme_font("font").get_string_size(_points.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x, 12)


func _fill(bar: Panel, whole: float, share: float) -> void:
	bar.visible = share > 0.0
	bar.size.x = maxf(whole * share, 4.0)


func _panel(on: Control, area: Rect2, tint: Color, radius: int) -> Panel:
	var made := Panel.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.position = area.position
	made.size = area.size
	made.add_theme_stylebox_override("panel", _skin(tint, radius))
	on.add_child(made)
	return made


func _skin(tint: Color, radius: int) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = tint
	skin.set_corner_radius_all(radius)
	return skin


func _text(on: Control, words: String, points: int, tint: Color, area: Rect2, side := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := Label.new()
	made.text = words
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_size_override("font_size", points)
	made.add_theme_color_override("font_color", tint)
	made.horizontal_alignment = side
	made.position = area.position
	made.size = area.size
	on.add_child(made)
	return made
