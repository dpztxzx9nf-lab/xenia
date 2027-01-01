extends Control
## Everything about the player themselves, in the bottom right corner: the gun in hand and its
## rounds, armor, health, and what the number keys hold. It is only there while it matters, in a
## fight, when hurt, or for a moment after something changed, and there are no plates behind it.

const Glass := preload("res://scripts/hud/glass.gd")
const Bag := preload("res://scripts/hud/tactical_bag.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")

const EDGE := Vector2(42, 36)  # Clear of the corner of the screen.
const WIDE := 276.0
const GUN := Vector2(176, 62)
const HEALTH_Y := -62.0  # Where the parts sit, from the foot of the corner. The slots are below.
const ROW_Y := -18.0
const STAY := 6.0  # Seconds after the last thing that mattered.
const START := 9.0
const LOW_HEALTH := 0.4
const LOW_ROUNDS := 0.25
const SHAPES := {"medkit": "medkit", "armor": "armor", "repair_kit": "kit"}  # These read better as a sign.
## How far up the corner reaches at the normal size, for whatever stands on top of it.
const TALL := 196.0

var player: Node
var world: Node
var bag: Bag

var fade := 0.0
var need := START  # Seconds it still stays.
var _pictures := Control.new()  # Under the words, with the shader that turns pictures into shapes.
var _seen := ""
var _health := -1.0
var _armor := -1.0
var _lost := 0.0  # What was just lost, draining after the bar.
var _tired := 0.0
var _drawn := ""
var _view: Array[Dictionary] = []
var _pad := false


func setup(host: Node, body: Node, pack: Bag) -> void:
	world = host
	player = body
	bag = pack
	name = "Corner"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_BOTTOM_RIGHT)
	_pictures.mouse_filter = MOUSE_FILTER_IGNORE
	_pictures.material = Glass.silhouette()
	_pictures.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_pictures.draw.connect(_draw_pictures)
	add_child(_pictures)
	if player.has_signal("hurt"):
		player.hurt.connect(func(_amount: float, _stopped: bool) -> void: wake())


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad = false


func wake(seconds := STAY) -> void:
	need = maxf(need, seconds)


## What the slots hold now. Called when that may have changed.
func show_slots(view: Array[Dictionary]) -> void:
	_view = view


func tick(delta: float) -> void:
	if player == null:
		return
	var most := maxf(float(player.get("max_health")), 1.0)
	var health := clampf(float(player.get("health")) / most, 0.0, 1.0)
	var armor := clampf(float(player.get("armor")) / 100.0, 0.0, 1.0)
	_lost = maxf(health, move_toward(_lost, health, delta * 0.5))
	var stamina := _stamina()
	_tired = move_toward(_tired, 1.0 if stamina < 0.995 else 0.0, delta * (6.0 if stamina < 0.995 else 2.0))
	var hands := "%s %s %d" % [player.get("weapon"), (player.ammo_text() + str(player.get("slugs"))) if player.has_method("ammo_text") else "", bag.active]
	if hands != _seen or absf(health - _health) > 0.004 or absf(armor - _armor) > 0.004:
		if _seen != "":
			wake()
		_seen = hands
		_health = health
		_armor = armor
	var aims: bool = player.has_method("is_aiming") and player.is_aiming() and String(player.get("weapon")) != ""
	need = maxf(0.0, need - delta)
	var wanted: bool = need > 0.0 or aims or health < 0.6 or player.get("in_match") == true or player.get("_reloading") == true or Settings.get_value("hud_always")
	fade = move_toward(fade, 1.0 if wanted else 0.0, delta * (9.0 if wanted else 2.2))
	visible = fade > 0.0 or _tired > 0.0
	if not visible:
		return
	var state := "%.2f %s %.3f %.3f %.3f %.2f %.3f %s %s %d" % [fade, hands, health, armor, _lost, _tired, stamina, _view, _pad, get_viewport_rect().size.x]
	if state != _drawn:
		_drawn = state
		queue_redraw()
		_pictures.queue_redraw()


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


## The other slots that hold something, from the right: [number, picture id, count, right edge, width].
func _others() -> Array[Array]:
	var row: Array[Array] = []
	var x := 0.0
	for i in range(_view.size() - 1, -1, -1):
		var slot := _view[i]
		if i == bag.active and i < 3 or String(slot.get("id", "")) == "":
			continue
		var id := String(slot.get("kind", "")) if slot["id"] == "weapon" else String(slot["id"])
		var count := String(slot.get("ammo", "")).trim_prefix("×") if slot["id"] != "weapon" else ""
		var across := 52.0 if i < 3 else 28.0
		var beside := Glass.wide(count, 16, 700) + 3.0 if count != "" else 0.0
		row.append([i, id, count, x - beside, across])
		x -= across + beside + 17.0
	return row


func _shape(id: String) -> Texture2D:
	return Glass.icon(SHAPES[id]) if SHAPES.has(id) else Glass.picture(id)


func _put(shown: Texture2D, room: Rect2, tint: Color, align := 0.5) -> void:
	if shown == null:
		return
	var spot := Glass.fitted(shown, room, align)
	# A soft edge all round, or it is lost against snow and bright walls.
	for off: Vector2 in [Vector2(0, 2), Vector2(1.5, 0.5), Vector2(-1.5, 0.5), Vector2(0, -1)]:
		_pictures.draw_texture_rect(shown, Rect2(spot.position + off, spot.size), false, Color(0, 0, 0, 0.24 * tint.a))
	_pictures.draw_texture_rect(shown, spot, false, tint)


