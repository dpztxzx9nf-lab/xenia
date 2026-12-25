extends Node3D
## Local, non-combat movement competition on the rooftop. All eight entrants
## share the same hold target, protection period and reusable traversal cooldown.
const MAP := preload("res://scripts/crown_map.gd")
const BOT := preload("res://scripts/crown_bot.gd")
const PLAYER := preload("res://scripts/pillars_player.gd")
const GEAR := preload("res://scripts/pillar_gear.gd")
const CAMERA := preload("res://scripts/orbit_camera.gd")
const HUD := preload("res://scripts/hud_preferences.gd")
const FLOOR := Boot.PLANET_RADIUS
const TARGET := 45.0
const LIMIT := 180.0
const TAG_RADIUS := 1.24
const PROTECTION := 1.75
const GRAPPLE_CD := 8.0
const GOLD := Color("FFD27A")
const AQUA := Color("87E8E4")

var runner: CharacterBody3D
var bots: Array[BOT] = []
var actors: Array[CharacterBody3D] = []
var map: MAP
var gear: GEAR
var spawns: Array[Vector3] = []
var points: Array[Vector3] = []
var edges: Array[Vector2i] = []
var anchors: Array[Vector3] = []
var scores: Array[float] = []
var cooldowns: Array[float] = []
var holder := -1
var phase := "waiting"
var paused := false
var remaining := LIMIT
var protection := 0.0
var countdown := 3.0
var thinking := 0.0
var notice_left := 0.0
var notice := ""
var winner := -1
var difficulty := 1
var _use := false
var _crown: Node3D
var _marker: Label3D
var _clock: Label
var _leader: Label
var _personal: Label
var _notice: Label
var _grapple: Label
var _hint: Label
var _rank: Array[Label] = []
var _meter: ProgressBar
var _modal: CenterContainer
var _heading: Label
var _description: Label
var _difficulty: OptionButton
var _difficulty_row: HBoxContainer
var _start: Button
var _resume: Button
var _reticle: Label
var _chime:AudioStreamPlayer

func _ready() -> void:
	Net.leave()
	Boot.map_open = true
	map = MAP.new()
	add_child(map)
	spawns = MAP.spawn_points()
	points = MAP.route_points()
	edges = MAP.route_edges()
	anchors = MAP.grapple_points()
	assert(spawns.size()==8)
	gear = GEAR.new()
	add_child(gear)
	runner = CharacterBody3D.new()
	runner.name = "Runner"
	runner.set_script(PLAYER)
	runner.flat_ground = true
	runner.practice_movement_only = true
	runner.manual_respawn = true
	runner.safe_margin = 0.012
	runner.collision_layer = 2
	runner.collision_mask = 1
	runner.position = spawns[0]
	runner.spawn_point = spawns[0]
	runner.gear = gear
	add_child(runner)
	actors.append(runner)
	var rig := Node3D.new()
	rig.set_script(CAMERA)
	rig.target = runner
	rig.pitch = -0.12
	var camera := Camera3D.new()
	camera.current=true
	camera.name="Camera3D"
	rig.add_child(camera)
	runner.camera_rig=rig
	add_child(rig)
	for i in range(1,8):
		var rival := BOT.new()
		rival.name="CrownRival%02d"%i
		rival.index=i
		rival.skin_id=["june","imani","rhea","mina","tomas","rowan","felix"][i-1]
		rival.skin_female=i<=4
		rival.route_points=points
		rival.route_edges=edges
		rival.position=spawns[i]
		add_child(rival)
		bots.append(rival)
		actors.append(rival)
	_build_crown()
	_build_chime()
	_build_hud()
	_reset()
	_set_phase("waiting")


func _build_chime() -> void:
	var sample:=AudioStreamWAV.new()
	sample.format=AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate=22050
	var data:=PackedByteArray()
	var count:=roundi(sample.mix_rate*0.18)
	data.resize(count*2)
	for i in count:
		var t:=float(i)/sample.mix_rate
		var envelope:=minf(t/0.012,1.0)*pow(maxf(0.0,1.0-t/0.18),1.7)
		var wave:=(sin(TAU*660.0*t)*0.52+sin(TAU*990.0*t)*0.30)*envelope
		data.encode_s16(i*2,roundi(wave*7300.0))
	sample.data=data
	_chime=AudioStreamPlayer.new()
	_chime.stream=sample
	_chime.volume_db=-11.0
	if AudioServer.get_bus_index("SFX")>=0:
		_chime.bus="SFX"
	add_child(_chime)

