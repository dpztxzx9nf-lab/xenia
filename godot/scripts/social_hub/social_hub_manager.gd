extends Node3D
## Outpost Cash ($) job boards and compound hangout props for the open world.
##
## This node lies over the zone, so a place in here is a place in world metres.
## Reclamation Grid calls `post_system_escort_contract` when a freight haul or a dark
## substation needs hands on the boards.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Jobs := preload("res://scripts/social_hub/job_board_system.gd")
const Ui := preload("res://scripts/social_hub/job_board_ui.gd")
const Hangout := preload("res://scripts/social_hub/hangout_props.gd")
const MeshKit := preload("res://scripts/social_hub/social_hub_mesh.gd")
const Sounds := preload("res://scripts/social_hub/social_hub_audio.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Sites := preload("res://scripts/world_gen/clan_base_sites.gd")

const REACH := 2.4
## Major outposts and the plaza Market Dock.
const OUTPOSTS: Array[Dictionary] = [
	{"id": "plaza", "title": "Main Town Job Board", "spot": [&"main_street", -8.6, 8.8], "yaw": 180.0, "dest": [&"main_street", 28.0, 50.0]},
	{"id": "pass", "title": "Mountain Pass Job Board", "spot": [&"timber_lodge", -6.4, -16.2], "yaw": 0.0, "dest": [&"timber_lodge", 10.0, -30.0]},
	{"id": "mesa", "title": "Red Mesa Job Board", "spot": [&"airfield", 16.4, -68.0], "yaw": 90.0, "dest": [&"airfield", -50.0, -92.0]},
	{"id": "harbor", "title": "Kelp Bay Job Board", "spot": [&"kelp_bay_port", 6.2, 10.4], "yaw": 180.0, "dest": [&"kelp_bay_port", 34.0, 71.0]},
]

var world: Node
var zone: Node3D
var player: CharacterBody3D
var trading: Node
var jobs: Jobs
var ui: Ui
var hangout: Hangout
var prompt: LootHud
var views: Array[Node3D] = []

var _shown := true
var _took := false
var _bound := false
var _near_board := -1


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D, till: Node = null) -> Node3D:
	var made := new()
	made.setup(host, live_zone, who, till)
	return made


func setup(host: Node, live_zone: Node3D, who: CharacterBody3D, till: Node = null, with_view := true) -> void:
	name = "SocialHub"
	world = host
	zone = live_zone
	player = who
	trading = till
	_shown = with_view


func boot_rules() -> void:
	name = "SocialHub"
	_shown = false
	jobs = Jobs.new()
	jobs.boot_rules()
	hangout = Hangout.new()
	hangout.boot_rules()


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	if jobs == null:
		jobs = Jobs.new()
		jobs.setup(trading, _owner())
		add_child(jobs)
	if hangout == null:
		hangout = Hangout.new()
		hangout.setup(player, zone, _shown)
		add_child(hangout)
	if _shown:
		prompt = LootHud.new()
		prompt.name = "HubPrompt"
		add_child(prompt)
		ui = Ui.new()
		ui.setup(world, jobs, player)
		add_child(ui)
		_raise_outposts()
		_raise_compounds()
	elif jobs.boards.is_empty():
		jobs.seed_missing()
	jobs.restore()
	_bind_net()


func _exit_tree() -> void:
	if jobs:
		jobs.save()
	if _bound and Net.message.is_connected(_hear):
		Net.message.disconnect(_hear)
		_bound = false


func shift_world(_by: Vector3) -> void:
	if zone:
		global_transform = zone.global_transform
		force_update_transform()


func ui_open() -> bool:
	return ui != null and ui.ui_open()


func offered() -> String:
	return prompt.offered() if prompt else ""


func post_system_escort_contract(origin: Vector3, dest: Vector3, cash_reward: int) -> int:
	if jobs == null:
		return -1
	return jobs.post_system_escort_contract(origin, dest, cash_reward)


func board_count() -> int:
	return views.size() if _shown else (jobs.board_count() if jobs else 0)


func lamp_energy(i := 0) -> float:
	if i < 0 or i >= views.size():
		return 0.0
	return MeshKit.lamp_energy(views[i])


func _process(delta: float) -> void:
	if jobs:
		jobs.tick_save(delta)
		if player:
			jobs.try_complete_near(_spot())
	if hangout and player and hangout.sitting:
		player.velocity = Vector3.ZERO
	if _shown:
		_handle_input()


