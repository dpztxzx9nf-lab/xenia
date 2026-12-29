extends Control

## Shared by the range and live play: hit marks, damage numbers, the reload bar and where
## incoming damage came from. Draw in reticle space without spawning labels or tweens.
const Glass := preload("res://scripts/hud/glass.gd")
const Prefs = preload("res://scripts/hud_preferences.gd")
const HitFeedback := preload("res://scripts/hit_feedback.gd")
const LIFE := 0.46
const INK := Color("17141D")
const GOLD := Color("FFC23D")
const RED := Color("F0302E")
const BLUE := Color("1FA8FF")
const CRIMSON := Color("DC143C")
const ICE := Color("8CF4FF")
const HEAD_BEAT := 0.042  # Seconds from the first tick of a headshot to the second.
const BODY_TIME := 0.16
const ARMOR_TIME := 0.22
const HEAD_TIME := 0.28
const KILL_TIME := 0.46
const KILL_GAUGE := 3.6  # Pixels each of the two bars of a kill stands off the diagonal.
const KILL_BEAT := 0.08  # And between the two pulses of a kill, as in the sound of one.
const BREAK_TIME := 0.42
const EDGE := 1.4  # Pixels of dark edge, so a mark is as clear on snow as in a cellar.
const CORNERS: Array[Vector2] = [Vector2(0.7071, 0.7071), Vector2(-0.7071, -0.7071), Vector2(0.7071, -0.7071), Vector2(-0.7071, 0.7071)]
const SIDES: Array[Vector2] = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
const NEVER := 99.0
const LOW_ROUNDS := 0.2
const EMPTY_AT := 58.0  # Pixels below the reticle, where the reload bar comes next.

## Incoming damage: an arc on a ring around the reticle, turned toward whoever dealt it.
const ARC_TIME := 1.25
const ARC_RING := 158.0
const ARC_HALF := 0.40
const ARC_MOST := 4
const ARC_MERGE := 0.45  # Radians. Hits from nearly the same way refresh one arc.
const ARC_COLOR := Color("D01C22")
const ARC_STEPS := 14

var _player: CharacterBody3D
var _numbers: Array[Dictionary] = []
var _arcs: Array[Dictionary] = []
var _hit_age := NEVER
var _kill_age := NEVER
var _break_age := NEVER
var _kill_was_head := false
var _hits := 0
var _kills := 0
var _breaks := 0
# Filled again for every shape, so drawing makes no arrays of its own.
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _band := PackedVector2Array()


func _init(player: CharacterBody3D) -> void:
	_player = player
	_band.resize(ARC_STEPS * 2 + 2)
	player.hit_damage.connect(_on_damage)
	player.hurt_from.connect(_on_hurt_from)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_CENTER)
	hide()


func _on_damage(amount: float, tint: Color) -> void:
	if _numbers.size() == 3:
		_numbers.pop_back()
	_numbers.push_front({"text": Weapons.damage_words(amount), "color": tint, "age": 0.0})


func _on_hurt_from(at: Vector3, amount: float) -> void:
	var bearing := bearing_to(at)
	var weight := clampf(amount / maxf(_player.max_health, 1.0) * 5.0, 0.0, 1.0)
	for arc in _arcs:
		if absf(angle_difference(_arc_bearing(arc), bearing)) < ARC_MERGE:
			arc.at = at - _player.world_shift
			arc.age = 0.0
			arc.weight = maxf(arc.weight, weight)
			return
	if _arcs.size() == ARC_MOST:
		_arcs.pop_front()
	# Kept apart from the open world's moving origin, so it goes on pointing at the same spot.
	_arcs.append({"at": at - _player.world_shift, "age": 0.0, "weight": weight})


func _arc_bearing(arc: Dictionary) -> float:
	return bearing_to(arc.at + _player.world_shift)


## Which way a place lies from the player as the camera sees it: 0 ahead, positive to the right.
func bearing_to(at: Vector3) -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return 0.0
	var up: Vector3 = _player._movement_up()
	var ahead := (-camera.global_basis.z).slide(up)
	if ahead.length_squared() < 0.001:
		ahead = camera.global_basis.y.slide(up)
	var toward := (at - _player.global_position).slide(up)
	if toward.length_squared() < 0.0001:
		return 0.0
	return ahead.signed_angle_to(toward, -up)