func _build_crown() -> void:
	_crown=Node3D.new()
	_crown.name="GoldenCrown"
	add_child(_crown)
	var gold := Boot.unshaded(GOLD)
	var dark := Boot.matte(Color("A87532"))
	var circ := TorusMesh.new()
	circ.inner_radius=0.235
	circ.outer_radius=0.36
	circ.rings=16
	circ.ring_segments=6
	var rim := MeshInstance3D.new()
	rim.mesh=circ
	rim.material_override=gold
	_crown.add_child(rim)
	for k in 5:
		var angle:=TAU*float(k)/5.0
		var spike := CylinderMesh.new()
		spike.top_radius=0.0
		spike.bottom_radius=0.10
		spike.height=0.35
		spike.radial_segments=4
		var tip:=MeshInstance3D.new()
		tip.mesh=spike
		tip.position=Vector3(sin(angle)*0.28,0.19,cos(angle)*0.28)
		tip.material_override=gold
		_crown.add_child(tip)
	var base:=CylinderMesh.new()
	base.top_radius=0.36
	base.bottom_radius=0.32
	base.height=0.10
	base.radial_segments=20
	var band:=MeshInstance3D.new()
	band.mesh=base
	band.position.y=-0.02
	band.material_override=dark
	_crown.add_child(band)
	_marker=Label3D.new()
	_marker.text="CROWN"
	_marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	_marker.no_depth_test=true
	_marker.font_size=44
	_marker.outline_size=5
	_marker.pixel_size=0.009
	_marker.modulate=GOLD
	_marker.position=Vector3.UP*0.64
	_crown.add_child(_marker)

func _reset() -> void:
	for actor in actors:
		gear.cancel_traversal(actor)
		actor.set_meta("pillar_traverse_until",0)
	scores.clear()
	cooldowns.clear()
	for i in 8:
		scores.append(0.0)
		cooldowns.append(0.0)
	remaining=LIMIT
	protection=0.0
	holder=-1
	countdown=3.0
	thinking=0.0
	winner=-1
	notice=""
	notice_left=0
	_use=false
	paused=false
	runner.spawn_point=spawns[0]
	runner.respawn()
	runner.owned_weapons.clear()
	runner.equip_weapon("")
	runner.camera_rig.yaw=0.0
	runner.camera_rig.pitch=-0.12
	for i in bots.size():
		bots[i].reset_for_round(spawns[i+1],difficulty)
		bots[i].goal=MAP.crown_position()
		bots[i].evading=false
	_update_crown()

func _begin() -> void:
	difficulty=_difficulty.selected
	_reset()
	_set_phase("countdown")

func _set_phase(value: String) -> void:
	if value == "result" and phase == "active" and winner == 0 and difficulty == 1 and scores[0] >= TARGET:
		FriendsRecords.record(FriendsRecords.board("crown_chase"), roundi((LIMIT - remaining) * 1000.0))
	phase=value
	var active:=phase=="active" and not paused
	var modal:=paused or phase in ["waiting","result"]
	runner.match_controls_locked=not active
	gear.set_physics_process(active)
	if active:
		gear.refresh_motion_locks()
	for bot in bots:
		bot.enabled=active
		bot.set_physics_process(not paused and phase!="result")
	Boot.map_open=modal
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if modal else Boot.gameplay_mouse_mode()
	_modal.visible=modal
	_start.visible=not paused
	_resume.visible=paused
	_difficulty_row.visible=not paused
	_reticle.visible=active
	if paused:
		_heading.text="PAUSED"
		_description.text="The chase is on hold."
		_resume.grab_focus()
	elif phase=="waiting":
		_heading.text="CROWN CHASE"
		_description.text="Grab the crown, then outrun seven rivals.\nTag the carrier to steal it. First to 45 cumulative seconds wins, or lead when time expires.\nAll runners have a rechargeable grappler. No weapons."
		_start.text="START MATCH"
		_start.grab_focus()
	elif phase=="result":
		_heading.text="CROWN CHAMPION" if winner==0 else ("MATCH DRAW" if winner<0 else "RIVAL %d WINS"%winner)
		_description.text="You held the crown for %.1fs / %.0fs.\nPlay again for another chase."%[scores[0],TARGET]
		_start.text="PLAY AGAIN"
		_start.grab_focus()
	_refresh_hud()

