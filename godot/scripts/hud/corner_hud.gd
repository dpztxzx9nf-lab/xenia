extends Control
## Everything about the player themselves, in the bottom right corner. From the foot up: health and
## armor, each with its sign, then the weapon in hand and its rounds. Over them, for a moment after
## a key was pressed, what the number keys hold, each always in its own place, and one line that
## says what was chosen. It is only there while it matters, in a fight, when hurt, or for a moment
## after something changed, and there are no plates behind it.
##
## Nothing here jumps: what changes glides to its new place, see _glide().

const Glass := preload("res://scripts/hud/glass.gd")
const Bag := preload("res://scripts/hud/tactical_bag.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")

const EDGE := Vector2(42, 36)  # Clear of the corner of the screen.
const WIDE := 276.0
const SIGN := 30.0  # Left of each bar, for the heart and the shield.
const GUN := Vector2(168, 56)
const HEALTH_Y := -7.0  # The middle of its bar, from the foot of the corner.
const ARMOR_LIFT := 19.0  # How much higher everything stands while there is armor.
const GUN_Y := -30.0  # The foot of the rounds without it.
const KEYS_Y := -84.0  # The foot of the slots without it.
const KEYS_TALL := 52.0
const CELLS: Array[float] = [48.0, 48.0, 48.0, 44.0, 44.0, 44.0]
const STAY := 6.0  # Seconds after the last thing that mattered.
const START := 9.0
const KEYS_STAY := 3.0  # Seconds the slots stay after something about them changed.
const LOW_HEALTH := 0.4
const LOW_ROUNDS := 0.25
const DRAIN_WAIT := 0.35  # Seconds before what was lost drains after the bar.
const SHAPES := {"medkit": "medkit", "armor": "armor", "repair_kit": "kit"}  # These read better as a sign.
## How far up the corner reaches at most at the normal size, without the line of words.
const TALL := 160.0

var player: Node
var world: Node
var bag: Bag

var fade := 0.0
var need := START  # Seconds it still stays.
var _body := Control.new()  # All but the breath. It fades and slides as one.
var _pictures := Control.new()  # With the shader that turns pictures into shapes.
var _breath := Control.new()
var _seen := ""
var _held := ""
var _slots_seen := ""
var _health := -1.0
var _armor := -1.0
var _drawn := ""
var _view: Array[Dictionary] = []
var _pad := false

# What is on the screen now, on its way to what it should be.
var _moving := false
var _life := 1.0
var _lost := 0.0  # What was just lost, draining after the bar.
var _drain := 0.0
var _plates := 0.0
var _lift := 0.0
var _few := 0.0  # How red the rounds are.
var _swap := 1.0  # The new weapon coming in.
var _keys := 0.0  # The row of slots.
var _keys_need := KEYS_STAY
var _mark := 0.0  # Where the light on the chosen slot is, by slot.
var _words := 0.0  # The line that says what was chosen.
var _quiet := false  # A throwable has something newer to say there.
var _chosen := -1
var _offer := 0.0
var _tired := 0.0


func setup(host: Node, body: Node, pack: Bag) -> void:
	world = host
	player = body
	bag = pack
	name = "Corner"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_RIGHT)
	for part: Control in [_breath, _body, _pictures]:
		part.mouse_filter = MOUSE_FILTER_IGNORE
	_pictures.material = Glass.silhouette()
	_pictures.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_breath.draw.connect(_draw_breath)
	_body.draw.connect(_draw_body)
	_pictures.draw.connect(_draw_pictures)
	add_child(_breath)
	add_child(_body)
	_body.add_child(_pictures)
	if player.has_signal("hurt"):
		player.hurt.connect(func(_amount: float, _stopped: bool) -> void: wake())


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad = false


func wake(seconds := STAY) -> void:
	need = maxf(need, seconds)


## The slots too, after one of their keys.
func wake_keys() -> void:
	_quiet = false
	_show_keys()


func _show_keys() -> void:
	wake()
	_keys_need = KEYS_STAY


## Something else is told in the place of the words, until the next thing is chosen.
func hush() -> void:
	_quiet = true


