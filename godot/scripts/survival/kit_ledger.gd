extends RefCounted
## The dropped kits of a shared world, as the dedicated server keeps them: who may take which, and
## that each is only ever taken once. dropped_kit_system.gd asks `may_take` as well, so that
## a prompt never promises what the server then refuses.
##
## Clocks differ from one computer to the next, so a kit is sent with its age in seconds.

const LOCK_SEC := 600
const LIFE_SEC := 1200
const REACH := 5.5  # Poses arrive a moment late.
const MOST_EACH := 6
const MOST := 120
const LONGEST := 9000  # In letters, as JSON.

var rows: Dictionary[String, Dictionary] = {}
var taken: Dictionary[String, int] = {}  # id -> when it may be forgotten


## The first ten minutes are for whoever dropped it and their clan, the next ten for anyone.
static func may_take(row: Dictionary, uid: String, age: int) -> bool:
	if age >= LIFE_SEC:
		return false
	return age >= LOCK_SEC or uid != "" and (uid == row.get("uid", "") or uid in row.get("mates", []))


## Fills in {id, uid, owner, mates, at, died, kit} from what was sent, or {} if it makes no sense.
static func clean(raw: Variant, now: int) -> Dictionary:
	if raw is not Dictionary or not raw.get("id") is String or not ClanPass.number(raw.get("age")) or not ClanPass.is_uid(raw.get("uid")):
		return {}
	var id := String(raw["id"])
	var at := ClanPass.place(raw.get("p"))
	var age := int(raw["age"])
	if id == "" or id.length() > 48 or not at.is_finite() or age < 0 or age >= LIFE_SEC:
		return {}
	var mates: Array = (raw["mates"] as Array).slice(0, 32).filter(ClanPass.is_uid) if raw.get("mates") is Array else []
	return {
		"id": id, "uid": raw["uid"], "owner": ClanPass.clean_name(raw.get("owner")), "mates": mates, "at": at,
		"died": now - age, "kit": raw["kit"] if raw.get("kit") is Dictionary else {}, "notice": false, "clan": "", "peer": 0,
	}


static func told(row: Dictionary, now: int, with_kit: bool) -> Dictionary:
	var words := {
		"id": row["id"], "uid": row.get("uid", ""), "owner": row.get("owner", ""), "mates": row.get("mates", []),
		"p": WorldNet.pack_vec3(row["at"]), "age": maxi(0, now - int(row["died"])),
	}
	if with_kit:
		words["kit"] = row.get("kit", {})
	return words


## &"new", &"known", &"gone" when it has been taken already, or &"" when it is refused.
func drop(raw: Variant, uid: String, now: int) -> StringName:
	sweep(now)
	var row := clean(raw, now)
	if row.is_empty() or uid == "" or row["uid"] != uid or JSON.stringify(row["kit"]).length() > LONGEST:
		return &""
	if taken.has(row["id"]):
		return &"gone"
	if rows.has(row["id"]):
		return &"known"
	var theirs := rows.values().filter(func(each: Dictionary) -> bool: return each["uid"] == uid)
	if theirs.size() >= MOST_EACH:
		theirs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["died"] < b["died"])
		rows.erase(theirs[0]["id"])
	elif rows.size() >= MOST:
		return &""
	rows[row["id"]] = row
	return &"new"


## The kit, for the first who may have it. `why` it is refused goes into `said`.
func take(id: String, uid: String, spot: Vector3, now: int, said: Dictionary = {}) -> Dictionary:
	sweep(now)
	if not rows.has(id):
		said["why"] = "gone" if taken.has(id) else "unknown"
		return {}
	var row := rows[id]
	if not may_take(row, uid, now - int(row["died"])):
		said["why"] = "locked"
		return {}
	if spot.distance_to(row["at"]) > REACH:
		said["why"] = "far"
		return {}
	rows.erase(id)
	taken[id] = now + LIFE_SEC
	return row


func sweep(now: int) -> void:
	for id: String in rows.keys():
		if now - int(rows[id]["died"]) >= LIFE_SEC:
			rows.erase(id)
	for id: String in taken.keys():
		if now >= taken[id]:
			taken.erase(id)
