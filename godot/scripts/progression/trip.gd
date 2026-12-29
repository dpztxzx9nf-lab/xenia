extends Node
## A trip: from the moment the player leaves the Vault Hub or a base until they are back in one.
##
## Coming home says what the trip brought and what that is good for next. Places searched on an
## earlier trip have been filled again by then. Whoever dies out there leaves all they carry in
## their pack, see dropped_kit_system.gd, and starts a new trip from where they wake up.
##
## wallet.gd reports what is found, and keeps it.

const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Card := preload("res://scripts/progression/trip_card.gd")
const Goals := preload("res://scripts/progression/next_goal.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")
const WalletSave := preload("res://scripts/world_gen/wallet_save.gd")

const PATH := "user://xenia_trips.json"
const LOOK_EVERY := 0.25
const LOOK_TURNS := 5  # So many looks go through every box there is.
const REFILL_FROM := 90.0  # Nobody sees a box fill up.

signal came_home(told: Dictionary)

static var path := PATH

var world: Node
var zone: Node3D
var player: CharacterBody3D
var purse: Node
var card: Card
var out := false
var number := 0  # Which trip this is, since the game was started.
var cash := 0  # Found on this trip, whether or not it has been spent since.
var scrap := 0
var finds: Array[Array] = []  # [weapon, tier]
var records: Dictionary = {}  # "best": Cash of the best trip, "trips": how many came home with something.

var _wait := 0.0
var _left_at := Vector3.INF  # Where they last were at home.
var _far := false  # Whether this trip has led away from where it began.
var _kills := 0
var _level := 0
var _points := 0
var _goal: Dictionary = {}
var _told_goal := false
var _told_risk := false
var _all_boxes: Array = []
var _turn := 0
var _searched: Dictionary[int, int] = {}  # Instance id -> the trip it was opened on.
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
		_far = _far or not _left_at.is_finite() or _left_at.distance_to(player.global_position) > REFILL_FROM
		_note_searched(LOOK_TURNS)
		_watch_goal()
	if home:
		_left_at = player.global_position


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
	_far = false
	cash = 0
	scrap = 0
	finds.clear()
	_kills = player.kills
	_level = world.skill_trees.level if world.skill_trees else 0
	_goal = Goals.next(world, player, purse)
	_told_goal = _goal.is_empty() or Goals.missing(_goal, purse) == Vector2i.ZERO


func _arrive() -> void:
	out = false
	_note_searched()
	# Also after a trip that brought nothing, but not for a step out of the door and back.
	if _far:
		_refill()
	# What was found, as far as it has not been spent on the way.
	var brought := Vector2i(mini(cash, purse.cash), mini(scrap, purse.scrap))
	var kills := maxi(0, player.kills - _kills)
	if cash + scrap + kills + finds.size() == 0:
		return
	var best := brought.x > int(records.get("best", 0))
	var first := int(records.get("trips", 0)) == 0
	records["trips"] = int(records.get("trips", 0)) + 1
	if best:
		records["best"] = brought.x
	_save()
	var told := {
		"brought": brought, "kills": kills, "find": _best_find(), "record": best and not first,
		"levels": (world.skill_trees.level if world.skill_trees else _level) - _level,
		"points": world.skill_trees.points if world.skill_trees else 0,
		"goal": Goals.next(world, player, purse), "store": _where_to_store(),
	}
	told["missing"] = Goals.missing(told["goal"], purse)
	card.welcome(told)
	came_home.emit(told)


func _where_to_store() -> String:
	if Vaults.inside(zone.to_local(player.global_position)):
		return "Put it in the bank"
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


func _on_earned(more_cash: int, more_scrap: int, why: String) -> void:
	if not out or why in ["Kit", "Stored", "Refund"]:
		return
	cash += more_cash
	scrap += more_scrap
	if not _told_risk and int(records.get("trips", 0)) < 3 and more_cash > 0:
		_told_risk = true
		purse.prompt.toast("You carry this. Store it at a vault or the bank, or it drops if you die", Card.AMBER)


## The first moment there is enough for what the player was short of when they left.
func _watch_goal() -> void:
	if _told_goal or Goals.missing(_goal, purse) != Vector2i.ZERO:
		return
	_told_goal = true
	card.enough(_goal)


# Places fill up again

func _boxes() -> Array[Node]:
	var all: Array[Node] = []
	all.append_array(world.loot.crates)
	all.append_array(world.no_fake.containers)
	all.append_array(purse.registers)
	var indoors := world.get_node_or_null(^"PoiInteriors")
	if indoors:
		all.append_array(indoors.boxes())
	return all


static func _is_open(box: Node) -> bool:
	return bool(box.is_open if box.get("is_open") != null else box.looted)


func _note_searched(turns := 1) -> void:
	_turn = (_turn + 1) % turns
	if _turn == 0 or turns == 1 or _all_boxes.is_empty():
		_all_boxes = _boxes()
	for i in range(_turn, _all_boxes.size(), turns):
		var box: Variant = _all_boxes[i]
		if not is_instance_valid(box):
			continue
		var id: int = box.get_instance_id()
		if not _is_open(box):
			_searched.erase(id)
		elif not _searched.has(id):
			_searched[id] = number


## Whatever was opened on an earlier trip than this one is worth another look by now.
func _refill() -> void:
	for box in _boxes():
		if is_instance_valid(box) and box.has_method("shut") and _searched.get(box.get_instance_id(), number) < number \
				and box.global_position.distance_to(player.global_position) > REFILL_FROM:
			box.shut()
			_searched.erase(box.get_instance_id())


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
