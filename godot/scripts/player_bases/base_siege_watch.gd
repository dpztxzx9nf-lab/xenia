extends Node3D
## The hordes of the night as this player's own game sees them: the warning, how it stands, what a
## night that was held or lost means for this player's own base, and the crate that a plane drops
## afterwards. base_siege.gd has the rules, wherever the zombies are run.

const Siege := preload("res://scripts/player_bases/base_siege.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Drop := preload("res://scripts/world_gen/supply_drops/airborne_drop.gd")
const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
const FieldHud := preload("res://scripts/world_gen/field_hud.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const Show := preload("res://scripts/player_bases/base_crew_show.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")

const COST := 0.25  # Of what is stored, once they have broken in.
const RIG_COST := 0.5  # And of what lies in the rig, if there is no vault.
const LAST_CALL := 60  # Seconds.
const WAILS := 24.0  # Seconds that a siren goes when they set out.
const PRY := 2.6
const ASK_EVERY := 1.0
const XP := "siege"
const NIGHT_XP := 240  # For the career.
const WINDS: Array[String] = ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]

const DRAWS := {
	Siege.Pull.Cause.GENERATOR: "the generator", Siege.Pull.Cause.LIGHTS: "lights",
	Siege.Pull.Cause.COOKING: "the smell of cooking", Siege.Pull.Cause.PEOPLE: "voices",
}

var siege: Siege
var rows: Array = []  # As Siege.pack() has them, as long as they last.
var last_cost := Vector2i.ZERO
var show: Show  # The truck of a crew, its charge and its bag.

var _watch: Node  # base_attack_watch.gd
var _host: Node3D  # player_bases_manager.gd
var due := {}  # Whose base -> how many would come next, see Siege.due.
var _crates: Array = []
var _crates_at := 0.0
var _shown: Dictionary[int, Drop] = {}
var _stood := false  # Whether the line at the top is about this.
var _came := {}  # Where a base stands -> the last night that one set out for it.
var _was: Dictionary[int, int] = {}  # Whose base -> how far its night was when that was last looked at.
var _called: Dictionary[int, bool] = {}
var _pushes: Dictionary[int, int] = {}  # Whose base -> the last push that was spoken of.
var _wail := 0.0
var _ask_wait := 0.0
var _hooked := false
var _me := -1  # Who we were in the world that all this is about.


func holding_hud() -> bool:
	return _stood


func setup(watch: Node) -> void:
	name = "BaseNight"
	_watch = watch
	_host = watch._host
	siege = watch.attacks.siege
	show = Show.new()
	show.setup(self)
	add_child(show)
	siege.clock = _seconds
	siege.day = func() -> float: return _host._zone.atmosphere.day_length_seconds
	siege.hands = _hands
	siege.spill = func(what: Array, from: Vector3, spot: Vector3) -> void: _host._world.supply_drops.spill(what, from, spot)


func _seconds() -> float:
	return float(_host._zone.atmosphere._seconds)


## How many of those who live at a base are in this world. Without a world server nobody says who a
## player without a base of their own is, so such a one does not count.
func _hands(whose: int) -> int:
	var base: Node3D = _watch._standing().get(whose)
	if base == null:
		return 1
	var row: Dictionary = _host.pack() if base == _host else base.row
	var here: Array[String] = [ClanPass.uid()]
	for id: int in _host.guests:
		if id == whose or _host._world.remotes.has(id):
			here.append(String(_host.guests[id].row.get("uid", "")))
	return maxi(1, here.filter(func(uid: String) -> bool: return Rules.lets_in(row, uid)).size())


func _hook() -> void:
	var hordes: Variant = _host._world.get("hordes")
	if hordes == null:
		return
	_hooked = true
	siege.hordes = hordes
	siege.raiders = _host._world.get_node_or_null(^"Raiders")
	hordes.besieged = _watch.attacks.besieged


func tick(delta: float) -> void:
	if _me != _watch._me():
		if _me != -1:
			forget()
		_me = _watch._me()
	if not _hooked:
		_hook()
	if _watch._runs():
		var told := siege.pack()
		if siege.news:
			siege.news = false
			if Net.is_online():
				_host._send({"do": "siege"}.merged(told))
			_hear(told["rows"], told["crates"], told["crews"], told["due"])
	_ask_wait -= delta
	_show_crates(delta)
	show.tick(delta)
	_wail_on(delta)
	_stand()


## Somebody has come into a world whose zombies this game runs.
func greet(who: int) -> void:
	if _watch._runs() and not (rows.is_empty() and _crates.is_empty() and siege.crews.is_empty() and siege.due.is_empty()):
		_host._send_to(who, {"do": "siege"}.merged(siege.pack()))


func accept(from: int, data: Dictionary) -> void:
	if data["do"] == "siege":
		if _watch._trusted(from):
			_hear(data.get("rows"), data.get("crates"), data.get("crews"), data.get("due"))
		return
	if data["do"] == "rank_raid":
		if _watch._runs():
			siege.call_rank_raid(from if from != 0 else _watch._me())
		return
	# Somebody has the lid off, and this game says whether that counts.
	var body: Variant = _host._world.remotes.get(from)
	if _watch._runs() and ClanPass.number(data.get("id")) and is_instance_valid(body) and not body.is_down():
		if data["do"] == "meddle":
			if data.get("what") is String:
				siege.meddle(int(data["id"]), data["what"], _host._zone.to_local(body.global_position), 1.4)
			return
		siege.open(int(data["id"]), _host._zone.to_local(body.global_position), 1.4)


func take_over() -> void:
	_hook()
	siege.adopt(rows, _crates, _now() - _crates_at, show.rows())


## In another world nothing of this holds.
func forget() -> void:
	for row: Array in rows:
		News.forget(_id(row[0]))
	rows = []
	_was.clear()
	_pushes.clear()
	_called.clear()
	_crates = []
	due = {}
	show.forget()
	siege.forget()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


static func _id(whose: int) -> StringName:
	return StringName("raid:%d" % whose)


# What there is to hear of it

func _hear(told: Variant, lying: Variant, by_truck: Variant = [], next: Variant = []) -> void:
	due = Siege.checked_due(next)
	show.hear(by_truck)
	rows = Siege.checked(told)
	_crates = Siege.checked_crates(lying)
	_crates_at = _now()
	for whose: int in _was.keys():
		if not rows.any(func(row: Array) -> bool: return row[0] == whose):
			if _was[whose] <= Siege.Phase.HERE:
				News.forget(_id(whose))
			_was.erase(whose)
			_pushes.erase(whose)
			_called.erase(whose)
	for row: Array in rows:
		_follow(row)


func _follow(row: Array) -> void:
	var whose: int = row[0]
	var base: Node3D = _watch._standing().get(whose)
	if base == null:
		return
	var mine: bool = base == _host
	var home: bool = mine or base.can_build()
	var was: int = _was.get(whose, -1)
	_came[base.core_at()] = int(row[2])
	var phase: int = row[1]
	_was[whose] = phase
	var place := "your base" if mine else "%s's base" % base.owner_id
	if Siege.by_road(row):
		_follow_crew(row, base, was, place, mine, home)
		return
	match phase:
		Siege.Phase.COMING:
			var last: bool = row[5] <= LAST_CALL and not _called.get(whose, false)
			if last:
				_called[whose] = true
			var proving := Siege.proving(row)
			var next := Tiers.next_rank(int(base.rank))
			News.tell(_id(whose), {
				"title": ("Proving raid heading for %s" if proving else "Horde heading for %s") % place,
				"line": ("%s out, from the %s. Hold it to raise %s" % [span(row[5]), WINDS[Siege.side_of(row)], Tiers.name_of(next)] if proving and next > 0 else "%s out, from the %s, %s" % [span(row[5]), WINDS[Siege.side_of(row)], _why(base)]),
				"at": base.core_at(), "ends": float(row[5]), "voice": "raid_minute" if last else "raid_horde", "tint": UiKit.BAD if home else UiKit.AMBER,
				"urgent": home, "say": was < 0 or last and home,
			})
			if was < 0 and proving and home and _near(base):
				_watch.hud.announce("PROVING RAID", "Hold %s to raise %s" % [Tiers.name_of(int(base.rank)), Tiers.name_of(next) if next > 0 else "the next rank"], "wave")
				_watch._play("alarm", base)
			if was < 0 and base.tier_of("siren") > 0:
				_wail = WAILS
				base.show_alarm(true)
		Siege.Phase.HERE:
			var proving_here := Siege.proving(row)
			News.tell(_id(whose), {
				"title": ("Proving raid at %s" if proving_here else "Horde at %s") % place, "line": "%d infected left" % row[4], "at": base.core_at(), "ends": 0.0,
				"tint": UiKit.BAD if home else UiKit.AMBER, "urgent": home, "voice": "", "say": was != phase and home,
			})
			if was != phase:
				_wail = 0.0
				base.show_alarm(true)
			var push := Siege.push_of(row)
			if push > int(_pushes.get(whose, push if was < 0 else 0)) and _near(base):
				var last_push: bool = proving_here and Tiers.raid_boss(int(base.rank)) and int(row[4]) <= Tiers.raid_open(int(base.rank))
				_watch.hud.announce("MORE FROM THE %s" % winds(row), "A heavy one is with them" if last_push else "Mend and reload while they walk", "wave")
				_watch._play("alarm", base)
			_pushes[whose] = push
		Siege.Phase.HELD:
			if was < 0 or was == phase:
				return
			base.show_alarm(false)
			if mine:
				_host.nights_held += 1
				_host.note_raid_held()
				Career.note_dawn(NIGHT_XP)
				_host.note_night()
				_host.save_state()
			var held_line := _held_words(base) if mine else "%d infected came" % row[6]
			if mine and Siege.proving(row):
				held_line = "The %s held. Raise it when the materials are ready" % Tiers.name_of(int(_host.rank))
			News.over(_id(whose), "%s held" % (place if not mine else "Your base"), held_line, "raid_held")
			if home and _near(base):
				_learn()
		Siege.Phase.LOST:
			if was < 0 or was == phase:
				return
			base.show_alarm(false)
			News.over(_id(whose), "They broke into %s" % place, _pay_up() if mine else "They took what they came for", "raid_lost")


## The same for people in a truck. What they are up to is said over the wall and not here.
func _follow_crew(row: Array, base: Node3D, was: int, place: String, mine: bool, home: bool) -> void:
	var whose: int = row[0]
	var tint := UiKit.BAD if home else UiKit.AMBER
	match row[1]:
		Siege.Phase.COMING:
			var last: bool = row[5] <= LAST_CALL and not _called.get(whose, false)
			if last:
				_called[whose] = true
			News.tell(_id(whose), {
				"title": "Raiders heading for %s" % place, "line": "%s out, %d of them in a truck, from the %s" % [span(row[5]), row[6], WINDS[Siege.side_of(row)]],
				"at": base.core_at(), "ends": float(row[5]), "voice": "raid_minute" if last else "raid_raiders", "tint": tint,
				"urgent": home, "say": was < 0 or last and home,
			})
			if was < 0 and base.tier_of("siren") > 0:
				_wail = WAILS
				base.show_alarm(true)
		Siege.Phase.HERE:
			News.tell(_id(whose), {
				"title": "Raiders at %s" % place, "line": "They want what is in the %s" % _prize_words(base), "at": base.core_at(), "ends": 0.0,
				"tint": tint, "urgent": home, "voice": "", "say": was != row[1] and home,
			})
			if was != row[1]:
				_wail = 0.0
				base.show_alarm(true)
		Siege.Phase.HELD:
			if was < 0 or was == row[1]:
				return
			base.show_alarm(false)
			if mine:
				_host.nights_held += 1
				_host.note_raid_held()
				_host.note_night()
				_host.save_state()
			var stays := show.rows().any(func(crew: Array) -> bool: return int(crew[1]) == whose and int(crew[2]) == Show.Crew.Stage.STAYS)
			News.over(_id(whose), "%s held" % (place if not mine else "Your base"), "Nobody is left to drive their truck. See what is in it" if stays else "The raiders drove off with nothing", "raid_held")
			if home and _near(base):
				_learn()
		Siege.Phase.LOST:
			if was < 0 or was == row[1]:
				return
			base.show_alarm(false)
			News.over(_id(whose), "Raiders got away from %s" % place, _pay_up() if mine else "They have what they came for", "raid_lost")


func _prize_words(base: Node3D) -> String:
	var prize := Siege.prize_of(base)
	return String(Catalog.spec(String(base.bay_of(int(prize)).get("kind", ""))).get("short", "yard")).to_lower() if prize != "" else "yard"


func ask_crew(id: int, what: String) -> void:
	if _watch._runs():
		siege.meddle(id, what, _watch._here(), 1.4)
	elif Net.using_dedicated:
		_host._send({"do": "meddle", "id": id, "what": what})
	else:
		_host._send_to(int(_host._world._keeper), {"do": "meddle", "id": id, "what": what})


## What brings them, which is also what makes fewer of them come (see `Siege.size_for`).
func _why(base: Node3D) -> String:
	var out := Siege.Pull.given(base, WorldStimuli.darkness)
	var loud: Array = out.keys()
	loud.sort_custom(func(a: int, b: int) -> bool: return out[a] > out[b])
	var words := PackedStringArray(loud.slice(0, 2).map(func(cause: int) -> String: return DRAWS[cause]))
	return "drawn by %s" % (" and ".join(words) if not words.is_empty() else "the scent of people")


## How many would come next, or -1 if nobody has said yet. On a night of raiders it is how many of those.
func expected(base: Node3D) -> int:
	for whose: int in due:
		if _watch._standing().get(whose) == base:
			return due[whose]
	return -1


func _near(base: Node3D) -> bool:
	return _watch.Attacks._flat(_watch._here(), base.core_at()) < _watch.Attacks.LEAVE


func _learn() -> void:
	SkillTrees.practise(XP)


## What a night costs that was lost: part of what is stored, once. Everything that was built stays.
func _pay_up() -> String:
	last_cost = Vector2i(ceili(_host.stash_hardware * COST), ceili(_host.stash_scrap * COST))
	if last_cost != Vector2i.ZERO:
		last_cost = _host.lose_vault(last_cost.x, last_cost.y)
		_host.loose = Vector2i(mini(_host.loose.x, _host.stash_hardware), mini(_host.loose.y, _host.stash_scrap))
	else:
		last_cost = Vector2i(floori(_host.rig_hardware * RIG_COST), floori(_host.rig_scrap * RIG_COST))
		_host.rig_hardware -= last_cost.x
		_host.rig_scrap -= last_cost.y
	var bundles: int = _host.lose_shelf(ceili(_host.on_shelf() * COST))
	_host.save_state()
	var lost := PackedStringArray()
	if last_cost != Vector2i.ZERO:
		lost.append("%d hardware and %d scrap" % [last_cost.x, last_cost.y])
	if bundles > 0:
		lost.append("%d from the supply shelf" % bundles)
	return "%s lost. The rest is safe" % ", ".join(lost) if not lost.is_empty() else "There was nothing stored to lose"


func _held_words(base: Node3D) -> String:
	var taught := PackedStringArray()
	for kind: String in Catalog.WORKS:
		if base.nights_held in Catalog.WORKS[kind]["nights"]:
			taught.append(String(Catalog.WORKS[kind]["title"]).to_lower())
	return "A relief crate is on its way" if taught.is_empty() else "A relief crate is coming. New for your base: %s" % " and ".join(taught)


## How it stands, for whoever lives there.
func _stand() -> void:
	var row: Array = []
	for each: Array in rows:
		var base: Node3D = _watch._standing().get(each[0])
		if base and each[1] == Siege.Phase.HERE and (base == _host or _near(base)):
			row = each
	if row.is_empty():
		if rows.is_empty() and _host.planted() and _near(_host) and not _watch.under_attack() and not _watch.fighting(_host):
			var money: Vector2i = _host.trade.within_reach() if _host.trade != null else Vector2i.ZERO
			_stood = true
			_watch.hud.follow("YOUR BASE", Tiers.goal_words(int(_host.rank), money.x, money.y, _host.raid_held).to_upper())
			return
		if _stood:
			_stood = false
			_watch.hud.follow("", "")
		return
	_stood = true
	var base: Node3D = _watch._standing()[row[0]]
	var away: float = _watch.Attacks._flat(_watch._here(), base.core_at())
	var title := "YOUR BASE" if base == _host else "%s'S BASE" % String(base.owner_id).to_upper()
	if away > _watch.Attacks.LEAVE:
		_watch.hud.follow(title, "GO BACK AND DEFEND IT  ·  %d m" % roundi(away), true)
	elif Siege.by_road(row):
		_watch.hud.follow(title, _crew_words(row), int(_crew_row(row).get(8, -1)) >= 0)
	else:
		var near: Array = _watch._row_of(row[0])
		if Siege.push_of(row) > 0 and (near.is_empty() or near[1] in [_watch.Attacks.Phase.WARN, _watch.Attacks.Phase.BREAK]):
			_watch.hud.follow(title, "MORE FROM THE %s  ·  %d LEFT" % [winds(row), row[4]], true)
		else:
			_watch.hud.follow(title, "%d INFECTED LEFT" % row[4])


func _crew_row(row: Array) -> Dictionary:
	for crew: Array in show.rows():
		if int(crew[1]) == row[0] and int(crew[2]) < Show.Crew.Stage.OFF:
			var parts := {}
			for i in crew.size():
				parts[i] = crew[i]
			return parts
	return {}


func _crew_words(row: Array) -> String:
	var crew := _crew_row(row)
	if int(crew.get(8, -1)) >= 0:
		return "CHARGE ON THE %s" % ("GATE" if int(crew[8]) == (_host.gate_at() if _host else Catalog.GATE) else "WALL")
	if int(crew.get(11, 0)) != 0:
		return "THEY HAVE THE BAG" if int(crew[11]) > 0 else "THE BAG IS ON THE GROUND"
	return "%d %s LEFT" % [row[4], "RAIDER" if row[4] == 1 else "RAIDERS"]


## Where the push that is on its way comes from.
static func winds(row: Array) -> String:
	var found := PackedStringArray()
	for side in Siege.Tactics.sides(Siege.push_of(row), Siege.side_of(row) / 8.0 * TAU):
		found.append(WINDS[posmod(roundi(side / TAU * 8.0), 8)].to_upper())
	return " AND ".join(found)


func _wail_on(delta: float) -> void:
	if _wail <= 0.0:
		return
	_wail -= delta
	if _wail <= 0.0:
		for row: Array in rows:
			var base: Node3D = _watch._standing().get(row[0])
			if base and row[1] == Siege.Phase.COMING:
				base.show_alarm(false)


static func span(seconds: int) -> String:
	if seconds < 50:
		return "Less than a minute"
	var minutes := maxi(1, roundi(seconds / 60.0))
	return "One minute" if minutes == 1 else "%s minutes" % (["", "", "Two", "Three", "Four", "Five", "Six", "Seven"][minutes] if minutes < 8 else str(minutes))


## When the next one comes, for the board at the core. It is the same hour every night.
func when_words(base: Node3D) -> String:
	if base == null or not base._planted:
		return ""
	if not Siege.wanted(base):
		return "Too small to draw a horde yet"
	for row: Array in rows:
		if row[1] <= Siege.Phase.HERE and _watch._standing().get(row[0]) == base:
			if Siege.by_road(row):
				return "Raiders are coming" if row[1] == Siege.Phase.COMING else "Raiders are here"
			return "A horde is coming" if row[1] == Siege.Phase.COMING else "A horde is here"
	var day: float = siege.day.call()
	var at := Siege.next_at(base.core_at(), _seconds(), day)
	if at <= Siege.arrives(base.core_at(), _came.get(base.core_at(), -1), day) + 1.0:
		at += day  # Those of this night were met on their way.
	var wait := at - _seconds()
	var night := floori(at / day)
	var many := expected(base)
	if many == 0:
		return "Nobody will come tonight"
	var people: bool = Show.Crew.comes(base.core_at(), night, base.nights_held)
	return "%s %s, in %d min" % ["Raiders expected" if people else "Next horde, about %d," % many if many > 0 else "Next horde", FieldHud.clock_text(Siege.hour_of(base.core_at())), ceili(wait / 60.0)]


# The crate

func _show_crates(delta: float) -> void:
	var gone := _now() - _crates_at
	var there: Dictionary[int, bool] = {}
	for crate: Array in _crates:
		var id := int(crate[0])
		var age: float = float(crate[5]) + gone
		if age < 0.0:
			continue
		there[id] = true
		if not _shown.has(id):
			var made := Drop.new()
			add_child(made)
			made.setup(_host._zone, Vector3(crate[2], crate[3], crate[4]))
			made.name = "ReliefCrate%d" % id
			made.global_transform = _host._zone.global_transform
			made.guarded = false
			made.hushed = true
			made.asks = true
			made.fly_seconds = Schedule.FLY
			made.fall_seconds = Schedule.FALL
			made.unlock_seconds = PRY
			made.start()
			made.skip_to(age)
			_shown[id] = made
			if age < Schedule.FLY and _is_home(int(crate[1])):
				News.tell(StringName("relief:%d" % id), {"title": "Relief crate for your base", "line": "Coming down by the wall", "at": made.site, "ends": Siege.DOWN + 40.0, "voice": "raid_relief", "tint": UiKit.GOOD, "say": true, "waits": false})
		if crate[6] != 0 and not _shown[id].opened:
			if _shown[id].phase < Drop.Phase.LANDED:
				_shown[id].skip_to_landed()
			_shown[id].finish_unlock()
			News.forget(StringName("relief:%d" % id))
	for id: int in _shown.keys():
		if not there.has(id):
			News.forget(StringName("relief:%d" % id))
			_shown[id].clear()
			_shown[id].queue_free()
			_shown.erase(id)
			continue
		_shown[id].tick(delta)
		if _shown[id].pried and not _shown[id].opened and _ask_wait <= 0.0:
			_ask_wait = ASK_EVERY
			_ask(id)


## Whether a horde is on its way to this player's own base, or at it.
func expects() -> bool:
	return rows.any(func(row: Array) -> bool: return row[0] == _watch._me() and row[1] <= Siege.Phase.HERE)


func _is_home(whose: int) -> bool:
	var base: Node3D = _watch._standing().get(whose)
	return base != null and (base == _host or base.can_build())


func _ask(id: int) -> void:
	if _watch._runs():
		siege.open(id, _watch._here(), 1.4)
	elif Net.using_dedicated:
		_host._send({"do": "relief", "id": id})
	else:
		_host._send_to(int(_host._world._keeper), {"do": "relief", "id": id})


func weigh(look: RefCounted) -> void:
	show.weigh(look)
	for id: int in _shown:
		if _shown[id].waits():
			look.thing(["relief", id, _host], _shown[id]._crate)
		elif _shown[id].phase == Drop.Phase.UNLOCKING:
			_shown[id].cancel_unlock()


func offer(id: int, key: String, pressed: bool) -> void:
	var crate: Drop = _shown.get(id)
	if crate == null:
		return
	var busy := crate.phase == Drop.Phase.UNLOCKING
	_host.prompt.offer(key, "Opening Relief Crate" if busy else "Open Relief Crate", LootHud.GOLD)
	_host.prompt.progress(crate.unlock_share() if busy else -1.0)
	if pressed and crate.begin_unlock() and _host._player.has_method("act"):
		_host._player.act("loot")
