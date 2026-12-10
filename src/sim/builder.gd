class_name Builder
extends RefCounted
## All construction and demolition. Planning functions are side-effect free so
## the UI can preview cost and validity; build functions re-check and apply.
## Track and roads are planned with A* over directed pieces, so a drag between
## two tiles produces a buildable route with 45-degree rail curves, automatic
## bridges over obstacles and limited automatic levelling.

const MAX_SPAN := 10
const NODE_LIMIT := 70000
const NONE := -999

var world: World
var map: MapData

func _init(w: World) -> void:
	world = w
	map = w.map

static func fail(msg: String) -> Dictionary:
	return {"ok": false, "err": msg, "cost": 0.0}

# =============================================================================
# Shared tile checks
# =============================================================================

func _under_bridge_ok(i: int, x: int, y: int) -> bool:
	if not map.bridge_over.has(i):
		return true
	var b: Dictionary = map.bridges[map.bridge_over[i]]
	return map.tile_max(x, y) < b.level

func _corners_within(x: int, y: int, lvl: int, tol: int = 1) -> bool:
	for c in 4:
		if absi(map.corner(x, y, c) - lvl) > tol:
			return false
	return true

func _tree_cost(i: int) -> float:
	return C.COST.trees if map.trees[i] > 0 else 0.0

# =============================================================================
# Rail planning
# =============================================================================

func _rail_options(x: int, y: int, p: int, d: int, lin: int, out: Array) -> void:
	out.clear()
	if not map.inb(x, y):
		return
	var i := map.idx(x, y)
	if map.is_water(x, y):
		return
	var bits: int = map.rail[i]
	var ok_kind := map.occ_kind(i)
	var entry_e: int = Track.PIECE_EDGES[p][d]
	var exit_e: int = Track.PIECE_EDGES[p][1 - d]
	if bits & (1 << p) != 0:
		# A depot is a dead end: track may leave or enter only through its door.
		if ok_kind == C.Occ.DEPOT and (Track.is_depot_closed_edge(map, x, y, exit_e) or (lin != NONE and Track.is_depot_closed_edge(map, x, y, entry_e))):
			return
		var le := map.edge_level(x, y, entry_e)
		if lin == NONE or le == lin:
			out.append([map.edge_level(x, y, exit_e), 0.05, NONE])
		return
	if ok_kind != C.Occ.NONE:
		return
	if not _under_bridge_ok(i, x, y):
		return
	var r: int = map.road[i]
	if r != 0:
		if bits != 0 or not map.is_flat(x, y):
			return
		if not ((p == 0 and r == 10) or (p == 1 and r == 5)):
			return
	var base: float = C.COST.rail_diag if Track.is_diag(p) else C.COST.rail
	base += _tree_cost(i)
	if Track.piece_fits_surface(map, x, y, p):
		var le2 := map.edge_level(x, y, entry_e)
		if lin == NONE or le2 == lin:
			var lx := map.edge_level(x, y, exit_e)
			var extra: float = C.COST.slope_extra if le2 != lx else 0.0
			out.append([lx, base + extra, NONE])
			return
	if bits != 0 or r != 0:
		return
	if lin == NONE:
		for l in range(map.tile_min(x, y), map.tile_max(x, y) + 1):
			if _corners_within(x, y, l):
				out.append([l, base + C.COST.level, l])
		return
	if _corners_within(x, y, lin):
		out.append([lin, base + C.COST.level, lin])

static func _rkey(t: int, p: int, d: int, l: int) -> int:
	return (((t * 8 + p) * 2 + d) * 32) + (l + 4)

func plan_rail(a: Vector2i, b: Vector2i) -> Dictionary:
	if not map.inb(a.x, a.y) or not map.inb(b.x, b.y):
		return fail("Outside the map")
	var minx := maxi(0, mini(a.x, b.x) - 12)
	var maxx := mini(map.w - 1, maxi(a.x, b.x) + 12)
	var miny := maxi(0, mini(a.y, b.y) - 12)
	var maxy := mini(map.h - 1, maxi(a.y, b.y) + 12)
	var heap := MinHeap.new()
	var g := {}
	var prev := {}
	var info := {}
	var opts: Array = []
	var start_tile := map.idx(a.x, a.y)
	for p in 6:
		for d in 2:
			_rail_options(a.x, a.y, p, d, NONE, opts)
			for o in opts:
				var k := _rkey(start_tile, p, d, o[0])
				var c: float = o[1] / C.COST.rail
				if not g.has(k) or c < g[k]:
					g[k] = c
					info[k] = [a.x, a.y, p, d, o[2], o[1], null]
					heap.push(c + _h(a, b), k)
	var expanded := 0
	var goal := -1
	var closed := {}
	while not heap.is_empty():
		var k := heap.pop()
		if closed.has(k):
			continue
		closed[k] = true
		expanded += 1
		if expanded > NODE_LIMIT:
			break
		var inf: Array = info[k]
		var x: int = inf[0]
		var y: int = inf[1]
		if x == b.x and y == b.y:
			goal = k
			break
		var p: int = inf[2]
		var d: int = inf[3]
		var lvl: int = (k & 31) - 4
		var ex: int = Track.PIECE_EDGES[p][1 - d]
		var nx: int = x + C.DX[ex]
		var ny: int = y + C.DY[ex]
		if nx < minx or ny < miny or nx > maxx or ny > maxy:
			continue
		var hd := Track.heading_of(p, d)
		var ein := C.opposite(ex)
		var gk: float = g[k]
		for q in 6:
			var qe: Array = Track.PIECE_EDGES[q]
			var dq := -1
			if qe[0] == ein:
				dq = 0
			elif qe[1] == ein:
				dq = 1
			if dq < 0:
				continue
			var turn := Track.heading_diff(hd, Track.heading_of(q, dq))
			if turn > 1:
				continue
			_rail_options(nx, ny, q, dq, lvl, opts)
			for o in opts:
				var nk := _rkey(map.idx(nx, ny), q, dq, o[0])
				var nc: float = gk + o[1] / C.COST.rail + turn * 0.35
				if not g.has(nk) or nc < g[nk]:
					g[nk] = nc
					prev[nk] = k
					info[nk] = [nx, ny, q, dq, o[2], o[1], null]
					heap.push(nc + _h(Vector2i(nx, ny), b), nk)
		# Bridges continue straight pieces over obstacles.
		if p <= 1 and lvl >= 0:
			_rail_bridge_expand(x, y, ex, lvl, k, gk, b, g, prev, info, heap)
	if goal < 0:
		return fail(_rail_failure_reason(a, b))
	var steps: Array = []
	var k2 := goal
	while true:
		steps.push_front(info[k2])
		if not prev.has(k2):
			break
		k2 = prev[k2]
	return _finish_rail_plan(steps)

