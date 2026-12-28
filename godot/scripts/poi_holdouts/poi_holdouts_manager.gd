extends Node3D
## In-world CoD-style holdouts at the major open-world POIs and the road checkpoints.
##
## A grounded generator stands in each live place. [E] fires it up: a hum, a warm worklight,
## then escalating waves of human-scale zombies and infected hounds or wolves press the
## building. Between waves there is a short breather. Each wave pays cash; finishing the
## holdout also drops an unlocked high-impact supply crate beside the generator. After that the
## place rests for this player, see holdout_rest.gd.
##
## In a shared world everybody at the generator holds it together. Whoever runs the zombies runs
## the waves too, see holdout_rules.gd, and this follows along: it tells the player how it goes,
## pays them, and gives them a crate of their own. Alone, or in a world from before this, the
## player's own game keeps the holdout. This node lies over the zone, so a place in here is
## a place in world metres.

const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const MeshKit := preload("res://scripts/poi_holdouts/holdout_mesh.gd")
const Rules := preload("res://scripts/poi_holdouts/holdout_rules.gd")
const Sounds := preload("res://scripts/poi_holdouts/holdout_sounds.gd")
const Hud := preload("res://scripts/poi_holdouts/holdout_hud.gd")
const Loot := preload("res://scripts/poi_holdouts/holdout_loot.gd")
const Rest := preload("res://scripts/poi_holdouts/holdout_rest.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Ways := preload("res://scripts/poi_holdouts/holdout_ways.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")

const REACH := 3.2
const CRATE_REACH := 2.4
const HOLD_RANGE := 38.0
const LEAVE_RANGE := 52.0
const WARN_AT := 0.75  # Of that. From here the screen says to turn back.
const STAND_EVERY := 0.15
const BETWEEN := 8.0
const WAVES := 4
const RESTOCK := 3  # Magazines after each wave but the last.
const HUM_RADIUS := 58.0
const LIGHT_RANGE := 22.0
const TOUGHNESS := {Zombie.Kind.WALKER: 3.0, Zombie.Kind.RUNNER: 2.4, Zombie.Kind.BRUTE: 13.0}
const PACE := {Zombie.Kind.WALKER: 2.15, Zombie.Kind.RUNNER: 3.55, Zombie.Kind.BRUTE: 1.85}

const SIGN_EVERY := 1.0
const PATIENCE := 2.5  # Seconds. A world from before this never answers.

enum Phase { IDLE, LIVE, BREAK, DONE }

var host: Node
var zone: Node3D
var player: Node3D
var hud: Hud
var _stand_wait := 0.0
var phase := Phase.IDLE
var wave := 0
var waves_total := WAVES
var active := -1
var cash_paid := 0
var last_cash := 0
var crate_open := false
var crate_loot: Array[Array] = []
var fast := false
var pack: Array = []
var infected: Array = []
var views: Array[Node3D] = []
var sites: Array[Vector3] = []

## The holdouts of the shared world, while this game is the one that runs its zombies.
var rules := Rules.new()
var rest := Rest.new()
var ways := Ways.new()  # For the holdout that this game keeps for itself.

var _pads: Array[StringName] = []  # What each site is called in `rest`.
var _sign_wait := 0.0
var _world_hit: Callable
var _heard: Array = []  # What there is in the shared world, as Rules.pack() tells it.
var _following := false  # The holdout at `active` is one of those.
var _left := 0
var _fought := 0  # The last wave that this player was there for.
var _me := 0  # Who we were in the world that heard our hello.
var _teller := 0  # Who runs the zombies, on the relay.
var _knows := false  # They answered.
var _hush := 0.0
var _asked := -1  # The generator we asked them to start.
var _ask_wait := 0.0
var _offer := ""
var _break_left := 0.0
var _clock := 0.0
var _hum_wait := 0.0
var _next_id := 92000
var _crate: Node3D
var _flood: OmniLight3D
var _hum: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var dice := RandomNumberGenerator.new()


static func boot(owner_play: Node, world: Node3D, who: Node3D) -> Node3D:
	var made := new()
	made.setup(owner_play, world, who)
	return made


func setup(owner_play: Node, world: Node3D, who: Node3D) -> void:
	name = "PoiHoldouts"
	host = owner_play
	zone = world
	player = who
	dice.randomize()
	rules.setup(owner_play, world)


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	hud = Hud.new()
	add_child(hud)
	_raise_sites()
	_flood = OmniLight3D.new()
	_flood.name = "HoldoutWorkLight"
	_flood.light_color = Color("FFE3A3")
	_flood.light_energy = 0.0
	_flood.omni_range = LIGHT_RANGE
	_flood.shadow_enabled = false
	_flood.visible = false
	add_child(_flood)
	_hum = _voice3d("HoldoutHum")
	_voice = _voice3d("HoldoutVoice")
	if player:
		_world_hit = player.match_hit
		player.match_hit = _on_player_hit


func _exit_tree() -> void:
	if player and player.match_hit == _on_player_hit:
		player.match_hit = _world_hit
	_silence()


func _process(delta: float) -> void:
	_follow()
	_clock += delta
	_tick_shared(delta)
	if _following:
		if phase == Phase.LIVE:
			_pulse_stimuli()
	elif phase == Phase.LIVE:
		_watch_wave()
		_keep_targets()
		_tend_wave(delta)
		_pulse_stimuli()
	elif phase == Phase.BREAK:
		_break_left -= delta
		if _break_left <= 0.0:
			_begin_wave(wave + 1)
	if phase != Phase.IDLE and not _following:
		_check_leave()
	_tell_standing(delta)
	_tell_rests(delta)
	_paint()


func tick(free: bool, key: String, pressed: bool) -> void:
	if hud == null:
		return
	if not free or player == null or zone == null:
		hud.offer("", "")
		_offer = ""
		return
	var words := _offer_words()
	if words == "":
		if not _say_rest():
			hud.offer("", "")
		_offer = ""
		return
	hud.offer(key, words)
	_offer = words
	if pressed:
		_use()


func offered() -> String:
	return hud.offered() if hud else ""


## Whether there is a generator or a crate here to use.
func wants_key() -> bool:
	return player != null and zone != null and _offer_words() != ""


func site_count() -> int:
	return Sites.count()


func generator_at(i: int) -> Vector3:
	return sites[i] if i >= 0 and i < sites.size() else Vector3.INF


func crate_at() -> Vector3:
	if _crate == null or not is_instance_valid(_crate):
		return Vector3.INF
	return to_local(_crate.global_position)


func running() -> bool:
	return phase == Phase.LIVE or phase == Phase.BREAK


func flood_lit() -> bool:
	if _flood == null or _flood.light_energy <= 1.0:
		return false
	if active < 0 or active >= views.size():
		return false
	var flood := views[active].get_node_or_null("Flood") as MeshInstance3D
	return flood != null and flood.material_override != null and (flood.material_override as StandardMaterial3D).emission_enabled


func humming() -> bool:
	return _hum != null and _hum.playing


func alive() -> int:
	if _following:
		return _left
	var n := 0
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			n += 1
	for beast: Variant in infected:
		if _beast_pressing(beast):
			n += 1
	return n


func owns(node: Node) -> bool:
	if node == null:
		return false
	for zombie: Variant in pack:
		if zombie == node:
			return true
	return false


func start(i: int, here: Vector3) -> bool:
	if i < 0 or i >= sites.size():
		return false
	if phase != Phase.IDLE and phase != Phase.DONE:
		return false
	if _flat(here, sites[i]) > REACH or rest.left(_pads[i]) > 0:
		return false
	if not Net.is_online():
		_start_alone(i)
	elif _runs_world():
		if not rules.start(i, here):
			return false
		_spread()
	elif _asked < 0:
		_asked = i
		_ask_wait = PATIENCE
		_send({"do": "start", "i": i}, 0 if Net.using_dedicated else _teller)
	return true


func _start_alone(i: int) -> void:
	_clear_crate()
	active = i
	wave = 0
	cash_paid = 0
	last_cash = 0
	crate_open = false
	crate_loot.clear()
	phase = Phase.LIVE
	_light_up(true)
	_play("crank")
	_begin_wave(1)
	if hud:
		hud.announce("HOLDOUT  ·  %s" % Sites.title_of(i).to_upper(), "Generator live. Hold the building.", "wave")


func open_crate(here: Vector3) -> bool:
	if _crate == null or crate_open:
		return false
	if _flat(here, crate_at()) > CRATE_REACH:
		return false
	crate_open = true
	_play("latch")
	_give_crate()
	if hud:
		hud.announce("SUPPLY CRATE OPEN", "Cash, kit and a rare find.", "clear")
	_clear_crate()
	if not running():
		_reset_idle()
	return true


func reset(why := "exit") -> void:
	if phase == Phase.IDLE and _crate == null:
		return
	_clear_pack()
	if not _following:
		_clear_crate()
	_following = false
	_light_up(false)
	_play("reset")
	if hud:
		hud.announce("HOLDOUT ENDED", {"exit": "The generator is quiet.", "left": "You left the generator."}.get(why, "Holdout complete."), "reset")
	_reset_idle()


func clear_wave() -> void:
	if _following:
		return
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.has_method("take_hit"):
			zombie.take_hit(999.0, Zombie.Zone.BODY)
	for beast: Variant in infected:
		if is_instance_valid(beast) and beast.has_method("take_hit") and beast.get("dead") != true:
			beast.take_hit(999.0, Zombie.Zone.BODY)
	_watch_wave()


# In a shared world

## On the relay one of the players does. The dedicated server has rules of its own.
func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and host != null and host.get("is_keeper") == true


## This game has just become the one that runs the zombies.
func take_over() -> void:
	if not Net.is_online():
		return
	rules.adopt(_heard)
	_spread()


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			if _runs_world():
				_send({"rows": rules.pack()}, from)
		"start":
			if not _runs_world() or not ClanPass.number(data.get("i")):
				return
			var body: Variant = host.remotes.get(from)
			if is_instance_valid(body) and not body.is_down() and rules.start(int(data["i"]), zone.to_local(body.global_position), 1.4):
				_spread()
		_:
			if data.get("rows") is Array and (Net.using_dedicated or not _runs_world() and int(host._keeper) in [0, from]):
				_knows = true
				_hear(data["rows"])


func _spread() -> void:
	var told := rules.pack()
	_send({"rows": told})
	_hear(told)


func _hear(told: Array) -> void:
	_heard = Rules.checked(told)
	for i in views.size():
		MeshKit.set_running(views[i], _is_running(i))
	if _is_running(_asked):
		_asked = -1


func _is_running(i: int) -> bool:
	return _is_told(i) or i >= 0 and i == active and phase != Phase.IDLE


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": "ow_hold", "op": "ow_hold"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller: int = int(host.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me:
		_me = me
		_teller = teller
		_asked = -1
		_knows = false
		rules.forget()
		_hear([])
		if me != 0:
			_send({"do": "hello"})
	elif teller != _teller:
		# Somebody else runs the zombies now. If their game knows nothing of this, it is over.
		_teller = teller
		_knows = false
		_hush = PATIENCE
		if teller != 0 and teller != me:
			_send({"do": "hello"}, teller)
	if _runs_world():
		_knows = true
		rules.between = 0.25 if fast else BETWEEN
		if rules.tick(delta, host._bodies().map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))):
			_spread()
	elif me != 0 and not _knows and not _heard.is_empty():
		_hush -= delta
		if _hush <= 0.0:
			_hear([])
	if _asked >= 0:
		_ask_wait -= delta
		if _ask_wait <= 0.0:
			var i := _asked
			_asked = -1
			if not _knows and not running() and player and _flat(zone.to_local(player.global_position), sites[i]) <= REACH:
				_start_alone(i)
	_break_left -= delta if _following else 0.0
	_keep_up()


