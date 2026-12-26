extends Control
## Read-only, screen-centered indicator for the game's simulated spread.
## The gap never closes past the current virtual weapon spread, projected by the camera.
## On top of that it blooms with movement, jumping and sustained fire. The bloom shows how
## settled the shooter is; it does not change where shots go.
## Size preference changes the stroke, not the meaning of the gap.
const HUD_PREFS:=preload("res://scripts/hud_preferences.gd")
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
const RAISE_FADE:=0.07  # seconds to pull in and go as the sights come up
const LOWER_FADE:=0.11
var player:CharacterBody3D
var radius_pixels:=0.0
var hit_tint:=false
var _shot_count:=0
var _pulse:=0.0
var _ink_alpha:=1.0
var _heat:=0.0
var _bloom:=0.0
var _sights:=0.0  # 0 at the hip, 1 once the sights have taken over
var _kind:=""

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left=-1.0
	offset_top=-1.0
	offset_right=1.0
	offset_bottom=1.0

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
		if not HUD_PREFS.reduced_flashes():
			_pulse=1.0
	_shot_count=current
	_pulse=move_toward(_pulse,0.0,delta*9.0)
	var ready:bool=not player._reloading and player._raise_left<=0.0 and not player.net_sprinting and not player.dying
	var grounded:bool=player.is_on_floor()
	var goal:=_bloom_goal(grounded)
	_bloom=lerpf(_bloom,goal,1.0-exp(-(OPEN_RATE if goal>_bloom else CLOSE_RATE)*delta))
	var sighted:=_sights_up()
	_sights=move_toward(_sights,1.0 if sighted else 0.0,delta/(RAISE_FADE if sighted else LOWER_FADE))
	var alpha_goal:=1.0 if ready and grounded else (0.38 if not ready else 0.70)
	_ink_alpha=lerpf(_ink_alpha,alpha_goal,1.0-exp(-18.0*delta))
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
## fully aimed frames. A hit cue cannot override this.
func ads_hidden()->bool:
	return _sights>=1.0


func _draw()->void:
	if not is_instance_valid(player) or ads_hidden():
		return
	var center:=size*0.5
	# A hit lends the cross the tint of its mark. See hit_feedback.gd.
	var ink:Color=player.hit_marker_tint if hit_tint else HUD_PREFS.reticle_color()
	ink.a=(1.0 if hit_tint else _ink_alpha)*(1.0-_sights)
	var outline:=Color(0.025,0.038,0.055,0.82*ink.a)
	var scale_factor:=HUD_PREFS.reticle_scale()
	var thick:=maxf(1.0,1.8*scale_factor)
	var length:=(7.5+_pulse*3.0)*scale_factor
	var gap:=maxf(radius_pixels,3.0)+_bloom*(1.0-_sights)
	if player.weapon.is_empty() or radius_pixels<=0.0001:
		draw_circle(center,2.3*scale_factor,outline)
		draw_circle(center,1.25*scale_factor,ink)
		return
	for axis in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		var a:Vector2=center+axis*gap
		var b:Vector2=center+axis*(gap+length)
		draw_line(a-axis,b+axis,outline,thick+2.0,true)
		draw_line(a,b,ink,thick,true)
	draw_circle(center,1.6*scale_factor,outline)
	draw_circle(center,0.85*scale_factor,ink)
