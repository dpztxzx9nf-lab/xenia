extends Node
## What the whole world should know about: said once over the handheld, shown under the compass, and
## kept on both maps, the corner map and the compass for as long as it goes on.
##
##   News.tell(&"raid:12", {"title": "Horde heading for your base", "line": "Four minutes out", "at": spot,
##       "ends": 240.0, "voice": "raid_horde", "tint": UiKit.BAD, "urgent": true})
##   News.over(&"raid:12", "Your base held", "The dead have moved on", "raid_held")
##
## `at` is in world metres and `ends` in seconds from now. Telling the same thing again only moves its
## marker and its clock, unless it brings "say": true. "voice" names a line of radio/dispatch_voice.gd;
## without one there is only the tone. All of this is this player's own game: whoever calls it makes
## sure that everybody who should hear of it does.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Dispatch := preload("res://scripts/radio/dispatch_voice.gd")
const VOICE := "res://audio/radio/dispatch.ogg"

const TONE := 0.62  # Seconds of it before the voice.
const SHOWN := 6.5
const FADES := 0.5
const MOST := 4  # Waiting to be said. Older ones are let go.
const STALE := 25.0
const MIX := 22050

static var _known: Dictionary[StringName, Dictionary] = {}
static var _queue: Array[Dictionary] = []

var spoken: Array[String] = []  # What has been said, for the tests.

var _tone: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _calls: Dictionary[bool, AudioStreamWAV] = {}
var _layer: CanvasLayer
var _banner: Control
var _place: Node
var _big: Label
var _small: Label
var _left := 0.0
var _busy := 0.0  # Until the next may be said.
var _then: Array = []  # [seconds until the voice starts, line]
var _stops := 0.0


## Lines over the map that somebody has drawn: whose they are -> [from, to, colour], in world metres.
static var lines: Dictionary[StringName, Array] = {}


static func tell(id: StringName, what: Dictionary) -> void:
	var fresh := not _known.has(id)
	var row: Dictionary = _known.get(id, {"tint": UiKit.AMBER, "urgent": false, "title": "", "line": "", "at": Vector3.ZERO, "until": -1.0})
	for part: String in ["title", "line", "at", "tint", "urgent"]:
		if what.has(part):
			row[part] = what[part]
	if what.has("ends"):
		row["until"] = _now() + float(what["ends"])
	row["waits"] = what.get("waits", row.get("waits", true) and not row["urgent"])
	_known[id] = row
	if what.get("say", fresh):
		_say(row["title"], row["line"], what.get("voice", ""), row["tint"], row["urgent"], row["waits"], id)


## It has ended, and that is news too. `own` is for what this player has done or owns. What was urgent,
## or would not wait, is theirs anyway.
static func over(id: StringName, title: String, line: String, voice := "", own := false) -> void:
	var row: Dictionary = _known.get(id, {})
	forget(id)
	_say(title, line, voice, row.get("tint", UiKit.AMBER), false, row.get("waits", true), &"", own or row.get("urgent", false) or not row.get("waits", true))


## It has ended and nobody needs to be told.
static func forget(id: StringName) -> void:
	_known.erase(id)
	_queue = _queue.filter(func(said: Dictionary) -> bool: return said["of"] != id)  # Too late to say it began.


static func knows(id: StringName) -> bool:
	return _known.has(id)


## Everything that goes on now: {title, line, at, tint, urgent, left}. `left` is below zero for what
## has no clock, or whose time has come.
static func rows() -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	for id in _known:
		var row := _known[id]
		made.append(row.merged({"id": id, "left": row["until"] - _now() if row["until"] >= 0.0 else -1.0}))
	return made


## As it stands beside a marker: "Horde on the move  1:20".
static func words(row: Dictionary) -> String:
	return row["title"] if row["left"] < 0.0 else "%s  %d:%02d" % [row["title"], int(row["left"]) / 60, int(row["left"]) % 60]


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func _say(title: String, line: String, voice: String, tint: Color, urgent: bool, waits: bool, of := &"", own := false) -> void:
	var said := {"of": of, "own": own or urgent or not waits, "title": title, "line": line, "voice": voice, "tint": tint, "urgent": urgent, "waits": waits, "since": _now()}
	if urgent:
		_queue.push_front(said)
	else:
		_queue.append(said)
	while _queue.size() > MOST:
		var least := _queue.rfind_custom(func(each: Dictionary) -> bool: return each["waits"])
		_queue.remove_at(least if least >= 0 else _queue.size() - 1)


