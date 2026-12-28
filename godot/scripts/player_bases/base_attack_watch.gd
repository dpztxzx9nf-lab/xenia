extends Node
## Attacks of infected on bases, as this player's own game sees them. It counts down to the next
## one on their own base, says how each goes, passes what the infected bite on to the owner's game
## and pays whoever held out. base_attack.gd sends the waves, wherever the zombies are run.
##
## The rules, in short: only a base with something in it is attacked, only while its owner is
## there, and never without a warning. Nothing is stolen or lost for good, and what breaks is
## repaired for half of what it cost at most.

const Attacks := preload("res://scripts/player_bases/base_attack.gd")
const Hud := preload("res://scripts/poi_holdouts/holdout_hud.gd")
const Sounds := preload("res://scripts/poi_holdouts/holdout_sounds.gd")

const FIRST := 12.0 * 60.0  # Seconds of play from the first piece of a base to the first attack.
const LEAST := 20.0 * 60.0  # And from one to the next.
const MOST := 30.0 * 60.0
const SETTLE := 45.0  # At home for this long before it may begin.
const AGAIN := 60.0  # If it could not begin.
const HIDE := 0.15  # What a turret's shot does to an attacker, against any other zombie.
const PAY_WAVE := 70
const PAY_SCRAP := 8
const CROWD := 5.0  # Metres from what is to be repaired that must be clear of attackers.
const TELL_EVERY := 0.2
const HUSH := 4.0  # Seconds a new keeper has to say that they know of an attack.

var attacks := Attacks.new()
var wait := FIRST
var hud: Hud
var rows: Array = []  # What there is in this world, as Attacks.pack() tells it.
var paid := Vector2i.ZERO  # The last time.

var _host: Node3D  # player_bases_manager.gd
var _home_for := 0.0
var _asked := 0.0
var _watching := 0  # Whose base's attack is on the screen.
var _phase := -1
var _wave := 0
var _fought := 0
var _tell_wait := 0.0
var _teller := 0
var _hush := 0.0
var _secs := 0.0


func setup(manager: Node3D) -> void:
	name = "BaseAttackWatch"
	_host = manager
	attacks.setup(manager._world, manager._zone)
	attacks.bases = _standing
	attacks.tell_bites = _pass_bites


func _ready() -> void:
	hud = Hud.new()
	add_child(hud)
	hud.name = "BaseAttackHud"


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
	_count_down(delta)
	_mind_teller(delta)
	if _runs():
		var spots: Array = _host._world._bodies().map(func(body: Node3D) -> Vector3: return _host._zone.to_local(body.global_position))
		if attacks.tick(delta, spots):
			_spread()
	_secs = maxf(0.0, _secs - delta)
	_tell_wait -= delta
	if _tell_wait <= 0.0:
		_tell_wait = TELL_EVERY
		_tell()


## Only time in the world counts, and only once there is something to defend.
func _count_down(delta: float) -> void:
	var player: CharacterBody3D = _host._player
	if not _host._planted or _host.worth() <= 0:
		_home_for = 0.0
		return
	wait = maxf(0.0, wait - delta)
	_asked = maxf(0.0, _asked - delta)
	var home: bool = Attacks._flat(_here(), _host._at) < Attacks.HOME and absf(_here().y - _host._at.y) < _host.WALLED_UP
	_home_for = _home_for + delta if home and not player.dying and not player.in_match else 0.0
	if wait > 0.0 or _asked > 0.0 or _home_for < SETTLE or _row_of(_me()).size() > 0:
		return
	_asked = AGAIN
	if _runs():
		if attacks.start(_me(), [_here()]):
			_spread()
	elif Net.using_dedicated:
		_host._send({"do": "due"})
	elif int(_host._world._keeper) != 0:
		_host._send_to(int(_host._world._keeper), {"do": "due"})


func accept(from: int, data: Dictionary) -> void:
	match data["do"]:
		"due":
			var body: Variant = _host._world.remotes.get(from)
			if _runs() and is_instance_valid(body) and not body.is_down() and attacks.start(from, [_host._zone.to_local(body.global_position)]):
				_spread()
		"attacks":
			if _trusted(from):
				_hush = 0.0
				_hear(data.get("rows"))
		"bites":
			if _trusted(from) and data.get("rows") is Array:
				_host.suffer((data["rows"] as Array).slice(0, 40))