func _touching(a: CharacterBody3D, b: Vector3, other: CharacterBody3D=null) -> bool:
	var delta:=a.global_position-b
	if absf(delta.y)>1.4 or Vector2(delta.x,delta.z).length()>TAG_RADIUS:
		return false
	var exclude:Array[RID]=[a.get_rid()]
	if other!=null:
		exclude.append(other.get_rid())
	var q:=PhysicsRayQueryParameters3D.create(a.global_position+Vector3.UP*0.82,b+Vector3.UP*0.82,1,exclude)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _find_tagger() -> int:
	if protection>0.0:
		return -1
	var origin:=MAP.crown_position() if holder<0 else actors[holder].global_position
	var nearest:=INF
	var chosen:=-1
	for i in actors.size():
		if i==holder or not _touching(actors[i],origin,null if holder<0 else actors[holder]):
			continue
		var d:=actors[i].global_position.distance_squared_to(origin)
		if d<nearest:
			nearest=d
			chosen=i
	return chosen

func _claim(index:int) -> void:
	if index<0 or index>=actors.size() or index==holder:
		return
	var old:=holder
	holder=index
	protection=PROTECTION
	notice_left=1.55
	notice="YOU HAVE THE CROWN!" if index==0 else ("CROWN STOLEN" if old==0 else "RIVAL %d HAS THE CROWN"%index)
	thinking=0.0
	if index==0 or old==0:
		_chime.pitch_scale=1.0 if index==0 else 0.74
		_chime.play()
	_update_crown()

func _update_crown() -> void:
	var at:=MAP.crown_position() if holder<0 else actors[holder].global_position
	var offset:=1.02 if holder<0 else 2.35
	_crown.position=at+Vector3.UP*(offset+0.065*sin(Time.get_ticks_msec()*0.004))
	_crown.rotation.y=fmod(Time.get_ticks_msec()*0.0016,TAU)
	_marker.text="TAKE THE CROWN" if holder<0 else ("YOU" if holder==0 else "RIVAL %d"%holder)
	_marker.visible=holder!=0
	_crown.visible=holder!=0 or not Boot.camera_first_person

func _escape_goal(index:int) -> Vector3:
	var at:=actors[index].global_position
	var best:=at
	var best_score:=-INF
	for point in points:
		var distance:=point.distance_to(at)
		if distance<4.0:
			continue
		var pressure:=INF
		for i in actors.size():
			if i!=index:
				pressure=minf(pressure,actors[i].global_position.distance_to(point))
		var rank:=pressure-distance*0.25+randf_range(0.0,1.1)
		if rank>best_score:
			best_score=rank
			best=point
	return best

func _think() -> void:
	var chase:=MAP.crown_position() if holder<0 else actors[holder].global_position
	for j in bots.size():
		var bot:=bots[j]
		var i:=j+1
		bot.evading=i==holder
		bot.goal=_escape_goal(i) if bot.evading else chase
		if cooldowns[i]<=0.0 and holder>=0 and randf()<0.15 and bot.is_on_floor() and bot.position.distance_to(bot.goal)>9.5:
			_try_grapple(i,bot.goal)

func _try_grapple(i:int, aim:Vector3) -> bool:
	if cooldowns[i]>0.0 or phase!="active" or paused:
		return false
	if gear.use_item("grapple",actors[i],aim,actors,anchors):
		cooldowns[i]=GRAPPLE_CD
		return true
	return false

