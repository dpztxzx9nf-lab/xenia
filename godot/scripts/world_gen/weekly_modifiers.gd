class_name WeeklyModifiers
extends Node
## Island-wide weekly modifier. The ISO week alone picks it, so every game that shares the
## calendar has the same week. An owner or QA override holds one modifier until it is released.
##
##   WeeklyModifiers.salvage_scale()
##   WeeklyModifiers.cash_scale("raid")
##   WeeklyModifiers.override_for_qa(&"storm_front")

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const INK := UiKit.INK
const SLATE := UiKit.PLATE
const GOLD := UiKit.AMBER

enum Kind { SALVAGE_BOOM, BLACKOUT_WEEK, STORM_FRONT, HIGH_TRAFFIC }

const IDS: Array[StringName] = [&"salvage_boom", &"blackout_week", &"storm_front", &"high_traffic"]
const TITLES: Array[String] = ["SALVAGE BOOM", "BLACKOUT WEEK", "STORM FRONT", "HIGH TRAFFIC"]
const BLURBS: Array[String] = [
	"+25% scrap and loot from containers and wrecks",
	"Longer, darker nights. 2x Cash from bunkers, raids and convoys",
	"More storms, +35% wind-turbine power, extra rare salvage",
	"Faster supply drops and highway convoy ambushes",
]
const TINTS: Array[Color] = [Color("E8C36A"), Color("8EA0FF"), Color("7EC8FF"), Color("FF8A2A")]

const SALVAGE := 1.25
const CASH := 2.0
const TURBINE := 1.35
const RARE := 0.22
const CADENCE := 0.62
const NIGHT_SUN_SHIFT := 8.0
const NIGHT_DARK := 0.62
const STORM_SLOT := 0.62

static var live: WeeklyModifiers
static var _forced := -1
static var _week := 0  # The present week, looked up once a second. It is asked for many times a frame.
static var _week_until := -1

var host: Node


static func boot(owner_play: Node) -> WeeklyModifiers:
	var made := WeeklyModifiers.new()
	made.setup(owner_play)
	return made


func setup(owner_play: Node) -> void:
	name = "WeeklyModifiers"
	host = owner_play
	live = self


func _ready() -> void:
	live = self


func _exit_tree() -> void:
	if live == self:
		live = null


## Seconds-free ISO week index, the same on every machine that shares the calendar.
static func week_index(unix := -1) -> int:
	var stamp := unix if unix >= 0 else int(Time.get_unix_time_from_system())
	var date := Time.get_datetime_dict_from_unix_time(stamp)
	# Thursday of this week decides the ISO year and week.
	var weekday := int(date["weekday"])  # 0 Sunday .. 6 Saturday
	var iso := weekday if weekday != 0 else 7
	var thursday := stamp + (4 - iso) * 86400
	var thu := Time.get_datetime_dict_from_unix_time(thursday)
	var thu_year := int(thu["year"])
	var jan4 := Time.get_unix_time_from_datetime_dict({"year": thu_year, "month": 1, "day": 4, "hour": 12, "minute": 0, "second": 0})
	var jan4_date := Time.get_datetime_dict_from_unix_time(jan4)
	var jan4_wd := int(jan4_date["weekday"])
	var jan4_iso := jan4_wd if jan4_wd != 0 else 7
	var week1_monday := jan4 - (jan4_iso - 1) * 86400
	var week := int(floor((thursday - week1_monday) / 604800.0)) + 1
	return thu_year * 53 + week


static func kind_for_week(unix := -1) -> int:
	if unix >= 0:
		return posmod(week_index(unix), Kind.size())
	var now := Time.get_ticks_msec()
	if now >= _week_until:
		_week = week_index()
		_week_until = now + 1000
	return posmod(_week, Kind.size())


static func kind_now() -> int:
	if _forced >= 0:
		return _forced
	return kind_for_week()


static func id_now() -> StringName:
	return IDS[kind_now()]


static func title_now() -> String:
	return TITLES[kind_now()]


static func blurb_now() -> String:
	return BLURBS[kind_now()]


static func tint_now() -> Color:
	return TINTS[kind_now()]


static func id_of(kind: int) -> StringName:
	return IDS[clampi(kind, 0, IDS.size() - 1)]


static func kind_of(id: StringName) -> int:
	var found := IDS.find(id)
	return found if found >= 0 else kind_for_week()


## Hold one modifier until release_override(). Used by the owner and by QA.
static func override_for_qa(id: StringName) -> void:
	_forced = kind_of(id)


static func release_override() -> void:
	_forced = -1


static func forced() -> bool:
	return _forced >= 0


static func salvage_scale() -> float:
	return SALVAGE if kind_now() == Kind.SALVAGE_BOOM else 1.0


static func cash_scale(source: String) -> float:
	if kind_now() != Kind.BLACKOUT_WEEK:
		return 1.0
	return CASH if source in ["bunker", "raid", "convoy"] else 1.0


static func turbine_scale() -> float:
	return TURBINE if kind_now() == Kind.STORM_FRONT else 1.0


static func rare_salvage_chance() -> float:
	return RARE if kind_now() == Kind.STORM_FRONT else 0.0


static func event_wait_scale() -> float:
	return CADENCE if kind_now() == Kind.HIGH_TRAFFIC else 1.0


static func night_sun_limit(base: float) -> float:
	return base + NIGHT_SUN_SHIFT if kind_now() == Kind.BLACKOUT_WEEK else base


static func night_dark_scale() -> float:
	return NIGHT_DARK if kind_now() == Kind.BLACKOUT_WEEK else 1.0


static func storm_slot_scale() -> float:
	return STORM_SLOT if kind_now() == Kind.STORM_FRONT else 1.0


static func storm_boost() -> bool:
	return kind_now() == Kind.STORM_FRONT


static func scaled_int(amount: int, scale: float) -> int:
	return maxi(0, int(round(float(amount) * scale)))


static func badge_text() -> String:
	return "THIS WEEK  ·  %s" % title_now()


## Compact badge for the lobby join screen, the in-game settings pause, and the field HUD.
static func show_join_badge(into: Node, at := Vector2(24, 18)) -> void:
	if into == null:
		return
	_plant_chip(into, at, false)


static func show_pause_badge(into: Node) -> void:
	if into == null:
		return
	_plant_chip(into, Vector2(24, 18), true)


static func _plant_chip(into: Node, at: Vector2, pause: bool) -> void:
	var named := "WeeklyPauseBadge" if pause else "WeeklyJoinBadge"
	if into.get_node_or_null(named):
		return
	var chip := _make_chip()
	chip.name = named
	chip.position = at
	into.add_child(chip)


static func _make_chip() -> Control:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(SLATE, 0.88)
	box.set_corner_radius_all(6)
	box.set_border_width_all(1)
	box.border_color = Color(GOLD, 0.7)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	chip.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 1)
	chip.add_child(column)
	var title := Label.new()
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", GOLD)
	column.add_child(title)
	var blurb := Label.new()
	blurb.name = "Blurb"
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blurb.add_theme_font_size_override("font_size", 12)
	blurb.add_theme_color_override("font_color", INK)
	column.add_child(blurb)
	title.text = badge_text()
	title.add_theme_color_override("font_color", tint_now())
	blurb.text = blurb_now()
	box.border_color = Color(tint_now(), 0.85)
	return chip
