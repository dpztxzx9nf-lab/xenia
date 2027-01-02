extends Node3D
## Hunger and thirst, food buffs, bleeding, field bandages, hard-fall recovery, and the cold and the
## heat of the open world (see body_heat.gd).
##
## What stays after a fight or a fall is in wounds.gd: an open wound, a broken leg, a bite.
##
## [F] eats or drinks what is needed most, or cooks what is carried at a lit campfire.
## That is only while the hint says so. Otherwise a tap on [F] is for the flashlight, as ever.
## Hold [F] to pick something else instead. [H] does what is most urgent for a wound, see next_aid():
## a bandage, a splint or antibiotics. With nothing to treat it is for a medkit, if there is one.

const Catalog := preload("res://scripts/survival/food_catalog.gd")
const Satchel := preload("res://scripts/survival/food_satchel.gd")
const Hud := preload("res://scripts/survival/survival_hud.gd")
const Sounds := preload("res://scripts/survival/survival_sounds.gd")
const Save := preload("res://scripts/survival/survival_save.gd")
const Needs := preload("res://scripts/survival/needs.gd")
const Breath := preload("res://scripts/survival/breath.gd")
const SeasonNews := preload("res://scripts/survival/season_news.gd")
const StormNews := preload("res://scripts/survival/storm_news.gd")
const FIRE_HEAT := 35.0  # Degrees that a wildfire right beside somebody adds to the air.
const BLOWN_OUT := 0.6  # How much of a fire's warmth a blizzard blows away, where no roof keeps it off.
const HEAD_WIND := 0.22  # The share of a walk that a blizzard takes away against it,
const TAIL_WIND := 0.05  # and with it.
const BodyHeat := preload("res://scripts/survival/body_heat.gd")
const Wounds := preload("res://scripts/survival/wounds.gd")
const Fur := preload("res://scripts/survival/fur_lining.gd")
const QuickItems := preload("res://scripts/survival/quick_items.gd")
const SMOKES := 3  # Raw meat that goes over the smoke at once,
const JERKY := 2  # and what comes off it.
const FULL_WORDS := "You carry all the food you can. Store some at home"
const REGROWS := 1500  # Seconds until a patch in the world has more for the same player.
const COOLING := 0.12  # Of the heat, for a proper drink.
const HINT_FOR := 6.0  # Seconds that the line about food stays when nothing is needed.

const EAT_KEY := KEY_F
const WRAP_KEY := KEY_H
const HOLD := 0.38
const WRAP_TIME := 2.5
const AIDS := {"bandage": WRAP_TIME, "splint": 3.6, "pills": 1.4}  # Seconds each takes.
const CombatFx := preload("res://scripts/combat_fx.gd")
const DRIPS := Vector2(0.35, 0.7)  # Seconds from one drop of blood to the next.
const AID_WORDS := {"bandage": "Field bandage", "splint": "Splint", "pills": "Antibiotics"}
const FAINT := 40.0  # Under this much health a medkit comes before a splint or a pill.
const NEWS_FOR := 9.0  # Seconds that the line about a new wound stays.
const WRAP_HEAL := 28.0
const BLEED_FROM := 16.0
const HARD_FALL := 11.0
const FALL_SLOW := 3.4
const FALL_SCALE := 0.62
const FALL_HURT := 1.35  # Health for each metre a second past a hard landing.
const FALL_HURT_MOST := 22.0
const LOOK_EVERY := 0.3  # Seconds between two looks at what is around.
const HEATED := 20.0  # In a base with power, and in a cab.
const CAB := 17.0
const DEEP := 13.0  # Under the ground, all year round.
const CABS: Array[String] = ["pickup_truck", "muscle_car"]
## The cold stays mild, no leg breaks and no bite takes for this many seconds of a new player's first play.
const EASY_FOR := 1500.0
const EASY_CHILL := 0.2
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
var wounds := Wounds.new()
var quick := QuickItems.new(self)
var aid := ""  # What is being done while wrap_left counts down, one of AIDS or of QuickItems.TAKES.
var aid_time := WRAP_TIME
var bite_chance := Wounds.BITE_CHANCE
var body := BodyHeat.new()
var chill: float:
	get:
		return body.chill
	set(value):
		body.chill = clampf(value, 0.0, 1.0)
var lining := 0  # How many pieces of fur_lining.gd have been sewn.
var leather := 0:  # And of leather.
	set(pieces):
		leather = pieces
		SkillTrees.soft_steps = Fur.BOOTS if leather > 0 else 1.0
		SkillTrees.sewn_slots = Fur.PACK if leather > 1 else 0
