extends Node3D
## Hunger and thirst, food buffs, bleeding, field bandages, hard-fall recovery and weather chill for
## the open world.
##
## [F] eats or drinks what is needed most, or cooks what is carried at a lit campfire.
## That is only while the hint says so. Otherwise a tap on [F] is for the flashlight, as ever.
## Hold [F] to pick something else instead. [H] wraps a Field Bandage when bleeding, or when no medkit
## is in the pack. A medkit still uses [H] while the player is not bleeding.

const Catalog := preload("res://scripts/survival/food_catalog.gd")
const Satchel := preload("res://scripts/survival/food_satchel.gd")
const Hud := preload("res://scripts/survival/survival_hud.gd")
const Sounds := preload("res://scripts/survival/survival_sounds.gd")
const Save := preload("res://scripts/survival/survival_save.gd")
const Needs := preload("res://scripts/survival/needs.gd")
const REGROWS := 1500  # Seconds until a patch in the world has more for the same player.
const HINT_FOR := 6.0  # Seconds that the line about food stays when nothing is needed.

const EAT_KEY := KEY_F
const WRAP_KEY := KEY_H
const HOLD := 0.38
const WRAP_TIME := 2.5
const WRAP_HEAL := 28.0
const BLEED_FROM := 16.0
const BLEED_TICK := 1.6
const HARD_FALL := 11.0
const FALL_SLOW := 3.4
const FALL_SCALE := 0.62
const CHILL_GAIN := 0.045
const CHILL_WARM := 0.22
const COOK_REACH := 3.4
const SAVE_EVERY := 15.0
const BASE_MAX := 100.0

var world: Node
var player: CharacterBody3D
var zone: Node3D
var satchel := Satchel.new()
var hud: Hud
var needs := Needs.new()
## Seconds left of each food buff.
var buffs: Dictionary[String, float] = {}
var bleeding := false
var chill := 0.0
var wrap_left := 0.0
var fall_left := 0.0
var burst_left := 0.0
var burst_rate := 0.0
## Checks can pin weather, shelter and indoor warmth without a live world.
var forced_rain := -1.0
var forced_storm := -1.0
var forced_night := -1
var _warm_until := 0
var _warm_seen := false
var forced_shelter := -1
var forced_campfire := -1
var forced_powered := -1
var listen_keys := true

var _hold := 0.0
var _held := false
var _cycled := false
var _save_wait := SAVE_EVERY
var _hint_left := 0.0
var _picked: Dictionary = {}  # Where they have picked -> when, in seconds of the real clock.
var _stew_on := false
var _voice: AudioStreamPlayer
var _climate: WorldWeather
var _atmosphere: Node


func setup(host: Node, who: CharacterBody3D, live_zone: Node3D = null) -> void:
	world = host
	player = who
	zone = live_zone
	name = "SurvivalKit"
	if player:
		player.survival = self


func _ready() -> void:
	for id in Catalog.IDS:
		buffs[id] = 0.0
	hud = Hud.new()
	hud.setup(self)
	add_child(hud)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"Effects"
	add_child(_voice)
	restore()
	_bind_world()


func _exit_tree() -> void:
	save()
	_clear_stew()


func _bind_world() -> void:
	if zone and zone.get("atmosphere"):
		_atmosphere = zone.atmosphere
		_climate = zone.atmosphere.climate


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if player == null:
		return
	if player.dying:
		_drop_combat_states()
		return
	if player.health <= 0.0:
		return  # Until the server says that this was the end, or how much is left.
	if _paused():
		cancel_wrap()
		_apply_body()
		return
	if satchel.larder == null and world:
		satchel.larder = world.get_node_or_null(^"Wildlife")
	if satchel.creel == null and world and world.get("fishing"):
		satchel.creel = world.fishing.creel
	needs.tick(delta, _running())
	_hint_left = maxf(_hint_left - delta, 0.0)
	_tick_buffs(delta)
	_tick_bleed(delta)
	_tick_wrap(delta)
	_tick_fall(delta)
	_tick_burst(delta)
	_tick_chill(delta)
	_apply_body()
	_save_wait -= delta
	if _save_wait <= 0.0:
		save()


