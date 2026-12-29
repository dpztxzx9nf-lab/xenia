extends Node3D
## The salvage foundry in every clan base: raw salvage in, steel and goods out.
##
## Junk wrecks, lockers, toolboxes and dumpsters leave a bundle of raw salvage on the ground when
## they are searched. It goes into the field pack and from there into any trunk, like a fuel can.
## At a base of the clan's own it is fed to the foundry, which works through a line of jobs in real
## time and puts what it makes in a tray. Scrap makes the foundry bigger: faster, with a longer
## line, a deeper hopper and more it can make. A Trade Ingot melts down for Scrap out of the pack.
##
## The blower and the press run off the base's own breaker. While they do, the fire glows and roars
## and WorldStimuli hears of both, so what comes to look finds its way as it does to the floodlights.
## A blackout or banking the fire stops the lot in the same moment.
##
## Each player's own game keeps the foundries of the bases it holds. Friends on the relay only hear
## how big theirs are and whether they burn. clan_bases.gd adds this one and passes on the key.

const Aim := preload("res://scripts/aim_use.gd")
const Station := preload("res://scripts/world_gen/base_foundry_station.gd")
const FoundryUi := preload("res://scripts/world_gen/base_foundry_ui.gd")
const Save := preload("res://scripts/world_gen/base_foundry_save.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Container3D := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const Kind := WorldStimuli.Kind

## In the yard's own space: by the wall across from the house, looking at it, and where to stand.
const SPOT := Vector3(9.7, 0.0, 0.1)
const YAW := -90.0
const FRONT := Vector3(8.2, 0.0, 0.1)

## `cost` is the Scrap it takes to get there. `hum` and `glow` are metres by day; WorldStimuli
## makes more of both after dark.
const TIERS: Array[Dictionary] = [
	{"name": "Scrap Bench", "cost": 0, "speed": 1.0, "line": 2, "hopper": 24, "hum": 30.0, "glow": 26.0},
	{"name": "Hydraulic Press", "cost": 120, "speed": 1.6, "line": 4, "hopper": 48, "hum": 42.0, "glow": 34.0},
	{"name": "Reinforced Smelter", "cost": 300, "speed": 2.5, "line": 8, "hopper": 96, "hum": 55.0, "glow": 46.0},
]
## `seconds` at the speed of the first tier.
const RECIPES: Array[Dictionary] = [
	{"id": "steel", "label": "Refined Steel", "tier": 1, "salvage": 3, "steel": 0, "seconds": 20.0},
	{"id": "barricade", "label": "Barricade Kit", "tier": 1, "salvage": 4, "steel": 0, "seconds": 25.0},
	{"id": "ammo", "label": "Ammo Pack", "tier": 2, "salvage": 2, "steel": 1, "seconds": 30.0},
	{"id": "armor", "label": "Armor Plate", "tier": 2, "salvage": 1, "steel": 2, "seconds": 40.0},
	{"id": "ingot", "label": "High-Value Trade Ingot", "tier": 3, "salvage": 2, "steel": 3, "seconds": 60.0},
]
const TRAY_SLOTS := 8
const AMMO_MAGS := 2  # Magazines in one Ammo Pack.
const MOST_SALVAGE := 200  # More than any hopper, for what a cancelled job gives back.
## What each kind of search leaves lying there, least and most.
const FROM_WRECK := Vector2i(5, 8)
const FROM_BOX: Dictionary[int, Vector2i] = {
	Container3D.Kind.LOCKER: Vector2i(2, 4), Container3D.Kind.TOOLBOX: Vector2i(2, 3), Container3D.Kind.DUMPSTER: Vector2i(4, 6),
}
const DRAWN_NEAR := 220.0
const LEAVE := 4.5  # Metres from the front at which the screen shuts by itself.
const SAVE_EVERY := 10.0
const PULSE := 0.4
const SAID_EVERY := 4.0
const GOLD := Color("F7B317")
const EMBER := Color("FF8A3C")
const DULL := Color("9AA7B8")

var clan: Node3D
## The open world, for the pack, the Scrap and what there is to search.
var world: Node
## When set, used instead of Account so a check can sign a name in.
var owner_name := ""
var prompt: LootHud
var ui: FoundryUi
## One for each base: {node, tier, salvage, line, tray, banked}. A job in line is {id, left} and,
## for ammo, the gun it is for.
var rows: Array[Dictionary] = []
var dice := RandomNumberGenerator.new()

var _player: CharacterBody3D
var _friends: Dictionary[int, Dictionary] = {}  # peer -> {base index: [tier, burning]}
var _took := -9  # The frame of the last press that a screen used up.
var _save_wait := SAVE_EVERY
var _pulse_at := 0.0
var _say_wait := 0.0
var _said: Array = []


func setup(bases: Node3D, player: CharacterBody3D) -> void:
	name = "BaseFoundry"
	clan = bases
	_player = player
	world = bases.get_parent()
	dice.randomize()


func _ready() -> void:
	prompt = LootHud.new()
	add_child(prompt)
	prompt.name = "FoundryPrompt"
	ui = FoundryUi.new()
	ui.keeper = self
	add_child(ui)
	for base: Dictionary in clan.bases:
		var node := Station.new()
		add_child(node)
		var frame: Transform3D = base["frame"]
		node.transform = frame * Transform3D(Basis(Vector3.UP, deg_to_rad(YAW)), SPOT)
		var row := _blank()
		row["node"] = node
		rows.append(row)
	restore()
	clan.changed.connect(refresh)
	var wrecks: Variant = world.get("wrecks")
	if is_instance_valid(wrecks):
		wrecks.search_done.connect(_on_wreck_searched)
	var fake: Variant = world.get("no_fake")
	if is_instance_valid(fake):
		for box: Container3D in fake.containers:
			box.searched.connect(_on_box_searched)


func _exit_tree() -> void:
	ui.close()
	save()


static func _blank() -> Dictionary:
	return {"node": null, "tier": 1, "salvage": 0, "line": [] as Array[Dictionary], "tray": Trunk.new(TRAY_SLOTS), "banked": false}


# Asking

static func salvage_need(what: Dictionary) -> int:
	return SkillTrees.scaled_cost(int(what.get("salvage", 0)))


static func recipe(id: String) -> Dictionary:
	for row in RECIPES:
		if row["id"] == id:
			return row
	return {}


func plan(i: int) -> Dictionary:
	return TIERS[int(rows[i]["tier"]) - 1]


## The next tier, or {} at the top.
func next_plan(i: int) -> Dictionary:
	var tier: int = rows[i]["tier"]
	return TIERS[tier] if tier < TIERS.size() else {}


## A job is done and there is no room in the tray for what it made.
func jammed(i: int) -> bool:
	var line: Array = rows[i]["line"]
	return not line.is_empty() and line[0]["left"] <= 0.0 and not _fits(i, product(line[0]))


## It burns, glows and can be heard.
func smelting(i: int) -> bool:
	return clan.is_mine(i) and clan.powered(i) and not rows[i]["banked"] and not (rows[i]["line"] as Array).is_empty() and not jammed(i)


## What everybody sees there, a friend's foundry in a friend's base: [tier, burning].
func seen(i: int) -> Array:
	if not clan.is_mine(i) and clan.claimed(i):
		for peer in _friends:
			if _friends[peer].has(i):
				var theirs: Array = _friends[peer][i]
				return [theirs[0], theirs[1] and clan.powered(i)]
		return [1, false]
	return [rows[i]["tier"], smelting(i)]


## 0 to 1 for the job in hand, or -1 when there is none.
func progress(i: int) -> float:
	var line: Array = rows[i]["line"]
	return -1.0 if line.is_empty() else 1.0 - line[0]["left"] / float(recipe(line[0]["id"])["seconds"])


## Seconds until the line is empty at this tier.
func time_left(i: int) -> float:
	var sum := 0.0
	for job: Dictionary in rows[i]["line"]:
		sum += job["left"]
	return sum / float(plan(i)["speed"])


func status(i: int) -> String:
	var line: Array = rows[i]["line"]
	if line.is_empty():
		return "Goods ready to collect" if rows[i]["tray"].used() > 0 else "Idle and cold"
	if jammed(i):
		return "Tray full. Collect the goods"
	var what := "%s  %d%%" % [recipe(line[0]["id"])["label"], floori(progress(i) * 100.0)]
	if rows[i]["banked"]:
		return "Fire banked   ·   " + what
	if not clan.powered(i):
		return "No power   ·   " + what
	return "Smelting %s   ·   %d s left in line" % [what, ceili(time_left(i))]


func scrap() -> int:
	var post: Variant = world.get("trading")
	return post.within_reach().y if is_instance_valid(post) else 0


func pack() -> Trunk:
	var logistics: Variant = world.get("logistics")
	return logistics.pack if is_instance_valid(logistics) else null


## Steel in the tray and in the pack, which both count at the bench.
func steel_at(i: int) -> int:
	return rows[i]["tray"].count("steel") + (pack().count("steel") if pack() else 0)


## Why a job cannot be put in line, or "".
func hindrance(i: int, id: String) -> String:
	var what := recipe(id)
	if what.is_empty() or not clan.is_mine(i):
		return "Claim the base first"
	if rows[i]["tier"] < what["tier"]:
		return "Needs the %s" % TIERS[int(what["tier"]) - 1]["name"]
	if (rows[i]["line"] as Array).size() >= plan(i)["line"]:
		return "The line is full"
	if rows[i]["salvage"] < salvage_need(what):
		return "Not enough Raw Salvage in the hopper"
	if steel_at(i) < what["steel"]:
		return "Not enough Refined Steel"
	return ""


# Working it

## All the raw salvage in the pack, as far as the hopper has room. Says how much that was.
func feed(i: int) -> int:
	var from := pack()
	if from == null or not clan.is_mine(i):
		return 0
	var room: int = plan(i)["hopper"] - rows[i]["salvage"]
	var fed := 0
	while fed < room and from.count("salvage") > 0:
		fed += int(from.take(from.find("salvage"), room - fed)["n"])
	if fed < 1:
		_note("The hopper is full" if room < 1 else "No Raw Salvage in your field pack")
		return 0
	rows[i]["salvage"] += fed
	WorldSfx.play_3d("gunsmith_snap", rows[i]["node"].hearth(), -8.0, 30.0, 6.0)
	_note("Fed %d Raw Salvage" % fed)
	_changed(true)
	return fed


## Put a job in line. What it takes is used up at once, and comes back if it is cancelled.
func enqueue(i: int, id: String) -> bool:
	var why := hindrance(i, id)
	if why != "":
		_note(why)
		return false
	var what := recipe(id)
	var need := salvage_need(what)
	rows[i]["salvage"] -= need
	for k in int(what["steel"]):
		if not rows[i]["tray"].spend("steel"):
			pack().spend("steel")
	var job := {"id": id, "left": float(what["seconds"]), "salvage": need}
	if id == "ammo":
		job["weapon"] = _gun()
	rows[i]["line"].append(job)
	_note("%s in line" % what["label"])
	_changed(what["steel"] > 0)
	return true


## Take a job out of the line and give back all that went into it.
func cancel(i: int, index: int) -> bool:
	var line: Array = rows[i]["line"]
	if index < 0 or index >= line.size() or line[index]["left"] <= 0.0:
		return false
	var what := recipe(line[index]["id"])
	var steel: int = what["steel"]
	if steel > 0 and rows[i]["tray"].room_for({"id": "steel", "n": 1}) < steel:
		_note("Make room in the tray first")
		return false
	var refund := int(line[index].get("salvage", what["salvage"]))
	line.remove_at(index)
	rows[i]["salvage"] = mini(rows[i]["salvage"] + refund, MOST_SALVAGE)
	if steel > 0:
		rows[i]["tray"].add("steel", steel)
	_note("%s cancelled" % what["label"])
	_changed()
	return true


## Bank the fire, or open it up again. A banked furnace gives nothing away and makes nothing.
func set_banked(i: int, banked: bool) -> void:
	if rows[i]["banked"] == banked or not clan.is_mine(i):
		return
	rows[i]["banked"] = banked
	_note("The fire is banked: no glow, no noise" if banked else "The fire is open")
	_changed()


## Pay for the next tier.
func upgrade(i: int) -> bool:
	var next := next_plan(i)
	if next.is_empty() or not clan.is_mine(i):
		return false
	var post: Variant = world.get("trading")
	var cost := SkillTrees.scaled_cost(int(next["cost"]))
	if not is_instance_valid(post) or not post.spend(cost):
		_note("The %s takes %d Scrap" % [next["name"], cost])
		return false
	rows[i]["tier"] += 1
	WorldSfx.play_3d("gunsmith_snap", rows[i]["node"].hearth(), -2.0, 40.0, 8.0)
	clan.hud.announce(String(next["name"]).to_upper(), "Faster, a longer line and more to make. It is also louder and brighter.", "gold")
	_note("Now a %s" % next["name"])
	_changed()
	return true


## Take one slot out of the tray. Ammo goes to the gun it is for, and all else into the pack.
func collect(i: int, index: int) -> bool:
	var tray: Trunk = rows[i]["tray"]
	var logistics: Variant = world.get("logistics")
	if index < 0 or index >= tray.slots.size() or not is_instance_valid(logistics) or not clan.is_mine(i):
		return false
	var slot := tray.slots[index]
	var words := Trunk.label_of(slot)
	var done := false
	if slot["id"] == "ammo" and _wants(slot["weapon"]):
		done = logistics.withdraw(tray, index)
	else:
		done = logistics._move(tray, logistics.pack, index, "Your field pack is full")
	if not done:
		_note("Your field pack is full")
		return false
	_note("Collected %s" % words)
	_changed()
	return true


func collect_all(i: int) -> int:
	var done := 0
	var index := 0
	var tray: Trunk = rows[i]["tray"]
	while index < tray.slots.size():
		var before := tray.slots.size()
		if collect(i, index):
			done += 1
			if tray.slots.size() < before:
				continue
		index += 1
	return done


func _wants(kind: String) -> bool:
	return _player._ammo.has(kind) and int(_player._ammo[kind]["reserve"]) < int(Weapons.spec(kind)["reserve"]) * 2


## The gun that an Ammo Pack is made for: the one in hand, or else one that is carried.
func _gun() -> String:
	for kind: String in [_player.weapon] + _player._ammo.keys():
		if kind != "" and not Weapons.is_melee(kind) and not Weapons.spec(kind).is_empty():
			return kind
	return "m4"


static func product(job: Dictionary) -> Dictionary:
	if job["id"] == "ammo":
		return {"id": "ammo", "n": maxi(1, int(Weapons.spec(job["weapon"])["mag"])) * AMMO_MAGS, "weapon": job["weapon"]}
	return {"id": job["id"], "n": 1}


func _fits(i: int, item: Dictionary) -> bool:
	return rows[i]["tray"].room_for(item) >= int(item["n"])


## Let the furnace work for this many seconds. Says how many jobs that finished.
func advance(i: int, seconds: float) -> int:
	var line: Array = rows[i]["line"]
	var work := seconds * float(plan(i)["speed"])
	var done := 0
	while work > 0.0 and not line.is_empty():
		var job: Dictionary = line[0]
		var part := minf(work, job["left"])
		job["left"] -= part
		work -= part
		if job["left"] > 0.0001:
			break
		job["left"] = 0.0
		var made := product(job)
		if not _fits(i, made):
			break
		rows[i]["tray"].put(made)
		line.remove_at(0)
		done += 1
		prompt.toast("%s ready at the %s" % [recipe(job["id"])["label"], clan.bases[i]["name"]], EMBER)
	if done > 0 or jammed(i):
		WorldSfx.play_3d("gunsmith_snap", rows[i]["node"].hearth(), -4.0, 40.0, 8.0)
		_changed()
	return done


# Raw salvage

func _on_wreck_searched(wreck: Dictionary) -> void:
	var node: Node3D = wreck["node"]
	leave_salvage(node.global_position, SkillTrees.scaled_loot(dice.randi_range(FROM_WRECK.x, FROM_WRECK.y)), node.global_basis.x.normalized() * 1.6)


func _on_box_searched(box: StaticBody3D) -> void:
	var span := FROM_BOX[box.kind]
	leave_salvage(box.global_position, SkillTrees.scaled_loot(dice.randi_range(span.x, span.y)), box.global_basis.z.normalized() * 1.1)


## Set a bundle down by whoever searched it, at their feet and on their side of it, where there is
## sure to be a floor. With nobody near it lies `out` of the thing itself.
func leave_salvage(from: Vector3, amount: int, out: Vector3) -> Node3D:
	var logistics: Variant = world.get("logistics")
	if not is_instance_valid(logistics):
		return null
	var feet := _player.global_position
	var way := (from - feet).slide(Vector3.UP)
	var at := from + out
	if way.length() < 4.0:
		at = feet + way.limit_length(0.45)
	return logistics.supplies.leave("salvage", amount, at)


# The key

func ui_open() -> bool:
	return ui != null and ui.is_open()


func offered() -> String:
	return prompt.offered()


func tick(free: bool, key: String, pressed: bool) -> void:
	if Engine.get_process_frames() - _took < 2:
		pressed = false
	if ui.is_open():
		prompt.offer("", "")
		if Boot.map_open or _player.dying or _player.in_match or not clan.is_mine(ui.base) or clan.to_local(_player.global_position).distance_to(clan.spot_of(ui.base, FRONT)) > LEAVE:
			ui.close()
		return
	var look := Aim.new(_player)
	if free:
		for i in rows.size():
			look.thing(i, rows[i]["node"])
	var here: int = look.take() if look.best != null else -1
	if here < 0:
		prompt.offer("", "")
	elif not clan.claimed(here):
		prompt.offer(key, "Foundry cold. Claim the base at the terminal", DULL)
	elif not clan.is_mine(here):
		prompt.offer(key, "Foundry of [%s]" % clan.bases[here]["tag"], DULL)
	else:
		prompt.offer(key, "Foundry: %s" % plan(here)["name"], EMBER, status(here))
		if pressed:
			prompt.offer("", "")
			ui.open(here)


## This hears the key before the world does, for while the screen is open. On a controller the
## interact button is also "up", so there it moves through the list.
func _input(event: InputEvent) -> void:
	if not ui.is_open() or not event.is_pressed() or event.is_echo():
		return
	var key := event.is_action_pressed("interact") and event is not InputEventJoypadButton
	if key or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		if key:
			_took = Engine.get_process_frames()
		ui.close()
		get_viewport().set_input_as_handled()


func _note(words: String) -> void:
	if ui.is_open():
		ui.say(words)
	else:
		prompt.toast(words, GOLD)


func _changed(pack_too := false) -> void:
	var logistics: Variant = world.get("logistics")
	if pack_too and is_instance_valid(logistics):
		logistics._changed()
	refresh()
	ui.refresh()
	save()


# Every frame

func present(delta: float) -> void:
	var here: Vector3 = clan.to_local(_player.global_position)
	for i in rows.size():
		if smelting(i):
			advance(i, delta)
		_show(i)
		if here.distance_to(clan.bases[i]["at"]) < DRAWN_NEAR:
			rows[i]["node"].animate(delta)
	if WorldStimuli.now() >= _pulse_at:
		_report()
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = SAVE_EVERY
		if range(rows.size()).any(smelting):
			save()
	_tick_friends(delta)


## Make every foundry look, sound and be heard as it is in this very moment.
func refresh() -> void:
	for i in rows.size():
		_show(i)


func _show(i: int) -> void:
	var node: Station = rows[i]["node"]
	var now := seen(i)
	if node.tier != now[0]:
		node.set_tier(now[0])
		_pulse_at = 0.0
	if node.running == now[1]:
		return
	node.run(now[1])
	if now[1]:
		_pulse_at = 0.0
	else:
		WorldStimuli.silence(node)


## Tell WorldStimuli what the ones that burn give off.
func _report() -> void:
	_pulse_at = WorldStimuli.now() + PULSE
	for i in rows.size():
		var node: Station = rows[i]["node"]
		if node.running and clan._heeded(node.global_position):
			WorldStimuli.sound(Kind.HUM, node.hearth(), TIERS[node.tier - 1]["hum"], node)
			WorldStimuli.sound(Kind.GLOW, node.hearth(), TIERS[node.tier - 1]["glow"], node)


# Friends on the relay

## What this game's own foundries look like: [base, tier, burning].
func share() -> Array:
	var told: Array = []
	for i in rows.size():
		if clan.is_mine(i):
			told.append([i, rows[i]["tier"], 1 if smelting(i) else 0])
	return told


func _tick_friends(delta: float) -> void:
	for peer: int in _friends.keys():
		if not Net.peers.has(peer):
			_friends.erase(peer)
	_say_wait -= delta
	if not clan._shares():
		return
	var told := share()
	if _say_wait <= 0.0 and not told.is_empty() or told != _said:
		_say_wait = SAID_EVERY
		_said = told
		Net.send({"t": "ow_foundry", "f": told})


func accept(from: int, payload: Variant) -> void:
	if payload is not Array:
		return
	var held := {}
	for row: Variant in (payload as Array).slice(0, rows.size()):
		if row is not Array or row.size() < 3 or not row.slice(0, 3).all(Trunk._is_number):
			continue
		var i := int(row[0])
		if i >= 0 and i < rows.size():
			held[i] = [clampi(int(row[1]), 1, TIERS.size()), int(row[2]) == 1]
	_friends[from] = held
	refresh()


# Keeping

func save() -> bool:
	var kept := {}
	for i in rows.size():
		var row := rows[i]
		kept[String(clan.bases[i]["id"])] = {
			"tier": row["tier"], "salvage": row["salvage"], "banked": row["banked"],
			"line": row["line"].duplicate(true), "tray": row["tray"].pack_rows(),
		}
	return Save.write(Save.owner_key(owner_name), kept)


func restore() -> void:
	var kept := Save.read(Save.owner_key(owner_name))
	for i in rows.size():
		var fresh := _blank()
		fresh["node"] = rows[i]["node"]
		var row: Variant = kept.get(String(clan.bases[i]["id"]))
		if row is Dictionary:
			_read_row(fresh, row)
		rows[i] = fresh
	refresh()


## Only what makes sense. Anything else in the file is left out.
static func _read_row(into: Dictionary, row: Dictionary) -> void:
	if Trunk._is_number(row.get("tier")):
		into["tier"] = clampi(int(row["tier"]), 1, TIERS.size())
	if Trunk._is_number(row.get("salvage")):
		into["salvage"] = clampi(int(row["salvage"]), 0, MOST_SALVAGE)
	into["banked"] = row.get("banked") is bool and row["banked"]
	into["tray"].load_rows(row.get("tray"))
	var line: Variant = row.get("line")
	if line is not Array:
		return
	for job: Variant in line:
		if into["line"].size() >= TIERS[into["tier"] - 1]["line"]:
			return
		if job is not Dictionary or job.get("id") is not String or recipe(job["id"]).is_empty() or not Trunk._is_number(job.get("left")):
			continue
		var clean := {"id": String(job["id"]), "left": clampf(float(job["left"]), 0.0, recipe(job["id"])["seconds"])}
		if clean["id"] == "ammo":
			var gun := Trunk.checked({"id": "ammo", "n": 1, "weapon": job.get("weapon")})
			if gun.is_empty():
				continue
			clean["weapon"] = gun["weapon"]
		into["line"].append(clean)


## Every foundry back to a cold Scrap Bench, on disk as well.
func reset() -> void:
	ui.close()
	for i in rows.size():
		var fresh := _blank()
		fresh["node"] = rows[i]["node"]
		rows[i] = fresh
	_friends.clear()
	refresh()
	Save.forget(Save.owner_key(owner_name))
