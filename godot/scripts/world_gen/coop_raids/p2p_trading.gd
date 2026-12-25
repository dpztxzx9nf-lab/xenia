extends Node3D
## Grounded player-to-player trading: Direct Trade handshake, or a satchel a squadmate
## can inspect and accept. Transfers are atomic. Cancel restores every escrowed item.

signal traded(who: int)

const Hud := preload("res://scripts/world_gen/coop_raids/trade_hud.gd")
const Satchel := preload("res://scripts/world_gen/coop_raids/trade_satchel.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const REACH := 2.8
const KINDS: Array[String] = ["cash", "scrap", "ammo", "medkit"]

var world: Node
var zone: Node3D
var player: CharacterBody3D
var hud: Hud
var prompt: LootHud
var bags: Dictionary = {}  # QA / loopback player id -> bag
var session: Dictionary = {}
var satchels: Array[Node3D] = []
var last_result := ""
var loopback := false

var _shown := true
var _next_satchel := 1
var _bound := false


static func empty_bag() -> Dictionary:
	return {"cash": 0, "scrap": 0, "ammo": 0, "medkit": 0, "supplies": {}}


static func copy_bag(bag: Dictionary) -> Dictionary:
	var next := empty_bag()
	for kind in KINDS:
		next[kind] = maxi(0, int(bag.get(kind, 0)))
	var supplies: Variant = bag.get("supplies", {})
	next["supplies"] = supplies.duplicate(true) if typeof(supplies) == TYPE_DICTIONARY else {}
	return next


static func can_pay(bag: Dictionary, offer: Dictionary) -> bool:
	for kind in KINDS:
		if int(offer.get(kind, 0)) < 0 or int(bag.get(kind, 0)) < int(offer.get(kind, 0)):
			return false
	var want: Variant = offer.get("supplies", {})
	if typeof(want) != TYPE_DICTIONARY:
		return true
	var have: Dictionary = bag.get("supplies", {})
	for id: Variant in want:
		if int(want[id]) < 0 or int(have.get(id, 0)) < int(want[id]):
			return false
	return true


static func take_offer(bag: Dictionary, offer: Dictionary) -> bool:
	if not can_pay(bag, offer):
		return false
	for kind in KINDS:
		bag[kind] = int(bag.get(kind, 0)) - int(offer.get(kind, 0))
	var want: Variant = offer.get("supplies", {})
	if typeof(want) == TYPE_DICTIONARY:
		var have: Dictionary = bag.get("supplies", {})
		for id: Variant in want:
			have[id] = int(have.get(id, 0)) - int(want[id])
			if int(have[id]) <= 0:
				have.erase(id)
		bag["supplies"] = have
	return true


static func give_offer(bag: Dictionary, offer: Dictionary) -> void:
	for kind in KINDS:
		bag[kind] = int(bag.get(kind, 0)) + maxi(0, int(offer.get(kind, 0)))
	var want: Variant = offer.get("supplies", {})
	if typeof(want) == TYPE_DICTIONARY:
		var have: Dictionary = bag.get("supplies", {})
		for id: Variant in want:
			have[id] = int(have.get(id, 0)) + maxi(0, int(want[id]))
		bag["supplies"] = have


## Atomic swap of two bags. On any refusal both bags stay as they were.
static func swap_bags(a: Dictionary, b: Dictionary, offer_a: Dictionary, offer_b: Dictionary) -> bool:
	if not can_pay(a, offer_a) or not can_pay(b, offer_b):
		return false
	var snap_a := copy_bag(a)
	var snap_b := copy_bag(b)
	if not take_offer(a, offer_a) or not take_offer(b, offer_b):
		_restore(a, snap_a)
		_restore(b, snap_b)
		return false
	give_offer(a, offer_b)
	give_offer(b, offer_a)
	return true


static func _restore(into: Dictionary, from: Dictionary) -> void:
	into.clear()
	into.merge(copy_bag(from), true)


func setup(host: Node, live_zone: Node3D, who: CharacterBody3D, with_view := true) -> void:
	name = "P2PTrading"
	world = host
	zone = live_zone
	player = who
	_shown = with_view


func boot_rules() -> void:
	name = "P2PTrading"
	_shown = false
	loopback = true


func _ready() -> void:
	if _shown:
		prompt = LootHud.new()
		prompt.name = "TradePrompt"
		add_child(prompt)
		hud = Hud.new()
		add_child(hud)
		hud.ready_pressed.connect(_on_ready)
		hud.confirm_pressed.connect(_on_confirm)
		hud.cancel_pressed.connect(cancel)
		hud.drop_pressed.connect(_on_drop)
		hud.offer_changed.connect(_on_offer)
	_bind_net()


func _exit_tree() -> void:
	if _bound and Net.message.is_connected(_hear):
		Net.message.disconnect(_hear)
		_bound = false


func ui_open() -> bool:
	return hud != null and hud.ui_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


func bag_of(id: int) -> Dictionary:
	if bags.has(id):
		return bags[id]
	if id == _my_id() or id == 0:
		return _live_bag()
	return empty_bag()


func set_bag(id: int, bag: Dictionary) -> void:
	bags[id] = copy_bag(bag)


func begin_loopback(a: int, b: int) -> bool:
	loopback = true
	if not bags.has(a):
		bags[a] = empty_bag()
	if not bags.has(b):
		bags[b] = empty_bag()
	session = {
		"a": a, "b": b,
		"offer_a": empty_bag(), "offer_b": empty_bag(),
		"ready_a": false, "ready_b": false,
		"confirm_a": false, "confirm_b": false,
		"escrow_a": empty_bag(), "escrow_b": empty_bag(),
		"live": true,
	}
	last_result = "open"
	return true


func offer_loopback(who: int, goods: Dictionary) -> bool:
	if session.is_empty() or not session.get("live", false):
		return false
	var side := _side(who)
	if side == "":
		return false
	if session["ready_%s" % side]:
		return false
	session["offer_%s" % side] = copy_bag(goods)
	last_result = "offer"
	return true


func ready_loopback(who: int) -> bool:
	if session.is_empty() or not session.get("live", false):
		return false
	var side := _side(who)
	if side == "":
		return false
	var bag: Dictionary = bags[who]
	var offer: Dictionary = session["offer_%s" % side]
	if not can_pay(bag, offer):
		last_result = "short"
		return false
	if not take_offer(bag, offer):
		return false
	session["escrow_%s" % side] = copy_bag(offer)
	session["ready_%s" % side] = true
	last_result = "ready"
	return true


func confirm_loopback(who: int) -> bool:
	if session.is_empty() or not session.get("live", false):
		return false
	var side := _side(who)
	if side == "" or not session["ready_a"] or not session["ready_b"]:
		return false
	session["confirm_%s" % side] = true
	if session["confirm_a"] and session["confirm_b"]:
		return _settle_loopback()
	last_result = "confirm"
	return true


func cancel_loopback() -> void:
	if session.is_empty():
		return
	_refund_loopback()
	session["live"] = false
	last_result = "cancel"


func drop_satchel(who: int, goods: Dictionary, at: Vector3) -> Node3D:
	var bag: Dictionary = bags[who] if bags.has(who) else _live_bag()
	if not can_pay(bag, goods):
		last_result = "short"
		return null
	if bags.has(who):
		take_offer(bags[who], goods)
	else:
		_apply_live_take(goods)
	var crate: Node3D = Satchel.new()
	crate.setup(who, goods, at)
	add_child(crate)
	satchels.append(crate)
	last_result = "drop"
	_send({"t": "p2p_satchel", "id": _next_satchel, "from": who, "offer": copy_bag(goods), "at": [at.x, at.y, at.z]})
	_next_satchel += 1
	return crate


func accept_satchel(who: int, crate: Node3D) -> bool:
	if crate == null or crate.get("taken") == true:
		return false
	if int(crate.get("owner_id")) == who:
		return false
	var goods: Dictionary = crate.get("offer")
	if bags.has(who):
		give_offer(bags[who], goods)
	else:
		_apply_live_give(goods)
	crate.set("taken", true)
	crate.queue_free()
	satchels.erase(crate)
	last_result = "accept"
	traded.emit(who)
	return true


func reclaim_satchel(who: int, crate: Node3D) -> bool:
	if crate == null or int(crate.get("owner_id")) != who:
		return false
	var goods: Dictionary = crate.get("offer")
	if bags.has(who):
		give_offer(bags[who], goods)
	else:
		_apply_live_give(goods)
	crate.set("taken", true)
	crate.queue_free()
	satchels.erase(crate)
	last_result = "reclaim"
	return true


func tick(hands_free: bool, key: String, pressed: bool) -> void:
	if prompt == null:
		return
	if ui_open():
		prompt.offer("", "")
		return
	if not hands_free or player == null:
		prompt.offer("", "")
		return
	var crate := _near_satchel()
	if crate:
		var mine := int(crate.get("owner_id")) == _my_id()
		prompt.offer(key, "Reclaim Trade Satchel" if mine else "Accept Trade Satchel")
		if pressed:
			if mine:
				reclaim_satchel(_my_id(), crate)
			else:
				accept_satchel(_my_id(), crate)
				if prompt:
					prompt.toast("TRADE ACCEPTED", Color("3DDC97"))
		return
	var friend := _near_friend()
	if friend != 0:
		prompt.offer(key, "Trade with squadmate")
		if pressed:
			open_with(friend)
		return
	prompt.offer("", "")


func open_with(friend: int) -> void:
	var me := _my_id()
	if loopback:
		begin_loopback(me, friend)
	else:
		session = {
			"a": me, "b": friend,
			"offer_a": empty_bag(), "offer_b": empty_bag(),
			"ready_a": false, "ready_b": false,
			"confirm_a": false, "confirm_b": false,
			"escrow_a": empty_bag(), "escrow_b": empty_bag(),
			"live": true,
		}
		_send_to(friend, {"t": "p2p_open", "from": me})
	if hud:
		hud.open_trade(_partner_name(friend), session["offer_a"], session["offer_b"])
	last_result = "open"


func cancel() -> void:
	if loopback:
		cancel_loopback()
	else:
		_refund_live()
		if not session.is_empty():
			_send({"t": "p2p_cancel", "from": _my_id()})
		session.clear()
		last_result = "cancel"
	if hud:
		hud.close_trade()


func hear(from: int, data: Dictionary) -> void:
	match String(data.get("t", "")):
		"p2p_open":
			open_with(from)
		"p2p_offer":
			if session.is_empty():
				return
			var side := _side(from)
			if side != "":
				session["offer_%s" % side] = copy_bag(data.get("offer", {}))
				_refresh_hud()
		"p2p_ready":
			if session.is_empty():
				return
			var ready_side := _side(from)
			if ready_side != "":
				session["ready_%s" % ready_side] = true
				_refresh_hud()
		"p2p_confirm":
			if session.is_empty():
				return
			var confirm_side := _side(from)
			if confirm_side != "":
				session["confirm_%s" % confirm_side] = true
				if session["confirm_a"] and session["confirm_b"]:
					_settle_live()
				else:
					_refresh_hud()
		"p2p_cancel":
			_refund_live()
			session.clear()
			if hud:
				hud.close_trade()
			last_result = "cancel"
		"p2p_satchel":
			_hear_satchel(from, data)
		"p2p_take":
			_hear_take(data)


func _settle_loopback() -> bool:
	var a: int = session["a"]
	var b: int = session["b"]
	give_offer(bags[a], session["escrow_b"])
	give_offer(bags[b], session["escrow_a"])
	session["live"] = false
	last_result = "swap"
	traded.emit(a)
	return true


func _refund_loopback() -> void:
	if session.is_empty():
		return
	var a: int = session["a"]
	var b: int = session["b"]
	if session.get("ready_a", false) and bags.has(a):
		give_offer(bags[a], session.get("escrow_a", empty_bag()))
	if session.get("ready_b", false) and bags.has(b):
		give_offer(bags[b], session.get("escrow_b", empty_bag()))


func _settle_live() -> void:
	var my_side := _side(_my_id())
	if my_side == "":
		return
	var theirs: Dictionary = session["escrow_b"] if my_side == "a" else session["escrow_a"]
	_apply_live_give(theirs)
	session["live"] = false
	last_result = "swap"
	if hud:
		hud.close_trade()
	if prompt:
		prompt.toast("TRADE COMPLETE", Color("3DDC97"))
	traded.emit(_my_id())


func _refund_live() -> void:
	if session.is_empty():
		return
	var my_side := _side(_my_id())
	if my_side != "" and session.get("ready_%s" % my_side, false):
		_apply_live_give(session.get("escrow_%s" % my_side, empty_bag()))


func _on_ready() -> void:
	if session.is_empty():
		return
	var me := _my_id()
	if loopback:
		ready_loopback(me)
	else:
		var side := _side(me)
		var offer: Dictionary = session["offer_%s" % side]
		if not can_pay(_live_bag(), offer):
			last_result = "short"
			return
		_apply_live_take(offer)
		session["escrow_%s" % side] = copy_bag(offer)
		session["ready_%s" % side] = true
		_send({"t": "p2p_ready", "from": me, "offer": copy_bag(offer)})
	_refresh_hud()


func _on_confirm() -> void:
	if session.is_empty():
		return
	var me := _my_id()
	if loopback:
		confirm_loopback(me)
		if last_result == "swap" and hud:
			hud.close_trade()
	else:
		var side := _side(me)
		if side == "" or not session["ready_a"] or not session["ready_b"]:
			return
		session["confirm_%s" % side] = true
		_send({"t": "p2p_confirm", "from": me})
		if session["confirm_a"] and session["confirm_b"]:
			_settle_live()
	_refresh_hud()


func _on_drop() -> void:
	if session.is_empty() or player == null:
		return
	var side := _side(_my_id())
	var goods: Dictionary = session.get("offer_%s" % side, empty_bag())
	cancel()
	drop_satchel(_my_id(), goods, player.global_position + Vector3(0.0, 0.05, 0.6))


func _on_offer(kind: String, amount: int) -> void:
	if session.is_empty():
		return
	var side := _side(_my_id())
	if side == "" or session.get("ready_%s" % side, false):
		return
	session["offer_%s" % side][kind] = maxi(0, amount)
	if loopback:
		offer_loopback(_my_id(), session["offer_%s" % side])
	else:
		_send({"t": "p2p_offer", "from": _my_id(), "offer": copy_bag(session["offer_%s" % side])})
	_refresh_hud()


func _refresh_hud() -> void:
	if hud == null or session.is_empty():
		return
	var me := _my_id()
	var my_side := _side(me)
	var their_side := "b" if my_side == "a" else "a"
	if my_side == "":
		return
	hud.refresh(_partner_name(int(session["b"] if my_side == "a" else session["a"])),
		session["offer_%s" % my_side], session["offer_%s" % their_side],
		session["ready_%s" % my_side], session["ready_%s" % their_side],
		session["confirm_%s" % my_side], session["confirm_%s" % their_side])


func _live_bag() -> Dictionary:
	var bag := empty_bag()
	if world and world.get("trading"):
		bag["cash"] = int(world.trading.cash)
		bag["scrap"] = int(world.trading.scrap)
	if world and world.get("logistics") and world.logistics.get("pack"):
		var pack = world.logistics.pack
		bag["medkit"] = pack.count("medkit")
		bag["ammo"] = pack.count("ammo")
		var supplies := {}
		for slot in pack.slots:
			var id := String(slot.get("id", ""))
			if id != "" and id != "medkit" and id != "ammo" and id != "weapon":
				supplies[id] = int(supplies.get(id, 0)) + int(slot.get("n", 0))
		bag["supplies"] = supplies
	return bag


func _apply_live_take(offer: Dictionary) -> void:
	if world and world.get("trading"):
		world.trading.spend_cash(int(offer.get("cash", 0)))
		world.trading.spend_scrap(int(offer.get("scrap", 0)))
	if world and world.get("logistics") and world.logistics.get("pack"):
		var pack = world.logistics.pack
		_pack_spend(pack, "medkit", int(offer.get("medkit", 0)))
		_pack_spend(pack, "ammo", int(offer.get("ammo", 0)))
		var want: Variant = offer.get("supplies", {})
		if typeof(want) == TYPE_DICTIONARY:
			for id: Variant in want:
				_pack_spend(pack, String(id), int(want[id]))


func _apply_live_give(offer: Dictionary) -> void:
	if world and world.get("trading"):
		world.trading.add_cash(int(offer.get("cash", 0)), "Trade")
		world.trading.add_scrap(int(offer.get("scrap", 0)), "Trade")
	if world and world.get("logistics") and world.logistics.get("pack"):
		var pack = world.logistics.pack
		if int(offer.get("medkit", 0)) > 0:
			pack.add("medkit", int(offer.get("medkit", 0)))
		if int(offer.get("ammo", 0)) > 0:
			pack.put({"id": "ammo", "n": int(offer.get("ammo", 0)), "weapon": "m4"})
		var want: Variant = offer.get("supplies", {})
		if typeof(want) == TYPE_DICTIONARY:
			for id: Variant in want:
				pack.add(String(id), int(want[id]))
	elif player and int(offer.get("ammo", 0)) > 0 and player.has_method("add_ammo"):
		player.add_ammo()
	elif player and int(offer.get("medkit", 0)) > 0 and player.has_method("heal"):
		player.heal(35.0)


func _pack_spend(pack, id: String, n: int) -> void:
	var left := n
	while left > 0:
		var slot: int = pack.find(id)
		if slot < 0:
			return
		var took: Dictionary = pack.take(slot, left)
		left -= int(took.get("n", 0))
		if took.is_empty():
			return


func _near_friend() -> int:
	if world == null or player == null:
		return 0
	var remotes: Variant = world.get("remotes")
	if typeof(remotes) != TYPE_DICTIONARY:
		return 0
	var best := 0
	var gap := REACH
	for id: Variant in remotes:
		var body: Node3D = remotes[id]
		if not is_instance_valid(body):
			continue
		var d := player.global_position.distance_to(body.global_position)
		if d <= gap:
			gap = d
			best = int(id)
	return best


func _near_satchel() -> Node3D:
	if player == null:
		return null
	for crate in satchels:
		if is_instance_valid(crate) and crate.has_method("near") and crate.near(player.global_position):
			return crate
	return null


func _partner_name(id: int) -> String:
	if Net.peer_names.has(id):
		var title := String(Net.peer_names[id])
		if title != "":
			return title
	return "Squadmate"


func _my_id() -> int:
	return Net.local_id if Net.local_id != 0 else 1


func _side(who: int) -> String:
	if session.is_empty():
		return ""
	if int(session.get("a", -1)) == who:
		return "a"
	if int(session.get("b", -1)) == who:
		return "b"
	return ""


func _bind_net() -> void:
	if _bound:
		return
	if not Net.message.is_connected(_hear):
		Net.message.connect(_hear)
		_bound = true


func _hear(from: int, data: Dictionary) -> void:
	if String(data.get("t", "")).begins_with("p2p_"):
		hear(from, data)


func _send(data: Dictionary) -> void:
	if Net.is_online():
		Net.send(data)


func _send_to(peer: int, data: Dictionary) -> void:
	if Net.is_online():
		Net.send_to(peer, data)


func _hear_satchel(from: int, data: Dictionary) -> void:
	var at_row: Variant = data.get("at", [])
	if typeof(at_row) != TYPE_ARRAY or at_row.size() < 3:
		return
	var crate: Node3D = Satchel.new()
	crate.setup(int(data.get("from", from)), copy_bag(data.get("offer", {})), Vector3(float(at_row[0]), float(at_row[1]), float(at_row[2])))
	add_child(crate)
	satchels.append(crate)


func _hear_take(data: Dictionary) -> void:
	var owner := int(data.get("from", 0))
	for crate in satchels:
		if is_instance_valid(crate) and int(crate.get("owner_id")) == owner:
			crate.set("taken", true)
			crate.queue_free()
			satchels.erase(crate)
			return