func _h(p: Vector2i, b: Vector2i) -> float:
	var dx := absi(p.x - b.x)
	var dy := absi(p.y - b.y)
	return (maxi(dx, dy) - mini(dx, dy)) + mini(dx, dy) * 1.41421 * Track.DIAG_LEN * 1.0

func _rail_bridge_expand(x: int, y: int, ex: int, lvl: int, k: int, gk: float, b: Vector2i,
		g: Dictionary, prev: Dictionary, info: Dictionary, heap: MinHeap) -> void:
	var nx := x + C.DX[ex]
	var ny := y + C.DY[ex]
	if not map.inb(nx, ny):
		return
	var ni := map.idx(nx, ny)
	var obstacle := map.is_water(nx, ny) or map.tile_max(nx, ny) < lvl or map.rail[ni] != 0 \
		or map.road[ni] != 0 or map.occ[ni] != 0 or map.edge_level(nx, ny, C.opposite(ex)) != lvl
	if not obstacle:
		return
	var opts: Array = []
	var axis_piece := Track.straight_axis_piece(ex)
	var dq: int = 0 if Track.PIECE_EDGES[axis_piece][0] == C.opposite(ex) else 1
	for n in range(1, MAX_SPAN + 1):
		var sx := x + C.DX[ex] * n
		var sy := y + C.DY[ex] * n
		if not map.inb(sx, sy):
			return
		var si := map.idx(sx, sy)
		if map.occ[si] != 0 or map.bridge_over.has(si) or map.tile_max(sx, sy) > lvl - 1:
			return
		var hx := sx + C.DX[ex]
		var hy := sy + C.DY[ex]
		if not map.inb(hx, hy) or map.is_water(hx, hy):
			continue
		_rail_options(hx, hy, axis_piece, dq, lvl, opts)
		for o in opts:
			var nk := _rkey(map.idx(hx, hy), axis_piece, dq, o[0])
			var bc: float = C.COST.bridge_rail * n
			var nc: float = gk + (bc + o[1]) / C.COST.rail
			if not g.has(nk) or nc < g[nk]:
				g[nk] = nc
				prev[nk] = k
				var bx := mini(x + C.DX[ex], sx)
				var by := mini(y + C.DY[ex], sy)
				info[nk] = [hx, hy, axis_piece, dq, o[2], o[1], {"x": bx, "y": by, "n": n,
					"axis": 1 if (ex == C.E or ex == C.W) else 0, "level": lvl, "type": "rail", "cost": bc}]
				heap.push(nc + _h(Vector2i(hx, hy), b), nk)
		if not opts.is_empty():
			return

func _rail_failure_reason(a: Vector2i, b: Vector2i) -> String:
	for t in [a, b]:
		var i := map.idx(t.x, t.y)
		var r := _tile_block_reason(t.x, t.y, i)
		if r != "":
			return r
	# Walk a straight line and report the first obstacle.
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for s in range(1, steps):
		var px := int(round(lerpf(a.x, b.x, float(s) / steps)))
		var py := int(round(lerpf(a.y, b.y, float(s) / steps)))
		var r2 := _tile_block_reason(px, py, map.idx(px, py))
		if r2 != "":
			return r2
	return "No buildable route: terrain too steep or the curve is too sharp"

func _tile_block_reason(x: int, y: int, i: int) -> String:
	match map.occ_kind(i):
		C.Occ.HOUSE: return "A town building is in the way (%d,%d)" % [x, y]
		C.Occ.INDUSTRY: return "%s is in the way" % world.industries[map.occ_id(i)].name
		C.Occ.STATION: return "A station is in the way (%d,%d)" % [x, y]
		C.Occ.DEPOT: return "A depot is in the way (%d,%d)" % [x, y]
	if map.is_water(x, y):
		return "Water in the way: drag from bank to bank to bridge it"
	if map.tile_max(x, y) - map.tile_min(x, y) > 1:
		return "Ground too steep at (%d,%d)" % [x, y]
	return ""

func _finish_rail_plan(steps: Array) -> Dictionary:
	var cost := 0.0
	var levels := {}
	var new_count := 0
	for s in steps:
		var bridge = s[6]
		if bridge != null:
			cost += bridge.cost
		var i := map.idx(s[0], s[1])
		cost += s[5]
		if s[5] > 0.1:
			new_count += 1
		var lv: int = s[4]
		if levels.has(i) and levels[i] != lv:
			return fail("Route crosses itself on uneven ground")
		if lv != NONE:
			levels[i] = lv
	return {"ok": true, "cost": cost, "steps": steps, "new": new_count, "err": ""}

func build_rail(a: Vector2i, b: Vector2i, free: bool = false) -> Dictionary:
	var plan := plan_rail(a, b)
	if not plan.ok:
		return plan
	if plan.new == 0 and not _has_bridge(plan.steps):
		return fail("Track already exists here")
	if not free and not world.company.can_afford(plan.cost):
		return fail("Not enough money: %s needed" % C.money(plan.cost))
	var r := Rect2i(a, Vector2i.ONE)
	for s in plan.steps:
		var x: int = s[0]
		var y: int = s[1]
		var i := map.idx(x, y)
		if s[6] != null:
			_create_bridge(s[6])
			r = r.merge(Rect2i(s[6].x, s[6].y, 1 if s[6].axis == 0 else s[6].n, s[6].n if s[6].axis == 0 else 1))
		if s[4] != NONE:
			map.level_tile(x, y, s[4])
		map.rail[i] |= (1 << s[2])
		if map.ground[i] == C.Ground.FIELD or map.ground[i] == C.Ground.MEADOW:
			map.ground[i] = C.Ground.GRASS
		map.trees[i] = 0
		r = r.expand(Vector2i(x, y))
	if not free:
		world.company.spend(C.Fin.CONSTRUCTION, plan.cost)
	world.rail_rev += 1
	world.rail.topology_changed()
	world.tile_changed(r.position.x - 1, r.position.y - 1, r.end.x, r.end.y)
	return plan

func _has_bridge(steps: Array) -> bool:
	for s in steps:
		if s[6] != null:
			return true
	return false