func _aim() -> Vector3:
	var camera:=get_viewport().get_camera_3d()
	if camera==null:
		return runner.position+runner.cam_forward*24.0
	var center:=get_viewport().get_visible_rect().size*0.5
	var from:=camera.project_ray_origin(center)
	var end:=from+camera.project_ray_normal(center)*35.0
	var ray:=PhysicsRayQueryParameters3D.create(from,end,1,[runner.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).get("position",end)

func _fall(i:int) -> void:
	if holder==i:
		holder=-1
		protection=0.0
		notice="CROWN RESET"
		notice_left=1.4
	gear.cancel_traversal(actors[i])
	if i==0:
		runner.respawn()
	else:
		bots[i-1].reset_for_round(spawns[i],difficulty)
		bots[i-1].enabled=true
	cooldowns[i]=maxf(2.5,cooldowns[i])
	thinking=0.0

func _physics_process(delta:float) -> void:
	if phase=="countdown" and not paused:
		countdown=maxf(0,countdown-delta)
		if countdown<=0.0:
			notice="GO!"
			notice_left=0.8
			_set_phase("active")
	elif phase=="active" and not paused:
		remaining=maxf(0.0,remaining-delta)
		protection=maxf(0.0,protection-delta)
		notice_left=maxf(0.0,notice_left-delta)
		for i in actors.size():
			cooldowns[i]=maxf(0.0,cooldowns[i]-delta)
			if actors[i].global_position.y<FLOOR-4.6 or absf(actors[i].position.x)>25.0 or absf(actors[i].position.z)>25.0:
				_fall(i)
		if holder>=0:
			scores[holder]=minf(TARGET,scores[holder]+delta)
			if scores[holder]>=TARGET:
				winner=holder
				_set_phase("result")
				return
		if remaining<=0:
			_finish_timeout()
			return
		var tag:=_find_tagger()
		if tag>=0:
			_claim(tag)
		thinking-=delta
		if thinking<=0:
			thinking=0.65
			_think()
		if _use:
			_use=false
			if _try_grapple(0,_aim()):
				notice="GRAPPLE!"
				notice_left=0.7
			elif cooldowns[0]<=0:
				notice="LOOK TOWARD A ROOFTOP ANCHOR"
				notice_left=1.2
	_update_crown()
	_refresh_hud()

func _finish_timeout() -> void:
	var best:=-1.0
	winner=-1
	for i in scores.size():
		if scores[i]>best+0.001:
			best=scores[i]
			winner=i
		elif absf(scores[i]-best)<0.001:
			winner=-1
	_set_phase("result")

func _input(event:InputEvent) -> void:
	if event.is_echo():
		return
	if is_instance_valid(_modal) and _modal.visible:
		Controller.consume_gameplay_button(event)
	if event.is_action_pressed("ui_cancel") or (event.is_action_pressed("pad_back") and _modal.visible):
		get_viewport().set_input_as_handled()
		if phase in ["waiting","result"]:
			_leave()
		else:
			paused=not paused
			_set_phase(phase)
	elif phase=="active" and not paused and event.is_action_pressed("interact"):
		_use=true
		get_viewport().set_input_as_handled()

func _leave() -> void:
	Boot.map_open=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")

func _exit_tree() -> void:
	Boot.map_open=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _label(text:String, size:int, ink:Color=Boot.TEXT)->Label:
	var label:=Label.new()
	label.text=text
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",ink)
	HUD.contrast_label(label)
	return label

func _panel_style()->StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.07,0.10,0.15,0.91)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(13)
	return style

