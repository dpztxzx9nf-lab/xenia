extends CanvasLayer
## The skill tree's screen: three trunks that grow up into nine branches. What is known is solid, what
## is being learned fills up, and where a branch forks the two sides stand next to each other. The
## plate at the bottom tells about whatever is pointed at. [O] opens and closes it. What was just
## learned is said here as well.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Trees := preload("res://scripts/progression/skill_trees.gd")
const Branches := preload("res://scripts/progression/skill_branches.gd")
const Talents := preload("res://scripts/player_bases/base_talents.gd")

const TINTS := {"@gunsmith": Color("FFC46B"), "@scavenger": Color("9BE096"), "@fighter": Color("FF8D72")}
const ICONS := "res://assets/icons/skills/"
const ROOT_ICONS := {"@gunsmith": "tool", "@scavenger": "binoculars", "@fighter": "barbell"}
const STAGE := Vector2(1600.0, 900.0)
const ROOT_Y := 700.0
const FIRST_Y := 562.0
const TOPS: Array[float] = [212.0, 176.0, 212.0]  # The middle branch of each path stands highest.
const TALL_TOP := 160.0  # For one with a step more.
const SIDE := 44.0  # From the middle of a fork to either side.
const PLAIN := 25.0
const CAP := 37.0
const ROOT := 31.0
const AT_ROOT := "@"  # Before the id of a path, as one skill goes by the same name.
const HOLD := 0.35  # The pointer picks nothing by lying where the screen opens.
const NAME_ROOM := 22.0  # Under each one, for its name.
const SPEAKS := 6.0
const CARD := Rect2(210.0, 768.0, 1180.0, 112.0)
const Beat := preload("res://scripts/beat.gd")
const GROWS := 0.75  # Seconds for the tree to come up.
const TOAST_LIFE := 4.5
const HINT_LIFE := 2.2
const KEY := KEY_O
const PAD := JOY_BUTTON_MISC1

var open := false
var trees: Trees
var world: Node
var player: Node

var _drawer: Control
var _stage: Control
var _lines: Control
var _motes: Control  # What travels up the lines, apart from them.
var _slow := Beat.new(0.5)
var _card: Control
var _toast: Control
var _spots: Dictionary[String, Button] = {}  # By skill, and by path for the roots.
var _path_of: Dictionary[String, String] = {}  # By branch.
var _tips: Dictionary[String, PackedVector2Array] = {}  # The line that leads up to each skill,
var _leads: Dictionary[String, String] = {}  # and the one that comes before it in the branch. "" at the foot.
var _shown := ""
var _with_pad := false
var _age := 0.0
var _told: Array[Dictionary] = []  # What is still to be said.
var _saying := {}
var _toast_left := 0.0
var _quarters: Dictionary[String, int] = {}
var _chime: AudioStreamPlayer

static var _art: Dictionary[String, Texture2D] = {}


func setup(host: Node, skills: Trees, who: Node) -> void:
	world = host
	trees = skills
	player = who


func _ready() -> void:
	name = "SkillPanel"
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_build_chime()
	if trees:
		trees.changed.connect(_on_changed)
		trees.learned_skill.connect(_on_learned)
		trees.fork_reached.connect(_on_fork)
		trees.lesson_learned.connect(_on_lesson)
		trees.homework_told.connect(_on_homework)
		_note_quarters()


func _process(delta: float) -> void:
	_tick_toast(delta)
	if not open:
		return
	_age += delta
	_motes.queue_redraw()
	if _age < GROWS + 0.1 or _slow.due(delta) > 0.0:
		_draw_all()
	else:
		# Only what breathes is drawn anew with every frame, as drawing the whole tree each time was dear.
		for id in _spots:
			if _breathes(id):
				_spots[id].queue_redraw()
	if Boot.map_open or player != null and (player.get("dying") == true or player.get("in_match") == true):
		close()


func _draw_all() -> void:
	_lines.queue_redraw()
	for id in _spots:
		_spots[id].queue_redraw()


func _breathes(id: String) -> bool:
	if trees == null or TINTS.has(id):
		return false
	return _round(id) == CAP if trees.has_perk(id) else trees.can_pick(id)


