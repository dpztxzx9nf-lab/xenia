extends Node3D
## Fire that spreads. The ground is a grid of squares; each burning one warms the squares round
## it, those downwind much more than the rest, until they catch too. A square burns up its fuel,
## shrinks, goes out and leaves a black patch that cannot burn again until it has faded. Rain
## slows the spread and burns the fuel away sooner.
##
##   fires.ignite_at(place, 2.5, 1.0, "molotov")   # any place in the scene
##   fires.set_wind(Vector3(1, 0, 0), 9.0)         # hold a wind; follow_weather() lets go again
##
## This node lies over the world, so places in here do not change when the floating origin moves:
## shift_origin() moves the node, and every fire with it.
##
## Each player's own game keeps its own fires, as with the molotovs and the fuel barrels. What
## they do to a zombie goes the same way as that player's shots.

signal ignited(at: Vector3, source_kind: String)
signal cell_burned_out(at: Vector3)
## A square caught fire: [across, along, height, seconds, how strongly], in here.
signal kindled(row: Array)

const Cell := preload("res://scripts/fire_grid/fire_cell.gd")
const Audio := preload("res://scripts/fire_grid/fire_grid_audio.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const MAX_ACTIVE := 44
const MAX_CHARRED := 72
const STEP := 0.25  # Seconds between two looks at what catches.
const BITE := 0.5

const BURN := 15.0  # Seconds that a full square of dry brush burns.
const FED := 1.5  # Seconds more that a burning square gets before friends are told again.
const CATCH_RATE := 0.085  # Warmth a second to each side in still air. About 1 sets a square alight.
const DOWNWIND := 5.0  # How much more a gale adds downwind...
const UPWIND := 1.7  # ...and takes away upwind.
const GALE := 12.0  # Metres a second.
const TIRES := 0.93  # Each square is this much less keen than the one that lit it.
const SPENT := 0.4  # Less keen than this lights nothing more.
const LEAST_FUEL := 0.08
const SPILL_SPEED := 2.6
const STEEPEST_STEP := 2.0

const RAIN_SLOWS := 0.94  # The share of the spread that a downpour takes away.
const RAIN_DRAINS := 3.6  # How much sooner it burns a fire out, on top of the usual.
const CHAR_TIME := 80.0
const CHAR_FADE := 12.0

## In zombie health, of which a walker has 3, and in player health, for every BITE.
const ZOMBIE_BITE := 0.4
const BODY_BITE := 4.0
const WOOD_BITE := 7.0
const PLANK_BITE := 0.16  # Fences, in the weapons' own damage.
const BARREL_COOKS := 1.5

const LIGHTS := 4
const VOICES := 3
const LIGHT_ENERGY := 4.6
const LIGHT_REACH := 13.0
const CALLERS := 6  # Squares that zombies notice. The others burn too close to one of these.
const CALLERS_APART := 7.0
const GLOW_RADIUS := 48.0
const CRACKLE_RADIUS := 24.0

## What a fire brings with it, as a share of a full square, whatever it is put on.
const OWN_FUEL := {"molotov": 0.7, "flamethrower": 0.35, "barrel": 0.9, "fuel": 1.0, "lightning": 0.6, "campfire": 0.3, "flare": 0.3, "generic": 0.6}

## How well the ground burns at a place in here: 0 is rock or paving, 1 dry brush, and less than
## 0 water, which nothing burns on. Without one everything is dry brush.
var fuel_at: Callable
## The height of the ground at a place in here, for where there is no solid ground to ask.
var ground_at: Callable
## Hurts a zombie as a shot of this player's would: hurt.call(zombie, amount, zone).
var hurt: Callable
## Says of a zombie whether something else already burns it.
var alight: Callable
## Burns a placed barricade in a way that friends hear about: burn_wall.call(wall, amount).
var burn_wall: Callable
var player: Node3D
## The fires of friends. They burn whoever stands in them, but spread only as they are told, and
## all else that they do is reckoned in the game of whoever lit them.
var only_shown := false
var mine: Node3D  # This player's own fires: whoever stands in both is burned by those alone.
var audio: Audio

var _weather: Node  # A RegionalWeather, or a WorldWeather.
var _climate: WorldWeather
var _cells: Dictionary[Vector2i, Cell] = {}
var _heat: Dictionary[Vector2i, float] = {}
var _burns: Dictionary[Vector2i, float] = {}  # What fuel_at said, for as long as this lasts.
var _spills: Dictionary[Vector2i, MeshInstance3D] = {}
var _free: Array[Cell] = []
var _wind_held := false
var _wind := Vector3.ZERO
var _rain_held := -1.0
var _clock := 0.0
var _step_wait := 0.0
var _bite_wait := 0.0
var _forget_wait := 0.0
var _frame := 0
var _calm := false
var _barrel_heat: Dictionary[int, float] = {}
var _lights: Array[OmniLight3D] = []
var _voices: Array[AudioStreamPlayer3D] = []

static var _sheen: StandardMaterial3D


func _ready() -> void:
	name = "FireSpread"
	audio = Audio.new()
	audio.setup(["whoosh"], 3)
	add_child(audio)
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = Color("FF8E36")
		light.omni_range = LIGHT_REACH
		light.omni_attenuation = 1.1
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lights.append(light)
	for i in VOICES:
		var voice := Audio.loop_voice("crackle", -6.0, 48.0, 8.0)
		if voice:
			add_child(voice)
			_voices.append(voice)
	# One of each paint, a few millimetres wide, so the first fire does not wait for its shaders.
	if DisplayServer.get_name() != "headless":
		var warm := _new_cell()
		warm.light(Vector2i.ZERO, 0.01, 0.0, 0.0, "warm")
		warm.scale = Vector3.ONE * 0.002
		warm.position = Vector3.DOWN * 3.0
		get_tree().create_timer(1.0).timeout.connect(func() -> void: _put_away(warm))


# Wind and rain

## Follow the weather of the world: its RegionalWeather, or a WorldWeather by itself.
func bind_weather(source: Node) -> void:
	_weather = source
	_climate = source as WorldWeather
	if source and source.get("climate") is WorldWeather:
		_climate = source.climate


## Hold this wind, whatever the weather does. `strength` is in metres a second; 12 is a gale.
func set_wind(dir: Vector3, strength: float) -> void:
	_wind_held = true
	var flat := Vector3(dir.x, 0, dir.z)
	_wind = flat.normalized() * clampf(strength, 0.0, 30.0) if flat.length() > 0.001 and is_finite(strength) else Vector3.ZERO


## Hold this much rain, from 0 to 1.
func set_rain_intensity(amount: float) -> void:
	_rain_held = clampf(amount, 0.0, 1.0)


## Let go of a held wind and rain.
func follow_weather() -> void:
	_wind_held = false
	_rain_held = -1.0


## Which way it blows and how hard, in metres a second. Level.
func wind() -> Vector3:
	if _wind_held:
		return _wind
	if is_instance_valid(_weather) and _weather.has_method("wind"):
		return _weather.wind()
	if is_instance_valid(_climate):
		return RegionalWeather.WIND_WAY * maxf(_climate.part(WorldWeather.Part.WIND), 2.0)
	# No weather at all: a light breeze that wanders.
	return RegionalWeather.WIND_WAY.rotated(Vector3.UP, 0.5 * sin(_clock * 0.05)) * (3.0 + sin(_clock * 0.21))


func rain_intensity() -> float:
	if _rain_held >= 0.0:
		return _rain_held
	return clampf(_climate.rain_intensity, 0.0, 1.0) if is_instance_valid(_climate) else 0.0


## How fast a fire uses up its fuel: 1 when dry.
func drain_rate() -> float:
	return 1.0 + RAIN_DRAINS * rain_intensity()


## How readily it spreads: 1 when dry. A soaked land burns badly for a while after the rain.
func spread_rate() -> float:
	var wet := 0.0
	if _rain_held < 0.0 and is_instance_valid(_climate):
		wet = _climate.wetness * 0.6
	return 1.0 - RAIN_SLOWS * maxf(rain_intensity(), wet)


# Setting fire to things

## Set fire to the ground around a place in the scene. The middle burns whatever it is, if it is
## not water; the squares round it only if they have fuel of their own or the source brings some.
## Returns how many squares were lit or fed.
func ignite_at(pos: Vector3, radius: float = 2.5, intensity: float = 1.0, source_kind: String = "generic") -> int:
	if not pos.is_finite() or not is_finite(radius) or not is_finite(intensity) or intensity <= 0.0:
		return 0
	var at := to_local(pos)
	var strong := clampf(intensity, 0.05, 1.5)
	var own: float = OWN_FUEL.get(source_kind, OWN_FUEL["generic"])
	var middle := key_of(at)
	var span := ceili(clampf(radius, 0.0, 12.0) / Cell.SIZE)
	var lit := 0
	var near: Array[Vector2i] = []
	for x in range(-span, span + 1):
		for y in range(-span, span + 1):
			if Vector2(x, y).length() * Cell.SIZE <= clampf(radius, 0.0, 12.0) + 0.01:
				near.append(middle + Vector2i(x, y))
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - middle).length_squared() < (b - middle).length_squared())
	for key in near:
		var burns := _burns_at(key, at.y)
		if burns < 0.0 or (key != middle and maxf(burns, own) < LEAST_FUEL):
			continue
		var from := place_of(key, at.y)
		if key != middle and _is_walled(place_of(middle, at.y), from):
			continue
		if _kindle(key, from, BURN * maxf(burns, own) * lerpf(0.7, 1.1, minf(strong, 1.0)), minf(strong, 1.0), strong, source_kind, true):
			lit += 1
	if lit > 0:
		audio.play("whoosh", pos)
		_step_wait = minf(_step_wait, STEP)
		_call_out()
		ignited.emit(pos, source_kind)
	return lit


