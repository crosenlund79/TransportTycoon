class_name CargoSystem
extends RefCounted
## Industries, towns and stations exchanging cargo. Cargo only enters a
## station after a vehicle has tried to load it there, and only leaves the
## network when a vehicle unloads it at an accepting station.

const IND_OUT_CAP_MONTHS := 2.5
const IND_IN_CAP := 1000.0
const PASS_PER_POP_MONTH := 0.22
const GROWTH_INTERVAL := 10
const GROWTH_COST := 4.0
const HOUSE_STYLES := [
	{"pop": [6, 12], "floors": [1, 1]},
	{"pop": [12, 22], "floors": [2, 2]},
	{"pop": [20, 34], "floors": [2, 3]},
	{"pop": [34, 64], "floors": [3, 5]},
	{"pop": [64, 110], "floors": [5, 8]},
]

var world: World
var map: MapData
var _pass_acc := {}      # station id -> fractional passengers

func _init(w: World) -> void:
	world = w
	map = w.map

# =============================================================================
# Station catchment and acceptance
# =============================================================================

func station_tiles_changed(st: Station) -> void:
	if st.tiles.is_empty():
		return
	var sx := 0.0
	var sy := 0.0
	var covered := {}
	for t in st.tiles:
		var x: int = t % map.w
		var y: int = t / map.w
		sx += x
		sy += y
		var r: int = C.STATION_CATCHMENT.get(map.stile_kind(t), 3)
		for yy in range(maxi(0, y - r), mini(map.h, y + r + 1)):
			for xx in range(maxi(0, x - r), mini(map.w, x + r + 1)):
				covered[yy * map.w + xx] = true
	st.x = int(round(sx / st.tiles.size()))
	st.y = int(round(sy / st.tiles.size()))
	st.catchment = PackedInt32Array(covered.keys())
	refresh_station(st)
	world.station_changed.emit(st)

func refresh_station(st: Station) -> void:
	var inds := {}
	var hs: Array = []
	for t in st.catchment:
		var k := map.occ_kind(t)
		if k == C.Occ.INDUSTRY:
			inds[map.occ_id(t)] = true
		elif k == C.Occ.HOUSE:
			hs.append(map.occ_id(t))
	st.industries = inds.keys()
	st.houses = hs
	_compute_acceptance(st)

func _compute_acceptance(st: Station) -> void:
	st.acceptance.fill(0.0)
	for bid in st.houses:
		var b: Dictionary = world.buildings[bid]
		st.acceptance[C.Cargo.PASSENGERS] += minf(1.0, b.pop / 14.0)
		st.acceptance[C.Cargo.GOODS] += [0.0, 0.0, 0.25, 0.5, 0.75][b.style]
	for iid in st.industries:
		var ind: Industry = world.industries[iid]
		for c in ind.accepts_list():
			st.acceptance[c] += 8.0

## Dynamic acceptance check used when unloading.
func station_accepts(st: Station, c: int) -> bool:
	if c == C.Cargo.PASSENGERS or c == C.Cargo.GOODS:
		var town_acc := 0.0
		for bid in st.houses:
			var b: Dictionary = world.buildings[bid]
			town_acc += minf(1.0, b.pop / 14.0) if c == C.Cargo.PASSENGERS else [0.0, 0.0, 0.25, 0.5, 0.75][b.style]
		if town_acc >= 1.0:
			return true
	for iid in st.industries:
		var ind: Industry = world.industries[iid]
		if c in ind.accepts_list() and ind.in_stock[c] < IND_IN_CAP:
			return true
	return false

## Why a station does not accept a cargo (for player feedback).
func acceptance_reason(st: Station, c: int) -> String:
	for iid in st.industries:
		var ind: Industry = world.industries[iid]
		if c in ind.accepts_list() and ind.in_stock[c] >= IND_IN_CAP:
			return "%s storage is full" % ind.name
	if c == C.Cargo.GOODS and not st.houses.is_empty():
		return "only dense town centres accept goods"
	return "no building nearby accepts %s" % C.cargo_name(c).to_lower()

func recompute_all() -> void:
	for st in world.stations.values():
		station_tiles_changed(st)

func stations_near_industry(ind: Industry) -> Array:
	var out: Array = []
	for st in world.stations.values():
		if ind.id in st.industries:
			out.append(st)
	return out

# =============================================================================
# Daily processing
# =============================================================================

func daily() -> void:
	for ind in world.industries:
		_industry_day(ind)
	_passengers_day()
	if world.day % GROWTH_INTERVAL == 0:
		for t in world.towns:
			_town_growth_tick(t)