## Whatever the shared holdout around this player does next.
func _keep_up() -> void:
	if player == null or zone == null or not _following and running():
		return
	var here := zone.to_local(player.global_position)
	var row: Array = []
	for each: Array in _heard:
		if _flat(here, sites[each[0]]) <= LEAVE_RANGE:
			row = each
	if row.is_empty() or _following and row[0] != active:
		if _following and running():
			reset("left" if _is_told(active) else "exit")
		_following = false
		return
	if not _following:
		if row[1] == Phase.DONE:
			return
		_following = true
		active = row[0]
		wave = 0
		_fought = 0
		cash_paid = 0
		last_cash = 0
		phase = Phase.IDLE
		_light_up(true)
		_play("crank")
		if hud:
			hud.announce("HOLDOUT  ·  %s" % Sites.title_of(active).to_upper(), "Generator live. Hold the building.", "wave")
	_left = row[3]
	if phase == row[1] and wave == row[2]:
		return
	wave = row[2]
	phase = row[1]
	match phase:
		Phase.LIVE:
			_fought = wave
			_play("sting")
			if hud:
				hud.announce("WAVE %d" % wave, "%s  ·  %d incoming" % [Sites.title_of(active), _left], "wave")
		Phase.BREAK:
			_break_left = row[4]
			if _fought == wave:
				_pay_wave(wave)
				_restock()
				_play("clear")
				if hud:
					hud.announce("WAVE %d CLEAR" % wave, _paid_words() + "   ·   reload and re-barricade", "clear")
		Phase.DONE:
			_following = false
			if _fought == wave:
				_pay_wave(wave)
				_play("clear")
				if _crate != null and not crate_open:
					# The one from last time was never opened.
					_give_crate()
				_finish()
			else:
				_reset_idle()