var played := 0.0  # Seconds.
var wrap_left := 0.0
var fall_left := 0.0
var burst_left := 0.0
var burst_rate := 0.0
## Checks can pin weather, shelter and indoor warmth without a live world.
var forced_rain := -1.0
var forced_air := NAN
var _around := BodyHeat.Around.new()
var blizzard := 0.0  # Around the player now, 0 to 1.
var _look_wait := 0.0
var forced_shelter := -1
var forced_campfire := -1
var forced_powered := -1
var listen_keys := true

var _hold := 0.0
var _held := false
var _cycled := false
var _save_wait := SAVE_EVERY
var _hint_left := 0.0
var _news := ""  # What to do about the latest wound.
var _news_left := 0.0
var _drip := 0.0
var _breath_wait := 0.0
var _was_spent := false
var _stage := Wounds.Stage.NONE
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
	if zone and zone.has_method("is_underground"):
		var breath := Breath.new()
		breath.setup(player, zone)
		add_child(breath)
		add_child(SeasonNews.new())
		var storms := StormNews.new()
		storms.setup(zone, player)
		add_child(storms)


func _exit_tree() -> void:
	save()
	_clear_stew()
	SkillTrees.soft_steps = 1.0
	SkillTrees.sewn_slots = 0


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
	played += delta
	needs.tick(delta, _running(), body.hunger() * SkillTrees.modifier("appetite_mult"), body.thirst() * SkillTrees.modifier("appetite_mult"))
	_hint_left = maxf(_hint_left - delta, 0.0)
	_news_left = maxf(_news_left - delta, 0.0)
	_tick_buffs(delta)
	_tick_bleed(delta)
	_tick_wounds(delta)
	_tick_wrap(delta)
	quick.tick(delta)
	_tick_fall(delta)
	_tick_burst(delta)
	_tick_body(delta)
	_tick_breath(delta)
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
	return listen_keys and player != null and _hands_free() and (next_meal() != "" or _near_campfire() and _can_cook_any() or can_sew() or can_smoke())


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
	if wrap_left > 0.0 and aid != "adrenaline":
		scale *= 0.55
	if sprinting:
		scale *= lerpf(Needs.WEAK_RUN, 1.0, needs.strength())
	return scale * body.pace(sprinting) * _wound_pace(sprinting) * quick.pace(sprinting) * _against_wind()


## Without pain a broken leg carries, though not as well as a whole one.
func _wound_pace(sprinting: bool) -> float:
	if not quick.no_pain():
		return wounds.pace(sprinting, _calm())
	return QuickItems.NUMB_RUN if sprinting and wounds.lame() and not wounds.splint else 1.0


## Leaning into a blizzard is slow going, and with it at one's back it is no worse than the snow.
func _against_wind() -> float:
	if blizzard <= 0.05 or _around.roof or not is_nan(_around.room) or player == null:
		return 1.0
	var way := Vector2(player.velocity.x, player.velocity.z).normalized()
	var blow := Vector2(RegionalWeather.WIND_WAY.x, RegionalWeather.WIND_WAY.z).normalized()
	return 1.0 - blizzard * lerpf(TAIL_WIND, HEAD_WIND, 0.5 - 0.5 * way.dot(blow))


## Cold legs jump less high, and cold fingers fumble with a magazine.
func jump_scale() -> float:
	return 1.0 if _paused() else body.jump() * (1.0 if quick.no_pain() else wounds.jump())


## Nobody runs on a broken leg, as long as they feel it.
func blocks_sprint() -> bool:
	return not _paused() and not wounds.can_run() and not quick.no_pain()


## How far they limp: 0 is not at all.
func limp() -> float:
	return 0.0 if _paused() or quick.no_pain() else wounds.limp()


## 0 to 1, for the edge of the screen.
func fever() -> float:
	if _paused() or _calm():
		return 0.0
	return [0.0, 0.0, 0.4, 0.8, 1.0][wounds.stage()]


## Herbal tea holds a fever down for as long as it lasts.
func _calm() -> bool:
	return buffs["herbal_tea"] > 0.0


func hand_scale() -> float:
	return 1.0 if _paused() else body.hands()


func sprint_drain() -> float:
	if _paused():
		return 1.0
	return quick.drain() * (float(Catalog.FOOD["spiced_jerky"]["sprint_drain"]) if buffs["spiced_jerky"] > 0.0 else 1.0)


func tac_recover() -> float:
	if _paused():
		return 1.0
	return quick.breath() * (float(Catalog.FOOD["spiced_jerky"]["tac_recover"]) if buffs["spiced_jerky"] > 0.0 else 1.0)


func stamina_regen() -> float:
	var scale := 1.0
	if _paused():
		return scale
	if buffs["hearty_stew"] > 0.0:
		scale *= float(Catalog.FOOD["hearty_stew"]["stamina_regen"])
	return scale * body.breath() * quick.breath() * (1.0 if quick.no_pain() else wounds.breath(_calm())) * lerpf(Needs.WEAK_BREATH, 1.0, needs.strength())