func _out_cap(ind: Industry, c: int) -> float:
	if ind.is_primary():
		return maxf(300.0, ind.rate[c] * IND_OUT_CAP_MONTHS)
	return 600.0

func _industry_day(ind: Industry) -> void:
	var produced_any := false
	var status := ""
	if ind.is_primary():
		for c in ind.produces():
			if ind.out_stock[c] >= _out_cap(ind, c):
				status = "Storage full: production halted. Collect the %s!" % C.cargo_name(c).to_lower()
				continue
			ind.acc += ind.rate[c] / 30.0
			var n := int(ind.acc)
			ind.acc -= n
			if n > 0:
				ind.out_stock[c] += n
				ind.prod_month[c] += n
				produced_any = true
	else:
		var cap_day := C.PROCESS_CAPACITY / 30.0
		var accepts := ind.accepts_list()
		var avail := 1e9
		for c in accepts:
			avail = minf(avail, ind.in_stock[c])
		if ind.type == C.Ind.POWER:
			var burn := minf(ind.in_stock[C.Cargo.COAL], 60.0)
			if burn > 0:
				ind.in_stock[C.Cargo.COAL] -= burn
				produced_any = true
			status = "Generating electricity" if burn > 0 else "Waiting for coal deliveries"
		else:
			var outc: int = ind.produces()[0]
			var room := _out_cap(ind, outc) - ind.out_stock[outc]
			var n2 := floorf(minf(minf(avail, cap_day), room))
			if n2 >= 1.0:
				for c in accepts:
					ind.in_stock[c] -= n2
				ind.out_stock[outc] += n2
				ind.prod_month[outc] += int(n2)
				produced_any = true
			elif room < 1.0:
				status = "Output storage full: production halted"
			else:
				var missing: Array = []
				for c in accepts:
					if ind.in_stock[c] < 1.0:
						missing.append(C.cargo_name(c).to_lower())
				status = "Waiting for %s" % " and ".join(missing)
	ind.working = produced_any
	if status == "":
		status = "Producing" if produced_any else "Idle"
	if produced_any and status == "Producing" and not ind.is_primary():
		status = "Processing deliveries"
	ind.status = status
	_distribute(ind)

func _distribute(ind: Industry) -> void:
	for c in ind.produces():
		var stock := ind.out_stock[c]
		if stock < 1.0:
			continue
		var cands: Array = []
		for st in world.stations.values():
			if ind.id in st.industries and world.day - st.last_pickup[c] <= C.SERVICE_MEMORY_DAYS:
				cands.append(st)
		if cands.is_empty():
			continue
		var share := floorf(stock / cands.size())
		if share < 1.0:
			share = floorf(stock)
			cands = [cands[world.day % cands.size()]]
		for st in cands:
			var moved: int = st.add_packet(c, {"a": int(share), "src": st.id, "sx": st.x, "sy": st.y, "days": 0.0, "fs": 0.0, "ex": -1}, world.storage_cap)
			ind.out_stock[c] -= moved
			ind.trans_month[c] += moved

func _passengers_day() -> void:
	# Houses covered by several served stations split their passengers.
	var cover := {}
	var served: Array = []
	for st in world.stations.values():
		if world.day - st.last_pickup[C.Cargo.PASSENGERS] > C.SERVICE_MEMORY_DAYS:
			continue
		served.append(st)
		for bid in st.houses:
			cover[bid] = cover.get(bid, 0) + 1
	for st in served:
		var amount := 0.0
		for bid in st.houses:
			var b: Dictionary = world.buildings[bid]
			amount += b.pop * PASS_PER_POP_MONTH / 30.0 / cover[bid]
		var acc: float = _pass_acc.get(st.id, 0.0) + amount
		var n := int(acc)
		_pass_acc[st.id] = acc - n
		if n <= 0:
			continue
		var moved: int = st.add_packet(C.Cargo.PASSENGERS, {"a": n, "src": st.id, "sx": st.x, "sy": st.y, "days": 0.0, "fs": 0.0, "ex": -1}, world.storage_cap)
		if st.town_id >= 0:
			world.towns[st.town_id].pass_gen_month += moved

func potential_passengers(t: Town) -> int:
	return int(t.population * PASS_PER_POP_MONTH)

# =============================================================================
# Delivery and payment
# =============================================================================

static func payment(c: int, amount: int, dist: float, days: float) -> float:
	var cd: Dictionary = C.CARGO[c]
	var tf := 1.0
	if days > cd.d1:
		tf = clampf(1.0 - (days - cd.d1) / float(cd.d2), 0.25, 1.0)
	return amount * cd.rate * dist * tf

