extends RefCounted
## The contracts on the bounty boards. Which ones hang where follows from the world's clock alone,
## so every game that shares it reads the same boards. New ones go up every half hour.
##
## A contract is known by one number, and everything about it comes out of that number again. So it
## can still be done and paid long after its paper has come down.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Market := preload("res://scripts/black_market/market_sites.gd")
const Spawns := preload("res://scripts/wildlife/wildlife_spawns.gd")
const Goods := preload("res://scripts/wildlife/hunt_goods.gd")
const Trade := preload("res://scripts/trade/goods.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Zombie := preload("res://scripts/zombie.gd")

enum Kind { HOLDOUT, TARGET, CRATE, DELIVERY, HUNT }

const WINDOW := 1800.0  # Seconds.
const HUB := 0  # The board that everybody starts beside, with one of each kind.
const AT_HUB := 5
const AT_STALL := 4
const CLOSE := 6  # Out of this many of the nearest places one is picked.
const PARCEL := "parcel"
const PAY := {Kind.HOLDOUT: 260, Kind.TARGET: 300, Kind.CRATE: 120, Kind.DELIVERY: 170, Kind.HUNT: 150}
const BEAR_PAY := 280
const PLAN_ODDS := 0.4  # That a delivery pays a blueprint too.
const FLAT := 0.12
const CRATE_OUT := Vector2(150.0, 320.0)  # Metres from the place that it was meant for.

## Who they were, and what is known of them. The big ones take a lot of lead, the quick ones do not
## stand still for it.
const NAMED: Array[Array] = [
	["Deke Harlan", "Drove the tow truck out of Main Town", Zombie.Kind.BRUTE],
	["Nurse Odell", "Held the clinic until the last night", Zombie.Kind.RUNNER],
	["Big Ansel", "Threw hay bales for a living", Zombie.Kind.BRUTE],
	["The Night Clerk", "Still walks the halls he kept", Zombie.Kind.RUNNER],
	["Foreman Rusk", "Ran the crew at the mine", Zombie.Kind.BRUTE],
	["Marlo Finch", "Ran track. Still does", Zombie.Kind.RUNNER],
	["Deputy Crane", "Never handed in the vest", Zombie.Kind.BRUTE],
	["Captain Iversen", "Came ashore with the first of them", Zombie.Kind.BRUTE],
	["Lena Marsh", "Two scavengers went after her. None came back", Zombie.Kind.RUNNER],
	["The Butcher", "Nobody recalls the name, only the apron", Zombie.Kind.BRUTE],
	["Coach Bellamy", "Took the whole team down with him", Zombie.Kind.BRUTE],
	["Silas Pike", "Trapped these woods for forty years", Zombie.Kind.RUNNER],
]
## What is hunted: [what is brought back, how many].
const GAME: Array[Array] = [["bear_pelt", 1], ["wolf_pelt", 3], ["boar_hide", 2], ["deer_hide", 3]]
const FROM_TARGET: Array[String] = [Registry.ACOG, Registry.LONG_MAG, Registry.RAIL, Registry.OPTIC, Registry.CAN, Registry.DRUM]

static var _boards: Array[Dictionary] = []
static var _packs: Array[Array] = []
static var _known: Dictionary[int, Dictionary] = {}


static func window_of(clock: float) -> int:
	return int(floorf(maxf(clock, 0.0) / WINDOW))


static func left_of(clock: float) -> float:
	return WINDOW - fposmod(maxf(clock, 0.0), WINDOW)


## Each as {name, at, covered}, in the order of the stalls.
static func boards() -> Array[Dictionary]:
	if _boards.is_empty():
		_boards = Market.all()
	return _boards


static func count_of(board: int) -> int:
	return AT_HUB if board == HUB else AT_STALL


static func number(window: int, board: int, i: int) -> int:
	return window * 64 + board * 8 + i


static func is_number(id: int) -> bool:
	var board := id % 64 / 8
	return id >= 0 and board < boards().size() and id % 8 < count_of(board)


static func on_board(board: int, window: int) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	for i in count_of(board):
		made.append(of(number(window, board, i)))
	return made


## {id, kind, title, line, at, worth, pays, plan, part, board}, and what its kind needs: `site` of a holdout,
## `foe` with `who`, `to` which board, or `what` and `many` of a hunt. `at` is in world metres.
static func of(id: int) -> Dictionary:
	if not _known.has(id):
		if _known.size() > 200:
			_known.clear()
		_known[id] = _draw(id)
	return _known[id]


static func is_drawn(id: int) -> bool:
	return _known.has(id)


static func _draw(id: int) -> Dictionary:
	var window := id / 64
	var board := id % 64 / 8
	var i := id % 8
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([id, 7411])
	var here: Vector3 = boards()[board]["at"].origin if board != HUB else Places.field_site(&"main_street")
	# A stall leaves one kind out, another each time.
	var kind := (i if board == HUB else posmod(window + board + i, Kind.size())) as Kind
	var job := {"id": id, "kind": kind, "board": board, "plan": false, "part": "", "worth": PAY[kind]}
	match kind:
		Kind.HOLDOUT:
			var sites := range(Holdouts.count()).filter(func(n: int) -> bool: return Holdouts.pad_of(n) != &"camp")
			var site: int = _one_near(sites, here, dice, func(n: int) -> Vector3: return Holdouts.stand_of(n))
			job.merge({"site": site, "at": Holdouts.stand_of(site), "plan": true,
				"title": "Clear %s" % Holdouts.title_of(site), "line": "Start the generator there and hold it until it goes quiet"}, true)
		Kind.TARGET:
			if _packs.is_empty():
				_packs = Places.packs()
			var packs := _packs
			var pack: int = _one_near(range(packs.size()).filter(func(n: int) -> bool: return packs[n][4] >= 4), here, dice, func(n: int) -> Vector3: return _at(packs[n]))
			var who: Array = NAMED[posmod(window * 5 + board * 7, NAMED.size())]
			job.merge({"foe": who[2], "who": who[0], "at": _at(packs[pack]), "part": FROM_TARGET[dice.randi() % FROM_TARGET.size()],
				"title": "Put down %s" % who[0], "line": "%s. Last seen %s" % [who[1], _where(_at(packs[pack]))]}, true)
		Kind.CRATE:
			var place: StringName = _one_near(Places.poi_ids().filter(func(id: StringName) -> bool: return id != &"fire_lookout"), here, dice, Places.field_site)
			job.merge({"at": _off_course(Places.field_site(place), dice), "title": "Recover a lost supply crate",
				"line": "It was meant for %s and came down in the open" % Places.place_name(place)}, true)
		Kind.DELIVERY:
			var others := range(1, boards().size()).filter(func(n: int) -> bool: return n != board and boards()[n]["name"] != "Black Market Station")
			var to: int = _one_near(others, here, dice, func(n: int) -> Vector3: return boards()[n]["at"].origin)
			job.merge({"to": to, "at": boards()[to]["at"].origin, "plan": dice.randf() < PLAN_ODDS,
				"title": "Deliver a part to %s" % boards()[to]["name"], "line": "Sealed, and it stays sealed. It goes in your field pack"}, true)
		Kind.HUNT:
			job.merge(_hunt(here, posmod(window + board, GAME.size()), dice), true)
	# Far out they pay more.
	job["worth"] = snappedi(Worth.pay(job["at"], roundi(job["worth"] * dice.randf_range(0.9, 1.15))), 10)
	# Everybody reads the same on the paper, so it is drawn with the job.
	var purse := RandomNumberGenerator.new()
	purse.seed = hash([id, 5023])
	job["pays"] = Trade.draw(job["worth"], "pay", purse)
	return job


static func _hunt(here: Vector3, first: int, dice: RandomNumberGenerator) -> Dictionary:
	for reach: float in [900.0, 2200.0]:
		for n in GAME.size():
			var game: Array = GAME[(first + n) % GAME.size()]
			var found := _lairs(game[0], Vector2(here.x, here.z), reach)
			if found.is_empty():
				continue
			var spot: Vector2 = found[dice.randi() % found.size()]["spot"]
			var called := String(Goods.PELTS[game[0]]["label"])
			var bear: bool = game[0] == "bear_pelt"
			return {"what": game[0], "many": game[1], "at": Vector3(spot.x, Places.height_at(spot.x, spot.y), spot.y),
				"worth": BEAR_PAY if bear else PAY[Kind.HUNT], "part": FROM_TARGET[dice.randi() % 3] if bear else "",
				"title": "Bring in a %s" % called if game[1] == 1 else "Bring in %d %ss" % [game[1], called],
				"line": "Tracks were seen %s. Hand it over at any board" % _where(Vector3(spot.x, 0, spot.y))}
	return {"what": "deer_hide", "many": 3, "at": here, "title": "Bring in 3 Deer Hides", "line": "Hand them over at any board"}


static func _lairs(what: String, here: Vector2, reach: float) -> Array[Dictionary]:
	match what:
		"bear_pelt":
			return Spawns.bears_near(here, reach)
		"wolf_pelt":
			return Spawns.packs_near(here, reach)
		"boar_hide":
			return Spawns.sounders_near(here, reach)
	return Spawns.herds_near(here, reach)


## Not always the same ones, and never one that is right there already.
static func _one_near(all: Array, here: Vector3, dice: RandomNumberGenerator, where: Callable) -> Variant:
	var gaps := {}
	for each: Variant in all:
		var at: Vector3 = where.call(each)
		gaps[each] = Vector2(at.x - here.x, at.z - here.z).length()
	var far := all.filter(func(each: Variant) -> bool: return gaps[each] > 60.0)
	far.sort_custom(func(a: Variant, b: Variant) -> bool: return gaps[a] < gaps[b])
	return far[dice.randi() % mini(CLOSE, far.size())]


## Open country beside a place, where a crate can lie without being in anything. The flattest there is,
## if none of it is really flat.
static func _off_course(place: Vector3, dice: RandomNumberGenerator) -> Vector3:
	var best := Vector2(place.x + CRATE_OUT.y, place.z)
	var least := INF
	for attempt in 40:
		var spot := Vector2(place.x, place.z) + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(CRATE_OUT.x, CRATE_OUT.y + attempt * 8.0)
		var slope := Places.field().slope_at(spot.x, spot.y)
		if slope < least and Spawns.open_ground(spot.x, spot.y, 14.0, 30.0):
			best = spot
			least = slope
			if slope < FLAT:
				break
	return Vector3(best.x, Places.height_at(best.x, best.y), best.y)


static func _at(row: Array) -> Vector3:
	return Vector3(row[0], row[1], row[2])


## "just north of Maple Heights". Everybody knows the places, and nobody the country between them.
static func _where(at: Vector3) -> String:
	var best := &"main_street"
	var least := INF
	for id: StringName in Places.poi_ids():
		var middle := Places.field_site(id)
		var gap := Vector2(at.x - middle.x, at.z - middle.z).length()
		if gap < least:
			least = gap
			best = id
	if least < 160.0:
		return "in %s" % Places.place_name(best)
	var off := at - Places.field_site(best)
	var way: String = ["east", "south", "west", "north"][posmod(roundi(atan2(off.z, off.x) / (PI * 0.5)), 4)]
	return "%s %s of %s" % ["just" if least < 700.0 else "well", way, Places.place_name(best)]


## What a lost crate still holds.
static func crate_rows(id: int, bonus: float) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([id, 91])
	return [["swap", roundi(80 * bonus), "workshop"], ["scrap", roundi(35 * bonus)], ["ammo", 1], ["medkit", 1],
		["gun", 1, Pickup.RARE[dice.randi() % Pickup.RARE.size()], Rarity.roll("supply_drop", dice, bonus > 1.0)]]


## As it stands on the paper: "8 hardware, 3 coffee and a blueprint".
static func pay_words(job: Dictionary) -> String:
	var words: Array = (job["pays"] as Array).map(func(row: Array) -> String: return Trade.row_words([row]))
	if job["plan"]:
		words.append("a blueprint")
	if job["part"] != "":
		words.append(Registry.label_of(job["part"]))
	return Trade.joined(words)
