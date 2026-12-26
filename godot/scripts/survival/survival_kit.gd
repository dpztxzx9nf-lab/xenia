extends Node3D
## Food buffs, bleeding, field bandages, hard-fall recovery and weather chill for the open world.
##
## [F] eats the chosen meal, or cooks at a lit campfire, or eats greenhouse greens at a bed.
## Hold [F] to pick the next meal. [H] wraps a Field Bandage when bleeding, or when no medkit
## is in the pack. A medkit still uses [H] while the player is not bleeding.

const Catalog := preload("res://scripts/survival/food_catalog.gd")
const Satchel := preload("res://scripts/survival/food_satchel.gd")
const Hud := preload("res://scripts/survival/survival_hud.gd")
const Sounds := preload("res://scripts/survival/survival_sounds.gd")
const Save := preload("res://scripts/survival/survival_save.gd")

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
const GREEN_REACH := 2.4
const SAVE_EVERY := 15.0
const BASE_MAX := 100.0

var world: Node
var player: CharacterBody3D
var zone: Node3D
var satchel := Satchel.new()
var hud: Hud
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
## Isolated checks can spend these crops when no greenhouse is in the scene.
var qa_crops: Dictionary = {}

var _hold := 0.0
var _held := false
var _cycled := false
var _save_wait := SAVE_EVERY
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
	if world and world.get("clan_bases") and world.clan_bases and world.clan_bases.greenhouses:
		var wild = world.clan_bases.greenhouses.wild
		if wild and not wild.foraged.is_connected(_on_foraged):
			wild.foraged.connect(_on_foraged)


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if player == null:
		return
	if player.dying or player.health <= 0.0:
		_drop_combat_states()
		return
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
		elif event.physical_keycode == EAT_KEY:
			_held = true
			_hold = 0.0
			_cycled = false
	elif event is InputEventKey and not event.pressed and event.physical_keycode == EAT_KEY and _held:
		_held = false
		if not _cycled:
			use_field()


func _process(delta: float) -> void:
	if _held and listen_keys:
		_hold += delta
		if _hold >= HOLD:
			_hold = -0.25
			satchel.choose_next()
			_cycled = true
			_play(Sounds.wrap())


func _hands_free() -> bool:
	return not (Boot.map_open or player.dying or player.chat_controls_locked or player.match_controls_locked or player.overlay_locked)


# Asking the body

func move_scale(sprinting: bool) -> float:
	var scale := 1.0
	if fall_left > 0.0 and sprinting:
		scale *= FALL_SCALE
	if buffs["fresh_berries"] > 0.0 or buffs["greenhouse_greens"] > 0.0:
		scale *= float(Catalog.FOOD["fresh_berries"]["move_pep"])
	if wrap_left > 0.0:
		scale *= 0.55
	return scale


func sprint_drain() -> float:
	return float(Catalog.FOOD["spiced_jerky"]["sprint_drain"]) if buffs["spiced_jerky"] > 0.0 else 1.0


func tac_recover() -> float:
	return float(Catalog.FOOD["spiced_jerky"]["tac_recover"]) if buffs["spiced_jerky"] > 0.0 else 1.0


func stamina_regen() -> float:
	var scale := 1.0
	if buffs["hearty_stew"] > 0.0:
		scale *= float(Catalog.FOOD["hearty_stew"]["stamina_regen"])
	if chill > 0.25:
		scale *= lerpf(1.0, 0.62, chill)
	return scale


func aim_sway() -> float:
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


func hint_words() -> String:
	if wrap_left > 0.0:
		return "Wrapping  ·  sprint or fire to cancel"
	if bleeding and satchel.bandages > 0:
		return "[H] Field Bandage    %d left" % satchel.bandages
	if _near_campfire() and _can_cook_any():
		return "[F] Cook at the campfire    hold to pick a meal"
	if satchel.chosen != "":
		return "[F] Eat %s  x%d    hold for the next" % [Catalog.label(satchel.chosen), satchel.food[satchel.chosen]]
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
	if player and player.ride_safe_land:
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


func grant_bandage(n: int = 1) -> void:
	satchel.add_bandages(n)


func eat(id: String) -> bool:
	if not Catalog.is_food(id) or not satchel.take(id):
		_play(Sounds.deny())
		return false
	_apply_food(id)
	if player and player.has_method("act"):
		player.act("consume")
	_play(Sounds.drink() if id == "herbal_tea" else Sounds.eat())
	save()
	return true