## Whether the line over the slots is taken.
func says() -> bool:
	return not _quiet and bag.active != 4 and _full(bag.active) and (_keys_need > 0.0 or bag.active > 2)


## What the slots hold now. Called when that may have changed.
func show_slots(view: Array[Dictionary]) -> void:
	_view = view
	# Rounds fired are no news for the slots, but a medkit found is.
	var holds := str(bag.active)
	for i in view.size():
		holds += " %s%s%s" % [view[i].get("id", ""), view[i].get("kind", ""), view[i].get("ammo", "") if i > 2 else ""]
	if holds != _slots_seen:
		if _slots_seen != "":
			_show_keys()
		_slots_seen = holds


## Whether something is on its way, and so has to be drawn in every frame.
func moving() -> bool:
	return _moving


## How high what stands on top of the corner has to be, at the normal size.
func reach() -> float:
	return -_keys_foot() + (KEYS_TALL + 4.0) * _ease(_keys) + 24.0 * _ease(_words) if fade > 0.0 else 0.0


## `shut` is while something else has the corner.
func tick(delta: float, shut := false) -> void:
	if player == null:
		return
	_moving = false
	var most := maxf(float(player.get("max_health")), 1.0)
	var health := clampf(float(player.get("health")) / most, 0.0, 1.0)
	var armor := clampf(float(player.get("armor")) / 100.0, 0.0, 1.0)
	var gun := String(player.get("weapon"))
	var hands := "%s %s %d" % [gun, (player.ammo_text() + str(player.get("slugs")) + (player.loaded_round() if player.has_method("loaded_round") else "")) if player.has_method("ammo_text") else "", bag.active]
	if hands != _seen or absf(health - _health) > 0.004 or absf(armor - _armor) > 0.004:
		if _seen != "":
			wake()
		if health < _health - 0.004:
			_drain = DRAIN_WAIT
		_seen = hands
		_health = health
		_armor = armor
	if gun != _held or bag.active != _chosen:
		_quiet = false
		_chosen = bag.active
	if gun != _held:
		_held = gun
		_swap = 0.0
	var aims: bool = player.has_method("is_aiming") and player.is_aiming() and gun != ""
	need = maxf(0.0, need - delta)
	_keys_need = maxf(0.0, _keys_need - delta)
	_drain = maxf(0.0, _drain - delta)
	var wanted: bool = not shut and (need > 0.0 or aims or health < 0.6 or player.get("in_match") == true or player.get("_reloading") == true or Settings.get_value("hud_always"))
	var fresh := fade <= 0.0  # Nobody sees it, so it is all in its place at once.
	fade = _step(fade, 1.0 if wanted else 0.0, delta * (7.0 if wanted else (12.0 if shut else 2.5)))
	var stamina := _stamina()
	var puffed := stamina < 0.995 and not shut
	_tired = _step(_tired, 1.0 if puffed else 0.0, delta * (6.0 if puffed else (12.0 if shut else 2.0)))
	visible = fade > 0.0 or _tired > 0.0
	if not visible:
		_moving = false
		return
	var rounds := _rounds()
	var pace := 1000.0 if fresh else delta
	_life = _glide(_life, health, 16.0, pace)
	if _drain <= 0.0 or fresh:
		_lost = _step(_lost, health, pace * 0.6)
	_lost = maxf(_lost, _life)
	_plates = _glide(_plates, armor, 16.0, pace)
	_lift = _step(_lift, 1.0 if armor > 0.0 else 0.0, pace * 5.0)
	_few = _step(_few, 1.0 if not rounds.is_empty() and rounds[2] else 0.0, pace * 6.0)
	_swap = _step(_swap, 1.0, pace * 6.0)
	# What is chosen but not in the hands stays marked for as long.
	_keys = _step(_keys, 1.0 if _keys_need > 0.0 or bag.active > 2 and _full(bag.active) else 0.0, pace * (7.0 if _keys_need > 0.0 else 4.0))
	_mark = _glide(_mark, bag.active, 22.0, 1000.0 if _keys <= 0.0 else pace)
	_words = _step(_words, 1.0 if says() else 0.0, pace * 7.0)
	_offer = _step(_offer, 1.0 if offers_heal() else 0.0, pace * 6.0)

	_body.modulate.a = _ease(fade)
	_body.position.y = (1.0 - _ease(fade)) * 10.0
	_body.visible = fade > 0.0
	_breath.modulate.a = _tired
	var state := "%s %.3f %.3f %.3f %.2f %.2f %.2f %.2f %.3f %.2f %.2f %s %s" % [hands, _life, _plates, _lost, _lift, _few, _swap, _keys, _mark, _offer, _words, _view, _pad]
	if state != _drawn:
		_drawn = state
		_body.queue_redraw()
		_pictures.queue_redraw()
	if _tired > 0.0:
		_breath.queue_redraw()