## Petrol on the ground, at a place in the scene. It burns well anywhere, and catches fast.
func spill_fuel(pos: Vector3, radius := 1.6) -> void:
	var at := to_local(pos)
	var key := key_of(at)
	var span := ceili(radius / Cell.SIZE)
	for x in range(-span, span + 1):
		for y in range(-span, span + 1):
			var spot := key + Vector2i(x, y)
			if Vector2(x, y).length() * Cell.SIZE > radius or _spills.has(spot) or _burns_at(spot, at.y) < 0.0:
				continue
			if _sheen == null:
				_sheen = StandardMaterial3D.new()
				_sheen.albedo_color = Color("20242E")
				_sheen.roughness = 0.08
				_sheen.metallic_specular = 0.9
			var puddle := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = Cell.SIZE * 0.52
			disc.bottom_radius = disc.top_radius
			disc.height = 0.012
			disc.radial_segments = 18
			puddle.mesh = disc
			puddle.material_override = _sheen
			puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			puddle.visibility_range_end = 90.0
			add_child(puddle)
			var floor_at := _floor_of(place_of(spot, at.y))
			var up: Vector3 = floor_at["normal"]
			var side := up.cross(Vector3.BACK).normalized()
			puddle.transform = Transform3D(Basis(side, up, side.cross(up)), floor_at["position"] + up * 0.03)
			_spills[spot] = puddle