func _unhandled_input(event: InputEvent) -> void:
	var asked: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY \
			and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed
	if asked or event is InputEventJoypadButton and event.pressed and event.button_index == PAD:
		if _can_hotkey() or open:
			toggle()
			get_viewport().set_input_as_handled()
		return
	if open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if open and (event is InputEventJoypadButton or event is InputEventJoypadMotion and absf(event.axis_value) > 0.5) != _with_pad and (not event is InputEventJoypadMotion or absf(event.axis_value) > 0.5):
		_with_pad = not _with_pad
		_lines.queue_redraw()
		_card.queue_redraw()


func toggle() -> void:
	if open:
		close()
	else:
		show_skills()


func show_skills() -> void:
	open = true
	_age = 0.0
	_with_pad = Controller.in_hand()
	_drawer.visible = true
	_lay_out()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lock_player(true)
	_focus_first()


func close() -> void:
	if not open:
		return
	open = false
	_drawer.visible = false
	_lock_player(false)
	if _in_play() and not Boot.map_open:
		Input.mouse_mode = Boot.gameplay_mouse_mode()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func ui_open() -> bool:
	return open


func _can_hotkey() -> bool:
	if trees == null or not _in_play() or Boot.map_open:
		return false
	if player != null and (player.get("dying") == true or player.get("chat_controls_locked") == true or player.get("overlay_locked") == true):
		return false
	var hud: Variant = world.get("hud") if world != null else null
	if hud != null and hud.has_method("paused") and hud.paused():
		return false
	return true


func _in_play() -> bool:
	return player != null


func _lock_player(locked: bool) -> void:
	if player != null and player.get("overlay_locked") != null:
		player.overlay_locked = locked


## It opens on what matters most now: a fork that waits, or else the skill that is nearest.
func _focus_first() -> void:
	var best := ""
	var most := -1.0
	for id: String in Trees.PERKS:
		if trees == null or not _spots.has(id):
			continue
		var near := 2.0 if trees.can_pick(id) else (_progress(id) if state(id) == "next" else -1.0)
		if near > most:
			most = near
			best = id
	if best == "":
		best = AT_ROOT + Trees.PATHS[0]["id"]
	_spots[best].grab_focus()
	_show(best)


## How a skill stands: "known", "pick" for one side of a fork that can be taken now, "next" while it
## is being learned, "lesson" when only that is missing, "other" for the side of a fork that was not
## taken, and "far".
func state(id: String) -> String:
	if trees.has_perk(id):
		return "known"
	if trees.can_pick(id):
		return "pick"
	if trees.can_turn(id):
		return "other"
	var at := Branches.place(id)
	var steps: Array = Branches.branch(at[0])["steps"]
	if at[1] > 0 and not (steps[at[1] - 1] as Array).any(trees.has_perk):
		return "far"
	return "lesson" if trees.reached(at[0]) > at[1] else "next"


func _progress(id: String) -> float:
	var at := Branches.place(id)
	return trees.share_of(at[0], at[1])


func tint_of(id: String) -> Color:
	return TINTS[id] if TINTS.has(id) else TINTS[_path_of[Branches.place(id)[0]]]


static func art(id: String) -> Texture2D:
	if not _art.has(id):
		_art[id] = load(ICONS + id + ".svg")
	return _art[id]


# Building

func _build() -> void:
	_drawer = Control.new()
	_drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drawer.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer.visible = false
	add_child(_drawer)
	var back := ColorRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.material = Glass.frost(Color(0.055, 0.047, 0.07, 0.84), 0.0)
	back.resized.connect(func() -> void: back.material.set_shader_parameter("size", back.size))
	_drawer.add_child(back)
	_stage = Control.new()
	_stage.size = STAGE
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer.add_child(_stage)
	_drawer.resized.connect(_lay_out)
	_lines = Control.new()
	_lines.size = STAGE
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	_stage.add_child(_lines)
	_motes = Control.new()
	_motes.size = STAGE
	_motes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motes.draw.connect(_draw_motes)
	_stage.add_child(_motes)
	for p in Trees.PATHS.size():
		_plant(p, Trees.PATHS[p])
	_card = Control.new()
	_card.position = CARD.position
	_card.size = CARD.size
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	_stage.add_child(_card)
	_toast = Control.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast.draw.connect(_draw_toast)
	add_child(_toast)


