extends RefCounted
## What may be said about a base in a shared world, checked by the server and by every game.
##
## A base belongs to the game of whoever planted it, which keeps it on disk. While its owner is in
## the world everybody sees it standing. The clan are those the owner has let in: they can build,
## use the vault, work the gate and wake up there. Whatever they do is asked of the owner's game,
## so there is only ever one vault and one set of walls.

const Pull := preload("res://scripts/player_bases/base_pull.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Goods := preload("res://scripts/trade/goods.gd")
const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const Larder := preload("res://scripts/player_bases/base_larder.gd")
const Prod := preload("res://scripts/player_bases/base_production.gd")
const Talents := preload("res://scripts/player_bases/base_talents.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")
const Household := preload("res://scripts/survivors/household.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const Hold := preload("res://scripts/player_bases/base_hold.gd")

const MOST_CREW := 11
const MOST_STORED := 1000000
const MOST_FOLK := 12
## How far from the core somebody may stand to do something in the base. Poses arrive a moment late.
const REACH := 26.0
const APART := 32.0  # Two bases closer than this would stand in each other.
## What somebody may ask of the owner.
const ASKS: Array[String] = ["join", "leave", "build", "gate", "put", "take", "mend", "power", "loot", "farm", "path", "shelf", "brace", "flood", "ditch", "aid", "larder", "move", "branch", "swap", "prod", "hold", "spec", "fuel", "trap", "dress"]
## Of what is in a vault, how much falls out for anybody to take once it is broken open.
const SPILLS := 0.5
## What a raider's hits do to walls and machines, in their hit points for one point of weapon damage,
## and the most that one raider gets through in a second, whatever they carry.
const PER_HIT := 1.6
const PER_BLAST := 18.0
const HITS := {"rate": 14.0, "most": 24.0}
const BLASTS := {"rate": 20.0, "most": 160.0}
const STRIKE_REACH := 200.0


static func clean(raw: Variant) -> Dictionary:
	if raw is not Dictionary or not ClanPass.is_uid(raw.get("uid")):
		return {}
	var at := ClanPass.place(raw.get("at"))
	if not at.is_finite() or not ClanPass.number(raw.get("yaw")):
		return {}
	var hold := Hold.infer(raw)
	var bays := {}
	var count := {}
	if raw.get("bays") is Dictionary:
		for i in Catalog.BAYS:
			var held: Variant = raw["bays"].get(str(i))
			var row := Catalog.clean_bay(held, i)
			if not row.is_empty() and int(count.get(row["kind"], 0)) < Catalog.most_of(row["kind"]) and ClanPass.number(held.get("tier")):
				count[row["kind"]] = int(count.get(row["kind"], 0)) + 1
				bays[str(i)] = row
	var crew := {}
	if raw.get("crew") is Dictionary:
		for uid: Variant in raw["crew"]:
			if ClanPass.is_uid(uid) and crew.size() < MOST_CREW:
				crew[uid] = ClanPass.clean_name(raw["crew"][uid])
	var wear := {}
	if raw.get("wear") is Dictionary:
		for part: Variant in raw["wear"]:
			var worn := _whole(raw["wear"][part], 100)
			if Catalog.is_part(part) and worn > 0:
				wear[part] = worn
	var hardware := _whole(raw.get("stash_hardware", old_cash(raw.get("stash_cash"))), MOST_STORED)
	var scrap := _whole(raw.get("stash_scrap"), MOST_STORED)
	var told: Array = raw["loose"] if raw.get("loose") is Array and (raw["loose"] as Array).size() == 2 else [0, 0]
	return {
		"wear": wear, "loose": [_whole(told[0] if raw.has("stash_hardware") else cash_lost(told[0]), hardware), _whole(told[1], scrap)],
		"uid": raw["uid"], "owner": ClanPass.clean_name(raw.get("owner")),
		"clan": ClanTag.clean_tag(raw["clan"]) if raw.get("clan") is String else "",
		"shared": raw.get("shared") == true, "banner": raw.get("banner") == true, "gate_locked": raw.get("gate_locked") == true, "shut_down": raw.get("shut_down") == true,
		"unlit": raw.get("unlit") == true, "stove": raw.get("stove") == true,
		"stir": clampf(float(raw["stir"]), -1.0, Pull.MOST_STIR) if ClanPass.number(raw.get("stir")) else -1.0,
		"trim": _whole(raw.get("trim"), Catalog.TRIM.size() - 1), "accent": _whole(raw.get("accent"), Catalog.ACCENT.size() - 1),
		"walls": _whole(raw.get("walls"), Catalog.max_tier("walls")),
		"held": _whole(raw.get("held"), 9999), "works": clean_works(raw.get("works")),
		"hold": hold, "rank": hold, "proving": _whole(raw.get("proving"), Hold.MOST), "raid_ready": raw.get("raid_ready") == true,
		"fuel": clampf(float(raw["fuel"]), 0.0, Hold.FUEL_MOST) if ClanPass.number(raw.get("fuel")) else 40.0,
		"propane": _whole(raw.get("propane"), Hold.PROPANE_MOST),
		"depot": clampf(float(raw["depot"]), 0.0, Hold.DEPOT_MOST) if ClanPass.number(raw.get("depot")) else 0.0,
		"traps": Hold.clean_traps(raw.get("traps")), "lamps": Hold.clean_lights(raw.get("lamps")),
		"shape": Hold.clean_shape(raw.get("shape")), "paint": Hold.clean_paint(raw.get("paint")),
		"sign": Hold.clean_sign(raw.get("sign")), "furniture": Hold.clean_furniture(raw.get("furniture")),
		"trophies": Hold.clean_trophies(raw.get("trophies")),
		"land": raw["land"] if raw.get("land") is Dictionary else {},
		"flood": _side(raw.get("flood"), -1), "ditch": _side(raw.get("ditch"), -2),
		"at": WorldNet.pack_vec3(at), "yaw": snappedf(float(raw["yaw"]), 0.001), "bays": bays, "crew": crew,
		"farm": Farm.clean(raw.get("farm"), bays), "paths": Talents.clean(raw.get("paths"), raw["uid"], crew),
		"folk": clean_folk(raw.get("folk")),
		"stash_hardware": hardware, "stash_scrap": scrap, "larder": Larder.clean(raw.get("larder")),
		"prod": Prod.clean(raw.get("prod"), bays),
	}


## What was taken of it, rounded the other way, so that nobody loses more than they had lost.
static func cash_lost(told: Variant) -> int:
	return maxi(0, int(told)) / Goods.HARDWARE if ClanPass.number(told) else 0


## A vault from when there was cash, in Hardware of the same worth or a little more.
static func old_cash(told: Variant) -> int:
	return ceili(float(told) / Goods.HARDWARE) if ClanPass.number(told) and float(told) > 0.0 else 0


## The owner always, and the clan while the owner shares it.
static func lets_in(row: Dictionary, uid: String) -> bool:
	return uid != "" and (row.get("uid") == uid or row.get("shared") == true and (row.get("crew", {}) as Dictionary).has(uid))


## Whether two people are in one clan, going by any of these bases.
static func allied(bases: Array, one: String, other: String) -> bool:
	return one != "" and other != "" and (one == other or bases.any(func(row: Dictionary) -> bool: return lets_in(row, one) and lets_in(row, other)))


## There is nothing to raid in a base without a vault, so whoever has only begun is left in peace.
static func raidable(row: Dictionary) -> bool:
	return int(row.get("hold", 1)) >= 1 or (row.get("bays", {}) as Dictionary).values().any(func(held: Dictionary) -> bool: return held["kind"] == "vault")


## How much of what somebody says they did to a base counts. `purse` is theirs, and fills with time.
static func allow(purse: Dictionary, amount: float, blast: bool, clock: float) -> float:
	var plan: Dictionary = BLASTS if blast else HITS
	var key := "blast" if blast else "hits"
	var had: Array = purse.get(key, [plan["most"], clock])
	var left := minf(float(had[0]) + (clock - float(had[1])) * float(plan["rate"]), plan["most"])
	var given := clampf(amount * (PER_BLAST if blast else PER_HIT), 0.0, maxf(left, 0.0))
	purse[key] = [left - given, clock]
	return given


static func bunk_of(row: Dictionary) -> Vector3:
	return Catalog.bunk_stand(WorldNet.vec3(row["at"]), float(row["yaw"]), row["bays"])


## The survivors who live there: [who, when they came].
static func clean_folk(raw: Variant) -> Array:
	var found: Array = []
	if raw is Array:
		for row: Variant in (raw as Array).slice(0, MOST_FOLK):
			if row is Array and (row as Array).size() >= 2 and People.is_one(row[0]) and ClanPass.number(row[1]) and not found.any(func(had: Array) -> bool: return had[0] == int(row[0])):
				found.append(Household.clean(row))
	return found


static func clean_works(raw: Variant) -> Dictionary:
	var found := {}
	if raw is Dictionary:
		for kind: String in Catalog.WORKS:
			var tier := _whole(raw.get(kind), Catalog.max_tier(kind))
			if tier > 0:
				found[kind] = tier
	return found


## One of the four sides, or a number below zero for none, -1 if nothing is said.
static func _side(told: Variant, least: int) -> int:
	return clampi(int(told), least, 3) if ClanPass.number(told) else -1


static func _whole(told: Variant, most: int) -> int:
	return clampi(int(told), 0, most) if ClanPass.number(told) else 0
