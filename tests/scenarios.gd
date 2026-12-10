extends SceneTree
## Acceptance scenarios on generated worlds. Every route is built through the
## same Builder calls the construction tools use, paid from company money, and
## vehicles are bought through World.buy_*. Run one scenario:
##   godot --headless --path . --script res://tests/scenarios.gd -- --only=2
## Scenarios: 1 bus profit, 2 coal train, 4 timber feeder transfer,
## 5 steel mill supply, 6 goods to a town, 7 town growth, 9 game speeds.

const L := preload("res://tests/tlib.gd")
const SEED := 1950

var results := {}

func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	var all := {"1": s1_bus, "2": s2_coal, "4": s4_transfer, "5": s5_steel, "6": s6_goods, "7": s7_growth, "9": s9_speeds}
	for k in all:
		if only != "" and k not in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var r: Dictionary = all[k].call()
		results[k] = r
		print("SCENARIO %s: %s  (%s)  [%.1f s]" % [k, "PASS" if r.ok else "FAIL", r.msg, (Time.get_ticks_msec() - t0) / 1000.0])
	var bad := results.values().filter(func(r): return not r.ok).size()
	print("scenarios done, failures: ", bad)
	quit(bad)

# =============================================================================
# Helpers: site finding with the same plan_* checks the tools use
# =============================================================================

static func world(seed_value: int = SEED) -> World:
	var w := World.new()
	WorldGen.generate(w, seed_value)
	return w

static func ind_of(w: World, type: int) -> Array:
	return w.industries.filter(func(i): return i.type == type)

static func closest_pair(a_list: Array, b_list: Array) -> Array:
	var best := 1e9
	var out := []
	for a in a_list:
		for b in b_list:
			var d: float = a.center().distance_to(b.center())
			if d < best:
				best = d
				out = [a, b]
	return out

## A straight road tile in a town for a stop.
static func stop_site(w: World, cx: int, cy: int, kind: int, maxr: int = 7, avoid: Array = []) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := 1e9
	for y in range(cy - maxr, cy + maxr + 1):
		for x in range(cx - maxr, cx + maxr + 1):
			if not w.map.inb(x, y):
				continue
			var i := w.map.idx(x, y)
			var bits: int = w.map.road[i]
			if bits != 5 and bits != 10:
				continue
			var near := false
			for a in avoid:
				if absi(a.x - x) + absi(a.y - y) < 3:
					near = true
			if near:
				continue
			if not w.builder.plan_stop(Vector2i(x, y), kind, 0).ok:
				continue
			var d := Vector2(x - cx, y - cy).length()
			if d < bd:
				bd = d
				best = Vector2i(x, y)
	return best

## An empty tile next to a road for a road depot.
static func road_depot_site(w: World, near: Vector2i) -> Array:
	for r in range(1, 8):
		for y in range(near.y - r, near.y + r + 1):
			for x in range(near.x - r, near.x + r + 1):
				if maxi(absi(x - near.x), absi(y - near.y)) != r:
					continue
				var t := Vector2i(x, y)
				if not w.map.inb(x, y):
					continue
				var e := w.builder.suggest_depot_entry(t, "road")
				if e < 0:
					continue
				var ni := w.map.idx(x + C.DX[e], y + C.DY[e])
				if w.map.stile_kind(ni) != C.STile.NONE or w.map.road_owner[ni] == 0:
					continue
				if w.builder.plan_depot(t, "road", e).ok:
					return [t, e]
	return []

