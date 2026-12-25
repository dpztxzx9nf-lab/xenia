extends Node3D
## Cash ($) job boards and compound hangout props.
## godot --headless --path godot res://tools/qa_job_boards_hangout.tscn -- --no-signin

const Hub := preload("res://scripts/social_hub/social_hub_manager.gd")
const Jobs := preload("res://scripts/social_hub/job_board_system.gd")
const MeshKit := preload("res://scripts/social_hub/social_hub_mesh.gd")
const WorldGrade := preload("res://scripts/world_grade.gd")

const SAVE := "user://qa_job_boards_hangout.json"

var fails := 0
var hub: Hub
var jobs: Jobs
var till: Till
var player: CharacterBody3D


class Till extends RefCounted:
	var cash := 0
	var scrap := 0

	func spend_cash(amount: int) -> bool:
		if amount <= 0 or cash < amount:
			return false
		cash -= amount
		return true

	func add_cash(amount: int, _why := "") -> int:
		if amount > 0:
			cash += amount
		return cash

	func add_scrap(amount: int, _why := "") -> int:
		if amount > 0:
			scrap += amount
		return scrap


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	Jobs.path = SAVE
	_build_stage()
	await ticks(6)
	await _check_jobs()
	await _check_hangout()
	await _check_play()
	if hub:
		hub.queue_free()
	if player:
		player.queue_free()
	await ticks(3)
	_wipe()
	Jobs.path = Jobs.PATH
	ok("nothing of the check is left on disk", not FileAccess.file_exists(SAVE))
	print("%s  qa_job_boards_hangout  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wipe() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _build_stage() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child(ground)
	player = load("res://scenes/player.tscn").instantiate()
	player.position = Vector3(0, 0.1, 0)
	add_child(player)
	till = Till.new()
	till.cash = 200
	till.scrap = 10
	hub = Hub.new()
	hub.setup(null, null, player, null, false)
	add_child(hub)
	hub.raise_qa_stage(till)
	jobs = hub.jobs
	WorldStimuli.reset()


func _check_jobs() -> void:
	ok("job board spawned cleanly", hub.views.size() == 1 and hub.views[0] != null, hub.views.size())
	ok("amber lamp glow sits above 1.2", hub.lamp_energy(0) > 1.2 and hub.lamp_energy(0) > WorldGrade.GLOW_FROM, hub.lamp_energy(0))
	ok("seeded outpost contracts are pinned", jobs.contracts_on("qa").size() >= 2, jobs.contracts_on("qa").size())
	var posted := jobs.post_contract("qa", "SUPPLY_DELIVERY", 40)
	ok("posting a Cash contract escrows the reward", posted > 0 and till.cash == 160, [posted, till.cash])
	ok("cancelling an unclaimed contract refunds escrow", jobs.cancel_contract(posted) and till.cash == 200, till.cash)
	var again := jobs.post_contract("qa", "RESCUE_ASSIST", 50)
	ok("a second post escrows again", again > 0 and till.cash == 150, till.cash)
	ok("the posted contract can be cancelled for a full refund", jobs.cancel_contract(again) and till.cash == 200, till.cash)
	var seeded: Dictionary = jobs.contracts_on("qa")[0]
	var pay_cash := int(seeded["cash"])
	var pay_scrap := int(seeded["scrap"])
	var cash_before := till.cash
	var scrap_before := till.scrap
	ok("a seeded contract can be accepted", jobs.accept_contract(int(seeded["id"])) and jobs.active_id == int(seeded["id"]))
	ok("the HUD tracks the claimed job", jobs.hud_line().contains("JOB"), jobs.hud_line())
	player.global_position = seeded["dest"] + Vector3(0.0, 0.1, 0.0)
	ok("completing at the drop pays exact Cash and Scrap",
		jobs.complete_contract(int(seeded["id"]), player.global_position)
		and till.cash == cash_before + pay_cash
		and till.scrap == scrap_before + pay_scrap
		and int(jobs.last_payout.get("cash", 0)) == pay_cash
		and int(jobs.last_payout.get("scrap", 0)) == pay_scrap,
		[till.cash, till.scrap, jobs.last_payout])
	var escort := hub.post_system_escort_contract(Vector3(0, 0, -1.6), Vector3(8, 0, 4), 90)
	var live := jobs.contract(escort)
	ok("post_system_escort_contract pins a live Escort Contract",
		escort > 0 and String(live.get("category", "")) == "FREIGHT_ESCORT" and int(live.get("cash", 0)) == 90
		and int(live.get("state", -1)) == Jobs.State.OPEN,
		live)
	jobs.save()
	ok("the board writes a save file", FileAccess.file_exists(SAVE))


func _check_hangout() -> void:
	var hangout = hub.hangout
	ok("all four hangout kinds are standing",
		hangout.hoops.size() >= 1 and hangout.darts.size() >= 1 and hangout.boxes.size() >= 1
		and hangout.chairs.size() >= 1 and hangout.coffees.size() >= 1,
		[hangout.hoops.size(), hangout.darts.size(), hangout.boxes.size(), hangout.chairs.size(), hangout.coffees.size()])
	ok("radio dial glow sits above 1.2", hangout.lamp_energy() > 1.2, hangout.lamp_energy())
	ok("a drop through the hoop is a live shot", hangout.drop_swish(0))
	var scored := false
	for i in 45:
		await ticks(1)
		if hangout.hoop_score >= 2:
			scored = true
			break
	ok("the basketball hoop scores a swish", scored and hangout.hoop_score >= 2, hangout.hoop_score)
	ok("a dart can be thrown at the board", hangout.stick_bullseye(0))
	var darted := false
	for i in 40:
		await ticks(1)
		if hangout.last_dart > 0 or hangout.dart_score > 0:
			darted = true
			break
	ok("the dartboard scores a shot", darted and hangout.dart_score > 0, [hangout.last_dart, hangout.dart_score])
	WorldStimuli.reset()
	ok("the boombox starts off", hangout.channel == 0 and not hangout.radio_on())
	hangout.cycle_radio(0)
	await ticks(2)
	ok("the boombox cycles onto Campfire Acoustic", hangout.channel == 1 and hangout.radio_on(), hangout.channel)
	ok("an unmuted boombox emits WorldStimuli", hangout.boxes.size() > 0
		and WorldStimuli.strongest(hangout.boxes[0].global_position) != null
		and hangout.last_stimuli > 0.0, hangout.last_stimuli)
	hangout.cycle_radio(0)
	hangout.cycle_radio(0)
	ok("the boombox reaches Weather / Radio Static", hangout.channel == 3, hangout.channel)
	hangout.cycle_radio(0)
	await ticks(2)
	ok("turning the boombox off drops the radio stimuli", hangout.channel == 0 and hangout.last_stimuli == 0.0, hangout.channel)
	player.brawl.stamina = 40.0
	ok("the camp chair sits the player", hangout.sit(0) and hangout.sitting and player.overlay_locked)
	await ticks(20)
	ok("sitting restores steady stamina", player.brawl.stamina > 40.0, player.brawl.stamina)
	hangout.stand()
	ok("the camp chair stands the player cleanly", not hangout.sitting and not player.overlay_locked)
	player.brawl.stamina = 50.0
	ok("the coffee thermos pours a cup", hangout.pour_coffee(0) and hangout.coffee_buff() and hangout.coffee_left > 170.0, hangout.coffee_left)
	await ticks(12)
	ok("coffee grants the stamina regen buff", hangout.regen_scale() > 1.14 and player.brawl.stamina > 50.0, [hangout.regen_scale(), player.brawl.stamina])
	ok("MeshKit lamp constant is above AgX", MeshKit.LAMP_GLOW > 1.2 and MeshKit.DIAL_GLOW > 1.2)


func _check_play() -> void:
	var p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(36)
	var live: Node = p.get_node_or_null(^"SocialHub")
	ok("PLAY raises the social hub", live != null)
	if live:
		ok("PLAY job boards spawn at the outposts", live.board_count() >= 4, live.board_count())
		ok("PLAY amber lamps glow above 1.2", live.lamp_energy(0) > 1.2, live.lamp_energy(0))
		ok("PLAY hangout props include a boombox", live.hangout != null and live.hangout.boxes.size() >= 1, live.hangout.boxes.size() if live.hangout else 0)
		var escort: int = live.post_system_escort_contract(live.jobs.board_at(0), live.jobs.board_at(0) + Vector3(12, 0, 8), 75)
		ok("PLAY Reclamation Grid hook posts an escort job", escort > 0 and String(live.jobs.contract(escort).get("category", "")) == "FREIGHT_ESCORT", escort)
	p.queue_free()
	await ticks(3)
