extends "res://scripts/player_bases/player_base_compound.gd"
## Somebody else's compound, as their game describes it. What the clan does here is asked of the
## owner's game through player_bases_manager.gd, and shows once that has said yes.

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")

var host: Node  # player_bases_manager.gd
var peer := 0
var row: Dictionary = {}
var _drawn := ""
var _stood := Vector3.INF
var _near := false  # Whether anybody here could see it. Only then is it built.
var _blows := {}  # [part, whether it was a blast] -> how hard this player has hit it since that was last told.

const BUILT_NEAR := 420.0
const LET_GO := 520.0


func setup(manager: Node, whose: int) -> void:
	host = manager
	peer = whose
	name = "GuestBase%d" % whose
	_zone = manager._zone
	_player = manager._player
	trade = manager.trade


## `told` has been through Rules.clean.
func follow(told: Dictionary) -> void:
	row = told
	var was := wear
	read_row(told)
	_show_shelf()
	_show_wear(was)


## Two compounds cannot stand in each other, so one of them may have to wait.
func stand(yes: bool) -> void:
	_planted = yes
	_near = _gap() < (LET_GO if _near else BUILT_NEAR)
	var look := "" if not yes or not _near else JSON.stringify([clan_tag, banner, trim_i, accent_i, gate_locked, walls_tier, row["at"], _yaw, _bays, fitted, Talents.PATHS.map(talent)])
	if look == _drawn:
		return
	_drawn = look
	if look == "":
		_clear_view()
		_hang_ladders()
		_keep_bare(0.0)
	else:
		_raise()
	if yes and _near and _stood != _at:
		host.push_out(self)
	_stood = _at if yes and _near else Vector3.INF


func _gap() -> float:
	return _zone.to_local(_player.global_position).distance_to(_at) if _player and _zone else 0.0


## There may be hundreds in the world, so they are put up as somebody gets near.
func mind_distance() -> void:
	if _planted and (_gap() < (LET_GO if _near else BUILT_NEAR)) != _near:
		stand(true)


## Whether its owner has left the world. The server has the say in it then.
func is_absent() -> bool:
	return peer < 0


func struck(part: String, amount: float, blow: StringName) -> void:
	if lets_me_in() or _player.dying or _player.in_match:
		return
	if not Rules.raidable(row):
		host.say_nothing_to_raid(self)
		return
	var key := [part, 1 if blow == &"blast" else 0]
	_blows[key] = float(_blows.get(key, 0.0)) + amount
	raise_alarm(_player)


func send_blows() -> void:
	if _blows.is_empty():
		return
	var rows: Array = []
	for key: Array in _blows:
		rows.append([key[0], snappedf(_blows[key], 0.01), key[1]])
	_blows.clear()
	host._send_to(peer, {"do": "strike", "rows": rows.slice(0, 12), "k": ClanPass.secret()})


## What fell out of the broken vault, for whoever is quick.
func loot() -> void:
	host.ask(peer, "loot", {})


func lets_me_in() -> bool:
	return Rules.lets_in(row, ClanPass.uid())


func can_build() -> bool:
	return lets_me_in()


## Pays now. The money comes back if the owner's game says no.
func place_or_upgrade(kind: String, bay: int) -> bool:
	var next := next_tier(kind, bay)
	if next == 0:
		return false
	if not lets_me_in():
		last_error = "No build permission"
		return false
	var cash := priced_cash(kind, next)
	var scrap := priced_scrap(kind, next)
	if not _pay(cash, scrap):
		return false
	host.ask(peer, "build", {"kind": kind, "bay": bay, "tier": next}, cash, scrap)
	return true


## Pays now, as for building.
func mend(part := "") -> bool:
	last_error = ""
	var price := mend_price(part)
	if not lets_me_in():
		last_error = "No build permission"
	if wear.is_empty() or last_error != "" or not _pay(price.x, price.y):
		return false
	host.ask(peer, "mend", {"part": part}, price.x, price.y)
	return true


func toggle_gate() -> void:
	last_error = _gate_trouble()
	if last_error == "":
		host.ask(peer, "gate", {"locked": not gate_locked})


## The bundles are out of the pack already. What does not fit comes back.
func fill_shelf(n: int) -> void:
	host.ask(peer, "shelf", {"put": n})


func take_bundle() -> void:
	host.ask(peer, "shelf", {"put": -1})


func toggle_power() -> void:
	host.ask(peer, "power", {"off": not shut_down})


func use_vault() -> void:
	var cash := clampi(vault_room() - stash_cash, 0, int(trade.cash))
	var scrap := clampi(vault_room() - stash_scrap, 0, int(trade.scrap))
	if cash + scrap > 0 and trade.hand_over(cash, scrap):
		host.ask(peer, "put", {"cash": cash, "scrap": scrap}, cash, scrap)


func withdraw_vault(cash: int, scrap: int) -> bool:
	host.ask(peer, "take", {"cash": cash, "scrap": scrap})
	return true