func _unhandled_input(event: InputEvent) -> void:
	if not listen_keys or player == null or not _hands_free():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == WRAP_KEY and wants_wrap_key():
			start_wrap()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == EAT_KEY and takes_key():
			_held = true
			_hold = 0.0
			_cycled = false
	elif event is InputEventKey and not event.pressed and event.physical_keycode == EAT_KEY and _held:
		_held = false
		if _cycled:
			return
		if hint_words().begins_with("[F]"):
			use_field()
		elif world and is_instance_valid(world.get("field_kit")) and world.field_kit.can_use():
			world.field_kit.toggle()


## Whether [F] waits here for a tap or a hold, before the flashlight gets it.
func takes_key() -> bool:
	return listen_keys and player != null and _hands_free() and (next_meal() != "" or _near_campfire() and _can_cook_any())


func _process(delta: float) -> void:
	if _held and listen_keys:
		_hold += delta
		if _hold >= HOLD:
			_hold = -0.25
			satchel.choose_next()
			_hint_left = HINT_FOR
			_cycled = true
			_play(Sounds.wrap())


func _hands_free() -> bool:
	return not (Boot.map_open or player.dying or player.in_match or player.chat_controls_locked or player.match_controls_locked or player.overlay_locked)


## In a match nothing eaten, bled or wrapped counts for or against anybody. It all goes on afterwards.
func _paused() -> bool:
	return player != null and player.get("in_match") == true


# Asking the body

func move_scale(sprinting: bool) -> float:
	var scale := 1.0
	if _paused():
		return scale
	if fall_left > 0.0 and sprinting:
		scale *= FALL_SCALE
	if buffs["fresh_berries"] > 0.0 or buffs["greenhouse_greens"] > 0.0:
		scale *= float(Catalog.FOOD["fresh_berries"]["move_pep"])
	if wrap_left > 0.0:
		scale *= 0.55
	if sprinting:
		scale *= lerpf(Needs.WEAK_RUN, 1.0, needs.strength())
	return scale


func sprint_drain() -> float:
	return float(Catalog.FOOD["spiced_jerky"]["sprint_drain"]) if buffs["spiced_jerky"] > 0.0 and not _paused() else 1.0


func tac_recover() -> float:
	return float(Catalog.FOOD["spiced_jerky"]["tac_recover"]) if buffs["spiced_jerky"] > 0.0 and not _paused() else 1.0


func stamina_regen() -> float:
	var scale := 1.0
	if _paused():
		return scale
	if buffs["hearty_stew"] > 0.0:
		scale *= float(Catalog.FOOD["hearty_stew"]["stamina_regen"])
	if chill > 0.25:
		scale *= lerpf(1.0, 0.62, chill)
	return scale * lerpf(Needs.WEAK_BREATH, 1.0, needs.strength())


func aim_sway() -> float:
	if _paused():
		return 1.0
	var sway := 1.0 + chill * 0.55
	if buffs["herbal_tea"] > 0.0:
		sway *= float(Catalog.FOOD["herbal_tea"]["aim_sway"])
	return sway


func badge_rows() -> Array:
	var rows: Array = []
	for id in Catalog.IDS:
		if buffs[id] > 0.0:
			rows.append({"label": Catalog.label(id).to_upper(), "left": buffs[id], "tint": Catalog.tint(id)})
	return rows


## Hunger and thirst, only once they are low.
func need_rows() -> Array:
	var rows: Array = []
	if _paused():
		return rows
	for need: Array in [[needs.water, "Thirsty", "Parched", Color("8CCBEA")], [needs.food, "Hungry", "Starving", Color("E9B46A")]]:
		if need[0] < Needs.LOW:
			rows.append({"label": need[2] if need[0] <= 0.0 else need[1], "left": 0.0, "tint": need[3], "need": true})
	return rows


