extends Node3D
## Presentation-only game VFX. Events already resolved by game logic are
## displayed after the animated mesh and view camera have updated.
## The travelling streak is a cosmetic animation, never a gameplay projectile.
const FLASH:=preload("res://scripts/muzzle_flash.gd")
const MAX_STREAKS:=32
const STREAK_TIME:=0.070
const STREAK_LENGTH:=1.65
var provider:Callable
var flash:Node3D
var pending:Array[Dictionary]=[]
var streaks:Array[Dictionary]=[]
var pool:Array[MeshInstance3D]=[]
var flash_token:=""
var flash_view:=""
var last_origin:=Vector3.INF
var last_emission_token:=""
var emissions:=0

static func model_anchor(model:Node3D,token:String,view:String="body",shown:bool=true)->Dictionary:
	if not is_instance_valid(model) or not model.has_meta("muzzle_local"):
		return {}
	var point:Vector3=model.get_meta("muzzle_local")
	return {"position":model.global_transform*point,
		"direction":model.global_transform.basis.x.normalized(),
		"token":token,"view":view,"shown":shown and model.is_visible_in_tree()}

func _ready()->void:
	process_priority=120
	flash=FLASH.new()
	flash.process_priority=119
	add_child(flash)

func enqueue(ends:Array,size:float,token:String,traces:bool=true)->void:
	if ends.is_empty():
		return
	pending.append({"ends":ends.duplicate(),"size":size,"token":token,"traces":traces})
	if pending.size()>8:
		pending.pop_front()

func clear()->void:
	pending.clear()
	streaks.clear()
	for piece in pool:
		piece.hide()
	if is_instance_valid(flash):
		flash.hide()
		flash._left=0.0
	flash_token=""
	flash_view=""

func _piece()->MeshInstance3D:
	for piece in pool:
		if not piece.visible:
			return piece
	if pool.size()>=MAX_STREAKS:
		return null
	var piece:=MeshInstance3D.new()
	var shape:=CylinderMesh.new()
	shape.top_radius=0.004
	shape.bottom_radius=0.007
	shape.radial_segments=6
	piece.mesh=shape
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color("FFE1A1")
	piece.material_override=mat
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	piece.top_level=true
	piece.hide()
	pool.append(piece)
	return piece

func _start_streak(start:Vector3,finish:Vector3,pellet:bool,concealed:bool)->void:
	var offset:=finish-start
	var distance:=minf(offset.length(),18.0)
	if distance<0.18:
		return
	var piece:=_piece()
	if piece==null:
		return
	piece.show()
	var base_length:=0.80 if pellet else STREAK_LENGTH
	var duration:=STREAK_TIME
	var entry:Dictionary={"mesh":piece,"origin":start,"axis":offset.normalized(),"distance":distance,"age":0.0,"length":minf(base_length,distance),"duration":duration,"concealed":concealed}
	streaks.append(entry)
	_draw_streak(entry)

func _draw_streak(entry:Dictionary)->void:
	var piece:MeshInstance3D=entry.mesh
	var span:float=entry.distance
	var t:=clampf(float(entry.age)/float(entry.duration),0.0,1.0)
	var length:float=entry.length
	var tail:=maxf(0.0,lerpf(0.0,span-length,t))
	if entry.concealed:
		tail=maxf(tail,minf(0.85,span-length))
	var head:=minf(span,tail+length)
	var axis:Vector3=entry.axis
	var side:=axis.cross(Vector3.UP)
	if side.length_squared()<0.001:
		side=axis.cross(Vector3.RIGHT)
	side=side.normalized()
	(piece.mesh as CylinderMesh).height=maxf(0.001,head-tail)
	piece.global_transform=Transform3D(Basis(side,axis,side.cross(axis)),entry.origin+axis*((head+tail)*0.5))
	var mat:=piece.material_override as StandardMaterial3D
	mat.albedo_color=Color(1.0,0.88,0.63,0.90*(1.0-smoothstep(0.30,1.0,t)))

func _process(delta:float)->void:
	if not provider.is_valid():
		clear()
		return
	var sample:Dictionary=provider.call()
	if flash.visible:
		if sample.is_empty() or sample.token!=flash_token or sample.view!=flash_view or not sample.shown or bool(Settings.get_value("reduced_flashes")):
			flash.hide()
			flash._left=0.0
		else:
			flash.reanchor(sample.position,sample.direction)
	for i in range(streaks.size()-1,-1,-1):
		var entry:=streaks[i]
		entry.age+=delta
		if entry.age>=entry.duration:
			entry.mesh.hide()
			streaks.remove_at(i)
		else:
			_draw_streak(entry)
	for event in pending:
		if sample.is_empty() or sample.token!=event.token:
			continue
		var start:Vector3=sample.position
		last_origin=start
		last_emission_token=sample.token
		emissions+=1
		if sample.shown and float(event.size)>0.0:
			flash_token=sample.token
			flash_view=sample.view
			flash.burst(start,sample.direction,clampf(float(event.size)*0.74,0.04,0.23))
		if event.traces:
			var pellet:bool=event.ends.size()>1
			for finish in event.ends:
				if finish is Vector3:
					_start_streak(start,finish,pellet,not sample.shown)
	pending.clear()