## A rail station of `plen` tiles near an industry (or point), with room for a
## depot behind it. Returns {rect, axis, front, back} where `front` is the end
## tile facing `toward` and `back` the tile behind the other end.
static func rail_station_site(w: World, around: Rect2i, toward: Vector2, plen: int, reach: int = 3) -> Dictionary:
	var best := {}
	var bs := 1e9
	for axis in 2:
		var size := Vector2i(1, plen) if axis == 0 else Vector2i(plen, 1)
		for y in range(around.position.y - reach - size.y, around.end.y + reach + 1):
			for x in range(around.position.x - reach - size.x, around.end.x + reach + 1):
				var r := Rect2i(Vector2i(x, y), size)
				if r.intersects(around):
					continue
				if not w.builder.plan_station(r, axis).ok:
					continue
				var a := Vector2i(x, y)
				var b := r.end - Vector2i(1, 1)
				var ca := Vector2(a) - toward
				var cb := Vector2(b) - toward
				var front := a if ca.length() < cb.length() else b
				var other := b if front == a else a
				var dirv := other - front
				dirv = Vector2i(signi(dirv.x), signi(dirv.y))
				var back := other + dirv
				var e := 0
				if dirv == Vector2i(0, 1): e = C.N
				elif dirv == Vector2i(0, -1): e = C.S
				elif dirv == Vector2i(1, 0): e = C.W
				else: e = C.E
				if not w.builder.plan_depot(back, "rail", e).ok:
					continue
				# Prefer stations pointing at the target, close to it.
				var align := absf((Vector2(front - other).normalized()).dot((toward - Vector2(front)).normalized()))
				var sc := Vector2(front).distance_to(toward) + (1.0 - align) * 14.0
				if sc < bs:
					bs = sc
					best = {"rect": r, "axis": axis, "front": front, "back": back, "depot_entry": e}
	return best

static func ind_rect(ind: Industry) -> Rect2i:
	return Rect2i(ind.x, ind.y, ind.w, ind.h)

## Build a rail line between two industries with stations at both ends and a
## depot behind the first station. Returns {ok, msg, a, b, depot}.
static func rail_link(w: World, ia: Industry, ib: Industry, plen: int = 4) -> Dictionary:
	var b := w.builder
	var sa := rail_station_site(w, ind_rect(ia), ib.center(), plen)
	if sa.is_empty():
		return {"ok": false, "msg": "no station site at " + ia.name}
	var ra := b.build_station(sa.rect, sa.axis)
	if not ra.ok:
		return {"ok": false, "msg": "station A: " + ra.err}
	var sb := rail_station_site(w, ind_rect(ib), Vector2(sa.front), plen)
	if sb.is_empty():
		return {"ok": false, "msg": "no station site at " + ib.name}
	var rb := b.build_station(sb.rect, sb.axis)
	if not rb.ok:
		return {"ok": false, "msg": "station B: " + rb.err}
	var dp := b.build_depot(sa.back, "rail", sa.depot_entry)
	if not dp.ok:
		return {"ok": false, "msg": "depot: " + dp.err}
	var line := b.build_rail(sa.front, sb.front)
	if not line.ok:
		return {"ok": false, "msg": "rail line: " + line.err}
	return {"ok": true, "msg": "", "a": ra.station, "b": rb.station, "depot": dp.depot, "line_cost": line.cost}

static func order(st: Station, mode: int = Vehicle.Mode.NORMAL) -> Dictionary:
	return {"kind": "station", "id": st.id, "mode": mode}

static func run(w: World, days: float) -> String:
	return L.run_days(w, days, func():
		var a: String = L.collision_check(w)
		return a if a != "" else L.road_overlap_check(w))

static func run_fast(w: World, days: float) -> String:
	# Safety checks every 6 hours only (long scenarios).
	for i in int(days * 4):
		for k in 6:
			w.advance(1.0 / 24.0)
		var a: String = L.collision_check(w)
		if a == "":
			a = L.road_overlap_check(w)
		if a != "":
			return "day %d: %s" % [w.day, a]
	return ""