func aim_sway() -> float:
	if _paused():
		return 1.0
	var sway := body.sway() + wounds.shakes(_calm()) * (QuickItems.NUMB_SHAKES if quick.no_pain() else 1.0) + quick.shakes()
	if buffs["herbal_tea"] > 0.0:
		sway *= float(Catalog.FOOD["herbal_tea"]["aim_sway"])
	return sway


func badge_rows() -> Array:
	var rows: Array = [] if _paused() else quick.badge_rows()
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


## What is wrong with them, worst first: [words, how bad from 0 to 2].
func wound_rows() -> Array:
	var rows: Array = []
	if _paused():
		return rows
	if bleeding:
		var cure := "    %s bandage, %d left" % [_aid_key(), satchel.bandages] if satchel.bandages > 0 else "    crouch and keep still"
		rows.append(["Pressing on the wound" if wounds.pressed > 0.0 and wrap_left <= 0.0 else "Bleeding" + cure, 2])
	if wounds.lame():
		rows.append(["Splinted leg" if wounds.splint else "Broken leg" + ("    %s splint" % _aid_key() if can_splint() else ""), 0 if wounds.splint else 1])
	var stage := wounds.stage()
	if stage != Wounds.Stage.NONE:
		rows.append([Wounds.WORDS[stage] + ("    %s antibiotics" % _aid_key() if satchel.antibiotics > 0 else ""), 2 if stage >= Wounds.Stage.BURNING else 1])
	return rows


## How they feel, in a word, or "".
func body_words() -> String:
	return "" if _paused() else body.words()


func hint_words() -> String:
	if _paused():
		return ""
	if wrap_left > 0.0:
		return "" if aid == "adrenaline" else "Sprint or fire to stop"
	if bleeding and satchel.bandages > 0:
		return ""  # Said beside the wound, and nothing else matters now.
	if _news_left > 0.0 and _news != "":
		return _news
	if _near_campfire() and _can_cook_any():
		return "[F] Cook %s    hold to pick a meal" % Catalog.label(next_dish())
	if can_sew():
		return "[F] Sew %s    %s" % [_next_sewn()["label"], sew_words()]
	if can_smoke():
		return "[F] Smoke %d Raw Meat into Jerky" % SMOKES
	var next := next_meal()
	if next != "" and (_hint_left > 0.0 or needs.strength() < 1.0):
		if not helps(next, satchel.picked):
			return "%s  x%d    %s    hold for the next" % [Catalog.label(next), satchel.count(next), enough_words(next)] if satchel.picked and _hint_left > 0.0 else ""
		return "[F] %s %s  x%d    hold for the next" % ["Drink" if Catalog.is_drink(next) else "Eat", Catalog.label(next), satchel.count(next)]
	if next_aid() == "bandage":  # Anything else is said beside the wound.
		return "%s Field Bandage  x%d" % [_aid_key(), satchel.bandages]
	return ""


## The same for whoever plays with a controller, where all of it is on the gadget wheel.
func hint_told() -> String:
	var words := hint_words()
	if not Controller.in_hand():
		return words
	return words.replace("[F]", "[Hold Left]").trim_suffix("    hold for the next").trim_suffix("    hold to pick a meal")


## What brings up first aid. A controller has it on the gadget wheel.
func _aid_key() -> String:
	return "[Hold Left]" if Controller.in_hand() else "[H]"


func wants_wrap_key() -> bool:
	if wrap_left > 0.0:
		return false
	match next_aid():
		"": return false
		"bandage": return bleeding or fall_left > 0.0 or _medkits() < 1 or player.health >= player.max_health
	return player.health >= FAINT or _medkits() < 1


## What a wound needs most of what they have: one of AIDS, or "".
func next_aid() -> String:
	if bleeding and satchel.bandages > 0:
		return "bandage"
	if can_splint():
		return "splint"
	if wounds.bite > 0.0 and satchel.antibiotics > 0:
		return "pills"
	return "bandage" if satchel.bandages > 0 else ""


## A splint is a bandage and some straight scrap.
func can_splint() -> bool:
	return wounds.lame() and not wounds.splint and satchel.bandages > 0 and _scrap() >= Wounds.SPLINT_SCRAP


func _purse() -> Node:
	var purse: Variant = world.get("trading") if world else null
	return purse if is_instance_valid(purse) else null


func _scrap() -> int:
	return _purse().scrap if _purse() else 0


# Hits, landings and combat

func on_hurt(amount: float) -> void:
	if amount >= BLEED_FROM and player and player.health > 0.0:
		bleeding = true
		wounds.stop_bleeding()
	if wrap_left > 0.0 and aid != "adrenaline":
		cancel_wrap()
	if player and player.health > 0.0 and not _paused() and played >= EASY_FOR and wounds.spared <= 0.0 and wounds.bite <= 0.0 \
			and randf() < bite_chance * SkillTrees.modifier("bite_mult") and player.hit_by_infected():
		bitten()
	# Somebody frozen stiff is hurt worse. It goes the way of bleeding, which a server counts too.
	if player and player.health > 0.0 and body.frail() > 0.0 and not _paused():
		player.bleed(amount * body.frail())