func _process(delta: float) -> void:
	for number in _numbers:
		number.age += delta
	while not _numbers.is_empty() and _numbers.back().age >= LIFE:
		_numbers.pop_back()
	for i in range(_arcs.size() - 1, -1, -1):
		_arcs[i].age += delta
		if _arcs[i].age >= ARC_TIME or _player.dying:
			_arcs.remove_at(i)
	_follow_marks(delta)
	visible = not (Boot.map_open or _player.dying or _player.chat_controls_locked or _player.match_controls_locked) \
			and (_player.hit_marker > 0.0 or marking() or not _arcs.is_empty() or not _numbers.is_empty() or _player.reload_phase() >= 0.0 or _player.empty_gun() != "" or _low())
	if visible:
		queue_redraw()


func _follow_marks(delta: float) -> void:
	_hit_age += delta
	_kill_age += delta
	_break_age += delta
	if _player.hits_marked != _hits:
		_hits = _player.hits_marked
		_hit_age = 0.0
	if _player.armor_breaks != _breaks:
		_breaks = _player.armor_breaks
		_break_age = 0.0
	if _player.kills_marked != _kills:
		_kills = _player.kills_marked
		_kill_age = 0.0
		_kill_was_head = _headshot() and _hit_age < 0.5


func marking() -> bool:
	return _hit_age < _hit_time() or _kill_age < KILL_TIME or _break_age < BREAK_TIME


# The range decides on a headshot after the hit is marked, and says so with the tint.
func _headshot() -> bool:
	return _player.hit_was_head or _player.hit_marker_tint == GOLD


## Gear or a shield took the last hit.
func _stopped() -> bool:
	return not _headshot() and _player.hit_marker_tint == HitFeedback.TINTS[HitFeedback.Kind.ARMOR]


func _hit_time() -> float:
	return HEAD_TIME if _headshot() else (ARMOR_TIME if _stopped() else BODY_TIME)