func _create_bridge(bd: Dictionary) -> int:
	var id := map.next_bridge_id
	map.next_bridge_id += 1
	var b := {"id": id, "type": bd.type, "axis": bd.axis, "x": bd.x, "y": bd.y, "n": bd.n, "level": bd.level}
	map.bridges[id] = b
	for s in bd.n:
		var tx: int = bd.x + (s if bd.axis == 1 else 0)
		var ty: int = bd.y + (s if bd.axis == 0 else 0)
		map.bridge_over[map.idx(tx, ty)] = id
	return id

# =============================================================================
# Road planning
# =============================================================================

## Options for a road movement on tile (x,y) needing bits `need`, entering at
## edge `ein` (or -1 at the route start) at level lin, leaving through `eout`
## (or -1 at the route end). Returns [exit_level, cost, level_to].
func _road_options(x: int, y: int, need: int, ein: int, eout: int, lin: int, out: Array) -> void:
	out.clear()
	if not map.inb(x, y) or map.is_water(x, y):
		return
	var i := map.idx(x, y)
	var have: int = map.road[i]
	var kind := map.occ_kind(i)
	var exit_level := func(lv: int) -> int:
		return map.edge_level(x, y, eout) if eout >= 0 else lv
	if have & need == need:
		if ein < 0 or map.edge_level(x, y, ein) == lin:
			if eout >= 0 and map.edge_level(x, y, eout) == MapData.NO_LEVEL:
				return
			out.append([exit_level.call(lin), 0.05, NONE])
		return
	if kind != C.Occ.NONE:
		return
	if not _under_bridge_ok(i, x, y):
		return
	var all_bits := have | need
	var rb: int = map.rail[i]
	if rb != 0:
		if not map.is_flat(x, y):
			return
		var ok := (rb == 1 and (all_bits & 5) == 0) or (rb == 2 and (all_bits & 10) == 0)
		if not ok:
			return
	var added := 0
	for e in 4:
		if (need & (1 << e)) != 0 and (have & (1 << e)) == 0:
			added += 1
	var base: float = C.COST.road * 0.5 * added + _tree_cost(i)
	# Native fit: flat tile or straight ramp.
	if map.is_flat(x, y):
		var fl := map.corner(x, y, 0)
		if ein < 0 or fl == lin:
			out.append([fl, base, NONE])
			return
	else:
		var ns := (all_bits & 10) == 0
		var ew := (all_bits & 5) == 0
		var ramp_ok := false
		if ns and map.edge_level(x, y, C.N) != MapData.NO_LEVEL and map.edge_level(x, y, C.S) != MapData.NO_LEVEL \
				and absi(map.edge_level(x, y, C.N) - map.edge_level(x, y, C.S)) == 1:
			ramp_ok = true
		if ew and map.edge_level(x, y, C.E) != MapData.NO_LEVEL and map.edge_level(x, y, C.W) != MapData.NO_LEVEL \
				and absi(map.edge_level(x, y, C.E) - map.edge_level(x, y, C.W)) == 1:
			ramp_ok = true
		if ramp_ok and (ein < 0 or map.edge_level(x, y, ein) == lin):
			if eout < 0 or map.edge_level(x, y, eout) != MapData.NO_LEVEL:
				out.append([exit_level.call(lin), base + C.COST.slope_extra, NONE])
				return
	if have != 0 or rb != 0:
		return
	if lin == NONE:
		for l in range(map.tile_min(x, y), map.tile_max(x, y) + 1):
			if _corners_within(x, y, l):
				out.append([l, base + C.COST.level, l])
		return
	if _corners_within(x, y, lin):
		out.append([lin, base + C.COST.level, lin])

static func _dkey(t: int, ein: int, l: int) -> int:
	return ((t * 4 + ein) * 32) + (l + 4)

func plan_road(a: Vector2i, b: Vector2i) -> Dictionary:
	if not map.inb(a.x, a.y) or not map.inb(b.x, b.y):
		return fail("Outside the map")
	if a == b:
		return fail("Drag to build a road")
	var minx := maxi(0, mini(a.x, b.x) - 12)
	var maxx := mini(map.w - 1, maxi(a.x, b.x) + 12)
	var miny := maxi(0, mini(a.y, b.y) - 12)
	var maxy := mini(map.h - 1, maxi(a.y, b.y) + 12)
	var heap := MinHeap.new()
	var g := {}
	var prev := {}
	var info := {}
	var opts: Array = []
	# Start: half road from tile a toward each edge. State key uses ein=edge
	# we leave through, encoded as "arriving at neighbour".
	for eout in 4:
		_road_options(a.x, a.y, 1 << eout, -1, eout, NONE, opts)
		for o in opts:
			var nx := a.x + C.DX[eout]
			var ny := a.y + C.DY[eout]
			if not map.inb(nx, ny):
				continue
			var k := _dkey(map.idx(nx, ny), C.opposite(eout), o[0])
			var c: float = o[1] / C.COST.road
			if not g.has(k) or c < g[k]:
				g[k] = c
				info[k] = [nx, ny, C.opposite(eout), [[a.x, a.y, 1 << eout, o[2], o[1]]], null]
				heap.push(c + _manh(Vector2i(nx, ny), b), k)
	var goal := -1
	var closed := {}
	var expanded := 0
	while not heap.is_empty():
		var k := heap.pop()
		if closed.has(k):
			continue
		closed[k] = true
		expanded += 1
		if expanded > NODE_LIMIT:
			break
		var inf: Array = info[k]
		var x: int = inf[0]
		var y: int = inf[1]
		var ein: int = inf[2]
		var lvl: int = (k & 31) - 4
		var gk: float = g[k]
		if x == b.x and y == b.y:
			_road_options(x, y, 1 << ein, ein, -1, lvl, opts)
			if not opts.is_empty():
				info[k][3] = info[k][3] + [[x, y, 1 << ein, opts[0][2], opts[0][1]]]
				goal = k
				break
			continue
		var travel := C.opposite(ein)
		for eout in 4:
			if eout == ein:
				continue
			var nx := x + C.DX[eout]
			var ny := y + C.DY[eout]
			if nx < minx or ny < miny or nx > maxx or ny > maxy:
				continue
			_road_options(x, y, (1 << ein) | (1 << eout), ein, eout, lvl, opts)
			for o in opts:
				var nk := _dkey(map.idx(nx, ny), C.opposite(eout), o[0])
				var nc: float = gk + o[1] / C.COST.road + 0.35 + (0.4 if eout != travel else 0.0)
				if not g.has(nk) or nc < g[nk]:
					g[nk] = nc
					prev[nk] = k
					info[nk] = [nx, ny, C.opposite(eout), [[x, y, (1 << ein) | (1 << eout), o[2], o[1]]], null]
					heap.push(nc + _manh(Vector2i(nx, ny), b), nk)
		# Bridge: continue straight from this tile.
		if lvl >= 0:
			_road_bridge_expand(x, y, ein, travel, lvl, k, gk, b, g, prev, info, heap)
	if goal < 0:
		return fail(_rail_failure_reason(a, b))
	var steps: Array = []
	var k2 := goal
	while true:
		var inf2: Array = info[k2]
		for s in range(inf2[3].size() - 1, -1, -1):
			steps.push_front(inf2[3][s])
		if inf2[4] != null:
			steps.push_front({"bridge": inf2[4]})
		if not prev.has(k2):
			break
		k2 = prev[k2]
	var cost := 0.0
	var new_count := 0
	var lv_map := {}
	for s in steps:
		if s is Dictionary:
			cost += s.bridge.cost
			continue
		cost += s[4]
		if s[4] > 0.1:
			new_count += 1
		var i := map.idx(s[0], s[1])
		if s[3] != NONE:
			if lv_map.has(i) and lv_map[i] != s[3]:
				return fail("Route crosses itself on uneven ground")
			lv_map[i] = s[3]
	return {"ok": true, "cost": cost, "steps": steps, "new": new_count, "err": ""}