## Put out everything within `radius` of a place in the scene. Says how many squares that was.
func douse(pos: Vector3, radius: float) -> int:
	var count := 0
	for cell in active_cells():
		if cell.global_position.distance_to(pos) <= radius:
			_burn_out(cell)
			count += 1
	return count


## Forget every fire, patch and spill.
func clear() -> void:
	for cell: Cell in _cells.values():
		_put_away(cell)
	_cells.clear()
	for puddle: MeshInstance3D in _spills.values():
		puddle.queue_free()
	_spills.clear()
	_heat.clear()
	_burns.clear()
	_barrel_heat.clear()
	_shine()


## The floating origin moved by this much.
func shift_origin(delta: Vector3) -> void:
	global_position += delta
	force_update_transform()


# What is burning

func active_cells() -> Array[Cell]:
	var found: Array[Cell] = []
	for cell: Cell in _cells.values():
		if cell.is_burning():
			found.append(cell)
	return found


func charred_cells() -> Array[Cell]:
	var found: Array[Cell] = []
	for cell: Cell in _cells.values():
		if not cell.is_burning():
			found.append(cell)
	return found


func active_count() -> int:
	return active_cells().size()


func burns_at(key: Vector2i) -> bool:
	return _cells.has(key) and _cells[key].is_burning()


