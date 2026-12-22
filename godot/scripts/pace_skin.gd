extends RefCounted
## Pace is an athlete in a performance tee, shorts and running shoes. The whole
## outfit is one skinned mesh; only the ponytail is separate, so it can swing.

const ART := "res://mockup_assets/range_character/pace"
const CREW := preload("res://scripts/crew_skin.gd")
const DETAIL := preload("res://scripts/range_character_look.gd")
const PONYTAIL := preload("res://scripts/pace_ponytail.gd")
const SKIN := Color("C98F6C")


static func apply(body: Node, skeleton: Skeleton3D) -> bool:
	if skeleton == null or CREW.dress(body, ART) == null:
		return false
	var tail := PONYTAIL.new()
	tail.setup(load(ART + "_ponytail.res"), CREW.surface(ART, PONYTAIL.SHADER), skeleton)
	DETAIL._rest_frame(skeleton, "Head").add_child(tail)
	tail.add_to_group(CREW.GROUP)
	return true
