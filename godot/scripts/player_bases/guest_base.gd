extends "res://scripts/player_bases/player_base_compound.gd"
## Somebody else's compound, as their game describes it. What the clan does here is asked of the
## owner's game through player_bases_manager.gd, and shows once that has said yes.

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")

var host: Node  # player_bases_manager.gd
var peer := 0
var row: Dictionary = {}
var _drawn := ""
var _stood := Vector3.INF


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
	_show_wear(was)


## Two compounds cannot stand in each other, so one of them may have to wait.
func stand(yes: bool) -> void:
	_planted = yes
	var look := "" if not yes else JSON.stringify([clan_tag, banner, trim_i, accent_i, gate_locked, walls_tier, row["at"], _yaw, _bays])
	if look == _drawn:
		return
	_drawn = look
	_raise()
	if yes and _stood != _at:
		host.push_out(self)
	_stood = _at if yes else Vector3.INF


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


func toggle_power() -> void:
	host.ask(peer, "power", {"off": not shut_down})


func use_vault() -> void:
	var cash := clampi(vault_room() - stash_cash, 0, mini(host.VAULT_STEP, int(trade.cash)))
	var scrap := clampi(vault_room() - stash_scrap, 0, mini(host.VAULT_STEP, int(trade.scrap)))
	if cash + scrap > 0 and _pay(cash, scrap):
		host.ask(peer, "put", {"cash": cash, "scrap": scrap}, cash, scrap)


func withdraw_vault(cash: int, scrap: int) -> bool:
	host.ask(peer, "take", {"cash": cash, "scrap": scrap})
	return true
