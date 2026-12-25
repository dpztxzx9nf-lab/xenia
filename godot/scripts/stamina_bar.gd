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

var _player: CharacterBody3D
var _shown := 0.0
var _trail := 1.0  # What was just spent, draining after it.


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
	draw_rect(Rect2(box.position, Vector2(LONG * left, THICK)), Color(tint, _shown))
	if brawl.winding:
		draw_set_transform(size * 0.5, 0.0, Vector2.ONE * Prefs.reticle_scale())
		var half := 0.80
		draw_arc(Vector2.ZERO, 38.0, PI * 0.5 - half, PI * 0.5 + half, 24, Color(BACK, 0.75), 9.0, true)
		if brawl.charge > 0.01:
			var reach: float = half * brawl.charge
			draw_arc(Vector2.ZERO, 38.0, PI * 0.5 - reach, PI * 0.5 + reach, 24, FULL if brawl.charge >= 1.0 else FILL, 6.0, true)