func _step(from: float, to: float, by: float) -> float:
	if from != to:
		_moving = true
	return move_toward(from, to, by)


## Fast at first and then ever slower, at the same pace whatever the frame rate.
func _glide(from: float, to: float, rate: float, delta: float) -> float:
	if absf(from - to) < 0.002:
		return to
	_moving = true
	return lerpf(from, to, 1.0 - exp(-rate * delta))


static func _ease(share: float) -> float:
	return 1.0 - pow(1.0 - share, 3.0)


func fit() -> void:
	scale = Vector2.ONE * Prefs.hud_scale()
	offset_left = -EDGE.x
	offset_top = -EDGE.y
	offset_right = -EDGE.x
	offset_bottom = -EDGE.y
	_drawn = ""


func _stamina() -> float:
	var brawl: Variant = player.get("brawl")
	if brawl == null:
		return 1.0
	var pool: float = brawl.max_stamina() if brawl.has_method("max_stamina") else 100.0
	return clampf(float(brawl.stamina) / maxf(pool, 1.0), 0.0, 1.0)


## [in the magazine, spare, low], or empty for what has no rounds.
func _rounds() -> Array:
	var gun := String(player.get("weapon"))
	var said := bag.ammo_of(gun)
	if said == "":
		return []
	var parts := said.split("/")
	var left := int(parts[0])
	var whole: int = player.mag_capacity(gun) if player.has_method("mag_capacity") else int(Weapons.spec(gun).get("mag", 1))
	return [str(left) + ("%" if gun == "flamethrower" else ""), parts[1].strip_edges() if parts.size() > 1 else "", left <= (ceili(whole * LOW_ROUNDS) if whole > 1 else 0)]


func _full(slot: int) -> bool:
	return slot < _view.size() and String(_view[slot].get("id", "")) != ""


## Hurt, with something in the pack against it that would help.
func offers_heal() -> bool:
	return _health < LOW_HEALTH and _view.size() > 3 and String(_view[3].get("id", "")) == "medkit" and not player.get("dying")


# Where things are

func _gun_foot() -> float:
	return GUN_Y - ARMOR_LIFT * _ease(_lift)


func _keys_foot() -> float:
	return KEYS_Y - ARMOR_LIFT * _ease(_lift)


## Where the weapon in hand is drawn, clear of its rounds.
func _gun_room() -> Rect2:
	var rounds := _rounds()
	var words := 0.0
	if not rounds.is_empty():
		words = Glass.wide(rounds[0], 50) + (8.0 + Glass.wide(rounds[1], 23) if rounds[1] != "" else 0.0) + 16.0
	return Rect2(-words - GUN.x + (1.0 - _ease(_swap)) * 16.0, _gun_foot() - 46.0, GUN.x, GUN.y)


## The place of a slot. It is the same whatever the others hold. Between two whole numbers it is on its way.
func _cell(slot: float) -> Rect2:
	var low := clampi(floori(slot), 0, CELLS.size() - 1)
	var high := mini(low + 1, CELLS.size() - 1)
	var x := -WIDE
	for i in low:
		x += CELLS[i]
	var along := slot - low
	return Rect2(x + CELLS[low] * along, _keys_foot() - KEYS_TALL + (1.0 - _ease(_keys)) * 8.0, lerpf(CELLS[low], CELLS[high], along), KEYS_TALL)