func _is_told(i: int) -> bool:
	return _heard.any(func(row: Array) -> bool: return row[0] == i)


func grounded(i: int) -> bool:
	if i < 0 or i >= views.size() or views[i] == null:
		return false
	return absf(views[i].position.y - sites[i].y) < 0.2


func human_scale() -> bool:
	for zombie: Variant in pack:
		if not is_instance_valid(zombie):
			continue
		if zombie.scale.distance_to(Vector3.ONE) > 0.01:
			return false
		if int(zombie.kind) == Zombie.Kind.BOSS:
			return false
		var hull := zombie.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if hull == null:
			hull = zombie.get("_hull") as CollisionShape3D
		if hull and hull.shape is CapsuleShape3D and not bool(zombie.get("crawling")):
			var tall := (hull.shape as CapsuleShape3D).height
			if tall < 1.5 or tall > 2.05:
				return false
	return true


func _raise_sites() -> void:
	sites.clear()
	views.clear()
	_pads.clear()
	for i in Sites.count():
		var at := Sites.stand_of(i)
		sites.append(at)
		_pads.append(Sites.pad_of(i))
		var view := MeshKit.generator()
		view.position = at
		view.rotation.y = Sites.yaw_of(i)
		add_child(view)
		views.append(view)
		MeshKit.set_running(view, false)