func _lay_out() -> void:
	_stage.position = ((_drawer.size - STAGE) * 0.5).round()


func _plant(p: int, path: Dictionary) -> void:
	var branches: Array = path["branches"]
	var lane := STAGE.x / 9.0
	var root := Vector2(lane * (p * 3 + 1.5), ROOT_Y)
	_add_spot(AT_ROOT + path["id"], root, ROOT)
	for b in branches.size():
		var branch: Dictionary = branches[b]
		_path_of[branch["id"]] = AT_ROOT + path["id"]
		var steps: Array = branch["steps"]
		var x := lane * (p * 3 + b + 0.5)
		var top := TALL_TOP if steps.size() > 4 else TOPS[b]
		var before: Array[String] = [""]
		for i in steps.size():
			var step: Array = steps[i]
			var y := lerpf(FIRST_Y, top, i / float(steps.size() - 1))
			var here: Array[String] = []
			for s in step.size():
				var id: String = step[s]
				var spot := Vector2(x + (0.0 if step.size() == 1 else (s * 2 - 1) * SIDE), y)
				_add_spot(id, spot, CAP if i == steps.size() - 1 else PLAIN)
				here.append(id)
				for from in before:
					var start := root - Vector2(0, ROOT) if from == "" else _middle(from) - Vector2(0, _round(from))
					var end := spot + Vector2(0, _round(id) + NAME_ROOM)
					var key := from + ">" + id
					_tips[key] = _bent(start, end)
					_leads[key] = from
			before = here


func _bent(from: Vector2, to: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	if absf(from.x - to.x) < 1.0:
		return PackedVector2Array([from, to])
	var pull := Vector2(0, (to.y - from.y) * 0.62)
	for i in 25:
		line.append(from.bezier_interpolate(from + pull, to - pull, to, i / 24.0))
	return line


func _round(id: String) -> float:
	return _spots[id].size.x * 0.5


func _middle(id: String) -> Vector2:
	return _spots[id].position + _spots[id].size * 0.5


func _add_spot(id: String, at: Vector2, radius: float) -> void:
	var spot := Button.new()
	spot.size = Vector2.ONE * radius * 2.0
	spot.position = at - spot.size * 0.5
	spot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for kind in ["normal", "hover", "pressed", "focus", "disabled"]:
		spot.add_theme_stylebox_override(kind, StyleBoxEmpty.new())
	spot.draw.connect(_draw_spot.bind(spot, id))
	spot.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion and not event.relative.is_zero_approx() and _age > HOLD and not spot.has_focus():
			spot.grab_focus())
	spot.focus_entered.connect(_show.bind(id))
	spot.pressed.connect(_press.bind(id))
	_stage.add_child(spot)
	_spots[id] = spot


func _show(id: String) -> void:
	_shown = id
	_card.queue_redraw()


func _press(id: String) -> void:
	_show(id)
	if trees == null:
		return
	if TINTS.has(id):
		trees.choose(id.trim_prefix(AT_ROOT))
	elif trees.pick(id) and player:
		trees.apply_to_player(player)


# Drawing

func _up(y: float) -> float:
	# The tree comes up from its roots when the screen opens.
	var share := clampf(_age / GROWS, 0.0, 1.0)
	var height := lerpf(ROOT_Y + 60.0, 40.0, 1.0 - pow(1.0 - share, 2.4))
	return clampf((y - height) / 60.0, 0.0, 1.0)


func _stretch(line: PackedVector2Array, tint: Color, wide: float, until := 1.0) -> void:
	var part := PackedVector2Array()
	var left := until * (line.size() - 1)
	for i in line.size():
		if i > left:
			part.append(line[i - 1].lerp(line[i], left - (i - 1)))
			break
		part.append(line[i])
	if part.size() > 1 and part[0].distance_to(part[-1]) > 0.5:
		var tints := PackedColorArray()
		for spot in part:
			tints.append(Color(tint, tint.a * _up(spot.y)))
		_lines.draw_polyline_colors(part, tints, wide, true)


