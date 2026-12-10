class_name Benchmark
extends RefCounted
## Builds the performance benchmark world: a flat map with a 3x3 grid of
## "rings". Each ring has two signalled one-way rail loops (outer clockwise,
## inner anticlockwise) with shared two-platform stations, and an interior
## road grid with junctions, bus stops and truck stops. Vehicles (about 40%
## trains, 60% road vehicles) are placed directly on the network and run
## real orders; none are stationary stand-ins.

const RINGS := 3
const CELL := 42
const SIZE := 38
const SIGNAL_EVERY := 5

static func build(n_vehicles: int, seed_value: int = 7) -> World:
	var w := World.new()
	w.seed = seed_value
	w.benchmark = true
	w.company.money = 1e9
	var map := w.map
	map.ground.fill(C.Ground.GRASS)
	for i in map.w * map.h:
		map.trees[i] = 1 if (i * 7919) % 13 == 0 else 0
	var rings: Array = []
	for ry in RINGS:
		for rx in RINGS:
			rings.append(_build_ring(w, 3 + rx * CELL, 3 + ry * CELL))
	w.rail_rev += 1
	w.rail.topology_changed()
	var n_trains := int(round(n_vehicles * 0.4))
	var n_road := n_vehicles - n_trains
	# Distribute trains over the 18 loops and road vehicles over the 9 grids.
	var loops: Array = []
	for r in rings:
		loops.append(r.outer)
		loops.append(r.inner)
	var per_loop := PackedInt32Array()
	per_loop.resize(loops.size())
	for i in n_trains:
		per_loop[i % loops.size()] += 1
	var tid := 0
	for li in loops.size():
		var lp: Dictionary = loops[li]
		var k := per_loop[li]
		if k == 0:
			continue
		var states: Array = lp.states
		var spacing := float(states.size()) / k
		for j in k:
			var models: Array = ["loco_diesel", "wagon_pass", "wagon_pass", "wagon_goods"] if tid % 2 == 0 else ["loco_steam", "wagon_coal", "wagon_coal", "wagon_ore"]
			var t: Train = _new_train(w, models)
			var head_i := int(j * spacing) % states.size()
			var covered: Array = []
			var len_acc := 0.0
			var idx := head_i
			while len_acc < t.length + 0.2:
				covered.push_front(states[idx])
				len_acc += Track.piece_length(map, states[idx].x)
				idx = (idx - 1 + states.size()) % states.size()
			t.place_on(covered)
			t.orders = [{"kind": "station", "id": lp.st_a, "mode": 0}, {"kind": "station", "id": lp.st_b, "mode": 0}]
			t.stopped = false
			tid += 1
	var per_ring := PackedInt32Array()
	per_ring.resize(rings.size())
	for i in n_road:
		per_ring[i % rings.size()] += 1
	var rv := 0
	for ri in rings.size():
		var r: Dictionary = rings[ri]
		var slots: Array = r.road_slots
		var k2 := per_ring[ri]
		if k2 == 0:
			continue
		var step := maxi(1, slots.size() / k2)
		for j in k2:
			var slot: int = slots[(j * step) % slots.size()]
			var model: String = ["bus", "truck_light", "truck_heavy"][rv % 3]
			var v := RoadVehicle.new(w)
			var cargo: int = C.VEHICLES[model].cargo
			v.setup(model, cargo)
			v.price = C.VEHICLES[model].price
			w.add_vehicle(v)
			v.number = v.id
			v.name = "%s %d" % [v.type_name(), v.id]
			v.place(slot, 0.6)
			var stops: Array = r.bus_stops if model == "bus" else r.truck_stops
			var ords: Array = []
			for sid in stops:
				ords.append({"kind": "station", "id": sid, "mode": 0})
			if rv % 2 == 1:
				ords.reverse()
			v.orders = ords
			v.cur = j % ords.size()
			v.stopped = false
			rv += 1
	return w

static func _new_train(w: World, models: Array) -> Train:
	var t := Train.new(w)
	t.set_consist(models)
	t.price = w.consist_price(models)
	w.add_vehicle(t)
	t.number = t.id
	t.name = "Train %d" % t.id
	return t

static func _rp(map: MapData, x: int, y: int, p: int) -> void:
	map.rail[map.idx(x, y)] |= 1 << p

## Single-track rectangular loop using one diagonal piece per corner.
static func _loop(map: MapData, x0: int, y0: int, x1: int, y1: int) -> void:
	for x in range(x0 + 1, x1):
		_rp(map, x, y0, 1)
		_rp(map, x, y1, 1)
	for y in range(y0 + 1, y1):
		_rp(map, x0, y, 0)
		_rp(map, x1, y, 0)
	_rp(map, x1, y0, 4)   # W-S
	_rp(map, x1, y1, 5)   # N-W
	_rp(map, x0, y1, 2)   # E-N
	_rp(map, x0, y0, 3)   # S-E

