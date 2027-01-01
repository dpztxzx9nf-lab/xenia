extends Node
## A trip: from the moment the player leaves the Vault Hub or a base until they are back in one.
##
## Coming home says what the trip brought and what that is good for next. Whoever dies out there leaves all they carry in
## their pack, see dropped_kit_system.gd, and starts a new trip from where they wake up.
##
## wallet.gd reports what is found, and keeps it.

const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Card := preload("res://scripts/progression/trip_card.gd")
const Goals := preload("res://scripts/progression/next_goal.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")
const Trade := preload("res://scripts/trade/goods.gd")
const WalletSave := preload("res://scripts/world_gen/wallet_save.gd")

const PATH := "user://xenia_trips.json"
const LOOK_EVERY := 0.25

signal came_home(told: Dictionary)

static var path := PATH

var world: Node
var zone: Node3D
var player: CharacterBody3D
var purse: Node
var card: Card
var out := false
var number := 0  # Which trip this is, since the game was started.
var goods: Dictionary[String, int] = {}
var hardware := 0  # Found on this trip, whether or not it has been spent since.
var scrap := 0
var finds: Array[Array] = []  # [weapon, tier]
var records: Dictionary = {}  # "best": Hardware of the best trip, "trips": how many came home with something.

var _wait := 0.0
var _kills := 0
var _level := 0
var _points := 0
var _goal: Dictionary = {}
var _told_goal := false
var _told_risk := false
var _owner := ""


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D, wallet: Node) -> Node:
	var made := new()
	made.name = "Trip"
	made.world = host
	made.zone = live_zone
	made.player = who
	made.purse = wallet
	return made


func _ready() -> void:
	card = Card.new()
	add_child(card)
	purse.earned.connect(_on_earned)
	purse.found_goods.connect(_on_goods)
	player.found_weapon.connect(_on_found)
	_follow_owner()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	_follow_owner()
	if player.in_match:
		return
	if player.dying:
		out = false  # Nothing of it comes home.
		return
	var home := at_home()
	if out and home:
		_arrive()
	elif not out and not home:
		_leave()
	elif out:
		_watch_goal()


## Down in the hub, or inside a base of the player's own or of their clan.
func at_home() -> bool:
	var here := zone.to_local(player.global_position)
	if Vaults.inside(here):
		return true
	var bases: Variant = world.get("player_bases")
	if not is_instance_valid(bases):
		return false
	return bases.home_near(here)


func _leave() -> void:
	out = true
	number += 1
	hardware = 0
	scrap = 0
	goods.clear()
	finds.clear()
	_kills = player.kills
	_level = world.skill_trees.level if world.skill_trees else 0
	_goal = Goals.next(world, player, purse)
	_told_goal = _goal.is_empty() or Goals.missing(_goal, purse) == Vector2i.ZERO


func _arrive() -> void:
	out = false
	# What was found, as far as it has not been spent on the way.
	var brought := Vector2i(mini(hardware, purse.hardware), mini(scrap, purse.scrap))
	var kept := {}
	for id: String in goods:
		kept[id] = mini(goods[id], purse.goods.get(id, 0))
	# In the worth of trade/goods.gd, which is what a dollar was: so an old record still stands.
	var worth := brought.x * Trade.HARDWARE + Trade.worth_of(kept)
	var kills := maxi(0, player.kills - _kills)
	if hardware + scrap + goods.size() + kills + finds.size() == 0:
		return
	var best := worth > int(records.get("best", 0))
	var first := int(records.get("trips", 0)) == 0
	records["trips"] = int(records.get("trips", 0)) + 1
	if best:
		records["best"] = worth
	_save()
	var told := {
		"brought": brought, "goods": kept.values().reduce(func(sum: int, some: int) -> int: return sum + some, 0), "kills": kills, "find": _best_find(), "record": best and not first,
		"levels": (world.skill_trees.level if world.skill_trees else _level) - _level,
		"points": world.skill_trees.points if world.skill_trees else 0,
		"goal": Goals.next(world, player, purse), "store": _where_to_store(),
	}
	told["missing"] = Goals.missing(told["goal"], purse)
	card.welcome(told)
	came_home.emit(told)


func _where_to_store() -> String:
	if Vaults.inside(zone.to_local(player.global_position)):
		return "Put it in the strongroom"
	var bases: Node3D = world.player_bases
	return "Store it in your vault" if bases.tier_of("vault") > 0 else "A Vault here would keep it safe"


func _on_found(kind: String, tier: int) -> void:
	if out:
		finds.append([kind, tier])


func _best_find() -> Array:
	var best: Array = []
	for row in finds:
		if best.is_empty() or row[1] > best[1]:
			best = row
	return best if not best.is_empty() and best[1] >= Rarity.Tier.UNCOMMON else []


func _on_earned(more_hardware: int, more_scrap: int, why: String) -> void:
	if not out or why in ["Kit", "Stored", "Refund"]:
		return
	hardware += more_hardware
	scrap += more_scrap
	if more_hardware > 0:
		_mind_risk()


func _on_goods(id: String, amount: int, why: String) -> void:
	if out and why not in ["Kit", "Stored", "Refund"]:
		goods[id] = goods.get(id, 0) + amount
		_mind_risk()


func _mind_risk() -> void:
	if not _told_risk and int(records.get("trips", 0)) < 3:
		_told_risk = true
		purse.prompt.toast("You carry this. Store it at a vault or the strongroom, or it drops if you die", Card.AMBER)


## The first moment there is enough for what the player was short of when they left.
func _watch_goal() -> void:
	if _told_goal or Goals.missing(_goal, purse) != Vector2i.ZERO:
		return
	_told_goal = true
	card.enough(_goal)


# On disk

func _follow_owner() -> void:
	var now := WalletSave.owner_key()
	if now == _owner:
		return
	_owner = now
	var mine: Variant = _all().get(_owner)
	records = mine if mine is Dictionary else {}


static func _all() -> Dictionary:
	if path == PATH and DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	return parser.data if parser.parse(FileAccess.get_file_as_string(path)) == OK and parser.data is Dictionary else {}


func _save() -> void:
	if path == PATH and DisplayServer.get_name() == "headless":
		return
	var all := _all()
	all[_owner] = records
	QuietSave.put(path, JSON.stringify(all))