## The fire that reaches a place in the scene, or null.
func fire_on(pos: Vector3) -> Cell:
	var at := to_local(pos)
	var key := key_of(at)
	var best: Cell = null
	for x in range(-1, 2):
		for y in range(-1, 2):
			var cell: Cell = _cells.get(key + Vector2i(x, y))
			if cell == null or not cell.is_burning() or cell.strength() < 0.15:
				continue
			var gap := at - cell.position
			if Vector2(gap.x, gap.z).length() <= Cell.REACH and gap.y > -1.4 and gap.y < 2.0 and (best == null or cell.strength() > best.strength()):
				best = cell
	return best


static func key_of(at: Vector3) -> Vector2i:
	return Vector2i(roundi(at.x / Cell.SIZE), roundi(at.z / Cell.SIZE))


static func place_of(key: Vector2i, y := 0.0) -> Vector3:
	return Vector3(key.x * Cell.SIZE, y, key.y * Cell.SIZE)


# Moving on

func _physics_process(delta: float) -> void:
	advance(delta)


## Everything but the drawing. Checks may call this themselves to let time pass.
func advance(delta: float) -> void:
	_clock += delta
	if _cells.is_empty():
		return
	var drain := drain_rate()
	for cell: Cell in _cells.values():
		if cell.burn(delta, drain):
			_burn_out(cell)
		elif not cell.is_burning():
			var left := CHAR_TIME - cell.charred_for
			if left < CHAR_FADE:
				cell.fade_char(left / CHAR_FADE)
			if left <= 0.0:
				_cells.erase(cell.key)
				_put_away(cell)
	_step_wait -= delta
	if _step_wait <= 0.0:
		_step_wait += STEP
		_spread(STEP)
	_bite_wait -= delta
	if _bite_wait <= 0.0:
		_bite_wait += BITE
		_bite()
		_call_out()
	_forget_wait -= delta
	if _forget_wait <= 0.0:
		# Barricades come and go, so what the ground has to burn is asked again now and then.
		_forget_wait = 6.0
		_burns.clear()


## How much warmth goes from a fire to a square that lies `way` from it, in this wind.
static func wind_share(way: Vector3, blow: Vector3) -> float:
	var hard := clampf(blow.length() / GALE, 0.0, 1.0)
	if hard <= 0.0:
		return 1.0
	var along := way.normalized().dot(blow.normalized())
	return 1.0 + DOWNWIND * hard * along * along if along > 0.0 else maxf(0.0, 1.0 + UPWIND * hard * along)


## Show what a friend's fire has spread to.
func follow(rows: Array) -> void:
	var one: Cell = null
	for row: Array in rows:
		var key := Vector2i(row[0], row[1])
		var under := _burns_at(key, row[2])
		if under >= 0.0 and _kindle(key, place_of(key, row[2]), row[3], 0.0, row[4], "friend", true):
			one = _cells[key]
	if one:
		audio.play("whoosh", one.global_position)


## The same square burns in the other ones now.
func give_up(key: Vector2i) -> void:
	if burns_at(key):
		var cell := _cells[key]
		_cells.erase(key)
		_put_away(cell)


