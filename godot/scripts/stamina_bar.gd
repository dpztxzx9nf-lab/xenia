extends Control
## A thin bar over the health while stamina is spent or coming back, and an arc under the
## reticle while a smash is drawn back. Neither is there when there is nothing to say.

const Prefs := preload("res://scripts/hud_preferences.gd")
const LONG := 280.0
const THICK := 7.0
const BACK := Color(0.08, 0.05, 0.06, 0.85)
const FILL := Color("F4D35E")
const LOW := Color("E0503A")
const FULL := Color("FFF1C2")
const LOW_FRAC := 0.28
const PULSE_HZ := 1.15
const REGEN_CUE := 0.42

var _player: CharacterBody3D
var _shown := 0.0
var _trail := 1.0  # What was just spent, draining after it.
var _pulse := 0.0
var _regen_cue := 0.0
var _was_resting := false
var _prev_stamina := -1.0
## QA reads these: low pulse is on, and the regen-ready cue is showing.
var low_pulse := false
var regen_ready := false


func _init(player: CharacterBody3D) -> void:
	_player = player
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()


func _process(delta: float) -> void:
	var brawl: Node = _player.brawl
	var pool: float = brawl.max_stamina() if brawl.has_method("max_stamina") else brawl.MAX_STAMINA
	var left: float = brawl.stamina / pool
	_trail = maxf(left, _trail - delta * 0.9)
	_shown = move_toward(_shown, 1.0 if left < 0.999 or brawl.refused_ago < 0.5 else 0.0, delta * (8.0 if left < 0.999 else 2.5))
	_pulse += delta
	var resting: bool = brawl.get("_rest") != null and float(brawl.get("_rest")) > 0.0
	var rising: bool = _prev_stamina >= 0.0 and brawl.stamina > _prev_stamina + 0.02
	if _was_resting and not resting and left < 0.999:
		_regen_cue = REGEN_CUE
	elif rising and _regen_cue <= 0.0 and left < 0.999 and not resting:
		_regen_cue = REGEN_CUE * 0.55
	_was_resting = resting
	_prev_stamina = brawl.stamina
	_regen_cue = maxf(_regen_cue - delta, 0.0)
	low_pulse = left < LOW_FRAC or brawl.stamina < brawl.KICK_COST
	regen_ready = _regen_cue > 0.0
	visible = not (Boot.map_open or _player.dying or _player.chat_controls_locked or _player.match_controls_locked) \
			and (_shown > 0.0 or brawl.winding)
	if visible:
		queue_redraw()


func _draw() -> void:
	var brawl: Node = _player.brawl
	var pool: float = brawl.max_stamina() if brawl.has_method("max_stamina") else brawl.MAX_STAMINA
	var left: float = brawl.stamina / pool
	var scaled := Prefs.hud_scale()
	draw_set_transform(Vector2(36.0, size.y - 24.0), 0.0, Vector2.ONE * scaled)
	var box := Rect2(0.0, -64.0, LONG, THICK)
	draw_rect(box, Color(BACK, BACK.a * _shown))
	draw_rect(Rect2(box.position, Vector2(LONG * _trail, THICK)), Color(1.0, 1.0, 1.0, 0.30 * _shown))
	var tint := LOW if left * pool < brawl.KICK_COST else FILL
	if brawl.refused_ago < 0.35 and not Prefs.reduced_flashes():
		tint = tint.lerp(Color.WHITE, 0.6 * (1.0 - brawl.refused_ago / 0.35))
	var fill_a := _shown
	if low_pulse and not Prefs.reduced_flashes():
		fill_a *= 0.70 + 0.30 * (0.5 + 0.5 * sin(_pulse * TAU * PULSE_HZ))
	draw_rect(Rect2(box.position, Vector2(LONG * left, THICK)), Color(tint, fill_a))
	if regen_ready:
		var cue := FULL if not Prefs.reduced_flashes() else FILL
		var tip := clampf(_regen_cue / REGEN_CUE, 0.0, 1.0)
		draw_rect(Rect2(box.position + Vector2(LONG * left - 2.0, -1.0), Vector2(3.0, THICK + 2.0)), Color(cue, 0.55 * tip * _shown))
	if brawl.winding:
		draw_set_transform(size * 0.5, 0.0, Vector2.ONE * Prefs.reticle_scale())
		var half := 0.80
		draw_arc(Vector2.ZERO, 38.0, PI * 0.5 - half, PI * 0.5 + half, 24, Color(BACK, 0.75), 9.0, true)
		if brawl.charge > 0.01:
			var reach: float = half * brawl.charge
			draw_arc(Vector2.ZERO, 38.0, PI * 0.5 - reach, PI * 0.5 + reach, 24, FULL if brawl.charge >= 1.0 else FILL, 6.0, true)
