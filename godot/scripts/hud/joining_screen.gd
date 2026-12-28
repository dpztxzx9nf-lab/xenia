extends CanvasLayer
## What covers the way from PLAY into the online world: one of the lobby's wallpapers, what is
## going on, and a bar that moves. An autoload, so it stays up while the lobby makes way for the
## world. It draws before the slow work starts and goes away once the player can play.
##
##   Joining.open(); await Joining.drawn()   at once, on the click
##   Joining.tell(Joining.Stage.LOADING)     what is going on now
##   Joining.beat(0.6)                       from inside work that keeps the main thread
##   Joining.enter(world)                    the world stands: show it as soon as it runs smoothly
##   Joining.close()                         it did not work out

signal closed

enum Stage { JOINING, CONNECTING, LOADING, ENTERING }

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Wallpapers := preload("res://scripts/lobby_wallpapers.gd")
const WORDS: Array[String] = ["Joining Xenia...", "Connecting...", "Loading world...", "Entering Xenia..."]
const SHARE: Array[float] = [0.08, 0.22, 0.36, 0.96]  # How far along each of them is.
const COVER := 100  # Over every panel of the lobby and the world.
const FADE := 0.4
const STEADY := 0.12  # Seconds. The world runs once a few frames in a row take less.
const STEADY_FRAMES := 4
const PATIENCE := 6.0
const CREAM := UiKit.INK
const SOFT := Color("E3CFC4")
const WARM := UiKit.AMBER

const PICTURE := """
shader_type canvas_item;
uniform sampler2D plate : source_color, filter_linear, repeat_disable;
uniform sampler2D sky : source_color, filter_linear, repeat_disable;
uniform bool open_sky = false;
uniform float aspect = 1.7778;
uniform float seconds = 0.0;
const float PLATE_ASPECT = 2560.0 / 1066.0;
void fragment() {
	vec2 at = UV - 0.5;
	at *= aspect < PLATE_ASPECT ? vec2(aspect / PLATE_ASPECT, 1.0) : vec2(1.0, PLATE_ASPECT / aspect);
	at = at * (0.985 - 0.05 * (1.0 - exp(-seconds * 0.06))) + 0.5;
	vec4 scene = texture(plate, at);
	vec3 shown = scene.rgb;
	if (open_sky) {
		shown = mix(texture(sky, vec2((at.x - 0.5) / 1.10 + 0.5, at.y * 2.0)).rgb, shown, scene.a);
	}
	float low = smoothstep(0.52, 1.0, UV.y);
	shown *= 1.0 - 0.80 * low;
	COLOR = vec4(mix(shown, vec3(0.055, 0.035, 0.075), 0.45 * low), 1.0);
}
"""
const BAR := """
shader_type canvas_item;
uniform float part = 0.0;
uniform float seconds = 0.0;
uniform vec4 warm : source_color;
void fragment() {
	float done = step(UV.x, part);
	float glint = exp(-pow((fract(seconds * 0.55) * 1.5 - 0.25 - UV.x) * 9.0, 2.0));
	vec3 lit = mix(warm.rgb, vec3(1.0, 0.96, 0.88), glint * 0.75);
	COLOR = vec4(mix(vec3(1.0), lit, done), mix(0.16 + 0.22 * glint, 1.0, done));
}
"""

var active := false
var stage := Stage.JOINING
var showing := ""  # The wallpaper.
var _root: Control
var _picture: ShaderMaterial
var _bar: ShaderMaterial
var _words: Array[Label] = []
var _place: Label
var _part := 0.0
var _goal := 0.0
var _seconds := 0.0
var _last := 0
var _wanted: Array[String] = []  # Files on their way.
var _covers_3d := false
var _locked_player: WeakRef
var _turn := 0  # Goes up whenever the screen opens or closes, so an old wait knows it is over.


func _ready() -> void:
	layer = COVER
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	set_process(false)
	set_process_input(false)


## Pick the next picture and fetch it in the background, so a click never waits for it.
func prepare(besides := "") -> void:
	if DisplayServer.get_name() == "headless" or active or not _wanted.is_empty():
		return
	var ids: Array = Wallpapers.LIST.map(func(row: Dictionary) -> String: return row["id"]).filter(
			func(id: String) -> bool: return id not in [besides, showing, "gun_range"])
	showing = ids.pick_random()
	_wanted = _files(showing)
	for file in _wanted:
		ResourceLoader.load_threaded_request(file)


func open(now := Stage.JOINING) -> void:
	if active:
		tell(now)
		return
	# A retry or a party launch reopens the screen after close() released its picture.
	if _wanted.is_empty():
		prepare()
	_turn += 1
	active = true
	_part = 0.0
	_seconds = 0.0
	_last = Time.get_ticks_msec()
	if _root == null:
		_build()
	_paint()
	tell(now)
	_root.modulate.a = 1.0
	_to_front()
	show()
	set_process(true)
	set_process_input(true)
	_refresh()


## Wait until what is said now has really been on the screen.
func drawn() -> void:
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	# Nobody sees the lobby or a half-built world, so neither is drawn from here on.
	if active and stage != Stage.ENTERING:
		_cover_3d(true)


func tell(now: Stage) -> void:
	if not active:
		return
	stage = now
	_goal = maxf(_goal if _part > 0.0 else 0.0, SHARE[now])
	for i in _words.size():
		_words[i].visible = i == now


