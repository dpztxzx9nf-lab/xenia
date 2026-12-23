extends RefCounted
## Game-only NPC decision layer. Receives an observed point or INF, never a
## reference to an unseen player's live position. Locomotion and rules stay in
## the existing team bot. Other modes can opt in after local review.
const NAMES := ["STEADY","EXPLORER","ENERGETIC","PATIENT"]
const PACE := [0.93,0.86,1.00,0.80]
const DELAY := [1.00,1.08,0.95,1.14]
const DWELL := [0.35,0.55,0.24,0.70]
const MEMORY := [2.4,2.8,2.0,3.0]
var random:=RandomNumberGenerator.new()
var personality:=0
var state:="ROAM"
var last_seen:=Vector3.INF
var memory_left:=0.0
var decision_left:=0.0
var rest_left:=0.0
var roam_goal:=Vector3.INF
var goal:=Vector3.ZERO
var look_offset:=0.0
var look_heading:=Vector3.FORWARD
var recent:Array[Vector3]=[]
var transitions:Dictionary={}
var decisions:=0

func reset(index:int,at:Vector3,seed_value:int)->void:
	personality=posmod(index-1,4)
	random.seed=seed_value
	state="ROAM"
	last_seen=Vector3.INF
	memory_left=0.0
	decision_left=0.0
	rest_left=0.0
	roam_goal=Vector3.INF
	goal=at
	look_offset=0.0
	look_heading=Vector3.FORWARD if at.z>0.0 else Vector3.BACK
	recent.clear()
	transitions.clear()
	transitions[state]=1
	decisions=0

func reaction_scale()->float:
	return DELAY[personality]

func pace()->float:
	if state=="PAUSE":
		return 0.0
	return PACE[personality] if state in ["ROAM","REMEMBER"] else 1.0

func _state(value:String)->void:
	if state!=value:
		state=value
		transitions[value]=int(transitions.get(value,0))+1

func _choose_roam(at:Vector3,points:Array[Vector3])->Vector3:
	var chosen:=at
	var top:=-INF
	for point in points:
		var distance:=at.distance_to(point)
		if distance<3.5:
			continue
		# Novelty, manageable walking distance and a preference for visiting the
		# central game area keep roaming from becoming a repetitive wall loop.
		var value:=1.0-absf(distance-12.0)/22.0
		value+=0.16*(1.0-minf(absf(point.z)/15.0,1.0))
		value+=random.randf_range(0.0,0.72)
		if recent.has(point):
			value-=0.68
		if value>top:
			top=value
			chosen=point
	recent.append(chosen)
	while recent.size()>3:
		recent.pop_front()
	return chosen

func _begin_pause(at:Vector3,heading:Vector3)->void:
	rest_left=DWELL[personality]*random.randf_range(0.8,1.25)
	look_heading=heading.normalized() if heading.length_squared()>0.1 else Vector3.FORWARD
	look_offset=random.randf_range(-0.68,0.68)
	goal=at
	_state("PAUSE")

func tick(delta:float,at:Vector3,heading:Vector3,observed:Vector3,points:Array[Vector3],difficulty:int,reloading:bool)->void:
	decision_left=maxf(0.0,decision_left-delta)
	rest_left=maxf(0.0,rest_left-delta)
	if observed.is_finite():
		last_seen=observed
		memory_left=MEMORY[personality]
	else:
		memory_left=maxf(0.0,memory_left-delta)
		if memory_left<=0.0:
			last_seen=Vector3.INF
	# Respect sensory limits immediately; this is not a persistent lock on a target.
	if not observed.is_finite() and state=="OBSERVE":
		decision_left=0.0
	if observed.is_finite() and state!="OBSERVE":
		decision_left=0.0
	if decision_left>0.0:
		return
	decisions+=1
	decision_left=(0.26-0.035*float(clampi(difficulty,0,3)))*random.randf_range(0.85,1.20)
	# Utility choice compares current valid game actions. An unseen live location
	# is deliberately never one of the choices. Patrol state keeps a commitment
	# to a selected navigation point until a different valid activity wins.
	var scores:Dictionary={"ROAM":0.42,"REMEMBER":0.0,"OBSERVE":0.0,"PAUSE":0.0}
	if observed.is_finite():
		scores.OBSERVE=1.0
	elif memory_left>0.0 and last_seen.is_finite():
		scores.REMEMBER=0.80
	if state=="PAUSE" and rest_left>0.0:
		scores.PAUSE=0.75
	if reloading and not observed.is_finite() and memory_left<=0.0 and state!="ROAM":
		scores.PAUSE=maxf(float(scores.PAUSE),0.48)
	var best:="ROAM"
	for key in scores:
		if float(scores[key])>float(scores[best]):
			best=key
	if best=="OBSERVE":
		_state(best)
		goal=observed
		return
	if best=="REMEMBER":
		if at.distance_to(last_seen)>1.6:
			_state(best)
			goal=last_seen
			return
		memory_left=0.0
		last_seen=Vector3.INF
		roam_goal=Vector3.INF
		_begin_pause(at,heading)
		return
	if best=="PAUSE" and rest_left>0.0:
		goal=at
		return
	if roam_goal.is_finite() and at.distance_to(roam_goal)<1.1:
		roam_goal=Vector3.INF
		_begin_pause(at,heading)
		return
	if not roam_goal.is_finite() or state=="REMEMBER":
		roam_goal=_choose_roam(at,points)
	_state("ROAM")
	goal=roam_goal

func idle_direction()->Vector3:
	return look_heading.rotated(Vector3.UP,look_offset)