func _draw() -> void:
	var quiet := Prefs.reduced_flashes()
	_draw_arcs(quiet)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Prefs.reticle_scale())
	if _break_age < BREAK_TIME:
		_draw_break(quiet)
	if _kill_age < KILL_TIME and (_kill_age < 0.25 or _kill_age <= _hit_age + 0.05):
		_draw_kill(quiet)
	elif _hit_age < _hit_time():
		_draw_hit(quiet)
	elif _player.hit_marker > 0.0 and _kill_age >= KILL_TIME and _break_age >= BREAK_TIME:
		# A saw holds the mark open for as long as it cuts.
		_ticks(9.0, 9.0, 2.6, _faded(_player.hit_marker_tint, smoothstep(0.0, 0.08, _player.hit_marker)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Prefs.hud_scale())
	var phase: float = _player.reload_phase()
	if phase >= 0.0:
		Glass.bar(self, Rect2(-34, 41, 68, 4), phase, Prefs.reticle_color())
	elif _player.empty_gun() != "":
		_draw_empty(_player.empty_gun() == "reload")
	elif _low():
		_draw_empty(true)
	for i in _numbers.size():
		var number := _numbers[i]
		var age: float = number.age / LIFE
		var color: Color = number.color
		color.a = 1.0 - smoothstep(0.55, 1.0, age)
		var pos := Vector2(38, -12 - i * 23 - (0.0 if quiet else 12.0 * age))
		var font := get_theme_default_font()
		draw_string_outline(font, pos, number.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 5, Color(INK, color.a))
		draw_string(font, pos, number.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, color)


## An empty gun says so by the reticle, with the key that fills it.
func _draw_empty(spare: bool) -> void:
	if not spare:
		Glass.write(self, Vector2(0, EMPTY_AT), "No ammo", 19, Glass.RED, 0.5)
		return
	var key := _reload_key()
	var wide := Glass.key_wide(key) + 8.0 + Glass.wide("Reload", 19)
	Glass.key(self, Vector2(-wide * 0.5, EMPTY_AT - 6.0), key)
	Glass.write(self, Vector2(wide * 0.5, EMPTY_AT), "Reload", 19, Glass.INK, 1.0)


## Few rounds left, with more to put in.
func _low() -> bool:
	var gun := String(_player.weapon)
	var rounds: Variant = _player.get("_ammo")
	if gun == "" or gun == "chainsaw" or rounds is not Dictionary or not rounds.has(gun) or _player.dying:
		return false
	var whole: int = _player.mag_capacity(gun) if _player.has_method("mag_capacity") else 0
	return whole >= 5 and int(rounds[gun]["mag"]) <= ceili(whole * LOW_ROUNDS) and int(rounds[gun]["reserve"]) > 0


static func _reload_key() -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label("reload", Settings.values)
	return Settings.binding_label("reload", Settings.values)


## How far the ticks have jumped out: from close in, past their place, and back to it.
static func punch(age: float, strength: float) -> float:
	if age < 0.024:
		return lerpf(0.72, 1.0 + strength, age / 0.024)
	return 1.0 + strength * (1.0 - smoothstep(0.024, 0.10, age))


## The two beats of a kill: how far out its ticks stand, 1 at rest, and how solid they are.
## They slam in, ease off, and slam in again a little less far before they fade.
static func kill_pulse(age: float) -> Vector2:
	if age < KILL_BEAT:
		return Vector2(1.0 + 1.0 * pow(1.0 - minf(age / 0.05, 1.0), 2.0), 1.0 - 0.55 * smoothstep(0.04, KILL_BEAT, age))
	var again := age - KILL_BEAT
	return Vector2(1.0 + 0.6 * pow(1.0 - minf(again / 0.08, 1.0), 2.0), 1.0 - smoothstep(0.55, 1.0, again / (KILL_TIME - KILL_BEAT)))


func _draw_hit(quiet: bool) -> void:
	if _headshot():
		var jump := 1.0 if quiet else punch(_hit_age, 0.75)
		var alpha := (1.0 - smoothstep(0.55, 1.0, _hit_age / HEAD_TIME)) * (0.75 if quiet else 1.0)
		_ticks(10.0 * jump, 13.0, 4.6, _faded(GOLD, alpha))
		# Then a second tick, crimson, cracking out past the first.
		var beat := _hit_age - HEAD_BEAT
		if quiet or beat >= 0.0:
			var again := 1.0 if quiet else punch(beat, 0.55)
			_ticks(12.0 + 15.0 * again, 9.0, 5.4, _faded(CRIMSON, alpha))
		return
	var stopped := _stopped()
	var jump := 1.0 if quiet else punch(_hit_age, 0.50)
	var solid := (1.0 - smoothstep(0.45, 1.0, _hit_age / _hit_time())) * (0.65 if quiet else 1.0)
	_ticks(9.0 * jump, 9.0 if stopped else 12.0, 3.6, _faded(_player.hit_marker_tint, solid))
	if stopped:
		# Each tick runs into a plate, so it is told from a plain hit by shape as well as colour.
		_plates(21.5 * jump, 15.0, 3.4, _faded(_player.hit_marker_tint, solid))


## Long double bars of red that slam in from outside twice, with gold at the tips, and a thin
## ring that leaves them on the second beat. Heavier than any hit. Reduced flashes holds them still.
func _draw_kill(quiet: bool) -> void:
	var pulse := kill_pulse(_kill_age)
	var close := 1.0 if quiet else pulse.x
	var alpha := (1.0 - smoothstep(0.62, 1.0, _kill_age / KILL_TIME)) * 0.75 if quiet else pulse.y
	var ring := (_kill_age - KILL_BEAT) / 0.20
	if not quiet and ring > 0.0 and ring < 1.0:
		var out := 1.0 - pow(1.0 - ring, 3.0)
		draw_arc(Vector2.ZERO, lerpf(14.0, 38.0, out), 0.0, TAU, 40, _faded(RED, 0.60 * (1.0 - ring)), lerpf(3.0, 1.0, out), true)
	_ticks(8.0 * close, 19.0, 4.4, _faded(RED, alpha), KILL_GAUGE)
	_ticks(8.0 * close + 21.5, 5.5, 4.4, _faded(GOLD, alpha), KILL_GAUGE)
	if _kill_was_head:
		for side in SIDES:
			_shard(side * (24.0 * close), side, 5.0, _faded(GOLD, alpha))


## A plate or helmet giving way: a cyan crack at each side, breaking into blue splinters that
## fly out and spin between the ticks.
func _draw_break(quiet: bool) -> void:
	var t := _break_age / BREAK_TIME
	var out := 34.0 if quiet else lerpf(18.0, 40.0, 1.0 - pow(1.0 - minf(1.0, t * 2.2), 3.0))
	var alpha := (1.0 - smoothstep(0.55, 1.0, t)) * (0.7 if quiet else 1.0)
	var whole := 1.0 - smoothstep(0.10, 0.42, t)
	for side in SIDES:
		var flank := side.orthogonal()
		_shard(side * out, side, 13.0, _faded(BLUE, alpha))
		_shard(side * (out + 1.0), side, 7.0, _faded(ICE, alpha))
		for turn: float in [-1.0, 1.0]:
			var spin := 0.0 if quiet else turn * t * 1.6
			_shard(side * (out - 4.0) + flank * turn * (0.40 * out), (side + flank * turn * 0.55).normalized().rotated(spin), 8.0, _faded(ICE, alpha))
			if whole > 0.0 and not quiet:
				# The plate's edge, there for a moment before it goes.
				draw_line(side * 25.0 + flank * turn * 3.0, side * 19.0 + flank * turn * 15.0, _faded(ICE, whole), 2.6, true)


## Four diagonal ticks, wide at the reticle and narrow at the tip. With a gauge each is a pair
## of bars, that far to either side.
func _ticks(gap: float, length: float, width: float, color: Color, gauge: float = 0.0) -> void:
	var dark := Color(INK, color.a * 0.6)
	for ray in CORNERS:
		_tick(ray, gap - EDGE, length + EDGE * 2.0, width + EDGE * 2.0, dark, gauge)
		if gauge > 0.0:
			_tick(ray, gap - EDGE, length + EDGE * 2.0, width + EDGE * 2.0, dark, -gauge)
			_tick(ray, gap, length, width, color, -gauge)
		_tick(ray, gap, length, width, color, gauge)


## A short bar across the end of every tick.
func _plates(gap: float, across: float, width: float, color: Color) -> void:
	var dark := Color(INK, color.a * 0.6)
	for ray in CORNERS:
		var flank := ray.orthogonal() * across * 0.5
		draw_line(ray * gap - flank * 1.12, ray * gap + flank * 1.12, dark, width + EDGE * 2.0, true)
		draw_line(ray * gap - flank, ray * gap + flank, color, width, true)


func _tick(ray: Vector2, gap: float, length: float, width: float, color: Color, aside: float = 0.0) -> void:
	var flank := ray.orthogonal() * width * 0.5
	var near := ray * gap + ray.orthogonal() * aside
	var far := ray * (gap + length) + ray.orthogonal() * aside
	_quad[0] = near + flank
	_quad[1] = far + flank * 0.55
	_quad[2] = far - flank * 0.55
	_quad[3] = near - flank
	draw_colored_polygon(_quad, color)


func _shard(at: Vector2, ahead: Vector2, size_px: float, color: Color) -> void:
	var flank := ahead.orthogonal() * size_px * 0.55
	_tri[0] = at + ahead * size_px
	_tri[1] = at + flank
	_tri[2] = at - flank
	draw_colored_polygon(_tri, color)


## How solid an arc is: there at once, held, and then a long even fade. Harder hits show more.
static func arc_strength(age: float, weight: float) -> float:
	return smoothstep(-0.02, 0.05, age) * (1.0 - smoothstep(0.30, 1.0, age / ARC_TIME)) * lerpf(0.72, 0.94, weight)


func _draw_arcs(quiet: bool) -> void:
	for arc in _arcs:
		var alpha := arc_strength(arc.age, arc.weight) * (0.7 if quiet else 1.0)
		var ring := ARC_RING if quiet else ARC_RING + 8.0 * (1.0 - smoothstep(0.0, 0.10, arc.age))
		var half: float = ARC_HALF + 0.10 * arc.weight
		var thick: float = 6.0 + 5.0 * arc.weight
		draw_set_transform(Vector2.ZERO, _arc_bearing(arc), Vector2.ONE * Prefs.hud_scale())
		_blade(ring, half + 0.012, thick + 3.0, Color(INK, alpha * 0.45))
		_blade(ring, half, thick, Color(ARC_COLOR, alpha))
		# A small point in the middle, for the exact way.
		_shard(Vector2.UP * (ring + thick * 0.5 - 1.0), Vector2.UP, 8.0, Color(ARC_COLOR, alpha))


## A band that is thickest in the middle and runs out to nothing at both ends.
func _blade(ring: float, half: float, thick: float, color: Color) -> void:
	for i in ARC_STEPS + 1:
		var along := lerpf(-1.0, 1.0, float(i) / ARC_STEPS)
		var ray := Vector2.UP.rotated(along * half)
		var deep := thick * sqrt(maxf(0.0, 1.0 - along * along)) + 0.6
		_band[i] = ray * (ring + deep * 0.5)
		_band[ARC_STEPS * 2 + 1 - i] = ray * (ring - deep * 0.5)
	draw_colored_polygon(_band, color)


static func _faded(color: Color, alpha: float) -> Color:
	return Color(color, alpha)
