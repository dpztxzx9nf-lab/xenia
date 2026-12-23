extends "res://scripts/solo_arena.gd"

## Local weapons ladder. All fighters share the same stage order and gun tuning.
const LADDER_BOT := preload("res://scripts/gun_game_bot.gd")
const STAGES: Array[String] = ["m4", "uzi", "deagle", "glock"]
const LADDER_INK := Color("FFD193")
const SHOT_TINT := Color("9BDEDB")

var _promotion_left := 0.0
var _promotion := ""
var _live := false


func _ready() -> void:
	super._ready()
	# The shared arena created its mirrored-rules bot; use ladder loadouts here.
	bot.free()
	bot = LADDER_BOT.new()
	bot.name = "GunGameRival"
	bot.target = player
	bot.damage_scale = DAMAGE_FACTOR
	bot.position = BOT_SPAWN
	add_child(bot)
	_setup.hide()
	_change_rules.hide()
	_gallery.show()
	_score_label.add_theme_color_override("font_color", LADDER_INK)
	_show_setup()
	_live = true


func _show_setup() -> void:
	# Parent calls this once during construction, before our ladder bot exists.
	if not _live and not (bot is LADDER_BOT):
		return
	_start_ladder()


func _start_match(_chosen: Dictionary) -> void:
	_start_ladder()


func _start_ladder() -> void:
	rules = {"style": "respawn", "target": STAGES.size(), "seconds": 0.0, "difficulty": 1, "loadout": "m4"}
	player_score = 0
	bot_score = 0
	round_index = 1
	paused = false
	_promotion_left = 0.0
	_promotion = ""
	_setup.hide()
	_overlay.hide()
	_reset_life_pair()
	phase = "countdown"
	_break_left = BETWEEN_ROUNDS
	_verdict = "GUN GAME"
	_refresh_ui()


func _update_net_label() -> void:
	_net_label.text = "GUN GAME / " + ROTATION.map_title(map_id).to_upper()


func _sign(value: String, at: Vector3, yaw: float) -> void:
	super._sign("GUN GAME   /   01" if value.begins_with("ARENA") else value, at, yaw)


func _make_world() -> void:
	super._make_world()
	for direction: float in [-1.0, 1.0]:
		for i in range(2):
			_block(Vector3(direction * (5.15 + float(i) * 0.18), 0.021, 0.0), Vector3(0.09, 0.018, 5.1), LADDER_INK)
		_block(Vector3(0.0, 0.027, direction * 10.4), Vector3(3.8, 0.02, 0.075), SHOT_TINT)
		_block(Vector3(0.0, 0.027, direction * 10.7), Vector3(3.1, 0.02, 0.075), SHOT_TINT)


func _stage_weapon(score: int) -> String:
	return STAGES[clampi(score, 0, STAGES.size() - 1)]


func _weapon_name(score: int) -> String:
	return String(Weapons.spec(_stage_weapon(score)).get("label", ""))


func _reset_life_pair() -> void:
	current_weapon = _stage_weapon(player_score)
	_reset_player()
	player.look_yaw = 0.0
	player.camera_rig.yaw = 0.0
	player.camera_rig.pitch = -0.035
	Boot.face_direction(player, Vector3.UP, Vector3.FORWARD)
	bot.reset_for_round(BOT_SPAWN, _stage_weapon(bot_score), 1)
	bot.enabled = phase == "active" and not paused


func _hit_opponent(node: Node, amount: float, zone: int) -> bool:
	# Stages must be completed with their gun, not fists or an old loadout.
	if player.weapon != _stage_weapon(player_score) or zone == 3:
		return false
	return super._hit_opponent(node, amount, zone)


func _tick_match(delta: float) -> void:
	if phase == "countdown":
		_break_left -= delta
		if _break_left <= 0.0:
			phase = "active"
		return
	if phase != "active":
		return
	_promotion_left = maxf(0.0, _promotion_left - delta)
	var player_down: bool = player.health <= 0.0
	var bot_down: bool = bot.dead
	if player_down or bot_down:
		_credit_ladder(player_down, bot_down)
		return
	if player.weapon != _stage_weapon(player_score):
		player.equip_weapon(_stage_weapon(player_score))


func _credit_ladder(player_down: bool, bot_down: bool) -> void:
	if bot_down:
		player_score = mini(player_score + 1, STAGES.size())
	if player_down:
		bot_score = mini(bot_score + 1, STAGES.size())
	var player_done := player_score == STAGES.size()
	var bot_done := bot_score == STAGES.size()
	if player_done and (not bot_done or (bot_down and not player_down)):
		_finish_match(1, "You completed the weapon ladder.")
		return
	if bot_done and (not player_done or (player_down and not bot_down)):
		_finish_match(-1, "The bot completed the weapon ladder.")
		return
	# A same-tick trade credits both. A tied final stage uses the final guns
	# until a single fighter earns a clean elimination.
	if player_done and bot_done:
		_promotion = "OVERTIME   /   NEXT CLEAN ELIMINATION WINS"
	elif player_down and bot_down:
		_promotion = "TRADE   /   BOTH ADVANCE"
	else:
		_promotion = ("ADVANCED   /   " + _weapon_name(player_score)) if bot_down else ("BOT ADVANCED   /   " + _weapon_name(bot_score))
	_promotion_left = 1.1
	_reset_life_pair()


func _finish_match(winner: int, reason: String) -> void:
	if phase != "result" and winner > 0:
		FriendsRecords.record(FriendsRecords.board("gun_game", map_id), maxi(0, player_score - bot_score))
	super._finish_match(winner, reason)
	_modal_detail.text = "%s\nLADDER CLEARED   %d / %d   :   %d / %d" % [reason, player_score, STAGES.size(), bot_score, STAGES.size()]


func _refresh_ui() -> void:
	if rules.is_empty():
		return
	super._refresh_ui()
	_count_label.hide()
	_change_rules.hide()
	_score_label.text = "YOU  %d / %d     :     %d / %d  BOT" % [player_score, STAGES.size(), bot_score, STAGES.size()]
	_detail_label.text = "%s   /   %s" % [_weapon_name(player_score), _weapon_name(bot_score)]
	if player_score == STAGES.size() and bot_score == STAGES.size():
		_detail_label.text += "   /   OVERTIME"
	if phase == "active" and _promotion_left > 0.0 and not paused:
		_callout.text = _promotion
		_callout.show()


func _input(event: InputEvent) -> void:
	if phase == "result" and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")) and not event.is_echo():
		get_viewport().set_input_as_handled()
		_leave_gallery()
		return
	super._input(event)