func _draw_lines() -> void:
	if trees == null:
		return
	Glass.write(_lines, Vector2(36, 58), "Skills", 30, Glass.INK, 0.0, 700, false)
	Glass.write(_lines, Vector2(144, 57), "You get good at what you do", 15, Glass.SOFT, 0.0, 500, false)
	var right := STAGE.x - 36.0
	var shuts := "B" if _with_pad else "O"
	var wide := Glass.key_wide(shuts, 15)
	Glass.key(_lines, Vector2(right - wide, 50), shuts, 15)
	Glass.write(_lines, Vector2(right - wide - 10.0, 55), "Close", 15, Glass.SOFT, 1.0, 500, false)
	for path: Dictionary in Trees.PATHS:
		var tint: Color = TINTS[AT_ROOT + path["id"]]
		var root := _middle(AT_ROOT + path["id"])
		var known := trees.learned(path["id"])
		Glass.halo(_lines, Rect2(root - Vector2(250, 210), Vector2(500, 330)), Color(tint, (0.05 + 0.012 * known) * _up(ROOT_Y)))
		Glass.write(_lines, root + Vector2(0, ROOT + 24.0), path["title"], 19, Glass.INK, 0.5, 700, false)
	for branch in Branches.branches():
		var top: String = branch["steps"][-1][0]
		Glass.write(_lines, _middle(top) - Vector2(0, CAP + 16.0), branch["title"], 15, Color(Glass.INK, _up(_middle(top).y)), 0.5, 700, false)
	for key in _tips:
		var id := key.get_slice(">", 1)
		var from := _leads[key]
		var tint := tint_of(id)
		_stretch(_tips[key], Color(1, 1, 1, 0.13), 2.5)
		if from != "" and not trees.has_perk(from):
			continue
		if trees.has_perk(id):
			_stretch(_tips[key], tint, 3.5)
		elif state(id) != "other":
			_stretch(_tips[key], Color(tint, 0.9), 3.5, _progress(id))
		elif trees.turning.has(Branches.place(id)[0]):
			_stretch(_tips[key], Color(tint, 0.9), 3.5, 1.0 - float(trees.turning[Branches.place(id)[0]][1]) / Trees.SWITCHING)


func _draw_motes() -> void:
	if trees == null:
		return
	for key in _tips:
		var id := key.get_slice(">", 1)
		if trees.has_perk(id) and (_leads[key] == "" or trees.has_perk(_leads[key])):
			_mote(_tips[key], tint_of(id), hash(key))


# Something small that travels up what has been learned.
func _mote(line: PackedVector2Array, tint: Color, odd: int) -> void:
	var share := fposmod(_age * 0.22 + (odd % 97) / 97.0, 1.0)
	var at := share * (line.size() - 1)
	var i := mini(int(at), line.size() - 2)
	var spot := line[i].lerp(line[i + 1], at - i)
	var bright := sin(share * PI) * _up(spot.y)
	Glass.halo(_motes, Rect2(spot - Vector2.ONE * 8.0, Vector2.ONE * 16.0), Color(tint.lerp(Color.WHITE, 0.6), bright * 0.9))


