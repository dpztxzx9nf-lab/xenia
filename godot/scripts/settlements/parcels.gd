extends RefCounted
## What the small groups of settlement_plan.gd send to each other. Once one of them knows a player,
## they ask now and then whether a load could go with them. It is a thing in the pack like any other:
## it can lie in a trunk, drop with its owner, or be handed in by a friend. Nothing keeps anybody from
## opening it, either, but the one who sent it hears of that.
##
## What arrives goes into the stores that everybody sees, as with what is traded. Who sent what, and
## when, is in standing.gd.

const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Standing := preload("res://scripts/settlements/standing.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")

const REST := 2700.0  # Seconds of real time until the same people have another.
const SULK := 7200.0  # And if the last one was opened.
const GIVEN_UP := 3600.0  # So long after it left they stop waiting for word of it.
const OFFERED := 25.0  # Seconds for which it is held out.
const THANKS := 180.0  # In the worth that trade/goods.gd counts in.
const WORTH := {"carried": 6.0, "brought": 6.0, "late": 1.5, "opened": -14.0}
const LATE := 0.4  # Of it is still good.

## `item` is what is in the pack, and `n` of `what` is what it puts into `store`. `keeps` is for how
## many seconds it does, and `opened` what falls out of it.
const LOADS: Array[Dictionary] = [
	{"item": "town_corn", "from": &"ranch", "to": &"chapel", "label": "a sack of corn", "store": "meals", "what": "corn", "n": 5, "opened": [["food", 6, "corn"]],
		"ask": "There's people in the church at Silver Gulch feeding anybody who walks in. We've got corn to spare. Would you take them a sack?",
		"took": "Keep it dry. And tell them it's from us.", "lost": "Never heard if that corn got there. If it did, good. I won't ask.", "opened_says": "They never got that corn. Folks there were hungry. I hope it was good.",
		"got": "From the Hales? All this? I don't know them. I'd like to.", "knows": "The church sent word. That corn fed thirty people."},
	{"item": "town_fish", "from": &"crew", "to": &"ranch", "label": "a box of fish", "store": "food", "what": "fish", "n": 5, "keeps": 1800, "opened": [["food", 5, "fish"]],
		"ask": "That family in the barn, north of Main Town. They have corn and no meat. I have fish and no corn. Take them a box? It keeps for half an hour, no more.",
		"took": "Half an hour. After that you're carrying bait.", "lost": "That box never got there, did it. Well. The sea has more.", "opened_says": "You ate the Hales' fish. I can smell it on you from here.",
		"got": "Is that fish? Cole! Somebody sent us fish!", "late_says": "Oh. That's turned. We'll save what we can. It was good of them, and you.", "knows": "The Hales got the fish. They want to send corn. That's how it starts."},
	{"item": "town_water", "from": &"chapel", "to": &"crew", "label": "a can of well water", "store": "water", "what": "bottled_water", "n": 3, "opened": [["food", 4, "bottled_water"]],
		"ask": "The well out front still runs sweet. There's a crew in Gull Cove with the whole sea and nothing to drink. Would you carry them a can?",
		"took": "It's heavier than it looks. Most kindness is.", "lost": "I never heard about that water. I'm choosing to think that it got there.", "opened_says": "That water was for the crew. If you were that thirsty, I'd have given you your own.",
		"got": "That's well water. I'd forgotten that it doesn't taste of anything. Who sent this?", "knows": "Hester wrote to us. Two words. For her, I think that's a letter."},
]

var town: Node3D  # settlements.gd
var _out: Dictionary[int, float] = {}  # Load -> seconds for which it is still held out.
var _last := 0


func setup(host: Node3D) -> void:
	town = host


static func now() -> float:
	return Time.get_unix_time_from_system()


static func is_item(id: String) -> bool:
	return of_item(id) >= 0


static func of_item(id: String) -> int:
	return LOADS.find_custom(func(row: Dictionary) -> bool: return row["item"] == id)


static func from_of(n: int) -> int:
	return Town.find(LOADS[n]["from"])


static func to_of(n: int) -> int:
	return Town.find(LOADS[n]["to"])


static func _title(i: int) -> String:
	return String(Town.GROUPS[i]["name"])


static func news_id(n: int) -> StringName:
	return StringName("parcel:%s" % LOADS[n]["item"])


func carries(n: int) -> bool:
	return town.world.logistics != null and town.world.logistics.pack.count(LOADS[n]["item"]) > 0


## Every so often: where what is carried has to go is on the map for as long as it is.
func look() -> void:
	for n in LOADS.size():
		if not carries(n):
			News.forget(news_id(n))
		elif not News.knows(news_id(n)):
			var goal := to_of(n)
			var told := {"title": "For %s" % _title(goal), "line": "Take %s to %s" % [LOADS[n]["label"], Town.GROUPS[goal]["place"]], "at": Town.spot(goal, "table"), "tint": town.TINT, "waits": true}
			var left := _left_of(n)
			if left > 0.0 and is_finite(left):
				told["ends"] = left
			News.tell(news_id(n), told)


func forget() -> void:
	for n in LOADS.size():
		News.forget(news_id(n))


## For how long the one in this pack still keeps: INF if it always does. When it was sent goes with
## the thing itself, so it is the same for whoever carries it.
func _left_of(n: int) -> float:
	var pack: Variant = town.world.logistics.pack
	var at: int = pack.find(LOADS[n]["item"])
	if at < 0 or not LOADS[n].has("keeps"):
		return INF
	return float(LOADS[n]["keeps"]) - (now() - float(pack.slots[at].get("since", 0.0)))


# Whoever sends it

func _of_sender(i: int) -> int:
	return LOADS.find_custom(func(row: Dictionary) -> bool: return row["from"] == Town.GROUPS[i]["id"])