func _count(slot: int) -> String:
	return String(_view[slot].get("ammo", "")) if slot > 2 and _full(slot) else ""


## Where the picture of a slot goes, beside how many there are.
func _slot_room(slot: int) -> Rect2:
	var cell := _cell(slot)
	if slot < 3:
		return Rect2(cell.position + Vector2(4, 5), Vector2(cell.size.x - 8.0, 26))
	var count := Glass.wide(_count(slot), 13, 700) + 2.0
	return Rect2(cell.position.x + (cell.size.x - 20.0 - count) * 0.5, cell.position.y + 7.0, 20, 22)


func _heal_wide() -> float:
	return Glass.wide("Heal", 19)


# Drawing

func _shape(slot: int) -> Texture2D:
	var id := String(_view[slot].get("kind", "")) if slot < 3 else String(_view[slot]["id"])
	return Glass.icon(SHAPES[id]) if SHAPES.has(id) else Glass.picture(id)


func _put(shown: Texture2D, room: Rect2, alpha := 1.0, align := 0.5) -> void:
	if shown == null or alpha <= 0.0:
		return
	var spot := Glass.fitted(shown, room, align)
	# A soft edge all round, or it is lost against snow and bright walls.
	for off: Vector2 in [Vector2(0, 2), Vector2(1.5, 0.5), Vector2(-1.5, 0.5), Vector2(0, -1)]:
		_pictures.draw_texture_rect(shown, Rect2(spot.position + off, spot.size), false, Color(0, 0, 0, 0.24 * alpha))
	_pictures.draw_texture_rect(shown, spot, false, Color(1, 1, 1, alpha))


func _draw_pictures() -> void:
	if player == null:
		return
	var gun := String(player.get("weapon"))
	if gun != "":
		_put(Glass.picture(gun), _gun_room(), _ease(_swap), 1.0)
	_put(Glass.icon("heart"), Rect2(-WIDE, HEALTH_Y - 10.0, 20, 20))
	_put(Glass.icon("armor"), Rect2(-WIDE, HEALTH_Y - ARMOR_LIFT - 9.0, 20, 18), _ease(_lift))
	if _keys > 0.0:
		for i in _view.size():
			if _full(i):
				_put(_shape(i), _slot_room(i), _ease(_keys) * (1.0 if i == bag.active else 0.8))
	_put(Glass.icon("medkit"), Rect2(-WIDE - 46.0 - _heal_wide(), HEALTH_Y - 13.0, 26, 26), _ease(_offer))


func _draw_body() -> void:
	if player == null:
		return
	_draw_bars()
	_draw_gun()
	if _keys > 0.0:
		_draw_keys(_ease(_keys))


func _draw_bars() -> void:
	var line := Rect2(-WIDE + SIGN, HEALTH_Y - 5.0, WIDE - SIGN, 10.0)
	var hurt := _life < LOW_HEALTH
	Glass.bar(_body, line, _life, Glass.RED if hurt else Glass.INK)
	if _lost > _life + 0.004:
		var from := line.size.x * _life
		_body.draw_rect(Rect2(line.position + Vector2(maxf(from - 2.0, 0.0), 0), Vector2(line.size.x * (_lost - _life), line.size.y)), Color(Glass.RED, 0.6))
	if _lift > 0.0:
		Glass.bar(_body, Rect2(line.position.x, HEALTH_Y - ARMOR_LIFT - 2.5, line.size.x, 5.0), _plates, Glass.BLUE, 1, _ease(_lift))
	if _offer > 0.0:
		var alpha := _ease(_offer)
		var x := -WIDE - 14.0 - _heal_wide()
		Glass.write(_body, Vector2(x, HEALTH_Y + 7.0), "Heal", 19, Color(Glass.INK, alpha))
		if not _pad:
			Glass.key(_body, Vector2(x - 62.0, HEALTH_Y), "4", 15, alpha)


