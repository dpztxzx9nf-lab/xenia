extends Node3D
## Powered greenhouses for the clan bases, and the botanical trade they are for: wild seeds go
## into the beds, water, daylight and grow lamps bring them on, and the harvest becomes medkits,
## tonics or Scrap.
##
## clan_bases.gd owns this and passes on the key and the frame. The lamps hang on the same breaker
## as the rest of a base, and report to WorldStimuli what they give off, like every lamp there. A
## blackout or the switch by the door ends both in the same moment.
##
## Beds, glass and water are kept by each player's own game, and only whoever holds a base works
## in its greenhouse. Friends are only told whether its lamps are on.

const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")
const Satchel := preload("res://scripts/world_gen/tycoon/botanical_satchel.gd")
const Wild := preload("res://scripts/world_gen/tycoon/botanical_seeds.gd")
const Unit := preload("res://scripts/world_gen/tycoon/greenhouse_unit.gd")
const Look := preload("res://scripts/world_gen/tycoon/base_greenhouse_mesh.gd")
const Market := preload("res://scripts/world_gen/tycoon/botanical_market.gd")
const Hud := preload("res://scripts/world_gen/tycoon/greenhouse_hud.gd")
const Save := preload("res://scripts/world_gen/tycoon/greenhouse_persistence.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

## In the yard's own space: the left of the front yard, clear of the banner, the gate and the house.
const AT := Vector3(-9.05, 0.0, -2.3)
const BED_REACH := 1.45
const SWITCH_REACH := 1.3
const BENCH_REACH := 1.6
const BARREL_REACH := 1.6
const PANE_REACH := 1.3
## Metres the lamps carry by themselves. WorldStimuli makes more of it after dark.
const GROW_GLOW := 45.0
const LIGHTS_NEAR := 120.0
const HERE_TOO := 500.0  # The rain that falls on the player falls on a base this near.
const GROW_EVERY := 0.25
const SAVE_EVERY := 15.0
const HOLD := 0.4  # Seconds on the key that go on to the next kind of seed.
const THIRSTY := 0.7
const PANE_SCRAP := 3
const UPGRADE_SCRAP: Array[int] = [80, 160]
const DULL := Color("9AA7B8")
const WATER_TINT := Color("7FB8C9")

var satchel := Satchel.new()
var units: Array[Unit] = []
var wild: Wild
var market: Market
var hud: Hud
var prompt: LootHud
var player: CharacterBody3D
## When set, used instead of Account so a check can sign a name in.
var owner_name := ""
var dice := RandomNumberGenerator.new()

var _clan: Node3D
var _zone: Node3D
var _no_fake: Node3D
var _grow_wait := 0.0
var _pulse_at := 0.0
var _save_wait := SAVE_EVERY
var _night := -1.0
var _pressing := -1  # The empty bed that the key is being held at.
var _held := 0.0
var _cycled := false  # Holding it has already gone on to another seed.
var _open_i := -1


func setup(clan: Node3D, zone: Node3D, who: CharacterBody3D, no_fake: Node3D) -> void:
	name = "BaseGreenhouses"
	_clan = clan
	_zone = zone
	player = who
	_no_fake = no_fake
	dice.randomize()


func _ready() -> void:
	market = Market.new(self)
	prompt = LootHud.new()
	add_child(prompt)
	prompt.name = "GreenhousePrompt"
	hud = Hud.new()
	hud.keeper = self
	add_child(hud)
	wild = Wild.new()
	add_child(wild)
	wild.foraged.connect(_on_foraged)
	for i in _clan.bases.size():
		var base: Dictionary = _clan.bases[i]
		var paint: Array = Sites.PAINT[base["id"]]
		var unit := Unit.new()
		unit.setup(paint[1], paint[4])
		unit.position = AT
		(base["root"] as Node3D).get_node(^"Yard").add_child(unit)
		for pane in unit.panes:
			pane.shattered.connect(_no_fake._on_pane_shattered)
		unit.glass_changed.connect(func() -> void: _save_wait = minf(_save_wait, 1.0))
		units.append(unit)
	_clan.changed.connect(_mind_lamps)
	restore()


func _exit_tree() -> void:
	save()


# Asking

func ui_open() -> bool:
	return hud != null and hud.is_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


func base_name(i: int) -> String:
	return _clan.bases[i]["name"]


## Whether the switch by the door is up, whoever's base it is.
func switched(i: int) -> bool:
	return units[i].switched if _clan.is_mine(i) else _clan.bases[i].get("grow", false)


## Whether the lamps of this base burn right now.
func lamps_on(i: int) -> bool:
	return _clan.powered(i) and switched(i)


func holds_any() -> bool:
	return range(units.size()).any(func(i: int) -> bool: return _clan.is_mine(i))


## The base in our hands whose greenhouse is furthest behind, or -1.
func next_upgrade() -> int:
	var best := -1
	for i in units.size():
		if _clan.is_mine(i) and units[i].tier < Unit.MOST_TIER and (best < 0 or units[i].tier < units[best].tier):
			best = i
	return best


func upgrade_cost(i: int) -> int:
	return SkillTrees.scaled_cost(UPGRADE_SCRAP[units[i].tier - 1])


func _shop() -> Node:
	return _clan.get_parent().get("trading")


func _logistics() -> Node:
	return _clan.get_parent().get("logistics")


# Every frame

func present(delta: float) -> void:
	wild.present(delta)
	var night: float = _zone.atmosphere.get_light_trigger_factor()
	if absf(night - _night) > 0.02:
		_night = night
		_mind_lamps()
	_grow_wait += delta
	if _grow_wait >= GROW_EVERY:
		_mind_lamps()
		for i in units.size():
			if _clan.is_mine(i):
				units[i].grow(_grow_wait, night, _rain_at(i))
			else:
				_mend_unheld(units[i], _grow_wait)
		_grow_wait = 0.0
	if WorldStimuli.now() >= _pulse_at:
		_pulse_at = WorldStimuli.now() + _clan.PULSE
		_report()
	if ui_open() and (player.dying or not _clan.is_mine(_open_i)):
		hud.close()
	hud.refresh()
	hud.show_chip(_chip_words())
	_save_wait -= delta
	if _save_wait <= 0.0:
		save()


func _rain_at(i: int) -> float:
	var sky: WorldWeather = _zone.atmosphere.climate
	var near: bool = _zone.to_local(player.global_position).distance_to(_clan.bases[i]["at"]) < HERE_TOO
	return clampf(sky.rain_intensity if near else sky.part(WorldWeather.Part.RAIN), 0.0, 1.0)


## Light the lamps that should burn and put out the others, with everything zombies make of them.
func _mind_lamps() -> void:
	var here: Vector3 = _zone.to_local(player.global_position)
	for i in units.size():
		var on := lamps_on(i)
		if units[i].lit and not on:
			WorldStimuli.silence(units[i])
		elif on and not units[i].lit:
			_pulse_at = 0.0
		units[i].burn(on, maxf(_night, 0.0), here.distance_to(_clan.bases[i]["at"]) < LIGHTS_NEAR)


func _report() -> void:
	for i in units.size():
		if lamps_on(i) and _clan._heeded(units[i].global_position):
			WorldStimuli.sound(WorldStimuli.Kind.GLOW, units[i].global_position, GROW_GLOW, units[i])


## Where nobody lives, broken glass is put back out of sight, like every other window.
func _mend_unheld(unit: Unit, delta: float) -> void:
	for pane in unit.panes:
		if pane.broken:
			pane.left -= delta
			if pane.left <= 0.0 and _no_fake._nobody_near(pane.global_position):
				unit.mend(pane)


func _chip_words() -> String:
	var lines := PackedStringArray()
	if player.tonic_left > 0.0:
		lines.append("STAMINA TONIC  %d s" % ceili(player.tonic_left))
	var here := _where()
	if here[0] >= 0 and units[here[0]].inside(here[1]):
		lines.append("SEEDS   %s" % satchel.words(satchel.seeds))
		lines.append("CROPS   %s" % satchel.words(satchel.crops))
	if satchel.tonics > 0 and (lines.size() > 1 or lines.size() == 0 and player.tactical):
		lines.append("[O] Stamina Tonic  x%d" % satchel.tonics)
	return "\n".join(lines)


# The key

## The base whose yard the player is in, or -1, and the place in its greenhouse's own space.
func _where() -> Array:
	var i: int = _clan.base_at(_clan.to_local(player.global_position))
	return [i, units[i].to_local(player.global_position) if i >= 0 else Vector3.INF]


## Whether the player is at a rainwater barrel, and nearer to it than to this other thing in the yard.
func at_barrel(other: Vector3) -> bool:
	var at: Vector3 = _where()[1]
	var gap := Vector2(at.x - Look.BARREL.x, at.z - Look.BARREL.z).length()
	return gap < BARREL_REACH and gap < Vector2(at.x + AT.x - other.x, at.z + AT.z - other.z).length()


## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if hud.took:
		hud.took = false
		pressed = false
	if ui_open() or not free:
		_pressing = -1
		prompt.offer("", "")
		return
	var where := _where()
	var i: int = where[0]
	var target := _target(units[i], where[1]) if i >= 0 else []
	if target.is_empty() or target[0] != &"bed" or target[1] != _pressing:
		_pressing = -1
	if target.is_empty():
		_offer_wild(key, pressed)
	elif not _clan.is_mine(i):
		var holder: String = _clan.bases[i]["tag"]
		prompt.offer(key, "Greenhouse held by [%s]" % holder if holder != "" else "Claim the base to use its greenhouse")
	else:
		_offer(i, target[0], target[1], key, pressed)


func _offer_wild(key: String, pressed: bool) -> void:
	var patch := wild.near(to_local(player.global_position))
	if patch < 0:
		prompt.offer("", "")
		return
	var crop: String = wild.patches[patch]["crop"]
	if wild.picked(patch):
		prompt.offer(key, "%s, picked clean" % Crops.label(crop), DULL, "Grows back in %d min" % ceili((wild.patches[patch]["due"] - wild.now()) / 60.0))
		return
	prompt.offer(key, "Forage %s" % Crops.label(crop))
	if pressed:
		wild.forage(patch)
		prompt.offer("", "")


func _on_foraged(crop: String, seeds: int, _at: Vector3) -> void:
	satchel.add_seeds(crop, seeds)
	WorldSfx.play_pickup(player.global_position)
	prompt.toast("+%d %s %s" % [seeds, Crops.label(crop), "seed" if seeds == 1 else "seeds"], Crops.tint(crop))
	save()


## [what, number]: the thing in reach, and rather the one being looked at. The beds, the bench and
## the switch are for whoever is inside, the barrel and the wall panes for whoever is not.
func _target(unit: Unit, at: Vector3) -> Array:
	if absf(at.y) > 1.8:
		return []
	var ahead := (unit.global_basis.inverse() * (Basis(Vector3.UP, float(player.look_yaw)) * Vector3.FORWARD))
	var flat := Vector2(at.x, at.z)
	var found: Array = []
	var best := INF
	var things: Array[Array] = []  # [what, number, nearest point of it, reach, handicap]
	if unit.inside(at):
		things.append([&"bench", 0, Vector2(clampf(at.x, -0.8, 0.8), Look.BENCH.z), BENCH_REACH, 0.0])
		things.append([&"switch", 0, Vector2(Look.SWITCH.x, Look.SWITCH.z), SWITCH_REACH, 0.0])
		for i in unit.bed_count():
			var half := Vector2(Look.BED.x, Look.BED.z) * 0.5
			things.append([&"bed", i, flat.clamp(Look.BEDS[i] - half, Look.BEDS[i] + half), BED_REACH, 0.0])
	else:
		things.append([&"barrel", 0, Vector2(Look.BARREL.x, Look.BARREL.z), BARREL_REACH, 0.0])
		for pane in unit.panes:
			if pane.broken and not pane.overhead:
				var along := Vector2(pane.basis.x.x, pane.basis.x.z)
				var middle := Vector2(pane.position.x, pane.position.z)
				var side := clampf((flat - middle).dot(along), -pane.size.x * 0.5, pane.size.x * 0.5)
				things.append([&"pane", pane.slot, middle + along * side, PANE_REACH, 0.3])
	for thing in things:
		var out: Vector2 = thing[2] - flat
		var gap := out.length()
		var score: float = gap + thing[4] - (Vector2(ahead.x, ahead.z).dot(out / gap) if gap > 0.05 else 0.0)
		if gap < thing[3] and score < best:
			best = score
			found = [thing[0], thing[1]]
	return found


func _offer(i: int, what: StringName, number: int, key: String, pressed: bool) -> void:
	var unit := units[i]
	match what:
		&"switch":
			var words := "Grow Lights: %s" % ("Switch Off" if unit.switched else "Switch On")
			prompt.offer(key, words if _clan.powered(i) else words + "  (no power)")
			if pressed:
				toggle_lamps(i)
		&"barrel":
			var fill := "%d of %d waterings" % [unit.waterings(), Unit.BARREL_AT[unit.tier - 1]]
			prompt.offer(key, "Rainwater Barrel, full" if unit.barrel >= 1.0 else "Pump Water into the Barrel", WATER_TINT, fill)
			if pressed and unit.pump():
				WorldSfx.play_3d("gunsmith_snap", player.global_position, -10.0, 20.0, 5.0)
				save()
		&"bench":
			prompt.offer(key, "Prep Bench")
			if pressed:
				_open_i = i
				hud.open("PREP BENCH    %s" % base_name(i))
				prompt.offer("", "")
		&"pane":
			prompt.offer(key, "Repair Glass    %d Scrap" % PANE_SCRAP)
			if pressed:
				_say(repair(i, number), "Glass repaired")
		&"bed":
			_offer_bed(i, number, key, pressed)


func _offer_bed(i: int, bed: int, key: String, pressed: bool) -> void:
	var unit := units[i]
	var row := unit.beds[bed]
	var crop: String = row["crop"]
	if crop == "":
		_offer_planting(i, bed, key, pressed)
		return
	var state := "%s  %d%%    Water %d%%%s" % [Crops.STAGES[unit.stage(bed)], floori(row["grown"] * 100.0), roundi(row["water"] * 100.0), "    Grow lights on" if unit.lit else ""]
	if unit.stage(bed) == Crops.Stage.MATURE:
		prompt.offer(key, "Harvest %s" % Crops.label(crop), Crops.tint(crop), "Ready")
		if pressed:
			harvest(i, bed)
	elif row["water"] < THIRSTY and unit.waterings() < 1:
		prompt.offer(key, "%s needs water. The barrel is empty" % Crops.label(crop), DULL, state)
	elif row["water"] < THIRSTY:
		prompt.offer(key, "Water %s" % Crops.label(crop), WATER_TINT, state)
		if pressed:
			water(i, bed)
	else:
		prompt.offer(key, "%s is growing" % Crops.label(crop), Crops.tint(crop), state)


## With one kind of seed the key plants it. With more, a tap plants and holding goes on to the next.
func _offer_planting(i: int, bed: int, key: String, pressed: bool) -> void:
	var crop := satchel.chosen
	if crop == "":
		prompt.offer(key, "Empty bed. Forage wild plants for seeds", DULL)
		return
	var several := satchel.varieties().size() > 1
	prompt.offer(key, "Plant %s  (%d)" % [Crops.label(crop), satchel.seeds[crop]], Crops.tint(crop), "Hold for the next seed" if several else "")
	if pressed and not several:
		plant(i, bed, crop)
	elif pressed:
		_pressing = bed
		_held = 0.0
		_cycled = false
	elif _pressing == bed:
		if Input.is_action_pressed("interact"):
			_held += get_process_delta_time()
			if _held >= HOLD:
				_held = -0.35  # A little longer before the one after that.
				satchel.choose_next()
				WorldSfx.play_ui(true)
				_cycled = true
		else:
			_pressing = -1
			if not _cycled:
				plant(i, bed, crop)


# Working

func plant(i: int, bed: int, crop: String) -> bool:
	if not _clan.is_mine(i) or satchel.seeds.get(crop, 0) < 1 or not units[i].plant(bed, crop):
		return false
	satchel.take_seed(crop)
	WorldSfx.play_3d("step_dirt", player.global_position, -6.0, 18.0, 5.0)
	save()
	return true


func water(i: int, bed: int) -> bool:
	if not _clan.is_mine(i) or not units[i].water_bed(bed):
		return false
	WorldSfx.play_3d("step_dirt", player.global_position, -10.0, 18.0, 5.0)
	save()
	return true


## Says how much came out of the bed. Often a seed can be kept as well.
func harvest(i: int, bed: int) -> int:
	var crop := units[i].harvest(bed) if _clan.is_mine(i) else ""
	if crop == "":
		return 0
	var plan: Dictionary = Crops.CROPS[crop]
	var many := dice.randi_range(plan["yield"].x, plan["yield"].y)
	satchel.add_crops(crop, many)
	var kept := dice.randf() < float(plan["keep"])
	if kept:
		satchel.add_seeds(crop, 1)
	WorldSfx.play_pickup(player.global_position)
	prompt.toast("+%d %s%s" % [many, Crops.label(crop), "   +1 seed" if kept else ""], Crops.tint(crop))
	save()
	var kit = _clan.get_parent().get("survival") if _clan else null
	if kit and kit.has_method("on_greenhouse_harvest"):
		kit.on_greenhouse_harvest(crop, many)
	return many


func toggle_lamps(i: int) -> bool:
	if not _clan.is_mine(i):
		return false
	units[i].switched = not units[i].switched
	_mind_lamps()
	WorldSfx.play_3d("gunsmith_snap", units[i].to_global(Look.SWITCH), -8.0, 20.0, 5.0)
	_clan._say()
	save()
	return true


## These say why they did not, or "" when they did.
func repair(i: int, slot: int) -> String:
	var pane := units[i].panes[slot]
	if not _clan.is_mine(i) or not pane.broken:
		return "Nothing to repair"
	if _shop() == null or not _shop().spend(SkillTrees.scaled_cost(PANE_SCRAP)):
		return "Not enough Scrap"
	units[i].mend(pane)
	save()
	return ""


## As many panes as the Scrap goes for.
func repair_all(i: int) -> String:
	var done := 0
	var why := "Nothing to repair"
	for pane in units[i].panes:
		if pane.broken:
			why = repair(i, pane.slot)
			if why != "":
				break
			done += 1
	return "" if done > 0 else why


func upgrade(i: int) -> String:
	if i < 0 or not _clan.is_mine(i) or units[i].tier >= Unit.MOST_TIER:
		return "No greenhouse to upgrade"
	if _shop() == null or not _shop().spend(upgrade_cost(i)):
		return "Not enough Scrap"
	# What water there is stays what it is in the larger barrel.
	var had := units[i].barrel * Unit.BARREL_AT[units[i].tier - 1]
	units[i].tier += 1
	units[i].barrel = had / Unit.BARREL_AT[units[i].tier - 1]
	units[i].refresh()
	prompt.toast("%s: Greenhouse Tier %d" % [base_name(i), units[i].tier], Hud.GREEN)
	save()
	return ""


func craft_medkit() -> String:
	var bag := _logistics()
	if satchel.crops["med_herb"] < Crops.MEDKIT_HERBS:
		return "Needs %d Med-Herb" % Crops.MEDKIT_HERBS
	if bag == null or bag.pack.add("medkit") < 1:
		return "The field pack is full"
	satchel.take_crops("med_herb", Crops.MEDKIT_HERBS)
	bag._changed()
	save()
	return ""


func use_bandage() -> String:
	if satchel.crops["med_herb"] < Crops.BANDAGE_HERBS:
		return "Needs %d Med-Herb" % Crops.BANDAGE_HERBS
	if Net.using_dedicated:
		return "The server looks after your health here"
	if player.heal(Crops.BANDAGE_HEALS) <= 0.0:
		return "Health already full"
	if player and player.has_method("act"):
		player.act("wrap")
	satchel.take_crops("med_herb", Crops.BANDAGE_HERBS)
	save()
	return ""


func brew_tonic() -> String:
	if not satchel.take_crops("stamina_root", Crops.TONIC_ROOTS):
		return "Needs %d Stamina Root" % Crops.TONIC_ROOTS
	satchel.add_tonics(1)
	save()
	return ""


func drink_tonic() -> String:
	if satchel.tonics < 1:
		return "No tonic left"
	if not player.drink_tonic(Crops.TONIC_SECONDS):
		return "Not now"
	satchel.add_tonics(-1)
	WorldSfx.play_pickup(player.global_position)
	prompt.toast("Stamina Tonic  %d s" % int(Crops.TONIC_SECONDS), Crops.tint("stamina_root"))
	save()
	return ""


func _kit():
	return _clan.get_parent().get("survival") if _clan else null


func _can_eat_greens() -> bool:
	var kit = _kit()
	if kit and kit.satchel.food.get("greenhouse_greens", 0) > 0:
		return true
	for crop: String in Crops.IDS:
		if satchel.crops[crop] > 0:
			return true
	return false


func _eat_greens() -> String:
	var kit = _kit()
	if kit == null or not kit.has_method("eat_greens") or not kit.eat_greens():
		return "Nothing to eat"
	return ""


func _pack_field_bandage() -> String:
	var kit = _kit()
	if kit == null or not kit.has_method("craft_bandage") or not kit.craft_bandage():
		return "Needs %d Med-Herb" % Crops.BANDAGE_HERBS
	return ""


func _say(why: String, done: String) -> String:
	if why != "" and player.get("_audio"):
		player._audio.play_cue("deny")
	elif why == "":
		WorldSfx.play_pickup(player.global_position)
	if not ui_open():
		prompt.toast(done if why == "" else why, Hud.GREEN if why == "" else DULL)
	return done if why == "" else why


# The prep bench

func bench_rows() -> Array[Dictionary]:
	var unit := units[_open_i]
	var herbs := satchel.crops["med_herb"]
	var out := unit.broken()
	var scrap: int = _shop().scrap if _shop() else 0
	var top := unit.tier >= Unit.MOST_TIER
	return [
		{"id": "seed", "line": "Next seed to plant: %s" % ("none" if satchel.chosen == "" else Crops.label(satchel.chosen)), "off": satchel.varieties().size() < 2},
		{"id": "medkit", "line": "Craft Field Medkit    %d Med-Herb" % Crops.MEDKIT_HERBS, "off": herbs < Crops.MEDKIT_HERBS},
		{"id": "bandage", "line": "Apply Bandage  +%d health    %d Med-Herb" % [int(Crops.BANDAGE_HEALS), Crops.BANDAGE_HERBS], "off": herbs < Crops.BANDAGE_HERBS},
		{"id": "brew", "line": "Brew Stamina Tonic    %d Stamina Root" % Crops.TONIC_ROOTS, "off": satchel.crops["stamina_root"] < Crops.TONIC_ROOTS},
		{"id": "drink", "line": "Drink Stamina Tonic  x%d    [O] anywhere" % satchel.tonics, "off": satchel.tonics < 1},
		{"id": "greens", "line": "Eat Greenhouse Greens", "off": not _can_eat_greens()},
		{"id": "field_bandage", "line": "Pack Field Bandage    %d Med-Herb" % Crops.BANDAGE_HERBS, "off": herbs < Crops.BANDAGE_HERBS},
		{"id": "glass", "line": "Repair Glass  %d out    %d Scrap" % [out, out * PANE_SCRAP] if out > 0 else "All the glass is whole", "off": out < 1 or scrap < PANE_SCRAP},
		{"id": "upgrade", "line": "Greenhouse is at the top tier" if top else "Upgrade to Tier %d    %d Scrap" % [unit.tier + 1, upgrade_cost(_open_i)], "off": top or scrap < upgrade_cost(_open_i)},
	]


## Do one of the rows, and say how it went.
func use_bench(id: String) -> String:
	match id:
		"seed":
			return "Next: %s" % Crops.label(satchel.choose_next())
		"medkit":
			return _say(craft_medkit(), "A Medkit is in the field pack. [H] uses it")
		"bandage":
			return _say(use_bandage(), "Bandaged")
		"brew":
			return _say(brew_tonic(), "Stamina Tonic brewed. [O] drinks it")
		"drink":
			return _say(drink_tonic(), "Sprint and swing without tiring")
		"greens":
			return _say(_eat_greens(), "Greenhouse Greens")
		"field_bandage":
			return _say(_pack_field_bandage(), "Field Bandage packed")
		"glass":
			return _say(repair_all(_open_i), "Glass repaired")
		"upgrade":
			return _say(upgrade(_open_i), "Greenhouse upgraded")
	return ""


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_O and satchel.tonics > 0 \
			and not (Boot.map_open or player.dying or player.chat_controls_locked or player.match_controls_locked or player.overlay_locked):
		drink_tonic()


# Keeping

func pack_state() -> Dictionary:
	var kept := {}
	for i in units.size():
		kept[String(_clan.bases[i]["id"])] = units[i].pack_state()
	return {"satchel": satchel.pack_state(), "greenhouses": kept, "picked": wild.pack_state()}


func load_state(data: Dictionary) -> void:
	satchel.load_state(data.get("satchel"))
	var kept: Variant = data.get("greenhouses")
	for i in units.size():
		units[i].load_state(kept.get(String(_clan.bases[i]["id"])) if kept is Dictionary else null)
	wild.load_state(data.get("picked"))
	_mind_lamps()


func save() -> bool:
	_save_wait = SAVE_EVERY
	return Save.write(Save.owner_key(owner_name), pack_state())


func restore() -> void:
	load_state(Save.read(Save.owner_key(owner_name)))