## Where the gun in hand is drawn, clear of its rounds.
func _gun_room() -> Rect2:
	var rounds := _rounds()
	var words := 0.0
	if not rounds.is_empty():
		words = Glass.wide(rounds[0], 50) + (8.0 + Glass.wide(rounds[1], 23) if rounds[1] != "" else 0.0) + 16.0
	return Rect2(-words - GUN.x, HEALTH_Y - 88.0, GUN.x, GUN.y)


## A soft light in the colour of its condition behind each weapon.
func _draw_rarity() -> void:
	var gun := String(player.get("weapon"))
	if gun != "":
		_light_behind(gun, _gun_room(), 1.0, 0.85)
	for slot in _others():
		if slot[0] < 3:
			_light_behind(slot[1], Rect2(slot[3] - slot[4], ROW_Y - 32.0, slot[4], 30.0), 0.5, 0.7)


func _light_behind(kind: String, room: Rect2, align: float, strength: float) -> void:
	var tier := bag.rarity_of(kind)
	var shown := Glass.picture(kind)
	if shown == null or tier <= 0 and player.get("collect_weapons") != true:
		return
	if tier <= 0:
		strength *= 0.6
	var spot := Glass.fitted(shown, room, align)
	Glass.halo(self, spot.grow_individual(spot.size.x * 0.22, spot.size.y * 0.55, spot.size.x * 0.22, spot.size.y * 0.55), Color(Rarity.color_of(tier), strength * fade))


func _draw_pictures() -> void:
	if fade <= 0.0 or player == null:
		return
	var gun := String(player.get("weapon"))
	if gun != "":
		_put(Glass.picture(gun), _gun_room(), Color(1, 1, 1, fade), 1.0)
	for slot in _others():
		_put(_shape(slot[1]), Rect2(slot[3] - slot[4], ROW_Y - 32.0, slot[4], 30.0), Color(1, 1, 1, (1.0 if slot[0] == bag.active else 0.86) * fade))
	if offers_heal():
		_put(Glass.icon("medkit"), Rect2(-WIDE - 49.0 - _heal_wide(), HEALTH_Y - 18.0, 26, 26), Color(1, 1, 1, fade))


func _heal_wide() -> float:
	return Glass.wide("Heal", 19)


## Hurt, with something in the pack against it that would help.
func offers_heal() -> bool:
	return _health < LOW_HEALTH and _view.size() > 3 and String(_view[3].get("id", "")) == "medkit" and not player.get("dying")


func _draw() -> void:
	if player == null:
		return
	if _tired > 0.0:
		var share := _stamina()
		Glass.bar(self, Rect2(-WIDE, HEALTH_Y + 8.0, WIDE, 3.0), share, Glass.GOLD if share > 0.28 else Glass.RED, 1, _tired)
	if fade <= 0.0:
		return
	_draw_rarity()
	var rounds := _rounds()
	if not rounds.is_empty():
		var spare := 0.0
		if rounds[1] != "":
			spare = Glass.write(self, Vector2(0, HEALTH_Y - 40.0), rounds[1], 23, Color(Glass.SOFT, Glass.SOFT.a * fade), 1.0) + 8.0
		var low: bool = rounds[2]
		Glass.write(self, Vector2(-spare, HEALTH_Y - 40.0), rounds[0], 50, Color(Glass.RED if low else Glass.INK, fade), 1.0)
		if Weapons.has_slugs(String(player.get("weapon"))):
			Glass.write(self, Vector2(0, HEALTH_Y - 82.0), "Slugs" if player.get("slugs") else "Buckshot", 15, Color(Glass.SOFT, Glass.SOFT.a * fade), 1.0)
	if _armor > 0.0:
		Glass.bar(self, Rect2(-WIDE, HEALTH_Y - 17.0, WIDE, 4.0), _armor, Glass.BLUE, 2, fade)
	var hurt := _health < LOW_HEALTH
	var line := Rect2(-WIDE, HEALTH_Y - 9.0, WIDE, 10.0)
	if _lost > _health + 0.004:
		Glass.bar(self, line, _lost, Color(Glass.RED, 0.55), 3, fade)
	Glass.bar(self, line, _health, Glass.RED if hurt else Glass.INK, 3, fade)
	if offers_heal():
		var x := -WIDE - 16.0 - _heal_wide()
		Glass.write(self, Vector2(x, HEALTH_Y + 1.0), "Heal", 19, Color(Glass.INK, fade))
		Glass.key(self, Vector2(x - 68.0, HEALTH_Y - 5.0), "4", 15, fade)
	for slot in _others():
		var lit: bool = slot[0] == bag.active
		if slot[2] != "":
			Glass.write(self, Vector2(slot[3] + 3.0, ROW_Y - 3.0), slot[2], 16, Color(1, 1, 1, fade), 0.0, 700)
		Glass.write(self, Vector2(slot[3] - slot[4] * 0.5, ROW_Y + 18.0), str(int(slot[0]) + 1), 14, Color(Glass.GOLD if lit else Glass.SOFT, (1.0 if lit else Glass.SOFT.a) * fade), 0.5, 700)