## Deliver a packet at a station. Returns the income (0 if not accepted).
func deliver(st: Station, c: int, pk: Dictionary) -> float:
	var dist := float(absi(st.x - pk.sx) + absi(st.y - pk.sy))
	var income := payment(c, pk.a, dist, pk.days)
	# Feed accepting industries / towns.
	var fed := false
	for iid in st.industries:
		var ind: Industry = world.industries[iid]
		if c in ind.accepts_list() and ind.in_stock[c] < IND_IN_CAP:
			ind.in_stock[c] = minf(IND_IN_CAP, ind.in_stock[c] + pk.a)
			ind.recv_month[c] += pk.a
			fed = true
			break
	if not fed and st.town_id >= 0 and c == C.Cargo.GOODS:
		var t: Town = world.towns[st.town_id]
		t.goods_month += pk.a
		t.set_meta("recent_goods", t.get_meta("recent_goods", 0) + pk.a)
	st.received_month[c] += pk.a
	st.deliveries.push_front({"day": world.day, "cargo": c, "amount": pk.a, "income": income})
	if st.deliveries.size() > 12:
		st.deliveries.pop_back()
	world.cargo_delivered.emit(st, c, pk.a, income)
	return income

## Called when a vehicle picks up cargo (town statistics, service memory).
func picked_up(st: Station, c: int, amount: int) -> void:
	st.picked_month[c] += amount
	if c == C.Cargo.PASSENGERS and st.town_id >= 0 and amount > 0:
		var t: Town = world.towns[st.town_id]
		t.pass_trans_month += amount
		t.set_meta("recent_pass", t.get_meta("recent_pass", 0) + amount)

# =============================================================================
# Monthly statistics
# =============================================================================

func monthly() -> void:
	for ind in world.industries:
		ind.last_prod = ind.prod_month.duplicate()
		ind.last_trans = ind.trans_month.duplicate()
		ind.last_recv = ind.recv_month.duplicate()
		var p := 0
		var t := 0
		for c in C.CARGO_COUNT:
			p += ind.prod_month[c]
			t += ind.trans_month[c]
		ind.history.append({"p": p, "t": t})
		if ind.history.size() > 12:
			ind.history.pop_front()
		ind.prod_month.fill(0)
		ind.trans_month.fill(0)
		ind.recv_month.fill(0)
	for st in world.stations.values():
		st.last_received = st.received_month.duplicate()
		st.last_picked = st.picked_month.duplicate()
		st.received_month.fill(0)
		st.picked_month.fill(0)
		_compute_acceptance(st)
	for t2 in world.towns:
		t2.last_pass_gen = t2.pass_gen_month
		t2.last_pass_trans = t2.pass_trans_month
		t2.last_goods = t2.goods_month
		t2.pass_gen_month = 0
		t2.pass_trans_month = 0
		t2.goods_month = 0
		t2.history.append(t2.population)
		if t2.history.size() > 24:
			t2.history.pop_front()

# =============================================================================
# Towns: houses and growth
# =============================================================================

func add_house(town: Town, x: int, y: int, style: int, rng: RandomNumberGenerator) -> int:
	var i := map.idx(x, y)
	var sd: Dictionary = HOUSE_STYLES[style]
	var id := world.next_building
	world.next_building += 1
	var pop := rng.randi_range(sd.pop[0], sd.pop[1])
	var floors := rng.randi_range(sd.floors[0], sd.floors[1])
	world.buildings[id] = {"id": id, "tile": i, "town": town.id, "style": style, "pop": pop, "floors": floors,
		"variant": rng.randi_range(0, 7), "rot": rng.randi_range(0, 3)}
	map.set_occ(i, C.Occ.HOUSE, id)
	map.trees[i] = 0
	if map.ground[i] != C.Ground.PAVED:
		map.ground[i] = C.Ground.GRASS
	town.houses.append(id)
	town.population += pop
	return id

func remove_house(id: int) -> void:
	var b: Dictionary = world.buildings[id]
	var town: Town = world.towns[b.town]
	town.houses.erase(id)
	town.population -= b.pop
	map.occ[b.tile] = 0
	world.buildings.erase(id)
	for st in world.stations.values():
		if id in st.houses:
			refresh_station(st)