func _follow() -> void:
	if zone == null:
		return
	if global_transform != zone.global_transform:
		global_transform = zone.global_transform


func _offer_words() -> String:
	var here := zone.to_local(player.global_position)
	if _crate != null and not crate_open and _flat(here, crate_at()) <= CRATE_REACH:
		return "OPEN HIGH-IMPACT SUPPLY CRATE"
	var near := _nearest(here)
	if near < 0:
		return ""
	if phase == Phase.IDLE or phase == Phase.DONE:
		if near == active and phase == Phase.DONE and _crate != null:
			return "OPEN HIGH-IMPACT SUPPLY CRATE"
		return "START HOLDOUT GENERATOR" if rest.left(_pads[near]) == 0 else ""
	return ""  # Running. How it stands is at the top of the screen, wherever the player is.


## At a generator that has paid out: when it will again, and where to go until then.
func _say_rest() -> bool:
	if running():
		return false
	var here := zone.to_local(player.global_position)
	var near := _nearest(here)
	var wait := rest.left(_pads[near]) if near >= 0 else 0
	if wait == 0:
		return false
	var next := _next_ready(here)
	var other := "Next ready: %s, %.1f km" % [Sites.title_of(next), _flat(here, sites[next]) / 1000.0] if next >= 0 else ""
	hud.prompt.say("HOLDOUT DONE  ·  READY AGAIN IN %s" % Rest.words(wait).to_upper(), Hud.GOLD, other)
	return true


