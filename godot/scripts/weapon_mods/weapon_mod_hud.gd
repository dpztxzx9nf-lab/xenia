extends CanvasLayer
## The mods on the weapon in hand: a badge with a picture and a name for each, over the place of
## the gadgets. And a banner for a blueprint that has just been found.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Icons := preload("res://scripts/weapon_mods/weapon_mod_icons.gd")

const INK := UiKit.INK
const PLATE := Color(UiKit.PLATE, 0.78)
const ROW := Vector2(232.0, 36.0)
const GAP := 6.0
const FOOT := -270.0  # Clear of the gadgets' card and what stands over it.
const BANNER := Vector2(560.0, 74.0)
const BANNER_FOR := 5.0
const BADGES_FOR := 4.0

var banner_left := 0.0

var _player: CharacterBody3D
var _low: Control
var _high: Control
var _badges := Control.new()
var _banner := Control.new()
var _shown: Array = []
var _badges_left := 0.0
var _found := ""


func setup(player: CharacterBody3D) -> void:
	name = "WeaponModHud"
	layer = 6
	_player = player


func _ready() -> void:
	_low = HUD_PREFS.anchored_group(self, Control.PRESET_BOTTOM_RIGHT, Vector2(-36, -24))
	_high = HUD_PREFS.anchored_group(self, Control.PRESET_CENTER_TOP, Vector2(0, 240))
	_badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badges.position = Vector2(-ROW.x, FOOT)
	_badges.draw.connect(_draw_badges)
	_low.add_child(_badges)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.position = Vector2(-BANNER.x * 0.5, 0)
	_banner.size = BANNER
	_banner.draw.connect(_draw_banner)
	_banner.hide()
	_high.add_child(_banner)
	TopBanners.join(_high, TopBanners.Row.BLUEPRINT, false)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _apply_settings() -> void:
	for group: Control in [_low, _high]:
		group.scale = Vector2.ONE * HUD_PREFS.hud_scale()


## "BATTERY COIL", or "" with nothing on the weapon in hand.
func badge_text() -> String:
	return "  ".join(_shown.map(func(id: String) -> String: return Registry.SPECS[id]["short"])) if visible and _badges.visible else ""


func found(id: String) -> void:
	_found = id
	banner_left = BANNER_FOR
	_banner.show()
	_banner.queue_redraw()


func banner_text() -> String:
	return "BLUEPRINT FOUND   %s" % Registry.label_of(_found) if banner_left > 0.0 else ""


func _process(delta: float) -> void:
	visible = not Boot.map_open and not _player.dying and not _player.overlay_locked
	var now := Registry.on(String(_player.weapon))
	if now != _shown:
		_shown = now.duplicate()
		_badges_left = BADGES_FOR
		_badges.queue_redraw()
	# What is on the gun is in the backpack too, so here it is only told as it comes into the hand.
	if visible:
		_badges_left = maxf(0.0, _badges_left - delta)
	_badges.visible = not _shown.is_empty() and _badges_left > 0.0
	_badges.modulate.a = clampf(_badges_left * 2.0, 0.0, 1.0)
	if banner_left > 0.0:
		banner_left -= delta
		_banner.modulate.a = clampf(banner_left * 2.0, 0.0, 1.0)
		_banner.visible = banner_left > 0.0


static func _plate(tint: Color) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(8)
	skin.border_color = tint
	skin.border_width_left = 5
	return skin


func _draw_badges() -> void:
	var font := ThemeDB.fallback_font
	for i in _shown.size():
		var id: String = _shown[i]
		var tint := Registry.tint_of(id)
		var at := Vector2(0.0, -(ROW.y + GAP) * (_shown.size() - 1 - i))
		_badges.draw_style_box(_plate(tint), Rect2(at, ROW))
		Icons.draw(_badges, id, at + Vector2(28.0, ROW.y * 0.5), 11.0, tint)
		_badges.draw_string(font, at + Vector2(50.0, 24.0), Registry.SPECS[id]["short"], HORIZONTAL_ALIGNMENT_LEFT, ROW.x - 58.0, 17, INK)


func _draw_banner() -> void:
	if _found == "":
		return
	var font := ThemeDB.fallback_font
	var tint := Registry.tint_of(_found)
	_banner.draw_style_box(_plate(tint), Rect2(Vector2.ZERO, BANNER))
	Icons.draw(_banner, _found, Vector2(42.0, BANNER.y * 0.5), 20.0, tint)
	_banner.draw_string(font, Vector2(80.0, 32.0), "BLUEPRINT FOUND   %s" % Registry.label_of(_found), HORIZONTAL_ALIGNMENT_LEFT, BANNER.x - 92.0, 21, INK)
	_banner.draw_string(font, Vector2(80.0, 57.0), "Build it at any Weapon Bench", HORIZONTAL_ALIGNMENT_LEFT, BANNER.x - 92.0, 16, UiKit.MUTED)
