class_name Vehicle
extends RefCounted
## Shared behaviour of trains and road vehicles: orders, loading and
## unloading of cargo packets, transfers, running costs and profit.

enum Mode { NORMAL, FULL, UNLOAD, TRANSFER, NO_LOAD }
const MODE_NAMES: Array[String] = ["Normal", "Wait for full load", "Unload all", "Transfer", "No loading"]
const MODE_HINTS: Array[String] = [
	"Deliver accepted cargo, then load what is waiting.",
	"Deliver, then wait until every wagon or the truck is full.",
	"Unload everything. Cargo nobody accepts here is left for other vehicles.",
	"Leave all cargo here for another vehicle to carry on (feeder service).",
	"Deliver accepted cargo but take nothing on board.",
]
const LOAD_RATE := 32.0        # units per day per cargo unit (wagon / truck body)
const FEEDER_SHARE := 0.75
const MIN_DWELL := 0.2

var world: World
var id := 0
var name := ""
var number := 0
var is_train := false
var units: Array = []          # {m: model, c: cargo, cap: int, pk: Array of packets, flip: bool}
var orders: Array = []         # {kind: "station"|"depot", id: int, mode: Mode}
var cur := 0
var stopped := true
var in_depot := true
var depot_id := -1
var send_to_depot := false     # player asked: go to a depot and stop there
var status := "In depot"
var warning := ""              # order / route problem shown to the player
var speed := 0.0
var loading := false
var dwell := 0.0               # remaining unloading time
var load_time := 0.0
var load_acc := 0.0
var cur_station := -1
var profit_year := 0.0
var profit_last := 0.0
var income_total := 0.0
var age_days := 0
var price := 0.0
var wait_days := 0.0
var stuck_noted := false
var last_income := 0.0
var trip_log: Array = []       # recent: {day, text}

func _init(w: World) -> void:
	world = w

# --- Interface overridden by subclasses ------------------------------------------
func update(_dt: float) -> void:
	pass

func world_position() -> Vector3:
	return Vector3.ZERO

func type_name() -> String:
	return "Vehicle"

func running_cost() -> float:
	var r := 0.0
	for u in units:
		r += C.VEHICLES[u.m].running
	return r

var _vmax := -1.0
var _status_key := -999

func max_speed() -> float:
	if _vmax < 0.0:
		_vmax = 99.0
		for u in units:
			_vmax = minf(_vmax, C.VEHICLES[u.m].speed)
	return _vmax

## Set the "heading for" status only when the target changes (cheap per tick).
func set_heading_status() -> void:
	var k := -2 if send_to_depot else cur
	if k == _status_key and status.begins_with("Heading"):
		return
	_status_key = k
	if send_to_depot:
		status = "Heading for depot"
	elif not orders.is_empty():
		status = "Heading for %s" % order_target_name(current_order())

func on_removed() -> void:
	pass

func can_use_station(_st: Station) -> bool:
	return true

func income_category() -> int:
	return C.Fin.INCOME_TRAIN if is_train else C.Fin.INCOME_ROAD

# --- Periodic -----------------------------------------------------------------
func daily() -> void:
	age_days += 1
	if not in_depot:
		age_packets(1.0)
	if not (in_depot and stopped):
		var c := running_cost() / 365.0
		world.company.spend(C.Fin.RUNNING, c)
		profit_year -= c

func monthly() -> void:
	pass

func yearly() -> void:
	profit_last = profit_year
	profit_year = 0.0

func value() -> float:
	return price * maxf(0.15, 1.0 - age_days / (365.0 * 25.0))

# --- Cargo ----------------------------------------------------------------------
func cargo_amount(u: Dictionary) -> int:
	var t := 0
	for p in u.pk:
		t += p.a
	return t

func total_load() -> int:
	var t := 0
	for u in units:
		t += cargo_amount(u)
	return t

func total_capacity() -> int:
	var t := 0
	for u in units:
		t += u.cap
	return t

func load_by_cargo() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(C.CARGO_COUNT)
	for u in units:
		if u.cap > 0:
			out[u.c] += cargo_amount(u)
	return out

func cap_by_cargo() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(C.CARGO_COUNT)
	for u in units:
		if u.cap > 0:
			out[u.c] += u.cap
	return out