func _manh(p: Vector2i, b: Vector2i) -> float:
	return float(absi(p.x - b.x) + absi(p.y - b.y)) * 1.05

func _road_bridge_expand(x: int, y: int, ein: int, travel: int, lvl: int, k: int, gk: float, b: Vector2i,
		g: Dictionary, prev: Dictionary, info: Dictionary, heap: MinHeap) -> void:
	# The current tile becomes the bridge head: it needs bits ein + travel.
	var head_opts: Array = []
	_road_options(x, y, (1 << ein) | (1 << travel), ein, travel, lvl, head_opts)
	if head_opts.is_empty() or head_opts[0][0] != lvl:
		return
	var nx := x + C.DX[travel]
	var ny := y + C.DY[travel]
	if not map.inb(nx, ny):
		return
	var ni := map.idx(nx, ny)
	var obstacle := map.is_water(nx, ny) or map.tile_max(nx, ny) < lvl or map.rail[ni] != 0 \
		or map.occ[ni] != 0 or map.edge_level(nx, ny, C.opposite(travel)) != lvl
	if not obstacle or (map.road[ni] != 0 and not map.is_water(nx, ny) and map.rail[ni] == 0):
		return
	var opts: Array = []
	for n in range(1, MAX_SPAN + 1):
		var sx := x + C.DX[travel] * n
		var sy := y + C.DY[travel] * n
		if not map.inb(sx, sy):
			return
		var si := map.idx(sx, sy)
		if map.occ[si] != 0 or map.bridge_over.has(si) or map.tile_max(sx, sy) > lvl - 1:
			return
		var hx := sx + C.DX[travel]
		var hy := sy + C.DY[travel]
		if not map.inb(hx, hy) or map.is_water(hx, hy):
			continue
		# Far head receives the entering half; the route continues from there.
		var far_in := C.opposite(travel)
		_road_options(hx, hy, 1 << far_in, far_in, -1, lvl, opts)
		if opts.is_empty():
			continue
		var bc: float = C.COST.bridge_road * n
		var nk := _dkey(map.idx(hx, hy), far_in, lvl)
		var nc: float = gk + (bc + head_opts[0][1]) / C.COST.road
		if not g.has(nk) or nc < g[nk]:
			g[nk] = nc
			prev[nk] = k
			info[nk] = [hx, hy, far_in, [[x, y, (1 << ein) | (1 << travel), head_opts[0][2], head_opts[0][1]]],
				{"x": mini(x + C.DX[travel], sx), "y": mini(y + C.DY[travel], sy), "n": n,
				"axis": 1 if (travel == C.E or travel == C.W) else 0, "level": lvl, "type": "road", "cost": bc}]
			heap.push(nc + _manh(Vector2i(hx, hy), b), nk)
		return

## owner: 1 player, 2 town
func build_road(a: Vector2i, b: Vector2i, owner: int = 1, free: bool = false) -> Dictionary:
	var plan := plan_road(a, b)
	if not plan.ok:
		return plan
	if plan.new == 0 and not _road_has_bridge(plan.steps):
		return fail("Road already exists here")
	if not free and not world.company.can_afford(plan.cost):
		return fail("Not enough money: %s needed" % C.money(plan.cost))
	_apply_road_steps(plan.steps, owner)
	if not free:
		world.company.spend(C.Fin.CONSTRUCTION, plan.cost)
	return plan

func _road_has_bridge(steps: Array) -> bool:
	for s in steps:
		if s is Dictionary:
			return true
	return false

## Open the road toward any adjacent road depot whose door faces this tile.
func _link_road_depots(x: int, y: int) -> void:
	var i := map.idx(x, y)
	if map.occ_kind(i) != C.Occ.NONE:
		return
	for e in 4:
		var nx := x + C.DX[e]
		var ny := y + C.DY[e]
		if not map.inb(nx, ny):
			continue
		var ni := map.idx(nx, ny)
		if map.occ_kind(ni) == C.Occ.DEPOT and map.road[ni] != 0 and (map.stile[ni] >> 4) == C.opposite(e):
			if map.edge_level(x, y, e) == map.edge_level(nx, ny, C.opposite(e)):
				map.road[i] |= 1 << e

func _apply_road_steps(steps: Array, owner: int) -> void:
	var r := Rect2i(-1, -1, 0, 0)
	for s in steps:
		if s is Dictionary:
			var bd: Dictionary = s.bridge.duplicate()
			var bid := _create_bridge(bd)
			map.bridges[bid]["owner"] = owner
			var br := Rect2i(bd.x, bd.y, 1 if bd.axis == 0 else bd.n, bd.n if bd.axis == 0 else 1)
			r = br if r.position.x < 0 else r.merge(br)
			continue
		var x: int = s[0]
		var y: int = s[1]
		var i := map.idx(x, y)
		if s[3] != NONE:
			map.level_tile(x, y, s[3])
		var had: int = map.road[i]
		map.road[i] |= s[2]
		if had == 0:
			map.road_owner[i] = owner
		map.trees[i] = 0
		if map.ground[i] == C.Ground.FIELD or map.ground[i] == C.Ground.MEADOW:
			map.ground[i] = C.Ground.GRASS
		r = Rect2i(x, y, 1, 1) if r.position.x < 0 else r.expand(Vector2i(x, y))
		_link_road_depots(x, y)
	world.road_rev += 1
	world.roads.topology_changed()
	world.tile_changed(r.position.x - 1, r.position.y - 1, r.end.x, r.end.y)