func hint_words() -> String:
	if _paused():
		return ""
	if wrap_left > 0.0:
		return "Wrapping  ·  sprint or fire to cancel"
	if bleeding and satchel.bandages > 0:
		return "[H] Field Bandage    %d left" % satchel.bandages
	if _near_campfire() and _can_cook_any():
		return "[F] Cook %s    hold to pick a meal" % Catalog.label(next_dish())
	var next := next_meal()
	if next != "" and (_hint_left > 0.0 or needs.strength() < 1.0):
		return "[F] %s %s  x%d    hold for the next" % ["Drink" if Catalog.is_drink(next) else "Eat", Catalog.label(next), satchel.count(next)]
	if satchel.bandages > 0:
		return "[H] Field Bandage  x%d" % satchel.bandages
	return ""


func wants_wrap_key() -> bool:
	if wrap_left > 0.0 or satchel.bandages < 1:
		return false
	if bleeding or fall_left > 0.0:
		return true
	return _medkits() < 1


# Hits, landings and combat

func on_hurt(amount: float) -> void:
	if amount >= BLEED_FROM and player and player.health > 0.0:
		bleeding = true
	if wrap_left > 0.0:
		cancel_wrap()


func on_land(approach: float) -> void:
	if player and player.ride_safe_land or _paused():
		return
	if approach >= HARD_FALL:
		fall_left = FALL_SLOW


func on_sprint_or_fire() -> void:
	if wrap_left > 0.0:
		cancel_wrap()


func on_death() -> void:
	_drop_combat_states()
	bleeding = false
	wrap_left = 0.0
	fall_left = 0.0


# Food

func grant(id: String, n: int = 1) -> void:
	satchel.add(id, n)
	_hint_left = HINT_FOR


func grant_bandage(n: int = 1) -> int:
	return satchel.add_bandages(n)


func eat(id: String) -> bool:
	if not Catalog.is_food(id) or not satchel.take(id):
		_play(Sounds.deny())
		return false
	_apply_food(id)
	if player and player.has_method("act"):
		player.act("consume")
	_play(Sounds.drink() if Catalog.is_drink(id) else Sounds.eat())
	save()
	return true


## For the gadget wheel, which has no hint to show first: [what it would do, whether it can].
func wheel_state() -> Array:
	if _near_campfire() and _can_cook_any():
		return ["Let go to cook %s" % Catalog.label(next_dish()), _hands_free()]
	var next := next_meal()
	if next == "":
		return ["Nothing to eat or drink", false]
	return ["Let go to %s %s" % ["drink" if Catalog.is_drink(next) else "eat", Catalog.label(next)], _hands_free()]


func eat_chosen() -> bool:
	var next := next_meal()
	if next == "":
		_play(Sounds.deny())
		return false
	return eat(next)


## What [F] is for now.
func next_meal() -> String:
	return satchel.suggest(Needs.FULL - needs.food, Needs.FULL - needs.water)


## A long drink at a well, a barrel or a river, and the canteen filled. Says whether it did anything.
func drink_here() -> bool:
	if not could_drink():
		return false
	needs.add(0.0, Needs.FULL)
	satchel.add("canteen", Catalog.most("canteen"))
	if player and player.has_method("act"):
		player.act("consume")
	_play(Sounds.drink())
	save()
	return true


## How many drinks it takes until neither the player nor the canteen wants more.
func drinks_wanted() -> int:
	return ceili((Needs.FULL - needs.water) / Catalog.DRINK) + Catalog.most("canteen") - satchel.count("canteen")


