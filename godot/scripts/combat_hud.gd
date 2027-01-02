extends Control

## Shared by the range and live play: damage numbers, the reload bar and where incoming damage
## came from. There are no hit marks: the body that was hit shows the hit. Draws without spawning
## labels or tweens.
const Glass := preload("res://scripts/hud/glass.gd")
const Prefs = preload("res://scripts/hud_preferences.gd")
const HitFeedback := preload("res://scripts/hit_feedback.gd")
const HEAD_TINT: Color = HitFeedback.TINTS[HitFeedback.Kind.HEAD]
const KILL_TINT: Color = HitFeedback.TINTS[HitFeedback.Kind.KILL]
const INK := Color("17141D")
## Damage numbers stand by the spot that was hit, and stay there as the view turns.
const NUMBER_TIME := 0.85  # Seconds after the last hit it counts.
const NUMBER_FADE := 0.30
const NUMBER_POP := 0.14
const NUMBER_SIZE := 26
const NUMBER_HEAD := 32
const NUMBER_KILL := 34
const NUMBER_MOST := 8
const NUMBER_ASIDE := Vector2(20, -14)  # Pixels off the spot, so the wound stays in view.
const NUMBER_RISE := 26.0
const LOW_ROUNDS := 0.2
const DIRTY_FROM := 2.5
const DIRTY_TO := 9.0
const EMPTY_AT := 58.0  # Pixels below the reticle, where the reload bar comes next.

## Incoming damage: an arc on a ring around the reticle, turned toward whoever dealt it.
const TUBES_FOR := 1.8
const TELLS := 6  # Times. By then they know.
const ARC_TIME := 1.25
const ARC_RING := 158.0
const ARC_HALF := 0.40
const ARC_MOST := 4
const ARC_MERGE := 0.45  # Radians. Hits from nearly the same way refresh one arc.
const ARC_COLOR := Color("D01C22")
const ARC_STEPS := 14

var _player: CharacterBody3D
var _aimed := 0.0  # Seconds.
var _told := 0  # How often it was said what else could be loaded.
var _numbers: Array[Dictionary] = []
var _arcs: Array[Dictionary] = []
var _turn := 0  # Every other number leans the other way, so a fast gun stays readable.
# Filled again for every shape, so drawing makes no arrays of its own.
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


## Adds to the number that body already has, or starts one, as the player chose in the settings.
func _on_damage(amount: float, tint: Color, at := Vector3.INF, who := 0) -> void:
	var mode := String(Settings.get_value("damage_numbers"))
	if mode == "Off":
		return
	# Kept apart from the open world's moving origin, as the arcs below are.
	var spot: Vector3 = at - _player.world_shift if at.is_finite() else Vector3.INF
	if mode == "Add up" and who != 0:
		for number in _numbers:
			if number.who == who and number.age < NUMBER_TIME and (number.at as Vector3).is_finite() == spot.is_finite():
				number.sum += amount
				number.text = Weapons.damage_words(number.sum)
				number.tint = tint
				number.age = 0.0
				if spot.is_finite():
					number.at = (number.at as Vector3).lerp(spot, 0.35)
				return
	if _numbers.size() == NUMBER_MOST:
		_numbers.pop_front()
	_turn += 1
	_numbers.append({"who": who, "sum": amount, "text": Weapons.damage_words(amount), "tint": tint, "at": spot, "age": 0.0,
			"aside": Vector2.ZERO if mode == "Add up" else Vector2([0.0, 18.0, 6.0][_turn % 3], [0.0, -12.0, 12.0][_turn % 3])})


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
	if _player.hit_kind == HitFeedback.Kind.KILL and _player.hit_marker > 0.0 and not _numbers.is_empty():
		_numbers[-1].tint = KILL_TINT
	for i in range(_numbers.size() - 1, -1, -1):
		_numbers[i].age += delta
		if _numbers[i].age >= NUMBER_TIME:
			_numbers.remove_at(i)
	for i in range(_arcs.size() - 1, -1, -1):
		_arcs[i].age += delta
		if _arcs[i].age >= ARC_TIME or _player.dying:
			_arcs.remove_at(i)
	if _player.is_aiming():
		if _aimed == 0.0:
			_told += 1 if _has_choice() else 0
		_aimed += delta
	else:
		_aimed = 0.0
	visible = not (Boot.map_open or _player.dying or _player.chat_controls_locked or _player.match_controls_locked) \
			and (not _arcs.is_empty() or not _numbers.is_empty() or _player.reload_phase() >= 0.0 or _player.empty_gun() != "" or _low() or _trouble() != "" or _tubes())
	if visible:
		queue_redraw()