# =============================================================================
# Explicit bridges (bridge tool)
# =============================================================================

func plan_bridge(a: Vector2i, b: Vector2i, type: String) -> Dictionary:
	if a.x != b.x and a.y != b.y:
		return fail("Bridges must be straight")
	var n := absi(b.x - a.x) + absi(b.y - a.y) - 1
	if n < 1:
		return fail("Drag from one bridge end to the other")
	if n > MAX_SPAN:
		return fail("Bridge too long (max %d tiles)" % MAX_SPAN)
	var axis := 0 if a.x == b.x else 1
	var dir: int
	if axis == 1:
		dir = C.E if b.x > a.x else C.W
	else:
		dir = C.S if b.y > a.y else C.N
	var ia := map.idx(a.x, a.y)
	var ib := map.idx(b.x, b.y)
	for t in [a, b]:
		if map.is_water(t.x, t.y):
			return fail("Bridge ends must be on land")
	var la := map.edge_level(a.x, a.y, dir)
	var lb := map.edge_level(b.x, b.y, C.opposite(dir))
	var level := maxi(la, lb)
	var cost := 0.0
	var steps: Array = []
	# Heads: straight piece/road along the axis, levelled to the deck height if needed.
	for hh in [[a, dir], [b, C.opposite(dir)]]:
		var t: Vector2i = hh[0]
		var e: int = hh[1]
		var opts: Array = []
		if type == "rail":
			var p := Track.straight_axis_piece(e)
			var d := 1 if Track.PIECE_EDGES[p][0] == e else 0   # travel toward the bridge
			var ent: int = Track.PIECE_EDGES[p][d]
			_rail_options(t.x, t.y, p, d, NONE, opts)
			var found := false
			for o in opts:
				if o[0] == level and (o[2] == NONE or o[2] == level):
					steps.append([t.x, t.y, p, d, o[2], o[1], null])
					cost += o[1]
					found = true
					break
			var _u := ent
			if not found:
				return fail("Bridge end at (%d,%d) cannot be at deck height" % [t.x, t.y])
		else:
			_road_options(t.x, t.y, (1 << e) | (1 << C.opposite(e)), -1, e, NONE, opts)
			var found2 := false
			for o in opts:
				if o[0] == level and (o[2] == NONE or o[2] == level):
					steps.append([t.x, t.y, (1 << e) | (1 << C.opposite(e)), o[2], o[1]])
					cost += o[1]
					found2 = true
					break
			if not found2:
				return fail("Bridge end at (%d,%d) cannot be at deck height" % [t.x, t.y])
	for s in range(1, n + 1):
		var sx := a.x + C.DX[dir] * s
		var sy := a.y + C.DY[dir] * s
		var si := map.idx(sx, sy)
		if map.bridge_over.has(si):
			return fail("Another bridge is in the way")
		if map.occ[si] != 0:
			return fail(_tile_block_reason(sx, sy, si))
		if map.tile_max(sx, sy) > level - 1:
			return fail("Not enough clearance at (%d,%d)" % [sx, sy])
	var bc: float = (C.COST.bridge_rail if type == "rail" else C.COST.bridge_road) * n
	cost += bc
	var bd := {"x": mini(a.x, b.x) + (1 if axis == 1 else 0), "y": mini(a.y, b.y) + (1 if axis == 0 else 0),
		"n": n, "axis": axis, "level": level, "type": type, "cost": bc}
	var _u2 := [ia, ib]
	return {"ok": true, "cost": cost, "bridge": bd, "steps": steps, "err": ""}

func build_bridge(a: Vector2i, b: Vector2i, type: String) -> Dictionary:
	var plan := plan_bridge(a, b, type)
	if not plan.ok:
		return plan
	if not world.company.can_afford(plan.cost):
		return fail("Not enough money: %s needed" % C.money(plan.cost))
	var bid := _create_bridge(plan.bridge)
	map.bridges[bid]["owner"] = 1
	for s in plan.steps:
		var i := map.idx(s[0], s[1])
		if type == "rail":
			if s[4] != NONE:
				map.level_tile(s[0], s[1], s[4])
			map.rail[i] |= 1 << s[2]
		else:
			if s[3] != NONE:
				map.level_tile(s[0], s[1], s[3])
			if map.road[i] == 0:
				map.road_owner[i] = 1
			map.road[i] |= s[2]
		map.trees[i] = 0
	world.company.spend(C.Fin.CONSTRUCTION, plan.cost)
	if type == "rail":
		world.rail_rev += 1
		world.rail.topology_changed()
	else:
		world.road_rev += 1
		world.roads.topology_changed()
	world.tile_changed(mini(a.x, b.x) - 1, mini(a.y, b.y) - 1, maxi(a.x, b.x) + 1, maxi(a.y, b.y) + 1)
	return plan

# =============================================================================
# Stations, stops, depots
# =============================================================================

func _station_join(x0: int, y0: int, x1: int, y1: int, radius: int) -> Station:
	for y in range(y0 - radius, y1 + radius + 1):
		for x in range(x0 - radius, x1 + radius + 1):
			var st := world.station_at(x, y)
			if st != null:
				return st
	return null

func _new_station(x: int, y: int) -> Station:
	var st := Station.new()
	st.id = world.next_station
	world.next_station += 1
	st.x = x
	st.y = y
	var town := world.nearest_town(x, y)
	st.town_id = town.id if town else -1
	st.name = _station_name(town, x, y)
	world.stations[st.id] = st
	return st

func _station_name(town: Town, x: int, y: int) -> String:
	if town == null:
		return "Station %d" % world.next_station
	var dx := x - town.cx
	var dy := y - town.cy
	var dist := Vector2(dx, dy).length()
	var suffixes: Array[String] = []
	if dist < 5:
		suffixes = ["Central", "", "Market", "Square"]
	else:
		var compass := ""
		if absi(dy) > absi(dx) * 0.5:
			compass += "North" if dy < 0 else "South"
		if absi(dx) > absi(dy) * 0.5:
			compass += ("east" if compass != "" else "East") if dx > 0 else ("west" if compass != "" else "West")
		suffixes = [compass]
		if dist > 14:
			suffixes = ["%s Junction" % compass, compass + " Halt", compass + " Sidings", compass + " Exchange"]
	for sfx in suffixes:
		var nm := town.name + ("" if sfx == "" else " " + sfx)
		var used := false
		for s in world.stations.values():
			if s.name == nm:
				used = true
				break
		if not used:
			return nm
	return "%s %d" % [town.name, world.next_station]

