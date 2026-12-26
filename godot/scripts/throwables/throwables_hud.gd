extends CanvasLayer
## The gadget in hand on the screen: its picture, its name, how many there are and the keys for
## it. Over it, how many C4 charges are armed. And when a tripwire goes, where that was.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")

const INK := Color("FFF4D6")
const MUTED := Color("AEBBC9")
const RED := Color("FF4A3D")
const PLATE := Color(0.045, 0.07, 0.10, 0.78)
const SIZE := Vector2(292.0, 60.0)
const ARMED_SIZE := Vector2(292.0, 28.0)
const BANNER := Vector2(430.0, 62.0)
const BANNER_FOR := 7.0
const NOTE_FOR := 2.4

var breach_left := 0.0
var breaches := 0

var _keeper: Node3D
var _player: CharacterBody3D
var _low: Control
var _high: Control
var _card := Control.new()
var _banner := Control.new()
var _voice := AudioStreamPlayer.new()
var _breach_at := Vector3.ZERO  # In the keeper's space, which moves with the origin.
var _breach_words := ""
var _note := ""
var _note_left := 0.0
var _clock := 0.0


func setup(keeper: Node3D, player: CharacterBody3D) -> void:
	name = "ThrowablesHud"
	layer = 6
	_keeper = keeper
	_player = player


func _ready() -> void:
	_low = HUD_PREFS.anchored_group(self, Control.PRESET_BOTTOM_RIGHT, Vector2(-36, -24))
	_high = HUD_PREFS.anchored_group(self, Control.PRESET_CENTER_TOP, Vector2(0, 168))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.position = Vector2(-SIZE.x, -236)
	_card.size = Vector2(SIZE.x, SIZE.y + ARMED_SIZE.y + 6.0)
	_card.draw.connect(_draw_card)
	_low.add_child(_card)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.position = Vector2(-BANNER.x * 0.5, 0)
	_banner.size = BANNER
	_banner.draw.connect(_draw_banner)
	_high.add_child(_banner)
	TopBanners.join(_high, TopBanners.Row.BREACH, false)
	_voice.bus = WorldSfx.effects_bus()
	_voice.volume_db = -8.0
	add_child(_voice)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _apply_settings() -> void:
	for group: Control in [_low, _high]:
		group.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func say(cue: String) -> void:
	if not WorldSfx.silent:
		_voice.stream = Sounds.cue(cue)
		_voice.play()


## Why nothing happened, in place of the keys for a moment.
func note(words: String) -> void:
	_note = words
	_note_left = NOTE_FOR


func breach(at: Vector3, place: String, whose := "") -> void:
	breaches += 1
	breach_left = BANNER_FOR
	_breach_at = at
	_breach_words = place if whose == "" else "%s   ·   %s's wire" % [place, whose]


# What it says, in words

func is_shown() -> bool:
	return visible and _card.visible


## "Frag Grenade ×2   [G] Throw   [5] Next", or "" with an empty pouch.
func status() -> String:
	if _keeper.total() == 0:
		return ""
	return "%s ×%d   %s" % [Gadgets.label_of(_keeper.selected), _keeper.counts[_keeper.selected], hints()]


func hints() -> String:
	if _note_left > 0.0:
		return _note
	var pad := not Input.get_connected_joypads().is_empty()
	var verb: String = Gadgets.SPECS[_keeper.selected]["verb"]
	return ("[Aim + Right] %s   [Aim + Left] Next" if pad else "[" + OS.get_keycode_string(_keeper.USE_KEY) + "] %s   [" + OS.get_keycode_string(_keeper.CYCLE_KEY) + "] Next") % verb


## "2 C4 ARMED   [J] Detonate", or "" when none is planted.
func armed_text() -> String:
	var count: int = _keeper.armed()
	if count == 0:
		return ""
	var pad := not Input.get_connected_joypads().is_empty()
	return "%d C4 ARMED   [%s] Detonate" % [count, "Aim + Hold Left" if pad else OS.get_keycode_string(_keeper.BLOW_KEY)]


func breach_text() -> String:
	return "TRIPWIRE BREACH   %s   ·   %d m" % [_breach_words, roundi(breach_gap())] if breach_left > 0.0 else ""


func breach_gap() -> float:
	return _keeper.to_global(_breach_at).distance_to(_player.global_position)


## Radians clockwise from straight ahead to the breach.
func breach_bearing() -> float:
	var camera := get_viewport().get_camera_3d()
	var ahead := -(camera.global_basis if camera else _player.global_basis).z.slide(Vector3.UP)
	var out := (_keeper.to_global(_breach_at) - _player.global_position).slide(Vector3.UP)
	return -ahead.signed_angle_to(out, Vector3.UP) if ahead.length() > 0.01 and out.length() > 0.01 else 0.0


# Drawing

func _process(delta: float) -> void:
	_clock += delta
	_note_left = maxf(0.0, _note_left - delta)
	breach_left = maxf(0.0, breach_left - delta)
	visible = not Boot.map_open and not _player.dying and not _player.overlay_locked
	_card.visible = _keeper.total() > 0 or _keeper.armed() > 0 or _note_left > 0.0
	_banner.visible = breach_left > 0.0
	if _card.visible:
		_card.queue_redraw()
	if _banner.visible:
		_banner.queue_redraw()


static func _skin(back: Color, edge: Color) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = back
	skin.set_corner_radius_all(8)
	skin.border_width_left = 5
	skin.border_color = edge
	return skin


