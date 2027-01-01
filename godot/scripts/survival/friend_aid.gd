extends Node
## Treating somebody else's wounds. Whoever stands at a wounded friend holds the key, pays out of
## their own pack, and the friend is helped. The friend's own game has the last word, since that is
## where wounds are kept (see survival_kit.gd). It says no if there was nothing left to treat, and
## then what was paid comes back.

const Aim := preload("res://scripts/aim_use.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Kit := preload("res://scripts/survival/survival_kit.gd")
const Wounds := preload("res://scripts/survival/wounds.gd")
const Sounds := preload("res://scripts/survival/survival_sounds.gd")
const OP := "ow_treat"
const REACH := 2.8  # As far as a duel is offered, so that this always comes before it.
const LAG := 2.5  # Metres that two people may seem further apart to others than to themselves.
const AGAIN_MS := 700
const KNOWN: Array[String] = ["bleeding", "leg", "bite"]
const AID := {"bleeding": "bandage", "leg": "splint", "bite": "pills"}
const DOES := {"bleeding": "Hold to bandage %s", "leg": "Hold to splint %s's leg", "bite": "Hold to give %s antibiotics"}
const LACKS := {"bleeding": "Stop it with a bandage", "leg": "A splint takes a bandage and %d scrap" % Wounds.SPLINT_SCRAP, "bite": "Antibiotics cure it"}
const DID := {"bleeding": "You bandaged %s", "leg": "You splinted %s's leg", "bite": "You gave %s antibiotics"}
const HAD := {"bleeding": "%s bandaged you", "leg": "%s splinted your leg", "bite": "%s gave you antibiotics"}
const RED := Color("FF7466")
const AMBER := Color("F2B65C")
const GREEN := Color("8FCB7A")

var world: Node
var player: CharacterBody3D
var prompt := LootHud.new()
var _who := 0  # Who is being treated,
var _what := ""  # of what,
var _done := -1.0  # and for how long so far. Below 0 the key is not held for it.
var _seen := 0  # The frame in which they were last under the crosshair.
var _paid: Array[Array] = []  # [who, what], until they are sure to have had it.


func setup(host: Node, body: CharacterBody3D) -> void:
	name = "FriendAid"
	world = host
	player = body


func _ready() -> void:
	prompt.name = "AidPrompt"
	add_child(prompt)


func offered() -> String:
	return prompt.offered()


func working() -> bool:
	return _done >= 0.0


func tick(free: bool, key: String, pressed: bool) -> void:
	var id := _found() if free and is_instance_valid(player) and player.survival else 0
	if id == 0:
		prompt.offer("", "")
		return
	var body: Node3D = world.remotes[id]
	var what := pick(body.wounds_seen(), player.survival)
	var title: String = world._survivor_name(id)
	if what == "":
		var needs: String = Wounds.open_injuries(body.wounds_seen())[0]
		prompt.say("%s %s" % [title, Wounds.SEEN[needs]], AMBER, LACKS[needs])
		return
	prompt.offer(key, DOES[what] % title, RED if what == "bleeding" else AMBER, _cost_words(what))
	if id != _who or what != _what:
		_stop()
		_who = id
		_what = what
	_seen = Engine.get_process_frames()
	if pressed and _done < 0.0:
		_done = 0.0
		_play(Sounds.wrap())
		player.act("wrap", seconds())
	prompt.progress(_done / seconds() if _done >= 0.0 else -1.0)


## How long it takes these hands.
func seconds() -> float:
	return float(Kit.AIDS[AID[_what]]) / maxf(SkillTrees.modifier("heal_mult"), 0.05) if _what != "" else 1.0


func _process(delta: float) -> void:
	if _done < 0.0:
		return
	if not Input.is_action_pressed("interact") or Engine.get_process_frames() - _seen > 3 or player.dying:
		_stop()
		return
	_done += delta
	if _done >= seconds():
		_finish()


func _stop() -> void:
	if _done >= 0.0:
		_done = -1.0
		prompt.progress(-1.0)
		if player.humanoid and player.humanoid.actions:
			player.humanoid.actions.cancel("wrap")


func _finish() -> void:
	_done = -1.0
	prompt.progress(-1.0)
	if not player.survival.pay(_what):
		return
	_paid.append([_who, _what])
	SkillTrees.practise("treat", 1.5)
	if _paid.size() > 8:
		_paid.pop_front()
	Net.send_to(_who, {"op": OP, "t": OP, "id": _who, "what": _what})
	_play(Sounds.wrap_done())
	prompt.toast(DID[_what] % world._survivor_name(_who), GREEN)


## The worst that these pockets can do something about, or "".
static func pick(seen: int, kit: Node) -> String:
	for injury in Wounds.open_injuries(seen):
		if kit.can_pay(injury):
			return injury
	return ""


func _cost_words(what: String) -> String:
	var pack: RefCounted = player.survival.satchel
	match what:
		"leg": return "1 bandage and %d scrap" % Wounds.SPLINT_SCRAP
		"bite": return "1 of your %d" % pack.antibiotics
	return "1 of your %d bandages" % pack.bandages if pack.bandages > 1 else "Your last bandage"


func _found() -> int:
	var look := Aim.new(player)
	look.exact = true
	for id: int in world.remotes:
		var body: Node3D = world.remotes[id]
		if not body.got_state or body.is_down() or body.match_health >= 0.0:
			continue
		var seen: int = body.wounds_seen()
		if Wounds.open_injuries(seen).is_empty():
			continue
		look.later = 0.0 if pick(seen, player.survival) != "" else Aim.SPENT
		look.area(id, body.global_transform, AABB(Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 1.8, 0.7)), REACH, body)
	var found: Variant = look.take()
	return 0 if found == null else int(found)


