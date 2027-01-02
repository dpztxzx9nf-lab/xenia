extends RefCounted
## How yard pieces look and what of them is solid. Lights are real lamps: they switch, and a
## shot can put them out. Traps are the things they look like.

const Yard := preload("res://scripts/player_bases/base_yard.gd")
const Look := preload("res://scripts/player_bases/player_base_mesh.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Ground := preload("res://scripts/player_bases/player_base_ground.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Part := preload("res://scripts/player_bases/base_part.gd")

const LIGHTS_MOST := 6  # Omni lights one compound may keep on at once.


static func raise_all(ground: Ground, yard: Array, trim: Color, accent: Color, paint: Color, keeper: Node3D, lamps_on: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "YardKit"
	var lit := 0
	for i in yard.size():
		var row: Dictionary = yard[i]
		var slot: Array = Yard.slot_at(int(row["slot"]))
		var piece := raise_one(String(row["kind"]), trim, accent, paint, keeper, Yard.part_of(i), int(row.get("worn", 0)), row.get("on") != false, String(row.get("text", "")), lamps_on)
		piece.position = slot[0]
		piece.position.y = ground.height(slot[0].x, slot[0].z)
		piece.rotation.y = slot[1]
		piece.set_meta(&"yard", i)
		root.add_child(piece)
		if String(row["kind"]) in Yard.LIGHTS and row.get("on") != false and int(row.get("worn", 0)) < 100:
			lit += 1
			if lit > LIGHTS_MOST:
				var lamp := piece.get_node_or_null("Lamp")
				if lamp:
					lamp.visible = false
					lamp.set_meta(&"capped", true)
	return root


static func raise_shape(ground: Ground, shape: int, gate_side: int, trim: Color, keeper: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "WallShape"
	if shape <= 0:
		return root
	if shape == 1:
		for side in 4:
			var turn := side * PI * 0.5
			var at := Vector3(Catalog.COMPOUND - 0.4, 0.0, Catalog.COMPOUND - 0.4).rotated(Vector3.UP, turn)
			at.y = ground.height(at.x, at.z)
			var panel := _panel(trim, keeper, "w%d" % (side * 7 + 3), 2.4, 2.2)
			panel.position = at
			panel.rotation.y = turn + PI * 0.25
			root.add_child(panel)
	else:
		var turn := gate_side * PI * 0.5
		for x: float in [-4.6, 4.6]:
			var at := Vector3(x, 0.0, Catalog.COMPOUND + 2.1).rotated(Vector3.UP, turn)
			at.y = ground.height(at.x, at.z)
			var panel := _panel(trim, keeper, "w%d" % (gate_side * 7 + Catalog.GATE), 3.2, 2.4)
			panel.position = at
			panel.rotation.y = turn
			root.add_child(panel)
	return root


static func raise_one(kind: String, trim: Color, accent: Color, paint: Color, keeper: Node3D, key: String, worn: int, on: bool, text: String, lamps_on := true) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize()
	var dead := worn >= 100
	match kind:
		"turret":
			Look._stand(root, "yturret|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_turret(kit, trim, accent))
			_solid(root, keeper, key, Vector3(0.7, 2.4, 0.7), Vector3(0, 1.2, 0))
		"spikes":
			Look._stand(root, "yspikes", _draw_spikes, false)
		"wire":
			Look._stand(root, "ywire", _draw_wire, false)
		"propane":
			Look._stand(root, "ypropane|%s" % ("dead" if dead else "live"), func(kit: Kit) -> void: _draw_propane(kit, dead))
			_solid(root, keeper, key, Vector3(0.7, 0.55, 1.15), Vector3(0, 0.28, 0))
		"flood":
			Look._stand(root, "yflood|%s" % trim.to_html(), func(kit: Kit) -> void: _draw_flood(kit, trim, on and not dead))
			_solid(root, keeper, key, Vector3(0.28, 4.2, 0.28), Vector3(0, 2.1, 0))
			if on and not dead and not Look.solids_only:
				_lamp(root, Vector3(0, 3.9, 0.35), 11.0, 42.0, true)
				root.get_node(^"Lamp").visible = lamps_on
		"wall":
			if dead:
				Look._stand(root, "ywalldead", _draw_fallen, false)
			else:
				root.add_child(_panel(trim, keeper, key, 3.4, 2.3))
		"corner":
			if dead:
				Look._stand(root, "ywalldead", _draw_fallen, false)
			else:
				var a := _panel(trim, keeper, key, 2.2, 2.2)
				a.rotation.y = 0.4
				root.add_child(a)
				var b := _panel(trim, keeper, key, 2.2, 2.2)
				b.rotation.y = -0.4
				root.add_child(b)
		"sign":
			Look._stand(root, "ysign|%s" % paint.to_html(), func(kit: Kit) -> void: _draw_sign(kit, paint))
			_solid(root, keeper, key, Vector3(1.1, 1.6, 0.12), Vector3(0, 0.9, 0))
			if text != "" and not Look.solids_only:
				var letters := Label3D.new()
				letters.text = text
				letters.font_size = 48
				letters.pixel_size = 0.0045
				letters.modulate = Color("F4EBD4")
				letters.position = Vector3(0, 1.15, 0.08)
				letters.visibility_range_end = 32.0
				root.add_child(letters)
		"flag":
			Look._stand(root, "yflag|%s|%s" % [paint.to_html(), accent.to_html()], func(kit: Kit) -> void: _draw_flag(kit, paint, accent))
			_solid(root, keeper, key, Vector3(0.16, 3.2, 0.16), Vector3(0, 1.6, 0))
		"lamp":
			Look._stand(root, "ylamp|%s" % ("on" if on and not dead else "off"), func(kit: Kit) -> void: _draw_lamp_post(kit, on and not dead))
			_solid(root, keeper, key, Vector3(0.18, 2.4, 0.18), Vector3(0, 1.2, 0))
			if on and not dead and not Look.solids_only:
				_lamp(root, Vector3(0, 2.25, 0), 7.5, 0.0, false)
				root.get_node(^"Lamp").visible = lamps_on
		"bench":
			Look._stand(root, "ybench|%s" % paint.to_html(), func(kit: Kit) -> void: _draw_bench(kit, paint))
			_solid(root, keeper, key, Vector3(1.5, 0.55, 0.5), Vector3(0, 0.28, 0))
		"crate":
			Look._stand(root, "ycrate", _draw_crate)
			_solid(root, keeper, key, Vector3(0.7, 0.7, 0.7), Vector3(0, 0.35, 0))
		"table":
			Look._stand(root, "ytable|%s" % paint.to_html(), func(kit: Kit) -> void: _draw_table(kit, paint))
			_solid(root, keeper, key, Vector3(1.3, 0.8, 0.8), Vector3(0, 0.4, 0))
		"cot":
			Look._stand(root, "ycot", _draw_cot)
			_solid(root, keeper, key, Vector3(1.8, 0.4, 0.8), Vector3(0, 0.2, 0))
	if dead and kind in Yard.LIGHTS:
		root.set_meta(&"shot_out", true)
	return root


static func _panel(trim: Color, keeper: Node3D, key: String, wide: float, tall: float) -> Node3D:
	var root := Node3D.new()
	Look._stand(root, "ywall|%s|%.1f" % [trim.to_html(), wide], func(kit: Kit) -> void: _draw_wall(kit, trim, wide, tall))
	_solid(root, keeper, key, Vector3(wide, tall + Look.DEEP, 0.22), Vector3(0, (tall - Look.DEEP) * 0.5, 0))
	return root


static func _solid(root: Node3D, keeper: Node3D, key: String, size: Vector3, at: Vector3) -> void:
	var body := Look._body(root, "metal", keeper if key != "" else null, key)
	Look._solid(body, size, at)


static func _lamp(root: Node3D, at: Vector3, energy: float, angle: float, spot: bool) -> void:
	if spot:
		var light := SpotLight3D.new()
		light.name = "Lamp"
		light.position = at
		light.rotation = Vector3(-0.35, PI, 0)
		light.spot_range = 28.0
		light.spot_angle = angle
		light.light_energy = energy
		light.light_color = Color("FFF3D6")
		light.shadow_enabled = false
		root.add_child(light)
	else:
		var light := OmniLight3D.new()
		light.name = "Lamp"
		light.position = at
		light.omni_range = 9.0
		light.light_energy = energy * 0.35
		light.light_color = Color("FFE6B8")
		light.shadow_enabled = false
		root.add_child(light)


static func _draw_turret(kit: Kit, trim: Color, accent: Color) -> void:
	var steel := Look._paint(Look.STEEL)
	var dark := Look._paint(Look.STEEL_DARK)
	kit.box(Vector3(0, 0.08, 0), Vector3(0.7, 0.16, 0.7), Look._paint(Look.CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.03)
	kit.tube(Vector3(0, 0.16, 0), Vector3(0, 2.15, 0), 0.07, steel, 8, 0.05)
	kit.box(Vector3(0, 2.22, 0), Vector3(0.42, 0.18, 0.5), dark, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0, 2.22, 0.1), Vector3(0, 2.22, 0.72), 0.035, steel, 8)
	kit.box(Vector3(0, 2.28, -0.05), Vector3(0.16, 0.08, 0.12), Look._paint(accent), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.16, 1.4, 0), Vector3(0.12, 0.22, 0.18), Look._paint(trim), Basis.IDENTITY, 0.02)


static func _draw_spikes(kit: Kit) -> void:
	var steel := Look._paint(Color("8A9096"))
	var rust := Look._paint(Color("6E5A48"))
	kit.box(Vector3(0, 0.03, 0), Vector3(2.4, 0.06, 0.38), Look._paint(Look.RUBBER), Basis.IDENTITY, 0.0)
	for n in 11:
		var x := -1.05 + n * 0.21
		kit.tube(Vector3(x, 0.05, 0), Vector3(x, 0.16, 0), 0.012, steel if n % 2 == 0 else rust, 4)


static func _draw_wire(kit: Kit) -> void:
	var bright := Look._paint(Color("9AA3AB"))
	var rust := Look._paint(Color("6E5A48"))
	for x: float in [-1.1, 0.0, 1.1]:
		kit.tube(Vector3(x, -0.2, 0), Vector3(x, 0.85, 0), 0.025, rust, 5)
	var before := Vector3.INF
	for n in 28:
		var part := float(n) / 27.0
		var at := Vector3(-1.15 + part * 2.3, 0.48 + sin(n * 0.9) * 0.16, cos(n * 0.9) * 0.16)
		if before.is_finite():
			kit.tube(before, at, 0.01, bright if n % 3 else rust, 3, -1.0, false)
		before = at


static func _draw_propane(kit: Kit, dead: bool) -> void:
	var coat := Look._paint(Color("C45A2A") if not dead else Color("4A4038"))
	kit.tube(Vector3(-0.42, 0.22, 0), Vector3(0.42, 0.22, 0), 0.2, coat, 12)
	kit.tube(Vector3(0.42, 0.22, 0), Vector3(0.55, 0.22, 0), 0.06, Look._paint(Look.STEEL), 8)
	kit.box(Vector3(-0.1, 0.02, 0), Vector3(0.7, 0.06, 0.42), Look._paint(Look.STEEL_DARK), Basis.IDENTITY, 0.01)
	if dead:
		kit.box(Vector3(0.1, 0.22, 0.12), Vector3(0.18, 0.12, 0.08), Look._paint(Look.STEEL_DARK), Basis.IDENTITY, 0.0)


static func _draw_flood(kit: Kit, trim: Color, on: bool) -> void:
	var steel := Look._paint(Look.STEEL)
	kit.box(Vector3(0, 0.08, 0), Vector3(0.4, 0.16, 0.4), Look._paint(Look.CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0, 0.16, 0), Vector3(0, 3.8, 0), 0.05, steel, 8, 0.04)
	kit.box(Vector3(0, 3.95, 0.12), Vector3(0.7, 0.32, 0.18), Look._paint(Look.STEEL_DARK), Basis(Vector3.RIGHT, 0.25), 0.02)
	kit.box(Vector3(0, 1.25, -0.12), Vector3(0.2, 0.28, 0.1), Look._paint(trim), Basis.IDENTITY, 0.02)
	if on:
		kit.batch = "lit"
		kit.box(Vector3(0, 3.95, 0.22), Vector3(0.58, 0.24, 0.03), Color("FFF6DE"), Basis(Vector3.RIGHT, 0.25), 0.0)
		kit.batch = "main"


static func _draw_fallen(kit: Kit) -> void:
	var steel := Look._paint(Look.STEEL_DARK)
	kit.box(Vector3(0, 0.08, 0), Vector3(2.4, 0.12, 0.7), Look._paint(Look.STEEL), Basis(Vector3.UP, 0.2), 0.02)
	kit.box(Vector3(0.4, 0.1, 0.3), Vector3(1.1, 0.08, 0.4), steel, Basis(Vector3.UP, -0.4), 0.02)


static func _draw_wall(kit: Kit, trim: Color, wide: float, tall: float) -> void:
	var steel := Look._paint(Look.STEEL)
	kit.box(Vector3(0, tall * 0.5, 0), Vector3(wide, tall, 0.1), Look._paint(trim), Basis.IDENTITY, 0.02)
	for x: float in [-wide * 0.5, wide * 0.5]:
		kit.box(Vector3(x, (tall + 0.2) * 0.5, 0), Vector3(0.12, tall + 0.2, 0.16), steel, Basis.IDENTITY, 0.01)


static func _draw_sign(kit: Kit, paint: Color) -> void:
	kit.tube(Vector3(0, 0, 0), Vector3(0, 1.45, 0), 0.04, Look._paint(Look.STEEL), 6)
	kit.box(Vector3(0, 1.15, 0), Vector3(1.05, 0.55, 0.06), Look._paint(paint, Surface.Kind.WOOD), Basis.IDENTITY, 0.02)


static func _draw_flag(kit: Kit, paint: Color, accent: Color) -> void:
	kit.tube(Vector3(0, 0, 0), Vector3(0, 3.1, 0), 0.035, Look._paint(Look.STEEL), 6)
	kit.box(Vector3(0.42, 2.7, 0), Vector3(0.8, 0.5, 0.03), Look._paint(paint), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.42, 2.7, 0.02), Vector3(0.18, 0.5, 0.02), Look._paint(accent), Basis.IDENTITY, 0.0)


static func _draw_lamp_post(kit: Kit, on: bool) -> void:
	kit.tube(Vector3(0, 0, 0), Vector3(0, 2.15, 0), 0.035, Look._paint(Look.STEEL), 6)
	kit.box(Vector3(0, 2.22, 0), Vector3(0.22, 0.16, 0.22), Look._paint(Look.STEEL_DARK), Basis.IDENTITY, 0.02)
	if on:
		kit.batch = "lit"
		kit.box(Vector3(0, 2.22, 0), Vector3(0.16, 0.1, 0.16), Color("FFE9C0"), Basis.IDENTITY, 0.0)
		kit.batch = "main"


static func _draw_bench(kit: Kit, paint: Color) -> void:
	var wood := Look._paint(paint, Surface.Kind.WOOD)
	kit.box(Vector3(0, 0.42, 0), Vector3(1.45, 0.08, 0.42), wood, Basis.IDENTITY, 0.015)
	kit.box(Vector3(0, 0.68, -0.18), Vector3(1.45, 0.4, 0.07), wood, Basis.IDENTITY, 0.015)
	for x: float in [-0.58, 0.58]:
		kit.box(Vector3(x, 0.2, 0), Vector3(0.08, 0.4, 0.36), Look._paint(Look.STEEL_DARK), Basis.IDENTITY, 0.01)


static func _draw_crate(kit: Kit) -> void:
	kit.box(Vector3(0, 0.34, 0), Vector3(0.68, 0.68, 0.68), Look._paint(Look.WOOD, Surface.Kind.WOOD), Basis.IDENTITY, 0.02)


static func _draw_table(kit: Kit, paint: Color) -> void:
	var wood := Look._paint(paint, Surface.Kind.WOOD)
	kit.box(Vector3(0, 0.74, 0), Vector3(1.25, 0.07, 0.75), wood, Basis.IDENTITY, 0.015)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.28, 0.28]:
			kit.box(Vector3(x, 0.36, z), Vector3(0.07, 0.72, 0.07), Look._paint(Look.STEEL_DARK), Basis.IDENTITY, 0.01)


static func _draw_cot(kit: Kit) -> void:
	kit.box(Vector3(0, 0.28, 0), Vector3(1.75, 0.08, 0.72), Look._paint(Look.CANVAS), Basis.IDENTITY, 0.02)
	for x: float in [-0.78, 0.78]:
		kit.box(Vector3(x, 0.14, 0), Vector3(0.08, 0.28, 0.68), Look._paint(Look.STEEL), Basis.IDENTITY, 0.01)