func _draw_gun() -> void:
	var gun := String(player.get("weapon"))
	var alpha := _ease(_swap)
	var shown := Glass.picture(gun) if gun != "" else null
	var tier := bag.rarity_of(gun)
	if shown and (tier > 0 or player.get("collect_weapons") == true):
		# A soft light in the colour of its condition. The line of words says which that is.
		var spot := Glass.fitted(shown, _gun_room(), 1.0)
		Glass.halo(_body, spot.grow_individual(spot.size.x * 0.22, spot.size.y * 0.55, spot.size.x * 0.22, spot.size.y * 0.55), Color(Rarity.color_of(tier), 0.65 * alpha))
	var rounds := _rounds()
	if rounds.is_empty():
		return
	var foot := _gun_foot()
	var spare := 0.0
	if rounds[1] != "":
		spare = Glass.write(_body, Vector2(0, foot), rounds[1], 23, Color(Glass.SOFT, Glass.SOFT.a * alpha), 1.0) + 8.0
	Glass.write(_body, Vector2(-spare, foot), rounds[0], 50, Color(Glass.INK.lerp(Glass.RED, _few), alpha), 1.0)
	if Weapons.has_slugs(gun):
		Glass.write(_body, Vector2(0, foot - 44.0), "Slugs" if player.get("slugs") else "Buckshot", 15, Color(Glass.INK, alpha), 1.0)
	elif player.has_method("loaded_round") and player.loaded_round() != "":
		Glass.write(_body, Vector2(0, foot - 44.0), AmmoTypes.short(player.loaded_round()), 15, Color(Glass.GOLD.lerp(Color.WHITE, 0.45), alpha), 1.0)


func _draw_keys(alpha: float) -> void:
	Glass.fill(_body, _cell(_mark).grow_individual(-1, 0, -1, 0), Color(0, 0, 0, 0.3 * alpha), 12.0)
	Glass.fill(_body, _cell(_mark).grow_individual(-1, 0, -1, 0), Color(1, 1, 1, 0.2 * alpha), 12.0)
	for i in _view.size():
		var cell := _cell(i)
		var lit := i == bag.active
		if _count(i) != "":
			var room := _slot_room(i)
			Glass.write(_body, Vector2(room.end.x + 2.0, room.end.y - 1.0), _count(i), 13, Color(1, 1, 1, alpha), 0.0, 700)
		if not _pad:  # A controller has no numbers.
			Glass.write(_body, Vector2(cell.get_center().x, cell.end.y - 6.0), str(i + 1), 13, Color(1, 1, 1, alpha * (1.0 if lit else (0.72 if _full(i) else 0.3))), 0.5, 700)
	if _words > 0.0:
		_draw_said(alpha * _ease(_words))


## What was chosen, in words, over the row. A throwable has its own card there, see throwables_hud.gd.
func _draw_said(alpha: float) -> void:
	var slot := bag.active
	if slot == 4 or not _full(slot):
		return
	var foot := Vector2(0, _cell(0).position.y - 9.0)
	if slot < 3:
		var gun := String(player.get("weapon"))
		if gun == "":
			return
		if player.get("collect_weapons") == true and not Weapons.is_melee(gun):
			var tier := bag.rarity_of(gun)
			foot.x -= Glass.write(_body, foot, Glass.calm(Rarity.tier_name(tier)), 16, Color(Rarity.word_of(tier), alpha), 1.0) + 8.0
		Glass.write(_body, foot, Glass.title(gun), 18, Color(Glass.INK, alpha), 1.0)
		return
	if not _pad:
		var does := "[%d] Use" % (slot + 1)
		var across := Glass.line(null, Vector2.ZERO, does, 15, Color.WHITE, 500)
		Glass.line(_body, foot - Vector2(across, 0), does, 15, Color(Glass.INK, alpha), 500, true)
		foot.x -= across + 12.0
	Glass.write(_body, foot, Glass.calm(String(_view[slot].get("label", ""))), 18, Color(Glass.INK, alpha), 1.0)


func _draw_breath() -> void:
	if player == null or _tired <= 0.0:
		return
	var share := _stamina()
	Glass.bar(_breath, Rect2(-WIDE + SIGN, HEALTH_Y + 10.0, WIDE - SIGN, 3.0), share, Glass.GOLD if share > 0.28 else Glass.RED)
