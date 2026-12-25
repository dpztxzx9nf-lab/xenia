extends "res://scripts/play.gd"
## Shared offline 4v4 match layer. No online account, service or MMO changes.
const ROTATION := preload("res://scripts/map_rotation.gd")
const BOT := preload("res://scripts/team_bot.gd")
const OBJ := preload("res://scripts/team_objectives.gd")
const SETUP := preload("res://scripts/team_match_setup.gd")
const TDM_UI := preload("res://scripts/tdm_presentation.gd")
const FLOOR := Boot.PLANET_RADIUS
const COUNT := 8
const DAMAGE_SCALE := 18.0
const RESPAWN := 2.5
const PROTECT := 0.75
const BLUE := Color("89D9FC")
const ORANGE := Color("FFAD74")
const GOLD := Color("FFDB96")
const TITLES := {
	"team_deathmatch":"TEAM DEATHMATCH", "domination":"DOMINATION",
	"hardpoint":"HARDPOINT", "kill_confirmed":"KILL CONFIRMED",
	"search_destroy":"SEARCH & DESTROY", "capture_flag":"CAPTURE THE FLAG"
}
var mode_id := "team_deathmatch"
## The map in play. It owns its spawns, objectives, bot routes and flag lanes.
var arena: Node3D
var map_id: String="crossover"
var objective: OBJ
var bots: Array[BOT] = []
var actors: Array[CharacterBody3D] = []
var teams: Array[int] = [0,0,0,0,1,1,1,1]
var alive: Array[bool] = []
var respawn_left: Array[float] = []
var shield: Array[float] = []
var kills: Array[int] = []
var deaths: Array[int] = []
var markers: Array[Label3D] = []
var ctf_stage: Array[int] = [0,0,0,0,0,0,0,0]
var rules: Dictionary = {}
var phase := "setup"
var paused := false
var current_weapon := "m4"
var time_left := 0.0
var round_index := 1
var attack_team := 0
var countdown := 3.0
var think_left := 0.0
var callout := ""
var _setup: SETUP
var _base_layers: Array[CanvasLayer] = []
var _game_layer: CanvasLayer
var _score_blue: Label
var _score_orange: Label
var _clock_label: Label
var _objective_label: Label
var _objective_detail: Label
var _personal_label: Label
var _mode_label: Label
var _round_label: Label
var _callout_label: Label
var _overlay: CenterContainer
var _modal_heading: Label
var _modal_detail: Label
var _resume: Button
var _rematch: Button
var _change_rules: Button
var _board: Array[Label] = []
var _tdm: TDM_UI
var _tdm_scrim: ColorRect

func _ready() -> void:
	Net.leave()
	mode_id=String(Boot.range_mode) if TITLES.has(String(Boot.range_mode)) else "team_deathmatch"
	Boot.map_open=true
	map_id=ROTATION.selected("team")
	arena=load("res://scripts/%s_map.gd" % (map_id if map_id in ["harbor","courtyard","metro","foundry","terminal","canals"] else "crossover")).new()
	arena.set("mode_id",mode_id)
	add_child(arena)
	objective=OBJ.new()
	add_child(objective)
	player=load("res://scenes/player.tscn").instantiate()
	player.name="Player"
	player.flat_ground=true
	player.manual_respawn=true
	player.safe_margin=0.012
	player.damage_scale=DAMAGE_SCALE
	player.match_hit=_hit_opponent
	player.collision_layer=2
	player.collision_mask=1
	player.set_meta("team",0)
	player.position=arena.spawn_points(0)[0]
	player.spawn_point=player.position
	add_child(player)
	actors.append(player)
	var rig:=Node3D.new()
	rig.set_script(preload("res://scripts/orbit_camera.gd"))
	rig.target=player
	rig.pitch=-0.035
	var camera:=Camera3D.new()
	camera.name="Camera3D"
	camera.current=true
	rig.add_child(camera)
	player.camera_rig=rig
	add_child(rig)
	var path_points:Array[Vector3]=arena.route_points()
	var path_edges:Array[Vector2i]=arena.route_edges()
	for i in range(1,COUNT):
		var bot:=BOT.new()
		bot.name="TeamRacer%02d"%i
		bot.index=i
		bot.humanized=mode_id=="team_deathmatch"
		bot.team=teams[i]
		bot.set_meta("team",teams[i])
		# Shared out by size so both teams are equally easy to hit. Keep in step with tdm_presentation.NAMES:
		# Drift, Ember, Blackout for blue; Pace, Field, Bone, Pace II for orange.
		bot.skin_id=["imani","rhea","rowan","june","mina","tomas","felix"][i-1]
		bot.skin_female=i<=4
		bot.route_points=path_points
		bot.route_edges=path_edges
		bot.damage_scale=DAMAGE_SCALE
		bot.damage_callback=_bot_damage
		bot.position=arena.spawn_points(teams[i])[i%4]
		add_child(bot)
		bots.append(bot)
		actors.append(bot)
		bot.add_to_group("zombies")
		var label:=Label3D.new()
		label.name="TeamBadge"
		label.text=TDM_UI.NAMES[i] if mode_id=="team_deathmatch" else ("ALLY %d"%i if bot.team==0 else "RIVAL %d"%(i-3))
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size=40
		label.pixel_size=0.0075
		label.outline_size=5
		label.modulate=BLUE if bot.team==0 else ORANGE
		label.position=Vector3.UP*2.12
		bot.add_child(label)
		markers.append(label)
	for bot in bots:
		bot.actors=actors
	_build_hud()
	_setup_online()
	for layer in get_children():
		if layer is CanvasLayer:
			_base_layers.append(layer)
	_build_team_ui()
	_show_setup()