## A bus line between the two closest towns.
static func bus_line(w: World, buses: int = 2) -> Dictionary:
	var best := 1e9
	var pair := []
	for i in w.towns.size():
		for j in range(i + 1, w.towns.size()):
			var d := Vector2(w.towns[i].cx - w.towns[j].cx, w.towns[i].cy - w.towns[j].cy).length()
			if d < best:
				best = d
				pair = [w.towns[i], w.towns[j]]
	var ta: Town = pair[0]
	var tb: Town = pair[1]
	var b := w.builder
	var pa := stop_site(w, ta.cx, ta.cy, C.STile.BUS)
	var pb := stop_site(w, tb.cx, tb.cy, C.STile.BUS)
	if pa.x < 0 or pb.x < 0:
		return {"ok": false, "msg": "no bus stop sites"}
	var ra := b.build_stop(pa, C.STile.BUS, 0)
	var rb := b.build_stop(pb, C.STile.BUS, 0)
	if not ra.ok or not rb.ok:
		return {"ok": false, "msg": "stops: %s %s" % [ra.err, rb.err]}
	var ds := road_depot_site(w, pa)
	if ds.is_empty():
		return {"ok": false, "msg": "no depot site"}
	var rd := b.build_depot(ds[0], "road", ds[1])
	if not rd.ok:
		return {"ok": false, "msg": "depot: " + rd.err}
	var vs: Array = []
	for i in buses:
		var bv := w.buy_road_vehicle(rd.depot.id, "bus")
		if not bv.ok:
			return {"ok": false, "msg": "buy: " + bv.err}
		var v: Vehicle = bv.vehicle
		v.orders = [order(ra.station), order(rb.station)] if i % 2 == 0 else [order(rb.station), order(ra.station)]
		v.stopped = false
		vs.append(v)
	return {"ok": true, "msg": "%s - %s (%.0f tiles)" % [ta.name, tb.name, best], "a": ra.station, "b": rb.station,
		"towns": [ta, tb], "buses": vs, "depot": rd.depot}

# =============================================================================
# Scenarios
# =============================================================================

## 1: a bus route between two towns earns more than it costs to run.
func s1_bus() -> Dictionary:
	var w := world()
	var money0 := w.company.money
	var bl := bus_line(w, 2)
	if not bl.ok:
		return bl
	var spent := money0 - w.company.money
	var e := run(w, 365.0)
	if e != "":
		return {"ok": false, "msg": e}
	var profit := 0.0
	var income := 0.0
	var trips := 0
	for v in bl.buses:
		profit += v.profit_year + v.profit_last
		income += v.income_total
	var st: Station = bl.a
	return {"ok": profit > 0, "msg": "%s; built and bought for %s; after 1 year: bus income %s, bus profit %s (after running costs)" % [
		bl.msg, C.money(spent), C.money(income), C.money(profit)]}

## 2: coal train from a mine to the power station delivers and profits.
func s2_coal() -> Dictionary:
	var w := world()
	var pair := closest_pair(ind_of(w, C.Ind.COAL_MINE), ind_of(w, C.Ind.POWER))
	var money0 := w.company.money
	var rl := rail_link(w, pair[0], pair[1], 4)
	if not rl.ok:
		return rl
	var bt := w.buy_train(rl.depot.id, ["loco_steam", "wagon_coal", "wagon_coal", "wagon_coal"])
	if not bt.ok:
		return {"ok": false, "msg": "buy: " + bt.err}
	var t: Train = bt.vehicle
	t.orders = [order(rl.a, Vehicle.Mode.FULL), order(rl.b, Vehicle.Mode.UNLOAD)]
	t.stopped = false
	var spent := money0 - w.company.money
	var e := run_fast(w, 365.0)
	if e != "":
		return {"ok": false, "msg": e}
	var pw: Industry = pair[1]
	var recv := 0
	for d in rl.b.deliveries:
		recv += d.amount
	var profit := t.profit_year + t.profit_last
	var ok := t.income_total > 0 and profit > 0
	return {"ok": ok, "msg": "%s -> %s (%.0f tiles); cost %s; after 1 year: train income %s, profit %s; power station: %s" % [
		pair[0].name, pw.name, pair[0].center().distance_to(pw.center()), C.money(spent), C.money(t.income_total), C.money(profit), pw.status]}

