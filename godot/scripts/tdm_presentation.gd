extends Control
## Local Team Deathmatch presentation. Never changes the simulation or rules.
const BLUE := Color("89D9FC")
const ORANGE := Color("FFAD74")
const GOLD := Color("FFDB96")
const INK := Color("F5F3EE")
const MUTED := Color("A8BACD")
const NAMES := ["YOU","DRIFT","EMBER","BLACKOUT","PACE","FIELD","BONE","PACE II"]
const MAX_FEED := 4
var top: PanelContainer
var stats: PanelContainer
var feed_panel: PanelContainer
var feed: RichTextLabel
var score_blue: Label
var score_orange: Label
var blue_bar: ProgressBar
var orange_bar: ProgressBar
var clock: Label
var status: Label
var caption: Label
var personal: Label
var personal_hint: Label
var board: PanelContainer
var board_rows: Array[Label] = []
var result_rows: Array[Label] = []
var result_body: VBoxContainer
var result_top: Label
var last_event := ""
var feed_events: Array[Dictionary] = []
var held := false

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top=_panel(self,Control.PRESET_CENTER_TOP,Vector4(-254,16,254,117))
	var v:=_stack(top,3)
	caption=_label("TEAM DEATHMATCH",13,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(caption)
	var score:=HBoxContainer.new()
	score.add_theme_constant_override("separation",18)
	v.add_child(score)
	var left:=_stack(score,2)
	left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	score_blue=_label("BLUE  00",28,BLUE)
	left.add_child(score_blue)
	blue_bar=_bar(BLUE)
	left.add_child(blue_bar)
	clock=_label("5:00",29,INK,HORIZONTAL_ALIGNMENT_CENTER)
	clock.custom_minimum_size.x=89
	score.add_child(clock)
	var right:=_stack(score,2)
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	score_orange=_label("00  ORANGE",28,ORANGE,HORIZONTAL_ALIGNMENT_RIGHT)
	right.add_child(score_orange)
	orange_bar=_bar(ORANGE)
	orange_bar.fill_mode=ProgressBar.FILL_END_TO_BEGIN
	right.add_child(orange_bar)
	status=_label("TIED",13,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(status)
	stats=_panel(self,Control.PRESET_TOP_LEFT,Vector4(24,24,244,104))
	var s:=_stack(stats,4)
	personal=_label("0 ELIMS   /   0 DEATHS",18,INK)
	s.add_child(personal)
	personal_hint=_label("HOLD TAB / VIEW / SCOREBOARD",11,MUTED)
	s.add_child(personal_hint)
	feed_panel=_panel(self,Control.PRESET_TOP_RIGHT,Vector4(-338,24,-24,124))
	feed=RichTextLabel.new()
	feed.bbcode_enabled=true
	feed.fit_content=true
	feed.scroll_active=false
	feed.mouse_filter=Control.MOUSE_FILTER_IGNORE
	feed.add_theme_font_size_override("normal_font_size",15)
	feed_panel.add_child(feed)
	board=_panel(self,Control.PRESET_CENTER,Vector4(-305,-156,305,172))
	var b:=_stack(board,5)
	b.add_child(_label("MATCH SCOREBOARD",22,GOLD,HORIZONTAL_ALIGNMENT_CENTER))
	_build_rows(b,board_rows)
	board.hide()
	resized.connect(_fit)
	_fit()

func _fit()->void:
	var low:=size.x<1120.0
	stats.offset_top=133 if low else 24
	stats.offset_bottom=213 if low else 104
	feed_panel.offset_top=133 if low else 24
	feed_panel.offset_bottom=233 if low else 124

func _skin(color:Color,rad:int=8,margin:int=12)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=color
	box.set_corner_radius_all(rad)
	box.set_content_margin_all(margin)
	return box

func _panel(parent:Control,preset:int,offsets:Vector4)->PanelContainer:
	var panel:=PanelContainer.new()
	parent.add_child(panel)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(preset)
	panel.offset_left=offsets.x
	panel.offset_top=offsets.y
	panel.offset_right=offsets.z
	panel.offset_bottom=offsets.w
	panel.add_theme_stylebox_override("panel",_skin(Color(0.045,0.07,0.10,0.90)))
	return panel

func _stack(parent:Node,gap:int)->VBoxContainer:
	var v:=VBoxContainer.new()
	v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation",gap)
	parent.add_child(v)
	return v

func _label(value:String,font_size:int,ink:Color,align:int=HORIZONTAL_ALIGNMENT_LEFT)->Label:
	var l:=Label.new()
	l.text=value
	l.horizontal_alignment=align
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size",font_size)
	l.add_theme_color_override("font_color",ink)
	return l

func _bar(ink:Color)->ProgressBar:
	var p:=ProgressBar.new()
	p.show_percentage=false
	p.custom_minimum_size=Vector2(130,5)
	p.mouse_filter=Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("background",_skin(Color(0.23,0.29,0.34),3,0))
	p.add_theme_stylebox_override("fill",_skin(ink,3,0))
	return p

func _build_rows(parent:VBoxContainer,rows:Array[Label])->void:
	for t in 2:
		var heading:=_label("BLUE TEAM" if t==0 else "ORANGE TEAM",15,BLUE if t==0 else ORANGE)
		parent.add_child(heading)
		for i in 4:
			var h:=HBoxContainer.new()
			h.mouse_filter=Control.MOUSE_FILTER_IGNORE
			parent.add_child(h)
			var name_label:=_label("",16,INK)
			name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			h.add_child(name_label)
			var value:=_label("",16,INK,HORIZONTAL_ALIGNMENT_RIGHT)
			value.custom_minimum_size.x=146
			h.add_child(value)
			rows.append(name_label)
			rows.append(value)

func make_result(parent:VBoxContainer)->void:
	result_body=_stack(parent,4)
	result_top=_label("",16,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	result_body.add_child(result_top)
	_build_rows(result_body,result_rows)
	result_body.hide()

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		held=false

func reset()->void:
	feed_events.clear()
	last_event=""
	held=false
	board.hide()

func on_elimination(killer:int,victim:int)->void:
	var killer_name:String=NAMES[killer] if killer>=0 else "FALL"
	var entry:Dictionary={"text":"[color=#89d9fc]%s[/color]  >  [color=#ffad74]%s[/color]"%[killer_name,NAMES[victim]],"left":5.0}
	entry.text="[color=#%s]%s[/color]  >  [color=#%s]%s[/color]"%[BLUE.to_html(false) if killer>=0 and killer<4 else (ORANGE.to_html(false) if killer>=4 else MUTED.to_html(false)),killer_name,BLUE.to_html(false) if victim<4 else ORANGE.to_html(false),NAMES[victim]]
	feed_events.push_front(entry)
	if feed_events.size()>MAX_FEED:
		feed_events.pop_back()
	if victim==0:
		last_event="ELIMINATED BY "+killer_name if killer>=0 else "OUT OF BOUNDS"

func age(delta:float)->void:
	for e in feed_events:
		e.left-=delta
	while not feed_events.is_empty() and float(feed_events.back().left)<=0.0:
		feed_events.pop_back()

func _ordered(team:int,kills:Array[int],deaths:Array[int])->Array[int]:
	var indices:Array[int]=[]
	for i in range(team*4,team*4+4):
		indices.append(i)
	indices.sort_custom(func(a,b):return kills[a]>kills[b] or (kills[a]==kills[b] and (deaths[a]<deaths[b] or (deaths[a]==deaths[b] and a<b))))
	return indices

func _fill_rows(rows:Array[Label],kills:Array[int],deaths:Array[int],alive:Array[bool],final:bool)->void:
	var at:=0
	for team in 2:
		for i in _ordered(team,kills,deaths):
			rows[at].text=NAMES[i]+("  /  YOU" if i==0 and NAMES[i]!="YOU" else "")+("  /  OUT" if not final and not alive[i] else "")
			rows[at].add_theme_color_override("font_color",GOLD if i==0 else (INK if final or alive[i] else MUTED))
			rows[at+1].text="%02d E   /   %02d D"%[kills[i],deaths[i]]
			at+=2

func update_match(m:Node)->void:
	var active:bool=m.phase=="active" and not m.paused
	var live:bool=m.phase in ["countdown","active"] and not m.paused and not m.alive.is_empty()
	visible=live
	result_body.visible=m.phase=="result" and not m.paused
	if m.alive.is_empty():
		return
	if not active:
		held=false
	board.visible=active and held
	var scores:Array=m.objective.scores
	var target:int=int(m.rules.get("target",50))
	score_blue.text="BLUE  %02d"%scores[0]
	score_orange.text="%02d  ORANGE"%scores[1]
	blue_bar.max_value=target
	orange_bar.max_value=target
	blue_bar.value=scores[0]
	orange_bar.value=scores[1]
	var seconds:=ceili(m.time_left)
	clock.text="%d:%02d"%[int(seconds/60.0),seconds%60]
	var lead:int=int(scores[0])-int(scores[1])
	status.text=("TIED" if lead==0 else ("BLUE LEADS +%d"%lead if lead>0 else "ORANGE LEADS +%d"%-lead))+"   /   FIRST TO %d"%target
	status.add_theme_color_override("font_color",GOLD if lead==0 else (BLUE if lead>0 else ORANGE))
	caption.text="TEAM DEATHMATCH   /   "+m.ROTATION.map_title(m.map_id).to_upper()
	personal.text="%d ELIMS  /  %d DEATHS"%[m.kills[0],m.deaths[0]]
	var entries:PackedStringArray=[]
	for e in feed_events:
		entries.append(e.text)
	var updated:="\n".join(entries)
	if feed.text!=updated:
		feed.text=updated
	feed_panel.visible=active and not entries.is_empty() and not board.visible
	feed_panel.offset_bottom=feed_panel.offset_top+28+entries.size()*21
	stats.visible=not board.visible
	if board.visible:
		_fill_rows(board_rows,m.kills,m.deaths,m.alive,false)
	if result_body.visible:
		_fill_rows(result_rows,m.kills,m.deaths,m.alive,true)
		var best:=0
		for i in range(1,8):
			if m.kills[i]>m.kills[best] or (m.kills[i]==m.kills[best] and m.deaths[i]<m.deaths[best]):
				best=i
		var ties: Array[String]=[]
		for i in 8:
			if m.kills[i]==m.kills[best] and m.deaths[i]==m.deaths[best]:
				ties.append(NAMES[i])
		result_top.text="TOP SCORE  %s  /  %d E / %d D"%[" / ".join(ties) if ties.size()<=3 else "TIED",m.kills[best],m.deaths[best]]

