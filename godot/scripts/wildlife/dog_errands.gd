extends RefCounted
## Sending a dog. The player looks at something and says so, and one dog goes: for an infected that
## it is to fight, for something small that it can carry back, or to look round a place ahead.
## Which one goes depends on what each is good at, how near it is and what it has learned.

const Aim := preload("res://scripts/aim_use.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rabbit := preload("res://scripts/wildlife/wildlife_rabbit.gd")
const HOLD := 0.34  # Seconds that the ping button is held before it means "go there".
const SIGHT := 110.0
const WORDS := {&"get": "attacking", &"fetch": "fetching", &"go": "scouting"}
## What a dog can carry in its mouth.
const LIGHT: Array[int] = [Pickup.Kind.AMMO, Pickup.Kind.MEDKIT, Pickup.Kind.HARDWARE, Pickup.Kind.SCRAP, Pickup.Kind.BANDAGE, Pickup.Kind.FOOD, Pickup.Kind.ANTIBIOTICS, Pickup.Kind.GOODS]

var life: Node3D
var sent := 0

var _held := 0.0
var _done := false


func _init(manager: Node3D) -> void:
	life = manager


## The button that marks a place, held on.
func tick(delta: float) -> void:
	var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
	if not down or not can_send():
		_held = 0.0
		_done = false
		return
	_held += delta
	if _held >= HOLD and not _done:
		_done = true
		send()


func can_send() -> bool:
	var player: CharacterBody3D = life.player
	return not (life.crew.dogs.is_empty() or player.dying or player.in_match or player.overlay_locked or player.chat_controls_locked or player.match_controls_locked or Boot.map_open or life.riding())


## For the gadget wheel: [words, whether it does anything].
func words() -> Array:
	if life.crew.dogs.is_empty():
		return ["No dogs yet", false]
	if _ready_ones().is_empty():
		return ["No dog is with you", false]
	return ["Let go to send one where you look", true]


func _ready_ones() -> Array[Node3D]:
	return life.crew.along().filter(func(dog: Node3D) -> bool: return not dog.downed and dog.position.distance_to(life.here) < 60.0)


func send() -> bool:
	var target := aimed()
	if target.is_empty():
		return false
	return send_to(target[0], target[1], target[2])


## `what` is "get", "fetch" or "go", with whom or what, and where in world metres.
func send_to(what: StringName, whom: Node3D, at: Vector3) -> bool:
	var dogs := _ready_ones()
	if dogs.is_empty():
		life.say("No dog is with you", life.Cue.AMBER)
		return false
	var free := dogs.filter(func(dog: Node3D) -> bool: return dog.errand == &"")
	var pool: Array = free if not free.is_empty() else dogs
	var best: Node3D = pool[0]
	for dog: Node3D in pool:
		if fitness(dog, what, at) > fitness(best, what, at):
			best = dog
	sent += 1
	_whistle()
	best.send(what, whom, at)
	life.say("%s: %s" % [best.dog_name, {&"get": "Get it", &"fetch": "Bring it", &"go": "Go and look"}[what]])
	return true


func _whistle() -> void:
	life.Audio.play("whistle", life.player.global_position + Vector3.UP * 1.6)


func fitness(dog: Node3D, what: StringName, at: Vector3) -> float:
	var worth: float = float(dog.skills[what]) * 0.8 + dog.strength() * 0.5 + dog.wind * 0.3 - dog.position.distance_to(at) * 0.02
	match what:
		&"get":
			worth += float(dog.breed["bite"]) + dog.nature["bold"] + dog.health / dog.full_health
		&"fetch":
			worth += (1.0 if dog.coat == "lab" else 0.0) + dog.nature["close"] * 0.5
		&"go":
			worth += float(dog.breed["ears"]) * 0.015 + dog.nature["clever"] * 0.5
	return worth


## [what, with whom, where] the player looks at, or nothing.
func aimed() -> Array:
	var view := Aim._view_of(life.player)
	if view.is_empty():
		return []
	var from: Vector3 = view[0]
	var ahead: Vector3 = view[1]
	var hit: Dictionary = life.ray(life.to_local(from + ahead * float(view[4])), life.to_local(from + ahead * SIGHT))
	var far: float = from.distance_to(hit["position"]) if not hit.is_empty() else SIGHT
	var best := []
	var least := 1.0
	for foe: Variant in life.dog_foes():
		if not is_instance_valid(foe):
			continue
		var middle: Vector3 = foe.global_position + Vector3.UP * 0.9
		var off := _off(from, ahead, middle, far + 1.2, 0.75)
		if off < least:
			least = off
			best = [&"get", foe, life.to_local(foe.global_position)]
	if not best.is_empty():
		return best
	for thing: Node3D in light_things():
		var off := _off(from, ahead, thing.global_position, far + 0.8, 0.45)
		if off < least:
			least = off
			best = [&"fetch", thing, life.to_local(thing.global_position)]
	if not best.is_empty():
		return best
	return [&"go", null, _ground(from, ahead, hit)]


## How far beside the line of sight something is, as a share of what is allowed at that distance.
static func _off(from: Vector3, ahead: Vector3, at: Vector3, far: float, room: float) -> float:
	var out := at - from
	var along := out.dot(ahead)
	if along < 0.5 or along > far:
		return INF
	return (out - ahead * along).length() / (room + along * 0.022)


## What lies about here that a dog could bring.
func light_things() -> Array[Node3D]:
	var found: Array[Node3D] = []
	var loot: Variant = life.world.get("loot")
	if is_instance_valid(loot):
		for pickup: Node3D in loot._all_pickups():
			if pickup.kind in LIGHT and pickup.is_ready() and not pickup.ask.is_valid() and not pickup.has_meta(&"dog"):
				found.append(pickup)
	for body: Variant in life.carcasses:
		if is_instance_valid(body) and body is Rabbit and not body.dressed and not is_instance_valid(body.held_by):
			found.append(body)
	return found


## The floor at the end of that look: where it lands, at the foot of a wall, or as far as one can see.
func _ground(from: Vector3, ahead: Vector3, hit: Dictionary) -> Vector3:
	var at: Vector3
	if hit.is_empty():
		at = life.to_local(from + ahead * SIGHT)
		at.y = life.Places.height_at(at.x, at.z)
		return at
	at = life.to_local(hit["position"])
	if (hit["normal"] as Vector3).y < 0.6:
		at += (hit["normal"] as Vector3).slide(Vector3.UP).normalized() * 0.8
		var under: Dictionary = life.ray(at + Vector3.UP * 0.3, at + Vector3.DOWN * 12.0)
		if not under.is_empty():
			at.y = life.to_local(under["position"]).y
	return at


## Something worth opening near a place, that a nose finds: [what, where], or nothing.
func smells(at: Vector3, reach: float) -> Array:
	var best := []
	var loot: Variant = life.world.get("loot")
	if is_instance_valid(loot):
		for crate: Node3D in loot.crates:
			if crate.grounded and not crate.is_open:
				var gap: float = life.to_local(crate.global_position).distance_to(at)
				if gap < reach:
					reach = gap
					best = [crate, life.to_local(crate.global_position)]
	return best