func _spread(step: float) -> void:
	if only_shown:
		return
	var blow := wind()
	var rate := CATCH_RATE * spread_rate() * step
	var caught: Dictionary[Vector2i, Cell] = {}
	var burning := active_cells()
	for key: Vector2i in _heat.keys():
		_heat[key] *= 0.985
		if _heat[key] < 0.02:
			_heat.erase(key)
	for cell in burning:
		if cell.vigor < SPENT or cell.age < 0.8:
			continue
		for x in range(-1, 2):
			for y in range(-1, 2):
				var key := cell.key + Vector2i(x, y)
				if key == cell.key or _cells.has(key):
					continue
				var burns := _burns_at(key, cell.position.y)
				if burns < LEAST_FUEL:
					continue
				var warm := rate * wind_share(Vector3(x, 0, y), blow) * burns * cell.vigor * cell.intensity * cell.strength() / Vector2(x, y).length()
				if _spills.has(key):
					warm = maxf(warm, rate * cell.strength()) * SPILL_SPEED
				_heat[key] = float(_heat.get(key, 0.0)) + warm
				if _heat[key] >= 0.75 + 0.5 * (absi(hash(key)) % 100) / 100.0:
					caught[key] = cell
	var room := MAX_ACTIVE - burning.size()
	for key: Vector2i in caught:
		if room <= 0:
			break
		var from := caught[key]
		_heat.erase(key)
		var spot := place_of(key, from.position.y)
		if _is_walled(from.position, spot):
			continue
		if _kindle(key, spot, BURN * _burns_at(key, spot.y) * lerpf(0.8, 1.0, from.vigor), from.vigor * TIRES, from.intensity, from.source_kind, false):
			room -= 1


## Light one square, or feed it if it burns already. `forced` makes room by putting out the weakest.
func _kindle(key: Vector2i, spot: Vector3, seconds: float, keen: float, strong: float, source: String, forced: bool) -> bool:
	if _spills.has(key):
		seconds = maxf(seconds, BURN)
		keen = 1.0
		_spills[key].queue_free()
		_spills.erase(key)
	var cell: Cell = _cells.get(key)
	if cell and cell.is_burning():
		if not forced:
			return false
		if seconds > cell.fuel + FED or strong > cell.intensity + 0.1:
			kindled.emit([key.x, key.y, spot.y, maxf(seconds, cell.fuel), maxf(strong, cell.intensity)])
		cell.fuel = maxf(cell.fuel, seconds)
		cell.fuel_full = maxf(cell.fuel_full, cell.fuel)
		cell.vigor = maxf(cell.vigor, keen)
		cell.intensity = maxf(cell.intensity, strong)
		return true
	var under := _floor_of(spot)
	var at: Vector3 = under["position"]
	if not forced and absf(at.y - spot.y) > STEEPEST_STEP:
		return false
	if active_count() >= MAX_ACTIVE:
		if not forced:
			return false
		var weakest: Cell = null
		for other in active_cells():
			if weakest == null or other.fuel < weakest.fuel:
				weakest = other
		_burn_out(weakest)
	if cell == null:
		cell = _free.pop_back() if not _free.is_empty() else _new_cell()
		_cells[key] = cell
	cell.position = at
	cell.scale = Vector3.ONE
	cell.visible = true
	cell.light(key, seconds, keen, strong, source, under["normal"])
	_calm = HUD_PREFS.reduced_flashes()
	kindled.emit([key.x, key.y, spot.y, seconds, strong])
	return true


func _new_cell() -> Cell:
	var cell := Cell.new()
	add_child(cell)
	return cell


func _burn_out(cell: Cell) -> void:
	cell.go_out()
	WorldStimuli.silence(cell)
	cell_burned_out.emit(cell.global_position)
	var old := charred_cells()
	if old.size() > MAX_CHARRED:
		old.sort_custom(func(a: Cell, b: Cell) -> bool: return a.charred_for > b.charred_for)
		_cells.erase(old[0].key)
		_put_away(old[0])


func _put_away(cell: Cell) -> void:
	WorldStimuli.silence(cell)
	cell.visible = false
	cell.state = Cell.State.CHARRED
	_free.append(cell)


# The ground

func _burns_at(key: Vector2i, y: float) -> float:
	if _spills.has(key):
		return 1.0
	if not _burns.has(key):
		var spot := place_of(key, y)
		var burns := clampf(float(fuel_at.call(spot)), -1.0, 1.0) if fuel_at.is_valid() else 1.0
		if burns >= 0.0 and burns < 0.9 and _wood_near(to_global(spot)):
			burns = 0.9
		_burns[key] = burns
	return _burns[key]


