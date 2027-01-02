extends Node3D
## Presentation-only game VFX. Events already resolved by game logic are
## displayed after the animated mesh and view camera have updated.
## The travelling streak is a cosmetic animation, never a gameplay projectile. It is drawn by
## the shared effect pool, in the look of the gun that fired (see TRACERS in combat_fx.gd).
## The player's own bullets that are still in the air are drawn by ballistics/flying_rounds.gd.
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
## The local player, who keeps the empty cases of everyone in sight. See throw_case().
static var brass:Node3D
const BRASS_REACH:=22.0 # Metres from the camera. No case can be made out further away.
## Off for the local player, whose cases follow the gun in view and the pump in hand.
var sheds:=true
var _cases:Array[Dictionary]=[] # Shots whose action has not opened yet.
# Smoke goes on curling from the barrel for a moment once the firing stops.
const WARM_SHOT:=0.28
const WARM_FADE:=0.72 # Seconds from as warm as it gets to cold.
const WISP_AFTER:=0.09
const WISP_EVERY:=0.070
const WISP_REACH:=26.0
var warmth:=0.0
var wisps:=0
var _since_shot:=99.0
var _wisp_in:=0.0
var _muzzle_was:=Vector3.INF

static func model_anchor(model:Node3D,token:String,view:String="body",shown:bool=true)->Dictionary:
	if not is_instance_valid(model) or not model.has_meta("muzzle_local"):
		return {}
	var point:Vector3=model.get_meta("muzzle_local")
	return {"model":model,"position":model.global_transform*point,
		"direction":model.global_transform.basis.x.normalized(),
		"token":token,"view":view,"shown":shown and model.is_visible_in_tree()}

func _ready()->void:
	process_priority=120
	flash=FLASH.new()
	flash.process_priority=119
	add_child(flash)
	# Build the shared effects now rather than on the first shot.
	FX.Pool.of(self)
	# Warm the surface impact streams so the first wall hit does not hitch.
	for kind: String in ["metal", "wood", "concrete", "flesh", "dirt"]:
		FX.Surface.impact_clip(kind)

func enqueue(ends:Array,size:float,token:String,traces:bool=true)->void:
	if ends.is_empty() and size<=0.0:
		return
	pending.append({"ends":ends.duplicate(),"size":size,"token":token,"traces":traces})
	if pending.size()>8:
		pending.pop_front()

func clear()->void:
	pending.clear()
	if is_instance_valid(flash):
		flash.douse()
	_cases.clear()
	warmth=0.0
	flash_token=""
	flash_view=""

func _process(delta:float)->void:
	if not provider.is_valid():
		clear()
		return
	var sample:Dictionary=provider.call()
	if flash.visible:
		if sample.is_empty() or sample.token!=flash_token or sample.view!=flash_view or not sample.shown or bool(Settings.get_value("reduced_flashes")):
			flash.douse()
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
			flash.burst(start,sample.direction,clampf(float(event.size)*0.82,0.045,0.26))
			FX.muzzle_smoke(self,start,sample.direction,event.token,bool(sample.get("aiming",false)),float(event.size)/0.16)
			warmth=minf(1.0,warmth+WARM_SHOT*clampf(float(event.size)/0.16,0.3,1.6))
			_since_shot=0.0
			_wisp_in=0.0
		if sheds and WeaponHandling.PORTS.has(event.token) and bool(Weapons.spec(event.token).get("casing",false)):
			_cases.append({"token":event.token,"wait":WeaponHandling.eject_delay(event.token)})
		if event.traces:
			for finish in event.ends:
				if finish is Vector3:
					FX.tracer(self,start,finish,event.token,0.0 if sample.shown else 0.85)
	pending.clear()
	_smoulder(delta,sample)
	_shed(delta,sample)

func _near(at:Vector3,reach:float)->bool:
	var camera:=get_viewport().get_camera_3d()
	return camera!=null and camera.global_position.distance_squared_to(at)<reach*reach

## Never while looking down the sights: there it would rise straight through the picture.
func _smoulder(delta:float,sample:Dictionary)->void:
	if warmth<=0.0:
		return
	_since_shot+=delta
	if _since_shot<WISP_AFTER:
		_muzzle_was=Vector3.INF
		return
	warmth=maxf(0.0,warmth-delta/WARM_FADE)
	if sample.is_empty() or not sample.shown:
		warmth=0.0
		return
	var at:Vector3=sample.position
	var drift:=Vector3.ZERO if _muzzle_was==Vector3.INF else ((at-_muzzle_was)/maxf(delta,0.001)).limit_length(1.5)
	_muzzle_was=at
	_wisp_in-=delta
	if _wisp_in>0.0:
		return
	_wisp_in=WISP_EVERY
	if (sample.view=="eye" and bool(sample.get("aiming",false))) or not _near(at,WISP_REACH):
		return
	wisps+=1
	FX.muzzle_wisp(self,at,sample.direction,drift,warmth)

## Other people's empty cases, as their actions open.
func _shed(delta:float,sample:Dictionary)->void:
	for i in range(_cases.size()-1,-1,-1):
		_cases[i].wait-=delta
		if _cases[i].wait>0.0:
			continue
		var token:String=_cases[i].token
		_cases.remove_at(i)
		if sample.is_empty() or sample.token!=token or not sample.shown or not _near(sample.position,BRASS_REACH):
			continue
		if not is_instance_valid(brass) or not brass.is_inside_tree() or brass.get_viewport()!=get_viewport():
			continue
		# A body holds its gun mirrored, with +Z on its left.
		var port:Vector3=WeaponHandling.PORTS[token][0]
		var gun:Transform3D=sample.model.global_transform
		var who:=get_parent() as Node3D
		var drift:Vector3=(who as CharacterBody3D).velocity if who is CharacterBody3D else Vector3.ZERO
		brass.throw_case(token,gun*Vector3(port.x,port.y,-port.z),gun.basis.x,drift,who)