func _draw_spot(spot: Button, id: String) -> void:
	if trees == null:
		return
	var half := spot.size * 0.5
	var radius := half.x
	var there := _up(_middle(id).y)
	if there <= 0.0:
		return
	var here := spot.has_focus()
	spot.draw_set_transform(half, 0.0, Vector2.ONE * (0.6 + 0.4 * there) * (1.07 if here else 1.0))
	var tint := tint_of(id)
	var root := TINTS.has(id)
	var how := "known" if root else state(id)
	var breath := 0.5 + 0.5 * sin(_age * 2.6)
	var icon: String = ROOT_ICONS[id] if root else trees.perk_of(id)["icon"]
	var ink := Color(1, 1, 1, 0.34)
	match how:
		"known":
			if radius == CAP:
				Glass.halo(spot, Rect2(Vector2.ONE * -radius * 2.3, Vector2.ONE * radius * 4.6), Color(tint, 0.34 + 0.12 * breath))
			spot.draw_circle(Vector2.ZERO, radius, Color(tint, there), true, -1.0, true)
			ink = Color(Glass.DARK, 0.95)
		"pick":
			Glass.halo(spot, Rect2(Vector2.ONE * -radius * 2.0, Vector2.ONE * radius * 4.0), Color(tint, 0.45 + 0.35 * breath))
			spot.draw_circle(Vector2.ZERO, radius, Color(0.16, 0.145, 0.19, there), true, -1.0, true)
			spot.draw_arc(Vector2.ZERO, radius - 1.5, 0.0, TAU, 64, Color(tint.lerp(Color.WHITE, 0.35), 0.8 + 0.2 * breath), 3.5, true)
			ink = Color.WHITE
		"next", "lesson":
			spot.draw_circle(Vector2.ZERO, radius, Color(0.16, 0.145, 0.19, there), true, -1.0, true)
			spot.draw_arc(Vector2.ZERO, radius - 1.5, 0.0, TAU, 64, Color(1, 1, 1, 0.16), 3.0, true)
			var share := _progress(id)
			if share > 0.01:
				spot.draw_arc(Vector2.ZERO, radius - 1.5, -PI * 0.5, -PI * 0.5 + TAU * share, 64, tint, 3.0, true)
			ink = Color(1, 1, 1, 0.92)
		_:
			spot.draw_circle(Vector2.ZERO, radius, Color(0.125, 0.112, 0.15, there), true, -1.0, true)
			if radius == CAP:
				spot.draw_arc(Vector2.ZERO, radius - 1.0, 0.0, TAU, 64, Color(1, 1, 1, 0.1), 2.0, true)
	if here:
		spot.draw_arc(Vector2.ZERO, radius + 5.0, 0.0, TAU, 64, Color(1, 1, 1, 0.85), 2.0, true)
	var room := radius * 1.12
	spot.draw_texture_rect(art(icon), Rect2(Vector2.ONE * -room * 0.5, Vector2.ONE * room), false, Color(ink, ink.a * there))
	if not root:
		_draw_name(spot, trees.perk_of(id)["title"], radius, Color(1, 1, 1, (0.95 if how in ["known", "pick", "next", "lesson"] else 0.5) * there))


func _draw_name(spot: Button, title: String, radius: float, tint: Color) -> void:
	Glass.write(spot, Vector2(0, radius + 16.0), title, 12, tint, 0.5, 600, false)


func _draw_card() -> void:
	if trees == null or _shown == "":
		return
	Glass.fill(_card, Rect2(Vector2.ZERO, CARD.size), Color(1, 1, 1, 0.075), 26.0)
	var middle := Vector2(58, CARD.size.y * 0.5)
	var tint := tint_of(_shown)
	var root := TINTS.has(_shown)
	_card.draw_circle(middle, 34.0, Color(tint, 0.18), true, -1.0, true)
	var icon: String = ROOT_ICONS[_shown] if root else trees.perk_of(_shown)["icon"]
	_card.draw_texture_rect(art(icon), Rect2(middle - Vector2.ONE * 20.0, Vector2.ONE * 40.0), false, tint)
	var words := _path_words(_shown.trim_prefix(AT_ROOT)) if root else _skill_words(_shown)
	var left := 112.0
	var split := 640.0
	var wide := Glass.write(_card, Vector2(left, 38), words["title"], 21, Glass.INK, 0.0, 700, false)
	Glass.write(_card, Vector2(left + wide + 12.0, 38), words["small"], 14, Glass.SOFT, 0.0, 500, false)
	_wrap(Vector2(left, 64), words["tip"], split - left - 40.0, 16, Color(1, 1, 1, 0.9))
	_card.draw_rect(Rect2(split - 14.0, 22, 1, CARD.size.y - 44.0), Color(1, 1, 1, 0.1))
	var room := CARD.size.x - split - 34.0
	Glass.write(_card, Vector2(split + 10.0, 36), words["head"], 15, words["tint"], 0.0, 700, false)
	var y := 58.0
	if words.has("share"):
		Glass.bar(_card, Rect2(split + 10.0, 48, room - 10.0, 5), words["share"], tint)
		y = 76.0
	_wrap(Vector2(split + 10.0, y), words["how"], room - 10.0, 14, Glass.SOFT)
	if words.get("press", "") != "":
		var press: String = words["press"]
		var key := "A" if _with_pad else "Click"
		var all := Glass.key_wide(key, 14) + 8.0 + Glass.wide(press, 15, 700)
		var x := CARD.size.x - 24.0 - all
		Glass.key(_card, Vector2(x, 31), key, 14)
		Glass.write(_card, Vector2(x + all, 36), press, 15, Glass.INK, 1.0, 700, false)


