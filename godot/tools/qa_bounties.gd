extends "res://tools/qa_open_world.gd"
## The bounty boards, in a world of the player's own: what hangs there, taking a contract, doing
## one of every kind, being paid, and what is still there after a new start.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_bounties.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Bounties := preload("res://scripts/bounties/bounties.gd")
const Plan := Bounties.Plan
const Kind := Plan.Kind
const Registry := Plan.Registry
const Lies := preload("res://tools/loot_on_ground.gd")
const ModSave := preload("res://scripts/weapon_mods/weapon_mod_save.gd")
const LifeSave := preload("res://scripts/wildlife/wildlife_save.gd")
const TradeSave := preload("res://scripts/world_gen/wallet_save.gd")
const PackSave := preload("res://scripts/vehicles/logistics_save.gd")
const BUILDS := "user://qa_bounty_builds.cfg"
const FILES: Array[String] = ["user://qa_bounty_mods.json", "user://qa_bounty_life.json", "user://qa_bounty_cash.json", "user://qa_bounty_pack.json", BUILDS, "user://qa_bounty_jobs.json", "user://xenia_career_qa_bounties.json"]

var b: Bounties


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account("qa_bounties")
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	ModSave.path = FILES[0]
	LifeSave.path = FILES[1]
	TradeSave.path = FILES[2]
	PackSave.path = FILES[3]
	Bounties.Save.path = FILES[5]
	_check_plan()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(20)
	b = p.bounties
	clear_all()
	p.get_node(^"Wildlife")._loose = false
	await _check_boards()
	await _check_taking()
	await _check_crate()
	await _check_target()
	await _check_holdout()
	await _check_delivery()
	await _check_hunt()
	await _check_turn()
	_check_disk()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_bounties  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	for path in FILES:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Any contract of a kind that hangs now, put into hand without its paper.
func hand(kind: Kind, good := func(_job: Dictionary) -> bool: return true) -> Dictionary:
	for board in b.boards:
		for job in Plan.on_board(board.number, b._window):
			if job["kind"] == kind and job["id"] not in b._seen and good.call(job):
				if b.take(job["id"]):
					return job
	return {}


func go_to(board: Node3D) -> void:
	put(p.zone.to_local(board.front()) + Vector3.UP * 0.1)
	await ticks(6)
	face(-board.global_basis.z)
	await ticks(6)


func _paid(job: Dictionary) -> bool:
	return absi(Lies.amount(p, "swap") - Plan.Trade.worth_of(Dictionary(job["pays"].reduce(func(sum: Dictionary, row: Array) -> Dictionary: return sum.merged({row[0]: row[1]}), {})))) <= 1


func _check_plan() -> void:
	var kinds := {}
	var wrong: Array = []
	var pay := Vector2i(9999, 0)
	var began := Time.get_ticks_msec()
	for window in 12:
		for board in Plan.boards().size():
			var jobs := Plan.on_board(board, window)
			var mix := {}
			for job in jobs:
				kinds[job["kind"]] = int(kinds.get(job["kind"], 0)) + 1
				mix[job["kind"]] = true
				pay = Vector2i(mini(pay.x, job["worth"]), maxi(pay.y, job["worth"]))
				var at: Vector3 = job["at"]
				if job["title"] == "" or not at.is_finite() or job["worth"] < 50 or not Plan.is_number(job["id"]):
					wrong.append(job)
				if job["kind"] == Kind.CRATE and (Places.height_at(at.x, at.z) < 1.5 or Places.field().slope_at(at.x, at.z) > 0.2):
					wrong.append(job)
			if mix.size() != jobs.size() or jobs.size() < 3 or jobs.size() > 5:
				wrong.append([window, board, mix.keys()])
	ok("every board has three to five contracts, each of another kind", wrong.is_empty(), wrong.slice(0, 3))
	ok("all five kinds hang somewhere", kinds.size() == 5, kinds)
	ok("they pay something worth the way", pay.x >= 100 and pay.y <= 900, pay)
	print("took %.1f ms a board" % ((Time.get_ticks_msec() - began) / 72.0))
	var one := Plan.of(Plan.number(3, 2, 1)).duplicate()
	Plan._known.clear()
	ok("a number always means the same contract", Plan.of(Plan.number(3, 2, 1)) == one)
	ok("made up numbers mean none", not Plan.is_number(-1) and not Plan.is_number(3 * 64 + 7 * 8) and not Plan.is_number(3 * 64 + 8 + 4))