## Rail station covering rect (inclusive tiles), platforms along `axis` (0 N-S, 1 E-W).
func plan_station(r: Rect2i, axis: int) -> Dictionary:
	if r.size.x <= 0 or r.size.y <= 0:
		return fail("Invalid area")
	var plen := r.size.y if axis == 0 else r.size.x
	var count := r.size.x if axis == 0 else r.size.y
	if plen > 10 or count > 4:
		return fail("Station too large (max 4 platforms of 10 tiles)")
	# Choose the level most tiles already have.
	var votes := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if not map.inb(x, y):
				return fail("Outside the map")
			for c in 4:
				var l := map.corner(x, y, c)
				votes[l] = votes.get(l, 0) + 1
	var level := 0
	var best := -1
	for l in votes:
		if votes[l] > best or (votes[l] == best and l > level):
			best = votes[l]
			level = l
	var piece := 0 if axis == 0 else 1
	var cost := 0.0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := map.idx(x, y)
			if map.is_water(x, y):
				return fail("Cannot build on water")
			if map.occ[i] != 0:
				return fail(_tile_block_reason(x, y, i))
			if map.road[i] != 0:
				return fail("A road is in the way (%d,%d)" % [x, y])
			if map.bridge_over.has(i):
				return fail("Cannot build under a bridge")
			var bits: int = map.rail[i]
			if bits != 0 and bits != (1 << piece):
				return fail("Track at (%d,%d) runs the wrong way" % [x, y])
			if not _corners_within(x, y, level):
				return fail("Ground too uneven at (%d,%d)" % [x, y])
			if bits != 0 and not map.is_flat(x, y):
				return fail("Track on a slope at (%d,%d)" % [x, y])
			if bits != 0 and map.corner(x, y, 0) != level:
				return fail("Existing track at a different height (%d,%d)" % [x, y])
			cost += C.COST.station_rail + _tree_cost(i)
			if not map.is_flat(x, y) or map.corner(x, y, 0) != level:
				cost += C.COST.level * 0.5
	var join := _station_join(r.position.x, r.position.y, r.end.x - 1, r.end.y - 1, 1)
	return {"ok": true, "cost": cost, "level": level, "join": join, "err": ""}

func build_station(r: Rect2i, axis: int, free: bool = false) -> Dictionary:
	var plan := plan_station(r, axis)
	if not plan.ok:
		return plan
	if not free and not world.company.can_afford(plan.cost):
		return fail("Not enough money: %s needed" % C.money(plan.cost))
	var st: Station = plan.join
	if st == null:
		st = _new_station(r.position.x + r.size.x / 2, r.position.y + r.size.y / 2)
	var piece := 0 if axis == 0 else 1
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := map.idx(x, y)
			map.level_tile(x, y, plan.level)
			map.rail[i] = 1 << piece
			map.stile[i] = C.STile.RAIL | (axis << 4)
			map.set_occ(i, C.Occ.STATION, st.id)
			map.trees[i] = 0
			map.ground[i] = C.Ground.GRASS
			st.tiles.append(i)
	if not free:
		world.company.spend(C.Fin.CONSTRUCTION, plan.cost)
	plan["station"] = st
	world.rail_rev += 1
	world.rail.topology_changed()
	world.cargo.station_tiles_changed(st)
	world.tile_changed(r.position.x - 1, r.position.y - 1, r.end.x, r.end.y)
	return plan

## Drive-through road stop (kind C.STile.BUS or TRUCK) on tile t.
func plan_stop(t: Vector2i, kind: int, axis: int) -> Dictionary:
	if not map.inb(t.x, t.y):
		return fail("Outside the map")
	var i := map.idx(t.x, t.y)
	if map.is_water(t.x, t.y):
		return fail("Cannot build on water")
	if map.occ[i] != 0:
		return fail(_tile_block_reason(t.x, t.y, i))
	if map.rail[i] != 0:
		return fail("Track is in the way")
	if map.bridge_over.has(i):
		return fail("Cannot build under a bridge")
	var bits: int = map.road[i]
	if bits != 0:
		if bits == 5:
			axis = 0
		elif bits == 10:
			axis = 1
		else:
			return fail("Stops need a straight road (not a junction or bend)")
	if not map.is_flat(t.x, t.y):
		if bits != 0:
			return fail("Stops cannot be built on sloped roads")
	var lvl := map.tile_max(t.x, t.y)
	if not map.is_flat(t.x, t.y) and not _corners_within(t.x, t.y, lvl):
		return fail("Ground too uneven")
	var cost: float = (C.COST.stop_bus if kind == C.STile.BUS else C.COST.stop_truck) + _tree_cost(i)
	if bits == 0:
		cost += C.COST.road
	if not map.is_flat(t.x, t.y):
		cost += C.COST.level
	var join := _station_join(t.x, t.y, t.x, t.y, 2)
	return {"ok": true, "cost": cost, "axis": axis, "level": lvl, "join": join, "err": ""}

func build_stop(t: Vector2i, kind: int, axis: int, free: bool = false) -> Dictionary:
	var plan := plan_stop(t, kind, axis)
	if not plan.ok:
		return plan
	if not free and not world.company.can_afford(plan.cost):
		return fail("Not enough money: %s needed" % C.money(plan.cost))
	var i := map.idx(t.x, t.y)
	var st: Station = plan.join
	if st == null:
		st = _new_station(t.x, t.y)
	if not map.is_flat(t.x, t.y):
		map.level_tile(t.x, t.y, plan.level)
	if map.road[i] == 0:
		map.road[i] = 5 if plan.axis == 0 else 10
		map.road_owner[i] = 1
	map.stile[i] = kind | (plan.axis << 4)
	map.set_occ(i, C.Occ.STATION, st.id)
	map.trees[i] = 0
	st.tiles.append(i)
	if not free:
		world.company.spend(C.Fin.CONSTRUCTION, plan.cost)
	plan["station"] = st
	world.road_rev += 1
	world.roads.topology_changed()
	world.cargo.station_tiles_changed(st)
	world.tile_changed(t.x - 1, t.y - 1, t.x + 1, t.y + 1)
	return plan

