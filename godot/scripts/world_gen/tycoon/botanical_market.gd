extends RefCounted
## The botanical page of the Town Plaza Trading Post: crops for Scrap, and Scrap for a larger
## greenhouse. trading_post.gd shows these rows and hands back the one that was chosen.

const Crops := preload("res://scripts/world_gen/tycoon/botanical_crops.gd")

const PAGE := "botany"
const BACK := "botany_back"
const SELL := "sell_"
const UPGRADE := "botany_upgrade"
const DOOR := {"id": PAGE, "label": "Sell Harvest", "price": 0, "line": "Sell Harvest / Greenhouse Upgrades"}

var keeper: Node3D  # base_greenhouse.gd


func _init(greenhouses: Node3D) -> void:
	keeper = greenhouses


static func owns(id: String) -> bool:
	return id in [PAGE, BACK, UPGRADE] or id.begins_with(SELL)


## `line` is what the row says, and `off` that it cannot be chosen.
func rows(scrap: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for id in Crops.IDS:
		var have: int = keeper.satchel.crops[id]
		var each: int = Crops.CROPS[id]["price"]
		var line := "Sell %d %s    +%d scrap" % [have, Crops.label(id), have * each] if have > 0 else "%s    %d scrap each" % [Crops.label(id), each]
		found.append({"id": SELL + id, "label": Crops.label(id), "price": 0, "line": line, "off": have < 1})
	var i: int = keeper.next_upgrade()
	if i >= 0:
		var cost: int = keeper.upgrade_cost(i)
		found.append({"id": UPGRADE, "label": "Greenhouse", "price": cost, "line": "Greenhouse Tier %d: %s    %d scrap" % [keeper.units[i].tier + 1, keeper.base_name(i), cost], "off": scrap < cost})
	else:
		found.append({"id": UPGRADE, "label": "Greenhouse", "price": 0, "line": "Greenhouse upgrades: claim a base first" if not keeper.holds_any() else "Every greenhouse is at the top tier", "off": true})
	found.append({"id": BACK, "label": "Back", "price": 0, "line": "Back to supplies"})
	return found


## All of one crop. Says how much Scrap it made.
func sell(id: String, shop: Node) -> int:
	var have: int = keeper.satchel.crops.get(id, 0)
	if have < 1 or not keeper.satchel.take_crops(id, have):
		return 0
	var paid: int = have * int(Crops.CROPS[id]["price"])
	shop.earn(paid, Crops.label(id))
	keeper.save()
	return paid


## "" when it went through, or why it did not.
func trade(id: String, shop: Node) -> String:
	if id == UPGRADE:
		return keeper.upgrade(keeper.next_upgrade())
	return "" if sell(id.trim_prefix(SELL), shop) > 0 else "Nothing of that to sell"
