extends RefCounted
## What may be said about a base in a shared world, checked by the server and by every game.
##
## A base belongs to the game of whoever planted it, which keeps it on disk. While its owner is in
## the world everybody sees it standing. The clan are those the owner has let in: they can build,
## use the vault, work the gate and wake up there. Whatever they do is asked of the owner's game,
## so there is only ever one vault and one set of walls.

const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Terminal := preload("res://scripts/world_gen/clan_base_terminal.gd")

const MOST_CREW := 11
const MOST_CASH := 1000000
## How far from the core somebody may stand to do something in the base. Poses arrive a moment late.
const REACH := 26.0
const APART := 32.0  # Two bases closer than this would stand in each other.
## What somebody may ask of the owner.
const ASKS: Array[String] = ["join", "leave", "build", "gate", "put", "take", "mend", "power"]


static func clean(raw: Variant) -> Dictionary:
	if raw is not Dictionary or not ClanPass.is_uid(raw.get("uid")):
		return {}
	var at := ClanPass.place(raw.get("at"))
	if not at.is_finite() or not ClanPass.number(raw.get("yaw")):
		return {}
	var bays := {}
	var count := {}
	if raw.get("bays") is Dictionary:
		for i in Catalog.BAYS:
			var held: Variant = raw["bays"].get(str(i))
			if held is Dictionary and held.get("kind") is String and Catalog.fits(held["kind"], i) and int(count.get(held["kind"], 0)) < Catalog.most_of(held["kind"]) and ClanPass.number(held.get("tier")):
				count[held["kind"]] = int(count.get(held["kind"], 0)) + 1
				bays[str(i)] = {"kind": held["kind"], "tier": clampi(int(held["tier"]), 1, Catalog.max_tier(held["kind"]))}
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
	return {
		"wear": wear,
		"uid": raw["uid"], "owner": ClanPass.clean_name(raw.get("owner")),
		"clan": Terminal.clean_tag(raw["clan"]) if raw.get("clan") is String else "",
		"shared": raw.get("shared") == true, "banner": raw.get("banner") == true, "gate_locked": raw.get("gate_locked") == true, "shut_down": raw.get("shut_down") == true,
		"trim": _whole(raw.get("trim"), Catalog.TRIM.size() - 1), "accent": _whole(raw.get("accent"), Catalog.ACCENT.size() - 1),
		"walls": _whole(raw.get("walls"), Catalog.max_tier("walls")),
		"at": WorldNet.pack_vec3(at), "yaw": snappedf(float(raw["yaw"]), 0.001), "bays": bays, "crew": crew,
		"stash_cash": _whole(raw.get("stash_cash"), MOST_CASH), "stash_scrap": _whole(raw.get("stash_scrap"), MOST_CASH),
	}


## The owner always, and the clan while the owner shares it.
static func lets_in(row: Dictionary, uid: String) -> bool:
	return uid != "" and (row.get("uid") == uid or row.get("shared") == true and (row.get("crew", {}) as Dictionary).has(uid))


static func bunk_of(row: Dictionary) -> Vector3:
	return Catalog.bunk_stand(WorldNet.vec3(row["at"]), float(row["yaw"]), row["bays"])


static func _whole(told: Variant, most: int) -> int:
	return clampi(int(told), 0, most) if ClanPass.number(told) else 0