## Depot on tile t with its door facing edge `entry`. kind "road" or "rail".
func plan_depot(t: Vector2i, kind: String, entry: int) -> Dictionary:
	if not map.inb(t.x, t.y):
		return fail("Outside the map")
	var i := map.idx(t.x, t.y)
	if map.is_water(t.x, t.y):
		return fail("Cannot build on water")
	if map.occ[i] != 0:
		return fail(_tile_block_reason(t.x, t.y, i))
	if map.rail[i] != 0 or map.road[i] != 0:
		return fail("Clear the tile first: depots need empty ground")
	if map.bridge_over.has(i):
		return fail("Cannot build under a bridge")
	var lvl := map.edge_level(t.x, t.y, entry)
	if lvl == MapData.NO_LEVEL:
		lvl = map.tile_max(t.x, t.y)
	# Match the height of the track or road the door opens onto.
	var nx := t.x + C.DX[entry]
	var ny := t.y + C.DY[entry]
	if map.inb(nx, ny):
		var ni := map.idx(nx, ny)
		if (kind == "rail" and map.rail[ni] != 0) or (kind == "road" and map.road[ni] != 0):
			var nl := map.edge_level(nx, ny, C.opposite(entry))
			if nl != MapData.NO_LEVEL:
				lvl = nl
	if not _corners_within(t.x, t.y, lvl, 2):
		return fail("Ground too uneven")
	var cost: float = (C.COST.depot_road if kind == "road" else C.COST.depot_rail) + _tree_cost(i)
	if not map.is_flat(t.x, t.y):
		cost += C.COST.level
	return {"ok": true, "cost": cost, "level": lvl, "err": ""}

## Pick the door direction toward an adjacent road or track end.
func suggest_depot_entry(t: Vector2i, kind: String) -> int:
	for e in 4:
		var nx := t.x + C.DX[e]
		var ny := t.y + C.DY[e]
		if not map.inb(nx, ny):
			continue
		var ni := map.idx(nx, ny)
		if kind == "road" and map.road[ni] != 0:
			return e
		if kind == "rail" and map.rail[ni] != 0:
			var opp := C.opposite(e)
			for p in 6:
				if map.rail[ni] & (1 << p) and (Track.PIECE_EDGES[p][0] == opp or Track.PIECE_EDGES[p][1] == opp):
					return e
	return -1

func build_depot(t: Vector2i, kind: String, entry: int, free: bool = false) -> Dictionary:
	var plan := plan_depot(t, kind, entry)
	if not plan.ok:
		return plan
	if not free and not world.company.can_afford(plan.cost):
		return fail("Not enough money: %s needed" % C.money(plan.cost))
	var i := map.idx(t.x, t.y)
	map.level_tile(t.x, t.y, plan.level)
	var id := world.next_depot
	world.next_depot += 1
	world.depots[id] = {"id": id, "x": t.x, "y": t.y, "kind": kind, "entry": entry}
	map.set_occ(i, C.Occ.DEPOT, id)
	map.stile[i] = entry << 4
	map.trees[i] = 0
	if kind == "road":
		map.road[i] = 1 << entry
		map.road_owner[i] = 1
		# Connect to the road in front of the door.
		var nx := t.x + C.DX[entry]
		var ny := t.y + C.DY[entry]
		if map.inb(nx, ny):
			var ni := map.idx(nx, ny)
			if map.road[ni] != 0 and map.occ_kind(ni) == C.Occ.NONE and map.edge_level(nx, ny, C.opposite(entry)) == map.edge_level(t.x, t.y, entry):
				map.road[ni] |= 1 << C.opposite(entry)
		world.road_rev += 1
		world.roads.topology_changed()
	else:
		map.rail[i] = 1 << Track.straight_axis_piece(entry)
		world.rail_rev += 1
		world.rail.topology_changed()
	if not free:
		world.company.spend(C.Fin.CONSTRUCTION, plan.cost)
	plan["depot"] = world.depots[id]
	world.tile_changed(t.x - 1, t.y - 1, t.x + 1, t.y + 1)
	return plan

# =============================================================================
# Signals
# =============================================================================

## The rail piece on tile t whose end at `edge` can host a signal, or -1.
func signal_piece(t: Vector2i, edge: int) -> int:
	if not map.inb(t.x, t.y):
		return -1
	var i := map.idx(t.x, t.y)
	var bits: int = map.rail[i]
	if bits == 0 or map.occ_kind(i) != C.Occ.NONE:
		return -1
	var count := 0
	var found := -1
	for p in 6:
		if bits & (1 << p):
			count += 1
			if Track.PIECE_EDGES[p][0] == edge or Track.PIECE_EDGES[p][1] == edge:
				found = p
	if count != 1:
		return -1
	return found

## Cycle the signal at tile t / edge: none -> one way -> other way -> two-way -> none.
func cycle_signal(t: Vector2i, edge: int, free: bool = false) -> Dictionary:
	if signal_piece(t, edge) < 0:
		return fail("Signals go on plain track (one piece per tile, not on junctions or stations)")
	var key := map.edge_key(t.x, t.y, edge)
	var m: int = map.signals.get(key, 0)
	# Order: facing a train leaving this tile through the edge first.
	var leaving := 1 if MapData.edge_positive(edge) else 2
	var entering := 3 - leaving
	var next := 0
	if m == 0:
		next = leaving
	elif m == leaving:
		next = entering
	elif m == entering:
		next = 3
	else:
		next = 0
	if world.rail.edge_occupied(t, edge):
		return fail("A train is passing this point")
	var cost: float = C.COST.signal if (m == 0) else 0.0
	if not free and not world.company.can_afford(cost):
		return fail("Not enough money")
	if next == 0:
		map.signals.erase(key)
	else:
		map.signals[key] = next
	if not free and cost > 0:
		world.company.spend(C.Fin.CONSTRUCTION, cost)
	world.rail_rev += 1
	world.rail.topology_changed()
	world.tile_changed(t.x - 1, t.y - 1, t.x + 1, t.y + 1)
	return {"ok": true, "cost": cost, "mask": next, "err": ""}

# =============================================================================
# Demolition
# =============================================================================