func _update_net_label() -> void:
	_net_label.text=""
	_net_label.hide()

func _is_round_mode()->bool:
	return mode_id=="search_destroy"

func _spawn_for(i:int)->Vector3:
	var side:=teams[i]
	if _is_round_mode() and attack_team==1:
		side=1-side
	var spawn_set:Array[Vector3]=arena.spawn_points(side)
	return spawn_set[i%4]

func _reset_actor(i:int, with_shield:bool=true)->void:
	ctf_stage[i]=0
	var where:=_spawn_for(i)
	var actor:=actors[i]
	if i==0:
		player.spawn_point=where
		player.owned_weapons.assign([current_weapon])
		player.equip_weapon(current_weapon)
		player.resupply_match_ammo()
		player.respawn()
		var heading:=Vector3.FORWARD if where.z>0 else Vector3.BACK
		player.look_yaw=0.0 if where.z>0.0 else PI
		player.camera_rig.yaw=player.look_yaw
		player.camera_rig.pitch=-0.035
		Boot.face_direction(player,Vector3.UP,heading)
	else:
		var bot:=bots[i-1]
		bot.show()
		bot.reset_for_round(where,current_weapon,int(rules.get("difficulty",1)))
		bot.goal=where
		bot.enabled=phase=="active" and not paused
		markers[i-1].show()
	alive[i]=true
	respawn_left[i]=0.0
	shield[i]=PROTECT if with_shield else 0.0

func _show_setup()->void:
	phase="setup"
	paused=false
	player.match_controls_locked=true
	for bot in bots:
		bot.enabled=false
		bot.set_physics_process(false)
	Boot.map_open=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	_setup.show()
	_overlay.hide()
	if _tdm_scrim:
		_tdm_scrim.hide()
	for layer in _base_layers:
		layer.hide()
	_game_layer.show()
	_refresh_ui()

func _start_match(chosen:Dictionary)->void:
	if _tdm:
		_tdm.reset()
	rules=chosen.duplicate()
	current_weapon=Weapons.resolve(String(rules.get("loadout","m4")))
	if current_weapon=="random":
		current_weapon=["m4","glock"].pick_random()
	if current_weapon not in ["m4","glock"]:
		current_weapon="m4"
	alive.clear()
	respawn_left.clear()
	shield.clear()
	kills.clear()
	deaths.clear()
	for i in COUNT:
		alive.append(true)
		respawn_left.append(0.0)
		shield.append(0.0)
		kills.append(0)
		deaths.append(0)
	player.kills=0
	round_index=1
	attack_team=0
	paused=false
	objective.configure(mode_id,int(rules.get("target",50)),arena.zone_points(),arena.hill_points(),arena.site_points(),arena.flag_points())
	_begin_round()
	_setup.hide()
	_overlay.hide()
	for layer in _base_layers:
		layer.show()

func _begin_round()->void:
	phase="countdown"
	paused=false
	countdown=3.0
	think_left=0.0
	time_left=float(rules.get("seconds",300.0))
	callout="ROUND %02d"%round_index if _is_round_mode() else "GET READY"
	if _is_round_mode():
		objective.reset_round(attack_team)
	for i in COUNT:
		_reset_actor(i,false)
	_apply_state()