func on_land(approach: float) -> void:
	if player and player.ride_safe_land or _paused():
		return
	if approach >= HARD_FALL:
		fall_left = FALL_SLOW
		# A hard landing hurts. The first stretch of a new life still only slows.
		if played >= EASY_FOR and player:
			player.bleed(minf((approach - HARD_FALL) * FALL_HURT, FALL_HURT_MOST))
			_play(Sounds.land_hard())
	# Soft Landing, the skill, is worth some height as well.
	if played >= EASY_FOR and approach >= Wounds.BREAKS_AT * SkillTrees.modifier("landing_mult") / sqrt(maxf(SkillTrees.modifier("fall_slow_mult"), 0.25)):
		break_leg()
	elif approach >= HARD_FALL and wounds.lame():
		player.bleed(Wounds.BREAK_HURTS * 0.5)
		_play(Sounds.wrap())


## Something infected has got its teeth into them.
func bitten() -> void:
	if wounds.bite > 0.0:
		return
	wounds.infect()
	_stage = Wounds.Stage.BITTEN
	_tell("" if satchel.antibiotics > 0 else "Bitten. Clinics and pharmacies have antibiotics, a bandage buys time")
	save()


func break_leg() -> void:
	wounds.break_leg()
	player.bleed(Wounds.BREAK_HURTS)
	player.feel_break()
	_tell("" if can_splint() else "Your leg is broken. A splint takes a bandage and %d scrap" % Wounds.SPLINT_SCRAP)
	save()


func _tell(words: String, seconds := NEWS_FOR) -> void:
	_news = words
	_news_left = seconds


# Treating, for whoever does it: the player, a friend, a bed, or somebody at a base who knows how

## "bleeding", "leg" or "bite", worst first. A leg in a splint and a bite that is only dressed count
## too, since a bed or a medic can do more for them.
func injuries() -> Array[String]:
	var found: Array[String] = []
	if bleeding:
		found.append("bleeding")
	if wounds.bite > 0.0:
		found.append("bite")
	if wounds.lame():
		found.append("leg")
	return found


## What it takes to treat one of them by hand: {"bandage", "scrap", "antibiotics"}.
static func treatment(injury: String) -> Dictionary:
	match injury:
		"bleeding": return {"bandage": 1}
		"leg": return {"bandage": 1, "scrap": Wounds.SPLINT_SCRAP}
		"bite": return {"antibiotics": 1}
	return {}


func can_pay(injury: String) -> bool:
	var plan := treatment(injury)
	return not plan.is_empty() and satchel.bandages >= int(plan.get("bandage", 0)) and satchel.antibiotics >= int(plan.get("antibiotics", 0)) and _scrap() >= int(plan.get("scrap", 0))


## Takes it out of the pack, for somebody else's wound.
func pay(injury: String) -> bool:
	if not can_pay(injury):
		return false
	var plan := treatment(injury)
	if plan.has("scrap"):
		_purse().spend_scrap(plan["scrap"])
	if plan.has("bandage"):
		satchel.take_bandage()
	if plan.has("antibiotics"):
		satchel.take_antibiotics()
	save()
	return true


func pay_back(injury: String) -> void:
	var plan := treatment(injury)
	satchel.add_bandages(int(plan.get("bandage", 0)))
	satchel.add_antibiotics(int(plan.get("antibiotics", 0)))
	if plan.has("scrap") and _purse():
		_purse().add_scrap(plan["scrap"])
	save()


## What others are told of the wounds, see wounds.gd. 0 with none.
func told() -> int:
	return 0 if _paused() else wounds.told(bleeding) | quick.told()


## For the gadget wheel: [what it would do, whether it can].
func aid_state() -> Array:
	if wants_wrap_key():
		var next := next_aid()
		var idle: bool = next == "bandage" and not bleeding and fall_left <= 0.0 and player.health >= player.max_health and (wounds.bite <= 0.0 or wounds.dressed)
		if not idle:
			return [{"bandage": "Let go to bandage", "splint": "Let go to splint the leg", "pills": "Let go to take antibiotics"}[next], _hands_free()]
	elif _medkits() > 0 and wrap_left <= 0.0 and player.health < player.max_health:
		return ["Let go to use a medkit", _hands_free()]
	return ["Nothing to treat" if injuries().is_empty() and player.health >= player.max_health else "Nothing to treat it with", false]


func do_aid() -> void:
	if wants_wrap_key():
		start_wrap()
	elif _medkits() > 0:
		world.logistics.use_item(world.logistics.pack, world.logistics.pack.find("medkit"))