func _draw_card() -> void:
	var font := _card.get_theme_default_font()
	var count: int = _keeper.armed()
	if count > 0:
		var beat := 0.55 + 0.45 * float(fmod(_clock, 0.9) < 0.45 or HUD_PREFS.reduced_flashes())
		_card.draw_style_box(_skin(PLATE, RED), Rect2(Vector2.ZERO, ARMED_SIZE))
		_card.draw_circle(Vector2(20, ARMED_SIZE.y * 0.5), 5.0, Color(RED, beat))
		_card.draw_string(font, Vector2(34, 20), armed_text(), HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 42.0, 15, INK)
	if _keeper.total() == 0 and _note_left <= 0.0:
		return
	var id: String = _keeper.selected
	var tint := Gadgets.tint_of(id)
	var top := ARMED_SIZE.y + 6.0
	_card.draw_style_box(_skin(PLATE, tint), Rect2(Vector2(0, top), SIZE))
	_icon(_card, id, Vector2(36, top + 30), tint)
	_card.draw_string(font, Vector2(66, top + 25), Gadgets.label_of(id), HORIZONTAL_ALIGNMENT_LEFT, 170, 18, INK)
	_card.draw_string(font, Vector2(236, top + 26), "×%d" % _keeper.counts[id], HORIZONTAL_ALIGNMENT_RIGHT, 44, 22, tint)
	_card.draw_string(font, Vector2(66, top + 47), hints(), HORIZONTAL_ALIGNMENT_LEFT, 170, 13, MUTED)
	# One dot for each kind, lit where there is any.
	for i in Gadgets.ORDER.size():
		var kind := Gadgets.ORDER[i]
		var at := Vector2(244 + i * 12, top + 44)
		_card.draw_circle(at, 4.0 if kind == id else 3.0, Gadgets.tint_of(kind) if _keeper.counts[kind] > 0 else Color(MUTED, 0.3))


static func _icon(on: Control, id: String, at: Vector2, tint: Color) -> void:
	match id:
		"molotov":
			on.draw_rect(Rect2(at + Vector2(-7, -4), Vector2(14, 21)), Color("5E9455"))
			on.draw_rect(Rect2(at + Vector2(-3, -12), Vector2(6, 9)), Color("5E9455"))
			on.draw_rect(Rect2(at + Vector2(-7, 3), Vector2(14, 7)), Color("D8C79A"))
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-5, -12), at + Vector2(-2, -19), at + Vector2(1, -24), at + Vector2(5, -17), at + Vector2(4, -12)]), tint)
		"frag":
			on.draw_circle(at + Vector2(0, 4), 12.0, tint.darkened(0.25))
			for y: float in [-1.0, 4.0, 9.0]:
				on.draw_line(at + Vector2(-10, y), at + Vector2(10, y), tint.darkened(0.55), 1.5)
			on.draw_rect(Rect2(at + Vector2(-4, -14), Vector2(8, 7)), Color("9AA2A8"))
			on.draw_line(at + Vector2(3, -13), at + Vector2(12, -4), Color("9AA2A8"), 3.0)
			on.draw_arc(at + Vector2(-8, -12), 4.0, 0.0, TAU, 14, Color("9AA2A8"), 1.6)
		"c4":
			on.draw_rect(Rect2(at + Vector2(-16, -8), Vector2(32, 20)), Color("C9B98C"))
			for x: float in [-11.0, 7.0]:
				on.draw_rect(Rect2(at + Vector2(x, -9), Vector2(4, 22)), Color("2B2E33"))
			on.draw_rect(Rect2(at + Vector2(-6, -3), Vector2(12, 10)), Color("22252A"))
			on.draw_circle(at + Vector2(0, 2), 2.6, tint)
			on.draw_line(at + Vector2(4, -3), at + Vector2(8, -18), Color("9AA2A8"), 1.6)
		_:
			for x: float in [-14.0, 14.0]:
				on.draw_line(at + Vector2(x, -12), at + Vector2(x, 14), Color("8A6238"), 4.0)
			on.draw_line(at + Vector2(-14, 2), at + Vector2(14, 2), INK, 1.4)
			on.draw_rect(Rect2(at + Vector2(10, -10), Vector2(8, 11)), Color("C5281F"))
			on.draw_circle(at + Vector2(14, -14), 4.0, tint)


func _draw_banner() -> void:
	var font := _banner.get_theme_default_font()
	var fade := clampf(breach_left / 0.6, 0.0, 1.0)
	var beat := 1.0 if HUD_PREFS.reduced_flashes() else 0.7 + 0.3 * sin(_clock * 9.0)
	_banner.draw_style_box(_skin(Color(0.16, 0.03, 0.03, 0.86 * fade), Color(RED, fade * beat)), Rect2(Vector2.ZERO, BANNER))
	# An arrow that turns to where it is.
	var middle := Vector2(38, BANNER.y * 0.5)
	_banner.draw_arc(middle, 21.0, 0.0, TAU, 32, Color(INK, 0.3 * fade), 1.5)
	var turn := breach_bearing()
	var arrow := PackedVector2Array()
	for tip: Vector2 in [Vector2(0, -17), Vector2(11, 12), Vector2(0, 5), Vector2(-11, 12)]:
		arrow.append(middle + tip.rotated(turn))
	_banner.draw_colored_polygon(arrow, Color(RED.lightened(0.15), fade * beat))
	_banner.draw_string(font, Vector2(72, 27), "TRIPWIRE BREACH", HORIZONTAL_ALIGNMENT_LEFT, 240, 22, Color(INK, fade))
	_banner.draw_string(font, Vector2(72, 48), _breach_words, HORIZONTAL_ALIGNMENT_LEFT, 270, 15, Color(MUTED, fade))
	_banner.draw_string(font, Vector2(320, 39), "%d m" % roundi(breach_gap()), HORIZONTAL_ALIGNMENT_RIGHT, 96, 24, Color(INK, fade))