## What another player's game says about it.
func hear(from: int, data: Dictionary) -> void:
	var what: Variant = data.get("what")
	if what is not String or what not in KNOWN or not is_instance_valid(player) or player.survival == null:
		return
	if data.get("no") == true:
		var at := _paid.find([from, what])
		if at >= 0:
			_paid.remove_at(at)
			player.survival.pay_back(what)
			prompt.toast("%s no longer needed it" % world._survivor_name(from), AMBER)
		return
	var near: bool = world.remotes.has(from) and not world.remotes[from].is_down() and world.remotes[from].global_position.distance_to(player.global_position) < REACH + LAG
	if near and not player.dying and not player.in_match and player.survival.treat(what):
		if what == "bleeding":
			player.heal(Kit.WRAP_HEAL)
		prompt.toast(HAD[what] % world._survivor_name(from), GREEN)
	else:
		Net.send_to(from, {"op": OP, "t": OP, "id": from, "what": what, "no": true})


func _play(stream: AudioStreamWAV) -> void:
	player.survival._play(stream)


# On the server

## What to pass on to whom: [their id, the packet], or [] if it is nothing.
static func server_accept(rec: Dictionary, others: Dictionary, data: Dictionary, now_ms: int) -> Array:
	var what: Variant = data.get("what")
	var id: Variant = data.get("id")
	if what is not String or what not in KNOWN or typeof(id) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(id)):
		return []
	var other: Dictionary = others.get(int(id), {})
	if other.is_empty() or other == rec:
		return []
	var words := {"op": OP, "id": rec["id"], "what": what}
	if data.get("no") == true:
		words["no"] = true
		return [other, words]
	if rec.get("downed", false) or now_ms < int(rec.get("treats_ok", 0)):
		return []
	rec["treats_ok"] = now_ms + AGAIN_MS
	if other.get("downed", false) or rec["body"].global_position.distance_to(other["body"].global_position) > REACH + LAG:
		# Too late for it, so the one who paid hears so from here.
		return [rec, {"op": OP, "id": other["id"], "what": what, "no": true}]
	return [other, words]
