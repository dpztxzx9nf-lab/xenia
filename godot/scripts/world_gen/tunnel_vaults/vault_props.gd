extends Node3D
## What a player can use in the vault hub besides its pods: the bank, the wall switches for the
## lights, a rack of starter weapons, lockers and toolboxes to search, and the map boards. vault_sites.gd
## says where they are and vault_build.gd makes the steel round them.
##
## Each player's own game keeps its own, as with every locker and crate elsewhere. The lockers and
## toolboxes are handed to no_fake_props.gd, so they open, pay and stay open like all the others.
## This node lies over the middle of the hub's floor.

const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Lights := preload("res://scripts/world_gen/tunnel_vaults/vault_lights.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Display := preload("res://scripts/weapon_display.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const MoneyKey := preload("res://scripts/world_gen/money_key.gd")
const Break := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")

const REACH := 1.75
const BOARD_REACH := 2.0
const THROW := 0.62  # Radians either way that a lever goes.
const RESTOCK_SECONDS := 180.0
const RESTOCK_CLEAR := 12.0  # Nobody sees a gun come back.
const AMBER := Color("FFB347")
const LIT := Color("7CE08A")
const OFF := Color("E2553F")

var account := Vector2i.ZERO  # What is in the bank, and what the player has on them.
var carried := Vector2i.ZERO

signal used(cue: String, at: Vector3)  # In this node's space.
signal said(words: String, tint: Color)

var lights: Lights
## {circuit, at, lever, pip}
var levers: Array[Dictionary] = []
## {kind, at, gun, left}: `left` is how long an empty place has to wait.
var slots: Array[Dictionary] = []
var containers: Array[Searchable] = []

static var _pips: Array[StandardMaterial3D] = []


func setup(with: Lights) -> void:
	name = "Fittings"
	position = Sites.HUB
	lights = with
	if _pips.is_empty():
		for tint: Color in [OFF, LIT]:
			_pips.append(Boot.unshaded(tint))
	for row in Sites.SWITCHES:
		_hang_lever(row)
	for k in Sites.RACK_GUNS.size():
		_stand_gun(k)
	_no_shadows(self)
	_show_levers()


## The sun is the only light in the world that throws one, and it never gets down here.
static func _no_shadows(node: Node) -> void:
	for piece: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _hang_lever(row: Array) -> void:
	var box := Node3D.new()
	box.transform = Sites.stood(row[1], row[2])
	add_child(box)
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, 0, 0.09), Vector3(0.05, 0.05, 0.2), Color("C9CED2"))
	kit.box(Vector3(0, 0, 0.2), Vector3(0.22, 0.06, 0.06), Color("C8372D"))
	kit.tube(Vector3(-0.09, 0, 0), Vector3(0.09, 0, 0), 0.045, Color("3A424A"), 10)
	var lever := Node3D.new()
	lever.name = "Lever"
	lever.position = Vector3(0, -0.03, Sites.SWITCH_SIZE.z - 0.07)
	kit.commit(lever, Break.metal())
	box.add_child(lever)
	var pip := MeshInstance3D.new()
	var dot := BoxMesh.new()
	dot.size = Vector3(0.09, 0.045, 0.02)
	pip.mesh = dot
	pip.position = Vector3(0, Sites.SWITCH_SIZE.y * 0.5 - 0.055, Sites.SWITCH_SIZE.z - 0.095)
	pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box.add_child(pip)
	levers.append({"circuit": row[0], "at": row[1], "lever": lever, "pip": pip})


## The real weapon, upright with its stock on the shelf.
func _stand_gun(k: int) -> void:
	var rack := Sites.stood(Sites.RACK, Sites.RACK_YAW)
	var kind := Sites.RACK_GUNS[k]
	var holder := Node3D.new()
	holder.name = "Rack_" + kind
	var gun := Display.model(kind)
	holder.add_child(gun)
	Display.upright(gun)
	holder.transform = rack * Transform3D(Basis.IDENTITY, Vector3(Sites.rack_x(k) + Sites.RACK_BORE, Sites.RACK_SHELF, 0.26))
	add_child(holder)
	slots.append({"kind": kind, "at": holder.position, "gun": holder, "left": 0.0})


## Put the lockers and toolboxes with all the others of this world, whose space is world metres.
func furnish(no_fake: Node3D) -> void:
	for row in Sites.CONTAINERS:
		var box := Searchable.new()
		box.setup(Searchable.Kind.TOOLBOX if row[0] else Searchable.Kind.LOCKER, &"", Sites.HUB + row[1], deg_to_rad(row[2]))
		no_fake.add_child(box)
		_no_shadows(box)
		# The floor down here never has to be waited for.
		box.ground(Sites.HUB + row[1])
		no_fake.containers.append(box)
		containers.append(box)