func _next_ready(here: Vector3) -> int:
	var best := -1
	var least := INF
	for i in sites.size():
		var gap := _flat(here, sites[i])
		if gap < least and rest.left(_pads[i]) == 0:
			least = gap
			best = i
	return best


## The sign over each generator.
func _tell_rests(delta: float) -> void:
	_sign_wait -= delta
	if _sign_wait > 0.0:
		return
	_sign_wait = SIGN_EVERY
	for i in views.size():
		var wait := rest.left(_pads[i])
		(views[i].get_node(^"Title") as Label3D).text = "HOLDOUT" if wait == 0 else "HOLDOUT\nREADY IN %s" % Rest.words(wait).to_upper()


## How the holdout stands, for as long as it lasts.
func _tell_standing(delta: float) -> void:
	_stand_wait -= delta
	if _stand_wait > 0.0 or player == null or zone == null:
		return
	_stand_wait = STAND_EVERY
	var words := ""
	var urgent := false
	var away := _flat(zone.to_local(player.global_position), sites[active]) if active >= 0 else INF
	if running() and away > LEAVE_RANGE * WARN_AT:
		words = "GO BACK TO THE GENERATOR  ·  %d m" % roundi(away)
		urgent = true
	elif phase == Phase.LIVE:
		words = "WAVE %d / %d  ·  %d LEFT" % [wave, waves_total, alive()]
	elif phase == Phase.BREAK:
		words = "WAVE %d CLEAR  ·  NEXT IN %d" % [wave, maxi(ceili(_break_left), 0)]
	elif phase == Phase.DONE and _crate != null and not crate_open and away <= LEAVE_RANGE:
		words = "OPEN THE SUPPLY CRATE"
	hud.follow("HOLDOUT  ·  %s" % Sites.title_of(active).to_upper() if words != "" else "", words, urgent)


func _use() -> void:
	var here := zone.to_local(player.global_position)
	if _crate != null and not crate_open and _flat(here, crate_at()) <= CRATE_REACH:
		open_crate(here)
		return
	var near := _nearest(here)
	if near < 0:
		return
	if phase == Phase.IDLE or (phase == Phase.DONE and _crate == null):
		start(near, here)


func _nearest(here: Vector3) -> int:
	var best := -1
	var gap := REACH
	for i in sites.size():
		var d := _flat(here, sites[i])
		if d <= gap:
			gap = d
			best = i
	return best


func _begin_wave(number: int) -> void:
	wave = number
	phase = Phase.LIVE
	ways.forget()
	_clear_pack()
	_spawn_wave(number)
	_play("sting")
	if hud:
		hud.announce("WAVE %d" % number, "%s  ·  %d incoming" % [Sites.title_of(active), _wave_count(number)], "wave")


func _wave_count(number: int) -> int:
	return mini(3 + number, 8)


func _spawn_wave(number: int) -> void:
	var count := _wave_count(number)
	var home := sites[active]
	for n in count:
		var local := Ways.open(active, Sites.way_in(active, n, count), zone, _where_all())
		var kind := Zombie.Kind.WALKER
		if number >= 4 and n == 0:
			kind = Zombie.Kind.BRUTE
		elif n % 3 == 0 and number >= 2:
			kind = Zombie.Kind.RUNNER
		_make_zombie(local, kind)
	if number >= 2:
		_spawn_infected(home, number >= 3)