static func _walk(map: MapData, start: Vector2i) -> Array:
	var out: Array = [start]
	var succ: Array = []
	var cur := start
	for i in 4000:
		Track.successors(map, cur.x, cur.y, succ)
		if succ.is_empty():
			break
		cur = succ[0]
		if cur == start:
			break
		out.append(cur)
	return out

static func _build_ring(w: World, x0: int, y0: int) -> Dictionary:
	var map := w.map
	var x1 := x0 + SIZE
	var y1 := y0 + SIZE
	_loop(map, x0, y0, x1, y1)
	_loop(map, x0 + 1, y0 + 1, x1 - 1, y1 - 1)
	var b := w.builder
	var sx := x0 + 8
	var st_top: Station = b.build_station(Rect2i(sx, y0, 4, 2), 1, true).station
	var st_bot: Station = b.build_station(Rect2i(x1 - 12, y1 - 1, 4, 2), 1, true).station
	# Outer loop runs clockwise (east along the top row): state dir 1 on piece E-W.
	var outer_start := Vector2i(map.idx(x0 + 2, y0) * 8 + 1, 1)
	var inner_start := Vector2i(map.idx(x0 + 3, y0 + 1) * 8 + 1, 0)
	var outer := _walk(map, outer_start)
	var inner := _walk(map, inner_start)
	_signals(map, outer)
	_signals(map, inner)
	# Road grid inside.
	var rx0 := x0 + 5
	var ry0 := y0 + 5
	var rx1 := x1 - 5
	var ry1 := y1 - 5
	var mx := (rx0 + rx1) / 2
	var my := (ry0 + ry1) / 2
	b.build_road(Vector2i(rx0, ry0), Vector2i(rx1, ry0), 1, true)
	b.build_road(Vector2i(rx1, ry0), Vector2i(rx1, ry1), 1, true)
	b.build_road(Vector2i(rx1, ry1), Vector2i(rx0, ry1), 1, true)
	b.build_road(Vector2i(rx0, ry1), Vector2i(rx0, ry0), 1, true)
	b.build_road(Vector2i(rx0, my), Vector2i(rx1, my), 1, true)
	b.build_road(Vector2i(mx, ry0), Vector2i(mx, ry1), 1, true)
	var bus_stops: Array = []
	var truck_stops: Array = []
	for p in [Vector2i(rx0 + 4, ry0), Vector2i(rx1 - 4, ry1), Vector2i(mx + 4, my)]:
		var r := b.build_stop(p, C.STile.BUS, 1, true)
		if r.ok:
			bus_stops.append(r.station.id)
	for p2 in [Vector2i(rx0, ry0 + 4), Vector2i(rx1, ry1 - 4), Vector2i(mx, my + 4)]:
		var r2 := b.build_stop(p2, C.STile.TRUCK, 0, true)
		if r2.ok:
			truck_stops.append(r2.station.id)
	# Starting slots: straight plain road tiles, both directions.
	var slots: Array = []
	for y in range(ry0, ry1 + 1):
		for x in range(rx0, rx1 + 1):
			var i := map.idx(x, y)
			var bits: int = map.road[i]
			if map.occ[i] != 0:
				continue
			if bits == 10:
				if (x + y) % 3 == 0:
					slots.append(RoadNet.mv(i, C.W, C.E))
				elif (x + y) % 3 == 1:
					slots.append(RoadNet.mv(i, C.E, C.W))
			elif bits == 5:
				if (x + y) % 3 == 0:
					slots.append(RoadNet.mv(i, C.N, C.S))
				elif (x + y) % 3 == 1:
					slots.append(RoadNet.mv(i, C.S, C.N))
	w.roads.topology_changed()
	return {"outer": {"states": outer, "st_a": st_top.id, "st_b": st_bot.id},
		"inner": {"states": inner, "st_a": st_bot.id, "st_b": st_top.id},
		"road_slots": slots, "bus_stops": bus_stops, "truck_stops": truck_stops}

static func _signals(map: MapData, states: Array) -> void:
	var since := 0
	for s in states:
		since += 1
		var t: int = s.x >> 3
		if since < SIGNAL_EVERY:
			continue
		if map.occ_kind(t) != C.Occ.NONE or (s.x & 7) > 1:
			continue
		var bits: int = map.rail[t]
		if bits != 1 and bits != 2:
			continue
		var ex := Track.state_exit(map, s.x, s.y)
		var nx: int = ex.x + C.DX[ex.z]
		var ny: int = ex.y + C.DY[ex.z]
		if not map.inb(nx, ny):
			continue
		var ni := map.idx(nx, ny)
		var nb: int = map.rail[ni]
		if map.occ_kind(ni) != C.Occ.NONE or (nb != 1 and nb != 2):
			continue
		var bit := 1 if MapData.edge_positive(ex.z) else 2
		map.signals[map.edge_key(ex.x, ex.y, ex.z)] = bit
		since = 0
