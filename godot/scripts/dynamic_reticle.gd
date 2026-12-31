extends Control
## Read-only, screen-centered indicator for the game's simulated spread.
## The gap never closes past the current virtual weapon spread, projected by the camera.
## On top of that it blooms with movement, jumping and sustained fire. The bloom shows how
## settled the shooter is; it does not change where shots go.
## It says nothing about hits: the body that was hit does. How it looks is up to the player, see
## hud/crosshair_style.gd.
const Style:=preload("res://scripts/hud/crosshair_style.gd")
const MOVE_BLOOM:=1.7  # pixels for each metre per second
const MOVE_MOST:=14.0
const AIR_BLOOM:=13.0
const CROUCH_BLOOM:=0.45  # share of the bloom left when crouched
const AIM_BLOOM:=0.35  # and when aiming from third person
const HEAT_GAIN:=170.0  # pixels for each radian of a shot's view kick
const HEAT_MOST:=22.0
const HEAT_COOL:=6.5  # per second
const OPEN_RATE:=30.0  # opens at once, closes a little slower
const CLOSE_RATE:=15.0
const RAISE_FADE:=0.06  # seconds to pull in and go as the sights come up
const LOWER_FADE:=0.09
var player:CharacterBody3D
var radius_pixels:=0.0
var _shot_count:=0
var _ink_alpha:=1.0
var _heat:=0.0
var _bloom:=0.0
var _sights:=0.0  # 0 at the hip, 1 once the sights have taken over
var _kind:=""
var _style:={}
var _look:=[]  # As it was last drawn.

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left=-1.0
	offset_top=-1.0
	offset_right=1.0
	offset_bottom=1.0
	Settings.changed.connect(_restyle)
	_restyle()

func _restyle()->void:
	_style=Style.current()
	_look=[]

func projected_radius(amount:float,camera:Camera3D)->float:
	var view_size:=get_viewport().get_visible_rect().size
	var axis:=view_size.x if camera.keep_aspect==Camera3D.KEEP_WIDTH else view_size.y
	return maxf(0.0,amount)*axis/(2.0*tan(deg_to_rad(camera.fov)*0.5))

func _process(delta:float)->void:
	if not is_instance_valid(player):
		return
	var camera:=get_viewport().get_camera_3d()
	radius_pixels=projected_radius(player.reticle_spread(),camera) if camera else 0.0
	if player.weapon!=_kind:
		_kind=player.weapon
		_heat=0.0
	var current:int=player.shots_fired
	_heat*=exp(-HEAT_COOL*delta)
	if current>_shot_count:
		var gun:=Weapons.spec(_kind)
		_heat=minf(HEAT_MOST,_heat+float(gun.get("recoil",0.0))*WeaponBuild.recoil_scale(_kind)*HEAT_GAIN)
	_shot_count=current
	var ready:bool=not player._reloading and player._raise_left<=0.0 and not player.net_sprinting and not player.dying
	var grounded:bool=player.is_on_floor()
	var goal:=_bloom_goal(grounded)
	_bloom=lerpf(_bloom,goal,1.0-exp(-(OPEN_RATE if goal>_bloom else CLOSE_RATE)*delta))
	var sighted:=_sights_up()
	_sights=move_toward(_sights,1.0 if sighted else 0.0,delta/(RAISE_FADE if sighted else LOWER_FADE))
	var alpha_goal:=1.0 if ready and grounded else (0.38 if not ready else 0.70)
	_ink_alpha=lerpf(_ink_alpha,alpha_goal,1.0-exp(-18.0*delta))
	# Only when it would come out different by something the eye could tell.
	var look:=[snappedf(radius_pixels,0.05),snappedf(_bloom,0.05),snappedf(_sights,0.005),snappedf(_ink_alpha,0.004),_kind]
	if look!=_look:
		_look=look
		queue_redraw()

## Pixels the arms stand out past the real spread.
func _bloom_goal(grounded:bool)->float:
	var loose:=minf(player.net_speed*MOVE_BLOOM,MOVE_MOST)+(0.0 if grounded else AIR_BLOOM)+_heat
	if player.net_crouching and grounded:
		loose*=CROUCH_BLOOM
	if player.is_aiming():
		loose*=AIM_BLOOM
	return loose

func _sights_up()->bool:
	if not is_instance_valid(player) or not is_instance_valid(player.camera_rig):
		return false
	var rig=player.camera_rig
	return rig.in_eye_view() and WeaponSights.has(player.weapon) and (player.is_aiming() or rig.sight_steadiness()>0.10)

## The HUD cross pulls in and goes as the first-person sights come up, and stays gone for all
## fully aimed frames.
func ads_hidden()->bool:
	return _sights>=1.0


func _draw()->void:
	if not is_instance_valid(player) or ads_hidden():
		return
	var gap:=Style.gap_of(_style,radius_pixels,_bloom*(1.0-_sights))
	# Bare hands and blades have no spread to show, so they get the dot alone.
	Style.paint(self,size*0.5,_style,gap,_ink_alpha*(1.0-_sights),(not player.weapon.is_empty() or player.get("gun_post")!=null) and radius_pixels>0.0001)