func house_spot_ok(x: int, y: int) -> bool:
	if not map.inb(x, y):
		return false
	var i := map.idx(x, y)
	if map.occ[i] != 0 or map.road[i] != 0 or map.rail[i] != 0 or map.is_water(x, y) or map.bridge_over.has(i):
		return false
	if map.tile_max(x, y) - map.tile_min(x, y) > 1:
		return false
	# Must touch a road
	for e in 4:
		var nx := x + C.DX[e]
		var ny := y + C.DY[e]
		if map.inb(nx, ny) and map.road[map.idx(nx, ny)] != 0 and map.occ_kind(map.idx(nx, ny)) != C.Occ.DEPOT:
			return true
	return false

func style_for(town: Town, x: int, y: int, rng: RandomNumberGenerator) -> int:
	var d := Vector2(x - town.cx, y - town.cy).length()
	var big := town.population > 800
	if d < 2.5 and big:
		return 4 if rng.randf() < 0.6 else 3
	if d < 4.5:
		return 3 if rng.randf() < (0.6 if big else 0.3) else 2
	if d < 7:
		return 2 if rng.randf() < 0.4 else 1
	return 1 if rng.randf() < 0.5 else 0

func _town_growth_tick(t: Town) -> void:
	var recent_pass: int = t.get_meta("recent_pass", 0)
	var recent_goods: int = t.get_meta("recent_goods", 0)
	t.set_meta("recent_pass", 0)
	t.set_meta("recent_goods", 0)
	t.growth += 0.25 + recent_pass / 40.0 + recent_goods / 20.0
	var built := 0
	while t.growth >= GROWTH_COST and built < 3:
		t.growth -= GROWTH_COST
		if grow_town(t):
			built += 1

## Add one building to the town (new house, extended street, or rebuild).
func grow_town(t: Town) -> bool:
	var rng := world.rng
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	var r := t.radius + 2
	for y in range(t.cy - r, t.cy + r + 1):
		for x in range(t.cx - r, t.cx + r + 1):
			if not house_spot_ok(x, y):
				continue
			var d := Vector2(x - t.cx, y - t.cy).length() + rng.randf() * 3.0
			if d < best_d:
				best_d = d
				best = Vector2i(x, y)
	if best.x >= 0:
		if not map.is_flat(best.x, best.y):
			map.level_tile(best.x, best.y, map.tile_max(best.x, best.y))
		var id := add_house(t, best.x, best.y, style_for(t, best.x, best.y, rng), rng)
		_after_town_change(t, world.buildings[id].tile)
		return true
	# Rebuild a small house near the centre into a larger one.
	var cand: Array = []
	for bid in t.houses:
		var b: Dictionary = world.buildings[bid]
		var bx: int = b.tile % map.w
		var by: int = b.tile / map.w
		var want := style_for(t, bx, by, rng)
		if want > b.style:
			cand.append(bid)
	if not cand.is_empty() and rng.randf() < 0.5:
		var bid2: int = cand[rng.randi_range(0, cand.size() - 1)]
		var b2: Dictionary = world.buildings[bid2]
		var style := mini(4, b2.style + 1)
		var sd: Dictionary = HOUSE_STYLES[style]
		var newpop := rng.randi_range(sd.pop[0], sd.pop[1])
		t.population += newpop - b2.pop
		b2.pop = newpop
		b2.style = style
		b2.floors = rng.randi_range(sd.floors[0], sd.floors[1])
		_after_town_change(t, b2.tile)
		return true
	# Extend a street outward.
	t.radius = mini(t.radius + 1, 16)
	for attempt in 12:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(t.radius * 0.5, t.radius)
		var sx := clampi(t.cx + int(cos(ang) * dist), 1, map.w - 2)
		var sy := clampi(t.cy + int(sin(ang) * dist), 1, map.h - 2)
		if map.road[map.idx(sx, sy)] == 0 or map.occ[map.idx(sx, sy)] != 0:
			continue
		var e := rng.randi_range(0, 3)
		var len := rng.randi_range(2, 4)
		var ex := clampi(sx + C.DX[e] * len, 1, map.w - 2)
		var ey := clampi(sy + C.DY[e] * len, 1, map.h - 2)
		var res := world.builder.build_road(Vector2i(sx, sy), Vector2i(ex, ey), 2, true)
		if res.ok and res.new > 0 and not world.builder._road_has_bridge(res.steps):
			return true
	return false

func _after_town_change(t: Town, tile: int) -> void:
	var x := tile % map.w
	var y := tile / map.w
	for st in world.stations.values():
		if st.catchment.has(tile):
			refresh_station(st)
	world.tile_changed(x, y, x, y)
	world.town_grew.emit(t, tile)
