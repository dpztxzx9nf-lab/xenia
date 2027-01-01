extends Node3D
## Whoever stands beside each Black Market stall. They look up when somebody comes, cower when a gun
## is pointed at them, and lie there for a while when they are shot. What they make of the player is
## in settlements/standing.gd, and what follows from it in trade/regulars.gd.
##
## Like everybody else who lives out here they have no solid body: a shot goes by what can be seen of them.
## Every game has its own: a robbery is between one player and one trader. This node lies over the zone.

const Folk := preload("res://scripts/survivors/folk_body.gd")
const Life := preload("res://scripts/settlements/group_life.gd")
const Regulars := preload("res://scripts/trade/regulars.gd")

const SHOWN := 34.0
const GONE := 42.0
const GREETS := 5.0
## Beside the crates, in the space of a stall. The bounty board has the other side.
const STANDS := Vector3(-2.05, 0.0, 0.42)
const LIES_FOR := 120.0
const COWERS := 4.0
const REST := 45.0  # Seconds until they greet the same player again.


class Keeper extends RefCounted:
	var stall: Node3D
	var folk: Folk
	var hurt := 0.0
	var fear := 0.0
	var quiet := 0.0
	var talks := 0.0


var player: CharacterBody3D
var keepers: Dictionary[String, Keeper] = {}
var _slow := 0.0
var _chats := 0


func setup(stalls: Array, who: CharacterBody3D) -> void:
	name = "StallKeepers"
	player = who
	for stall: Node3D in stalls:
		if not Regulars.has(stall.title):
			continue
		var each := Keeper.new()
		each.stall = stall
		keepers[stall.title] = each


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _process(delta: float) -> void:
	_slow -= delta
	var look := _slow <= 0.0
	if look:
		_slow = 0.3
	for title in keepers:
		var each := keepers[title]
		each.hurt = maxf(0.0, each.hurt - delta)
		each.quiet = maxf(0.0, each.quiet - delta)
		if look:
			_mind(title, each)
		if each.folk:
			_tick(delta, title, each)


func _mind(title: String, each: Keeper) -> void:
	var gap := each.stall.global_position.distance_to(player.global_position)
	if each.folk == null and gap < SHOWN:
		each.folk = Folk.new()
		each.folk.setup(Regulars.person(title))
		add_child(each.folk)
		# Or a post, the awning and the sign would hide their name and what they say.
		for tag: Label3D in [each.folk._name_tag, each.folk._line]:
			tag.no_depth_test = true
			tag.render_priority = 3
			tag.outline_render_priority = 2
		# What they say ends over their head, clear of the sign beside it.
		each.folk._line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		each.folk._line.offset.x = 50.0
		each.folk.global_position = each.stall.to_global(STANDS)
		each.folk.global_rotation.y = each.stall.global_rotation.y + PI
	elif each.folk and gap > GONE:
		each.folk.queue_free()
		each.folk = null


func _tick(delta: float, title: String, each: Keeper) -> void:
	var folk := each.folk
	var out := player.global_position - folk.global_position
	var gap := out.length()
	folk.thin_out(gap)
	var down := each.hurt > 0.0
	if folk.down != down:
		folk.set_down(down)
	each.fear = maxf(0.0, each.fear - delta)
	each.talks = maxf(0.0, each.talks - delta)
	if down:
		folk.hold(delta, 0.0, false)
		return
	var near := gap < GREETS and absf(out.y) < 2.0
	if near and each.quiet <= 0.0 and each.fear <= 0.0:
		_say(each, Regulars.greeting(title, _next()))
	var turn := atan2(-out.x, -out.z) if near or each.fear > 0.0 else each.stall.global_rotation.y + PI
	folk.global_rotation.y = lerp_angle(folk.global_rotation.y, turn, 1.0 - exp(-7.0 * delta))
	var scared := each.fear > 0.0
	# They stay on their feet: behind the crates nobody could see them.
	folk.hold(delta, 0.0, false, true, "Idle_Shield_Loop" if scared else "Idle_Talking_Loop" if each.talks > 0.0 else "Idle_FoldArms_Loop")


func _next() -> int:
	_chats += 1
	return _chats


func _say(each: Keeper, what: String) -> void:
	each.quiet = REST
	each.talks = 3.0
	each.folk.says(what)


func says(title: String, what: String) -> void:
	var each := keepers.get(title) as Keeper
	if each and each.folk and each.hurt <= 0.0:
		_say(each, what)


func folk_of(title: String) -> Folk:
	var each := keepers.get(title) as Keeper
	return each.folk if each else null


func is_down(title: String) -> bool:
	var each := keepers.get(title) as Keeper
	return each != null and each.hurt > 0.0


## A gun is pointed at them. The first time in a while they say something.
func scare(title: String) -> void:
	var each := keepers[title]
	if each.fear <= 0.0:
		_say(each, Regulars.line("scared", _next()))
	each.fear = COWERS


## Whose keeper a shot from there to there went through, both in the scene, or "".
func struck(from: Vector3, to: Vector3) -> String:
	var best := ""
	var least := INF
	for title in keepers:
		var folk := keepers[title].folk
		var far := Life.through(folk, from, to) if folk and not folk.down else INF
		if far < least:
			least = far
			best = title
	return best


func drop(title: String) -> void:
	keepers[title].hurt = LIES_FOR
	keepers[title].fear = 0.0
