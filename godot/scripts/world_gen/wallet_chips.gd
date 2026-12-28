extends Node
## Cash and Scrap as two short lines. hud/hud_dock.gd gives them their place in the corner.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const CASH := Color("E8C547")
const EMERALD := UiKit.GOOD
const SCRAP := Color("D4A054")
const STEEL := UiKit.MUTED

var keeper: Node
var _cash := _label()
var _scrap := _label()
var _told := Vector2i(-1, -1)


func _init() -> void:
	name = "WalletChips"
	add_child(_cash)
	add_child(_scrap)


func _ready() -> void:
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _process(_delta: float) -> void:
	var now := Vector2i(keeper.cash, keeper.scrap)
	if now == _told:
		return
	_told = now
	_cash.text = "$  %d" % now.x
	_cash.add_theme_color_override("font_color", EMERALD if now.x > 0 else CASH)
	_scrap.text = "SCRAP  %d" % now.y
	_scrap.add_theme_color_override("font_color", SCRAP if now.y > 0 else STEEL)


func money_chips() -> Array:
	return [_cash, _scrap]


func chip_text() -> String:
	return "%s\n%s" % [_cash.text, _scrap.text]


static func _label() -> Label:
	var made := Label.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_size_override("font_size", 16)
	return made


func _apply_settings() -> void:
	HUD_PREFS.contrast_label(_cash)
	HUD_PREFS.contrast_label(_scrap)