## So many drinks out of a barrel: for the thirst first, and the rest into the canteen.
func drink(count: int) -> void:
	if count <= 0:
		return
	var now := mini(count, ceili((Needs.FULL - needs.water) / Catalog.DRINK))
	needs.add(0.0, now * Catalog.DRINK)
	satchel.add("canteen", count - now)
	if player and player.has_method("act"):
		player.act("consume")
	_play(Sounds.drink())
	save()


## Water on a bed.
func pour() -> void:
	_play(Sounds.drink())
	save()


func may_pick(where: String) -> bool:
	return Time.get_unix_time_from_system() - float(_picked.get(where, 0.0)) > REGROWS


func picked(where: String) -> void:
	for old: String in _picked.keys():
		if may_pick(old):
			_picked.erase(old)
	_picked[where] = int(Time.get_unix_time_from_system())
	save()


func could_drink() -> bool:
	return needs.water < Needs.FULL - 2.0 or satchel.count("canteen") < Catalog.most("canteen")


## What a dog would be given: raw meat first, then raw fish, then what is worth least to a person, or "".
func dog_food() -> String:
	if satchel.count(Catalog.RAW) > 0:
		return Catalog.RAW
	if satchel.count(Catalog.FISH) > 0:
		return Catalog.FISH
	var least := ""
	for id in satchel.have():
		if not Catalog.is_drink(id) and (least == "" or Catalog.fills(id).x < Catalog.fills(least).x):
			least = id
	return least


## Take that out of the pack. It says how far it fills the dog, or 0 with nothing to give.
func give_food() -> float:
	var id := dog_food()
	if id == "" or not satchel.take(id):
		return 0.0
	save()
	if id == Catalog.FISH:
		return Catalog.FISH_FEEDS
	return Catalog.RAW_FEEDS if id == Catalog.RAW else Catalog.fills(id).x


## What was given comes back, because it could not be used.
func give_back(id: String) -> void:
	if id == Catalog.RAW or id == Catalog.MEAT:
		if is_instance_valid(satchel.larder):
			satchel.larder.set(id, int(satchel.larder.get(id)) + 1)
			satchel.larder.save()
	elif id == Catalog.FISH:
		if satchel.creel:
			satchel.creel.fillets += 1
			satchel.creel.save()
	else:
		satchel.add(id, 1)


## A drink for a dog out of the canteen, or out of a bottle.
func give_water() -> float:
	for id: String in ["canteen", "bottled_water"]:
		if satchel.take(id):
			save()
			return Catalog.fills(id).y
	return 0.0


func cook(id: String) -> bool:
	if not Catalog.recipe_ready(id, satchel.stock()):
		_play(Sounds.deny())
		return false
	var parts: Dictionary = Catalog.RECIPES[id]
	for raw: String in parts:
		for i in int(parts[raw]):
			satchel.take(raw)
	satchel.add(id, 1)
	_hint_left = HINT_FOR
	_play(Sounds.cook())
	save()
	return true


func use_field() -> bool:
	if _near_campfire() and _cook_next():
		return true
	return eat_chosen()


func _apply_food(id: String) -> void:
	var plan: Dictionary = Catalog.FOOD[id]
	needs.add(plan["food"], plan["water"])
	if buffs.has(id):
		buffs[id] = Catalog.seconds(id)
	if id == "hearty_stew":
		_raise_stew()
	if plan.has("burst"):
		burst_left = float(plan["burst_seconds"])
		burst_rate = float(plan["burst"]) / burst_left
	if id == "herbal_tea":
		chill = maxf(0.0, chill - 0.55)


func _tick_buffs(delta: float) -> void:
	for id in Catalog.IDS:
		if buffs[id] <= 0.0:
			continue
		buffs[id] = maxf(buffs[id] - delta, 0.0)
		if buffs[id] <= 0.0 and id == "hearty_stew":
			_clear_stew()


func stew_bonus() -> float:
	return float(Catalog.FOOD["hearty_stew"]["max_hp"]) if _stew_on else 0.0


