extends Node3D
## Presentation-only game VFX. Events already resolved by game logic are
## displayed after the animated mesh and view camera have updated.
## The travelling streak is a cosmetic animation, never a gameplay projectile. It is drawn by
## the shared effect pool, in the look of the gun that fired (see TRACERS in combat_fx.gd).
const FLASH:=preload("res://scripts/muzzle_flash.gd")
const FX:=preload("res://scripts/combat_fx.gd")
var provider:Callable
var flash:Node3D
var pending:Array[Dictionary]=[]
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
	# Build the shared effects now rather than on the first shot.
	FX.Pool.of(self)

func enqueue(ends:Array,size:float,token:String,traces:bool=true)->void:
	if ends.is_empty():
		return
	pending.append({"ends":ends.duplicate(),"size":size,"token":token,"traces":traces})
	if pending.size()>8:
		pending.pop_front()

func clear()->void:
	pending.clear()
	if is_instance_valid(flash):
		flash.hide()
		flash._left=0.0
	flash_token=""
	flash_view=""

func _process(_delta:float)->void:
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
			FX.muzzle_smoke(self,start,sample.direction,event.token,bool(sample.get("aiming",false)),float(event.size)/0.16)
		if event.traces:
			for finish in event.ends:
				if finish is Vector3:
					FX.tracer(self,start,finish,event.token,0.0 if sample.shown else 0.85)
	pending.clear()