func _check_boards() -> void:
	ok("a board stands beside every stall", b.boards.size() == p.get_node(^"BlackMarket").stalls.size(), b.boards.size())
	for board in b.boards:
		await go_to(board)
		var place: String = Plan.boards()[board.number]["name"]
		ok("%s: the board can be read" % place, "bounty board" in b.offered() and p.player.is_on_floor(), [b.offered(), here()])
		var before: Vector3 = board.to_local(p.player.global_position)
		Input.action_press("move_forward")
		await ticks(50)
		Input.action_release("move_forward")
		var after: Vector3 = board.to_local(p.player.global_position)
		ok("%s: and is solid" % place, after.z > 0.2 and before.z > 0.9, [before, after])
		var inside: Array = []
		var query := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.3, 1.6, 0.1)
		query.shape = box
		query.transform = board.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 1.25, 0))
		for hit: Dictionary in board.get_world_3d().direct_space_state.intersect_shape(query):
			if not board.is_ancestor_of(hit["collider"]) and hit["collider"] != p.player:
				inside.append(hit["collider"].get_path())
		ok("%s: it stands in nothing else" % place, inside.is_empty(), inside)
		ok("%s: with its papers" % place, board.papers.filter(func(sheet: Node3D) -> bool: return sheet.visible).size() == Plan.count_of(board.number))


func _check_taking() -> void:
	var board := b.boards[0]
	await go_to(board)
	Input.action_press("interact")
	await ticks(2)
	await get_tree().process_frame
	Input.action_release("interact")
	await ticks(2)
	ok("the key opens it", b.ui.is_open() and p.player.overlay_locked)
	ok("it lists all five", b.ui.buttons.size() == 5, b.ui.buttons.keys())
	for i in 3:
		b.settle("take:%d" % Plan.number(b._window, 0, i))
	ok("three can be taken", b.held.size() == 3 and board.papers.filter(func(sheet: Node3D) -> bool: return sheet.visible).size() == 2, b.held)
	b.settle("take:%d" % Plan.number(b._window, 0, 4))
	ok("and no more at once", b.held.size() == 3)
	ok("they are on the map", b.held.keys().all(func(id: int) -> bool: return Bounties.News.knows(Bounties._news_id(id))))
	ok("nobody is paid for nothing", not b.collect(b.held.keys()[0]))
	for id: int in b.held.keys():
		b.settle("drop:%d" % id)
	ok("what is given up is gone, and its paper too", b.held.is_empty() and not b.take(Plan.number(b._window, 0, 0)) and not Bounties.News.knows(Bounties._news_id(Plan.number(b._window, 0, 0))))
	b.ui.close()
	ok("a new day of papers for the rest of this", b._seen.size() == 3)
	b._seen.clear()


## Back at a board, everything that is done is paid.
func paid(job: Dictionary) -> void:
	var board := b.boards[1]
	await go_to(board)
	Lies.clear(p)
	b.open_at(board)
	p.player.equip_weapon("m4")
	ok("%s: it is done and waits to be paid" % job["title"], b.held.get(job["id"], false) == true, b.held)
	b.settle("pay:%d" % job["id"])
	await ticks(4)
	ok("%s: the money lies at the board" % job["title"], _paid(job) and not b.held.has(job["id"]), [Lies.amount(p, "swap"), job["worth"]])
	b.ui.close()
	Lies.clear(p)


func _check_crate() -> void:
	var job := hand(Kind.CRATE)
	var at: Vector3 = job["at"]
	put(at + Vector3(0, 0.3, 2.2))
	await ticks(90)
	ok("a lost crate lies where the contract says", b._crates.has(job["id"]), job["title"])
	await turn_to(b._crates[job["id"]].crate)
	await ticks(4)
	ok("it can be opened", "Open Lost" in b.offered(), b.offered())
	b._report(job["id"])
	await ticks(6)
	ok("and throws out what it held", Lies.amount(p, "swap") > 30 and b._crates[job["id"]].open, Lies.amount(p, "swap"))
	await paid(job)


