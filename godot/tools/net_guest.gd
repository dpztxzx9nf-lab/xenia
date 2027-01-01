extends RefCounted
## One guest of a world server, for the checks that run several on one machine.
## In a file of its own: with it inside qa_coop_shared_net.gd nothing could extend that check.

const Enet := preload("res://scripts/enet_link.gd")
const Drops := preload("res://scripts/world_gen/supply_drops/drop_rules.gd")

var link := Enet.new()
var secret := ""
var id := 0
var at := Vector3.ZERO
var log: Array[Dictionary] = []
var holdouts: Array = []
var you := {}  # What the last update said of this guest,
var others: Array = []  # and of the rest.
var jobs: Array = []
var doors: Array = []
var drops: Array = []
var lying: Dictionary[int, Dictionary] = {}  # What this guest knows to lie on the ground,
var mine: Array[int] = []  # and what of it they were given.
var state := {}  # What else this guest's own state says.

func _init(letter: String) -> void:
	secret = letter.repeat(48)

func uid() -> String:
	return ClanPass.uid_of(secret)

func say(op: String, words: Dictionary) -> void:
	words["op"] = op
	link.send(words, true)

func heard(op: String, what: String) -> Array:
	return log.filter(func(data: Dictionary) -> bool: return data["op"] == op and data.get("do") == what)

func open(port: int) -> void:
	link.connected.connect(func(_who: ENetPacketPeer) -> void:
		link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}, "vaults": 1}, true))
	link.received.connect(_on_packet)
	link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

func row_of(who: int) -> Dictionary:
	var found := others.filter(func(row: Dictionary) -> bool: return int(row["id"]) == who)
	return found[0] if found else {}

func pose() -> void:
	link.send({"op": "pose", "p": [at.x, at.y, at.z], "q": [0, 0, 0, 1], "s": 0.0}.merged(state), false)

func close() -> void:
	if link.peer:
		link.peer.peer_disconnect_now()
	for i in 6:
		link.poll()
	link.close()

func _on_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	match data.get("op"):
		"welcome":
			id = int(data["id"])
			at = WorldNet.vec3(data["spawn"])
		"ow_wild", "ow_wild_do", "coop_raid_state", "ow_flare", "ow_fly", "ow_heli", "ow_throw", "ow_fires", "ow_boat", "ow_prop", "ow_props", "ow_siege", "ow_sieges", "ow_grid", "ow_bases", "ow_foundry", "ow_base_flip":
			log.append(data)
		"respawn", "correct":
			at = WorldNet.vec3(data["p"])
		"snap":
			you = data["you"]
			others = data["players"]
		"ow_hold":
			holdouts = data["rows"]
			jobs = data["jobs"]
			doors = data["doors"]
		"ow_air":
			if data.has("rows"):
				drops = Drops.checked(data["rows"])
			for id: Variant in data.get("ids", []):
				lying.erase(int(id))
				if int(data["by"]) == self.id:
					mine.append(int(id))
			if data.has("but"):
				lying.clear()
			lying.merge(Drops.Loot.checked(data.get("things")))
		"ow_base", "ow_pack", "ow_box", "ow_transit", "ow_dogs", "ow_fish", "ow_folk", "ow_walk", "ow_story", "ow_town", "ow_swap", "hurt", "feed", "ow_raid":
			log.append(data)
