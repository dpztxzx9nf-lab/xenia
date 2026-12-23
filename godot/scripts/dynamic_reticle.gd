extends Control
## Read-only, screen-centered indicator for the game's simulated spread.
## The gap uses the current virtual weapon spread and camera projection.
## Size preference changes the stroke, not the meaning of the gap.
const HUD_PREFS:=preload("res://scripts/hud_preferences.gd")
var player:CharacterBody3D
var radius_pixels:=0.0
var hit_tint:=false
var _shot_count:=0
var _pulse:=0.0
var _ink_alpha:=1.0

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
	var current:int=player.shots_fired
	if current>_shot_count and not HUD_PREFS.reduced_flashes():
		_pulse=1.0
	_shot_count=current
	_pulse=move_toward(_pulse,0.0,delta*9.0)
	var ready:bool=not player._reloading and player._raise_left<=0.0 and not player.net_sprinting and not player.dying
	var grounded:bool=player.is_on_floor()
	# Movement/ready state is conveyed by opacity and stroke length only. It
	# does not pretend movement changes the game spread if the game doesn't.
	var alpha_goal:=1.0 if ready and grounded else (0.38 if not ready else 0.70)
	_ink_alpha=lerpf(_ink_alpha,alpha_goal,1.0-exp(-18.0*delta))
	queue_redraw()

## Hide the HUD cross during first-person sight raising and lowering, and
## during all fully aimed frames. A hit cue cannot override this.
func ads_hidden()->bool:
	if not is_instance_valid(player) or not is_instance_valid(player.camera_rig):
		return false
	var rig=player.camera_rig
	return rig.in_eye_view() and WeaponSights.has(player.weapon) and (player.is_aiming() or rig.sight_steadiness()>0.10)


func _draw()->void:
	if not is_instance_valid(player) or ads_hidden():
		return
	var center:=size*0.5
	var ink:=Color("72E59A") if hit_tint else HUD_PREFS.reticle_color()
	ink.a=_ink_alpha
	if hit_tint:
		ink.a=1.0
	var outline:=Color(0.025,0.038,0.055,0.82*ink.a)
	var scale_factor:=HUD_PREFS.reticle_scale()
	var thick:=maxf(1.0,1.8*scale_factor)
	var length:=(7.5+_pulse*2.0)*scale_factor
	var gap:=maxf(radius_pixels,3.0)
	if player.weapon.is_empty() or radius_pixels<=0.0001:
		draw_circle(center,2.3*scale_factor,outline)
		draw_circle(center,1.25*scale_factor,ink)
		return
	for axis in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		var a:Vector2=center+axis*gap
		var b:Vector2=center+axis*(gap+length)
		draw_line(a,b,outline,thick+2.0,true)
		draw_line(a,b,ink,thick,true)
	draw_circle(center,1.6*scale_factor,outline)
	draw_circle(center,0.85*scale_factor,ink)
