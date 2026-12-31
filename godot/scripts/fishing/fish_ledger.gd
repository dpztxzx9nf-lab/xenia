extends RefCounted
## Which fish of the shared world somebody has had on the hook. The world server keeps it by what the
## rods of its players say, tells everybody of each one, and tells whoever arrives of all of them, so
## that nobody meets a fish that is caught already.

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const Waters := preload("res://scripts/fishing/fish_waters.gd")
const Angler := preload("res://scripts/fishing/angler_guest.gd")

const FAR := 70.0  # Metres from somebody's feet to the stretch of water where their fish lives.
const MOST := 600

var gone: Dictionary[String, float] = {}  # Their key, and when by the world's clock.


## The key of a fish that is newly gone, from what a rod says and where its owner stands, or "".
func hear(rod: Variant, spot: Vector3, now: float) -> String:
	if rod is not Array or rod.size() < 9 or not ClanPass.number(rod[0]) or int(rod[0]) not in [Angler.FIGHT, Angler.SHOW] or rod[8] is not String:
		return ""
	var key: String = rod[8]
	if gone.has(key) and (not Catalog.LEGENDS.has(key) or now - gone[key] < Catalog.REST_LEGEND) or not _may_be(key, spot, now):
		return ""
	if gone.size() >= MOST:
		_forget(now)
	if gone.size() >= MOST:
		return ""
	gone[key] = now
	return key


## All that are still gone, as pairs of a key and how many seconds ago.
func rows(now: float) -> Array:
	_forget(now)
	return gone.keys().map(func(key: String) -> Array: return [key, snappedf(now - gone[key], 0.1)])


## Whether there can be such a fish so near to them at this time.
static func _may_be(key: String, spot: Vector3, now: float) -> bool:
	if Catalog.LEGENDS.has(key):
		return absf((Catalog.LEGENDS[key]["at"] as Vector2).y - spot.z) < FAR
	var parts := key.split(".")
	if key.length() > 40 or parts.size() != 4 or not (parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int() and (parts[3].is_valid_int() or parts[3] == "b")):
		return false
	var home := (Vector2(parts[0].to_int(), parts[1].to_int()) + Vector2.ONE * 0.5) * Waters.CELL
	return home.distance_to(Vector2(spot.x, spot.z)) < FAR and absf(parts[2].to_int() - now / Waters.EPOCH) < 3.0


func _forget(now: float) -> void:
	for key: String in gone.keys():
		if now - gone[key] > (Catalog.REST_LEGEND if Catalog.LEGENDS.has(key) else Waters.EPOCH * 2.0):
			gone.erase(key)