func _apply_state()->void:
	var active:=phase=="active" and not paused
	var modal:=phase in ["setup","result"] or paused
	player.match_controls_locked=not active or (not alive.is_empty() and not alive[0])
	for bot in bots:
		bot.enabled=active and not bot.dead
		bot.set_physics_process(active)
	Boot.map_open=modal
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if modal else Boot.gameplay_mouse_mode()
	_overlay.visible=paused or phase=="result"
	if _tdm:
		_tdm_scrim.visible=_overlay.visible
		for layer in _base_layers:
			layer.visible=not modal
	_resume.visible=paused
	_rematch.visible=phase=="result" and not paused
	_change_rules.visible=not paused
	if paused:
		_modal_heading.text="PAUSED"
		_modal_heading.add_theme_color_override("font_color",GOLD)
		_modal_detail.text="The match clock and opponents are paused."
		_resume.grab_focus()

func _hit_opponent(node:Node,amount:float,zone:int)->bool:
	if not node is CharacterBody3D:
		return false
	return _apply_damage(0,actors.find(node),amount,zone)

func _bot_damage(shooter:CharacterBody3D,victim:CharacterBody3D,amount:float,zone:int)->bool:
	return _apply_damage(actors.find(shooter),actors.find(victim),amount*(2.0 if zone==1 else 1.0),zone)

func _apply_damage(killer:int,victim:int,amount:float,zone:int)->bool:
	if (_tdm and objective.winner!=-2) or phase!="active" or paused or killer<0 or victim<0 or killer>=COUNT or victim>=COUNT or killer==victim:
		return false
	if not alive[killer] or not alive[victim] or teams[killer]==teams[victim] or shield[victim]>0.0 or not is_finite(amount) or amount<=0.0:
		return false
	var killed:=false
	if victim==0:
		player.take_damage(amount)
		killed=player.health<=0.0
	else:
		killed=bots[victim-1].take_hit(amount,zone)
	if killed:
		_record_elimination(killer,victim)
	return true

func _record_elimination(killer:int,victim:int)->void:
	if (_tdm and objective.winner!=-2) or victim<0 or victim>=COUNT or not alive[victim]:
		return
	alive[victim]=false
	deaths[victim]+=1
	if killer>=0 and killer<COUNT and teams[killer]!=teams[victim]:
		kills[killer]+=1
		if killer==0:
			player.kills=kills[0]
			_confirm_player_kill.call_deferred()
	respawn_left[victim]=RESPAWN
	if victim==0:
		player.match_controls_locked=true
	else:
		bots[victim-1].enabled=false
		markers[victim-1].hide()
	objective.on_elimination(killer,victim,actors[victim].global_position,teams)
	if _tdm:
		_tdm.on_elimination(killer,victim)
	think_left=0.0

func _confirm_player_kill()->void:
	if is_inside_tree() and is_instance_valid(player):
		player.confirm_kill()

func _fall(i:int)->void:
	if i==0:
		player.take_damage(player.health+1.0)
	else:
		bots[i-1].take_hit(bots[i-1].health+1.0)
	_record_elimination(-1,i)

func _opponent(i:int)->CharacterBody3D:
	var best:CharacterBody3D=null
	var near:=INF
	for j in COUNT:
		if not alive[j] or teams[i]==teams[j]:
			continue
		var d:=actors[i].global_position.distance_squared_to(actors[j].global_position)
		if d<near:
			near=d
			best=actors[j]
	return best

func _think()->void:
	for j in bots.size():
		var bot:=bots[j]
		var i:=j+1
		if not alive[i]:
			continue
		if bot.humanized:
			continue
		bot.target=_opponent(i)
		var dest:Vector3=objective.goal_for(i,actors,alive,teams)
		if not dest.is_finite():
			dest=bot.target.global_position if is_instance_valid(bot.target) else _spawn_for(i)
		bot.objective_runner=false
		if mode_id=="capture_flag":
			dest=_ctf_role_goal(i,bot,dest)
		bot.goal=dest

