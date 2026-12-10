class_name World
extends RefCounted
## Root of the simulation. Holds all game state and advances it. Has no
## scene-tree dependencies, so it runs identically in headless tests.

signal tiles_changed(rect: Rect2i)
signal notified(text: String, kind: int, pos: Vector2i)
signal vehicle_added(v)
signal vehicle_removed(v)
signal station_changed(st)
signal cargo_delivered(st, cargo: int, amount: int, income: float)
signal vehicle_sound(v, kind: String)
signal vehicle_income(v, amount: float)
signal month_passed()
signal year_passed(year: int)
signal town_grew(town, tile: int)

enum Note { INFO, GOOD, WARN, BAD }

var map: MapData
var seed := 0
var day := 0
var day_frac := 0.0
var company := Company.new()
var towns: Array = []
var industries: Array = []
var stations: Dictionary = {}
var depots: Dictionary = {}
var buildings: Dictionary = {}
var vehicles: Dictionary = {}
var next_station := 1
var next_depot := 1
var next_building := 1
var next_vehicle := 1
var storage_cap := 1200
var benchmark := false
var rail_rev := 1
var road_rev := 1

var builder: Builder
var rail: RailNet
var roads: RoadNet
var cargo: CargoSystem
var rng := RandomNumberGenerator.new()
var sim_usec := 0     # last step cost, for the performance overlay
var vehicle_order: Array = []
var name_counters := {}

func _init() -> void:
	map = MapData.new()
	builder = Builder.new(self)
	rail = RailNet.new(self)
	roads = RoadNet.new(self)
	cargo = CargoSystem.new(self)

## Break reference cycles (vehicles <-> world) so a finished game is freed.
func dispose() -> void:
	for v in vehicle_order:
		v.on_removed()
		v.world = null
	vehicle_order.clear()
	vehicles.clear()
	rail.world = null
	roads.world = null
	roads.on_tile.clear()
	cargo.world = null
	builder.world = null

# --- Calendar -----------------------------------------------------------------
func date_parts(d: int = -1) -> Vector3i:
	if d < 0:
		d = day
	var yr := C.START_YEAR + d / 365
	var doy := d % 365
	var m := 0
	while doy >= C.DAYS_IN_MONTH[m]:
		doy -= C.DAYS_IN_MONTH[m]
		m += 1
	return Vector3i(yr, m, doy + 1)

func date_string(d: int = -1) -> String:
	var p := date_parts(d)
	return "%d %s %d" % [p.z, C.MONTH_NAMES[p.y], p.x]

func year() -> int:
	return C.START_YEAR + day / 365

func note(text: String, kind: int = Note.INFO, pos: Vector2i = Vector2i(-1, -1)) -> void:
	notified.emit(text, kind, pos)

# --- Simulation step ------------------------------------------------------------
## Advance the world by dt game days (any size; split internally).
func advance(dt_days: float) -> void:
	var t0 := Time.get_ticks_usec()
	var remaining := dt_days
	while remaining > 0.0:
		var step := minf(remaining, C.MAX_STEP_DAYS)
		remaining -= step
		_step(step)
	sim_usec = Time.get_ticks_usec() - t0

func _step(dt: float) -> void:
	rail.begin_tick()
	for v in vehicle_order:
		v.update(dt)
	day_frac += dt
	while day_frac >= 1.0:
		day_frac -= 1.0
		_new_day()

func _new_day() -> void:
	var before := date_parts()
	day += 1
	var now := date_parts()
	cargo.daily()
	for v in vehicle_order:
		v.daily()
	if now.y != before.y:
		_new_month()
		if now.x != before.x:
			_new_year(before.x)

func _new_month() -> void:
	# Maintenance and interest
	var maint := builder.monthly_maintenance()
	if maint > 0:
		company.spend(C.Fin.MAINTENANCE, maint)
	if company.loan > 0:
		company.spend(C.Fin.INTEREST, company.loan * C.LOAN_INTEREST / 12.0)
	cargo.monthly()
	var p := date_parts()
	company.monthly.append({"y": p.x, "m": p.y, "income": company.month_income, "expense": company.month_expense, "money": company.money})
	if company.monthly.size() > 24:
		company.monthly.pop_front()
	company.month_income = 0.0
	company.month_expense = 0.0
	for v in vehicle_order:
		v.monthly()
	month_passed.emit()

