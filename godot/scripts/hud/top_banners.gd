extends Node
## Keeps everything that hangs under the compass in one column, so that no two messages are ever
## drawn over each other. Each message has its own owner, which goes on writing, fading and
## hiding it as before; here it only gets its place.
##
##   TopBanners.join(_banner, TopBanners.Row.EVENT)
##
## What passes by, from Row.RUN on, takes turns: only the latest is shown. The supply run's line steps
## aside for whatever the player is in the middle of, and for a new player's first steps, which step
## aside for the same.
##
## The compass is the first row. Without it (another mode, or a widget on its own in a check)
## nothing is moved, and every message stays where its owner put it.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

## Top to bottom. What stays up comes first, so a passing message never pushes it about.
enum Row {
	COMPASS, MATCH,
	HOLDOUT, FIRST, OBJECTIVE, JOB, NIGHT,
	BOSS, EXTRACT, RAID, VAULT, BREACH,
	RUN, EVENT, SUPPLY_DROP, AIR_DROP, BOSS_NEWS, EXTRACT_NEWS, RAID_NEWS, POWER, BLUEPRINT, KIT_NEWS, TRIP,
}

const TOP := 14.0
const GAP := 8.0
const LOWEST := 0.47  # Of the screen's height. A fuller column is drawn smaller to stay off the sights.
const LEAST := 0.58  # How small that may get, as a HUD size.
const CLOSES := 12.0  # How fast the column closes up when a row leaves it.
const SEEN := 0.01
const PAD := Vector2(16, 3)
const AWAY := -4000.0  # Where a message waits that is not shown now, whatever its owner writes.
const ELSEWHERE: Array[Row] = [Row.EVENT, Row.SUPPLY_DROP, Row.AIR_DROP]  # News from far away, which is no help to a new player.
const PRESSING: Array[Row] = [Row.MATCH, Row.HOLDOUT, Row.BOSS, Row.EXTRACT, Row.RAID, Row.VAULT, Row.BREACH]

static var _all: Array[Node] = []  # In the order of their rows.
static var _done := -1
static var _said := 0  # Counts the messages that passed by.
static var _up := 0  # Which rows had a place when it was last worked out, one bit each.

var banner: Control
var row := Row.EVENT
var _plate: Control
var _skin: StyleBoxFlat
var _turn := 0  # Which of the passing messages this was. 0 while it is not up.
var _words := ""
var _waits := false  # Up, but not shown now.
var _late := 0.0  # How far below its place it still is.
var _y := INF
var _home := Vector2.INF  # Where its owner had it, while it is in the column instead.


## Give this message a row. Call it once, when the message is built. `plate` lays a faint dark
## backing behind words that have none of their own.
static func join(what: Control, into: Row, plate := true) -> void:
	var one: Node = (load("res://scripts/hud/top_banners.gd") as GDScript).new()
	one.name = "TopBannerRow"
	one.banner = what
	one.row = into
	if plate:
		one._back()
	what.add_child(one, false, Node.INTERNAL_MODE_BACK)


## The rows on screen now, top to bottom, as [row, what the words and plates cover].
static func shown() -> Array[Array]:
	var found: Array[Array] = []
	for one in _all:
		if one.is_up() and not one._waits:
			found.append([one.row, one.covers()])
	return found


func _init() -> void:
	# After the owners have written this frame's words.
	process_priority = 120


func _enter_tree() -> void:
	if not RenderingServer.frame_pre_draw.is_connected(settle):
		RenderingServer.frame_pre_draw.connect(settle)
	_all.append(self)
	_all.sort_custom(func(a: Node, b: Node) -> bool: return a.row < b.row)


func _exit_tree() -> void:
	_all.erase(self)


func _process(delta: float) -> void:
	var now := Engine.get_process_frames()
	if _done == now:
		return
	_done = now
	_arrange(delta)


## Fades run after everything else in a frame. A message that one of them has just brought up gets
## its place before it is ever drawn.
static func settle() -> void:
	if _seen_now() != _up or _all.any(func(one: Node) -> bool: return one._turn > 0 and one._heading() != one._words):
		_arrange(0.0)


static func _seen_now() -> int:
	var bits := 0
	for one in _all:
		bits |= int(one.is_up()) << one.row
	return bits


func is_up() -> bool:
	return is_instance_valid(banner) and banner.is_visible_in_tree() and banner.modulate.a > SEEN and _box().has_area()


## The part of the screen it takes.
func covers() -> Rect2:
	var box := _box()
	return Rect2(banner.global_position + box.position * banner.scale, box.size * banner.scale)