func _draw() -> void:
	var quiet := Prefs.reduced_flashes()
	_draw_arcs(quiet)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Prefs.hud_scale())
	var phase: float = _player.reload_phase()
	if phase >= 0.0:
		Glass.bar(self, Rect2(-34, 41, 68, 4), phase, Prefs.reticle_color())
	elif _trouble() == "jam":
		_draw_key("Clear the jam")
	elif _player.empty_gun() != "":
		_draw_empty(_player.empty_gun() == "reload")
	elif _low():
		_draw_empty(true)
	elif _trouble() == "dirty":
		_draw_key("Hold to clean")
	elif _tubes():
		_draw_key(AmmoTypes.short(_next_kind()) if not Weapons.has_slugs(String(_player.weapon)) else "Buckshot" if _player.slugs else "Slugs")
	_draw_numbers(quiet)


func _draw_numbers(quiet: bool) -> void:
	var camera := get_viewport().get_camera_3d()
	var middle := get_global_transform().origin
	for number in _numbers:
		var spot := Vector2.ZERO
		if (number.at as Vector3).is_finite():
			var place: Vector3 = number.at + _player.world_shift
			if camera == null or camera.is_position_behind(place):
				continue
			spot = camera.unproject_position(place) - middle
		paint_number(self, spot, number.text, number.tint, number.age, quiet, number.aside)


## One number, `age` seconds after the last hit in it: it jumps, settles, and drifts up as it goes.
static func paint_number(on: CanvasItem, spot: Vector2, text: String, tint: Color, age: float, quiet := false, aside := Vector2.ZERO) -> void:
	var going := smoothstep(NUMBER_TIME - NUMBER_FADE, NUMBER_TIME, age)
	var jump := 1.0 if quiet else 1.0 + 0.55 * pow(1.0 - minf(age / NUMBER_POP, 1.0), 2.0)
	var scaled := Prefs.hud_scale()
	var at := spot + (NUMBER_ASIDE + aside) * scaled - Vector2(0, 0.0 if quiet else NUMBER_RISE * going)
	var big := NUMBER_KILL if tint == KILL_TINT else (NUMBER_HEAD if tint == HEAD_TINT else NUMBER_SIZE)
	var face := Glass.font(800)
	on.draw_set_transform(at, 0.0, Vector2.ONE * jump * scaled)
	on.draw_string_outline(face, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 9 if Settings.get_value("high_contrast") else 6, Color(INK, 0.8 * (1.0 - going)))
	on.draw_string(face, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(tint, 1.0 - going))
	on.draw_set_transform(Vector2.ZERO)


## An empty gun says so by the reticle, with the key that fills it.
func _draw_empty(spare: bool) -> void:
	if not spare:
		Glass.write(self, Vector2(0, EMPTY_AT), "No ammo", 19, Glass.RED, 0.5)
		return
	_draw_key("Reload")


func _draw_key(words: String) -> void:
	var key := _reload_key()
	var wide := Glass.key_wide(key) + 8.0 + Glass.wide(words, 19)
	Glass.key(self, Vector2(-wide * 0.5, EMPTY_AT - 6.0), key)
	Glass.write(self, Vector2(wide * 0.5, EMPTY_AT), words, 19, Glass.INK, 1.0)


## A jam at once. That it is dirty is said in the quiet after a fight, and not for long.
func _trouble() -> String:
	var what: String = _player.gun_trouble() if _player.has_method("gun_trouble") else ""
	if what == "dirty" and (_player._since_shot < DIRTY_FROM or _player._since_shot > DIRTY_TO):
		return ""
	return what


## A gun with two tubes offers the other one each time it is aimed, and not for long.
func _tubes() -> bool:
	return (Weapons.has_slugs(String(_player.weapon)) or _told <= TELLS and _has_choice()) and _aimed > 0.0 and _aimed < TUBES_FOR and _player._mag() > 0


## Whether there is something else in the pack for the gun in hand, see ammo_types.gd.
func _has_choice() -> bool:
	return _player.has_method("round_choices") and _player.round_choices(String(_player.weapon)).size() > 1


func _next_kind() -> String:
	var choices: Array[String] = _player.round_choices(String(_player.weapon))
	return choices[(choices.find(_player.next_round(String(_player.weapon))) + 1) % choices.size()]


## Few rounds left, with more to put in.
func _low() -> bool:
	var gun := String(_player.weapon)
	var rounds: Variant = _player.get("_ammo")
	if gun == "" or gun == "chainsaw" or rounds is not Dictionary or not rounds.has(gun) or _player.dying:
		return false
	var whole: int = _player.mag_capacity(gun) if _player.has_method("mag_capacity") else 0
	return whole >= 5 and int(rounds[gun]["mag"]) <= ceili(whole * LOW_ROUNDS) and (_player.spare_rounds(gun) if _player.has_method("spare_rounds") else int(rounds[gun]["reserve"])) > 0


static func _reload_key() -> String:
	if Controller.in_hand():
		return Settings.pad_binding_label("reload", Settings.values)
	return Settings.binding_label("reload", Settings.values)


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

