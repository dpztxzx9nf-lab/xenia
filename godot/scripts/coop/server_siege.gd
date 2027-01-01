extends Node3D
## The planks and steel panels of a shared world, for the server that runs its infected. They have to
## beat a barricade down here before they come through it, and everybody hears of every board. What
## the players do to one comes from their games, see siege_desk.gd.

const Desk := preload("res://scripts/coop/siege_desk.gd")
const Planks := preload("res://scripts/siege_tactics/plank_barricade.gd")
const Steel := preload("res://scripts/siege_tactics/wall_reinforcement.gd")
const Soft := preload("res://scripts/siege_tactics/soft_walls.gd")

var zone: Node3D
var desk := Desk.new()
var tell: Callable  # Takes a message for everybody.
var standing: Dictionary[String, Node3D] = {}


func setup(ground: Node3D, say: Callable, houses: Array) -> void:
	name = "ServerSiege"
	zone = ground
	tell = say
	for house: Node3D in houses:
		Soft.mark(house)


func _ready() -> void:
	global_transform = zone.global_transform


## Gives what the others have to hear, or nothing.
func hear(from: int, here: Vector3, data: Dictionary) -> Dictionary:
	var word := desk.hear(from, here, data, Time.get_ticks_msec() * 0.001)
	if not word.is_empty():
		_do(word)
	return word


func forget(who: int) -> void:
	for word in desk.forget(who):
		_do(word)
		_say(word)


func _say(word: Dictionary) -> void:
	tell.call(word.merged({"op": Desk.OP, "id": 0}))


func _do(word: Dictionary) -> void:
	var key := Desk.key_of(word["o"], word["n"])
	var had: Variant = standing.get(key)
	var piece: Node3D = had if is_instance_valid(had) and not had.is_queued_for_deletion() else null
	match word["w"]:
		Desk.What.PUT:
			if piece == null:
				_raise(key, word)
		Desk.What.BOARD:
			if piece is Planks:
				piece.lose(word["i"])
		Desk.What.GONE:
			standing.erase(key)
			if piece:
				piece.take_down()
		Desk.What.BLAST:
			if word["h"]:
				var at := to_global(Desk.spot_of(word))
				var wall := Soft.find(self, at)
				if wall and wall.is_in_group(Soft.BOARDS):
					Soft.drop_boards(wall)
				elif wall:
					Soft.cut(wall as StaticBody3D, at)


func _raise(key: String, word: Dictionary) -> void:
	var piece: Node3D
	match word["k"]:
		Desk.Piece.PLANKS:
			piece = Planks.new()
			piece.plank_broken.connect(_on_plank_broken.bind(key))
			piece.shattered.connect(_on_shattered.bind(key))
		Desk.Piece.STEEL:
			piece = Steel.new()
		_:
			return  # The infected care about neither charges nor cameras.
	piece.setup(Vector2(word["s"][0], word["s"][1]))
	piece.transform = Transform3D(Basis(Vector3.UP, word["y"]), Desk.spot_of(word))
	add_child(piece)
	standing[key] = piece
	if piece is Planks:
		for i in Desk.BOARDS:
			if int(word["b"]) & 1 << i:
				piece.lose(i)


# An infected did it. What a player breaks is broken by lose() and take_down(), which say nothing.
func _on_plank_broken(_wall: Node3D, index: int, key: String) -> void:
	_note(key, Desk.What.BOARD, index)


func _on_shattered(_wall: Node3D, key: String) -> void:
	_note(key, Desk.What.GONE, Desk.Why.BROKEN)
	standing.erase(key)


func _note(key: String, what: int, index: int) -> void:
	if desk.rows.has(key):
		var word := {"w": what, "o": desk.rows[key]["o"], "n": desk.rows[key]["n"], "i": index, "v": [0.0, 0.0, 0.0]}
		if desk.note(word):
			_say(word)