func _process(delta: float) -> void:
	for slot in slots:
		if slot["left"] > 0.0:
			slot["left"] = maxf(slot["left"] - delta, 0.0)


## Every frame that the player is down here, `here` from the middle of the hub's floor or infinite.
func mind(here: Vector3) -> void:
	for slot in slots:
		if not slot["gun"].visible and slot["left"] <= 0.0 and here.distance_to(slot["at"]) > RESTOCK_CLEAR:
			slot["gun"].show()


# The key

## [target, score]: what the key is for and how well it suits, by the measure of
## no_fake_props.gd. Less is better.
func best(here: Vector3, ahead: Vector3) -> Array:
	var found := [{}, INF]
	# An empty place on the rack still counts, so a second press never takes the weapon beside it.
	for row in slots:
		_weigh(found, row, row["at"], REACH, here, ahead)
	if found[0].has("gun") and not found[0]["gun"].visible:
		found = [{}, INF]
	for row in levers:
		_weigh(found, row, row["at"], REACH, here, ahead)
	var bank := Sites.stood(Sites.BANK, Sites.BANK_YAW)
	_weigh(found, {"bank": true}, bank * Vector3(clampf((bank.affine_inverse() * here).x, -1.2, 1.4), 0, 0.2), BOARD_REACH, here, ahead)
	for row in Sites.BOARDS:
		var frame := Sites.stood(row[0], row[1])
		var over := frame.affine_inverse() * here
		var half := Sites.BOARD.x * 0.5 - 0.3
		_weigh(found, {"board": true}, frame * Vector3(clampf(over.x, -half, half), 0, 0), BOARD_REACH, here, ahead)
	return found


static func _weigh(found: Array, row: Dictionary, at: Vector3, reach: float, here: Vector3, ahead: Vector3) -> void:
	var way := (at - here).slide(Vector3.UP)
	var gap := way.length()
	if gap > reach or here.y > 1.5:
		return
	var score := gap - (ahead.dot(way / gap) if gap > 0.1 else 0.0)
	if score < found[1]:
		found[0] = row
		found[1] = score


## [words, tint, detail] for the prompt.
func words_for(row: Dictionary, player: CharacterBody3D) -> Array:
	if row.has("board"):
		return ["Read the Map", AMBER, ""]
	if row.has("bank"):
		var held := "In your account: %s. " % MoneyKey.words(account)
		if carried != Vector2i.ZERO:
			return ["Put %s in the Bank" % MoneyKey.words(carried), AMBER, held + ("Hold to take some with you" if account != Vector2i.ZERO else "It is always safe here")]
		if account != Vector2i.ZERO:
			return ["Hold to Take Money With You", AMBER, held + "What you carry drops if you die"]
		return ["Bank", AMBER, "Bring Cash and Scrap here. What is on you drops if you die"]
	if row.has("circuit"):
		return ["%s: Switch %s" % [title_of(row["circuit"]), "Off" if lights.is_on(row["circuit"]) else "On"], AMBER, ""]
	var kind: String = row["kind"]
	var owned: bool = kind in player.owned_weapons
	return ["%s %s" % ["Restock" if owned else "Take", Weapons.spec(kind)["label"]], Rarity.color_of(player.loot_rarity_of(kind) if owned else 0), "Starter gear"]


static func title_of(circuit: StringName) -> String:
	match circuit:
		&"bunks":
			return "Bunk Lights"
		&"chamber":
			return "Chamber Lights"
		&"exits":
			return "Exit Lights"
		_:
			return "Warning Lamps"


func flip(row: Dictionary) -> void:
	lights.flip(row["circuit"])
	used.emit("switch", row["at"])
	_show_levers()


func _show_levers() -> void:
	for row in levers:
		var on := lights.is_on(row["circuit"])
		row["pip"].material_override = _pips[int(on)]
		var to := -THROW if on else THROW
		if is_inside_tree():
			create_tween().tween_property(row["lever"], "rotation:x", to, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			row["lever"].rotation.x = to


## Someone who has one already gets it loaded and keeps the better one of the two.
func take(row: Dictionary, player: CharacterBody3D) -> void:
	if not row["gun"].visible:
		return
	var kind: String = row["kind"]
	row["gun"].hide()
	row["left"] = RESTOCK_SECONDS
	if player.has_method("act"):
		player.act("loot")
	player.take_weapon(kind, player.loot_rarity_of(kind))
	used.emit("weapon", row["at"])
	said.emit("Equipped %s" % Weapons.spec(kind)["label"], AMBER)


static func clear() -> void:
	_pips.clear()
