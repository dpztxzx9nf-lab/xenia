extends CanvasLayer
## What a trip was worth, for a few seconds as the player comes home: what they brought, the best
## gun they found, and the next thing that is good for. top_banners.gd gives it its place.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Trade := preload("res://scripts/trade/goods.gd")
const MoneyKey := preload("res://scripts/world_gen/money_key.gd")
const Materials := preload("res://scripts/trade/materials.gd")

const AMBER := UiKit.AMBER
const STAYS := 9.0
const SHORT := 5.0
const WIDE := 430.0

var _panel := PanelContainer.new()
var _head := _label(15, UiKit.MUTED)
var _sum := _label(26, UiKit.GOOD)
var _find := _label(16, UiKit.INK)
var _more := _label(14, UiKit.MUTED)
var _goal := _label(16, AMBER)
var _bar := ProgressBar.new()
var _left := 0.0


func _init() -> void:
	name = "TripCard"
	layer = 6
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 3)
	for each: Control in [_head, _sum, _find, _more, _goal, _bar]:
		stack.add_child(each)
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 5)
	_bar.max_value = 1.0
	_bar.add_theme_stylebox_override("background", UiKit.box(Color(1, 1, 1, 0.18), Color.TRANSPARENT, 0, 2, Vector2.ZERO))
	_bar.add_theme_stylebox_override("fill", UiKit.box(AMBER, Color.TRANSPARENT, 0, 2, Vector2.ZERO))
	_panel.add_child(stack)
	_panel.add_theme_stylebox_override("panel", Glass.pane(Glass.PANE, 22, Vector2(22, 13)))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size.x = WIDE
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_top = 90.0
	_panel.hide()
	add_child(_panel)


func _ready() -> void:
	TopBanners.join(_panel, TopBanners.Row.TRIP, false)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	_panel.modulate.a = clampf(_left / 0.5, 0.0, 1.0)
	if _left <= 0.0:
		_panel.hide()


## See trip.gd for what is in `told`.
func welcome(told: Dictionary) -> void:
	var brought: Vector2i = told["brought"]
	var goods: int = told["goods"]
	_say(_head, "Best trip yet" if told["record"] else "Back home")
	_say(_sum, "Brought %s" % MoneyKey.words(brought, goods) if brought != Vector2i.ZERO or goods > 0 else "")
	var find: Array = told["find"]
	_say(_find, "" if find.is_empty() else "Best find: %s %s" % [Rarity.tier_name(find[1]).capitalize(), Weapons.spec(find[0])["label"]])
	if not find.is_empty():
		_find.add_theme_color_override("font_color", Rarity.word_of(find[1]))
	var more := PackedStringArray()
	if told["kills"] > 0:
		more.append("%d infected put down" % told["kills"])
	for skill: String in told["skills"]:
		more.append("Learned %s" % SkillTrees.perk_of(skill)["title"])
	if (brought != Vector2i.ZERO or goods > 0) and told["store"] != "":
		more.append(told["store"])
	_say(_more, "   ".join(more))
	_aim(told["goal"], told["missing"])
	_show(STAYS)


## Out there, the moment there is enough for what they went out for.
func enough(goal: Dictionary) -> void:
	_say(_head, "Enough for")
	_say(_sum, goal["words"])
	_say(_find, "")
	_say(_more, "Get it home to use it")
	_aim({}, Vector2i.ZERO)
	_show(SHORT)


func shown() -> bool:
	return _panel.visible


func words() -> String:
	return "\n".join([_head, _sum, _find, _more, _goal].filter(func(each: Label) -> bool: return each.visible).map(func(each: Label) -> String: return each.text))


func _aim(goal: Dictionary, missing: Vector2i) -> void:
	_bar.visible = not goal.is_empty()
	if goal.is_empty():
		_say(_goal, "")
		return
	var price := Vector2i(goal["hardware"], goal["scrap"])
	var whole := float(goal["worth"]) / Trade.HARDWARE if goal.has("worth") else price.x + price.y * 4.0
	_bar.value = 1.0 if whole <= 0.0 else 1.0 - (missing.x + missing.y * 4.0) / whole
	if missing == Vector2i.ZERO:
		_say(_goal, "You can get: %s" % goal["words"])
		return
	if goal.has("worth"):
		_say(_goal, "Next: %s, %s of goods short" % [goal["words"], Trade.in_magazines(missing.x * Trade.HARDWARE)])
		return
	var parts := PackedStringArray()
	if missing.x > 0:
		parts.append("%s hardware" % MoneyKey.grouped(missing.x))
	if missing.y > 0:
		parts.append(Materials.cost_words(missing.y))
	_say(_goal, "Next: %s, %s to go" % [goal["words"], " and ".join(parts)])


func _show(seconds: float) -> void:
	_left = seconds
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_panel.modulate.a = 1.0
	_panel.show()
	_panel.reset_size()


static func _say(label: Label, line: String) -> void:
	label.text = line
	label.visible = line != ""


static func _label(size: int, tint: Color) -> Label:
	var made := Label.new()
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	return made