func _wrap(at: Vector2, text: String, room: float, size: int, tint: Color) -> void:
	var face := Glass.font(500)
	# Two lines, or three that are a little smaller. Nothing is cut off.
	if face.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, room, size).y > face.get_height(size) * 2.5:
		size = maxi(size - 2, 13)
	_card.draw_multiline_string(face, at, text, HORIZONTAL_ALIGNMENT_LEFT, room, size, 3, tint)


func _path_words(path: String) -> Dictionary:
	var tree: Dictionary = Trees.PATHS.filter(func(one: Dictionary) -> bool: return one["id"] == path)[0]
	var rank := trees.rank(path)
	var known := trees.learned(path)
	var brings := trees.path() == path
	var words := {"title": tree["title"], "small": ("%d skills" % known if known != 1 else "1 skill") + "   ·   You can carry %s lb" % Carry.said(Carry.limit()), "tip": tree["blurb"] + (" Every skill you learn lets you carry 2 lb more." if trees.unlocked.size() == trees.hauls() and trees.hauls() < Carry.MOST_SKILLS else ""), "tint": Glass.INK,
			"head": "What it gives a base", "press": "Bring this one" if rank > 0 and not brings else ""}
	var old := trees.kept()
	if not old.is_empty():
		words["tip"] = "%s From before, you also keep %s." % [tree["blurb"], ", ".join(old)]
	var talent := Glass.calm(Talents.TITLES[path])
	if rank > 0:
		words["how"] = "%s %d: %s." % [talent, rank, _small(Talents.words(path, rank))]
		if brings:
			words["head"] = "You bring this to your base"
			words["tint"] = TINTS[AT_ROOT + path]
	else:
		words["how"] = "Learn %d more and everybody at your base gets a %s." % [Trees.RANKS[0] - known, talent.to_lower()]
	if rank < 3 and rank > 0:
		words["how"] += " It gets better at %d skills." % Trees.RANKS[rank]
	return words


func _small(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)


