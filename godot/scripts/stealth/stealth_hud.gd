extends CanvasLayer
## A compact eye and a noise ring. It shows while crouched, prone, or close enough that
## someone could notice, and fades out when standing in the open with nobody near.

const Beat := preload("res://scripts/beat.gd")
const Awareness := preload("res://scripts/stealth/stealth_awareness.gd")
const Senses := preload("res://scripts/stealth/stealth_senses.gd")
const Stance := preload("res://scripts/stealth/stealth_stance.gd")

const NEAR := 22.0
const FADE := 5.5
const FOOT := 78.0  # Its middle, over the bottom of the screen.
const BESIDE := 34.0  # Left of hunger, thirst and what was eaten, where any of those shows.

var _beat := Beat.new(1.0 / 30.0)
var _want := false
var player: CharacterBody3D
var stance: Stance
var senses: Senses

var _draw: Control
var _shown := 0.0
var _noise := 0.0
var _see := 1.0
var _aware := 0
var _drawn := Vector4.INF
var _at := Vector2.INF


func setup(body: CharacterBody3D, pose: Stance, feel: Senses) -> void:
	player = body
	stance = pose
	senses = feel
	name = "StealthHud"
	layer = 5


func _ready() -> void:
	_draw = Control.new()
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.draw.connect(_paint)
	add_child(_draw)


func _process(delta: float) -> void:
	var look_round := _beat.due(delta) > 0.0
	if look_round:
		_aware = _nearest_state()
	_see = senses.last if senses else 1.0
	_noise = senses.noise_share() if senses else 0.0
	if look_round:
		_want = _wanted()
	_shown = move_toward(_shown, 1.0 if _want else 0.0, delta * FADE)
	if _draw:
		_draw.visible = _shown > 0.02
		var look := Vector4(_shown, _noise, _see, _aware)
		var at := _place()
		if _draw.visible and (not look.is_equal_approx(_drawn) or at != _at):
			_drawn = look
			_at = at
			_draw.queue_redraw()


func _place() -> Vector2:
	var pills := get_tree().get_first_node_in_group("survival_hud")
	var row: Vector2 = pills.row_start() if pills else Vector2.INF
	return row - Vector2(BESIDE, 0.0) if row.is_finite() else Vector2(_draw.size.x * 0.5, _draw.size.y - FOOT)


func shown() -> float:
	return _shown


func _wanted() -> bool:
	if player == null or player.dying:
		return false
	if stance and stance.is_low():
		return true
	return _aware != Awareness.State.UNAWARE or _someone_near()


func _someone_near() -> bool:
	if player == null:
		return false
	for node in player.get_tree().get_nodes_in_group("zombies"):
		if node is Node3D and not bool(node.get("dead")) \
				and (node as Node3D).global_position.distance_to(player.global_position) <= NEAR:
			return true
	return false


func _nearest_state() -> int:
	var best := Awareness.State.UNAWARE
	if player == null:
		return best
	var gap := NEAR
	for node in player.get_tree().get_nodes_in_group("zombies"):
		if not (node is Node3D) or bool(node.get("dead")):
			continue
		var away := (node as Node3D).global_position.distance_to(player.global_position)
		if away > gap:
			continue
		gap = away
		best = Awareness.of(node)
	return best


func _paint() -> void:
	if _shown <= 0.02 or _draw == null:
		return
	var at := _at
	var ink := Color(1.0, 0.95, 0.82, 0.18 + 0.72 * _shown)
	var ring := Color(0.95, 0.72, 0.28, (0.2 + 0.7 * _noise) * _shown)
	_draw.draw_arc(at, 22.0, 0.0, TAU, 28, ring, 2.2, true)
	_draw.draw_arc(at, 14.0 + 8.0 * _noise, 0.0, TAU, 24, ink, 1.4, true)
	# The eye: a lid, then a pupil that shrinks as concealment rises.
	_draw.draw_arc(at, 9.0, PI * 0.15, PI * 0.85, 12, ink, 1.6, true)
	_draw.draw_arc(at, 9.0, PI * 1.15, PI * 1.85, 12, ink, 1.6, true)
	var pupil := 2.2 + 2.4 * _see
	_draw.draw_circle(at, pupil, ink)
	if _aware == Awareness.State.ALERTED:
		_draw.draw_circle(at + Vector2(18, -16), 3.2, Color(0.92, 0.28, 0.22, _shown))
	elif _aware == Awareness.State.INVESTIGATING:
		_draw.draw_circle(at + Vector2(18, -16), 3.2, Color(0.95, 0.74, 0.22, _shown))
