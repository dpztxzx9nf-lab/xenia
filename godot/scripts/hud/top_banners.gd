extends Node
## Keeps everything that hangs under the compass in one column, so that no two messages are ever
## drawn over each other. Each message has its own owner, which goes on writing, fading and
## hiding it as before; here it only gets its place.
##
##   TopBanners.join(_banner, TopBanners.Row.EVENT)
##
## What passes by, from Row.RUN on, takes turns: only the latest is shown. The supply run's line steps
## aside for whatever the player is in the middle of, and for a new player's first steps, which step
## aside for the same, and for what happens at the player's base. So do the bonus of the night and drops
## far away.
##
## A message of one or two labels is written here as a glass pill, in plain words, on one line when
## it is short. Its owner's labels keep what they say and are not seen.
##
## The compass is the first row. Without it (another mode, or a widget on its own in a check)
## nothing is moved, and every message stays where its owner put it.

const Beat := preload("res://scripts/beat.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

## Top to bottom. What stays up comes first, so a passing message never pushes it about.
enum Row {
	COMPASS, MATCH,
	HOLDOUT, FIRST, OBJECTIVE, JOB, NIGHT,
	BOSS, EXTRACT, RAID, VAULT, BREACH,
	RUN, BASE_NEWS, EVENT, SUPPLY_DROP, AIR_DROP, BOSS_NEWS, EXTRACT_NEWS, RAID_NEWS, POWER, BLUEPRINT, KIT_NEWS, TRIP,
}

const TOP := 20.0
const GAP := 10.0
const LOWEST := 0.47  # Of the screen's height. A fuller column is drawn smaller to stay off the sights.
const LEAST := 0.58  # How small that may get, as a HUD size.
const CLOSES := 12.0  # How fast the column closes up when a row leaves it.
const SEEN := 0.01
const PAD := Vector2(22, 8)
const ROUND := 21
const BIG := 18
const SMALL := 16
const BETWEEN := 11.0
const ONE_LINE := 460.0  # What is longer goes on two.
const AWAY := -4000.0  # Where a message waits that is not shown now, whatever its owner writes.
const ELSEWHERE: Array[Row] = [Row.EVENT, Row.SUPPLY_DROP, Row.AIR_DROP]  # News from far away, which is no help to a new player.
const DROPS: Array[Row] = [Row.SUPPLY_DROP, Row.AIR_DROP]  # No help in the middle of a fight. They stay on the map.
const ASIDE: Array[Row] = [Row.OBJECTIVE, Row.FIRST, Row.NIGHT]
const PRESSING: Array[Row] = [Row.MATCH, Row.HOLDOUT, Row.BOSS, Row.EXTRACT, Row.RAID, Row.VAULT, Row.BREACH, Row.BASE_NEWS]

static var _beat := Beat.new(1.0 / 30.0)
static var _count := 0
static var _all: Array[Node] = []  # In the order of their rows.
static var _done := -1
static var _said := 0  # Counts the messages that passed by.
static var _up := 0  # Which rows had a place when it was last worked out, one bit each.

var banner: Control
var row := Row.EVENT
var _plate: Control
var _skin: StyleBoxFlat
var _lines: Array[Array] = []  # [words, colour] as they are shown.
var _one_line := false
var _said_now := ""
var _solid := 0.0
var _turn := 0  # Which of the passing messages this was. 0 while it is not up.
var _words := ""
var _measured: Array = []  # What the labels said when they were last measured,
var _room := Rect2()  # and the room that took.
var _waits := false  # Up, but not shown now.
var _late := 0.0  # How far below its place it still is.
var _y := INF
var _home := Vector2.INF  # Where its owner had it, while it is in the column instead.


## Some message is up under the compass.
static func speaking() -> bool:
	return _up & ~1 != 0


## And it is about what the player is in the middle of. `but` is a row that does not count.
static func pressing(but := -1) -> bool:
	return PRESSING.any(func(one: Row) -> bool: return one != but and _up & (1 << one) != 0)


## Give this message a row. Call it once, when the message is built. `plate` lays dark
## glass behind words that have none of their own.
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
	var up: Array[Node] = []
	var down: Array[Node] = []
	var now := 0
	var moving := false
	for one in _all:
		if one.is_up():
			now |= 1 << one.row
			up.append(one)
			moving = moving or one._late > 0.0 or one.banner.modulate.a < 1.0
		else:
			down.append(one)
	# In every frame while one comes, goes or slides. Else only its words may have changed, which can wait a moment.
	var owed := _beat.due(delta)
	if now == _up and up.size() == _count and not moving and owed <= 0.0:
		return
	_up = now
	_count = up.size()
	for one in down:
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
		tall += (up[i]._box().size.y + GAP + (PAD.y * 2.0 if up[i]._plate else 0.0)) * size
	var fit := clampf((view.size.y * LOWEST - head) / maxf(tall, 1.0), LEAST / maxf(size, 1.0), 1.0)
	var free := head + GAP * size
	var place := free
	for i in range(1, up.size()):
		var one := up[i]
		var factor := size * fit
		var box: Rect2 = one._box()
		if one._plate:
			box = box.grow_individual(0, PAD.y, 0, PAD.y)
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
	# Nor is somebody whose base is under attack.
	var home := up.any(func(one: Node) -> bool: return one.row == Row.BASE_NEWS)
	for one in up:
		if one.row < Row.RUN or (home or new_here and not pressing) and one.row in ELSEWHERE or pressing and one.row in DROPS:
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
		one._waits = one.row >= Row.RUN and (one != latest or fighting) or one.row in ASIDE and pressing or one.row == Row.OBJECTIVE and new_here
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
	if _writes():
		return _measure()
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
	if _writes() or banner is Container or banner is Label:
		return
	for part in banner.get_children():
		if part is Label and part.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			var x: float = (banner.size.x - part.size.x) * 0.5
			if absf(part.position.x - x) > 0.5:
				part.position.x = x


func _back() -> void:
	_skin = Glass.pane()
	_plate = Control.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.show_behind_parent = true
	_plate.draw.connect(_draw_plate)
	banner.add_child(_plate, false, Node.INTERNAL_MODE_FRONT)


## True for a message of nothing but words. Those are written here, all in the same way, from what
## their owner put in its labels, which are not seen themselves.
func _writes() -> bool:
	if _plate == null or banner is Label or banner is Container:
		return false
	var parts := banner.get_children()
	return not parts.is_empty() and parts.size() <= 2 and parts.all(func(part: Node) -> bool: return part is Label)


## Reads the labels, and gives the room that the message takes in the space of its owner.
func _measure() -> Rect2:
	var says: Array = [banner.size.x]
	for label: Label in banner.get_children():
		if label.self_modulate.a != 0.0:
			label.self_modulate.a = 0.0
		if label.visible and label.text != "":
			says.append(label.text)
			says.append(label.get_theme_color(&"font_color"))
	# Asked several times in a frame, and the words seldom change.
	if says == _measured:
		return _room
	_measured = says
	_room = _measure_words(says)
	return _room


func _measure_words(says: Array) -> Rect2:
	_lines.clear()
	for i in range(1, says.size(), 2):
		_lines.append([Glass.calm(says[i]), says[i + 1]])
	if _lines.is_empty():
		return Rect2()
	var first := Glass.line(null, Vector2.ZERO, _lines[0][0], BIG, Color.WHITE, 700)
	var second := Glass.line(null, Vector2.ZERO, _lines[1][0], SMALL, Color.WHITE, 500) if _lines.size() > 1 else 0.0
	_one_line = first + second < ONE_LINE
	var wide := first + (second + BETWEEN if second > 0.0 else 0.0) if _one_line else maxf(first, second)
	return Rect2(banner.size.x * 0.5 - wide * 0.5, 0.0, wide, 22.0 if _one_line or second <= 0.0 else 45.0)


func _draw_plate() -> void:
	_plate.draw_style_box(_skin, Rect2(Vector2.ZERO, _plate.size))
	if not _writes() or _lines.is_empty():
		return
	var at := PAD + Vector2(0, 17)
	var inner := _plate.size.x - PAD.x * 2.0
	var first := Glass.line(null, Vector2.ZERO, _lines[0][0], BIG, Color.WHITE, 700)
	Glass.line(_plate, at + Vector2(0.0 if _one_line else (inner - first) * 0.5, 0), _lines[0][0], BIG, _lines[0][1], 700)
	if _lines.size() > 1:
		var second := Glass.line(null, Vector2.ZERO, _lines[1][0], SMALL, Color.WHITE, 500)
		Glass.line(_plate, at + (Vector2(first + BETWEEN, 0) if _one_line else Vector2((inner - second) * 0.5, 23)), _lines[1][0], SMALL, _lines[1][1], 500)


## As wide as the words, not as the labels they sit in.
func _lay_plate() -> void:
	if _plate == null:
		return
	_skin.bg_color.a = 0.92 if Settings.get_value("high_contrast") else Glass.PANE.a
	var box := _box()
	var wide := box.size.x
	if not _writes():
		wide = 0.0
		var labels: Array = [banner] if banner is Label else banner.get_children()
		for label: Variant in labels:
			if label is Label and label.visible and label.text != "":
				wide = maxf(wide, label.get_theme_font(&"font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size(&"font_size")).x)
	var room := Rect2(banner.size.x * 0.5 - wide * 0.5 - PAD.x, box.position.y - PAD.y, wide + PAD.x * 2.0, box.size.y + PAD.y * 2.0)
	var said := str(_lines)
	if not _plate.get_rect().is_equal_approx(room) or said != _said_now or _skin.bg_color.a != _solid:
		_said_now = said
		_solid = _skin.bg_color.a
		_plate.position = room.position
		_plate.size = room.size
		_skin.set_corner_radius_all(roundi(minf(ROUND, room.size.y * 0.5)))
		_plate.queue_redraw()