## Treat it, whoever pays. A leg gets a splint, or with `fully` it is mended. False with no such injury.
func treat(injury: String, fully := false) -> bool:
	if injury not in injuries():
		return false
	SkillTrees.practise("treat")
	match injury:
		"bleeding":
			_close_wound()
		"leg":
			if fully:
				wounds.mend_leg()
			elif wounds.splint:
				return false
			else:
				wounds.splint = true
		"bite":
			wounds.cure()
			_stage = Wounds.Stage.NONE
	_news_left = 0.0
	_play(Sounds.wrap_done())
	save()
	return true


## A night's rest: wounds close and bones mend. It does nothing for a bite.
func rested() -> void:
	bleeding = false
	fall_left = 0.0
	wounds.stop_bleeding()
	wounds.mend_leg()
	save()


func wants_rest() -> bool:
	return bleeding or wounds.lame()


## A medkit has what a bandage has, and more.
func on_medkit() -> void:
	if bleeding or wounds.bite > 0.0:
		SkillTrees.practise("treat")
	_close_wound()


## The bleeding stops, and a bite under the same bandage is dressed with it.
func _close_wound() -> void:
	bleeding = false
	fall_left = 0.0
	wounds.stop_bleeding()
	wounds.dressed = wounds.bite > 0.0


func on_respawn() -> void:
	bleeding = false
	wounds.clear()
	_stage = Wounds.Stage.NONE
	_news_left = 0.0


func on_revived() -> void:
	wounds.helped_up()
	_stage = wounds.stage()


func on_sprint_or_fire() -> void:
	if wrap_left > 0.0 and aid != "adrenaline":
		cancel_wrap()


func on_death() -> void:
	_drop_combat_states()
	quick.drop()
	bleeding = false
	wrap_left = 0.0
	fall_left = 0.0


# Food

## It is given in any case. Whoever offers food to be taken asks satchel.full() first.
func grant(id: String, n: int = 1) -> void:
	satchel.add(id, n)
	_hint_left = HINT_FOR


func grant_bandage(n: int = 1) -> int:
	return satchel.add_bandages(n)


func grant_antibiotics(n: int = 1) -> int:
	return satchel.add_antibiotics(n)


## Nothing is used up that would do nothing.
func eat(id: String) -> bool:
	if Catalog.is_food(id) and satchel.count(id) > 0 and not helps(id):
		_play(Sounds.deny())
		_tell(enough_words(id), 3.0)
		return false
	if not Catalog.is_food(id) or not satchel.take(id):
		_play(Sounds.deny())
		return false
	_apply_food(id)
	if player and player.has_method("act"):
		player.act("consume")
	_play(Sounds.drink() if Catalog.is_drink(id) else Sounds.eat())
	save()
	return true


## Whether it would do the player any good now. `asked` when they chose it themselves: then what it
## does besides, such as to warm or to heal, is reason enough with a full stomach too.
func helps(id: String, asked := true) -> bool:
	if needs.hungry() and Catalog.feeds(id) or needs.thirsty() and Catalog.quenches(id):
		return true
	if not asked or not Catalog.is_food(id):
		return false
	if Catalog.FOOD[id].has("burst") and burst_left <= 0.0 and player and player.health < player.max_health - 1.0:
		return true
	if buffs.has(id) and Catalog.seconds(id) > 0.0 and buffs[id] <= 0.0:
		return true
	return chill >= _warms(id) and _warms(id) > 0.0 or body.heat >= COOLING and _cools(id)


## Why it is not eaten.
func enough_words(id: String) -> String:
	return "You're not thirsty" if Catalog.is_drink(id) else "You're full"


static func _warms(id: String) -> float:
	return {"herbal_tea": 0.25, "hearty_stew": 0.15}.get(id, 0.0)


static func _cools(id: String) -> bool:
	return Catalog.fills(id).y >= 25.0 and id != "herbal_tea"


## For the gadget wheel, which has no hint to show first: [what it would do, whether it can].
func wheel_state() -> Array:
	if _near_campfire() and _can_cook_any():
		return ["Let go to cook %s" % Catalog.label(next_dish()), _hands_free()]
	if can_sew():
		return ["Let go to sew %s" % _next_sewn()["label"], _hands_free()]
	if can_smoke():
		return ["Let go to smoke meat into jerky", _hands_free()]
	var next := next_meal(true)
	if next == "":
		return ["Nothing to eat or drink", false]
	if not helps(next):
		return [enough_words(next), false]
	return ["Let go to %s %s" % ["drink" if Catalog.is_drink(next) else "eat", Catalog.label(next)], _hands_free()]


func eat_chosen(asked := false) -> bool:
	var next := next_meal(asked)
	if next == "":
		_play(Sounds.deny())
		return false
	return eat(next)