func plan_demolish(r: Rect2i) -> Dictionary:
	var cost := 0.0
	var items := 0
	var err := ""
	var bridges_hit := {}
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if not map.inb(x, y):
				continue
			var i := map.idx(x, y)
			if map.bridge_over.has(i):
				bridges_hit[map.bridge_over[i]] = true
			var k := map.occ_kind(i)
			if k == C.Occ.INDUSTRY:
				err = "Industries cannot be demolished"
				continue
			if k == C.Occ.HOUSE:
				cost += C.COST.house
				items += 1
				continue
			if k == C.Occ.STATION:
				var sk := map.stile_kind(i)
				cost += C.DEMOLISH_FRACTION * (C.COST.station_rail if sk == C.STile.RAIL else C.COST.stop_bus)
				items += 1
				continue
			if k == C.Occ.DEPOT:
				var dep: Dictionary = world.depots[map.occ_id(i)]
				if world.vehicles_in_depot(dep.id).size() > 0:
					err = "Depot still contains vehicles: sell them first"
					continue
				cost += C.DEMOLISH_FRACTION * (C.COST.depot_road if dep.kind == "road" else C.COST.depot_rail)
				items += 1
				continue
			var bits: int = map.rail[i]
			for p in 6:
				if bits & (1 << p):
					cost += C.DEMOLISH_FRACTION * (C.COST.rail_diag if Track.is_diag(p) else C.COST.rail)
					items += 1
			if map.road[i] != 0:
				if map.road_owner[i] == 2:
					if bits == 0:
						err = "Town roads cannot be removed"
				else:
					cost += C.DEMOLISH_FRACTION * C.COST.road
					items += 1
			if map.trees[i] > 0 and bits == 0 and map.road[i] == 0:
				cost += C.COST.trees
				items += 1
			# Bridge heads remove their bridge.
			for bid in map.bridges:
				var b: Dictionary = map.bridges[bid]
				if _bridge_head(b, x, y):
					bridges_hit[bid] = true
	for bid in bridges_hit:
		var b2: Dictionary = map.bridges[bid]
		if b2.get("owner", 1) == 2:
			err = "Town bridges cannot be removed"
			continue
		cost += C.DEMOLISH_FRACTION * (C.COST.bridge_rail if b2.type == "rail" else C.COST.bridge_road) * b2.n
		items += 1
	if items == 0:
		return fail(err if err != "" else "Nothing to demolish here")
	return {"ok": true, "cost": cost, "err": err, "bridges": bridges_hit.keys()}

func _bridge_head(b: Dictionary, x: int, y: int) -> bool:
	if b.axis == 1:
		return y == b.y and (x == b.x - 1 or x == b.x + b.n)
	return x == b.x and (y == b.y - 1 or y == b.y + b.n)

func demolish(r: Rect2i, free: bool = false) -> Dictionary:
	var plan := plan_demolish(r)
	if not plan.ok:
		return plan
	if not free and not world.company.can_afford(plan.cost):
		return fail("Not enough money: %s needed" % C.money(plan.cost))
	# Vehicles in the way?
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if map.inb(x, y) and world.tile_has_vehicle(x, y):
				return fail("A vehicle is in the way at (%d,%d)" % [x, y])
	for bid in plan.bridges:
		var b: Dictionary = map.bridges[bid]
		if world.bridge_has_vehicle(b):
			return fail("A vehicle is on the bridge")
	var touched_stations := {}
	var rail_changed := false
	var road_changed := false
	for bid in plan.bridges:
		var b: Dictionary = map.bridges[bid]
		if b.get("owner", 1) == 2:
			continue
		for s in b.n:
			var tx: int = b.x + (s if b.axis == 1 else 0)
			var ty: int = b.y + (s if b.axis == 0 else 0)
			map.bridge_over.erase(map.idx(tx, ty))
		map.bridges.erase(bid)
		if b.type == "rail":
			rail_changed = true
		else:
			road_changed = true
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if not map.inb(x, y):
				continue
			var i := map.idx(x, y)
			var k := map.occ_kind(i)
			if k == C.Occ.INDUSTRY:
				continue
			if k == C.Occ.HOUSE:
				world.cargo.remove_house(map.occ_id(i))
				continue
			if k == C.Occ.STATION:
				var st: Station = world.stations[map.occ_id(i)]
				st.tiles.erase(i)
				touched_stations[st.id] = st
				if map.stile_kind(i) == C.STile.RAIL:
					map.rail[i] = 0
					rail_changed = true
				else:
					road_changed = true
					if map.road_owner[i] == 1:
						map.road[i] = 0
						map.road_owner[i] = 0
				map.occ[i] = 0
				map.stile[i] = 0
				_clear_signals_around(x, y)
				continue
			if k == C.Occ.DEPOT:
				var dep: Dictionary = world.depots[map.occ_id(i)]
				if world.vehicles_in_depot(dep.id).size() > 0:
					continue
				world.depots.erase(dep.id)
				world.depot_removed(dep.id)
				map.occ[i] = 0
				map.stile[i] = 0
				if dep.kind == "road":
					map.road[i] = 0
					map.road_owner[i] = 0
					road_changed = true
				else:
					map.rail[i] = 0
					rail_changed = true
				continue
			if map.rail[i] != 0:
				map.rail[i] = 0
				_clear_signals_around(x, y)
				rail_changed = true
			if map.road[i] != 0 and map.road_owner[i] != 2:
				map.road[i] = 0
				map.road_owner[i] = 0
				road_changed = true
			map.trees[i] = 0
	for sid in touched_stations:
		var st2: Station = touched_stations[sid]
		if st2.tiles.is_empty():
			world.station_removed(st2)
		else:
			world.cargo.station_tiles_changed(st2)
	if not free:
		world.company.spend(C.Fin.CONSTRUCTION, plan.cost)
	if rail_changed:
		world.rail_rev += 1
		world.rail.topology_changed()
	if road_changed:
		world.road_rev += 1
		world.roads.topology_changed()
	var rr := r
	for bid in plan.bridges:
		rr = rr.grow(MAX_SPAN + 1)
		break
	world.tile_changed(rr.position.x - 1, rr.position.y - 1, rr.end.x, rr.end.y)
	return plan

func _clear_signals_around(x: int, y: int) -> void:
	for e in 4:
		map.signals.erase(map.edge_key(x, y, e))

# =============================================================================
# Running costs of infrastructure
# =============================================================================

func monthly_maintenance() -> float:
	var total := 0.0
	var n := map.w * map.h
	for i in n:
		var bits: int = map.rail[i]
		if bits != 0:
			var cnt := 0
			var b := bits
			while b:
				cnt += b & 1
				b >>= 1
			total += cnt * C.MAINTENANCE.rail
		if map.road[i] != 0 and map.road_owner[i] == 1:
			total += C.MAINTENANCE.road
		var k := map.occ_kind(i)
		if k == C.Occ.STATION:
			total += C.MAINTENANCE.station
		elif k == C.Occ.DEPOT:
			total += C.MAINTENANCE.depot
	total += map.signals.size() * C.MAINTENANCE.signal
	for bid in map.bridges:
		var br: Dictionary = map.bridges[bid]
		if br.get("owner", 1) == 1:
			total += br.n * C.MAINTENANCE.bridge
	if world.benchmark:
		return 0.0
	return total

func infrastructure_value() -> float:
	# Half the monthly-maintenance-implied asset base; keeps net worth meaningful.
	return monthly_maintenance() * 20.0
