extends Node
## Infected that come for the bases, as this player's own game sees them. It says what drew them and
## from where they come, passes what they bite on to the owner's game and pays whoever held out.
## base_attack.gd runs them, wherever the zombies are run, and base_draw.gd says why they come.
##
## The rules, in short: they come because they heard or saw the base, and while its owner is in the
## world only when they are there. Nothing that was built is lost for good, and what breaks is
## repaired for half of what it cost at most. They take nothing themselves, but a vault they have
## broken open is open to anybody.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Hud := preload("res://scripts/poi_holdouts/holdout_hud.gd")
const Sounds := preload("res://scripts/poi_holdouts/holdout_sounds.gd")

const Zombie := preload("res://scripts/zombie.gd")

const HIDE := 0.15  # What a turret's shot does to an attacker, against any other zombie.
const VEST := 0.09  # And to a raider, who wears a vest and keeps moving.
const Draw := preload("res://scripts/player_bases/base_draw.gd")
const Night := preload("res://scripts/player_bases/base_siege_watch.gd")

const PAY := Vector2(1.1, 1.4)  # Hardware and scrap for each of them that came.
const WINDS: Array[String] = ["EAST", "SOUTHEAST", "SOUTH", "SOUTHWEST", "WEST", "NORTHWEST", "NORTH", "NORTHEAST"]
const TELL_EVERY := 0.2
const HUSH := 4.0  # Seconds a new keeper has to say that they know of an attack.

var attacks := Attacks.new()
var night: Night  # The hordes that are sent for the bases at night, and the crates after them.
var hud: Hud
var rows: Array = []  # What there is in this world, as Attacks.pack() tells it.
var walking: Variant = []  # Those still far off, as Draw.told() of whoever runs them has it.
var paid := Vector2i.ZERO  # The last time.

var _host: Node3D  # player_bases_manager.gd
var _watching := 0  # Whose base's attack is on the screen.
var _phase := -1
var _fought := false
var _tell_wait := 0.0
var _teller := 0
var _hush := 0.0
var _attack_spots: Array = []


func setup(manager: Node3D) -> void:
	name = "BaseAttackWatch"
	_host = manager
	attacks.setup(manager._world, manager._zone)
	attacks.bases = _standing
	attacks.tell_bites = _pass_bites
	attacks.owner_spot = _owner_spot
	attacks.wound = _wound
	night = Night.new()
	night.setup(self)


func _ready() -> void:
	hud = Hud.new()
	hud.news = Hud.TopBanners.Row.BASE_NEWS
	add_child(hud)
	hud.name = "BaseAttackHud"
	add_child(night)


## Everybody's base that stands here, by whose it is.
func _standing() -> Dictionary:
	var found := {}
	if _host._planted:
		found[_me()] = _host
	for peer: int in _host.guests:
		if _host.guests[peer]._planted:
			found[peer] = _host.guests[peer]
	return found


func _me() -> int:
	return Net.local_id if Net.is_online() else 0


## Whether this game runs the zombies, for itself alone or on the relay.
func _runs() -> bool:
	return not Net.using_dedicated and _host._world != null and _host._world.get("is_keeper") == true


func _here() -> Vector3:
	return _host._zone.to_local(_host._player.global_position)


func tick(delta: float) -> void:
	if _host._player == null or _host._zone == null:
		return
	_mind_teller(delta)
	if _runs():
		# Between two looks at the bases nobody's place is needed, so it is not gathered.
		if attacks.due(delta):
			_attack_spots = _host._world._bodies().map(func(body: Node3D) -> Vector3: return _host._zone.to_local(body.global_position))
		if attacks.tick(delta, _attack_spots):
			_spread()
	night.tick(delta)
	_tell_wait -= delta
	if _tell_wait <= 0.0:
		_tell_wait = TELL_EVERY
		_tell()