func _ctf_role_goal(i:int,bot:BOT,fallback:Vector3)->Vector3:
	if objective._flags.size()!=2:
		return fallback
	var team:=teams[i]
	var own:Dictionary=objective._flags[team]
	var rival_flag:Dictionary=objective._flags[1-team]
	if int(rival_flag["carrier"])==i:
		bot.objective_runner=true
		return arena.flag_points()[team]
	if int(own["carrier"])>=0 or bool(own["dropped"]) or int(rival_flag["carrier"])>=0 or bool(rival_flag["dropped"]):
		# Recover our flag, escort our carrier, or recover the dropped rival flag.
		return fallback
	var role:=i%4
	var side:=1.0 if team==0 else -1.0
	if role in [1,2]:
		bot.objective_runner=true
		# Alternate both flank lanes so the two teams cannot all run into one
		# central fight. Stage through the lane points the map gives.
		var lane:Array[Vector3]=arena.flag_lane(team,role==1)
		if ctf_stage[i]<lane.size() and bot.position.distance_to(lane[ctf_stage[i]])<2.0:
			ctf_stage[i]+=1
		return lane[ctf_stage[i]] if ctf_stage[i]<lane.size() else arena.flag_points()[1-team]
	# A supporting fighter holds an open mid-lane instead of abandoning
	# the team's base and crowding the flag runners.
	return arena.hold_point(team) if not is_instance_valid(bot.target) or bot.target.position.z*side<0.0 else bot.target.position

func _physics_process(delta:float)->void:
	if player==null or paused or phase in ["setup","result"]:
		return
	if phase=="countdown" or phase=="round_rest":
		countdown=maxf(0.0,countdown-delta)
		if countdown<=0.0:
			if phase=="round_rest":
				round_index+=1
				attack_team=1-attack_team
				_begin_round()
			else:
				phase="active"
				callout=""
				_apply_state()
		return
	if phase!="active":
		return
	time_left=maxf(0.0,time_left-delta)
	if _tdm:
		_tdm.age(delta)
		if objective.winner!=-2:
			_finish(objective.winner)
			return
	for i in COUNT:
		shield[i]=maxf(0.0,shield[i]-delta)
		if alive[i] and (not _tdm or objective.winner==-2) and (actors[i].global_position.y<FLOOR-5.0 or absf(actors[i].position.x)>50.0 or absf(actors[i].position.z)>50.0):
			_fall(i)
		if not alive[i] and not _is_round_mode():
			respawn_left[i]=maxf(0.0,respawn_left[i]-delta)
			if respawn_left[i]<=0.0:
				_reset_actor(i)
				if i==0:
					player.match_controls_locked=false
	objective.tick(delta,actors,alive,teams)
	if time_left<=0.0:
		objective.on_timeout(alive,teams)
	if objective.winner!=-2:
		_finish(objective.winner)
		return
	if _is_round_mode() and objective.round_winner!=-2:
		phase="round_rest"
		countdown=3.0
		callout="ROUND DRAW" if objective.round_winner<0 else ("BLUE WINS ROUND" if objective.round_winner==0 else "ORANGE WINS ROUND")
		_apply_state()
		return
	think_left-=delta
	if think_left<=0.0:
		think_left=0.25
		_think()

func _finish(winner:int)->void:
	if phase != "result" and winner == 0 and FriendsRecords.standard_team(mode_id, rules):
		FriendsRecords.record(FriendsRecords.board(mode_id, map_id), kills[0])
	phase="result"
	paused=false
	_modal_heading.text="VICTORY" if winner==0 else ("DEFEAT" if winner==1 else "DRAW")
	_modal_detail.text="BLUE  %d    :    %d  ORANGE\nYour eliminations  %d   /   Deaths  %d"%[objective.scores[0],objective.scores[1],kills[0],deaths[0]]
	if _tdm:
		_modal_heading.add_theme_color_override("font_color",BLUE if winner==0 else (ORANGE if winner==1 else GOLD))
		_modal_detail.text="BLUE  %d    :    %d  ORANGE\n%s  /  %s"%[objective.scores[0],objective.scores[1],"SCORE LIMIT REACHED" if maxi(objective.scores[0],objective.scores[1])>=int(rules.target) else "TIME EXPIRED",ROTATION.map_title(map_id).to_upper()]
	_apply_state()
	_rematch.grab_focus()

func _input(event:InputEvent)->void:
	if _tdm and phase=="active" and not paused:
		if (event is InputEventKey and (event.physical_keycode==KEY_TAB or event.keycode==KEY_TAB)) or event.is_action("pad_context"):
			_tdm.held=event.is_pressed()
			get_viewport().set_input_as_handled()
			return
	if phase=="setup" or event.is_echo():
		return
	if paused or phase=="result":
		Controller.consume_gameplay_button(event)
	var back:=event.is_action_pressed("ui_cancel") or ((paused or phase=="result") and event.is_action_pressed("pad_back"))
	if not back:
		return
	get_viewport().set_input_as_handled()
	if phase=="result":
		_show_setup()
	else:
		paused=not paused
		_apply_state()