func _raise_outposts() -> void:
	for row in OUTPOSTS:
		var at: Vector3 = Places.stand(row["spot"])
		var dest: Vector3 = Places.stand(row["dest"])
		_raise_board(String(row["id"]), String(row["title"]), at, dest, float(row["yaw"]))
		hangout.raise_cluster(at + Vector3(2.8, 0.0, 1.6), float(row["yaw"]), String(row["id"]) != "harbor")


func _raise_compounds() -> void:
	if world == null:
		return
	var bases: Variant = world.get("clan_bases")
	if bases == null or bases.get("bases") == null:
		return
	for i in bases.bases.size():
		var frame: Transform3D = bases.bases[i]["frame"]
		var at: Vector3 = frame * Vector3(-8.4, 0.0, 4.4)
		var dest: Vector3 = frame * Vector3(6.8, 0.0, 4.6)
		var yaw := rad_to_deg(frame.basis.get_euler().y)
		_raise_board("base_%d" % i, "%s Job Board" % String(bases.bases[i].get("name", "Compound")), at, dest, yaw)
		hangout.raise_cluster(frame * Vector3(-6.6, 0.0, 6.6), yaw, i % 2 == 0)


func _raise_board(id: String, title: String, at: Vector3, dest: Vector3, yaw: float) -> void:
	jobs.add_board(id, title, at, dest)
	var view := MeshKit.job_board()
	view.position = at
	view.rotation.y = deg_to_rad(yaw)
	add_child(view)
	views.append(view)


func raise_qa_stage(till: Object) -> void:
	_shown = true
	if jobs == null:
		jobs = Jobs.new()
		jobs.setup(till, "qa_job_boards")
		add_child(jobs)
	else:
		jobs.till = till
		jobs.owner_name = "qa_job_boards"
	if hangout == null:
		hangout = Hangout.new()
		hangout.setup(player, null, true)
		add_child(hangout)
	if prompt == null:
		prompt = LootHud.new()
		add_child(prompt)
	if ui == null:
		ui = Ui.new()
		ui.setup(self, jobs, player)
		add_child(ui)
	_raise_board("qa", "QA Job Board", Vector3(0.0, 0.0, -1.6), Vector3(6.0, 0.0, -1.6), 0.0)
	jobs.seed_missing()
	hangout.raise_solo()


func _handle_input() -> void:
	if prompt == null or player == null:
		return
	var key := _key_name()
	var pressed := Input.is_action_just_pressed("interact")
	if _took:
		_took = false
		pressed = false
	if ui_open():
		prompt.offer("", "")
		if pressed or Input.is_action_just_pressed("ui_cancel"):
			ui.close()
			_took = true
		return
	var hands_free: bool = player.get("dying") != true and not Boot.map_open and player.get("chat_controls_locked") != true
	if hangout and hangout.sitting:
		prompt.offer(key, "Stand up")
		if pressed:
			hangout.stand()
			_took = true
		return
	if not hands_free:
		prompt.offer("", "")
		return
	var here := _spot()
	_near_board = _board_near(here)
	if _near_board >= 0:
		prompt.offer(key, "Open the Job Board")
		if pressed:
			var board: Dictionary = jobs.boards[_near_board]
			ui.open_board(String(board["id"]), String(board["title"]))
			Sounds.play(self, "pin", views[_near_board].global_position if _near_board < views.size() else player.global_position)
			_took = true
		return
	if hangout:
		var offer := hangout.offer(here)
		if not offer.is_empty():
			prompt.offer(key, String(offer["text"]))
			if pressed:
				hangout.use(String(offer["kind"]), int(offer["i"]))
				_took = true
			return
	prompt.offer("", "")


func _board_near(spot: Vector3) -> int:
	var best := -1
	var gap := REACH
	for i in jobs.boards.size():
		var at: Vector3 = jobs.boards[i]["at"]
		var here := Vector2(spot.x - at.x, spot.z - at.z).length()
		if here <= gap and absf(spot.y - at.y) < 3.2:
			gap = here
			best = i
	return best


func _spot() -> Vector3:
	if player == null:
		return Vector3.ZERO
	return zone.to_local(player.global_position) if zone else player.global_position


func _owner() -> String:
	if Account.signed_in and String(Account.player_name).strip_edges() != "":
		return String(Account.player_name).strip_edges()
	return "local"


func _key_name() -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label("interact", Settings.values)
	return Settings.binding_label("interact", Settings.values)


func _bind_net() -> void:
	if _bound:
		return
	Net.message.connect(_hear)
	_bound = true


func _hear(_from: int, data: Dictionary) -> void:
	var kind := String(data.get("t", data.get("op", "")))
	if kind == "ow_jobs" and jobs:
		jobs.accept_pack(data.get("j"))