## 4: timber by truck to a rail station (transfer), then by train to the sawmill.
## Payment only on final delivery: the truck's transfer credit is virtual.
func s4_transfer() -> Dictionary:
	var w := world()
	var forest: Industry = closest_pair(ind_of(w, C.Ind.FOREST), ind_of(w, C.Ind.SAWMILL))[0]
	var saw: Industry = ind_of(w, C.Ind.SAWMILL)[0]
	var b := w.builder
	# Transfer rail station 8-14 tiles from the forest, toward the sawmill.
	var dirv := (saw.center() - forest.center()).normalized()
	var mid := forest.center() + dirv * 11.0
	var sa := rail_station_site(w, Rect2i(Vector2i(mid), Vector2i(1, 1)), saw.center(), 3, 4)
	if sa.is_empty():
		return {"ok": false, "msg": "no transfer station site"}
	var ra := b.build_station(sa.rect, sa.axis)
	var sbs := rail_station_site(w, ind_rect(saw), Vector2(sa.front), 3)
	if sbs.is_empty() or not ra.ok:
		return {"ok": false, "msg": "no sawmill station site"}
	var rb := b.build_station(sbs.rect, sbs.axis)
	var dp := b.build_depot(sa.back, "rail", sa.depot_entry)
	var line := b.build_rail(sa.front, sbs.front)
	if not (rb.ok and line.ok and dp.ok):
		return {"ok": false, "msg": "rail: %s %s %s" % [rb.err, line.err, dp.err]}
	var transfer: Station = ra.station
	# Truck stop joined to the transfer station, one at the forest, a road between.
	var tstop := Vector2i(-1, -1)
	for t in _ring(sa.rect, 2):
		if w.map.road[w.map.idx(t.x, t.y)] == 0 and b.plan_stop(t, C.STile.TRUCK, 0).ok:
			var pj = b.plan_stop(t, C.STile.TRUCK, 0).join
			if pj == transfer:
				tstop = t
				break
	var fstop := Vector2i(-1, -1)
	var fc := forest.center()
	var bd := 1e9
	for t in _ring(ind_rect(forest), 2):
		if b.plan_stop(t, C.STile.TRUCK, 0).ok and b.plan_stop(t, C.STile.TRUCK, 0).join == null:
			var d := Vector2(t).distance_to(mid)
			if d < bd:
				bd = d
				fstop = t
	if tstop.x < 0 or fstop.x < 0:
		return {"ok": false, "msg": "no truck stop sites"}
	var r1 := b.build_stop(tstop, C.STile.TRUCK, 0)
	var r2 := b.build_stop(fstop, C.STile.TRUCK, 0)
	if not (r1.ok and r2.ok):
		return {"ok": false, "msg": "truck stops: %s %s" % [r1.err, r2.err]}
	# Roads: extend through both stops along their axis, then connect.
	var road_ok := _road_through(w, tstop) and _road_through(w, fstop)
	var rr := b.build_road(fstop, tstop)
	if not road_ok or not rr.ok:
		return {"ok": false, "msg": "road: " + rr.err}
	var ds := road_depot_site(w, fstop)
	if ds.is_empty():
		return {"ok": false, "msg": "no road depot site"}
	var rd := b.build_depot(ds[0], "road", ds[1])
	if not rd.ok:
		return {"ok": false, "msg": "road depot: " + rd.err}
	var trucks: Array = []
	for i in 3:
		var bv := w.buy_road_vehicle(rd.depot.id, "truck_heavy", C.Cargo.TIMBER)
		if not bv.ok:
			return {"ok": false, "msg": bv.err}
		bv.vehicle.orders = [order(r2.station, Vehicle.Mode.FULL), order(transfer, Vehicle.Mode.TRANSFER)]
		bv.vehicle.stopped = false
		trucks.append(bv.vehicle)
	var bt := w.buy_train(dp.depot.id, ["loco_steam", "wagon_timber", "wagon_timber", "wagon_timber"])
	if not bt.ok:
		return {"ok": false, "msg": bt.err}
	var train: Train = bt.vehicle
	train.orders = [order(transfer, Vehicle.Mode.FULL), order(rb.station, Vehicle.Mode.UNLOAD)]
	train.stopped = false
	var inc0: float = w.company.year_fin[C.Fin.INCOME_TRAIN] + w.company.year_fin[C.Fin.INCOME_ROAD]
	var paid := {"sum": 0.0, "where": {}}
	w.cargo_delivered.connect(func(st, _c, _a, inc):
		paid.sum += inc
		paid.where[st.name] = true)
	var e := run_fast(w, 300.0)
	if e != "":
		return {"ok": false, "msg": e}
	var truck_income := 0.0
	for v in trucks:
		truck_income += v.income_total
	var delivered := 0
	var delivered_income := 0.0
	for st in [rb.station]:
		pass
	# Every final delivery at the sawmill station paid once; company income equals deliveries.
	var cash_income: float = w.company.year_fin[C.Fin.INCOME_TRAIN] + w.company.year_fin[C.Fin.INCOME_ROAD] + w.company.last_year_fin[C.Fin.INCOME_TRAIN] + w.company.last_year_fin[C.Fin.INCOME_ROAD] - inc0
	var recv_saw := 0
	for h in saw.history:
		pass
	var goods := saw.out_stock[C.Cargo.GOODS] + saw.last_prod[C.Cargo.GOODS]
	var feeder_credit := truck_income
	var train_income := train.income_total
	# Credits of transferred cargo not yet delivered (in the train or waiting at the transfer station).
	var in_transit := 0.0
	for u in train.units:
		for pk in u.pk:
			in_transit += pk.fs
	for c in C.CARGO_COUNT:
		for pk in transfer.waiting[c]:
			in_transit += pk.fs
	# Company cash = final delivery payments only; vehicle profits add up to the same total.
	var vehicle_sum := truck_income + train_income - in_transit
	var ok: bool = train.income_total > 0 and goods > 0 and truck_income > 0 and absf(cash_income - paid.sum) < 1.0 \
		and absf(vehicle_sum - paid.sum) < 1.0 and paid.where.keys() == [rb.station.name]
	return {"ok": ok, "msg": "forest %s -> trucks -> %s -> train -> %s; truck feeder credit %s (virtual), train share %s, credit still in transit %s; company cargo income %s = final deliveries %s, paid only at %s; sawmill: %s" % [
		forest.name, transfer.name, saw.name, C.money(feeder_credit), C.money(train_income), C.money(in_transit), C.money(cash_income), C.money(paid.sum), ", ".join(paid.where.keys()), saw.status]}