func _make_zombie(local: Vector3, kind: int) -> void:
	var zombie := CharacterBody3D.new()
	zombie.name = "HoldoutZombie%d" % _next_id
	zombie.set_script(Zombie)
	zombie.arena_id = _next_id
	_next_id += 1
	zombie.kind = kind
	zombie.health = float(TOUGHNESS[kind])
	zombie.full_health = zombie.health
	zombie.chase_speed = float(PACE[kind])
	zombie.notice_range = 42.0
	zombie.lose_range = 64.0
	add_child(zombie)
	zombie.position = local
	zombie.home = to_global(local)
	zombie.home_range = HOLD_RANGE
	if zone and zone.get("nav_map") != null:
		zombie.nav_map = zone.nav_map
	if player:
		zombie.player = player
	pack.append(zombie)


func _spawn_infected(home: Vector3, wolves: bool) -> void:
	var wildlife := host.get_node_or_null("Wildlife") if host else null
	if wildlife == null or not wildlife.has_method("add_infected"):
		return
	var spots := 1 if not wolves else 2
	for n in spots:
		var out := Vector2.from_angle(float(n) * 2.2 + 1.1) * 12.0
		var at := home + Vector3(out.x, 0.0, out.y)
		at.y = Places.height_at(at.x, at.z)
		if Sites.is_post(active):
			at = Sites.way_in(active, Sites.POST_WAYS.size() - 1 - n, spots)
		at = Ways.open(active, at, zone, _where_all())
		var beast: Node3D = wildlife.add_infected(at, n == 0, float(n) * 1.4)
		if beast:
			beast.set_meta(&"holdout", true)
			infected.append(beast)


## Everyone in the wave who is still up.
func _pressing() -> Array:
	return pack.filter(func(zombie: Variant) -> bool: return is_instance_valid(zombie) and not zombie.dead) + infected.filter(_beast_pressing)


func _where_all() -> Array:
	return _pressing().map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))


func _tend_wave(delta: float) -> void:
	if phase == Phase.LIVE and player and not player.dying:
		ways.tend(delta, active, _pressing(), [zone.to_local(player.global_position)], zone)


func _watch_wave() -> void:
	if phase != Phase.LIVE:
		return
	if alive() > 0:
		return
	_pay_wave(wave)
	_play("clear")
	if wave >= waves_total:
		_finish()
		return
	phase = Phase.BREAK
	_restock()
	_break_left = 0.25 if fast else BETWEEN
	if hud:
		hud.announce("WAVE %d CLEAR" % wave, _paid_words() + "   ·   reload and re-barricade", "clear")


## Each site pays a wave once until it has rested.
func _pay_wave(number: int) -> void:
	last_cash = 0
	if rest.paid(_pads[active]) >= number:
		return
	rest.note(_pads[active], number)
	last_cash = Loot.wave_cash(number)
	cash_paid += last_cash
	_add_cash(last_cash, "Holdout")


func _paid_words() -> String:
	return "+$%d" % last_cash if last_cash > 0 else "Already paid here"


## Rounds for the next wave, so that a new player's pistol lasts to the end.
func _restock() -> void:
	if player == null or player.dying:
		return
	var got: Dictionary = player.add_ammo(RESTOCK)
	if got["amount"] > 0:
		hud.prompt.toast("+%d Rounds  ·  %s" % [got["amount"], Weapons.spec(got["weapon"]).get("label", "")], Color("8FE3C8"))


func _finish() -> void:
	var wait := rest.left(_pads[active])
	if wait > 0:
		# Somebody else started it, and this player was paid here not long ago.
		if hud:
			hud.announce("HOLDOUT HELD", "Already paid here   ·   pays you again in %s" % Rest.words(wait), "clear")
		_clear_crate()
		_reset_idle()
		return
	rest.note(_pads[active], Rest.HELD)
	last_cash = Loot.FINISH_CASH
	cash_paid += last_cash
	_add_cash(last_cash, "Holdout")
	phase = Phase.DONE
	_spawn_crate()
	_light_up(true)
	if hud:
		hud.announce("HOLDOUT HELD", "+$%d   ·   supply crate unlocked" % cash_paid, "clear")


