extends "res://scripts/world_gen/poi_generator_hud.gd"
## What a clan base says on the screen: the Base Signature plate while someone stands inside its
## walls, and the same short banner that the generators use.

const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

enum Level { SILENT, LOW, LOUD }

const NAMES: Array[String] = ["SILENT", "LOW", "LOUD & LIT"]
const TINTS: Array[Color] = [Color("7FB8C9"), Color("F7B317"), Color("FF5A4A")]
## Metres. Nothing that carries less than the first is worth a zombie's while.
const LOW_FROM := 8.0
const LOUD_FROM := 45.0

var level := Level.SILENT

var _plate: PanelContainer
var _skin: StyleBoxFlat
var _name: Label
var _word: Label
var _reach: Label
var _parts: Label
var _power: Label
var _clean: Label
var _watch: Label


static func level_of(metres: float) -> Level:
	return Level.SILENT if metres < LOW_FROM else (Level.LOW if metres < LOUD_FROM else Level.LOUD)


func _ready() -> void:
	_plate = LootHud._plate(TINTS[0])
	_skin = _plate.get_theme_stylebox("panel") as StyleBoxFlat
	_plate.visible = false
	_plate.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_plate.offset_right = -24.0
	_plate.offset_left = -292.0
	_plate.offset_top = -40.0
	add_child(_plate)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 1)
	_plate.add_child(column)
	_name = LootHud._label(column, 13, Color("B4BDC8"))
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 12)
	column.add_child(line)
	_word = LootHud._label(line, 24, INK)
	_reach = LootHud._label(line, 24, INK)
	_parts = LootHud._label(column, 14, Color("B4BDC8"))
	_power = LootHud._label(column, 16, GREEN)
	_clean = LootHud._label(column, 14, Color("B4BDC8"))
	_watch = LootHud._label(column, 14, GOLD)
	super()
	name = "ClanBaseHud"
	# Under the lines of the supply run and the public events.
	_banner.offset_top = 186.0


## `watch` is how much of the night has been held, or below 0 when nobody is counting.
## `battery` is the bank fill from 0 to 1, or below 0 when no bank is fitted. `quiet` is true
## while the stash, bench and lamps run on solar, wind or battery instead of the gas generator.
func show_base(title: String, light: float, noise: float, power: bool, watch := -1.0, battery := -1.0, quiet := false) -> void:
	var metres := maxf(light, noise)
	level = level_of(metres)
	_plate.visible = true
	_name.text = title.to_upper()
	_word.text = NAMES[level]
	_word.add_theme_color_override("font_color", TINTS[level])
	_skin.border_color = TINTS[level]
	_reach.text = "%d m" % roundi(metres)
	_parts.text = "SIGNATURE   LIGHT %d m   NOISE %d m" % [roundi(light), roundi(noise)]
	_power.text = "POWER ON" if power else "BLACKOUT"
	_power.add_theme_color_override("font_color", GREEN if power else TINTS[0])
	if battery >= 0.0:
		_clean.text = "BATTERY  %d%%   %s" % [roundi(clampf(battery, 0.0, 1.0) * 100.0), "QUIET POWER" if quiet else ("GAS GENERATOR" if power else "BANK IDLE")]
		_clean.add_theme_color_override("font_color", GREEN if quiet else Color("B4BDC8"))
	elif power:
		_clean.text = "GAS GENERATOR"
		_clean.add_theme_color_override("font_color", Color("B4BDC8"))
	else:
		_clean.text = "CLEAN POWER  NONE FITTED"
		_clean.add_theme_color_override("font_color", TINTS[0])
	_watch.visible = watch >= 0.0
	_watch.text = "DAWN WATCH  %d%%" % floori(clampf(watch, 0.0, 1.0) * 100.0)


func hide_base() -> void:
	_plate.visible = false


## What the plate says now, or "" while it is away.
func said() -> String:
	return " / ".join([_name.text, _word.text, _reach.text, _power.text, _clean.text]) if _plate.visible else ""


func announced() -> String:
	return "%s / %s" % [_big.text, _small.text]


func _apply_settings() -> void:
	super()
	_plate.pivot_offset = Vector2(_plate.size.x, 0)
	_plate.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	for label: Label in [_name, _word, _reach, _parts, _power, _clean, _watch]:
		HUD_PREFS.contrast_label(label)