## Whether something wooden stands on this square.
func _wood_near(at: Vector3) -> bool:
	for thing: Node in get_tree().get_nodes_in_group("barricades") + get_tree().get_nodes_in_group("breakable"):
		if thing is Node3D and _is_wood(thing) and (thing as Node3D).global_position.distance_to(at) < 2.4:
			return true
	return false


static func _is_wood(thing: Object) -> bool:
	return thing is Node and (String(thing.get("kind")) == "wood" if thing.is_in_group("barricades") else String(thing.get_meta(&"surface", "")) == "wood")


## {position, normal} of the floor at a place in here.
func _floor_of(spot: Vector3) -> Dictionary:
	var skip: Array[RID] = []
	var ray := PhysicsRayQueryParameters3D.create(to_global(spot + Vector3.UP * 2.0), to_global(spot + Vector3.DOWN * 5.0), 1)
	for attempt in 6:
		ray.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			break
		if hit["collider"] is StaticBody3D and not _is_wood(hit["collider"]) and (hit["normal"] as Vector3).y > 0.5:
			return {"position": to_local(hit["position"]), "normal": hit["normal"]}
		skip.append(hit["rid"])
	if ground_at.is_valid():
		spot.y = float(ground_at.call(spot))
	return {"position": spot, "normal": Vector3.UP}


