extends Node
## Hardware and Scrap on the player as two short lines, and at home what is stored as a third. hud/hud_dock.gd gives them their place in the corner.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const MoneyKey := preload("res://scripts/world_gen/money_key.gd")
const Materials := preload("res://scripts/trade/materials.gd")
const LOOK_EVERY := 0.25
const HARDWARE := Color("E8C547")
const EMERALD := UiKit.GOOD
const SCRAP := Color("D4A054")
const STEEL := UiKit.MUTED

var keeper: Node
var _hardware := _label()
var _scrap := _label()
var _stored := _label()
var _look_wait := 0.0
var _told := Vector2i(-1, -1)


func _init() -> void:
	name = "WalletChips"
	add_child(_hardware)
	add_child(_scrap)
	add_child(_stored)
	_stored.add_theme_color_override("font_color", STEEL)
	_stored.add_theme_font_size_override("font_size", 14)
	_stored.hide()


func _ready() -> void:
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _process(delta: float) -> void:
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		var stored: Vector2i = keeper.within_reach() - Vector2i(keeper.hardware, keeper.scrap)
		_stored.visible = stored != Vector2i.ZERO
		var kept: String = Materials.short_words(keeper.stored_materials()) if keeper.has_method("stored_materials") else MoneyKey.grouped(stored.y)
		_stored.text = "STORED  %s  ·  %s" % [MoneyKey.grouped(stored.x), kept if kept != "" else "0"]
	var now := Vector2i(keeper.hardware, keeper.scrap)
	var held: String = Materials.short_words(keeper.materials) if keeper.get("materials") != null else ""
	_scrap.text = held if held != "" else "MATERIALS  0"
	_scrap.add_theme_color_override("font_color", SCRAP if now.y > 0 else STEEL)
	if now == _told:
		return
	_told = now
	_hardware.text = "HARDWARE  %s" % MoneyKey.grouped(now.x)
	_hardware.add_theme_color_override("font_color", EMERALD if now.x > 0 else HARDWARE)
	_scrap.add_theme_color_override("font_color", SCRAP if now.y > 0 else STEEL)


func money_chips() -> Array:
	return [_hardware, _scrap, _stored]


func chip_text() -> String:
	return "%s\n%s" % [_hardware.text, _scrap.text]


static func _label() -> Label:
	var made := Label.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_size_override("font_size", 16)
	return made


func _apply_settings() -> void:
	HUD_PREFS.contrast_label(_hardware)
	HUD_PREFS.contrast_label(_scrap)
	HUD_PREFS.contrast_label(_stored)
