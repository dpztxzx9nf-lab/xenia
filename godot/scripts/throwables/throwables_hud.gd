extends CanvasLayer
## The gadget in hand on the screen, over the corner: its name, how many there are and the keys
## for it. Over it, how many C4 charges are armed. And when a tripwire goes, where that was.

const Glass := preload("res://scripts/hud/glass.gd")
const CornerHud := preload("res://scripts/hud/corner_hud.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")

const INK := Color("FFF4D6")
const MUTED := Color("AEBBC9")
const RED := Color("FF4A3D")
const PLATE := Glass.PANE
const SIZE := Vector2(292.0, 54.0)
const ARMED_SIZE := Vector2(292.0, 28.0)
const BANNER := Vector2(430.0, 62.0)
const BANNER_FOR := 7.0
const NOTE_FOR := 2.4
const TOLD_FOR := 5.0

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
var _told := ""
var _shown := 0.0
var _told_left := 0.0


func setup(keeper: Node3D, player: CharacterBody3D) -> void:
	name = "ThrowablesHud"
	layer = 6
	_keeper = keeper
	_player = player


func _ready() -> void:
	_low = HUD_PREFS.anchored_group(self, Control.PRESET_BOTTOM_RIGHT, Vector2(-42, -36))
	_high = HUD_PREFS.anchored_group(self, Control.PRESET_CENTER_TOP, Vector2(0, 168))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.position = Vector2(-SIZE.x, -CornerHud.TALL - SIZE.y - ARMED_SIZE.y - 6.0)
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
	if _kit():
		_kit().corner.hush()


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
	var pad := Controller.in_hand()
	var verb: String = Gadgets.SPECS[_keeper.selected]["verb"]
	return ("[Aim + Right] %s   [Aim + Left] Next" if pad else "[" + OS.get_keycode_string(_keeper.USE_KEY) + "] %s   [" + OS.get_keycode_string(_keeper.CYCLE_KEY) + "] Next") % verb


## "2 C4 ARMED   [J] Detonate", or "" when none is planted.
func armed_text() -> String:
	var count: int = _keeper.armed()
	if count == 0:
		return ""
	var pad := Controller.in_hand()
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


## Nothing is thrown from a seat.
func _riding() -> bool:
	var world := _keeper.get_parent()
	return world != null and world.has_method("_riding") and world._riding()


# Drawing

func _process(delta: float) -> void:
	_clock += delta
	_note_left = maxf(0.0, _note_left - delta)
	breach_left = maxf(0.0, breach_left - delta)
	visible = not Boot.map_open and not _player.dying and not _player.overlay_locked
	var chosen := "%s %d" % [_keeper.selected, _keeper.counts.get(_keeper.selected, 0)]
	if chosen != _told:
		_told = chosen
		_told_left = TOLD_FOR
		if _kit():
			_kit().corner.hush()
	_told_left = maxf(0.0, _told_left - delta)
	_card.visible = _keeper.armed() > 0 or _speaks() and not _riding()
	# It stands on the corner and goes along as that grows and shrinks.
	_shown = move_toward(_shown, 1.0, delta * 7.0) if _card.visible else 0.0
	_card.modulate.a = _shown
	var kit := _kit()
	_card.position.y = -(kit.reach() if kit else CornerHud.TALL) - _card.size.y
	_banner.visible = breach_left > 0.0
	if _card.visible:
		_card.queue_redraw()
	if _banner.visible:
		_banner.queue_redraw()


static func _skin(back: Color, edge: Color) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = back
	skin.set_corner_radius_all(22)
	skin.set_border_width_all(2)
	skin.border_color = edge
	return skin


func _draw_card() -> void:
	var count: int = _keeper.armed()
	var foot := _card.size.y
	if _speaks():
		var id: String = _keeper.selected
		var words := hints()
		var across := Glass.line(null, Vector2.ZERO, words, 15, Color.WHITE, 500)
		Glass.line(_card, Vector2(SIZE.x - across, foot - 8.0), words, 15, Glass.INK, 500, true)
		if _keeper.total() > 0:
			Glass.write(_card, Vector2(SIZE.x, foot - 32.0), "%s  ×%d" % [Gadgets.label_of(id), _keeper.counts[id]], 18, Glass.INK, 1.0, 600)
		foot -= SIZE.y
	if count > 0:
		var beat := 0.55 + 0.45 * float(fmod(_clock, 0.9) < 0.45 or HUD_PREFS.reduced_flashes())
		var words := Glass.calm(armed_text())
		var across := Glass.line(null, Vector2.ZERO, words, 17, Color.WHITE, 600)
		Glass.line(_card, Vector2(SIZE.x - across, foot - 8.0), words, 17, Glass.INK, 600, true)
		_card.draw_circle(Vector2(SIZE.x - across - 14.0, foot - 14.0), 5.0, Color(RED, beat), true, -1.0, true)


## The gadget is told of while its slot is the chosen one, right after another was chosen, and
## when something about it did not work.
func _speaks() -> bool:
	if _note_left > 0.0:
		return true
	if _keeper.total() == 0:
		return false
	var kit := _kit()
	return kit == null or kit.bag.active == 4 or _told_left > 0.0 and not kit.corner.says()


## The corner with the slots, in worlds that have one.
func _kit() -> Node:
	var hud: Variant = _keeper.get_parent().get("hud") if _keeper.get_parent() else null
	var kit: Variant = hud.get("kit") if is_instance_valid(hud) else null
	return kit if is_instance_valid(kit) else null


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
	_banner.draw_string(font, Vector2(72, 27), "Tripwire breach", HORIZONTAL_ALIGNMENT_LEFT, 240, 22, Color(INK, fade))
	_banner.draw_string(font, Vector2(72, 48), _breach_words, HORIZONTAL_ALIGNMENT_LEFT, 270, 15, Color(MUTED, fade))
	_banner.draw_string(font, Vector2(320, 39), "%d m" % roundi(breach_gap()), HORIZONTAL_ALIGNMENT_RIGHT, 96, 24, Color(INK, fade))
