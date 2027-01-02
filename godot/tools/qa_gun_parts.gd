extends "res://tools/qa_money.gd"
## Gunsmith parts as things in the open world: what a found gun has on it, that the parts travel
## with a gun wherever it goes, that nobody loses an old build, and the Gunsmith at a base.
## XDG_DATA_HOME=<a throwaway folder> godot --headless --path godot res://tools/qa_gun_parts.tscn -- --no-signin
## With --shots=<folder>, and a screen, it also takes pictures of the Gunsmith at the base.

const GunFind := preload("res://scripts/world_gen/gun_find.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Glass := preload("res://scripts/hud/glass.gd")


func _file(id: String) -> String:
	return "user://qa_gun_parts_%s.json" % id


func _ready() -> void:
	Engine.max_fps = 0
	# Without a graphics card, every picture that nobody keeps costs time. This needs --fixed-fps.
	RenderingServer.render_loop_enabled = not _shooting()
	_clean_up()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DevMode.SAVE_PATH))
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	_check_list()
	_check_finds()
	_check_old_saves()
	await _start()
	clear_all()
	await ticks(40)
	if _shooting():
		p.player.take_weapon("ak", 1, ["tactical", "stubby"])
	else:
		_check_travel()
	_check_trade()
	await _check_bench()
	p.queue_free()
	await ticks(5)
	ok("the menu's builds are back after the world", not WeaponBuild.in_field and WeaponBuild.current("m4")["muzzle"] == "suppressor")
	_clean_up()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DevMode.SAVE_PATH))
	print("%s  qa_gun_parts  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _check_list() -> void:
	var parts := GunParts.all()
	ok("there are forty-five loose parts", parts.size() == 45, parts.size())
	ok("each is an item with a name", parts.all(func(part: String) -> bool: return Trunk.ITEMS.has(GunParts.item_of(part))))
	var items: Array = Trunk.ITEMS.keys().filter(func(id: String) -> bool: return id.begins_with(GunParts.PREFIX))
	ok("and there is no item for a part that is gone", items.all(GunParts.is_item), items.size())
	ok("each has a picture", parts.all(func(part: String) -> bool: return Glass.picture(GunParts.item_of(part)) != null))
	var useless := parts.filter(func(part: String) -> bool: return not WeaponBuild.weapons().any(func(kind: String) -> bool: return GunParts.fits(kind, part)))
	ok("each fits some gun", useless.is_empty(), useless)
	var silent := parts.filter(func(part: String) -> bool: return GunParts.effect_words(part) == "")
	ok("each but the window magazine does something", silent.all(func(part: String) -> bool: return part in ["window", "light"]), silent)


func _check_finds() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var bare := 0
	var most := 0
	var wrong := 0
	var seen := {}
	for i in 3000:
		var kind: String = WeaponBuild.weapons()[i % WeaponBuild.weapons().size()]
		var on := GunFind.roll(kind, dice)
		bare += int(on.is_empty())
		most = maxi(most, on.size())
		wrong += int(GunParts.clean(kind, on) != on)
		for part: String in on:
			seen[part] = true
	ok("about four guns in ten are bare", absf(bare / 3000.0 - GunFind.BARE) < 0.04, bare)
	ok("the others have up to four parts that fit", most == 4 and wrong == 0, [most, wrong])
	ok("every part turns up on a gun", seen.size() == 44, seen.size())
	ok("a thing with no parts to fit stays as it is", GunFind.roll("crowbar", dice) == [])
	var row := GunFind.dress(["gun", 1, "m4", 2, ["holo"]])
	ok("a gun that has its parts keeps them", row == ["gun", 1, "m4", 2, ["holo"]], row)
	ok("every find is dressed once", Spill.split([["gun", 1, "m4", 2]])[0].size() == 5)
	var loose := {}
	for i in 2000:
		loose[GunFind.loose(dice)] = true
	ok("every part can be found loose", loose.size() == 44 and loose.keys().all(GunParts.is_item), loose.size())


## Somebody who played before guns had parts of their own.
func _check_old_saves() -> void:
	for row: Array in [["m4", "muzzle", "suppressor"], ["m4", "optic", "red_dot"], ["glock", "magazine", "extended"], ["ak", "stock", "tactical"]]:
		WeaponBuild.apply_part(row[0], row[1], row[2])
	var old := ConfigFile.new()
	old.set_value("loadout", "looted", PackedStringArray(["m4"]))
	old.set_value("loadout", "tiers", {"m4": 3})
	old.save(DevMode.SAVE_PATH)
	DevMode._loaded = false
	DevMode.load_saved()
	ok("a gun that was carried keeps what was fitted to it", GunParts.on("m4") == ["red_dot", "suppressor"], GunParts.on("m4"))
	ok("so does the first pistol", GunParts.on("glock") == ["extended"], GunParts.on("glock"))
	ok("and one that was put away", GunParts.in_row("ak", {"weapon": "ak"}) == ["tactical"], GunParts.in_row("ak", {}))
	# Lockers and trunks are the first thing that is read when the game has just been started.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DevMode.SAVE_PATH))
	old.save(DevMode.SAVE_PATH)
	DevMode._loaded = false
	GunParts.first = {}
	ok("also when a trunk is read before anything else", Trunk.checked({"id": "weapon", "n": 1, "weapon": "ak", "rarity": 0}).get("parts") == ["tactical"], GunParts.first)
	WeaponBuild.apply_part("ak", "stock", "standard")
	DevMode._loaded = false
	GunParts.first = {}
	DevMode.load_saved()
	ok("also after the menu's build has changed and the game was closed", GunParts.in_row("ak", {}) == ["tactical"] and GunParts.on("m4") == ["red_dot", "suppressor"], GunParts.first)
	ok("the menu keeps every build", WeaponBuild.saved("m4")["muzzle"] == "suppressor" and WeaponBuild.saved("m4")["optic"] == "red_dot")


func _check_travel() -> void:
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	ok("out in the world the gun has its own parts", WeaponBuild.in_field and WeaponBuild.suppressed("m4"))
	p.player.take_weapon("scar", 1, ["holo", "drum", "nonsense", "compensator"])
	ok("a found gun comes with what is on it, if that fits", GunParts.on("scar") == GunParts.clean("scar", ["holo", "drum", "compensator"]) and not GunParts.on("scar").is_empty(), GunParts.on("scar"))
	var on: Array = GunParts.on("scar").duplicate()
	p.player.take_weapon("scar", 2, ["brake"])
	ok("the parts of a second one go into the pack", GunParts.on("scar") == on and pack.count("part_brake") == 1, GunParts.on("scar"))
	ok("a part goes on out of the pack", GunParts.fit("scar", "brake", pack) and GunParts.at("scar", "muzzle") == "brake" and pack.count("part_brake") == 0)
	ok("and what was there comes back", pack.count("part_compensator") == 1)
	ok("one that is not there cannot be fitted", not GunParts.fit("scar", "brake", pack) and not GunParts.fit("scar", "heavy_can", pack))
	p.player._ammo["scar"]["mag"] = p.player.mag_capacity("scar")
	var rounds: int = p.player._ammo["scar"]["mag"] + p.player._ammo["scar"]["reserve"]
	var held: int = p.player._ammo["scar"]["mag"]
	if GunParts.at("scar", "magazine") == "":
		pack.add("part_extended")
		GunParts.fit("scar", "extended", pack)
		p.player._ammo["scar"]["mag"] = p.player.mag_capacity("scar")
		rounds += p.player._ammo["scar"]["mag"] - held
		held = p.player._ammo["scar"]["mag"]
	GunParts.take_off("scar", "magazine")
	ok("no round is lost with the larger magazine", p.player._ammo["scar"]["mag"] < held and p.player._ammo["scar"]["mag"] + p.player._ammo["scar"]["reserve"] == rounds, [held, p.player._ammo["scar"]])
	on = GunParts.on("scar").duplicate()
	p.player.equip_weapon("scar")
	ok("the stash takes the gun", p.stash.bank_held() and "scar" not in p.player.owned_weapons and not WeaponBuild.field.has("scar"))
	p.stash.save_stash()
	p.stash.load_stash()
	ok("and gives it back as it was", p.stash.withdraw(p.stash.stash.size() - 1) and GunParts.on("scar") == on, GunParts.on("scar"))
	p.stash.stash.append({"weapon": "scar", "rarity": 0, "mag": 99, "reserve": 10, "parts": ["drum"]})
	p.stash.withdraw(p.stash.stash.size() - 1)
	var full: int = p.player.mag_capacity("scar")
	ok("rounds from a larger magazine go to the spare ones", p.player._ammo["scar"]["mag"] == full and p.player._ammo["scar"]["reserve"] == 109 - full and pack.count("part_drum") > 0, p.player._ammo["scar"])
	var boot := Trunk.new(6)
	p.player.equip_weapon("scar")
	ok("so does a trunk", p.logistics.stow_weapon(boot))
	var kept := Trunk.new(6)
	kept.load_rows(JSON.parse_string(JSON.stringify(boot.pack_rows())))
	p.player.equip_weapon("glock")
	ok("also when it was saved in between", p.logistics._take_weapon(kept, 0) and GunParts.on("scar") == on, GunParts.on("scar"))
	var kit: Dictionary = JSON.parse_string(JSON.stringify(p.dropped_kits.snapshot_kit()))
	p.player.drop_weapon("scar")
	p.player.drop_weapon("m4")
	p.dropped_kits._grant_kit(kit)
	ok("a dropped kit has them as well", GunParts.on("scar") == on and GunParts.on("m4") == ["red_dot", "suppressor"], [GunParts.on("scar"), GunParts.on("m4")])
	var lying: Node3D = p.loot.drop_weapon(p.player.global_position, "ak", 1, ["tactical", "stubby"])
	ok("one on the ground shows its parts", lying.fitted == ["tactical", "stubby"] and lying.find_children("*Stubby*", "", true, false).size() + lying.find_children("*Grip*", "", true, false).size() > 0, lying.fitted)
	lying.queue_free()
	pack.slots.clear()
	while pack.room_for({"id": "salvage", "n": 1}) > 0:
		pack.add("salvage")
	GunParts.pocket(["holo"])
	ok("with a full pack a part lies at the player's feet", p.logistics.supplies.supplies.any(func(one: Node) -> bool: return one.item == "part_holo"), pack.used())
	pack.slots.clear()
	# A second gun of a kind that is carried, with a larger magazine, out of a trunk.
	boot = Trunk.new(6)
	boot.put(Trunk.checked({"id": "weapon", "n": 1, "weapon": "scar", "rarity": 0, "mag": 99, "reserve": 10, "parts": ["drum"]}))
	p.player.equip_weapon("glock")
	p.player._ammo["scar"]["reserve"] = 0
	ok("rounds from a trunk gun's larger magazine are kept too", p.logistics._take_weapon(boot, 0) and p.player._ammo["scar"]["mag"] == full and p.player._ammo["scar"]["reserve"] == 109 - full and pack.count("part_drum") == 1, [p.player._ammo["scar"], pack.slots])
	# The same out of the backpack, by hand.
	pack.slots.clear()
	pack.put(Trunk.checked({"id": "weapon", "n": 1, "weapon": "scar", "rarity": 0, "mag": 5, "reserve": 10, "parts": ["brake", "holo"]}))
	var bag: RefCounted = p.hud.kit.bag
	bag.sync()
	p.player.equip_weapon("scar")
	ok("nor are the parts of one that is taken out of the backpack", bag._equip_gun(0) and GunParts.on("scar") == on and pack.count("part_brake") == 1 and pack.count("part_holo") == 1 and pack.count("weapon") == 0, pack.slots)
	# Put down out of the backpack sheet, and taken up again.
	ok("a gun that is put down", bag.drop_gun("scar") and "scar" not in p.player.owned_weapons)
	var laid: Node3D = p.loot.loose.back()
	ok("lies there with its parts", laid.weapon == "scar" and laid.fitted == on, laid.fitted)
	ok("and comes back with them", p.loot.take(laid) and GunParts.on("scar") == on, GunParts.on("scar"))
	# A kit whose pack was full, with a gun of a kind that is carried again by now.
	pack.slots.clear()
	while pack.room_for({"id": "salvage", "n": 1}) > 0:
		pack.add("salvage")
	var most: int = pack.count("salvage")
	var packed: Array = pack.pack_rows()
	pack.slots.clear()
	p.dropped_kits._grant_kit({"weapons": [{"kind": "scar", "rarity": 0, "mag": 99, "reserve": 10, "parts": ["tactical"]}], "pack": packed})
	ok("a full kit comes back whole, and the parts of its gun lie at the feet", pack.count("salvage") == most and p.logistics.supplies.supplies.any(func(one: Node) -> bool: return one.item == "part_tactical"), [pack.count("salvage"), most])
	ok("with the rounds its magazine held", p.player._ammo["scar"]["mag"] == p.player.mag_capacity("scar") and p.player._ammo["scar"]["mag"] + p.player._ammo["scar"]["reserve"] == 109, p.player._ammo["scar"])
	pack.slots.clear()
	DevMode._loaded = false
	WeaponBuild.field = {}
	DevMode.load_saved()
	ok("the next start has the same guns", GunParts.on("scar") == on and GunParts.on("m4") == ["red_dot", "suppressor"], WeaponBuild.field)


func _check_trade() -> void:
	var bag := preload("res://scripts/trade/trade_bag.gd").new(p, p.player)
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	pack.add("part_holo", 2)
	p.player.take_weapon("ak", 1)
	WeaponBuild.set_field("ak", [])
	var bare: float = bag.about("gun:ak")["worth"]
	WeaponBuild.set_field("ak", ["holo", "suppressor"])
	ok("a trader gives more for a gun with parts on it", bag.about("gun:ak")["worth"] == bare + 2 * bag.LOOSE and "2 parts" in bag.about("gun:ak")["detail"], bag.about("gun:ak"))
	var shown: Array = bag.rows().filter(func(row: Dictionary) -> bool: return row["id"] == "pack:part_holo")
	ok("loose parts can be traded", shown.size() == 1 and shown[0]["n"] == 2 and shown[0]["detail"] != "" and bag.take("pack:part_holo", 1) and pack.count("part_holo") == 1, shown)
	ok("the parts go with the gun", bag.take("gun:ak", 1) and GunParts.on("ak") == [] and pack.count("part_holo") == 1 and pack.count("part_suppressor") == 0, WeaponBuild.field)
	bag.give("gun:ak", 1)
	ok("one from a trader is bare", GunParts.on("ak") == [], WeaponBuild.field)
	p.player.drop_weapon("ak")


func _check_bench() -> void:
	var bases: Node3D = p.player_bases
	var purse: Node = p.trading
	var pack: RefCounted = p.logistics.pack
	ok("a base goes up", bases.plant_core(_surface()), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	put(bases.core_at() + Vector3(5.6, 0.2, 0))
	await ticks(30)
	purse.add_hardware(300)
	purse.add_scrap(600)
	ok("with a Gunsmith", bases.place_or_upgrade("gunsmith", 0), bases.last_error)
	p.player.equip_weapon("m4")
	pack.slots.clear()
	for part: String in ["lpvo", "brake", "brake", "drum", "stubby", "red_laser", "choke"]:
		pack.add(GunParts.item_of(part))
	put(bases.core_at() + bases.Catalog.bay_offset(0).rotated(Vector3.UP, bases._yaw) + Vector3.UP * 0.1)
	await ticks(20)
	ok("the gunsmith itself asks for the key", await Facing.about(p, "Use Gunsmith Bay"), bases.prompt.offered())
	await hold_key(0.05)
	await ticks(4)
	var bench: CanvasLayer = bases.overlay
	if _shooting():  # The key is timed by the clock, which does not run as usual then.
		bench.open_for(p.player)
	ok("a tap opens it with the gun in hand", bench.is_open() and bench.kind == "m4" and p.player.overlay_locked, [bench.kind, bases.prompt.offered(), p.player.overlay_locked, bench.guns_of(p.player)])
	if not bench.is_open():
		return
	var studio: Node3D = bench.studio
	ok("only what is carried is on the rack", studio._weapon_buttons.size() == bench.guns_of(p.player).size() and studio._weapon_buttons.size() >= 2, studio._weapon_buttons.keys())
	await _shot("base_1")
	studio._select_category("muzzle")
	var ids: Array = studio._shelf.cards().map(func(card: Button) -> String: return String(card.name))
	ok("only carried parts that fit are on the shelf", ids == ["flash_hider", "suppressor", "brake"], ids)
	studio._pick_part("brake")
	ok("a part goes from the pack onto the gun", GunParts.at("m4", "muzzle") == "brake" and pack.count("part_brake") == 1 and pack.count("part_suppressor") == 1)
	ok("the gun in hand has it at once", WeaponBuild.compensated("m4"))
	studio._pick_part("flash_hider")
	ok("taking it off puts it back into the pack", GunParts.at("m4", "muzzle") == "" and pack.count("part_brake") == 2)
	ok("the menu's own build stays", WeaponBuild.saved("m4")["muzzle"] == "suppressor")
	studio._select_category("optic")
	studio._pick_part("lpvo")
	studio._select_category("magazine")
	studio._pick_part("drum")
	for i in 60:
		await get_tree().process_frame
	await _shot("base_2")
	studio._select_category("underbarrel")
	studio._shelf.looked.emit("stubby")
	await _shot("base_3")
	p.player.hurt.emit(4.0, false)
	for i in 3:
		await get_tree().process_frame
	ok("a hit closes it", not bench.is_open() and not p.player.overlay_locked)
	WeaponBuild.bench = "m4"
	p.player.equip_weapon("scar")
	ok("it opens with the gun in hand, whatever was last open in the menu", bench.open_for(p.player) and bench.kind == "scar", bench.kind)
	bench.studio._show_weapon("m4")
	bench.studio.mods_wanted.emit()
	ok("the blueprint mods are those of the gun that is looked at", bases.mod_bench.is_open() and bases.mod_bench.kind == "m4" and not bench.is_open(), bases.mod_bench.kind)
	bases.mod_bench.parts_wanted.emit()
	ok("and the way back leads to it again", bench.is_open() and bench.kind == "m4" and not bases.mod_bench.is_open(), bench.kind)
	bench.close()
	p.player.equip_weapon("crowbar")
	p.player.owned_weapons.assign(["crowbar"])
	ok("without a gun it stays shut", not bench.open_for(p.player))


func _shooting() -> bool:
	return Array(OS.get_cmdline_user_args()).any(func(word: String) -> bool: return word.begins_with("--shots="))


func _shot(title: String) -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--shots="):
			RenderingServer.render_loop_enabled = true
			for i in 4:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [word.trim_prefix("--shots="), title])
			RenderingServer.render_loop_enabled = false