func cargo_summary() -> String:
	var l := load_by_cargo()
	var cp := cap_by_cargo()
	var parts: Array = []
	for c in C.CARGO_COUNT:
		if cp[c] > 0:
			parts.append("%s: %d/%d" % [C.cargo_name(c), l[c], cp[c]])
	return ", ".join(parts) if not parts.is_empty() else "No cargo space"

func age_packets(dt: float) -> void:
	for u in units:
		for p in u.pk:
			p.days += dt

# --- Orders -----------------------------------------------------------------------
func current_order() -> Dictionary:
	if orders.is_empty():
		return {}
	cur = clampi(cur, 0, orders.size() - 1)
	return orders[cur]

func order_target_name(o: Dictionary) -> String:
	if o.is_empty():
		return "nowhere"
	if o.kind == "depot":
		return "depot"
	var st: Station = world.stations.get(o.id)
	return st.name if st else "a removed station"

func next_order() -> void:
	if orders.is_empty():
		return
	cur = (cur + 1) % orders.size()

## Problems with the order list, for the route editor.
func order_problems() -> Array:
	var out: Array = []
	var nst := 0
	for i in orders.size():
		var o: Dictionary = orders[i]
		if o.kind == "station":
			var st: Station = world.stations.get(o.id)
			if st == null:
				out.append("Order %d: the station has been removed." % (i + 1))
			elif not can_use_station(st):
				out.append("Order %d: %s has no %s." % [i + 1, st.name, station_need()])
			else:
				nst += 1
		elif o.kind == "depot" and not world.depots.has(o.id):
			out.append("Order %d: the depot has been removed." % (i + 1))
	if orders.size() > 0 and nst < 2 and _carries_cargo():
		out.append("Add at least two stations so the vehicle can carry cargo between them.")
	return out

func _carries_cargo() -> bool:
	for u in units:
		if u.cap > 0:
			return true
	return false

func station_need() -> String:
	return "suitable stop"

# --- Arrival: unload, then progressive loading ------------------------------------------
func begin_station_stop(st: Station) -> void:
	var o := current_order()
	var mode: int = o.get("mode", Mode.NORMAL)
	loading = true
	cur_station = st.id
	load_time = 0.0
	load_acc = 0.0
	var moved := 0
	var income := 0.0
	var accepted := {}
	for u in units:
		if u.cap <= 0 or u.pk.is_empty():
			continue
		var c: int = u.c
		if not accepted.has(c):
			accepted[c] = world.cargo.station_accepts(st, c)
		var keep: Array = []
		for pk in u.pk:
			var acc: bool = accepted[c] and pk.src != st.id and mode != Mode.TRANSFER
			if acc:
				var inc := world.cargo.deliver(st, c, pk)
				income += inc
				profit_year += inc - pk.fs
				income_total += inc - pk.fs
				moved += pk.a
			elif mode == Mode.TRANSFER or mode == Mode.UNLOAD:
				var dist := float(absi(st.x - pk.sx) + absi(st.y - pk.sy))
				var credit := maxf(0.0, CargoSystem.payment(c, pk.a, dist, pk.days) * FEEDER_SHARE - pk.fs)
				var tp: Dictionary = pk.duplicate()
				tp.fs = pk.fs + credit
				tp.ex = id
				var put: int = st.add_packet(c, tp, world.storage_cap)
				if put > 0:
					var frac := float(put) / float(pk.a)
					profit_year += credit * frac
					income_total += credit * frac
					moved += put
					if put < pk.a:
						var rest: Dictionary = pk.duplicate()
						rest.a = pk.a - put
						rest.fs = pk.fs * (1.0 - frac)
						keep.append(rest)
				else:
					keep.append(pk)
			else:
				keep.append(pk)
		u.pk = keep
	if moved > 0:
		cargo_changed()
	if income > 0.0:
		world.company.earn(income_category(), income)
		last_income = income
		world.vehicle_income.emit(self, income)
		_log("Delivered to %s: %s" % [st.name, C.money(income)])
	dwell = MIN_DWELL + moved / (LOAD_RATE * maxf(1.0, float(_cargo_units())))
	if moved > 0:
		world.vehicle_sound.emit(self, "unload")

func _cargo_units() -> int:
	var n := 0
	for u in units:
		if u.cap > 0:
			n += 1
	return n

func _log(text: String) -> void:
	trip_log.push_front({"day": world.day, "text": text})
	if trip_log.size() > 8:
		trip_log.pop_back()