## Only whoever runs the zombies has a say in what they do.
func _trusted(from: int) -> bool:
	return Net.using_dedicated and from == 0 or not Net.using_dedicated and not _runs() and from == int(_host._world._keeper)


## This game has just become the one that runs the zombies.
func take_over() -> void:
	attacks.adopt(rows)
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
		return is_instance_valid(each) and not each.dead and _host._zone.to_local(each.global_position).distance_to(spot) < CROWD)


## Whether infected are in the middle of it at this base.
func fighting(base: Node3D) -> bool:
	var row := _row_of(_me() if base == _host else int(base.peer))
	return not row.is_empty() and row[1] == Attacks.Phase.LIVE


func _row_of(whose: int) -> Array:
	for row: Array in rows:
		if row[0] == whose:
			return row
	return []


func _hear(told: Variant) -> void:
	rows = Attacks.checked(told)
	if not _row_of(_me()).is_empty() and _host._planted and wait <= 0.0:
		wait = randf_range(LEAST, MOST)
		_host.save_state()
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
				_fought = 0
				_wave = 0
	if row.is_empty() or row[1] == _phase and row[2] == _wave:
		return
	_phase = row[1]
	_wave = row[2]
	_secs = row[5]
	var base: Node3D = _standing().get(_watching)
	if base == null:
		return
	var near := Attacks._flat(_here(), base.core_at()) < Attacks.LEAVE
	match _phase:
		Attacks.Phase.WARN:
			_play("alarm", base)
			hud.announce("INFECTED ARE COMING", "Get inside and shut the gate." if base.walls_tier > 0 else "Defend your machines.", "wave")
		Attacks.Phase.LIVE:
			_fought = _wave if near else _fought
			_play("sting", base)
			hud.announce("WAVE %d OF %d" % [_wave, row[3]], "%d infected" % row[4], "wave")
		Attacks.Phase.BREAK:
			_play("clear", base)
			hud.announce("WAVE %d CLEAR" % _wave, "Repair and reload.", "clear")
		Attacks.Phase.HELD:
			_play("clear", base)
			_reward(base, row[3], near and _fought == _wave)
		Attacks.Phase.LEFT:
			_play("reset", base)
			hud.announce("THEY WANDERED OFF", _damage_words(base), "reset")


func _reward(base: Node3D, waves: int, earned: bool) -> void:
	paid = Vector2i(PAY_WAVE, PAY_SCRAP) * waves if earned else Vector2i.ZERO
	if earned and _host.trade:
		_host.trade.add_cash(paid.x, "Base defended")
		_host.trade.add_scrap(paid.y, "Base defended")
	hud.announce("BASE DEFENDED", ("+$%d and %d scrap   ·   " % [paid.x, paid.y] if earned else "") + _damage_words(base), "clear")


func _damage_words(base: Node3D) -> String:
	var price: Vector2i = base.mend_price()
	return "Repairs cost $%d and %d scrap" % [price.x, price.y] if not base.wear.is_empty() else "Nothing was damaged"


## How it stands, for as long as it lasts.
func _tell() -> void:
	var row := _row_of(_watching) if _phase >= 0 else []
	var base: Node3D = _standing().get(_watching) if not row.is_empty() else null
	if base == null:
		_phase = -1
		hud.follow("", "")
		if not rows.is_empty():
			_keep_up()
		return
	var away := Attacks._flat(_here(), base.core_at())
	var title := "YOUR BASE" if base == _host else "%s'S BASE" % String(base.owner_id).to_upper()
	if row[1] >= Attacks.Phase.HELD or away > Attacks.LEAVE * 2.0:
		hud.follow("", "")
	elif away > Attacks.HOME and base == _host:
		hud.follow(title, "GO BACK AND DEFEND IT  ·  %d m" % roundi(away), true)
	elif row[1] == Attacks.Phase.WARN:
		hud.follow(title, "INFECTED ARRIVE IN %d" % ceili(_secs), true)
	elif row[1] == Attacks.Phase.LIVE:
		hud.follow(title, "WAVE %d / %d  ·  %d LEFT" % [row[2], row[3], row[4]])
	else:
		hud.follow(title, "WAVE %d CLEAR  ·  NEXT IN %d" % [row[2], ceili(_secs)])


func _play(cue: String, base: Node3D) -> void:
	if not WorldSfx.silent:
		WorldSfx.play_made(Sounds.cue(cue), _host._zone.to_global(base.core_at() + Vector3.UP * 2.0), 0.0, 90.0, 14.0)
