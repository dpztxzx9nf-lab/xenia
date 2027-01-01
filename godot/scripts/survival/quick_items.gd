extends RefCounted
## What is used in a pinch: painkillers, a shot of adrenaline, duct tape, and a poncho smeared with
## the blood of the infected. They are ordinary goods of the field pack. survival_kit.gd owns this,
## counts down the seconds that each takes and asks here what it does to the body.
##
## Painkillers hide pain and mend nothing. Adrenaline lends breath that is paid back afterwards. The
## poncho hides a person from the eyes, noses and ears of the infected (see zombie_wits.gd), until
## the blood is washed off or dries, or until a shot gives them away.

const Wounds := preload("res://scripts/survival/wounds.gd")
const Box := preload("res://scripts/audio/sound_box.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Poncho := preload("res://scripts/survival/gut_poncho.gd")

## Seconds each takes to do.
const TAKES := {"painkillers": 1.4, "adrenaline": 0.9, "duct_tape": 1.8, "poncho": 3.4, "banknotes": 1.6}
const WORDS := {"painkillers": "Painkillers", "adrenaline": "Adrenaline", "duct_tape": "Duct tape", "poncho": "Covering the poncho in blood", "banknotes": "Lighting a fire"}
const ACTS := {"painkillers": "consume", "adrenaline": "wrap", "duct_tape": "wrap", "poncho": "loot", "banknotes": "loot"}
const SOUNDS := {"painkillers": "pills", "adrenaline": "injector", "duct_tape": "tape", "poncho": "tear", "banknotes": "tear"}
const ORDER: Array[String] = ["painkillers", "adrenaline", "duct_tape", "poncho"]

const NUMB_FOR := 180.0
const NUMB_RUN := 0.90  # Running on a leg that is broken, all the same.
const NUMB_SHAKES := 0.15
const TOO_SOON := 60.0  # With more than this left of either, another would be wasted.
const STRAIN := 2.0  # How fast running on a broken leg undoes its mending.

const RUSH_FOR := 20.0
const RUSH_RUN := 1.14
const RUSH_BREATH := 3.0
const WORN_FOR := 30.0
const WORN_PACE := 0.90
const WORN_RUN := 0.84
const WORN_BREATH := 0.45
const WORN_SHAKES := 0.25
const BEATS := Vector2(0.44, 0.80)  # Seconds from one heartbeat to the next, in the rush and after it.

const KNOCKS := 0.7  # Seconds between two blows of the hammer,
const KNOCKS_REACH := 14.0  # and how far off the infected hear them.

const TAPE_ARMOR := 15.0
const TAPE_ARMOR_MOST := 50.0  # Tape does not make a plate better than half.
const ANSWER := 2.0  # Seconds that another game or the server gets to say that the tape holds.

const BODY_REACH := 2.4
const BLOOD_FOR := 240.0  # Seconds until it has dried and smells of nothing.
const RAIN_FOR := 12.0  # Seconds of a downpour that wash it off,
const SWIM_FOR := 1.5  # and of open water.
const HEARTH := 1.5  # Metres ahead that a fire is lit.
const DRIZZLE := 0.15

var numb := 0.0
var rush := 0.0
var worn := 0.0
var blood := 0.0  # Of the poncho: 1 when fresh, 0 when it is clean or not worn.

var _kit: Node
var _source: RefCounted  # The trunk or pack that the thing in hand is taken from.
var _beat := 0.0
var _knock := 0.0
var _shots := 0
var _taping := {}  # A vehicle that another game runs: {craft, health, tires, source, left}.
var _voice: AudioStreamPlayer


func _init(kit: Node) -> void:
	_kit = kit


# Using them

static func is_one(id: String) -> bool:
	return TAKES.has(id) or Homemade.is_job(id)


static func words_of(id: String) -> String:
	return Homemade.job_words(id) if Homemade.is_job(id) else String(WORDS.get(id, ""))


static func act_of(id: String) -> String:
	return ACTS.get(id, "wrap")


static func sound_of(id: String) -> String:
	return SOUNDS.get(id, "tape")


## Begin to put something together out of the pack, see homemade.gd.
func make(id: String) -> bool:
	if _kit.wrap_left > 0.0:
		return false
	var no := Homemade.refusal(id, _kit.player, _logistics().pack, _scrap())
	if no != "":
		_say_no(no)
		return false
	_knock = KNOCKS
	_kit.begin(id, Homemade.seconds(id), "wrap")
	return true


func _scrap() -> int:
	var wallet: Variant = _kit.world.get("trading") if _kit.world else null
	return wallet.within_reach().y if is_instance_valid(wallet) else 0


## Hammering can be heard, by everybody around.
func work(id: String, delta: float) -> void:
	if id not in ["make_nail_bat", "make_pipe_shotgun"]:
		return
	_knock -= delta
	if _knock <= 0.0:
		_knock = KNOCKS * randf_range(0.8, 1.3)
		WorldSfx.play_3d("hammer", _kit.player.global_position + Vector3.UP, -10.0, 26.0, 5.0)
		WorldStimuli.sound(WorldStimuli.Kind.TOOLS, _kit.player.global_position, KNOCKS_REACH, _kit.player)


## Begin with the first of these in `source`. Says whether it did.
func use(id: String, source: RefCounted) -> bool:
	var player: Node = _kit.player
	if not is_one(id) or source == null or source.count(id) < 1 or player == null or _kit.wrap_left > 0.0:
		return false
	if id == "poncho" and masked():
		take_off("")
		return true
	var no := refusal(id)
	if no != "":
		_say_no(no)
		return false
	_source = source
	_kit.begin(id, float(TAKES[id]), ACTS[id])
	return true


## Why not, in words for the screen, or "".
func refusal(id: String) -> String:
	var player: Node = _kit.player
	if player.dying or player.health <= 0.0 or player.in_match:
		return "Not now"
	match id:
		"painkillers":
			if numb > TOO_SOON:
				return "The last ones still work"
		"adrenaline":
			if rush > 0.0 or worn > 0.0:
				return "Your heart won't take another one yet"
		"duct_tape":
			if tape_job().is_empty():
				return "Nothing here that tape would hold"
		"poncho":
			if body_near() == null:
				return "It takes a dead infected to cover it in blood"
			if _in_rain() or _swims():
				return "The water would wash it off"
		"banknotes":
			if _swims() or _in_rain():
				return "Paper won't catch in the wet"
			if _kit._near_campfire():
				return "A fire burns here already"
			if _hearth().is_empty():
				return "No room for a fire in front of you"
	return ""


## It is done. survival_kit.gd calls this when the time is up.
func done(id: String) -> void:
	if Homemade.is_job(id):
		Homemade.done(id, _kit.world, _kit.player)
		return
	if _source == null or _source.count(id) < 1:
		return
	match id:
		"painkillers":
			_source.spend(id)
			numb = NUMB_FOR
		"adrenaline":
			_source.spend(id)
			rush = RUSH_FOR
			worn = 0.0
			_beat = 0.0
		"duct_tape":
			_tape()
		"poncho":
			if body_near() != null and _in_pack():
				put_on()
		"banknotes":
			var spot := _hearth()
			if not spot.is_empty():
				_source.spend(id)
				_forts().light_at(spot["at"])
				_toast("The old money burns well")
	_changed()
	_kit.save()


## One out of a trunk goes along in the pack, as it is worn from there.
func _in_pack() -> bool:
	var logistics := _logistics()
	if logistics == null or _source == logistics.pack or logistics.pack.count("poncho") > 0:
		return true
	if logistics.pack.add("poncho") < 1:
		_say_no("No room in the backpack for the poncho")
		return false
	_source.spend("poncho")
	return true


func put_on() -> void:
	blood = 1.0
	_shots = int(_kit.player.get("shots_fired"))
	_mark()
	_kit._tell("They take you for one of them. Walk, don't run, and don't shoot", 7.0)


## The poncho itself stays in the pack. Only the blood is lost.
func take_off(words: String) -> void:
	if blood <= 0.0:
		return
	blood = 0.0
	_mark()
	_play("wrap")
	_kit._tell(words, 6.0)


func masked() -> bool:
	return blood > 0.0


## The nearest of the fallen that is close enough to reach, or null.
func body_near() -> Node3D:
	var player: Node3D = _kit.player
	return Zombie.fallen_near(player.global_position, BODY_REACH) if player.is_inside_tree() else null


# Old money, which is good for nothing else any more

func _forts() -> Node:
	var found: Variant = _kit.world.get("forts") if _kit.world else null
	return found if is_instance_valid(found) else null


## Where a fire would go: a step ahead, on the ground.
func _hearth() -> Dictionary:
	var player: Node3D = _kit.player
	if _forts() == null or not player.is_inside_tree():
		return {}
	var ahead := (-player.global_basis.z).slide(Vector3.UP).normalized()
	var found: Dictionary = _forts().validate_at(player.global_position + ahead * HEARTH, 0.0)
	return found if found["ok"] else {}


# Tape

## What tape would hold here: {"craft"} or {"armor"}, or nothing.
func tape_job() -> Dictionary:
	var craft := _craft_near()
	if craft:
		return {"craft": craft}
	var armor: float = _kit.player.armor
	return {"armor": true} if armor > 0.0 and armor < TAPE_ARMOR_MOST else {}


func _craft_near() -> Node3D:
	var logistics: Node = _logistics()
	if logistics == null:
		return null
	var best: Node3D = null
	var least := INF
	for craft: Variant in logistics.vehicles().values():
		if not is_instance_valid(craft) or not craft.has_method("tape_helps") or not craft.tape_helps() or not logistics._can_reach(craft):
			continue
		var gap: float = craft.global_position.distance_squared_to(_kit.player.global_position)
		if gap < least:
			least = gap
			best = craft
	return best


func _tape() -> void:
	var job := tape_job()
	if job.has("craft"):
		var craft: Node3D = job["craft"]
		if craft.get("following") == true:
			_taping = {"craft": craft, "health": craft.health, "tires": craft.tires_mask(), "source": _source, "left": ANSWER}
			craft.sync.ask("tape")
			return
		_source.spend("duct_tape")
		_taped(craft.tape_up())
	elif job.has("armor"):
		var player: Node = _kit.player
		if player.add_armor(minf(TAPE_ARMOR, TAPE_ARMOR_MOST - player.armor)) > 0.0:
			_source.spend("duct_tape")
			_toast("Armor taped up")


func _taped(what: String) -> void:
	_toast({"tire": "Tire taped. It won't take much", "leak": "Leak taped up"}.get(what, "Taped up"))


## What was mended on it since tape was asked for. One more flat tire is no answer.
func _holds(craft: Node3D) -> String:
	if int(_taping["tires"]) & ~int(craft.tires_mask()) != 0:
		return "tire"
	return "leak" if craft.health > float(_taping["health"]) + 0.5 else ""


func _tick_taping(delta: float) -> void:
	if _taping.is_empty():
		return
	var craft: Variant = _taping["craft"]
	_taping["left"] = float(_taping["left"]) - delta
	if not is_instance_valid(craft):
		_taping = {}
	elif _holds(craft) != "":
		_taping["source"].spend("duct_tape")
		_taped(_holds(craft))
		_taping = {}
		_changed()
	elif float(_taping["left"]) <= 0.0:
		_taping = {}
		_say_no("That did not hold. Nothing was used up")


# Every moment

func tick(delta: float) -> void:
	_tick_taping(delta)
	if numb > 0.0:
		numb = maxf(numb - delta, 0.0)
		var wounds: Wounds = _kit.wounds
		if wounds.lame() and not wounds.splint and _kit._running():
			wounds.leg = minf(1.0, wounds.leg + STRAIN * delta / Wounds.LEG_LASTS)
		if numb <= 0.0 and (wounds.lame() or wounds.stage() >= Wounds.Stage.FEVER):
			_kit._tell("The painkillers wear off")
	if rush > 0.0:
		rush = maxf(rush - delta, 0.0)
		if rush <= 0.0:
			worn = WORN_FOR
	elif worn > 0.0:
		worn = maxf(worn - delta, 0.0)
	_tick_heart(delta)
	if blood > 0.0:
		_tick_blood(delta)
	Poncho.wear(_kit.player.humanoid, masked())


func _tick_heart(delta: float) -> void:
	if rush <= 0.0 and worn <= WORN_FOR * 0.5:
		return
	_beat -= delta
	if _beat <= 0.0:
		_beat = BEATS.x if rush > 0.0 else lerpf(BEATS.y, BEATS.x, (worn / WORN_FOR - 0.5) * 2.0)
		_play("heartbeat", 0.0 if rush > 0.0 else -5.0)


func _tick_blood(delta: float) -> void:
	var player: Node = _kit.player
	if int(player.get("shots_fired")) != _shots:
		take_off("The shot gave you away. They know what you are")
		return
	var logistics := _logistics()
	if logistics and logistics.pack.count("poncho") < 1:
		take_off("")
		return
	var wet := 0.0
	if _swims():
		wet = 1.0 / SWIM_FOR
	elif _in_rain():
		wet = _kit._rain() / RAIN_FOR
	blood = maxf(0.0, blood - delta * (wet + 1.0 / BLOOD_FOR))
	if blood <= 0.0:
		blood = 0.001
		take_off("The water washed the blood off" if wet > 0.0 else "The blood has dried. They smell you again")


func _in_rain() -> bool:
	return _kit._rain() > DRIZZLE and not _kit._around.roof


func _swims() -> bool:
	return _kit._around.water > 0.5


## Going down ends all of it.
func drop() -> void:
	numb = 0.0
	rush = 0.0
	worn = 0.0
	blood = 0.0
	_taping = {}
	_mark()


# What the body asks

func pace(sprinting: bool) -> float:
	if rush > 0.0:
		return RUSH_RUN if sprinting else 1.0
	return 1.0 if worn <= 0.0 else (WORN_RUN if sprinting else WORN_PACE)


## Whether they feel nothing of a leg or a fever.
func no_pain() -> bool:
	return numb > 0.0 or rush > 0.0


func breath() -> float:
	return RUSH_BREATH if rush > 0.0 else (WORN_BREATH if worn > 0.0 else 1.0)


func drain() -> float:
	return 0.0 if rush > 0.0 else 1.0


func shakes() -> float:
	return WORN_SHAKES * worn / WORN_FOR


## On top of what wounds.gd tells others.
func told() -> int:
	return int(no_pain()) * Wounds.NUMB | int(masked()) * Wounds.MASKED


func badge_rows() -> Array:
	var rows: Array = []
	if masked():
		rows.append({"label": "COVERED IN BLOOD", "left": blood * BLOOD_FOR, "tint": Color("E0938A")})
	if rush > 0.0:
		rows.append({"label": "ADRENALINE", "left": rush, "tint": Color("F6D06A")})
	elif worn > 0.0:
		rows.append({"label": "WORN OUT", "left": worn, "tint": Color("B9B4AA")})
	if numb > 0.0:
		rows.append({"label": "PAINKILLERS", "left": numb, "tint": Color("D8D2C2")})
	return rows


# For the gadget wheel

func carried() -> Array[String]:
	var logistics := _logistics()
	var found: Array[String] = []
	if logistics:
		for id in ORDER:
			if logistics.pack.count(id) > 0:
				found.append(id)
	return found


## The one that helps most just now, or "".
func best() -> String:
	var have := carried()
	var wounds: Wounds = _kit.wounds
	if have.has("poncho") and (masked() or refusal("poncho") == ""):
		return "poncho"
	if have.has("painkillers") and not no_pain() and (wounds.lame() and not wounds.splint or wounds.stage() >= Wounds.Stage.FEVER):
		return "painkillers"
	if have.has("duct_tape") and refusal("duct_tape") == "":
		return "duct_tape"
	for id in have:
		if id != "poncho" and refusal(id) == "":
			return id
	return ""


## [what it would do, whether it can]
func wheel_state() -> Array:
	var id := best()
	if id == "":
		var have := carried()
		return [refusal(have[0]) if not have.is_empty() else "Nothing to use", false]
	var can: bool = _kit._hands_free() and _kit.wrap_left <= 0.0
	match id:
		"poncho": return ["Let go to take it off" if masked() else "Let go to cover the poncho in blood", can]
		"painkillers": return ["Let go to take painkillers", can]
		"adrenaline": return ["Let go to inject adrenaline", can]
	return ["Let go to tape up %s" % ("the vehicle" if tape_job().has("craft") else "your armor"), can]


func use_best() -> bool:
	var id := best()
	return id != "" and use(id, _logistics().pack)


# Saving

func pack_state() -> Dictionary:
	return {"numb": roundf(numb), "rush": roundf(rush), "worn": roundf(worn), "blood": snappedf(blood, 0.001)}


func load_state(data: Variant) -> void:
	var kept: Dictionary = data if data is Dictionary else {}
	numb = Wounds._read(kept, "numb", NUMB_FOR)
	rush = Wounds._read(kept, "rush", RUSH_FOR)
	worn = Wounds._read(kept, "worn", WORN_FOR)
	blood = Wounds._read(kept, "blood", 1.0)
	_shots = int(_kit.player.get("shots_fired")) if _kit.player else 0
	_mark()


# Others

func _mark() -> void:
	if _kit.player:
		_kit.player.set_meta(&"masked", masked())
		Poncho.wear(_kit.player.humanoid, masked())


func _logistics() -> Node:
	var found: Variant = _kit.world.get("logistics") if _kit.world else null
	return found if is_instance_valid(found) else null


func _changed() -> void:
	var logistics := _logistics()
	if logistics:
		logistics._changed()


func _toast(words: String) -> void:
	var logistics := _logistics()
	if logistics:
		logistics.hud.toast(words, logistics.GOOD)


func _say_no(words: String) -> void:
	var logistics := _logistics()
	if logistics:
		logistics._refuse(words)


## In their own ear, and not in place of what the kit says.
func _play(title: String, quieter := 0.0) -> void:
	if WorldSfx.silent or not _kit.is_inside_tree():
		return
	if _voice == null:
		_voice = AudioStreamPlayer.new()
		_voice.bus = &"Effects"
		_kit.add_child(_voice)
	_voice.stream = Box.take(title)
	_voice.volume_db = quieter
	_voice.play()