## Advance loading by dt days. Returns true when the vehicle may depart.
func station_tick(dt: float) -> bool:
	var st: Station = world.stations.get(cur_station)
	if st == null:
		loading = false
		return true
	var o := current_order()
	var mode: int = o.get("mode", Mode.NORMAL)
	load_time += dt
	if dwell > 0.0:
		dwell -= dt
		status = "Unloading at %s" % st.name
		return false
	var may_load := mode == Mode.NORMAL or mode == Mode.FULL
	if not may_load:
		return true
	for u in units:
		if u.cap > 0:
			st.last_pickup[u.c] = world.day
	load_acc += LOAD_RATE * dt
	var budget := int(load_acc)
	load_acc -= budget
	var loaded_any := false
	var room_left := false
	var avail_left := false
	for u in units:
		if u.cap <= 0:
			continue
		var room: int = u.cap - cargo_amount(u)
		if room <= 0:
			continue
		var take := mini(room, budget)
		var got := _take_from(st, u, take)
		if got > 0:
			loaded_any = true
			world.cargo.picked_up(st, u.c, got)
		if cargo_amount(u) < u.cap:
			room_left = true
			if _available(st, u.c) > 0:
				avail_left = true
	if loaded_any:
		cargo_changed()
		status = "Loading at %s" % st.name
		if randf() < 0.02:
			world.vehicle_sound.emit(self, "load")
		return false
	if not room_left:
		return load_time > MIN_DWELL
	if avail_left:
		return false
	if mode == Mode.FULL:
		status = "Waiting for full load at %s" % st.name
		return false
	return load_time > MIN_DWELL

func _available(st: Station, c: int) -> int:
	var n := 0
	for p in st.waiting[c]:
		if p.ex != id:
			n += p.a
	return n

func _take_from(st: Station, u: Dictionary, amount: int) -> int:
	if amount <= 0:
		return 0
	var c: int = u.c
	var got := 0
	var lst: Array = st.waiting[c]
	var i := 0
	while i < lst.size() and got < amount:
		var p: Dictionary = lst[i]
		if p.ex == id:
			i += 1
			continue
		var n: int = mini(p.a, amount - got)
		var part: Dictionary = p.duplicate()
		part.a = n
		part.ex = -1
		if n < p.a:
			part.fs = p.fs * float(n) / float(p.a)
			p.fs -= part.fs
			p.a -= n
			i += 1
		else:
			lst.remove_at(i)
		_merge_into(u, part)
		got += n
	return got

func _merge_into(u: Dictionary, part: Dictionary) -> void:
	for q in u.pk:
		if q.src == part.src and absf(q.days - part.days) < 4.0:
			var tot: int = q.a + part.a
			q.days = (q.days * q.a + part.days * part.a) / float(tot)
			q.fs += part.fs
			q.a = tot
			return
	u.pk.append(part)

func cargo_changed() -> void:
	pass

func finish_station_stop() -> void:
	var st: Station = world.stations.get(cur_station)
	if st and total_load() > 0:
		_log("Left %s with %s" % [st.name, cargo_summary()])
	loading = false
	cur_station = -1
	next_order()

# --- Persistence -------------------------------------------------------------------
func base_dict() -> Dictionary:
	return {"id": id, "name": name, "number": number, "units": units, "orders": orders, "cur": cur,
		"stopped": stopped, "in_depot": in_depot, "depot_id": depot_id, "send_to_depot": send_to_depot,
		"speed": speed, "loading": loading, "dwell": dwell, "load_time": load_time, "cur_station": cur_station,
		"profit_year": profit_year, "profit_last": profit_last, "income_total": income_total,
		"age_days": age_days, "price": price, "trip_log": trip_log}

func base_from(d: Dictionary) -> void:
	for k in ["id", "name", "number", "units", "orders", "cur", "stopped", "in_depot", "depot_id", "send_to_depot",
			"speed", "loading", "dwell", "load_time", "cur_station", "profit_year", "profit_last",
			"income_total", "age_days", "price", "trip_log"]:
		if d.has(k):
			set(k, d[k])
	# JSON-style loads may give floats for ints.
	id = int(id); number = int(number); cur = int(cur); depot_id = int(depot_id)
	cur_station = int(cur_station); age_days = int(age_days)