func _new_year(old_year: int) -> void:
	var total := 0.0
	for f in company.year_fin:
		total += f
	company.yearly.append({"y": old_year, "fin": company.year_fin.duplicate(), "profit": total})
	company.last_year_fin = company.year_fin.duplicate()
	company.year_fin.fill(0.0)
	for v in vehicle_order:
		v.yearly()
	var kind := Note.GOOD if total >= 0 else Note.WARN
	note("Annual report %d: %s %s. Cash %s, net worth %s." % [old_year, "profit" if total >= 0 else "loss",
		C.money(absf(total)), C.money(company.money), C.money(net_worth())], kind)
	year_passed.emit(old_year)

func net_worth() -> float:
	var nw := company.money - company.loan
	for v in vehicle_order:
		nw += v.value()
	nw += builder.infrastructure_value()
	return nw

# --- Finance actions --------------------------------------------------------------
func borrow() -> bool:
	if company.loan + C.LOAN_STEP > C.MAX_LOAN:
		return false
	company.loan += C.LOAN_STEP
	company.money += C.LOAN_STEP
	return true

func repay() -> bool:
	if company.loan <= 0 or company.money < C.LOAN_STEP:
		return false
	company.loan -= C.LOAN_STEP
	company.money -= C.LOAN_STEP
	return true

# --- Entities ------------------------------------------------------------------
func add_vehicle(v) -> void:
	v.id = next_vehicle
	next_vehicle += 1
	vehicles[v.id] = v
	vehicle_order.append(v)
	vehicle_added.emit(v)

func remove_vehicle(v) -> void:
	v.on_removed()
	vehicles.erase(v.id)
	vehicle_order.erase(v)
	vehicle_removed.emit(v)

func trains() -> Array:
	return vehicle_order.filter(func(v): return v.is_train)

func station_at(x: int, y: int) -> Station:
	if not map.inb(x, y):
		return null
	var i := map.idx(x, y)
	if map.occ_kind(i) == C.Occ.STATION:
		return stations.get(map.occ_id(i))
	return null

func industry_at(x: int, y: int) -> Industry:
	if not map.inb(x, y):
		return null
	var i := map.idx(x, y)
	if map.occ_kind(i) == C.Occ.INDUSTRY:
		return industries[map.occ_id(i)]
	return null

func town_at_tile(x: int, y: int) -> Town:
	if not map.inb(x, y):
		return null
	var i := map.idx(x, y)
	if map.occ_kind(i) == C.Occ.HOUSE:
		return towns[buildings[map.occ_id(i)].town]
	return null

func nearest_town(x: float, y: float) -> Town:
	var best: Town = null
	var bd := 1e9
	for t in towns:
		var d := Vector2(t.cx - x, t.cy - y).length()
		if d < bd:
			bd = d
			best = t
	return best

func tile_changed(x0: int, y0: int, x1: int, y1: int) -> void:
	tiles_changed.emit(Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1))

func vehicles_list_sorted() -> Array:
	var arr := vehicle_order.duplicate()
	arr.sort_custom(func(a, b): return a.id < b.id)
	return arr

func vehicles_in_depot(depot_id: int) -> Array:
	return vehicle_order.filter(func(v): return v.in_depot and v.depot_id == depot_id)

func tile_has_vehicle(x: int, y: int) -> bool:
	var i := map.idx(x, y)
	return rail.tile_occupied(x, y) or roads.tile_has_vehicle(i)

func bridge_has_vehicle(b: Dictionary) -> bool:
	if b.type == "rail":
		var k := map.idx(b.x, b.y) * 8 + (Track.BRIDGE_X if b.axis == 1 else Track.BRIDGE_Y)
		return rail.piece_occ.has(k)
	return roads.bridge_has_vehicle(b.id)

func depot_removed(id: int) -> void:
	_drop_orders("depot", id)

func station_removed(st: Station) -> void:
	stations.erase(st.id)
	_drop_orders("station", st.id)
	note("%s has been removed. Vehicle orders to it were deleted." % st.name, Note.INFO)

func _drop_orders(kind: String, id: int) -> void:
	for v in vehicle_order:
		var changed := false
		var i := 0
		while i < v.orders.size():
			var o: Dictionary = v.orders[i]
			if o.kind == kind and o.id == id:
				v.orders.remove_at(i)
				if v.cur > i:
					v.cur -= 1
				changed = true
			else:
				i += 1
		if changed:
			v.cur = clampi(v.cur, 0, maxi(0, v.orders.size() - 1))
			v.route_rev = -1