## Where the owner of a base is, in world metres, or Vector3.INF while they are in no state to
## defend it.
func _owner_spot(whose: int) -> Vector3:
	if whose == _me():
		var player: CharacterBody3D = _host._player
		return Vector3.INF if player.dying or player.in_match else _here()
	var body: Variant = _host._world.remotes.get(whose)
	return _host._zone.to_local(body.global_position) if is_instance_valid(body) and not body.is_down() else Vector3.INF


func accept(from: int, data: Dictionary) -> void:
	match data["do"]:
		"attacks":
			if _trusted(from):
				_hush = 0.0
				_hear(data.get("rows"))
		"siege", "relief", "meddle", "rank_raid":
			night.accept(from, data)
		"bites":
			if _trusted(from) and data.get("rows") is Array:
				_host.suffer((data["rows"] as Array).slice(0, 40), ClanPass.clean_name(data["by"]) if Net.using_dedicated and data.get("by") is String and data["by"] != "" else "")


## Only whoever runs the zombies has a say in what they do.
func _trusted(from: int) -> bool:
	return Net.using_dedicated and from == 0 or not Net.using_dedicated and not _runs() and from == int(_host._world._keeper)


## This game has just become the one that runs the zombies.
func take_over() -> void:
	attacks.adopt(rows, walking)
	night.take_over()
	walking = []
	_spread()


## Somebody else runs them now. If their game knows nothing of an attack, it is over.
func _mind_teller(delta: float) -> void:
	var teller: int = int(_host._world.get("_keeper")) if Net.is_online() and _host._world else 0
	if teller != _teller:
		_teller = teller
		_hush = HUSH if not rows.is_empty() and not _runs() else 0.0
	elif _hush > 0.0:
		_hush -= delta
		if _hush <= 0.0:
			_hear([])


func _spread() -> void:
	var told := attacks.pack()
	if Net.is_online():
		_host._send({"do": "attacks", "rows": told})
	_hear(told)


## The same steps as the world's own `_land_hit`, but nobody gets the credit.
func _wound(zombie: CharacterBody3D, amount: float) -> void:
	if not zombie.take_hit(amount, Zombie.Zone.BODY):
		return
	var pack := int(zombie.get_meta("pack"))
	_host._world._zombies.erase(zombie.arena_id)
	_host._world._packs[pack]["left"] -= 1
	_host._world._note_hotspot_clear(pack)
	if not Net.peers.is_empty():
		_host._world._deaths.append([zombie.arena_id, 0, Zombie.Zone.BODY, zombie.death_word()])


func _pass_bites(whose: int, bitten: Array) -> void:
	if whose == _me():
		_host.suffer(bitten)
	else:
		_host._send_to(whose, {"do": "bites", "rows": bitten})


func is_attacker(id: int) -> bool:
	return rows.any(func(row: Array) -> bool: return id in row[6])


## Whether an attacker stands too close to a place in world metres for anybody to repair it.
func crowded(spot: Vector3) -> bool:
	var zombies: Dictionary = _host._world._zombies
	return zombies.values().any(func(each: Variant) -> bool:
		return is_instance_valid(each) and not each.dead and _host._zone.to_local(each.global_position).distance_to(spot) < Catalog.CROWD)


## Whether infected are in the middle of it at this base.
func fighting(base: Node3D) -> bool:
	var row := _row_of(_me() if base == _host else int(base.peer))
	return not row.is_empty() and row[1] == Attacks.Phase.LIVE


## Whether infected are on their way to this player's own base, or at it.
func under_attack() -> bool:
	var row := _row_of(_me())
	return not row.is_empty() and row[1] < Attacks.Phase.HELD


func _row_of(whose: int) -> Array:
	for row: Array in rows:
		if row[0] == whose:
			return row
	return []


func _hear(told: Variant) -> void:
	rows = Attacks.checked(told)
	_keep_up()