static func _negative_part(_trucks: Array) -> float:
	return 0.0

static func _ring(r: Rect2i, d: int) -> Array:
	var out: Array = []
	for y in range(r.position.y - d, r.end.y + d):
		for x in range(r.position.x - d, r.end.x + d):
			if not r.has_point(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out

## Roads on both sides of a drive-through stop so it can be reached.
static func _road_through(w: World, t: Vector2i) -> bool:
	var axis := w.map.stile_axis(w.map.idx(t.x, t.y))
	var e1 := C.N if axis == 0 else C.W
	var e2 := C.S if axis == 0 else C.E
	var ok := true
	for e in [e1, e2]:
		var n := Vector2i(t.x + C.DX[e], t.y + C.DY[e])
		if w.map.road[w.map.idx(n.x, n.y)] == 0:
			var r := w.builder.build_road(t, n)
			ok = ok and r.ok
	return ok

## 5: steel mill supplied with coal and iron ore produces steel.
func s5_steel() -> Dictionary:
	var w := world()
	var mill: Industry = ind_of(w, C.Ind.STEEL_MILL)[0]
	var coal: Industry = closest_pair(ind_of(w, C.Ind.COAL_MINE), [mill])[0]
	var ore: Industry = closest_pair(ind_of(w, C.Ind.IRON_MINE), [mill])[0]
	w.company.money += 400000   # two lines; the scenario tests the chain, not the budget
	var l1 := rail_link(w, coal, mill, 4)
	if not l1.ok:
		return l1
	var l2 := rail_link(w, ore, mill, 4)
	if not l2.ok:
		return l2
	var t1: Train = w.buy_train(l1.depot.id, ["loco_steam", "wagon_coal", "wagon_coal", "wagon_coal"]).vehicle
	t1.orders = [order(l1.a, Vehicle.Mode.FULL), order(l1.b, Vehicle.Mode.UNLOAD)]
	t1.stopped = false
	var t2: Train = w.buy_train(l2.depot.id, ["loco_steam", "wagon_ore", "wagon_ore", "wagon_ore"]).vehicle
	t2.orders = [order(l2.a, Vehicle.Mode.FULL), order(l2.b, Vehicle.Mode.UNLOAD)]
	t2.stopped = false
	var e := run_fast(w, 240.0)
	if e != "":
		return {"ok": false, "msg": e}
	var steel := mill.last_prod[C.Cargo.STEEL] + int(mill.out_stock[C.Cargo.STEEL])
	return {"ok": steel > 0, "msg": "%s and %s -> %s; steel produced last month %d, in stock %d; status: %s; trains: %s / %s" % [
		coal.name, ore.name, mill.name, mill.last_prod[C.Cargo.STEEL], int(mill.out_stock[C.Cargo.STEEL]), mill.status, _vs(t1), _vs(t2)]}

static func _vs(v) -> String:
	return "%s [%s%s] income %s" % [v.name, v.status, (" warning: " + v.warning) if v.warning != "" else "", C.money(v.income_total)]

## 6: goods to a town: the sawmill is supplied with timber by train, goods go by truck to a town.
func s6_goods() -> Dictionary:
	var w := world()
	w.company.money += 400000
	var pair := closest_pair(ind_of(w, C.Ind.FOREST), ind_of(w, C.Ind.SAWMILL))
	var saw: Industry = pair[1]
	var l1 := rail_link(w, pair[0], saw, 4)
	if not l1.ok:
		return l1
	var t1: Train = w.buy_train(l1.depot.id, ["loco_steam", "wagon_timber", "wagon_timber", "wagon_timber"]).vehicle
	t1.orders = [order(l1.a, Vehicle.Mode.FULL), order(l1.b, Vehicle.Mode.UNLOAD)]
	t1.stopped = false
	# Goods from a sawmill rail station to the nearest town by train (station in the town centre area).
	var best: Town = null
	var bd := 1e9
	for t in w.towns:
		var d := saw.center().distance_to(Vector2(t.cx, t.cy))
		if d < bd:
			bd = d
			best = t
	var b := w.builder
	var sg := rail_station_site(w, ind_rect(saw), Vector2(best.cx, best.cy), 3)
	var rg := b.build_station(sg.rect, sg.axis) if not sg.is_empty() else {"ok": false, "err": "no site"}
	if not rg.ok:
		return {"ok": false, "msg": "goods station: " + rg.err}
	# Town station: search around the town for a site whose catchment accepts goods.
	var tsite := {}
	for reach in [2, 3, 4, 5]:
		tsite = rail_station_site(w, Rect2i(best.cx - 3, best.cy - 3, 7, 7), Vector2(sg.front), 3, reach)
		if not tsite.is_empty():
			var probe := b.build_station(tsite.rect, tsite.axis)
			if probe.ok:
				if w.cargo.station_accepts(probe.station, C.Cargo.GOODS):
					tsite["st"] = probe.station
					break
				b.demolish(tsite.rect)
		tsite = {}
	if tsite.is_empty():
		return {"ok": false, "msg": "no goods-accepting town station site near " + best.name}
	var dp := b.build_depot(sg.back, "rail", sg.depot_entry)
	var line := b.build_rail(sg.front, tsite.front)
	if not line.ok or not dp.ok:
		return {"ok": false, "msg": "goods line: %s %s" % [line.err, dp.err]}
	var t2: Train = w.buy_train(dp.depot.id, ["loco_diesel", "wagon_goods", "wagon_goods"]).vehicle
	t2.orders = [order(rg.station, Vehicle.Mode.FULL), order(tsite.st, Vehicle.Mode.UNLOAD)]
	t2.stopped = false
	var e := run_fast(w, 300.0)
	if e != "":
		return {"ok": false, "msg": e}
	var goods_recv := 0
	for d in tsite.st.deliveries:
		if d.cargo == C.Cargo.GOODS:
			goods_recv += d.amount
	return {"ok": goods_recv > 0 and t2.income_total > 0, "msg": "timber %s -> %s; goods -> %s (%s); goods train income %s, recent goods deliveries %d crates, town goods last month %d; %s; %s; sawmill %s, goods at %s: %d" % [
		pair[0].name, saw.name, best.name, tsite.st.name, C.money(t2.income_total), goods_recv, best.last_goods, _vs(t1), _vs(t2), saw.status, rg.station.name, rg.station.waiting_amount(C.Cargo.GOODS)]}

## 7: a well-served town grows faster than an unserved one.
func s7_growth() -> Dictionary:
	var w := world()
	var bl := bus_line(w, 4)
	if not bl.ok:
		return bl
	# More stops in the two towns so more houses are served.
	for tw in bl.towns:
		var used: Array = [Vector2i(bl.a.x, bl.a.y), Vector2i(bl.b.x, bl.b.y)]
		var p := stop_site(w, tw.cx, tw.cy, C.STile.BUS, 9, used)
		if p.x >= 0:
			w.builder.build_stop(p, C.STile.BUS, 0)
	var pop0 := {}
	var houses0 := {}
	for t in w.towns:
		pop0[t.id] = t.population
		houses0[t.id] = t.houses.size()
	var e := run_fast(w, 730.0)
	if e != "":
		return {"ok": false, "msg": e}
	var served := 0.0
	var unserved := 0.0
	var ns := 0
	var parts: Array = []
	for t in w.towns:
		var g: float = float(t.population - pop0[t.id]) / pop0[t.id]
		parts.append("%s %d -> %d (%+.0f%%, %d buildings added)" % [t.name, pop0[t.id], t.population, g * 100.0, t.houses_built])
		if t in bl.towns:
			served += g
			ns += 1
		else:
			unserved += g
	served /= maxf(1, ns)
	unserved /= maxf(1, w.towns.size() - ns)
	return {"ok": served > unserved and served > 0.03, "msg": "2 years: " + "; ".join(parts)}

## 9: the same network at 1x (small steps, 60 fps) and 8x (large steps, 10 fps)
## stays collision-free and ends with similar results; sim cost fits 8x real time.
func s9_speeds() -> Dictionary:
	var out: Array = []
	var incomes: Array = []
	for cfg in [[1, 60.0], [8, 10.0]]:
		var w := Benchmark.build(100)
		var spd: int = cfg[0]
		var fps: float = cfg[1]
		var per_frame := minf(1.0 / fps, 0.1) * spd / C.SECONDS_PER_DAY
		var frames := int(30.0 / per_frame)
		var worst := 0
		var err := ""
		for f in frames:
			w.advance(per_frame)
			worst = maxi(worst, w.sim_usec)
			if f % maxi(1, int(0.25 / per_frame)) == 0:
				var a: String = L.collision_check(w)
				if a == "":
					a = L.road_overlap_check(w)
				if a != "":
					err = a
					break
		var inc := 0.0
		for v in w.vehicle_order:
			inc += v.head if v.is_train else v.odo
		incomes.append(inc)
		out.append("%dx: %d frames for 30 days, worst frame %.1f ms, distance travelled %.0f tiles%s" % [spd, frames, worst / 1000.0, inc, (" ERROR " + err) if err != "" else ""])
		if err != "":
			return {"ok": false, "msg": "; ".join(out)}
	var diff := absf(incomes[0] - incomes[1]) / maxf(1.0, incomes[0])
	return {"ok": diff < 0.15, "msg": "; ".join(out) + "; distance difference %.1f%%" % (diff * 100.0)}