func _button(parent:VBoxContainer,text:String,action:Callable)->Button:
	var b:=Button.new()
	b.text=text
	b.custom_minimum_size.y=46
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _build_hud() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=6
	add_child(layer)
	var root:=Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var standings:=PanelContainer.new()
	root.add_child(standings)
	standings.position=Vector2(26,24)
	standings.custom_minimum_size.x=190
	standings.mouse_filter=Control.MOUSE_FILTER_IGNORE
	standings.add_theme_stylebox_override("panel",_panel_style())
	var stack:=VBoxContainer.new()
	standings.add_child(stack)
	stack.add_child(_label("CROWN CHASE",22,GOLD))
	stack.add_child(_label("HOLD TIME / 45s",12,AQUA))
	for i in actors.size():
		var row:=_label("",17)
		stack.add_child(row)
		_rank.append(row)
	var status:=VBoxContainer.new()
	root.add_child(status)
	status.set_anchors_preset(Control.PRESET_CENTER_TOP)
	status.offset_left=-240
	status.offset_right=240
	status.offset_top=20
	_clock=_label("",30,GOLD)
	_clock.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	status.add_child(_clock)
	_leader=_label("",20)
	_leader.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	status.add_child(_leader)
	_notice=_label("",25,AQUA)
	_notice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	status.add_child(_notice)
	var lower:=PanelContainer.new()
	root.add_child(lower)
	lower.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	lower.offset_left=-230
	lower.offset_right=230
	lower.offset_top=-143
	lower.offset_bottom=-20
	lower.add_theme_stylebox_override("panel",_panel_style())
	lower.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var lower_stack:=VBoxContainer.new()
	lower.add_child(lower_stack)
	_personal=_label("",20,GOLD)
	_personal.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	lower_stack.add_child(_personal)
	_meter=ProgressBar.new()
	_meter.max_value=TARGET
	_meter.show_percentage=false
	_meter.custom_minimum_size.y=8
	_meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var fill:=StyleBoxFlat.new()
	fill.bg_color=GOLD
	fill.set_corner_radius_all(3)
	_meter.add_theme_stylebox_override("fill",fill)
	lower_stack.add_child(_meter)
	_grapple=_label("",16,AQUA)
	_grapple.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	lower_stack.add_child(_grapple)
	_hint=_label("TAG BY TOUCH  /  ESC MENU",12)
	_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	lower_stack.add_child(_hint)
	_reticle=_label("+",24)
	root.add_child(_reticle)
	_reticle.set_anchors_preset(Control.PRESET_CENTER)
	_reticle.offset_left=-10
	_reticle.offset_right=10
	_reticle.offset_top=-16
	_reticle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var overlay:=CanvasLayer.new()
	overlay.layer=7
	add_child(overlay)
	_modal=CenterContainer.new()
	overlay.add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box:=PanelContainer.new()
	var box_skin:=_panel_style()
	box_skin.set_content_margin_all(28)
	box.add_theme_stylebox_override("panel",box_skin)
	_modal.add_child(box)
	var menu:=VBoxContainer.new()
	menu.custom_minimum_size.x=520
	menu.add_theme_constant_override("separation",12)
	box.add_child(menu)
	_heading=_label("CROWN CHASE",33,GOLD)
	_heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(_heading)
	_description=_label("",18)
	_description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_description.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(_description)
	_difficulty_row=HBoxContainer.new()
	menu.add_child(_difficulty_row)
	var title:=_label("BOT DIFFICULTY",17)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_difficulty_row.add_child(title)
	_difficulty=OptionButton.new()
	for name in ["Easy","Normal","Hard","Expert"]:
		_difficulty.add_item(name)
	_difficulty.select(1)
	_difficulty_row.add_child(_difficulty)
	_start=_button(menu,"START MATCH",_begin)
	_resume=_button(menu,"RESUME",func():paused=false;_set_phase(phase))
	Settings.add_pause_button(_resume)
	_button(menu,"BACK TO LOCAL GAMES",_leave)

func _refresh_hud() -> void:
	if not is_instance_valid(_clock):
		return
	var t:=ceili(remaining)
	_clock.text="%d:%02d"%[int(t/60.0),t%60]
	var info:="TAKE THE CROWN" if holder<0 else ("YOU ARE THE CARRIER" if holder==0 else "CHASE RIVAL %d"%holder)
	if holder!=0:
		var at:=MAP.crown_position() if holder<0 else actors[holder].global_position
		info+="  /  %dm"%roundi(runner.global_position.distance_to(at))
	_leader.text=info
	_notice.text=str(maxi(1,ceili(countdown))) if phase=="countdown" else (notice if notice_left>0 and phase=="active" else "")
	_personal.text="YOUR HOLD TIME    %.1f / %.0fs"%[scores[0],TARGET]
	_meter.value=scores[0]
	var bind:=Settings.pad_binding_label("interact",Settings.values) if not Input.get_connected_joypads().is_empty() else Settings.binding_label("interact",Settings.values)
	_grapple.text="GRAPPLER  /  READY  [%s]"%bind.to_upper() if cooldowns[0]<=0.0 else "GRAPPLER  /  %.1fs"%cooldowns[0]
	var order:Array[int]=[0,1,2,3,4,5,6,7]
	order.sort_custom(func(a,b):return scores[a]>scores[b] if absf(scores[a]-scores[b])>0.001 else a<b)
	for row in order.size():
		var i:=order[row]
		_rank[row].text="%s%s  %4.1fs"%["YOU" if i==0 else "RIVAL %d"%i,"  *" if i==holder else "",scores[i]]
		_rank[row].add_theme_color_override("font_color",GOLD if i==holder else (AQUA if i==0 else Boot.TEXT))
