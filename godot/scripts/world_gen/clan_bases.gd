extends Node3D
## Clan bases, and the night siege they bring on themselves.
##
## Five walled yards that a clan can claim at a terminal. Throwing the breaker gives a base full
## power: floodlights, the Clan Stash and a weapon bench. It also makes it the brightest and
## loudest thing for a hundred metres. Nothing here spawns, moves or steers a zombie. Every lamp,
## fire, generator and bench only reports to WorldStimuli what it really gives off, zombie.gd
## makes of that what it makes of any noise or light, and what comes to look finds the fences,
## the door, the glass and the generator in its way. A blackout stops all of it in the same
## moment, and whoever then keeps still and low is hard to find.
##
## Each player's own game keeps the claims and the stash made in it, in user://clan_bases.json.
## Friends on the relay tell each other what they hold, so everyone sees the same lights and the
## one game that runs the zombies hears the same generators. A world server does the same for all
## who are in it, see coop/outpost_desk.gd. Several may hold a base there, each in their own game,
## and it has power as long as one of them has thrown its breaker.
##
## This node lies over the zone, so a place in here is a place in world metres.

## Somebody took or gave up a base, or threw a breaker. `markers` has it.
signal changed

const Aim := preload("res://scripts/aim_use.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")
const Look := preload("res://scripts/world_gen/clan_base_mesh.gd")
const Spots := preload("res://scripts/world_gen/no_fake_props/spots.gd")
const Generator := preload("res://scripts/world_gen/clan_base_generator.gd")
const Stash := preload("res://scripts/world_gen/clan_base_stash.gd")
const Benches := preload("res://scripts/world_gen/clan_base_benches.gd")
const Terminal := preload("res://scripts/world_gen/clan_base_terminal.gd")
const Garage := preload("res://scripts/world_gen/base_garage.gd")
const CleanPower := preload("res://scripts/world_gen/base_clean_power.gd")
const Hud := preload("res://scripts/world_gen/clan_base_hud.gd")
const Foundry := preload("res://scripts/world_gen/base_foundry.gd")
const Fortifications := preload("res://scripts/world_gen/base_fortifications/base_fortifications.gd")
const Dressing := preload("res://scripts/world_gen/clan_base_props/base_dressing.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Kind := WorldStimuli.Kind
const Phase := WorldAtmosphere.Phase

const SAVE := "user://clan_bases.json"
const REACH := 1.9
## How far each thing carries by itself. WorldStimuli makes more of the light after dark.
const FLOOD_GLOW := 75.0
const LAMP_GLOW := 30.0
const FIRE_GLOW := 28.0
const BESIDE_POWER := 5.0  # Metres: a floodlight this near sends them to the generator.
const GENERATOR_HUM := 55.0
const BENCH_NOISE := 22.0
const PULSE := 0.4  # Seconds between two reports.
const HEEDED := 260.0  # Nobody awake is further from a player than this, so nobody could notice.
const YARD := 20.0  # From the middle, everything within the walls.
const QuietSave := preload("res://scripts/quiet_save.gd")
const LIGHTS_NEAR := 120.0
const DRAWN_NEAR := 220.0
const STIRS_NEAR := 145.0  # WorldPerfCuller puts the yards away before this.
const SHELL_SEEN := 1200.0
const DETAIL_SEEN := 240.0
const RAISE_SECONDS := 2.4
## What is left of how far a zombie makes someone out in a blacked-out base at midnight.
const LYING_LOW := 0.3
const STANDING_STILL := 0.6

## Dawn Survived.
const DAWN_XP := 240
const WATCH_FROM := 0.2  # The base has to be up by this much of the night,
const WATCH_NEEDS := 0.6  # and held for this much of it, so a clock that jumps earns nothing.
const WATCH_NEAR := 90.0
const WATCH_AWAY := 20.0
const SAID_EVERY := 4.0

## Where the claims are kept. A check points this somewhere else before the world is made.
static var save_path := SAVE

var _parts: Array = []  # What asks for the key by itself.
var _own := Aim.Asker.new(_tick_own, func() -> String: return prompt.offered())
var bases: Array[Dictionary] = []
var hud: Hud
var prompt: LootHud
var stash: Stash
var benches: Benches
var terminal: Terminal
var garage: Garage
var clean_power: CleanPower
var foundry: Foundry
var fortifications: Fortifications
var dressing: Dressing
## The night being held: {base, held, last, away}, or empty.
var watch: Dictionary = {}

var _marks: Array[Dictionary] = []
## Something near the player moves by itself, so present() is wanted in every frame.
var stirs := true
var _zone: Node3D
var _player: CharacterBody3D
var _no_fake: Node3D
var _landmarks: Node3D
var _bodies: Array[Node3D] = []
var _friends: Dictionary[int, Dictionary] = {}  # peer -> {base index: {tag, tint, power}}
var _seconds := 0.0
var _pulse_at := 0.0  # When the next report is due, by WorldStimuli's own clock.
var _say_wait := 0.0
var _said_any := false
var _inside := -1
var _welcomed := -1
var _signature := {"light": 0.0, "noise": 0.0}
var _night := Vector2(20.0, 9.0)  # The hour it falls, and how many hours it lasts.
var _watch_spent := false


func setup(zone: Node3D, player: CharacterBody3D, no_fake: Node3D, landmarks: Node3D) -> void:
	name = "ClanBases"
	_zone = zone
	_player = player
	_no_fake = no_fake
	_landmarks = landmarks


func _ready() -> void:
	global_transform = _zone.global_transform
	hud = Hud.new()
	add_child(hud)
	prompt = LootHud.new()
	add_child(prompt)
	prompt.name = "ClanPrompt"
	_night = _night_hours()
	for i in Sites.SITES.size():
		bases.append(_raise(i))
	stash = Stash.new()
	stash.setup(_zone, _player)
	stash.clan = self
	stash.stash_path = save_path
	add_child(stash)
	benches = Benches.new()
	benches.setup(_zone, _player)
	benches.clan = self
	add_child(benches)
	terminal = Terminal.new()
	terminal.setup(_player)
	terminal.confirmed.connect(func(i: int, tag: String, tint: int) -> void: claim(i, tag, tint))
	terminal.released.connect(release)
	add_child(terminal)
	garage = Garage.new()
	garage.setup(self, _player)
	add_child(garage)
	clean_power = CleanPower.new()
	clean_power.setup(self, _player)
	add_child(clean_power)
	foundry = Foundry.new()
	foundry.setup(self, _player)
	add_child(foundry)
	fortifications = Fortifications.new()
	fortifications.setup(self, _zone, _player, _landmarks)
	add_child(fortifications)
	dressing = Dressing.new()
	dressing.setup(self, _player)
	add_child(dressing)
	for body in find_children("*", "StaticBody3D", true, false):
		_bodies.append(body)
	load_claims()
	if dressing:
		dressing.restore()


func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.remove_meta(&"exposure")


# Asking

func base_count() -> int:
	return bases.size()


func index_of(id: StringName) -> int:
	for i in bases.size():
		if bases[i]["id"] == id:
			return i
	return -1


func claimed(i: int) -> bool:
	return i >= 0 and i < bases.size() and String(bases[i]["tag"]) != ""


## Claimed in this game, and not by a friend.
func is_mine(i: int) -> bool:
	return i >= 0 and i < bases.size() and not (bases[i]["mine"] as Dictionary).is_empty()


func powered(i: int) -> bool:
	return claimed(i) and bool(bases[i]["power"])


## It has power, and nobody there needs the generator for it.
func runs_quiet(i: int) -> bool:
	if not powered(i) or is_mine(i) and bool(bases[i]["mine"]["power"]) and not _own_quiet(i):
		return false
	return _friends.values().all(func(held: Dictionary) -> bool: return not held.has(i) or not held[i]["power"] or held[i].get("quiet", false))


func _own_quiet(i: int) -> bool:
	return clean_power != null and clean_power.quiet(i)


## A place in the yard of a base, in world metres.
func spot_of(i: int, local: Vector3) -> Vector3:
	return bases[i]["frame"] * local


## The base whose walls stand round this place in world metres, or -1.
func base_at(spot: Vector3) -> int:
	for i in bases.size():
		var here: Vector3 = (bases[i]["frame"] as Transform3D).affine_inverse() * spot
		if absf(here.x) < Sites.HALF.x + 0.6 and absf(here.z) < Sites.HALF.y + 0.6 and here.y > -3.0 and here.y < 16.0:
			return i
	return -1


## How many metres the light and the noise made in this base carry right now.
func signature(i: int) -> Dictionary:
	return WorldStimuli.signature(to_global(bases[i]["at"]), YARD)


## For every map and the compass. All five, whether anyone holds them or not. Worked out only when
## something changes, as the maps ask every frame.
func markers() -> Array[Dictionary]:
	return _marks


func _mark() -> void:
	var found: Array[Dictionary] = []
	for i in bases.size():
		var base := bases[i]
		var held := claimed(i)
		var flag: Dictionary = dressing.flag_of(i) if dressing else {}
		found.append({
			"at": Vector2(base["at"].x, base["at"].z), "name": base["name"], "tag": base["tag"], "claimed": held, "power": powered(i),
			"tint": flag.get("primary", Look.TINTS[base["tint"]]) if held else Pins.CLAN,
			"second": flag.get("secondary", Look.TINTS[base["tint"]]) if held else Pins.CLAN,
			"emblem": flag.get("emblem", "shield") if held else "",
			"status": "[%s]  %s" % [base["tag"], "POWER ON" if powered(i) else "BLACKOUT"] if held else "UNCLAIMED",
		})
	_marks = found
	changed.emit()


# Claiming and power

## Among friends a base is held by one of them. In a shared world a stranger's banner keeps nobody out.
func may_claim(i: int) -> bool:
	return is_mine(i) or not claimed(i) or Net.using_dedicated


## Take a base, or change the tag and the colours of one already held.
func claim(i: int, tag: String, tint := 0) -> bool:
	tag = Terminal.clean_tag(tag)
	if i < 0 or i >= bases.size() or tag == "" or not may_claim(i):
		return false
	var fresh := not is_mine(i)
	bases[i]["mine"] = {"tag": tag, "tint": clampi(tint, 0, Look.TINTS.size() - 1), "power": false if fresh else bool(bases[i]["mine"]["power"])}
	_settle(i)
	_keep()
	if fresh:
		_raise_banner(i)
		hud.announce("%s CLAIMED" % String(bases[i]["name"]).to_upper(), "[%s] flies here now. The breaker is unlocked." % tag, "gold")
	return true


func release(i: int) -> void:
	if not is_mine(i):
		return
	bases[i]["mine"] = {}
	if clean_power:
		clean_power.clear(i)
	if dressing:
		dressing.clear(i)
	_settle(i)
	_keep()
	hud.announce("%s GIVEN UP" % String(bases[i]["name"]).to_upper(), "The banner is down and the power is off", "off")


## Throw the breaker. Off is off in this very moment: the lamps, the hum and what zombies make of
## them. `why` is "trip" when the generator was beaten down.
func set_power(i: int, on: bool, why := "") -> bool:
	if not claimed(i) or powered(i) == on:
		return false
	if is_mine(i) and bool(bases[i]["mine"]["power"]) != on:
		bases[i]["mine"]["power"] = on
	# What friends hold is kept by their games, which say so to everyone. One is enough for light,
	# and it takes them all to make it dark.
	if not (on and is_mine(i)):
		var peers := _friends.keys().filter(func(peer: int) -> bool: return _friends[peer].has(i) and bool(_friends[peer][i]["power"]) != on)
		for peer: int in peers:
			_friends[peer][i]["power"] = on
			if peer == peers[0] or not Net.using_dedicated:  # A server passes it on to all of them.
				Net.send_to(peer, {"t": "ow_base_flip", "i": i, "on": on, "why": why})
			if on:
				break
	_settle(i)
	_keep()
	_announce_power(i, on, why)
	return true


func _announce_power(i: int, on: bool, why: String) -> void:
	if on:
		hud.announce("FULL POWER", "Floodlights, Clan Stash and bench are live. So is the noise.", "on")
	elif why == "trip":
		hud.announce("GENERATOR TRIPPED", "%s is dark. Reset the breaker." % bases[i]["name"], "off")
	else:
		hud.announce("BLACKOUT", "Lights and generator are dead. Stay low and keep quiet.", "gold")


func toggle_power(i: int) -> bool:
	return set_power(i, not powered(i))


## Give up every base and empty the stash, on disk as well.
func wipe() -> void:
	for i in bases.size():
		bases[i]["mine"] = {}
		if clean_power:
			clean_power.clear(i)
		_settle(i)
	_friends.clear()
	watch = {}
	_watch_spent = false
	stash.stash.clear()
	stash.supplies = {"ammo": 0, "armor": 0, "meds": 0}
	if garage:
		garage.wipe()
	foundry.reset()
	if fortifications:
		fortifications.reset()
	if dressing:
		dressing.wipe()
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


# Work out who holds a base, and make it look and sound like it.
func _settle(i: int) -> void:
	var base := bases[i]
	var was_on: bool = powered(i)
	var now: Dictionary = base["mine"]
	if now.is_empty():
		var peers := _friends.keys()
		peers.sort()
		for peer: int in peers:
			if _friends[peer].has(i):
				now = _friends[peer][i]
				break
	base["tag"] = now.get("tag", "")
	base["tint"] = now.get("tint", 0)
	var theirs: Array = _friends.values().filter(func(held: Dictionary) -> bool: return held.has(i) and bool(held[i]["power"])).map(func(held: Dictionary) -> Dictionary: return held[i])
	base["power"] = now.get("power", false) or not theirs.is_empty()
	var on := powered(i)
	(base["generator"] as Generator).run(on and not runs_quiet(i))
	Look.set_breaker(base["breaker"], on)
	Look.set_terminal(base["terminal"], on, claimed(i), Look.TINTS[base["tint"]])
	_light(i)
	var banner: Node3D = base["banner"]
	if claimed(i):
		var flag: Dictionary = dressing.flag_of(i) if dressing else {}
		Look.dress_banner(banner, base["tag"], flag.get("primary", Look.TINTS[base["tint"]]), String(flag.get("emblem", "shield")), flag.get("secondary", Look.TINTS[base["tint"]]))
	if base["hoist"] and (base["hoist"] as Tween).is_valid():
		(base["hoist"] as Tween).kill()
	(banner.get_node(^"Cloth") as Node3D).visible = claimed(i)
	(banner.get_node(^"Cloth") as Node3D).position.y = Look.FLOWN if claimed(i) else Look.FURLED
	if clean_power:
		clean_power._paint(i)
	if benches:
		benches.relight()
	if garage:
		garage.relight()
	if dressing:
		dressing.refresh(i)
	_mark()
	if was_on and not on:
		_fall_silent(i)
	elif on:
		_pulse_at = 0.0


func _fall_silent(i: int) -> void:
	for lamp: Node3D in bases[i]["floods"] + bases[i]["lamps"]:
		WorldStimuli.silence(lamp)
	WorldStimuli.silence(bases[i]["generator"])
	WorldStimuli.silence(bases[i]["terminal"])
	# Nothing stays open without power.
	if benches and benches.ui_open() and _inside == i:
		benches.close_ui()
	if stash and stash.ui_open() and stash._open_i == i:
		stash.close_ui()


func _raise_banner(i: int) -> void:
	var cloth := (bases[i]["banner"] as Node3D).get_node(^"Cloth") as Node3D
	cloth.position.y = Look.FURLED
	var hoist := create_tween()
	hoist.tween_property(cloth, "position:y", Look.FLOWN, RAISE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bases[i]["hoist"] = hoist


# The key

func ui_open() -> bool:
	return terminal.is_open() or stash.ui_open() or benches.ui_open() or foundry.ui_open() or (garage != null and garage.ui_open()) or (clean_power != null and clean_power.ui_open()) or (fortifications != null and fortifications.ui_open()) or (dressing != null and dressing.ui_open())


func offered() -> String:
	for words: String in [prompt.offered(), stash.offered(), benches.offered(), foundry.offered(), garage.offered() if garage else "", clean_power.offered() if clean_power else "", fortifications.offered() if fortifications else "", dressing.offered() if dressing else ""]:
		if words != "":
			return words
	return ""


const WITHIN := 90.0  # Metres round a base in which any part of it could be asked for.

var _asks := true


## Every frame. `free` says that nothing else wants the key just now.
func tick(free: bool, key: String, pressed: bool) -> void:
	if terminal.is_open():
		if pressed and not terminal.is_typing():
			terminal.close()
		free = false
		pressed = false
	if _parts.is_empty():
		_parts = [stash, benches, garage, clean_power, foundry, fortifications, dressing].filter(is_instance_valid)
	# From out here nothing in any of them is in reach.
	var here := to_local(_player.global_position)
	var near := bases.any(func(base: Dictionary) -> bool: return here.distance_squared_to(base["at"]) < WITHIN * WITHIN)
	if not near and not _asks:
		return
	_asks = near
	free = free and near
	# They stand close together. Each knows its own prompt, and only the one aimed at is asked.
	if _parts.any(_open):
		for part: Node in _parts:
			part.tick(_open(part), key, pressed)
		prompt.offer("", "")
		return
	Aim.choose(_parts + [_own], free, key, pressed)


static func _open(part: Node) -> bool:
	return part.has_method("ui_open") and part.ui_open()


## The breaker and the terminal.
func _tick_own(free: bool, key: String, pressed: bool) -> void:
	var look := Aim.new(_player)
	if free:
		for i in bases.size():
			look.thing([&"breaker", i], bases[i]["breaker"])
			look.thing([&"terminal", i], bases[i]["terminal"])
	var found: Array = look.take() if look.best != null else [&"", -1]
	var i: int = found[1]
	match found[0]:
		&"breaker":
			if not claimed(i):
				prompt.offer(key, "Breaker locked. Claim the base at the terminal", Pins.CLAN)
				return
			prompt.offer(key, "Throw Breaker: Blackout" if powered(i) else "Throw Breaker: Full Power")
			if pressed:
				toggle_power(i)
				prompt.offer("", "")
		&"terminal":
			if not may_claim(i):
				prompt.offer(key, "Held by [%s]" % bases[i]["tag"], Look.TINTS[bases[i]["tint"]])
				return
			prompt.offer(key, "Clan Terminal" if is_mine(i) else "Claim %s" % bases[i]["name"])
			if pressed:
				terminal.open_for(i, bases[i]["name"], bases[i]["tag"] if is_mine(i) or not claimed(i) else "", bases[i]["tint"], is_mine(i), "" if is_mine(i) else bases[i]["tag"])
				prompt.offer("", "")
		_:
			prompt.offer("", "")


## The player stands at a terminal, whatever they look at.
func by_terminal() -> bool:
	var spot := to_local(_player.global_position)
	var i := base_at(spot)
	return i >= 0 and spot.distance_to(spot_of(i, Sites.TERMINAL)) < REACH


# Every frame

func present(delta: float) -> void:
	_seconds += delta
	var night: float = _zone.atmosphere.get_light_trigger_factor()
	WorldStimuli.darkness = night
	var here := to_local(_player.global_position)
	stirs = false
	for i in bases.size():
		var base := bases[i]
		var gap := here.distance_to(base["at"])
		stirs = stirs or gap < STIRS_NEAR
		var lit: bool = gap < LIGHTS_NEAR and powered(i)
		if lit != base["lit"] or lit and absf(night - float(base["night"])) > 0.01:
			_light(i)
		if gap < DRAWN_NEAR:
			(base["generator"] as Generator).animate(delta)
			if claimed(i):
				Look.wave_banner(base["banner"], _seconds + i * 2.0)
	if garage:
		garage.present(delta)
	if clean_power:
		clean_power.present(delta)
	if WorldStimuli.now() >= _pulse_at:
		_pulse_at = WorldStimuli.now() + PULSE
		_report()
	foundry.present(delta)
	if fortifications:
		fortifications.present(delta)
	if dressing:
		dressing.present(delta)
	_inside = base_at(here)
	_mind_hud()
	_player.set_meta(&"exposure", exposure())
	_tick_watch(delta)
	_tick_friends(delta)


func _light(i: int) -> void:
	var base := bases[i]
	var on := powered(i)
	var night: float = _zone.atmosphere.get_light_trigger_factor()
	var near := to_local(_player.global_position).distance_to(base["at"]) < LIGHTS_NEAR
	base["lit"] = on and near
	base["night"] = night
	for pole: Node3D in base["floods"]:
		Look.set_floodlight(pole, on, night, near)
	for lamp: Node3D in base["lamps"]:
		Look.set_lamp(lamp, on, night, near)
	if garage:
		garage.relight()


## Tell WorldStimuli what every base gives off. Each lamp and each engine for itself, from where
## it stands, so what comes to look goes to that very lamp.
func _report() -> void:
	for i in bases.size():
		var middle := to_global(bases[i]["at"])
		if not _heeded(middle):
			continue
		if powered(i):
			var power: Node3D = bases[i]["generator"]
			for pole: Node3D in bases[i]["floods"]:
				var glow := WorldStimuli.sound(Kind.GLOW, pole.global_position, FLOOD_GLOW, pole)
				if glow and power.running and pole.global_position.distance_to(power.global_position) < BESIDE_POWER:
					glow.goal = power.global_position  # Or they would stand under it, a step from what feeds it.
			for lamp: Node3D in bases[i]["lamps"]:
				WorldStimuli.sound(Kind.GLOW, lamp.global_position - Vector3.UP * lamp.position.y, LAMP_GLOW, lamp)
			var engine: Node3D = bases[i]["generator"]
			if engine.running:
				WorldStimuli.sound(Kind.HUM, engine.global_position, GENERATOR_HUM, engine)
			if benches.ui_open() and _inside == i:
				WorldStimuli.sound(Kind.TOOLS, to_global(spot_of(i, Sites.BENCH)), BENCH_NOISE, bases[i]["terminal"])
		# A fire shows whether the breaker is up or not.
		for fire: Node3D in get_tree().get_nodes_in_group(&"campfires"):
			if fire.get("lit") == true and fire.global_position.distance_to(middle) < YARD + 10.0:
				WorldStimuli.sound(Kind.GLOW, fire.global_position, FIRE_GLOW, fire)


func _heeded(at: Vector3) -> bool:
	if _player.global_position.distance_to(at) < HEEDED:
		return true
	var friends: Variant = get_parent().get("remotes")
	if friends is Dictionary:
		for friend: Variant in friends.values():
			if is_instance_valid(friend) and friend.global_position.distance_to(at) < HEEDED:
				return true
	return false


func _mind_hud() -> void:
	if _inside < 0 or _player.dying:
		hud.hide_base()
		if _inside < 0:
			_welcomed = -1
		return
	if not claimed(_inside):
		hud.hide_base()
		if _welcomed != _inside:
			hud.announce(String(bases[_inside]["name"]).to_upper(), "Nobody holds it. The terminal is inside.", "gold")
		_welcomed = _inside
		return
	_welcomed = _inside
	_signature = signature(_inside)
	var part: float = watch["held"] if not watch.is_empty() and watch["base"] == _inside else -1.0
	var bank := clean_power.charge_of(_inside) if clean_power and int(bases[_inside].get("battery", 0)) > 0 else -1.0
	var quiet := runs_quiet(_inside)
	hud.show_base("%s  [%s]" % [bases[_inside]["name"], bases[_inside]["tag"]], _signature["light"], _signature["noise"], powered(_inside), part, bank, quiet)


## How much of their usual range zombies make the player out from. 1 is as ever; only lying low in
## a claimed base with its lights out, after dark, makes it any less.
func exposure() -> float:
	if _inside < 0 or not claimed(_inside) or powered(_inside):
		return 1.0
	var given_away := signature(_inside)
	if given_away["light"] > 0.0 or given_away["noise"] >= Hud.LOUD_FROM or Variants.pace_of(_player) > 6.0:
		return 1.0
	return lerpf(1.0, LYING_LOW if Variants.creeping(_player) else STANDING_STILL, WorldStimuli.darkness)


## The floating origin moved. The solid parts have to be there in this very step.
func shift_world(_by: Vector3) -> void:
	if not is_inside_tree():
		return
	global_transform = _zone.global_transform
	force_update_transform()
	# Parts that were rebuilt or taken away since are gone for good.
	_bodies = _bodies.filter(is_instance_valid)
	for body in _bodies:
		if body.is_inside_tree():
			body.force_update_transform()
	if fortifications:
		fortifications.shift_world(_by)


# Dawn Survived

static func _night_hours() -> Vector2:
	var from := 12.0
	while WorldAtmosphere.phase_at(from) != Phase.NIGHT and from < 36.0:
		from += 0.02
	var to := from
	while WorldAtmosphere.phase_at(to) == Phase.NIGHT and to < from + 24.0:
		to += 0.02
	return Vector2(from, to - from)


## 0 at nightfall and 1 at first light.
func night_part(hour: float) -> float:
	return fposmod(hour - _night.x, 24.0) / _night.y


func _tick_watch(delta: float) -> void:
	var sky: WorldAtmosphere = _zone.atmosphere
	if sky.get_phase() != Phase.NIGHT:
		_watch_spent = false
		if not watch.is_empty():
			var done := watch
			watch = {}
			if sky.get_phase() == Phase.DAWN and done["held"] >= WATCH_NEEDS:
				_survive(done["base"])
		return
	var part := night_part(sky.time_of_day)
	if watch.is_empty():
		var i := _held_nearby()
		if i >= 0 and part <= WATCH_FROM and not _watch_spent:
			watch = {"base": i, "held": 0.0, "last": part, "away": 0.0}
			hud.announce("DAWN WATCH", "Hold %s under full power until first light" % bases[i]["name"], "gold")
		return
	if not powered(watch["base"]):
		_lose_watch("The power went out")
		return
	watch["away"] = 0.0 if _near_base(watch["base"]) else watch["away"] + delta
	if watch["away"] > WATCH_AWAY:
		_lose_watch("You left %s" % bases[watch["base"]]["name"])
		return
	watch["held"] += clampf(part - watch["last"], 0.0, 0.05)
	watch["last"] = part


func _held_nearby() -> int:
	for i in bases.size():
		if powered(i) and _near_base(i):
			return i
	return -1


func _near_base(i: int) -> bool:
	return not _player.dying and to_local(_player.global_position).distance_to(bases[i]["at"]) < WATCH_NEAR


func _lose_watch(why: String) -> void:
	watch = {}
	_watch_spent = true  # One try each night.
	hud.announce("DAWN WATCH LOST", why, "off")


func _survive(i: int) -> void:
	Career.note_dawn(DAWN_XP)
	hud.announce("DAWN SURVIVED", "%s held through the night   +%d XP" % [bases[i]["name"], DAWN_XP], "on")
	prompt.toast("Dawn Survived  +%d XP" % DAWN_XP, Look.GREEN)


# Friends on the relay

func _shares() -> bool:
	return Net.is_online() and (Net.using_dedicated or not Net.peers.is_empty())


## What this game holds: [base, tag, colour, power, whether that needs no generator].
func pack() -> Array:
	var rows: Array = []
	for i in bases.size():
		var mine: Dictionary = bases[i]["mine"]
		if not mine.is_empty():
			rows.append([i, mine["tag"], mine["tint"], 1 if mine["power"] else 0, 1 if _own_quiet(i) else 0])
	return rows


func _tick_friends(delta: float) -> void:
	for peer: int in _friends.keys():
		if not Net.peers.has(peer):
			accept(peer, [])
			_friends.erase(peer)
	_say_wait -= delta
	if _say_wait <= 0.0:
		_say_wait = SAID_EVERY
		_say()


func _say() -> void:
	if not _shares():
		return
	var rows := pack()
	if rows.is_empty() and not _said_any:
		return
	_said_any = not rows.is_empty()
	Net.send({"t": "ow_bases", "b": rows})


## A friend says what they hold.
func accept(from: int, payload: Variant) -> void:
	if payload is not Array:
		return
	var held := {}
	for row: Variant in (payload as Array).slice(0, bases.size()):
		if row is not Array or row.size() < 4 or row[1] is not String:
			continue
		if row[0] is not float and row[0] is not int or row[2] is not float and row[2] is not int or row[3] is not float and row[3] is not int:
			continue
		var i := int(row[0])
		var tag := Terminal.clean_tag(row[1])
		if i >= 0 and i < bases.size() and tag != "":
			held[i] = {"tag": tag, "tint": clampi(int(row[2]), 0, Look.TINTS.size() - 1), "power": int(row[3]) == 1, "quiet": row.size() > 4 and row[4] is float and row[4] == 1.0 or row.size() > 4 and row[4] is int and row[4] == 1}
	var before: Dictionary = _friends.get(from, {})
	if held == before:
		return
	_friends[from] = held
	for i in bases.size():
		if held.get(i) != before.get(i):
			_settle(i)


## A friend threw a breaker of ours, or whoever runs the zombies saw a generator go down.
## `spot` is where the friend stands, in world metres.
func accept_flip(data: Dictionary, spot: Vector3, from_keeper: bool) -> void:
	if data.get("i") is not float and data.get("i") is not int:
		return
	var i := int(data["i"])
	if not is_mine(i):
		return
	var trip: bool = from_keeper and data.get("why") is String and data["why"] == "trip"
	if trip or spot.distance_to(spot_of(i, Sites.BREAKER)) < REACH + 2.0:
		set_power(i, data.get("on") == true and not trip, "trip" if trip else "")


## The world server says that somebody threw a breaker of ours, or that the infected beat the
## generator down there. It has told everyone else.
func obey(data: Dictionary) -> void:
	if data.get("i") is not float and data.get("i") is not int or data.get("on") is not bool or not is_mine(int(data["i"])):
		return
	var i := int(data["i"])
	var was := powered(i)
	bases[i]["mine"]["power"] = data["on"]
	if data["on"] == false:
		for held: Dictionary in _friends.values():
			if held.has(i):
				held[i]["power"] = false
	_settle(i)
	_keep()
	if powered(i) != was:
		_announce_power(i, data["on"], str(data.get("why", "")))


# Keeping

func _keep() -> void:
	save_claims()
	_say_wait = SAID_EVERY
	_say()


func _slot_key() -> String:
	return stash._slot_key().replace("stash:", "bases:")


## The stash lives in the same file under a key of its own, so each leaves the other's alone.
func save_claims() -> void:
	var blob := stash._read_file()
	var held := {}
	var kits := {}
	for i in bases.size():
		var base: Dictionary = bases[i]
		if not (base["mine"] as Dictionary).is_empty():
			held[String(base["id"])] = base["mine"]
		if clean_power:
			kits[String(base["id"])] = clean_power.pack_of(i)
	blob[_slot_key()] = held
	blob[_power_key()] = kits
	if dressing:
		blob[_dress_key()] = dressing.pack()
	if not QuietSave.put(save_path, JSON.stringify(blob, "\t"), false):
		push_warning("Could not save the clan bases")


func _power_key() -> String:
	return stash._slot_key().replace("stash:", "power:")


func _dress_key() -> String:
	return stash._slot_key().replace("stash:", "dress:")


func load_claims() -> void:
	var blob: Dictionary = stash._read_file()
	var held: Variant = blob.get(_slot_key(), {})
	var kits: Variant = blob.get(_power_key(), {})
	var dressed: Variant = blob.get(_dress_key(), {})
	for i in bases.size():
		bases[i]["mine"] = {}
		var row: Variant = held.get(String(bases[i]["id"])) if held is Dictionary else null
		if row is Dictionary:
			var tag := Terminal.clean_tag(str(row.get("tag", "")))
			var tint: Variant = row.get("tint", 0)
			if tag != "":
				bases[i]["mine"] = {"tag": tag, "tint": clampi(int(tint), 0, Look.TINTS.size() - 1) if tint is float or tint is int else 0, "power": row.get("power") == true}
		_settle(i)
		if clean_power:
			clean_power.unpack(i, kits.get(String(bases[i]["id"])) if kits is Dictionary else null)
	if garage:
		garage.load_state()
		garage.apply_all()
	if dressing:
		dressing.unpack(dressed)


# Raising

func _raise(i: int) -> Dictionary:
	var site := Sites.SITES[i]
	var frame := Sites.frame_of(_zone.field, site)
	var at := frame.origin
	var root := Node3D.new()
	root.name = String(site["id"]).to_pascal_case()
	root.position = at
	add_child(root)
	var b := Sites.build(_zone.field, site)
	for part: int in [PoiBuilder.DRAW_SKYLINE, PoiBuilder.DRAW_SHELL, PoiBuilder.DRAW_DETAIL]:
		var tier := PoiStreamer._make_tier(b, part)
		for piece in tier.get_children():
			if piece is MeshInstance3D:
				piece.visibility_range_end = DETAIL_SEEN if part == PoiBuilder.DRAW_DETAIL else SHELL_SEEN
		root.add_child(tier)
	var solids := PoiStreamer._make_solids(b)
	for body: Node in solids.get_children():
		body.add_to_group(&"step_concrete")
	root.add_child(solids)
	for k in b.openings.size():
		if b.openings[k]["kind"] != &"sealed":
			_no_fake.fit(site["pad"], b.openings[k], Transform3D(Basis.IDENTITY, at), k)
	for row in Sites.fence_parts():
		_no_fake.put_fence(site["pad"], &"plank", Sites.PAINT[site["id"]][5], Sites.on_ground(frame, row[0]), Sites.on_ground(frame, row[1]), row[2])
	if site["id"] == &"watchtower" and _landmarks:
		var foot := Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(Sites.TOWER.x - 2.14, 0, Sites.TOWER.z))
		_landmarks.add_ladder(&"clan_watchtower", frame * foot, Sites.TOWER.y, Vector3(0, Sites.TOWER.y, -1.3))
	if site["id"] == &"farmhouse" and _landmarks:
		for row in Spots.STEP_LADDERS:
			var stand := Transform3D(Basis(Vector3.UP, Spots.yaw_of(row[0], row[3])), Places.stand([site["pad"], Spots.from_pad(row[0], row[1], row[2]).x, Spots.from_pad(row[0], row[1], row[2]).y]))
			_landmarks.add_step_ladder(&"farm_step", stand)
	return _fit_out(site, root, frame, at)


func _fit_out(site: Dictionary, root: Node3D, frame: Transform3D, at: Vector3) -> Dictionary:
	var yard := Node3D.new()
	yard.name = "Yard"
	yard.basis = frame.basis
	root.add_child(yard)
	var breaker := Look.breaker()
	breaker.position = Sites.BREAKER
	yard.add_child(breaker)
	var desk := Look.terminal()
	desk.position = Sites.TERMINAL
	yard.add_child(desk)
	var banner := Look.banner()
	banner.position = Sites.BANNER
	yard.add_child(banner)
	var floods: Array[Node3D] = []
	for spot in Sites.FLOODS:
		var pole := Look.floodlight()
		pole.position = Vector3(spot.x, 0, spot.y)
		# Out over the wall, and a little towards the nearer corner.
		pole.rotation.y = atan2(-signf(spot.x), -0.55 * signf(spot.y))
		yard.add_child(pole)
		floods.append(pole)
	var lamps: Array[Node3D] = []
	for spot in Sites.LAMPS:
		var lamp := Look.lamp()
		lamp.position = spot
		yard.add_child(lamp)
		lamps.append(lamp)
	var engine := Generator.new()
	engine.position = Sites.GENERATOR
	engine.rotation.y = PI * 0.5
	yard.add_child(engine)
	var i := bases.size()
	engine.tripped.connect(func() -> void: set_power(i, false, "trip"))
	return {
		"id": site["id"], "name": site["name"], "pad": site["pad"], "at": at, "frame": frame, "root": root,
		"breaker": breaker, "terminal": desk, "banner": banner, "floods": floods, "lamps": lamps, "generator": engine,
		"mine": {}, "tag": "", "tint": 0, "power": false, "hoist": null, "lit": false, "night": 0.0,
		"solar": 0, "wind": 0, "battery": 0, "charge": 0.0,
	}
