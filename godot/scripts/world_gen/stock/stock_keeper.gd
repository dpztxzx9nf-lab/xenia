extends Node
## Everything there is to open in the open world, and what is left in it: loot crates, lockers and
## the like, tills, wrecks, what drifts in the sea, smugglers' caches, and the fuel cans and repair
## kits that stand about. In a shared world there is one of each for everybody.
##
## Whoever opens one hands what a full one would hold to open(). By themselves, it comes out here.
## In a shared world whoever runs it is asked: the first to ask has it opened, and what was in it
## lies on the ground for everybody, see drop_loot.gd. What is empty, and how it gets something in
## it again, is the business of world_stock.gd. This keeps every lid as it says.

const GRENADE_CHANCE := 0.12  # That an ammo crate holds a few 40 mm rounds next to the rest, and nothing to throw.
const Rules := preload("res://scripts/world_gen/stock/world_stock.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const GunFind := preload("res://scripts/world_gen/gun_find.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Crate := preload("res://scripts/world_gen/loot_crate.gd")
const CrateMeshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Till := preload("res://scripts/world_gen/cash_register.gd")
const Supply := preload("res://scripts/world_gen/interactive_props/logistics_supplies.gd").Supply

const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")

const Box := preload("res://scripts/world_gen/poi_interiors/poi_container.gd")
const BOOKS := {&"tool_chest": "book_cars", &"parts_crate": "book_cars", &"gear_locker": "book_locks", &"armory_case": "book_guns", &"supply_crate": "book_guns"}

const LOOK_EVERY := 0.25
const TURNS := 5  # So many looks go through all of them.
const HOLDS := 3.0  # Seconds that a lid stays as this player left it, until there is an answer.
const NOT_MINE := &"not_mine"  # On what somebody else has opened. It is no find of this player's.
const DULL := Color("9AA7B8")

var world: Node
var zone: Node3D
var player: CharacterBody3D
var rules := Rules.new()

var _told: Dictionary[int, bool] = {}  # What is empty in the shared world.
var _by_key: Dictionary[int, Variant] = {}
var _held: Dictionary[int, float] = {}
var _undo: Dictionary[int, Callable] = {}
var _also: Array = []
var _also_at := -1
var _all: Array = []
var _turn := 0
var _wait := 0.0
var _me := 0
var _teller := 0
var _knows := false


static func boot(host: Node, ground: Node3D, who: CharacterBody3D) -> Node:
	var made := new()
	made.name = "Stock"
	made.world = host
	made.zone = ground
	made.player = who
	# A test begins with a full world and leaves nothing behind.
	if DisplayServer.get_name() == "headless":
		made.rules.path = ""
	made.rules.load_all(Time.get_unix_time_from_system())
	return made


func _exit_tree() -> void:
	rules._changed = rules._changed or not rules.parts.is_empty()
	rules.save()


# Opening

## Something else that is in what is being opened right now, from whoever hears of that.
func also(row: Array) -> void:
	if _also_at != Engine.get_process_frames():
		_also.clear()
		_also_at = Engine.get_process_frames()
	_also.append(row)


## The player has opened it, and its lid is up already. `rows` is what a full one would hold, as
## loot_spill.gd has it. Returns what came out here; in a shared world that takes a moment longer.
## What they have in hand by now goes back with `undo`, if somebody else was first.
func open(thing: Variant, from: Vector3, rows: Array, why := "Loot", water := -INF, change := true, undo := Callable()) -> Array[Node3D]:
	var key := key_of(thing)
	var full := rows.duplicate()
	if _also_at == Engine.get_process_frames():
		full.append_array(_also)
	_also.clear()
	if change and is_instance_valid(world.get("trading")):
		full.append_array(world.trading.loose_change())
	# Deep Search: there is a bundle at the back of it.
	if change and (thing is Searchable or thing is Crate or thing is Dictionary and thing.has("searched")) and randf() < SkillTrees.modifier("bundle_bonus"):
		full.append(["bundle", 1])
	if change and randf() < part_chance(thing):
		full.append([GunFind.loose(), 1])
	if change and randf() < rounds_chance(thing):
		full.append(AmmoTypes.found(AmmoTypes.carried()))
	if change:
		var book := _book_in(thing)
		if book != "":
			full.append([book, 1])
	_held[key] = _now()
	_undo[key] = undo
	if _is_mine():
		return _open_here(key, full, from, why, water)
	var words := {"do": "open", "key": key, "rows": full, "from": WorldNet.pack_vec3(zone.to_local(from))}
	if water > -INF:
		words["water"] = snappedf(zone.to_local(Vector3.UP * water).y, 0.01)
	_send(words, _teller)
	return [] as Array[Node3D]


## How likely a loose gun part is in it.
func part_chance(thing: Variant) -> float:
	if thing is Crate:
		return GunFind.IN_CRATE[clampi(thing.kind, 0, 2)]
	if thing is Searchable:
		return GunFind.IN_BOX[clampi(thing.kind, 0, 2)]
	if thing is Dictionary:
		return GunFind.IN_WRECK if thing.has("searched") else 0.0
	return float(GunFind.INDOORS.get(thing.get("style"), 0.0)) if thing is Node else 0.0


## And how likely a box of special rounds.
func rounds_chance(thing: Variant) -> float:
	if thing is Crate:
		return AmmoTypes.IN_CRATE[clampi(thing.kind, 0, 2)]
	if thing is Searchable:
		return AmmoTypes.IN_BOX[clampi(thing.kind, 0, 2)]
	if thing is Dictionary:
		return AmmoTypes.IN_WRECK if thing.has("searched") else 0.0
	return float(AmmoTypes.INDOORS.get(thing.get("style"), 0.0)) if thing is Node else 0.0


# A book that this player has not read, where such a book would lie. Every look that finds nothing
# makes the next one a little likelier.
func _book_in(thing: Variant) -> String:
	var skills := SkillTrees.live()
	if skills == null:
		return ""
	var book := ""
	if thing is Box:  # Before Searchable, which it is as well.
		book = String(BOOKS.get(thing.style, ""))
	elif thing is Searchable:
		book = "book_cars" if thing.kind == Searchable.Kind.TOOLBOX else ("book_locks" if thing.kind == Searchable.Kind.LOCKER else "")
	elif thing is Crate:
		book = "book_guns"
	elif thing is Dictionary and thing.has("searched"):
		book = "book_cars"
	return book if book != "" and skills.looks_for(book) else ""


func _open_here(key: int, rows: Array, from: Vector3, why: String, water: float) -> Array[Node3D]:
	# The player stands wherever the key reached from, so how far that is does not matter here.
	var out: Variant = rules.open(key, rows, Rules.spot_of(key))
	if out == null:
		_too_late(key)
	elif _runs_world():
		var high := zone.to_local(Vector3.UP * water).y if water > -INF else -INF
		world.supply_drops.rules.loot.spill(out, zone.to_local(from), zone.to_local(player.global_position), Spill.NEAR, high)
	else:
		return Spill.burst(world, from, out, why, water)
	return [] as Array[Node3D]


func _too_late(key: int) -> void:
	var undo: Callable = _undo.get(key, Callable())
	_undo.erase(key)
	if undo.is_valid():
		undo.call()
	if is_instance_valid(world.get("loot")):
		world.loot.hud.toast("Somebody got here first", DULL)


## What the mods and the gadgets add to a loot crate. It has no signal of its own.
func crate_extras(kind: int) -> Array:
	var rows: Array = []
	var mods := world.get_node_or_null(^"WeaponMods")
	if mods and kind == CrateMeshes.Kind.SUPPLY:
		var id: String = mods.roll("supply")
		if id != "":
			rows.append(["blueprint", 1, id])
	if kind == CrateMeshes.Kind.AMMO and randf() < GRENADE_CHANCE:
		rows.append(["40mm", randi_range(2, 3)])
	elif is_instance_valid(world.get("throwables")):
		var found: String = world.throwables.roll_for({CrateMeshes.Kind.SUPPLY: "supply", CrateMeshes.Kind.AMMO: "ammo"}.get(kind, ""))
		if found != "":
			rows.append([found, 1])
	return rows


# Each of them

func is_empty(thing: Variant) -> bool:
	var key := key_of(thing)
	return rules.is_empty(key) if _is_mine() else _told.has(key)


## Where it was meant to stand, and not where it was set down in the end: every game has to come
## to the same number, whoever was near it first.
func key_of(thing: Variant) -> int:
	if thing is Dictionary:
		if not thing.has("stock"):
			thing["stock"] = Rules.key_of(thing["spot"])
		return thing["stock"]
	if not thing.has_meta(&"stock"):
		var at: Vector3 = thing.spot if "spot" in thing else thing.position
		var over: Node = thing.get_parent()
		while over is Node3D and not (over as Node3D).global_transform.is_equal_approx(zone.global_transform):
			at = (over as Node3D).transform * at
			over = over.get_parent()
		# A till may stand on what is searched as well.
		thing.set_meta(&"stock", Rules.key_of(at + Vector3.UP * (0.5 if thing is Till else 0.0)))
	return thing.get_meta(&"stock")


func things() -> Array:
	var all: Array = []
	all.append_array(world.loot.crates)
	all.append_array(world.landmarks.stores.crates)
	all.append_array(world.wrecks.wrecks)
	all.append_array(world.no_fake.containers)
	all.append_array(world.trading.registers)
	var indoors := world.get_node_or_null(^"PoiInteriors")
	if indoors:
		all.append_array(indoors.boxes())
	var drains: Variant = world.get_node_or_null(^"StormDrains")
	if drains and drains.view:
		all.append_array(drains.view.caches)
	if is_instance_valid(world.get("water")):
		all.append_array(world.water.salvage.sites)
	var laid := world.get_node_or_null(^"MeleeFinds")
	if laid:
		all.append_array(laid.finds)
	var propane := world.get_node_or_null(^"PropaneTanks")
	if propane:
		all.append_array(propane.stands)
	var buried := world.get_node_or_null(^"BuriedStashes")
	if buried:
		all.append_array(buried.stashes)
	if is_instance_valid(world.get("logistics")):
		all.append_array(world.logistics.supplies.supplies.filter(func(one: Supply) -> bool: return not one.once))
	return all


static func is_open(thing: Variant) -> bool:
	if thing is Dictionary:
		return thing.get("searched", thing.get("looted", thing.get("taken")))
	if thing is Supply:
		return thing.left > 0.0
	return thing.is_open if thing is Crate else thing.looted


## Put it as it has to be: open if it is empty, and shut if there is something in it.
func settle(thing: Variant) -> void:
	var key := key_of(thing)
	_by_key[key] = thing
	if thing is Searchable:
		thing.mind_lock(key)
	var empty := is_empty(thing)
	if empty == is_open(thing) or _now() - _held.get(key, -INF) < HOLDS:
		return
	if empty:
		_show_open(thing)
	else:
		_shut(thing)


## Somebody else has opened it, so nobody here is paid for it or told of it.
func _show_open(thing: Variant) -> void:
	if thing is Dictionary:
		# What is far off may not have been built.
		if is_instance_valid(thing.get("node")):
			thing["node"].set_meta(NOT_MINE, true)
		thing["of"].show_open(thing)
		return
	var node: Node = thing
	node.set_meta(NOT_MINE, true)
	node.set_block_signals(true)
	if thing is Crate:
		if thing.grounded:
			thing.open()
	elif thing is Till:
		thing.crack()
	elif thing is Supply:
		thing.go()
	else:
		thing.search()
	node.set_block_signals(false)


func _shut(thing: Variant) -> void:
	if thing is Dictionary:
		if is_instance_valid(thing.get("node")):
			thing["node"].remove_meta(NOT_MINE)
		thing["of"].refill(thing)
		return
	thing.remove_meta(NOT_MINE)
	if thing is Supply:
		thing.come_back()
	else:
		thing.shut()


func _process(delta: float) -> void:
	_tick_shared(delta)
	if _is_mine():
		var spots: Array = [zone.to_local(player.global_position)]
		if _runs_world():
			spots = world._bodies(true).map(func(body: Node3D) -> Vector3: return zone.to_local(body.global_position))
		rules.tick(delta, spots)
		var news := rules.news()
		if _runs_world():
			for words in Rules.told_of(news):
				_send(words)
		for key: int in news[0] + news[1]:
			_settle_key(key)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	_turn = (_turn + 1) % TURNS
	if _turn == 0 or _all.is_empty():
		_all = things()
		_by_key.clear()
	for i in range(_turn, _all.size(), TURNS):
		if typeof(_all[i]) == TYPE_DICTIONARY or is_instance_valid(_all[i]):
			settle(_all[i])


func _settle_key(key: int) -> void:
	var thing: Variant = _by_key.get(key)
	if typeof(thing) == TYPE_DICTIONARY or typeof(thing) == TYPE_OBJECT and is_instance_valid(thing):
		settle(thing)


# In a shared world

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## On the relay one of the players does. The dedicated server has rules of its own.
func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and world.get("is_keeper") == true


## Nobody else has a say in what is empty. A world from before this never says anything.
func _is_mine() -> bool:
	return not Net.is_online() or _runs_world() or not _knows


## This game has just become the one that runs the zombies.
func take_over() -> void:
	if not Net.is_online():
		return
	if _knows:
		rules.path = ""
		rules.adopt(_told.keys())
	_knows = true


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller: int = int(world.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me:
		if _me == 0:
			# What is empty when they play alone says nothing about a shared world.
			rules.save()
			rules.path = ""
			rules.forget()
		elif me == 0 and DisplayServer.get_name() != "headless":
			rules.path = Rules.DEFAULT
			rules.load_all(Time.get_unix_time_from_system())
		_me = me
		_knows = false
		_told.clear()
		_teller = teller
		if me != 0:
			_send({"do": "hello"})
	elif teller != _teller:
		_teller = teller
		if teller != 0 and teller != me:
			_send({"do": "hello"}, teller)
	if _runs_world():
		_knows = true


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			if _runs_world():
				for words in rules.whole():
					_send(words, from)
		"open":
			var body: Variant = world.remotes.get(from)
			if not _runs_world() or not is_instance_valid(body) or body.is_down():
				return
			var spot := zone.to_local(body.global_position)
			if not rules.asked(data, spot, 1.4, world.supply_drops.rules.loot):
				_send({"do": "no", "key": data.get("key")}, from)
		_:
			if Net.using_dedicated or not _runs_world() and int(world._keeper) in [0, from]:
				_hear(data)


func _hear(data: Dictionary) -> void:
	if data.get("do") == "no":
		_too_late(int(data["key"]) if Rules.is_key(data.get("key")) else 0)
		return
	if data.get("keys") is not Array:
		return
	if data.get("first") == true:
		_told.clear()
		_knows = true
	for key: Variant in data["keys"]:
		if not Rules.is_key(key):
			continue
		if data.get("do") == "empty":
			_told[int(key)] = true
		else:
			_told.erase(int(key))
			_held.erase(int(key))
		if _knows:
			_settle_key(int(key))


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": "ow_box", "op": "ow_box"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)
