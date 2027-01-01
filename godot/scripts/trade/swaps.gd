extends Node
## Trading between players. Whoever holds the use key at somebody asks them, and when they do the
## same, both are at one table: see swap_table.gd for what lies on it, swap_screen.gd for how it
## looks and swap_rules.gd for the one between them. Nothing changes hands before both have said
## yes to the same two piles, and then each game does its own half.

const Rules := preload("res://scripts/trade/swap_rules.gd")
const Table := preload("res://scripts/trade/swap_table.gd")
const Screen := preload("res://scripts/trade/swap_screen.gd")
const Bag := preload("res://scripts/trade/trade_bag.gd")
const Goods := preload("res://scripts/trade/goods.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Glass := preload("res://scripts/hud/glass.gd")

const OP := "ow_swap"
const HOLD := 0.4
const ASKS := ["hello", "ask", "lay", "yes", "off"]
const PATIENCE := 6.0  # Until a world is asked again whether it has tables.
const NO := {"far": "Too far away to trade", "busy": "They are busy just now"}

signal traded(gave: Dictionary, got: Dictionary)

var world: Node
var zone: Node3D
var player: Node
var rules := Rules.new()
var ui := Screen.new()
var prompt := LootHud.new()
var asked_by: Dictionary[int, float] = {}  # Who -> how long their question still stands.
var table: Table

var _n := 0  # The table this player is at,
var _rev := 0  # and the last state of it that was heard.
var _said := {}  # What was agreed to: {n, rev, give, got, more}. It counts until the answer is in.
var _knows := false
var _teller := -1
var _me := 0
var _hush := 0.0
var _health := 0.0
var _laid := []
var _lays := 0  # How many piles this player has laid at this table.


static func boot(host: Node, live_zone: Node3D, who: Node) -> Node:
	var made := new()
	made.name = "Swaps"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	prompt.name = "SwapPrompt"
	add_child(prompt)
	ui.setup(player)
	ui.said_yes.connect(agree)
	add_child(ui)
	rules.where = _spot_of
	rules.tell = _tell
	rules.busy = func(id: int) -> bool: return world.matches != null and world.matches.rules.fighting(id)


func _exit_tree() -> void:
	ui.close()


# Among those who get the use key, only for the screen: matches_manager.gd asks for this.

func tick(_free: bool, _key: String, _pressed: bool) -> void:
	pass


func ui_open() -> bool:
	return ui.is_open()


func offered() -> String:
	return "Trading" if ui.is_open() else prompt.offered()


## Whether anybody can be asked in this world. An older server has no tables.
func can_ask() -> bool:
	return _knows and Net.is_online() and not player.in_match


func wants_me(id: int) -> bool:
	return asked_by.has(id)


func ask(id: int) -> void:
	if can_ask():
		_ask({"do": "ask", "to": id})


func agree(ok := true) -> void:
	if table == null:
		return
	_lay()  # Or the yes would be for what lay there before.
	if ok and (table.hitch() != "" or not table.settled()):
		return
	if ok:
		_said = {"n": _n, "rev": _rev, "give": table.mine.duplicate(), "got": table.theirs.duplicate(), "more": table.more.duplicate(true)}
	# Without an ok it may be too late, so what was said still stands until the next pile or the end.
	_ask({"do": "yes", "n": _n, "rev": _rev, "ok": ok})


# Who decides

func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and world.get("is_keeper") == true


func _spot_of(id: int) -> Vector3:
	if id == Net.local_id:
		return Vector3.INF if player.dying else zone.to_local(player.global_position)
	var friend: Variant = world.remotes.get(id)
	return zone.to_local(friend.global_position) if is_instance_valid(friend) and friend.got_state and friend.pod == null and not friend.is_down() and Net.peers.has(id) else Vector3.INF


func _tell(id: int, words: Dictionary) -> void:
	if id == Net.local_id:
		_hear(words)
	else:
		Net.send_to(id, {"t": OP, "op": OP}.merged(words))


func _ask(words: Dictionary) -> void:
	if not Net.is_online():
		return
	if _runs_world():
		rules.handle(Net.local_id, words)
	elif Net.using_dedicated:
		Net.send({"t": OP, "op": OP}.merged(words))
	elif _teller > 0:
		Net.send_to(_teller, {"t": OP, "op": OP}.merged(words))


func accept(from: int, data: Dictionary) -> void:
	if data.get("do") in ASKS:
		if _runs_world():
			rules.handle(from, data)
		return
	# Only whoever runs the world is believed.
	if Net.using_dedicated or not _runs_world() and from == int(world.get("_keeper")):
		_hear(data)


func _process(delta: float) -> void:
	_tick_world(delta)
	for id: int in asked_by.keys():
		asked_by[id] -= delta
		if asked_by[id] <= 0.0 or not world.remotes.has(id):
			asked_by.erase(id)
	if _n == 0:
		return
	if player.health < _health - 0.5 or player.dying or player.in_match or Boot.map_open or not ui.is_open():
		_leave()
		return
	_health = player.health
	table.cool(delta)
	_lay()


## Once for everything that moved in one frame.
func _lay() -> void:
	if table.rows() != _laid:
		_laid = table.rows().duplicate(true)
		table.yes = false
		# Until this one is heard of, a yes would still be for the pile before it.
		_lays += 1
		table.unheard = true
		_ask({"do": "lay", "n": _n, "k": _lays, "rows": _laid})


func _tick_world(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller := int(world.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me or teller != _teller:
		_me = me
		_teller = teller
		_knows = false
		_hush = 0.0
		asked_by.clear()
		_said = {}
		rules.forget()
		_end("")
	if me == 0:
		return
	if _runs_world():
		_knows = true
		for n: int in rules.tables.keys():
			for id: int in rules.tables[n]["who"] if rules.tables.has(n) else []:
				if id != me and not Net.peers.has(id):
					rules.gone(id)
		rules.tick(delta)
	elif not _knows:
		_hush -= delta
		if _hush <= 0.0:
			_hush = PATIENCE
			_ask({"do": "hello"})


## Away from the table, on this player's own account.
func _leave() -> void:
	var n := _n
	_end("")
	_ask({"do": "off", "n": n})


func _end(why: String) -> void:
	_n = 0
	_laid = []
	table = null
	ui.close()
	if why != "":
		prompt.toast(why, Glass.GOLD)


# What the one between them says

func _hear(data: Dictionary) -> void:
	_knows = true
	var n := int(data["n"]) if ClanPass.number(data.get("n")) else 0
	match data.get("do"):
		"asked":
			if ClanPass.number(data.get("by")) and world.remotes.has(int(data["by"])):
				var by := int(data["by"])
				asked_by[by] = clampf(float(data["s"]) if ClanPass.number(data.get("s")) else 0.0, 1.0, 60.0)
				prompt.toast("%s wants to trade. Look at them and press %s" % [world._survivor_name(by), world._key_name()], Glass.GOLD)
				player._audio.play_cue("buy")
		"sent":
			if ClanPass.number(data.get("to")):
				prompt.toast("You asked %s to trade" % world._survivor_name(int(data["to"])), Glass.INK)
		"no":
			prompt.toast(NO.get(data.get("why"), "Not now"), Glass.SOFT)
		"open":
			if n != 0 and ClanPass.number(data.get("with")):
				_sit_down(n, int(data["with"]))
		"lies":
			if n == _n and n != 0 and ClanPass.number(data.get("rev")):
				_lies(data)
		"done":
			if not _said.is_empty() and n == _said["n"] and ClanPass.number(data.get("rev")) and int(data["rev"]) == _said["rev"]:
				_settle()
		"shut":
			if not _said.is_empty() and n == _said["n"]:
				_said = {}
			if n == _n and n != 0:
				var them := table.name_of_them
				_end({"left": "%s left the table" % them, "far": "You are too far apart to trade"}.get(data.get("why"), ""))


func _sit_down(n: int, other: int) -> void:
	asked_by.clear()
	_end("")
	_said = {}
	_n = n
	_rev = 0
	_lays = 0
	_health = player.health
	if player.dying or player.in_match or player.overlay_locked:  # Something else is open by now.
		_leave()
		return
	table = Table.new(world._survivor_name(other), Bag.new(world, player))
	ui.open(table)


func _lies(data: Dictionary) -> void:
	_rev = int(data["rev"])
	table.they_yes = data.get("yes") == true
	table.unheard = not ClanPass.number(data.get("k")) or int(data["k"]) != _lays
	table.yes = data.get("me") == true and not table.unheard
	table.lie(Rules.clean(data.get("rows")))


func _settle() -> void:
	var was := _said
	_said = {}
	Table.settle(Bag.new(world, player), was["give"], was["got"], was["more"])
	player._audio.play_cue("buy")
	traded.emit(was["give"], was["got"])
	_end("")
	prompt.toast("You traded. It is all in your pack" if not was["got"].is_empty() else "You gave it away", Glass.GREEN)