# --- Fleet -------------------------------------------------------------------------
func _next_number(kind: String) -> int:
	var used := {}
	for v in vehicle_order:
		if v.type_name() == kind:
			used[v.number] = true
	var n := 1
	while used.has(n):
		n += 1
	return n

func consist_price(models: Array) -> float:
	var p := 0.0
	for m in models:
		p += C.VEHICLES[m].price
	return p

## Buy a train in a rail depot. Returns {ok, err, vehicle}.
func buy_train(depot: int, models: Array, free: bool = false) -> Dictionary:
	var d: Dictionary = depots.get(depot, {})
	if d.is_empty() or d.kind != "rail":
		return Builder.fail("Trains are bought in a rail depot")
	if models.is_empty() or C.VEHICLES[models[0]].kind != C.VKind.LOCO:
		return Builder.fail("A train needs a locomotive at the front")
	if models.size() > 13:
		return Builder.fail("Trains are limited to 12 wagons")
	var cost := consist_price(models)
	if not free and not company.can_afford(cost):
		return Builder.fail("Not enough money: %s needed" % C.money(cost))
	var t := Train.new(self)
	t.set_consist(models)
	t.depot_id = depot
	t.price = cost
	t.number = _next_number("Train")
	t.name = "Train %d" % t.number
	add_vehicle(t)
	if not free:
		company.spend(C.Fin.NEW_VEHICLES, cost)
	return {"ok": true, "err": "", "vehicle": t, "cost": cost}

func buy_road_vehicle(depot: int, model: String, cargo: int = -1, free: bool = false) -> Dictionary:
	var d: Dictionary = depots.get(depot, {})
	if d.is_empty() or d.kind != "road":
		return Builder.fail("Road vehicles are bought in a road depot")
	var def: Dictionary = C.VEHICLES[model]
	var cost: float = def.price
	if not free and not company.can_afford(cost):
		return Builder.fail("Not enough money: %s needed" % C.money(cost))
	var v := RoadVehicle.new(self)
	v.setup(model, def.cargo if cargo < 0 else cargo)
	v.depot_id = depot
	v.price = cost
	v.number = _next_number(v.type_name())
	v.name = "%s %d" % [v.type_name(), v.number]
	add_vehicle(v)
	if not free:
		company.spend(C.Fin.NEW_VEHICLES, cost)
	return {"ok": true, "err": "", "vehicle": v, "cost": cost}

func sell_vehicle(v) -> Dictionary:
	if not (v.in_depot and v.stopped):
		return Builder.fail("Stop the vehicle in a depot before selling it")
	var val: float = v.value()
	company.money += val
	company.year_fin[C.Fin.NEW_VEHICLES] += val
	remove_vehicle(v)
	return {"ok": true, "err": "", "value": val}

## Train consist changes are only possible in the depot.
func set_train_consist(t: Train, models: Array) -> Dictionary:
	if not t.in_depot:
		return Builder.fail("The train must be inside a depot")
	if models.is_empty() or C.VEHICLES[models[0]].kind != C.VKind.LOCO:
		return Builder.fail("A train needs a locomotive at the front")
	if t.total_load() > 0:
		return Builder.fail("Unload the train first")
	var old: Array = t.units.map(func(u): return u.m)
	var add: Array = models.duplicate()
	var refund := 0.0
	for m in old:
		var k := add.find(m)
		if k >= 0:
			add.remove_at(k)
		else:
			refund += C.VEHICLES[m].price * 0.75 * maxf(0.15, 1.0 - t.age_days / (365.0 * 25.0))
	var cost := consist_price(add)
	if not company.can_afford(cost - refund):
		return Builder.fail("Not enough money: %s needed" % C.money(cost - refund))
	company.spend(C.Fin.NEW_VEHICLES, cost)
	company.money += refund
	company.year_fin[C.Fin.NEW_VEHICLES] += refund
	t.price = t.price + cost - refund
	t.set_consist(models)
	return {"ok": true, "err": "", "cost": cost - refund}

func vehicle_profit_rank() -> Array:
	var arr := vehicle_order.duplicate()
	arr.sort_custom(func(a, b): return a.profit_last + a.profit_year > b.profit_last + b.profit_year)
	return arr