## What [F] is for now. On the wheel it is `asked` for: there nobody can pick another, so what only
## warms, cools, heals or strengthens comes up by itself once nothing else is of use.
func next_meal(asked := false) -> String:
	var next := satchel.suggest(Needs.FULL - needs.food, Needs.FULL - needs.water)
	if next == "" or satchel.picked or helps(next, false):
		return next
	for id in satchel.have():
		if helps(id, false):
			return id
	if asked and not helps(next):
		for id in satchel.have():
			if helps(id):
				return id
	return next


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
	return _gulps() + Catalog.most("canteen") - satchel.count("canteen")


func _gulps() -> int:
	return ceili((Needs.FULL - needs.water) / Catalog.DRINK) if needs.thirsty() else 0


## So many drinks out of a barrel: for the thirst first, and the rest into the canteen.
func drink(count: int) -> void:
	if count <= 0:
		return
	var now := mini(count, _gulps())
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
	return needs.thirsty() or satchel.count("canteen") < Catalog.most("canteen")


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


## What was given comes back, because it could not be used, or it comes out of a pantry.
func give_back(id: String, n := 1) -> void:
	if n <= 0:
		return
	if id == Catalog.RAW or id == Catalog.MEAT:
		if is_instance_valid(satchel.larder):
			satchel.larder.set(id, int(satchel.larder.get(id)) + n)
			satchel.larder.save()
	elif id == Catalog.FISH:
		if satchel.creel:
			satchel.creel.fillets += n
			satchel.creel.save()
	else:
		satchel.add(id, n)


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
	serve(id)
	return true


## A meal is done. It is given however much somebody carries, since what went into it weighed as much.
func serve(id: String) -> void:
	satchel.add(id, 1)
	_hint_left = HINT_FOR
	_play(Sounds.cook())
	save()


func use_field(asked := false) -> bool:
	if _near_campfire() and _cook_next() or sew() or smoke():
		return true
	return eat_chosen(asked)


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
	chill -= _warms(id)
	if _cools(id):
		body.heat = maxf(0.0, body.heat - COOLING)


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
	var next := next_aid()
	var idle: bool = not bleeding and fall_left <= 0.0 and player.health >= player.max_health and (wounds.bite <= 0.0 or wounds.dressed)
	if next == "" or next == "bandage" and idle:
		_play(Sounds.deny())
		return false
	aid = next
	aid_time = float(AIDS[aid]) / maxf(SkillTrees.modifier("heal_mult"), 0.05)
	wrap_left = aid_time
	_play(Sounds.wrap())
	if player and player.has_method("act"):
		player.act("consume" if aid == "pills" else "wrap", wrap_left)
	return true


## Something of quick_items.gd, which has checked that it may.
func begin(id: String, seconds: float, motion: String) -> void:
	aid = id
	aid_time = seconds
	wrap_left = seconds
	quick._play(QuickItems.sound_of(id))
	if player.has_method("act"):
		player.act(motion, seconds)


func aid_words() -> String:
	return AID_WORDS.get(aid, QuickItems.words_of(aid))


func cancel_wrap() -> void:
	if wrap_left <= 0.0:
		return
	wrap_left = 0.0
	if player and player.get("humanoid") and player.humanoid.get("actions"):
		player.humanoid.actions.cancel("consume" if aid == "pills" else QuickItems.act_of(aid))
	_play(Sounds.deny())


func _tick_bleed(delta: float) -> void:
	if not bleeding or player == null:
		return
	if wounds.clot(delta / SkillTrees.modifier("bleed_mult"), _keeps_still(), _running()):
		bleeding = false
		wounds.stop_bleeding()
		return
	player.bleed(Wounds.BLEEDS * delta * SkillTrees.modifier("bleed_mult"))
	_drip -= delta
	if _drip <= 0.0 and player.is_inside_tree():
		_drip = randf_range(DRIPS.x, DRIPS.y)
		CombatFx.bleed_drop(player, player.global_position + Vector3.UP * 0.9)


## Low, not moving, and with both hands to spare.
func _keeps_still() -> bool:
	return wrap_left <= 0.0 and not _firing() and (player.net_crouching or player.net_prone) and player.is_on_floor() and player.velocity.length() < 0.4


func _tick_wounds(delta: float) -> void:
	wounds.tick(delta)
	var stage := wounds.stage()
	if stage == Wounds.Stage.DYING:
		player.bleed(Wounds.EBBS * delta)
	if stage == _stage:
		return
	_stage = stage
	if satchel.antibiotics > 0 and stage != Wounds.Stage.NONE:
		_tell("")  # What to press is said beside the wound.
	elif stage == Wounds.Stage.FEVER:
		_tell("The bite is infected. Antibiotics cure it, herbal tea eases it")
	elif stage == Wounds.Stage.BURNING:
		_tell("You are burning up. Find antibiotics at a clinic or pharmacy")
	elif stage == Wounds.Stage.DYING:
		_tell("You are dying of the bite. Only antibiotics help now")