## A wall between two squares keeps fire in. Wood does not.
func _is_walled(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(to_global(from + Vector3.UP * 0.9), to_global(to + Vector3.UP * 0.9), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit["collider"] is StaticBody3D and not _is_wood(hit["collider"]) and (hit["normal"] as Vector3).y < 0.55


# What it does to those in it

func _bite() -> void:
	if active_count() == 0:
		return
	var done: Dictionary[Object, bool] = {}
	if only_shown:
		var near := _fire_reaching(player) if is_instance_valid(player) else null
		if near and not (mine and mine._fire_reaching(player)):
			apply_burn(player, BODY_BITE * _share(near))
		return
	for zombie in get_tree().get_nodes_in_group("zombies"):
		if zombie is Node3D and zombie.get("dead") != true:
			done[zombie] = true
			var fire := _fire_reaching(zombie)
			if fire and not (alight.is_valid() and bool(alight.call(zombie))):
				_burn_zombie(zombie, ZOMBIE_BITE * _share(fire))
	var people: Array[Node] = get_tree().get_nodes_in_group("raiders") + get_tree().get_nodes_in_group("fire_targets")
	if is_instance_valid(player):
		people.append(player)
	for body in people:
		if body is Node3D and not done.has(body):
			done[body] = true
			var fire := _fire_reaching(body)
			if fire:
				apply_burn(body, BODY_BITE * _share(fire))
	for wall in get_tree().get_nodes_in_group("barricades"):
		if wall is Node3D and not done.has(wall) and _is_wood(wall):
			done[wall] = true
			var fire := _fire_beside(wall)
			if fire == null:
				continue
			if burn_wall.is_valid():
				burn_wall.call(wall, WOOD_BITE * _share(fire))
			else:
				apply_burn(wall, WOOD_BITE * _share(fire))
	for thing in get_tree().get_nodes_in_group("breakable"):
		if thing is Node3D and not done.has(thing) and _is_wood(thing) and thing.has_method("strike"):
			var fire := _fire_beside(thing)
			if fire:
				thing.strike(thing.global_position + Vector3.UP * 0.4, Vector3.UP, PLANK_BITE * _share(fire), &"fire")
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if barrel is Node3D and barrel.has_method("light") and fire_on(barrel.global_position):
			var id := barrel.get_instance_id()
			_barrel_heat[id] = float(_barrel_heat.get(id, 0.0)) + BITE
			if _barrel_heat[id] >= BARREL_COOKS:
				_barrel_heat.erase(id)
				barrel.light(0.0)


static func _share(fire: Cell) -> float:
	return clampf(fire.intensity, 0.3, 1.2) * lerpf(0.5, 1.0, fire.strength())


## The fire that someone stands in, unless a wall keeps it off them.
func _fire_reaching(body: Node3D) -> Cell:
	var fire := fire_on(body.global_position)
	if fire == null:
		return null
	var ray := PhysicsRayQueryParameters3D.create(fire.global_position + Vector3.UP * 0.6, body.global_position + Vector3.UP * 0.6, 1)
	if body is CollisionObject3D:
		ray.exclude = [(body as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return fire if hit.is_empty() or hit["collider"] is not StaticBody3D or (hit["normal"] as Vector3).y > 0.55 else null


## A wall is wide: any part of it may be the one that burns.
func _fire_beside(thing: Node3D) -> Cell:
	for side: float in [0.0, -0.9, 0.9]:
		var fire := fire_on(thing.global_transform * Vector3(side, 0.2, 0))
		if fire:
			return fire
	return null


## A burn is no blow: it does not push.
func _burn_zombie(zombie: Node3D, amount: float) -> void:
	var pace: Variant = zombie.get("velocity")
	if hurt.is_valid():
		hurt.call(zombie, amount, 0)
	elif zombie.has_method("take_hit"):
		zombie.take_hit(amount)
	else:
		apply_burn(zombie, amount)
	if is_instance_valid(zombie) and pace is Vector3 and zombie.get("dead") != true:
		zombie.set("velocity", pace)


## Burn anything that has a way to be hurt, in player health. False if it has none.
static func apply_burn(body: Object, amount: float) -> bool:
	for way: StringName in [&"apply_fire_damage", &"take_damage", &"damage", &"hurt", &"take_hit"]:
		if body.has_method(way):
			body.call(way, amount)
			return true
	return false


## Zombies see the glow and hear the crackle. A wide fire is told of in a few places, not in all.
func _call_out() -> void:
	if only_shown:
		return
	var told: Array[Cell] = []
	var burning := active_cells()
	burning.sort_custom(func(a: Cell, b: Cell) -> bool: return a.fuel > b.fuel)
	for cell in burning:
		if told.size() >= CALLERS:
			return
		if told.any(func(other: Cell) -> bool: return other.position.distance_to(cell.position) < CALLERS_APART):
			continue
		told.append(cell)
		var at := cell.global_position + Vector3.UP * 0.5
		var size := lerpf(0.6, 1.0, minf(burning.size() / 10.0, 1.0))
		WorldStimuli.sound(WorldStimuli.Kind.GLOW, at, GLOW_RADIUS * size, cell)
		WorldStimuli.sound(WorldStimuli.Kind.ENGINE, at, CRACKLE_RADIUS * size * WorldStimuli.step_scale(), cell)


# What is seen and heard

func _process(_delta: float) -> void:
	if _cells.is_empty():
		return
	_frame += 1
	var blow := wind()
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else global_position
	for cell: Cell in _cells.values():
		if cell.is_burning() and (cell.global_position.distance_squared_to(eye) < 3600.0 or (cell.key.x + _frame) % 4 == 0):
			cell.draw(blow)
	_shine(eye)


## The few real lights and voices go to the fires nearest the camera.
func _shine(eye := Vector3.ZERO) -> void:
	var near := active_cells()
	near.sort_custom(func(a: Cell, b: Cell) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	var chosen: Array[Cell] = []
	for cell in near:
		if chosen.size() >= LIGHTS:
			break
		if not chosen.any(func(other: Cell) -> bool: return other.position.distance_to(cell.position) < 5.0):
			chosen.append(cell)
	var waver := 0.05 if _calm else 0.17
	for i in _lights.size():
		_lights[i].visible = i < chosen.size()
		if i < chosen.size():
			var cell := chosen[i]
			_lights[i].position = cell.position + Vector3.UP * 1.1
			_lights[i].light_energy = LIGHT_ENERGY * cell.strength() * (1.0 + waver * (0.6 * sin(cell.age * 19.0) + 0.4 * sin(cell.age * 33.0 + 1.1)))
	for i in _voices.size():
		if i < chosen.size():
			_voices[i].position = chosen[i].position + Vector3.UP * 0.5
			_voices[i].volume_db = -6.0 + linear_to_db(maxf(chosen[i].strength(), 0.02))
			if not _voices[i].playing:
				_voices[i].play(randf())
		elif _voices[i].playing:
			_voices[i].stop()
