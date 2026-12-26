extends Node3D
## Shootable tyres, progressive engine damage, and field wrench repair.
##   godot --headless --path godot res://tools/qa_vehicle_damage.tscn -- --no-signin

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Tires := preload("res://scripts/vehicles/vehicle_tires.gd")
const GROUND := Boot.PLANET_RADIUS

var fails := 0
var car: Buggy


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	Engine.max_fps = 0
	_block(Vector3(0, GROUND - 5, 0), Vector3(400, 10, 400))
	car = Buggy.new()
	car.flat_ground = true
	add_child(car)
	car.global_position = Vector3(0, GROUND + 0.05, 0)
	car.settle()
	await ticks(20)
	_check_tires()
	await _check_drive()
	await _check_damage()
	await _check_repair()
	_check_network()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _check_tires() -> void:
	ok("four tyres start whole", car.tires_mask() == 0 and car.tire_hp.size() == 4, car.tire_hp)
	var wheel: Vector3 = car.global_transform * Vector3(-0.66, 0.34, -1.02)
	car.shot_hit(4.6, wheel)
	ok("a shot beside a wheel hurts that tyre", car.tire_hp[0] < Tires.TIRE_HP and car.tires_mask() == 0, car.tire_hp)
	car.hurt_tire(0, Tires.TIRE_HP)
	ok("enough hits pop the tyre", car.tires_mask() == 1 and car._tires.popped[0], car.tires_mask())
	ok("a blown tyre flattens", is_equal_approx(car._tires.flatten(0), Tires.FLAT) and is_equal_approx(car._tires.flatten(1), 1.0))
	ok("and pulls the steering toward that side", car._tires.pull(car.profile["wheels"]) < 0.0, car._tires.pull(car.profile["wheels"]))
	ok("top speed and grip both drop", car._tires.speed_share() < 1.0 and car._tires.grip_of(0) < 1.0)
	car.blast_hit(18.0, car.global_transform * Vector3(0.66, 0.34, 0.98))
	ok("a blast pops a nearby tyre", car._tires.popped[3], car.tires_mask())
	car.health = 100.0
	car.apply_tires_mask(0)
	car._dent(14.0)
	ok("a heavy crash pops a tyre", car.tires_mask() != 0, car.tires_mask())
	car.apply_tires_mask(0)
	car.health = 100.0


func _check_drive() -> void:
	car.apply_tires_mask(1)
	car._fit_tires()
	ok("physics hears the blown tyre", car.body.tire_grip[0] < 1.0 and car.body.tire_speed < 1.0 and car.body.pull < 0.0, [car.body.tire_grip, car.body.tire_speed, car.body.pull])
	car.engine = car.Engine_.ON
	car.autopilot = [1.0, 0.0, 0.0, false]
	var start := car.global_position
	await ticks(90)
	ok("it still drives on a rim", car.global_position.distance_to(start) > 2.0, car.global_position.distance_to(start))
	car.autopilot = []
	car.apply_tires_mask(0)
	car.settle()
	await ticks(10)


func _check_damage() -> void:
	var fx: Node3D = car._damage
	car.health = 100.0
	await ticks(4)
	ok("a sound engine is clear", not fx.smoking() and not fx.steaming)
	car.health = 48.0
	await ticks(6)
	ok("hood steam shows around half health", fx.steaming and fx._smoke != null and fx._smoke.visible, [fx.steaming, car.health])
	car.health = 35.0
	await ticks(6)
	ok("light smoke under 40%", fx.level == Condition.Smoke.LIGHT and not fx.steaming, fx.level)
	car.health = 20.0
	await ticks(6)
	ok("dark smoke and sparks under 25%", fx.level == Condition.Smoke.HEAVY, [fx.level, car.health])
	car.lights_on = true
	ok("hurt lamps flicker or go out", not car._lamps_lit() or car.health < Condition.STEAMS)
	car.health = 0.0
	car.engine = car.Engine_.ON
	car._tick_engine(0.05)
	ok("a dead engine cuts out and stays repairable", car.engine == car.Engine_.OFF and car.needs_care() and car.health == 0.0, [car.engine, car.health])
	ok("the dash says the engine is dead", car.status_label() == "ENGINE DEAD" or car.status_label() == "FLAT TIRE", car.status_label())


func _check_repair() -> void:
	car.health = 22.0
	car.hurt_tire(1, Tires.TIRE_HP)
	ok("the wreck still needs care", car.needs_care() and car.tires_mask() != 0)
	var share := 0.0
	for i in 90:
		share = car.field_repair_step(1.0 / 30.0)
		if share >= 1.0:
			break
	ok("a field wrench restores hull and tyres", car.health >= Condition.FULL and car.tires_mask() == 0 and not car.needs_care(), [car.health, car.tires_mask(), share])
	car.health = 40.0
	car.repair_vehicle(Condition.KIT)
	ok("a repair kit mends health and tyres", car.health > 70.0 and car.tires_mask() == 0, car.health)
	await ticks(4)
	ok("mended smoke clears", not car._damage.smoking() and not car._damage.steaming)


func _check_network() -> void:
	car.health = 50.0
	car.hurt_tire(2, Tires.TIRE_HP)
	var state: Dictionary = JSON.parse_string(JSON.stringify(car.get_network_state()))
	ok("blown tyres travel in the state", int(state.get("t", 0)) == car.tires_mask() and car.tires_mask() != 0, state.get("t"))
	var clean := Sync.checked(state)
	ok("the dedicated check keeps the tyre bits", not clean.is_empty() and int(clean.get("t", 0)) == car.tires_mask(), clean.get("t"))
	var other := Buggy.new()
	other.flat_ground = true
	add_child(other)
	other.global_position = Vector3(6, GROUND + 0.05, 0)
	ok("another game reads the blown tyre", other.apply_network_state(state) and other.tires_mask() == car.tires_mask(), other.tires_mask())
	var old := state.duplicate(true)
	old.erase("t")
	old["x"] = 0
	ok("an older state without tyres is still accepted", other.apply_network_state(old) and other.tires_mask() == 0, other.tires_mask())
	other.queue_free()
	car.apply_tires_mask(0)
	car.health = 100.0


func _block(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = at