func _tick_wrap(delta: float) -> void:
	if wrap_left <= 0.0:
		return
	# With the backpack open a click is no shot.
	if aid != "adrenaline" and (_sprinting() or _firing()) and _hands_free():
		cancel_wrap()
		return
	wrap_left = maxf(wrap_left - delta, 0.0)
	if wrap_left > 0.0:
		quick.work(aid, delta)
		return
	if QuickItems.is_one(aid):
		quick.done(aid)
		return
	match aid:
		"splint":
			if can_splint() and _purse().spend_scrap(Wounds.SPLINT_SCRAP) and satchel.take_bandage():
				treat("leg")
		"pills":
			if satchel.take_antibiotics():
				treat("bite")
				_tell("That will do it. The fever goes down")
		_:
			if not satchel.take_bandage():
				return
			_close_wound()
			player.heal(WRAP_HEAL)
			_play(Sounds.wrap_done())
			save()


func _tick_fall(delta: float) -> void:
	fall_left = maxf(fall_left - delta, 0.0)


## After a run the breath comes back with the stamina. Quiet unless they were spent.
func _tick_breath(delta: float) -> void:
	_breath_wait = maxf(_breath_wait - delta, 0.0)
	if player == null or player.brawl == null or _paused():
		return
	var pool: float = player.brawl.max_stamina()
	var left: float = float(player.brawl.stamina) / maxf(pool, 1.0)
	var spent: bool = left < 0.72 or bool(player.brawl.winded)
	if spent:
		_was_spent = true
	if not _was_spent or _breath_wait > 0.0:
		if left > 0.96:
			_was_spent = false
		return
	_breath_wait = lerpf(1.15, 2.4, left)
	_play(Sounds.breath(1.0 - left))
	if left > 0.96:
		_was_spent = false


func _tick_burst(delta: float) -> void:
	if burst_left <= 0.0 or player == null:
		return
	var step := minf(delta, burst_left)
	player.heal(burst_rate * step)
	burst_left -= step


# The cold and the heat

func _tick_body(delta: float) -> void:
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		_look_around()
	_around.running = _running()
	_around.hot_drink = buffs["herbal_tea"] > 0.0
	_around.hot_meal = buffs["hearty_stew"] > 0.0
	_around.lining = lining
	body.tick(delta, _around, EASY_CHILL if played < EASY_FOR else 1.0)


## A few times a second is enough: a roof does not come and go.
func _look_around() -> void:
	var spot := _spot()
	_around.air = air_here() + FIRE_HEAT * Wildfire.glow_at(spot.x, spot.z)
	_around.rain = _rain()
	_around.fire = 1.0 if _near_campfire() else 0.0
	_around.roof = _under_roof() if forced_shelter < 0 else forced_shelter == 1
	_around.room = NAN
	_around.water = 0.0
	_around.dogs = 0.0
	var sky: Node = _atmosphere
	_around.wind = sky.weather.wind().length() if sky and sky.weather else 0.0
	blizzard = _climate.blizzard_intensity if _climate else 0.0
	if not _around.roof:
		_around.fire *= 1.0 - BLOWN_OUT * blizzard
	if forced_powered == 1:
		_around.room = HEATED
	elif zone and zone.has_method("is_underground") and zone.is_underground(spot):
		_around.room = DEEP
	if world == null:
		return
	# With the stove on, the home of a base is warm whether or not it has power.
	var homes: Variant = world.get("player_bases")
	if _around.roof and is_instance_valid(homes) and homes.home_near(spot):
		_around.room = HEATED
	if world.has_method("_ridden"):
		var ride: Node3D = world._ridden()
		if ride and CABS.has(String(ride.get("vehicle_class"))):
			_around.room = CAB
	var sea: Variant = world.get("water")
	if is_instance_valid(sea) and is_instance_valid(sea.get("swimmer")) and sea.swimmer.swimming():
		_around.water = 1.0
		_around.room = NAN
	var life: Variant = world.get("wildlife")
	if is_instance_valid(life) and life.get("crew") != null and life.crew.has_method("warmth"):
		_around.dogs = clampf(life.crew.warmth(), 0.0, 1.0)


## Degrees Celsius of the open air where the player is.
func air_here() -> float:
	if not is_nan(forced_air):
		return forced_air
	if zone == null or player == null:
		return 14.0
	var spot := _spot()
	return Climate.temperature(spot.x, spot.z)


## In world metres.
func _spot() -> Vector3:
	return zone.to_local(player.global_position) if zone and player and player.is_inside_tree() else Vector3.ZERO


## Sewing is done by the light of a fire, with nothing better to do there.
func can_sew() -> bool:
	return (lining < Fur.PIECES.size() or leather < Fur.LEATHER.size()) and _near_campfire() and not _next_sewn().is_empty()