func _check_target() -> void:
	var job := hand(Kind.TARGET)
	put(job["at"] + Vector3(22, 0.3, 0))
	var body: Node3D
	for i in 400:
		await ticks(1)
		p.player.health = 100.0
		if not b.foes.is_empty() and p._zombies.has(b.foes[0][1]):
			body = p._zombies[b.foes[0][1]]
			if b.foes[0][2].size() == 3 and body.has_node(^"Named"):
				break
	ok("%s is there, with company and a name" % job["who"], body != null and body.has_node(^"Named") and b.foes[0][2].size() == 3, b.foes)
	if body == null:
		return
	ok("tougher than others of the kind", body.full_health > p.TOUGHNESS[body.kind] * 1.9, [body.full_health, p.TOUGHNESS[body.kind]])
	body.health = body.full_health * 0.5
	put(job["at"] + Vector3(600, 0.3, 0))
	await ticks(60)
	ok("nobody near, and they are put away", b.foes.is_empty() and not b.held[job["id"]], b.foes)
	put(job["at"] + Vector3(22, 0.3, 0))
	for i in 400:
		await ticks(1)
		p.player.health = 100.0
		if not b.foes.is_empty() and p._zombies.has(b.foes[0][1]):
			break
	body = p._zombies[b.foes[0][1]]
	ok("and come back as hurt as they were", absf(body.health / body.full_health - 0.5) < 0.1, body.health / body.full_health)
	# A player who takes over the world knows them as ordinary ones, as hurt as they are.
	var strong: float = body.full_health
	var share: float = body.health / body.full_health
	body.full_health = p.TOUGHNESS[body.kind]
	body.health = body.full_health * share
	b.rules.adopt(b.rules.pack()[0])
	b._say_held()
	ok("a new keeper keeps them as strong and as hurt", absf(body.full_health - strong) < 0.01 and absf(body.health / body.full_health - share) < 0.01, [body.full_health, strong, body.health])
	for i in 40:
		if p._zombies.has(body.arena_id):
			p._land_hit(Net.local_id, body.arena_id, 90.0, 0)
		await ticks(2)
		if b.held[job["id"]]:
			break
	ok("dead is done", b.held[job["id"]] == true)
	var before: int = b.parts.size()
	await paid(job)
	ok("the attachment is on the gun or waits at the board", p.get_node(^"WeaponMods").built("m4", job["part"]) or b.parts.size() == before + 1, [job["part"], b.parts])


func _check_holdout() -> void:
	var job := hand(Kind.HOLDOUT)
	var there: Node = p.holdouts
	await ticks(30)
	ok("a generator at rest pays nobody", not b.held[job["id"]])
	there.active = job["site"]
	there.phase = there.Phase.DONE
	await ticks(30)
	ok("held to the end is done", b.held[job["id"]] == true)
	there.phase = there.Phase.IDLE
	there.active = -1
	await paid(job)


func _check_delivery() -> void:
	var job := hand(Kind.DELIVERY)
	var pack: RefCounted = p.logistics.pack
	ok("the parcel is in the field pack", pack.count(Plan.PARCEL) == 1)
	var to := b.boards[job["to"]]
	await go_to(b.boards[0])
	b.open_at(b.boards[0])
	ok("nobody else takes it", b._hand_words(job["id"]) == "" and not b.settle("hand:%d" % job["id"]))
	b.ui.close()
	await go_to(to)
	Lies.clear(p)
	b.open_at(to)
	b.settle("hand:%d" % job["id"])
	await ticks(4)
	ok("handed over and paid on the spot", pack.count(Plan.PARCEL) == 0 and not b.held.has(job["id"]) and _paid(job), [pack.count(Plan.PARCEL), Lies.amount(p, "swap")])
	b.ui.close()


func _check_hunt() -> void:
	b._ask_wait = 0.0
	var job := hand(Kind.HUNT)
	var life: Node = p.wildlife
	await go_to(b.boards[1])
	Lies.clear(p)
	b.open_at(b.boards[1])
	ok("without the pelts there is nothing to hand over", b._hand_words(job["id"]) == ", 0 of %d" % job["many"], b._hand_words(job["id"]))
	life.pelts[job["what"]] = job["many"] + 1
	b.settle("hand:%d" % job["id"])
	await ticks(4)
	ok("with them it is paid", life.pelts[job["what"]] == 1 and not b.held.has(job["id"]) and _paid(job), [life.pelts, Lies.amount(p, "swap")])
	b.ui.close()


func _check_turn() -> void:
	var job := hand(Kind.CRATE)
	var before := b._window
	p.zone.atmosphere._seconds += Plan.WINDOW
	await ticks(4)
	ok("new papers go up, and what was taken is kept", b._window == before + 1 and b.held.has(job["id"]) and b._seen.is_empty(), [before, b._window])
	b.parts.append(Registry.RAIL)
	b._keep()


func _check_disk() -> void:
	var kept := Bounties.Save.read()
	var again := Bounties.new()
	again._load()
	ok("it is all there after a new start", again.held == b.held and again.parts == b.parts, kept)
	again.free()
