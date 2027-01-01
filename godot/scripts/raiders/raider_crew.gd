extends "res://scripts/raiders/raider_patrol.gd"
## The people who drive up to somebody's base at night. They walk no route: whatever none of them is
## busy fighting for, player_bases/base_crew.gd tells them to do. Once the truck has gone, whoever
## was left behind makes off on foot.

const Night := preload("res://scripts/player_bases/base_crew.gd")

var busy := false
var plan: Night
var way_home := Vector2.ZERO


func _init(number: int) -> void:
	index = number
	title = "Crew"


func join(night: Night) -> void:
	calm()
	busy = true
	tactics.whole = 0
	plan = night
	roles.clear()
	numbers.clear()
	fallen.clear()


func leave() -> void:
	busy = false
	plan = null
	roles.clear()
	numbers.clear()
	fallen.clear()
	calm()


func order(who: Node3D, step: float) -> bool:
	return plan != null and plan.order(who, step)


## Whether the night's work cannot do without them just now.
func needs(who: Node3D) -> bool:
	return plan != null and plan.needs(who)


## Whether nothing keeps them from what they are at.
func set_on(who: Node3D) -> bool:
	return plan != null and plan.set_on(who)


func goal() -> Vector2:
	return way_home


func arrive() -> bool:
	return false


func advance() -> void:
	pass


func muster(_dice: RandomNumberGenerator) -> void:
	pass


## They came for a fight, so they notice sooner than people on the road.
func calm() -> void:
	super()
	if plan:
		mood = Mood.ALERT


func tick(delta: float) -> void:
	if plan == null:
		super(delta)
	elif mood == Mood.FIGHT and not members.any(func(one: Node) -> bool: return one.has_target()):
		mood = Mood.ALERT