## Whether they would send something with this player now.
func is_ready(n: int) -> bool:
	var errand := Standing.errand(LOADS[n]["from"])
	return errand["sent"] == 0.0 and now() >= errand["next"] and not carries(n) and Standing.level(LOADS[n]["from"]) >= Standing.Level.KNOWN


## What the use key does with the first of them, or false if they have nothing to send.
func offer(i: int, each: Variant, key: String, pressed: bool) -> bool:
	var n := _of_sender(i)
	if n < 0 or each.number != Town.GROUPS[i]["people"][0] or each.spot == "bed" or not (town._foes.get(i, []) as Array).is_empty():
		return false
	var name: String = each.folk.person["name"]
	var errand := Standing.errand(LOADS[n]["from"])
	if errand["sent"] > 0.0 and now() - errand["sent"] > GIVEN_UP and not carries(n):
		town.prompt.offer(key, "Talk to %s" % name, town.TINT, each.folk.person["title"])
		if pressed:
			_say(each, LOADS[n]["lost"])
			Standing.set_errand(LOADS[n]["from"], 0.0, now())
		return true
	if not is_ready(n):
		_out.erase(n)
		return false
	if float(_out.get(n, 0.0)) > float(Time.get_ticks_msec()) / 1000.0:
		if town.world.logistics.pack.room_for({"id": LOADS[n]["item"], "n": 1}) < 1:
			town.prompt.say("Your Pack is Full", LootHud.GOLD, "They would send %s with you" % LOADS[n]["label"])
			return true
		town.prompt.offer(key, "Take the %s" % Trunk.ITEMS[LOADS[n]["item"]]["label"], town.TINT, "For %s" % Town.GROUPS[to_of(n)]["place"])
		if pressed:
			take(n, each)
		return true
	# Every other time they talk of something else.
	if each.said % 2 == 1:
		return false
	town.prompt.offer(key, "Talk to %s" % name, town.TINT, "They have something to ask you")
	if pressed:
		each.said += 1
		_say(each, LOADS[n]["ask"])
		_out[n] = float(Time.get_ticks_msec()) / 1000.0 + OFFERED
	return true


func take(n: int, each: Variant) -> bool:
	if not is_ready(n) or town.world.logistics.pack.put({"id": LOADS[n]["item"], "n": 1, "since": now()}) < 1:
		return false
	_out.erase(n)
	town.player.act("loot")
	Standing.set_errand(LOADS[n]["from"], now(), 0.0)
	_say(each, LOADS[n]["took"])
	look()
	return true


func _say(each: Variant, line: String) -> void:
	each.folk.says(line)
	each.talks = maxf(each.talks, town.Life.TALKS)


# Whoever gets it

## Which of them in this pack is for these people, or -1.
func brought(i: int) -> int:
	for n in LOADS.size():
		if to_of(n) == i and carries(n):
			return n
	return -1


func offer_table(i: int, key: String, pressed: bool) -> bool:
	var n := brought(i)
	if n < 0 or not town.lives.has(i) or town._halted.get(i, false):
		return false
	town.prompt.offer(key, "Hand Over the %s" % Trunk.ITEMS[LOADS[n]["item"]]["label"], town.TINT, "From %s" % _title(from_of(n)))
	if pressed:
		hand_over(n)
	return true


func hand_over(n: int) -> bool:
	var i := to_of(n)
	var late := _left_of(n) < 0.0
	if not town.lives.has(i) or not _out_of_pack(n):
		return false
	var row := LOADS[n]
	town.player.act("loot")
	town.fill(i, [[_store_of(n), row["what"], ceili(row["n"] * LATE) if late else row["n"]]])
	town.lives[i].says(row["late_says"] if late else row["got"], Town.GROUPS[i]["people"][0])
	Spill.burst(town.world, town.to_global(Town.spot(i, "table")) + Vector3.UP * 1.0, [["swap", THANKS * (LATE if late else 1.0), "pay"]], "From %s" % _title(i))
	Standing.set_errand(row["from"], 0.0, now() + REST)
	News.forget(news_id(n))
	town._meet(i)
	town._change(i, &"brought", WORTH["late" if late else "brought"])
	town._change(from_of(n), &"carried", WORTH["late" if late else "carried"])
	return true


static func _store_of(n: int) -> int:
	return (Town.GROUPS[to_of(n)]["stores"] as Array).find_custom(func(store: Dictionary) -> bool: return store["id"] == LOADS[n]["store"])


func _out_of_pack(n: int) -> bool:
	var pack: Variant = town.world.logistics.pack
	var at: int = pack.find(LOADS[n]["item"])
	return at >= 0 and not pack.take(at).is_empty()


## It is the player's to keep, if they can live with it.
func open(item: String) -> bool:
	var n := of_item(item)
	if n < 0 or not _out_of_pack(n):
		return false
	town.player.act("loot")
	Spill.burst(town.world, town.player.global_position + Vector3.UP * 1.0, LOADS[n]["opened"], "Out of %s" % LOADS[n]["label"])
	Standing.set_errand(LOADS[n]["from"], 0.0, now() + SULK)
	News.forget(news_id(n))
	town._change(from_of(n), &"opened", WORTH["opened"])
	town.prompt.toast("%s will hear of this" % _title(from_of(n)), UiKit.BAD)
	return true


## What they remember of it: [deed, line] for settlement_plan.gd's "recall".
static func recalls(i: int, deed: String) -> Array:
	for row in LOADS:
		if row["from"] == Town.GROUPS[i]["id"] and deed in ["carried", "opened"]:
			return [row["knows" if deed == "carried" else "opened_says"]]
		if row["to"] == Town.GROUPS[i]["id"] and deed == "brought":
			return ["You're the one who came all that way for strangers. We talk about that."]
	return []