func _raise_stew() -> void:
	if player == null or _stew_on:
		return
	_stew_on = true
	if SkillTrees.live():
		SkillTrees.live().apply_to_player(player)
	else:
		player.max_health = BASE_MAX + float(Catalog.FOOD["hearty_stew"]["max_hp"])
		player.health = minf(player.health + float(Catalog.FOOD["hearty_stew"]["max_hp"]), player.max_health)


func _clear_stew() -> void:
	if player == null or not _stew_on:
		_stew_on = false
		return
	_stew_on = false
	if SkillTrees.live():
		SkillTrees.live().apply_to_player(player)
	else:
		player.max_health = BASE_MAX
		player.health = minf(player.health, player.max_health)


# Bleeding and the wrap

func start_wrap() -> bool:
	if wrap_left > 0.0 or player == null or player.dying or player.in_match:
		return false
	if satchel.bandages < 1:
		_play(Sounds.deny())
		return false
	if not bleeding and fall_left <= 0.0 and player.health >= player.max_health:
		_play(Sounds.deny())
		return false
	wrap_left = WRAP_TIME / maxf(SkillTrees.modifier("heal_mult"), 0.05)
	_play(Sounds.wrap())
	if player and player.has_method("act"):
		player.act("wrap", wrap_left)
	return true


func cancel_wrap() -> void:
	if wrap_left <= 0.0:
		return
	wrap_left = 0.0
	if player and player.get("humanoid") and player.humanoid.get("actions"):
		player.humanoid.actions.cancel("wrap")
	_play(Sounds.deny())


func _tick_bleed(delta: float) -> void:
	if not bleeding or player == null:
		return
	player.bleed(BLEED_TICK * delta)


func _tick_wrap(delta: float) -> void:
	if wrap_left <= 0.0:
		return
	if _sprinting() or _firing():
		cancel_wrap()
		return
	wrap_left = maxf(wrap_left - delta, 0.0)
	if wrap_left > 0.0:
		return
	if not satchel.take_bandage():
		return
	bleeding = false
	fall_left = 0.0
	player.heal(WRAP_HEAL)
	_play(Sounds.wrap_done())
	save()


func _tick_fall(delta: float) -> void:
	fall_left = maxf(fall_left - delta, 0.0)


func _tick_burst(delta: float) -> void:
	if burst_left <= 0.0 or player == null:
		return
	var step := minf(delta, burst_left)
	player.heal(burst_rate * step)
	burst_left -= step


# Weather

func _tick_chill(delta: float) -> void:
	var exposed := _exposed()
	var warming := _warming()
	if warming:
		chill = maxf(0.0, chill - CHILL_WARM * delta)
	elif exposed:
		var resist := float(Catalog.FOOD["herbal_tea"]["chill_resist"]) if buffs["herbal_tea"] > 0.0 else 0.0
		chill = minf(1.0, chill + CHILL_GAIN * (1.0 - resist) * delta)
	else:
		chill = maxf(0.0, chill - CHILL_WARM * 0.35 * delta)


func _exposed() -> bool:
	if _warming():
		return false
	var rain := _rain()
	var storm := _storm()
	var night := _night()
	return rain >= 0.35 or (night and (rain >= 0.15 or storm >= 0.35))


func _warming() -> bool:
	if buffs["herbal_tea"] > 0.0:
		return true
	if forced_campfire == 1 or forced_shelter == 1 or forced_powered == 1:
		return true
	if forced_campfire == 0 and forced_shelter == 0 and forced_powered == 0:
		return false
	# A roof does not come and go: it is looked for a few times a second, not twice a step.
	var now := Time.get_ticks_msec()
	if now >= _warm_until:
		_warm_until = now + 200
		_warm_seen = _near_campfire() or _under_roof() or _powered_base()
	return _warm_seen


func _rain() -> float:
	if forced_rain >= 0.0:
		return forced_rain
	return _climate.rain_intensity if _climate else 0.0