func eat_chosen() -> bool:
	if satchel.chosen == "":
		_play(Sounds.deny())
		return false
	return eat(satchel.chosen)


func cook(id: String) -> bool:
	if not Catalog.RECIPES.has(id):
		return false
	var crops := _crops()
	if crops.is_empty() or not Catalog.recipe_ready(id, crops):
		_play(Sounds.deny())
		return false
	var needs: Dictionary = Catalog.RECIPES[id]["needs"]
	if not qa_crops.is_empty():
		for crop: String in needs:
			qa_crops[crop] = int(qa_crops.get(crop, 0)) - int(needs[crop])
	else:
		var bag = _greenhouse()
		if bag == null:
			return false
		for crop: String in needs:
			if not bag.satchel.take_crops(crop, int(needs[crop])):
				return false
	satchel.add(id, 1)
	_play(Sounds.cook())
	save()
	return true


func eat_greens() -> bool:
	if satchel.food["greenhouse_greens"] > 0:
		return eat("greenhouse_greens")
	var bag = _greenhouse()
	if bag == null:
		return false
	for crop: String in ["golden_blossom", "sun_hemp", "stamina_root", "med_herb"]:
		if bag.satchel.crops.get(crop, 0) > 0 and bag.satchel.take_crops(crop, 1):
			satchel.add("greenhouse_greens", 1)
			return eat("greenhouse_greens")
	_play(Sounds.deny())
	return false


func use_field() -> bool:
	if _near_campfire() and _cook_next():
		return true
	if _near_greenhouse() and (satchel.food["greenhouse_greens"] > 0 or _has_crop()):
		return eat_greens()
	return eat_chosen()


func craft_bandage() -> bool:
	var bag = _greenhouse()
	if bag == null or not bag.satchel.take_crops("med_herb", Catalog.BANDAGE_HERBS):
		return false
	satchel.add_bandages(1)
	save()
	return true


func _apply_food(id: String) -> void:
	var plan: Dictionary = Catalog.FOOD[id]
	buffs[id] = float(plan["seconds"])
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
	if wrap_left > 0.0 or player == null or player.dying:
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
	player.health = maxf(player.health - BLEED_TICK * delta, 0.0)
	if player.health <= 0.0:
		player.go_down()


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


func _near_greenhouse() -> bool:
	var bag = _greenhouse()
	if bag == null or player == null:
		return false
	var where: Array = bag._where()
	if int(where[0]) < 0:
		return false
	return bag.units[int(where[0])].inside(where[1])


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

func _greenhouse():
	if world and world.get("clan_bases") and world.clan_bases:
		return world.clan_bases.greenhouses
	return null


func _crops() -> Dictionary:
	if not qa_crops.is_empty():
		return qa_crops
	var bag = _greenhouse()
	return bag.satchel.crops if bag else {}


func _has_crop() -> bool:
	var crops := _crops()
	for crop: String in crops:
		if int(crops[crop]) > 0:
			return true
	return false


func _can_cook_any() -> bool:
	var crops := _crops()
	if crops.is_empty():
		return false
	for id in Catalog.COOKED:
		if Catalog.recipe_ready(id, crops):
			return true
	return false


func _cook_next() -> bool:
	var crops := _crops()
	for id in Catalog.COOKED:
		if Catalog.recipe_ready(id, crops):
			return cook(id)
	return false


func _medkits() -> int:
	if world and world.get("logistics") and world.logistics:
		return world.logistics.pack.count("medkit")
	return 0


func _sprinting() -> bool:
	return player != null and (player.net_sprinting or Input.is_action_pressed("sprint"))


func _firing() -> bool:
	return player != null and (Input.is_action_pressed("attack") or player._fire_cd > 0.0)


func _on_foraged(_crop: String, _seeds: int, _at: Vector3) -> void:
	satchel.add("fresh_berries", 1)
	save()


func on_greenhouse_harvest(_crop: String, many: int) -> void:
	if many > 0:
		satchel.add("greenhouse_greens", 1)
		save()


func _play(stream: AudioStreamWAV) -> void:
	if _voice == null or WorldSfx.silent:
		return
	_voice.stream = stream
	_voice.play()


func pack_state() -> Dictionary:
	return {"satchel": satchel.pack_state(), "buffs": buffs.duplicate(), "chill": chill}


func load_state(data: Dictionary) -> void:
	satchel.load_state(data.get("satchel"))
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