func _spawn_crate() -> void:
	_clear_crate()
	_crate = MeshKit.crate()
	_crate.position = Sites.crate_of(active)
	_crate.rotation.y = views[active].rotation.y if Sites.is_post(active) else 0.0
	add_child(_crate)
	crate_open = false
	var known: Array = []
	var mods := host.get_node_or_null("WeaponMods") if host else null
	if mods and mods.get("unlocked") is Array:
		known = mods.unlocked
	crate_loot = Loot.crate_finds(dice, known)
	if Sites.is_post(active):
		crate_loot.append_array(Loot.ARMY)


func _give_crate() -> void:
	var trading: Variant = host.get("trading") if host else null
	var logistics: Variant = host.get("logistics") if host else null
	var mods := host.get_node_or_null("WeaponMods") if host else null
	var money := PackedStringArray()
	var words := PackedStringArray()
	for row in crate_loot:
		var what: String = row[0]
		var count: int = row[1]
		match what:
			"cash":
				_add_cash(count, "Holdout crate", true)
				money.append("+$%d" % count)
			"scrap":
				if trading and trading.has_method("add_scrap"):
					trading.add_scrap(count, "Holdout crate", true)
					money.append("+%d Scrap" % count)
			"rounds":
				if player and player.has_method("add_ammo"):
					var got: Dictionary = player.add_ammo()
					if got["amount"] > 0:
						words.append("+%d Rounds" % got["amount"])
			"blueprint":
				var id: String = row[2]
				if mods and mods.has_method("unlock") and mods.unlock(id):
					words.append(Registry.SPECS[id]["short"])
				else:
					_add_cash(80, "Holdout crate", true)
					money.append("+$80")
			_:
				if logistics and logistics.get("pack") and logistics.pack.add(what, count) > 0:
					words.append("+%d %s" % [count, Trunk.ITEMS[what]["label"]])
					if logistics.has_method("_changed"):
						logistics._changed()
				elif what == "medkit" and player and player.has_method("heal"):
					player.heal(35.0)
					words.append("+Medkit")
	for line: PackedStringArray in [money, words]:
		if trading and trading.get("prompt") and not line.is_empty():
			trading.prompt.toast("  ·  ".join(line), Color("8FE3C8"))


func _add_cash(amount: int, why: String, quiet := false) -> void:
	var trading: Variant = host.get("trading") if host else null
	if trading and trading.has_method("add_cash"):
		trading.add_cash(amount, why, quiet)


func _check_leave() -> void:
	if player == null or zone == null or active < 0:
		return
	var here := zone.to_local(player.global_position)
	if phase == Phase.DONE:
		return
	if _flat(here, sites[active]) > LEAVE_RANGE:
		reset("exit")


func _keep_targets() -> void:
	if player == null:
		return
	var prey := _nearest_survivor()
	for zombie: Variant in pack:
		if is_instance_valid(zombie) and zombie.get("dead") != true:
			zombie.player = prey


func _nearest_survivor() -> Node3D:
	var best: Node3D = player
	var gap := INF
	if player:
		gap = 0.0
		best = player
	if host and host.get("remotes") is Dictionary:
		for friend: Variant in host.remotes.values():
			if not is_instance_valid(friend) or friend.get("got_state") != true:
				continue
			if friend.has_method("is_down") and friend.is_down():
				continue
			var d: float = friend.global_position.distance_squared_to(player.global_position)
			if best == player or d < gap:
				# Prefer whoever is closer to the generator so co-op holdouts press the building.
				var to_gen: float = friend.global_position.distance_squared_to(to_global(sites[active]))
				if to_gen < HOLD_RANGE * HOLD_RANGE:
					best = friend
					gap = d
	return best