## Whatever the attack around this player does next.
func _keep_up() -> void:
	var row: Array = _row_of(_watching) if _phase >= 0 else []
	if row.is_empty():
		_phase = -1
		for each: Array in rows:
			var base: Node3D = _standing().get(each[0])
			if base and each[1] < Attacks.Phase.HELD and Attacks._flat(_here(), base.core_at()) < Attacks.LEAVE:
				row = each
				_watching = each[0]
				_fought = false
	if row.is_empty() or row[1] == _phase:
		return
	var was := _phase
	_phase = row[1]
	var base: Node3D = _standing().get(_watching)
	if base == null:
		return
	if row[2] == Draw.Cause.SIEGE:
		return  # The news of the night has all that.
	var near := Attacks._flat(_here(), base.core_at()) < Attacks.LEAVE
	match _phase:
		Attacks.Phase.WARN:
			_play("alarm", base)
			hud.announce("INFECTED FROM THE %s" % WINDS[row[3]], "%s." % Draw.WORDS[row[2]], "wave")
		Attacks.Phase.LIVE:
			_fought = _fought or near
			_play("sting", base)
			if was != Attacks.Phase.WARN:
				hud.announce("THEY ARE HERE" if was < 0 else "MORE OF THEM", "%s." % Draw.WORDS[row[2]], "wave")
		Attacks.Phase.HELD:
			_play("clear", base)
			_reward(base, row[5], near)
		Attacks.Phase.LEFT:
			_play("reset", base)
			hud.announce("THEY LOST INTEREST", _damage_words(base), "reset")


func _reward(base: Node3D, came: int, earned: bool) -> void:
	var pay := PAY * mini(came, Attacks.MOST_COMING * 2)
	paid = Vector2i(roundi(pay.x), roundi(pay.y)) if earned else Vector2i.ZERO
	if earned and _host.trade:
		_host.trade.add_hardware(paid.x, "Base defended")
		_host.trade.pay_scrap(paid.y, "Base defended")
	hud.announce("BASE DEFENDED", ("+%d hardware and %d scrap   ·   " % [paid.x, paid.y] if earned else "") + _damage_words(base), "clear")


func _damage_words(base: Node3D) -> String:
	var price: Vector2i = base.mend_price()
	return "Repairs cost %d hardware and %d scrap" % [price.x, price.y] if not base.wear.is_empty() else "Nothing was damaged"


## How it stands, for as long as it lasts.
func _tell() -> void:
	var row := _row_of(_watching) if _phase >= 0 else []
	var base: Node3D = _standing().get(_watching) if not row.is_empty() else null
	if base == null:
		_phase = -1
		# The night watch owns this line while a raid or the idle rank goal is up.
		if night == null or not night.holding_hud():
			hud.follow("", "")
		if not rows.is_empty():
			_keep_up()
		return
	var away := Attacks._flat(_here(), base.core_at())
	if row[2] == Draw.Cause.SIEGE:
		return  # See base_siege_watch.gd.
	var title := "YOUR BASE" if base == _host else "%s'S BASE" % String(base.owner_id).to_upper()
	if row[1] >= Attacks.Phase.HELD or away > Attacks.LEAVE * 2.0:
		if night == null or not night.holding_hud():
			hud.follow("", "")
	elif away > Attacks.HOME and base == _host:
		hud.follow(title, "GO BACK AND DEFEND IT  ·  %d m" % roundi(away), true)
	elif row[1] == Attacks.Phase.WARN:
		hud.follow(title, "%s  ·  %d m" % [WINDS[row[3]], row[5]], true)
	elif row[1] == Attacks.Phase.LIVE:
		hud.follow(title, "%d INFECTED LEFT" % row[4])
	else:
		hud.follow(title, "MORE ON THEIR WAY  ·  %d m" % row[5])


func _play(cue: String, base: Node3D) -> void:
	if not WorldSfx.silent:
		WorldSfx.play_made(Sounds.cue(cue), _host._zone.to_global(base.core_at() + Vector3.UP * 2.0), 0.0, 90.0, 14.0)