func _skill_words(id: String) -> Dictionary:
	var at := Branches.place(id)
	var branch := Branches.branch(at[0])
	var perk: Dictionary = trees.perk_of(id)
	var how := state(id)
	var words := {"title": perk["title"], "small": branch["title"], "tip": perk["tip"], "tint": Glass.INK, "how": branch["how"]}
	var lesson: Dictionary = Trees.LESSONS.get(id, {})
	match how:
		"known":
			words["head"] = "You know this"
			words["tint"] = tint_of(id)
			var steps: Array = branch["steps"]
			if at[1] == steps.size() - 1:
				words["how"] = "The top of %s. You have learned all there is." % String(branch["title"]).to_lower()
		"pick":
			words["head"] = "Pick one of the two"
			words["tint"] = tint_of(id)
			words["press"] = "Learn this"
			words["how"] = "You can learn the other one in its place later, with more practice."
		"other":
			var turn: Array = trees.turning.get(at[0], [])
			if not turn.is_empty() and turn[0] == id:
				words["head"] = "Learning this instead"
				words["share"] = 1.0 - float(turn[1]) / Trees.SWITCHING
				words["press"] = "Stop"
			else:
				words["head"] = "You took the other side"
				words["press"] = "Learn this instead"
				words["how"] = "It takes practice, and you keep what you have until then."
		"lesson":
			words["head"] = "One thing left"
			words["tint"] = tint_of(id)
			words["how"] = lesson.get("how", "")
		"next":
			words["head"] = "Getting better at it"
			words["share"] = _progress(id)
		"far":
			words["head"] = "Further up"
	if not lesson.is_empty() and how in ["next", "far"]:
		words["head"] = "Learned" if id in trees.lessons else "Needs more than practice"
		words["how"] = "You have the lesson. Now practice. %s" % branch["how"] if id in trees.lessons else lesson["how"]
	if not lesson.is_empty() and int(lesson.get("times", 1)) > 1 and trees.tries.get(id, 0) > 0:
		words["how"] += " %d of %d so far." % [trees.tries[id], lesson["times"]]
	if not lesson.is_empty() and how in ["next", "far", "lesson"] and id not in trees.lessons and trees.teachers:
		if trees.homework.has(id):
			words.merge(trees.teachers.work_words(id), true)
			words["tint"] = tint_of(id)
		else:
			words["how"] += " " + trees.teachers.way_to(id)
	return words


# What was just learned

func _on_changed() -> void:
	if open:
		_card.queue_redraw()
		_draw_all()
	for branch in Branches.branches():
		var id: String = branch["id"]
		var quarter := _quarter(id)
		if quarter > _quarters.get(id, 0) and quarter % 4 != 0:
			var step: Array = branch["steps"][mini(trees.reached(id), (branch["steps"] as Array).size() - 1)]
			if not step.any(trees.has_perk) and _told.is_empty() and _toast_left <= 0.0:
				_told.append({"small": true, "icon": trees.perk_of(step[0])["icon"], "tint": TINTS[_path_of[id]], "title": branch["title"], "detail": "", "share": trees.share_of(id, trees.reached(id))})
		_quarters[id] = quarter


func _quarter(branch: String) -> int:
	var at := trees.reached(branch)
	return at * 4 + (int(trees.share_of(branch, at) * 4.0) if at < (Branches.branch(branch)["steps"] as Array).size() else 0)


func _note_quarters() -> void:
	for branch in Branches.branches():
		_quarters[branch["id"]] = _quarter(branch["id"])


func _on_learned(id: String) -> void:
	_told.append({"icon": trees.perk_of(id)["icon"], "tint": tint_of(id), "title": "You learned %s" % _small(trees.perk_of(id)["title"]), "detail": trees.perk_of(id)["tip"]})
	if player:
		trees.apply_to_player(player)


func _on_fork(branch: String) -> void:
	var step: Array = Branches.branch(branch)["steps"][trees.reached(branch) - 1]
	for each: Array in Branches.branch(branch)["steps"]:
		if each.size() > 1:
			step = each
	_told.append({"icon": trees.perk_of(step[0])["icon"], "tint": TINTS[_path_of[branch]], "title": "%s: pick a skill" % Branches.branch(branch)["title"],
			"detail": "%s or %s. %s" % [trees.perk_of(step[0])["title"], _small(trees.perk_of(step[1])["title"]), Controller.either("Press O.", "Skills are in the pause menu.")]})


func _on_lesson(id: String) -> void:
	var at := Branches.place(id)
	if trees.reached(at[0]) > at[1]:
		return  # The skill itself is next.
	_told.append({"icon": "book-2" if Trees.LESSONS[id].has("book") else "star", "tint": tint_of(id), "title": "A lesson for %s" % _small(trees.perk_of(id)["title"]),
			"detail": "Keep at it: %s" % _small(Branches.branch(at[0])["how"])})