func _beast_pressing(beast: Variant) -> bool:
	if not is_instance_valid(beast) or beast.get("dead") == true:
		return false
	if active < 0:
		return false
	var at: Vector3 = beast.position if beast.get("life") != null else zone.to_local(beast.global_position)
	return _flat(at, sites[active]) <= LEAVE_RANGE


func _clear_pack() -> void:
	for zombie: Variant in pack:
		if is_instance_valid(zombie):
			zombie.queue_free()
	pack.clear()
	var wildlife := host.get_node_or_null("Wildlife") if host else null
	for beast: Variant in infected:
		if is_instance_valid(beast) and beast.get("dead") != true and beast.has_method("take_hit"):
			beast.take_hit(999.0, 0)
		if wildlife and wildlife.get("infected") is Array:
			wildlife.infected.erase(beast)
		if is_instance_valid(beast):
			beast.queue_free()
	infected.clear()


func _clear_crate() -> void:
	if _crate and is_instance_valid(_crate):
		_crate.queue_free()
	_crate = null


func _reset_idle() -> void:
	phase = Phase.IDLE
	wave = 0
	active = -1
	_break_left = 0.0
	_light_up(false)


func _light_up(on: bool) -> void:
	if active >= 0 and active < views.size():
		MeshKit.set_running(views[active], on)
		if on:
			_flood.position = sites[active] + Vector3(0, 2.15, 0)
	_flood.visible = on
	_flood.light_energy = 5.4 if on else 0.0
	if on:
		_hum.stream = Sounds.cue("hum")
		_hum.position = sites[active] + Vector3.UP * 0.7
		if not _hum.playing:
			_hum.play()
	else:
		_silence()
		for i in views.size():
			MeshKit.set_running(views[i], _is_told(i))


func _pulse_stimuli() -> void:
	_hum_wait -= get_process_delta_time()
	if _hum_wait > 0.0 or active < 0:
		return
	_hum_wait = 0.45
	var at := to_global(sites[active] + Vector3.UP * 0.8)
	WorldStimuli.hum(at, self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, to_global(sites[active] + Vector3.UP * 2.1), 34.0, self)


func _paint() -> void:
	var lit := running() or phase == Phase.DONE
	if _flood:
		_flood.light_energy = 5.4 if lit else 0.0
		if lit and active >= 0:
			_flood.position = sites[active] + Vector3(0, 2.15, 0)
			if player and zone and _flat(zone.to_local(player.global_position), sites[active]) < HOLD_RANGE:
				_flood.visible = true
		elif not lit:
			_flood.visible = false
	if active >= 0 and active < views.size():
		MeshKit.set_running(views[active], lit)


func _on_player_hit(node: Node, amount: float, zone_hit: int) -> bool:
	if owns(node):
		if node.get("dead") == true:
			return false
		if player.dying:
			return false
		if zone_hit != Zombie.Zone.BLAST:
			node.hit_from = player.global_position
		node.hit_by = player.weapon
		node.hit_dir = Zombie.blow_dir(player) if zone_hit == Zombie.Zone.MELEE or node.struck_how > 0 or Weapons.is_melee(player.weapon) else Vector3.ZERO
		if zone_hit == Zombie.Zone.HEAD:
			WorldSfx.headshot_tick()
		if node.take_hit(amount, zone_hit):
			# Worth the same as any other infected.
			host._count_kill(zone_hit, int(node.variant))
		_watch_wave()
		return true
	if _world_hit.is_valid():
		return bool(_world_hit.call(node, amount, zone_hit))
	return false


func _play(named: String) -> void:
	if _voice == null:
		return
	_voice.stream = Sounds.cue(named)
	if active >= 0:
		_voice.position = sites[active] + Vector3.UP * 0.8
	_voice.play()


func _silence() -> void:
	if _hum and _hum.playing:
		_hum.stop()
	WorldStimuli.silence(self)


func _voice3d(named: String) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.name = named
	voice.max_distance = 48.0
	voice.unit_size = 8.0
	voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	add_child(voice)
	return voice


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