static func _arrange(delta: float) -> void:
	_up = 0
	var up: Array[Node] = []
	for one in _all:
		if one.is_up():
			_up |= 1 << one.row
			up.append(one)
		else:
			one._y = INF
			one._late = 0.0
			one._turn = 0
			one._waits = false
	if up.is_empty() or up[0].row != Row.COMPASS:
		for one in up:
			one._waits = false
			one._go_home()
		return
	up = _take_turns(up)
	var view: Rect2 = up[0].banner.get_viewport_rect()
	var size := HUD_PREFS.hud_scale()
	var head: float = TOP + up[0]._box().end.y * size
	var tall := 0.0
	for i in range(1, up.size()):
		up[i]._centre_words()
		tall += (up[i]._box().size.y + GAP) * size
	var fit := clampf((view.size.y * LOWEST - head) / maxf(tall, 1.0), LEAST / maxf(size, 1.0), 1.0)
	var free := head + GAP * size
	var place := free
	for i in range(1, up.size()):
		var one := up[i]
		var factor := size * fit
		var box: Rect2 = one._box()
		# Down at once, out of the way of what came in above it; up again smoothly.
		one._late = maxf(0.0, one._y - place) if one._y < INF else 0.0
		one._late *= exp(-delta * CLOSES)
		if one._late < 0.5:
			one._late = 0.0
		var y := maxf(place + one._late, free)
		one._y = y
		one.banner.scale = Vector2.ONE * factor
		if one._home == Vector2.INF:
			one._home = one.banner.position
		var at := Vector2(view.size.x * 0.5 - one.banner.size.x * 0.5 * factor, y - box.position.y * factor)
		if not one.banner.position.is_equal_approx(at):
			one.banner.position = at
		one._lay_plate()
		place += (box.size.y + GAP) * factor
		free = y + (box.size.y + GAP) * factor


## Leaves out what is not to be shown now.
static func _take_turns(up: Array[Node]) -> Array[Node]:
	var latest: Node = null
	var pressing := false
	var new_here := up.any(func(one: Node) -> bool: return one.row == Row.FIRST)
	# Two people settling something are not told what goes on elsewhere.
	var fighting := up.any(func(one: Node) -> bool: return one.row == Row.MATCH)
	for one in up:
		pressing = pressing or one.row in PRESSING
	for one in up:
		if one.row < Row.RUN or new_here and not pressing and one.row in ELSEWHERE:
			continue
		var words: String = one._heading()
		if one._turn == 0 or words != one._words:
			_said += 1
			one._turn = _said
			one._words = words
		if latest == null or one._turn > latest._turn:
			latest = one
	var shown_now: Array[Node] = []
	for one in up:
		one._waits = one.row >= Row.RUN and (one != latest or fighting) or one.row in [Row.OBJECTIVE, Row.FIRST] and pressing or one.row == Row.OBJECTIVE and new_here
		if one._waits:
			one._leave()
		else:
			shown_now.append(one)
	return shown_now


func _leave() -> void:
	if _home == Vector2.INF:
		_home = banner.position
	_y = INF
	_late = 0.0
	if banner.position.y != AWAY:
		banner.position.y = AWAY


## The first words of it, without the numbers, which may count down.
func _heading() -> String:
	var first := banner as Label
	if first == null:
		for part in banner.get_children():
			if part is Label:
				first = part
				break
	return first.text.rstrip("0123456789:.s ") if first else ""


func _go_home() -> void:
	if _home != Vector2.INF:
		banner.position = _home
		_home = Vector2.INF
		_y = INF


## What it shows, in its own space: a panel as it is, or the words and parts of a loose group.
func _box() -> Rect2:
	if banner is Container or banner is Label:
		return Rect2(Vector2.ZERO, banner.size) if banner is not Label or (banner as Label).text != "" else Rect2()
	var all := Rect2()
	for part in banner.get_children():
		var piece := part as Control
		if piece == null or not piece.visible or (piece is Label and (piece as Label).text == ""):
			continue
		var box := Rect2(piece.position, piece.size * piece.scale)
		all = box if not all.has_area() else all.merge(box)
	return all


## A line longer than its label was made for grows to the right only. Bring it back to the middle.
func _centre_words() -> void:
	if banner is Container or banner is Label:
		return
	for part in banner.get_children():
		if part is Label and part.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			var x: float = (banner.size.x - part.size.x) * 0.5
			if absf(part.position.x - x) > 0.5:
				part.position.x = x


func _back() -> void:
	_skin = StyleBoxFlat.new()
	_skin.bg_color = Color(UiKit.PLATE, 0.5)
	_skin.set_corner_radius_all(7)
	_plate = Control.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.show_behind_parent = true
	_plate.draw.connect(func() -> void: _plate.draw_style_box(_skin, Rect2(Vector2.ZERO, _plate.size)))
	banner.add_child(_plate, false, Node.INTERNAL_MODE_FRONT)


## As wide as the words, not as the labels they sit in.
func _lay_plate() -> void:
	if _plate == null:
		return
	_skin.bg_color.a = 0.8 if row == Row.FIRST or Settings.get_value("high_contrast") else 0.5
	var box := _box()
	var wide := 0.0
	var labels: Array = [banner] if banner is Label else banner.get_children()
	for label: Variant in labels:
		if label is Label and label.visible and label.text != "":
			wide = maxf(wide, label.get_theme_font(&"font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size(&"font_size")).x)
	var room := Rect2(banner.size.x * 0.5 - wide * 0.5 - PAD.x, box.position.y - PAD.y, wide + PAD.x * 2.0, box.size.y + PAD.y * 2.0)
	if not _plate.get_rect().is_equal_approx(room):
		_plate.position = room.position
		_plate.size = room.size
		_plate.queue_redraw()