## Somebody will teach the player once they have done what was asked, or now.
func _on_homework(id: String) -> void:
	if not trees.teachers.is_done(id):
		await get_tree().create_timer(SPEAKS).timeout  # Their own words come first.
		if not trees.homework.has(id) or trees.teachers.is_done(id):
			return
	var calls: String = trees.teachers.People.of(int(trees.homework[id][0]))["name"]
	var title := _small(trees.perk_of(id)["title"])
	_told.append({"icon": trees.perk_of(id)["icon"], "tint": tint_of(id), "title": "Go back to %s" % calls, "detail": "You have done what was asked. Now learn %s." % title} if trees.teachers.is_done(id) else
			{"icon": trees.perk_of(id)["icon"], "tint": tint_of(id), "title": "%s will teach you" % calls, "detail": "%s. First: %s" % [trees.perk_of(id)["title"], _small(trees.teachers.LESSONS[id]["task"])]})


func _tick_toast(delta: float) -> void:
	# Over the map, the backpack or any other screen it would hide what one looks at. It goes on after that.
	var kit := world.get_node_or_null(^"TacticalHud") if is_instance_valid(world) else null
	var busy: bool = Boot.map_open or kit != null and kit.is_open() or player != null and player.get("overlay_locked") == true
	if _toast_left > 0.0:
		_toast.visible = not busy
		if busy and not open:
			return
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false
		_toast.queue_redraw()
	elif not _told.is_empty() and not open and not busy:
		_saying = _told.pop_front()
		_toast_left = HINT_LIFE if _saying.has("small") else TOAST_LIFE
		_toast.visible = true
		if not _saying.has("small"):
			_play_chime()
	elif open:
		_told.clear()


func _draw_toast() -> void:
	var life := HINT_LIFE if _saying.has("small") else TOAST_LIFE
	var fade := minf(1.0, minf(_toast_left / 0.4, (life - _toast_left) / 0.22))
	var tint: Color = _saying["tint"]
	if _saying.has("small"):
		var at := Vector2(0, 196)
		_toast.draw_circle(at, 21.0, Color(Glass.PANE, 0.7 * fade), true, -1.0, true)
		_toast.draw_arc(at, 19.5, 0.0, TAU, 48, Color(1, 1, 1, 0.2 * fade), 3.0, true)
		_toast.draw_arc(at, 19.5, -PI * 0.5, -PI * 0.5 + TAU * float(_saying["share"]), 48, Color(tint, fade), 3.0, true)
		_toast.draw_texture_rect(art(_saying["icon"]), Rect2(at - Vector2.ONE * 11.0, Vector2.ONE * 22.0), false, Color(1, 1, 1, fade))
		return
	var wide := maxf(Glass.wide(_saying["title"], 19, 700), Glass.wide(_saying["detail"], 14, 500))
	var plate := Rect2(-(wide + 96.0) * 0.5, 164.0 - 10.0 * (1.0 - fade), wide + 96.0, 66.0)
	Glass.fill(_toast, plate, Color(0.11, 0.102, 0.133, 0.82 * fade), 33.0)
	var middle := plate.position + Vector2(33, 33)
	Glass.halo(_toast, Rect2(middle - Vector2.ONE * 62.0, Vector2.ONE * 124.0), Color(tint, 0.35 * fade))
	_toast.draw_circle(middle, 24.0, Color(tint, fade), true, -1.0, true)
	_toast.draw_texture_rect(art(_saying["icon"]), Rect2(middle - Vector2.ONE * 14.0, Vector2.ONE * 28.0), false, Color(Glass.DARK, fade))
	Glass.write(_toast, plate.position + Vector2(70, 29), _saying["title"], 19, Color(1, 1, 1, fade), 0.0, 700, false)
	Glass.write(_toast, plate.position + Vector2(70, 50), _saying["detail"], 14, Color(1, 1, 1, 0.75 * fade), 0.0, 500, false)


func _build_chime() -> void:
	_chime = AudioStreamPlayer.new()
	_chime.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	_chime.stream = _make_chime()
	add_child(_chime)


func _play_chime() -> void:
	if _chime:
		_chime.play()


func _make_chime() -> AudioStreamWAV:
	var rate := 22050
	var samples := int(rate * 0.28)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t := float(i) / float(rate)
		var env := exp(-t * 9.0)
		var wave := sin(TAU * 660.0 * t) * 0.45 + sin(TAU * 990.0 * t) * 0.22
		var sample := int(clampf(wave * env, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