func _next_sewn() -> Dictionary:
	return Fur.next(lining, leather, satchel.larder.pelts) if is_instance_valid(satchel.larder) else {}


func sew_words() -> String:
	var parts := PackedStringArray()
	for row: Array in _next_sewn()["uses"]:
		var label: String = Fur.Goods.PELTS[row[0]]["label"] if Fur.Goods.PELTS.has(row[0]) else "Pelt"
		parts.append("%d %s%s" % [row[1], label, "s" if row[1] > 1 else ""])
	return ", ".join(parts)


func sew() -> bool:
	if not can_sew():
		return false
	var made := _next_sewn()
	for row: Array in made["uses"]:
		satchel.larder.hand_over(row[0], row[1])
	if made["leather"]:
		leather += 1
	else:
		lining += 1
	_play(Sounds.wrap_done())
	save()
	return true


## Thin strips over the smoke: less of a meal than a roast, but it weighs next to nothing on a long way.
func can_smoke() -> bool:
	return is_instance_valid(satchel.larder) and satchel.larder.raw_meat >= SMOKES and _near_campfire()


func smoke() -> bool:
	if not can_smoke():
		return false
	satchel.larder.hand_over("raw", SMOKES)
	satchel.add("spiced_jerky", JERKY)
	_play(Sounds.wrap_done())
	save()
	return true


func _rain() -> float:
	if forced_rain >= 0.0:
		return forced_rain
	return _climate.rain_intensity if _climate else 0.0


func _near_campfire() -> bool:
	if forced_campfire >= 0:
		return forced_campfire == 1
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
	var query := PhysicsRayQueryParameters3D.create(from, from + up * 8.0, 0xFFFFFFFF & ~(1 << 12))
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty()


# Body scales

func _apply_body() -> void:
	if player == null:
		return
	if player.brawl:
		player.brawl.regen_scale = stamina_regen()
	if player.camera_rig:
		player.camera_rig.aim_sway = aim_sway()
	if player.humanoid:
		player.humanoid.limp = limp()


func _drop_combat_states() -> void:
	wrap_left = 0.0
	if player and player.brawl:
		player.brawl.regen_scale = 1.0
	if player and player.camera_rig:
		player.camera_rig.aim_sway = 0.0


# World helpers

func _can_cook_any() -> bool:
	return next_dish() != ""


## The best that can be cooked now, `stored` being what is at hand besides.
func next_dish(stored := {}) -> String:
	var stock := satchel.stock()
	for id: String in stored:
		var part := Catalog.ANY_MEAT if id == Catalog.RAW or id == Catalog.MEAT else id
		stock[part] = int(stock.get(part, 0)) + int(stored[id])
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
	return {"satchel": satchel.pack_state(), "buffs": buffs.duplicate(), "chill": chill, "heat": body.heat, "soak": body.soak, "lining": lining, "leather": leather, "wounds": wounds.pack_state(), "quick": quick.pack_state(), "bleeding": bleeding, "played": roundf(played), "needs": needs.pack_state(), "picked": _picked}


func load_state(data: Dictionary) -> void:
	satchel.load_state(data.get("satchel"))
	needs.load_state(data.get("needs"))
	wounds.load_state(data.get("wounds"))
	quick.load_state(data.get("quick"))
	bleeding = data.get("bleeding") == true
	_stage = wounds.stage()
	_picked = {}
	if data.get("picked") is Dictionary:
		for where: Variant in data["picked"]:
			if where is String and ClanPass.number(data["picked"][where]):
				_picked[where] = data["picked"][where]
	var kept: Variant = data.get("buffs")
	if kept is Dictionary:
		for id in Catalog.IDS:
			buffs[id] = maxf(float(kept.get(id, 0.0)), 0.0)
	chill = _number(data, "chill", 0.0, 1.0)
	body.heat = _number(data, "heat", 0.0, 1.0)
	body.soak = _number(data, "soak", 0.0, 1.0)
	lining = int(_number(data, "lining", 0.0, Fur.PIECES.size()))
	leather = int(_number(data, "leather", 0.0, Fur.LEATHER.size()))
	# A save from before this was counted is one of somebody who knows their way about.
	played = _number(data, "played", 0.0, 1e9, 0.0 if data.is_empty() else EASY_FOR)
	if buffs["hearty_stew"] > 0.0:
		_raise_stew()
	else:
		_clear_stew()


static func _number(data: Dictionary, key: String, least: float, most: float, otherwise := 0.0) -> float:
	var kept: Variant = data.get(key)
	return clampf(float(kept), least, most) if (kept is float or kept is int) and is_finite(kept) else otherwise


func save() -> bool:
	_save_wait = SAVE_EVERY
	return Save.write(pack_state())


func restore() -> void:
	load_state(Save.read())