func _unhandled_input(_event:InputEvent)->void:
	pass

func _leave_gallery()->void:
	Boot.map_open=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")

func _exit_tree()->void:
	Boot.map_open=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	super._exit_tree()

func _process(delta:float)->void:
	if player==null or _setup==null:
		return
	super._process(delta)
	_count_label.hide()
	_died_label.hide()
	_net_label.hide()
	_crosshair.visible=phase=="active" and not paused and not player.dying
	if not player.weapon.is_empty():
		_weapon_label.text=String(Weapons.spec(player.weapon).get("label",""))
	_action_hint.text="FIRE   /   RELOAD"
	if _tdm:
		_action_hint.hide()
	_refresh_ui()

func _refresh_ui()->void:
	if _score_blue==null:
		return
	if _tdm:
		_tdm.update_match(self)
	var show_hud:=phase!="setup"
	for label in [_score_blue,_score_orange,_clock_label,_objective_label,_objective_detail,_mode_label,_personal_label,_round_label,_callout_label]:
		label.visible=show_hud
	for row in _board:
		row.visible=show_hud
	if not show_hud or alive.is_empty():
		return
	_score_blue.text="BLUE  %02d"%objective.scores[0]
	_score_orange.text="%02d  ORANGE"%objective.scores[1]
	var whole:=ceili(time_left)
	_clock_label.text="%d:%02d"%[int(whole/60.0),whole%60]
	_objective_label.text=String(objective.status)
	_objective_detail.text=String(objective.detail)
	_personal_label.text="YOU  %d ELIMS  /  %d DEATHS"%[kills[0],deaths[0]]
	_round_label.text=("ROUND %02d   /   %s"%( [round_index, "ATTACK" if attack_team==0 else "DEFEND"])) if _is_round_mode() else "TARGET %d   /   4v4"%int(rules.get("target",50))
	_callout_label.visible=not paused and (phase in ["countdown","round_rest"] or (phase=="active" and not alive[0]))
	_callout_label.text=callout+"   %d"%maxi(1,ceili(countdown)) if phase in ["countdown","round_rest"] else ("SPECTATING NEXT ROUND" if _is_round_mode() else "RESPAWN IN %.1fs"%respawn_left[0])
	if _tdm and phase=="active" and not alive[0]:
		_callout_label.text=_tdm.last_event+"\n"+_callout_label.text
	for i in COUNT:
		var team_color:=BLUE if teams[i]==0 else ORANGE
		var label:=_board[i]
		label.text="%s   %d/%d%s"%[("YOU" if i==0 else ("ALLY %d"%i if i<4 else "RIVAL %d"%(i-3))),kills[i],deaths[i],"" if alive[i] else "  OUT"]
		label.add_theme_color_override("font_color",team_color if alive[i] else team_color.darkened(0.40))

func _text(value:String,size:int,ink:Color=Boot.TEXT)->Label:
	var label:=Label.new()
	label.text=value
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",ink)
	HUD_PREFS.contrast_label(label)
	return label

func _panel_skin()->StyleBoxFlat:
	var skin:=StyleBoxFlat.new()
	skin.bg_color=Color(0.07,0.10,0.15,0.91)
	skin.set_corner_radius_all(9)
	skin.set_content_margin_all(15)
	return skin