func _storm() -> float:
	if forced_storm >= 0.0:
		return forced_storm
	return _climate.storm_intensity if _climate else 0.0


func _night() -> bool:
	if forced_night >= 0:
		return forced_night == 1
	return _atmosphere != null and _atmosphere.has_method("is_night") and _atmosphere.is_night()


func _near_campfire() -> bool:
	if player == null or not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group("campfires"):
		if node is Node3D and node.has_method("covers") and node.covers(player.global_position):
			return true
		if node is Node3D and player.global_position.distance_to((node as Node3D).global_position) <= COOK_REACH:
			return true
	return false


func _under_roof() -> bool:
	if player == null or not player.is_inside_tree() or player.get_world_3d() == null:
		return false
	var up: Vector3 = player.up_direction if player.up_direction.length() > 0.1 else Vector3.UP
	var from := player.global_position + up * 1.7
	var query := PhysicsRayQueryParameters3D.create(from, from + up * 8.0)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty()


func _powered_base() -> bool:
	if world == null or world.get("clan_bases") == null or player == null:
		return false
	var bases = world.clan_bases
	var i: int = bases.base_at(player.global_position)
	return i >= 0 and bases.powered(i)


# Body scales

func _apply_body() -> void:
	if player == null:
		return
	if player.brawl:
		player.brawl.regen_scale = stamina_regen()
	if player.camera_rig:
		player.camera_rig.aim_sway = aim_sway()


func _drop_combat_states() -> void:
	wrap_left = 0.0
	if player and player.brawl:
		player.brawl.regen_scale = 1.0
	if player and player.camera_rig:
		player.camera_rig.aim_sway = 0.0


# World helpers

func _can_cook_any() -> bool:
	return next_dish() != ""


## The best that can be cooked now.
func next_dish() -> String:
	var stock := satchel.stock()
	for id: String in Catalog.RECIPES:
		if Catalog.recipe_ready(id, stock):
			return id
	return ""


func _cook_next() -> bool:
	var dish := next_dish()
	return dish != "" and cook(dish)


func _medkits() -> int:
	if world and world.get("logistics") and world.logistics:
		return world.logistics.pack.count("medkit")
	return 0


## Under their own power. A vehicle does the work for them.
func _running() -> bool:
	return player.is_on_floor() and Vector2(player.velocity.x, player.velocity.z).length() > 5.0


func _sprinting() -> bool:
	return player != null and (player.net_sprinting or Input.is_action_pressed("sprint"))


func _firing() -> bool:
	return player != null and (Input.is_action_pressed("attack") or player._fire_cd > 0.0)


func _play(stream: AudioStreamWAV) -> void:
	if _voice == null or WorldSfx.silent:
		return
	_voice.stream = stream
	_voice.play()


func pack_state() -> Dictionary:
	return {"satchel": satchel.pack_state(), "buffs": buffs.duplicate(), "chill": chill, "needs": needs.pack_state(), "picked": _picked}


func load_state(data: Dictionary) -> void:
	satchel.load_state(data.get("satchel"))
	needs.load_state(data.get("needs"))
	_picked = {}
	if data.get("picked") is Dictionary:
		for where: Variant in data["picked"]:
			if where is String and ClanPass.number(data["picked"][where]):
				_picked[where] = data["picked"][where]
	var kept: Variant = data.get("buffs")
	if kept is Dictionary:
		for id in Catalog.IDS:
			buffs[id] = maxf(float(kept.get(id, 0.0)), 0.0)
	chill = clampf(float(data.get("chill", 0.0)), 0.0, 1.0)
	if buffs["hearty_stew"] > 0.0:
		_raise_stew()
	else:
		_clear_stew()


func save() -> bool:
	_save_wait = SAVE_EVERY
	return Save.write(pack_state())


func restore() -> void:
	load_state(Save.read())
