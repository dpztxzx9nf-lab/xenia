extends Node3D
## The words on the ringside board and on the two scoreboards over the stands. The boards
## themselves are part of the building, see poi_kit_pit.gd.

const Site := preload("res://scripts/matches/pit_site.gd")
const Games := preload("res://scripts/matches/match_games.gd")

const INK := Color("F2EAD6")
const DIM := Color("A89F8A")
const GOLD := Color("F2B632")
const RED := Color("FF5A48")
const BLUE := Color("6FB6FF")
const SIDES: Array[Color] = [RED, BLUE]
const SEEN := 70.0
const PIXEL := 0.0032
## [place, reach, energy] of what the enamel hoods give, day and night: over the floor, over the
## stands on either side, and in the lobby.
const LAMPS := [
	[Vector3(-6.4, 5.7, -0.8), 16.0, 5.5],
	[Vector3(6.4, 5.7, -0.8), 16.0, 5.5],
	[Vector3(-3.4, 2.3, 10.7), 8.0, 0.8],
	[Vector3(4.6, 2.3, 10.7), 8.0, 0.8],
]

var _board: Dictionary[String, Label3D] = {}
var _scores: Array[Dictionary] = []


## Under a node that lies over the zone, so places are in world metres.
func _ready() -> void:
	name = "PitBoards"
	position = Site.middle()
	var on_board := _face(Site.BOARD + Vector3(0, 0, 0.05), 0.0)
	_board = {
		"title": _words(on_board, Vector2(0, 0.74), 74, GOLD),
		"game": _words(on_board, Vector2(0, 0.42), 104, INK),
		"rule": _words(on_board, Vector2(0, 0.17), 52, DIM),
		"people": _words(on_board, Vector2(0, -0.06), 60, INK, true),
	}
	_board["title"].text = "THE PIT"
	for row in LAMPS:
		var lamp := OmniLight3D.new()
		lamp.position = row[0]
		lamp.omni_range = row[1]
		lamp.light_energy = row[2]
		lamp.light_color = Color("FFEBD0")
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 50.0
		lamp.distance_fade_length = 20.0
		add_child(lamp)
	for row in Site.SCORES:
		var face := _face(row[0] + Vector3(0, 0, 0.09 if row[1] == 0.0 else -0.09), row[1])
		_scores.append({
			"title": _words(face, Vector2(0, 0.88), 100, GOLD),
			"left": _words(face, Vector2(-2.3, 0.1), 330, RED),
			"mid": _words(face, Vector2(0, 0.12), 170, INK),
			"right": _words(face, Vector2(2.3, 0.1), 330, BLUE),
			"left_name": _words(face, Vector2(-2.3, -0.74), 92, INK),
			"right_name": _words(face, Vector2(2.3, -0.74), 92, INK),
			"list": _words(face, Vector2(0, 0.56), 88, INK, true),
		})


func _face(at: Vector3, yaw: float) -> Node3D:
	var made := Node3D.new()
	made.position = at
	made.rotation.y = deg_to_rad(yaw)
	add_child(made)
	return made


func _words(on: Node3D, at: Vector2, size: int, tint: Color, from_top := false) -> Label3D:
	var label := Label3D.new()
	label.position = Vector3(at.x, at.y, 0.0)
	label.font_size = size
	label.pixel_size = PIXEL
	label.modulate = tint
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP if from_top else VERTICAL_ALIGNMENT_CENTER
	label.visibility_range_end = SEEN
	on.add_child(label)
	return label


static func _write(label: Label3D, words: String, tint := Color.TRANSPARENT) -> void:
	if label.text != words:
		label.text = words
	if tint.a > 0.0 and label.modulate != tint:
		label.modulate = tint


## `lobby` and `bout` as match_rules.gd checks them, and `name_of` says who a number is.
func show_state(lobby: Dictionary, bout: Dictionary, name_of: Callable) -> void:
	if lobby.is_empty():
		return
	var game: int = lobby["game"]
	_write(_board["game"], Games.NAMES[game])
	_write(_board["rule"], "%s  ·  %s" % [Games.goal_words(game, lobby["goal"]), Games.SETS[lobby["guns"]][0] if Games.picks_guns(game) else "TEN GUNS"])
	var names: PackedStringArray = []
	for id: int in lobby["who"]:
		names.append(String(name_of.call(id)).to_upper())
	var lines: PackedStringArray = []
	for i in range(0, names.size(), 3):
		lines.append("   ".join(names.slice(i, i + 3)))
	_write(_board["people"], "A MATCH IS ON" if not bout.is_empty() else ("\n".join(lines) if not lines.is_empty() else "WHO'S FIRST?"))
	for face in _scores:
		_show_score(face, bout, name_of)


func _show_score(face: Dictionary, bout: Dictionary, name_of: Callable) -> void:
	for part: String in ["left", "mid", "right", "left_name", "right_name", "list"]:
		if bout.is_empty():
			_write(face[part], "")
	if bout.is_empty():
		_write(face["title"], "THE PIT")
		_write(face["mid"], "NEXT FIGHT\nAT THE BOARD", DIM)
		return
	var game: int = bout["game"]
	_write(face["title"], "%s  ·  %s" % [Games.NAMES[game], Games.goal_words(game, bout["goal"])])
	if game in [Games.Game.DUEL, Games.Game.TEAMS]:
		var names: Array[PackedStringArray] = [[], []]
		var scores := [0, 0]
		for id: int in bout["who"]:
			var side := clampi(bout["who"][id]["side"], 0, 1)
			names[side].append(String(name_of.call(id)).to_upper())
			scores[side] = bout["who"][id]["score"]
		_write(face["left"], str(scores[0]))
		_write(face["right"], str(scores[1]))
		_write(face["mid"], clock_of(bout), INK)
		_write(face["left_name"], _joined(names[0]))
		_write(face["right_name"], _joined(names[1]))
		_write(face["list"], "")
		return
	var ids: Array = bout["who"].keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return bout["who"][a]["score"] > bout["who"][b]["score"])
	var lines: PackedStringArray = []
	for id: int in ids.slice(0, 5):
		lines.append("%d   %s%s" % [bout["who"][id]["score"], String(name_of.call(id)).to_upper(), "   HUNTS" if id == bout["hunter"] else ""])
	for part: String in ["left", "mid", "right", "left_name", "right_name"]:
		_write(face[part], "")
	(face["list"] as Label3D).font_size = 88 if lines.size() > 3 else 140
	_write(face["list"], "\n".join(lines))


static func _joined(names: PackedStringArray) -> String:
	return " · ".join(names.slice(0, 2)) + (" +%d" % (names.size() - 2) if names.size() > 2 else "")


static func clock_of(bout: Dictionary) -> String:
	var left := maxi(0, ceili(bout["left"]))
	return "%d:%02d" % [left / 60, left % 60] if bout["phase"] == Games.Phase.LIVE else "ROUND %d" % bout["round"]
