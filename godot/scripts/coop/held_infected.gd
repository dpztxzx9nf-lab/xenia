extends RefCounted
## Infected that belong to something in a shared world, such as a holdout or a supply drop. They are
## ordinary zombies of that world, so everybody sees them, is hunted by them and can shoot them.
## `host` is whoever runs the zombies: dedicated_server.gd, or open_world.gd on the relay.

const Places := preload("res://scripts/world_gen/live_places.gd")

## An update with more zombies than this is thrown away by the other games.
const ROOM := 40


static func has_room(host: Node, at: Vector3) -> bool:
	return host._zombies.size() < ROOM and host.hold_ready(at)


static func raise(host: Node, at: Vector3, kind: int, near: Vector3, state := 0) -> CharacterBody3D:
	var pack := pack_near(host, near)
	var zombie: CharacterBody3D = host.raise_held(at, kind, pack, state)
	host._packs[pack]["left"] += 1
	return zombie


## It is about more than its pack, so it is not put to sleep with that.
static func stays(zombie: Node3D) -> bool:
	return zombie.siege != null or zombie.has_meta(&"on_guard")


static func put_away(host: Node, ids: Array) -> void:
	for id: int in ids:
		var gone: Node = host._zombies.get(id)
		if gone == null:
			continue
		host._zombies.erase(id)
		var pack := int(gone.get_meta("pack"))
		host._packs[pack]["left"] = maxi(0, int(host._packs[pack]["left"]) - 1)
		gone.remove_from_group("zombies")
		gone.queue_free()


## Every zombie is counted in one of the world's packs. The nearest will do, as for the bunkers.
static func pack_near(host: Node, at: Vector3) -> int:
	var best := 0
	for k in mini(Places.pack_count(), host._packs.size()):
		if flat(host._packs[k]["at"], at) < flat(host._packs[best]["at"], at):
			best = k
	return best


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