func _ready() -> void:
	name = "WorldNews"
	_tone = _speaker("NewsTone")
	_voice = _speaker("NewsVoice")
	_calls = {false: _make_tone([880.0, 1175.0]), true: _make_tone([1175.0, 880.0, 1175.0])}
	_build_banner()


func _exit_tree() -> void:
	_known.clear()
	_queue.clear()


func _process(delta: float) -> void:
	_busy -= delta
	_left -= delta
	_stops -= delta
	if _stops <= 0.0 and _voice.playing:
		_voice.stop()
	if not _then.is_empty():
		_then[0] -= delta
		if _then[0] <= 0.0:
			_speak(_then[1])
			_then = []
	if _busy <= 0.0 and not _queue.is_empty():
		_put_out_next()
	_banner.modulate.a = clampf(_left / FADES, 0.0, 1.0)
	_layer.visible = not Boot.map_open


## What may wait does so until the player is through with what they are in the middle of. The rest goes past it.
func _put_out_next() -> void:
	var held := TopBanners.pressing(TopBanners.Row.BASE_NEWS)
	for i in _queue.size():
		if not held or not _queue[i]["waits"]:
			_put_out(_queue.pop_at(i))
			return


func _put_out(what: Dictionary) -> void:
	_big.text = what["title"]
	_small.text = what["line"]
	_big.add_theme_color_override(&"font_color", what["tint"])
	_small.add_theme_color_override(&"font_color", UiKit.INK)
	# A player's first steps, and news from far away, wait for what is about their own base, work and people.
	_place.row = TopBanners.Row.BASE_NEWS if what["own"] else TopBanners.Row.EVENT
	# A voice says how far off it is, which is no longer so when this had to wait.
	var line: String = what["voice"] if not what["waits"] or _now() - what["since"] < STALE else ""
	var lasts := TONE
	if Dispatch.CLIPS.has(line):
		lasts += float(Dispatch.CLIPS[line][1])
		_then = [TONE, line]
	_left = maxf(SHOWN, lasts + 0.5)
	_busy = _left + 0.4
	spoken.append(line if line != "" else what["title"])
	if not WorldSfx.silent:
		_tone.stream = _calls[what["urgent"]]
		_tone.play()


func _speak(line: String) -> void:
	_stops = float(Dispatch.CLIPS[line][1])
	if WorldSfx.silent or not ResourceLoader.exists(VOICE):
		return
	if _voice.stream == null:
		_voice.stream = load(VOICE)
	_voice.play(float(Dispatch.CLIPS[line][0]))


func _speaker(called: String) -> AudioStreamPlayer:
	var made := AudioStreamPlayer.new()
	made.name = called
	made.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	made.volume_db = -7.0 if called == "NewsTone" else -2.0
	add_child(made)
	return made


func _build_banner() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 8
	_layer.name = "NewsBanner"
	add_child(_layer)
	_banner = Control.new()
	_banner.name = "News"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 128.0
	_banner.modulate.a = 0.0
	_layer.add_child(_banner)
	_big = Label.new()
	_small = Label.new()
	for label: Label in [_big, _small]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_banner.add_child(label)
	_small.position.y = 28.0
	TopBanners.join(_banner, TopBanners.Row.EVENT)
	_place = _banner.find_child("TopBannerRow", false, false)


## Short pips, as a set gives before a call to everybody. No real warning system sounds like this.
static func _make_tone(notes: Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(int(MIX * TONE) * 2)
	var each := 0.13
	for i in data.size() / 2:
		var t := float(i) / MIX
		var n := int(t / (each + 0.03))
		var into := t - n * (each + 0.03)
		var value := 0.0
		if n < notes.size() and into < each:
			value = sin(TAU * float(notes[n]) * t) * 0.32 * minf(1.0, minf(into, each - into) / 0.012)
		data.encode_s16(i * 2, int(value * 32767.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = MIX
	made.data = data
	return made