## One picture from inside work that lets no frame through. Costs nothing unless this is up.
func beat(part: float) -> void:
	if not active or DisplayServer.get_name() == "headless":
		return
	_goal = maxf(_goal, part)
	_part = maxf(_part, part - 0.02)
	_advance()
	RenderingServer.force_draw(true, 0.016)
	# Windows would otherwise call the game unresponsive.
	DisplayServer.force_process_and_drop_events()


## The world is built and the player stands in it. Its first frames still make shaders and
## stutter; they are drawn behind the picture.
func enter(world: Node) -> void:
	if not active:
		return
	tell(Stage.ENTERING)
	hold_player(world.get("player"))
	_to_front.call_deferred()
	var turn := _turn
	_cover_3d(false)
	var since := Time.get_ticks_msec()
	var before := since
	var steady := 0
	while steady < STEADY_FRAMES and Time.get_ticks_msec() - since < PATIENCE * 1000.0:
		await get_tree().process_frame
		if turn != _turn:
			return
		if not is_instance_valid(world) or not world.is_inside_tree():
			close()
			return
		hold_player(world.get("player"))
		var now := Time.get_ticks_msec()
		steady = steady + 1 if now - before < STEADY * 1000.0 and is_instance_valid(world.get("player")) else 0
		before = now
	_goal = 1.0
	_part = 1.0
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 0.0, FADE)
	await fade.finished
	if turn == _turn:
		close()


func close() -> void:
	if not active:
		return
	_turn += 1
	active = false
	_release_player()
	_goal = 0.0
	_cover_3d(false)
	hide()
	set_process(false)
	set_process_input(false)
	# Each picture is large.
	for key: String in ["plate", "sky"]:
		_picture.set_shader_parameter(key, null)
	closed.emit()


## The world keeps running behind the picture; only the local player's controls wait.
func hold_player(body: Variant) -> void:
	if not active or not is_instance_valid(body) or body.get("joining_locked") == null:
		return
	if _locked_player != null and _locked_player.get_ref() == body:
		return
	_release_player()
	_locked_player = weakref(body)
	body.set("joining_locked", true)


func _release_player() -> void:
	if _locked_player == null:
		return
	var body: Variant = _locked_player.get_ref()
	_locked_player = null
	if is_instance_valid(body):
		body.set("_pending_shot", false)
		body.set("_resume_from_modal", true)
		body.set("joining_locked", false)


func _process(_delta: float) -> void:
	_advance()


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion):
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_cover_3d(false)


## Events reach the last child of the root first.
func _to_front() -> void:
	if is_inside_tree():
		get_tree().root.move_child(self, -1)


func _cover_3d(on: bool) -> void:
	if on == _covers_3d:
		return
	_covers_3d = on
	get_tree().root.disable_3d = on


func _advance() -> void:
	var now := Time.get_ticks_msec()
	var passed := clampf((now - _last) / 1000.0, 0.0, 0.25)
	_last = now
	_seconds += passed
	# It creeps on a little while nothing is heard, but never says that more is done than is.
	_part = lerpf(_part, minf(_goal + 0.05 * (1.0 - exp(-_seconds * 0.2)), 1.0), 1.0 - exp(-passed * 4.0))
	_refresh()


func _refresh() -> void:
	_bar.set_shader_parameter("part", _part)
	_bar.set_shader_parameter("seconds", _seconds)
	_picture.set_shader_parameter("seconds", _seconds)
	var room := _root.size
	_picture.set_shader_parameter("aspect", room.x / maxf(room.y, 1.0))


static func _files(id: String) -> Array[String]:
	var files: Array[String] = [Wallpapers.FOLDER + id + ".webp"]
	if Wallpapers.entry(id)["sky"]:
		files.append(Wallpapers.FOLDER + id + "_sky.webp")
	return files


func _paint() -> void:
	if _wanted.is_empty():
		prepare()
	var made: Array[Resource] = []
	for file in _wanted:
		made.append(ResourceLoader.load_threaded_get(file))
	_wanted.clear()
	if made.is_empty() or made[0] == null:
		return
	_picture.set_shader_parameter("plate", made[0])
	_picture.set_shader_parameter("sky", made[1] if made.size() > 1 else null)
	_picture.set_shader_parameter("open_sky", made.size() > 1)
	_place.text = String(Wallpapers.entry(showing)["name"]).to_upper()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_picture = _shaded(PICTURE)
	var back := ColorRect.new()
	back.color = Color("140D18")
	back.material = _picture
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(back)
	_place = _text("", 16, SOFT, 650)
	_set_low(_place, -164.0, -138.0)
	# One label for each, so changing the words needs no layout and works in the middle of a load.
	for words in WORDS:
		var label := _text(words, 40, CREAM, 750)
		_set_low(label, -138.0, -84.0)
		_words.append(label)
	_bar = _shaded(BAR)
	_bar.set_shader_parameter("warm", WARM)
	var bar := ColorRect.new()
	bar.material = _bar
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 72.0
	bar.offset_right = -72.0
	bar.offset_top = -66.0
	bar.offset_bottom = -60.0


func _shaded(code: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = code
	return paint


func _set_low(label: Label, top: float, bottom: float) -> void:
	_root.add_child(label)
	label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_left = 72.0
	label.offset_right = -72.0
	label.offset_top = top
	label.offset_bottom = bottom


func _text(value: String, size: int, color: Color, weight: int) -> Label:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
	font.font_weight = weight
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.07, 0.7))
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label