func _button(parent:VBoxContainer,value:String,action:Callable)->Button:
	var b:=Button.new()
	b.text=value
	b.custom_minimum_size.y=46
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _build_team_ui()->void:
	_game_layer=CanvasLayer.new()
	_game_layer.layer=7
	add_child(_game_layer)
	var root:=Control.new()
	_game_layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var top:=VBoxContainer.new()
	root.add_child(top)
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_left=-275
	top.offset_right=275
	top.offset_top=20
	top.add_theme_constant_override("separation",4)
	top.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var scores:=HBoxContainer.new()
	scores.mouse_filter=Control.MOUSE_FILTER_IGNORE
	top.add_child(scores)
	_score_blue=_text("BLUE  00",30,BLUE)
	_score_blue.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scores.add_child(_score_blue)
	_clock_label=_text("5:00",27,GOLD)
	_clock_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	scores.add_child(_clock_label)
	_score_orange=_text("00  ORANGE",30,ORANGE)
	_score_orange.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_score_orange.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scores.add_child(_score_orange)
	_round_label=_text("",15,GOLD)
	_round_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_round_label)
	_objective_label=_text("",22)
	_objective_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_objective_label)
	_objective_detail=_text("",15,BLUE)
	_objective_detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_objective_detail)
	var board:=PanelContainer.new()
	root.add_child(board)
	board.position=Vector2(24,22)
	board.mouse_filter=Control.MOUSE_FILTER_IGNORE
	board.add_theme_stylebox_override("panel",_panel_skin())
	var list:=VBoxContainer.new()
	board.add_child(list)
	_mode_label=_text(String(TITLES[mode_id]),18,GOLD)
	list.add_child(_mode_label)
	_personal_label=_text("",13)
	list.add_child(_personal_label)
	for i in COUNT:
		var row:=_text("",15,BLUE if teams[i]==0 else ORANGE)
		list.add_child(row)
		_board.append(row)
	_callout_label=_text("",34,GOLD)
	_callout_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_callout_label)
	_callout_label.set_anchors_preset(Control.PRESET_CENTER)
	_callout_label.offset_left=-350
	_callout_label.offset_right=350
	_callout_label.offset_top=-110
	_callout_label.offset_bottom=-65
	if mode_id=="team_deathmatch":
		top.hide()
		board.hide()
		_tdm=TDM_UI.new()
		root.add_child(_tdm)
		_tdm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var modal_layer:=CanvasLayer.new()
	modal_layer.layer=8
	add_child(modal_layer)
	_setup=SETUP.new()
	_setup.configure(mode_id)
	modal_layer.add_child(_setup)
	_setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup.start_requested.connect(_start_match)
	_setup.back_requested.connect(_leave_gallery)
	if _tdm:
		_tdm_scrim=ColorRect.new()
		_tdm_scrim.color=Color(0.026,0.038,0.057,0.68)
		_tdm_scrim.mouse_filter=Control.MOUSE_FILTER_IGNORE
		modal_layer.add_child(_tdm_scrim)
		_tdm_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_tdm_scrim.hide()
	_overlay=CenterContainer.new()
	modal_layer.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel:=PanelContainer.new()
	var skin:=_panel_skin()
	skin.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel",skin)
	_overlay.add_child(panel)
	var menu:=VBoxContainer.new()
	menu.custom_minimum_size.x=450
	menu.add_theme_constant_override("separation",14)
	panel.add_child(menu)
	_modal_heading=_text("",36,GOLD)
	_modal_heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(_modal_heading)
	_modal_detail=_text("",19)
	_modal_detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(_modal_detail)
	if _tdm:
		_tdm.make_result(menu)
	_resume=_button(menu,"RESUME",func():paused=false;_apply_state())
	var settings_button:=Settings.add_pause_button(_resume)
	_rematch=_button(menu,"PLAY AGAIN",func():_start_match(rules))
	_change_rules=_button(menu,"MATCH SETUP",_show_setup)
	var exit_button:=_button(menu,"BACK TO LOCAL GAMES",_leave_gallery)
	if _tdm:
		for b in [_resume,settings_button,_rematch,_change_rules,exit_button]:
			var primary:bool=b==_resume or b==_rematch
			var normal:=StyleBoxFlat.new()
			normal.bg_color=Color("F49A64") if primary else Color("293644")
			normal.set_corner_radius_all(6)
			var hover:=normal.duplicate() as StyleBoxFlat
			hover.bg_color=normal.bg_color.lightened(0.15)
			var focus:=StyleBoxFlat.new()
			focus.bg_color=Color(0,0,0,0)
			focus.border_color=GOLD
			focus.set_border_width_all(2)
			focus.set_corner_radius_all(6)
			b.add_theme_stylebox_override("normal",normal)
			b.add_theme_stylebox_override("hover",hover)
			b.add_theme_stylebox_override("pressed",hover)
			b.add_theme_stylebox_override("focus",focus)
			b.add_theme_color_override("font_color",Color("17202B") if primary else Boot.TEXT)
			b.add_theme_color_override("font_hover_color",Color("17202B") if primary else Boot.TEXT)
			b.add_theme_color_override("font_focus_color",Color("17202B") if primary else Boot.TEXT)
