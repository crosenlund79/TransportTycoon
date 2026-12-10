class_name RoadNet
extends RefCounted
## Road network queries for road vehicles: which vehicles are on each tile
## (for following distance and junction conflicts), connectivity between
## tiles (including bridges) and route finding.
##
## A movement is encoded as an int: tile * 32 + bridge * 16 + ein * 4 + eout.
## Bridge movements use the first span tile in the travel direction.

const BRIDGE_FLAG := 16
const UTURN_COST := 5.0
const TURN_COST := 0.25

var world: World
var map: MapData
var on_tile := {}      # tile (or bridge pseudo key) -> Array of RoadVehicle touching it

func _init(w: World) -> void:
	world = w
	map = w.map

func topology_changed() -> void:
	pass

static func mv(tile: int, ein: int, eout: int, bridge: bool = false) -> int:
	return tile * 32 + (BRIDGE_FLAG if bridge else 0) + ein * 4 + eout

static func mv_tile(m: int) -> int:
	return m >> 5

static func mv_in(m: int) -> int:
	return (m >> 2) & 3

static func mv_out(m: int) -> int:
	return m & 3

static func mv_bridge(m: int) -> bool:
	return (m & BRIDGE_FLAG) != 0

## Occupancy key of a movement (bridges have their own key).
func occ_key(m: int) -> int:
	if mv_bridge(m):
		return -1 - int(map.bridge_over.get(mv_tile(m), 0))
	return mv_tile(m)

func add(k: int, v) -> void:
	var a: Array = on_tile.get(k, [])
	if not a.has(v):
		a.append(v)
	on_tile[k] = a

func remove(k: int, v) -> void:
	var a: Array = on_tile.get(k, [])
	a.erase(v)
	if a.is_empty():
		on_tile.erase(k)

func tile_has_vehicle(t: int) -> bool:
	return on_tile.has(t)

func bridge_has_vehicle(bid: int) -> bool:
	return on_tile.has(-1 - bid)

func bits_count(t: int) -> int:
	var b: int = map.road[t]
	return (b & 1) + ((b >> 1) & 1) + ((b >> 2) & 1) + ((b >> 3) & 1)

## Junction-like tiles where crossing movements must be coordinated.
func is_junction(t: int) -> bool:
	return bits_count(t) >= 3 or (map.rail[t] != 0)

# =============================================================================
# Geometry
# =============================================================================

static var _len_cache := PackedFloat32Array()

func move_length(m: int) -> float:
	if mv_bridge(m):
		var b: Dictionary = map.bridges[map.bridge_over[mv_tile(m)]]
		return float(b.n)
	if _len_cache.is_empty():
		_len_cache.resize(16)
		for k in 16:
			_len_cache[k] = RoadGeo.path_length(RoadGeo.path(k >> 2, k & 3))
	return _len_cache[m & 15]

## World position at distance s along movement m.
func point(m: int, s: float) -> Vector3:
	var t := mv_tile(m)
	var x := t % map.w
	var y := t / map.w
	var ein := mv_in(m)
	var eout := mv_out(m)
	if mv_bridge(m):
		var b: Dictionary = map.bridges[map.bridge_over[t]]
		var travel := eout
		var p0: Vector2 = RoadGeo.EDGE_MID[ein] + RoadGeo.DIRV[RoadGeo.right_of(travel)] * RoadGeo.LANE
		var lp: Vector2 = p0 + RoadGeo.DIRV[travel] * clampf(s, 0.0, float(b.n))
		return Vector3(x + lp.x, b.level * C.H_STEP + RoadGeo.ROAD_Y, y + lp.y)
	var pts := RoadGeo.path(ein, eout)
	var lp2 := _along(pts, s)
	return Vector3(x + lp2.x, map.surface_y(x, y, clampf(lp2.x, 0.0, 1.0), clampf(lp2.y, 0.0, 1.0)) + RoadGeo.ROAD_Y, y + lp2.y)

static func _along(pts: PackedVector2Array, s: float) -> Vector2:
	if s <= 0.0:
		return pts[0]
	var acc := 0.0
	for i in range(1, pts.size()):
		var l := pts[i].distance_to(pts[i - 1])
		if acc + l >= s:
			return pts[i - 1].lerp(pts[i], (s - acc) / maxf(l, 1e-6))
		acc += l
	return pts[pts.size() - 1]

# =============================================================================
# Connectivity
# =============================================================================

## The movement start (tile, entry, bridge?) reached by leaving tile t through edge e
## at the end of movement m. Returns Vector3i(tile, ein, bridge 0/1) or tile -1.
func next_entry(m: int) -> Vector3i:
	var t := mv_tile(m)
	var e := mv_out(m)
	var x := t % map.w
	var y := t / map.w
	var lvl: int
	if mv_bridge(m):
		var b: Dictionary = map.bridges[map.bridge_over[t]]
		var n: int = b.n
		x += C.DX[e] * (n - 1)
		y += C.DY[e] * (n - 1)
		lvl = b.level
	else:
		lvl = map.edge_level(x, y, e)
	var nx := x + C.DX[e]
	var ny := y + C.DY[e]
	if not map.inb(nx, ny) or lvl == MapData.NO_LEVEL:
		return Vector3i(-1, 0, 0)
	var ni := map.idx(nx, ny)
	var ein := C.opposite(e)
	if not mv_bridge(m) and map.bridge_over.has(ni):
		var b2: Dictionary = map.bridges[map.bridge_over[ni]]
		if b2.type == "road" and b2.level == lvl:
			var axis_ok: bool = (b2.axis == 1) == (e == C.E or e == C.W)
			var first: bool = (e == C.E and nx == b2.x) or (e == C.W and nx == b2.x + b2.n - 1) \
				or (e == C.S and ny == b2.y) or (e == C.N and ny == b2.y + b2.n - 1)
			if axis_ok and first:
				return Vector3i(ni, ein, 1)
	if map.road[ni] & RoadGeo.BITS[ein] == 0:
		return Vector3i(-1, 0, 0)
	if map.edge_level(nx, ny, ein) != lvl:
		return Vector3i(-1, 0, 0)
	return Vector3i(ni, ein, 0)

## Exits allowed on tile t entering through ein.
func exits(t: int, ein: int, out: Array) -> void:
	out.clear()
	var bits: int = map.road[t]
	var k := map.occ_kind(t)
	if k == C.Occ.DEPOT:
		out.append(ein)
		return
	if k == C.Occ.STATION:
		var opp := C.opposite(ein)
		if bits & RoadGeo.BITS[opp]:
			out.append(opp)
		out.append(ein)
		return
	var n := 0
	for e in 4:
		if e != ein and bits & RoadGeo.BITS[e]:
			out.append(e)
			n += 1
	out.append(ein)   # turning around is always possible (costly unless a dead end)

# =============================================================================
# Route finding
# =============================================================================

func is_goal(t: int, ein: int, goal: Dictionary) -> bool:
	match goal.kind:
		"station":
			return map.occ_kind(t) == C.Occ.STATION and map.occ_id(t) == goal.id and map.stile_kind(t) == goal.stile
		"depot":
			return map.occ_kind(t) == C.Occ.DEPOT and map.occ_id(t) == goal.id and ein == (map.stile[t] >> 4)
		"any_depot":
			return map.occ_kind(t) == C.Occ.DEPOT and map.road[t] != 0 and ein == (map.stile[t] >> 4)
	return false

func _goal_xy(goal: Dictionary) -> Vector2i:
	if goal.kind == "station":
		var st: Station = world.stations.get(goal.id)
		if st:
			return Vector2i(st.x, st.y)
	elif goal.kind == "depot":
		var d: Dictionary = world.depots.get(goal.id, {})
		if not d.is_empty():
			return Vector2i(d.x, d.y)
	return Vector2i(-1, -1)

## Route from the end of movement m to a goal. Returns an Array of movement
## codes (the last one is the goal tile's movement) or [] if unreachable.
func find_path(m: int, goal: Dictionary) -> Array:
	var gxy := _goal_xy(goal)
	var heap := MinHeap.new()
	var g := {}
	var prev := {}
	var start := -1 - m    # start node key (negative, unique)
	g[start] = 0.0
	heap.push(0.0, start)
	var found := -1
	var n := 0
	var ex: Array = []
	var closed := {}
	while not heap.is_empty():
		var node := heap.pop()
		if closed.has(node):
			continue
		closed[node] = true
		n += 1
		if n > 40000:
			break
		var cur_m := (-1 - node) if node < 0 else node
		if node >= 0:
			var tt := mv_tile(cur_m)
			if not mv_bridge(cur_m) and is_goal(tt, mv_in(cur_m), goal):
				found = node
				break
		var ne := next_entry(cur_m)
		if ne.x < 0:
			continue
		var gs: float = g[node]
		var cands: Array = []
		if ne.z == 1:
			cands.append(mv(ne.x, ne.y, C.opposite(ne.y), true))
		else:
			exits(ne.x, ne.y, ex)
			for e in ex:
				cands.append(mv(ne.x, ne.y, e))
		for c in cands:
			var cost := 1.0
			if mv_bridge(c):
				cost = float(map.bridges[map.bridge_over[mv_tile(c)]].n)
			else:
				var ci := mv_in(c)
				var co := mv_out(c)
				if ci == co:
					var t2 := mv_tile(c)
					var only := bits_count(t2) <= 1 or map.occ_kind(t2) == C.Occ.DEPOT
					cost += 0.5 if only else UTURN_COST
				elif co != C.opposite(ci):
					cost += TURN_COST
				var ct := mv_tile(c)
				if on_tile.has(ct):
					cost += 0.6 * (on_tile[ct] as Array).size() if map.occ_kind(ct) == C.Occ.STATION else 0.1
			var gc := gs + cost
			if not g.has(c) or gc < g[c]:
				g[c] = gc
				prev[c] = node
				var h := 0.0
				if gxy.x >= 0:
					var t3 := mv_tile(c)
					h = absi(t3 % map.w - gxy.x) + absi(t3 / map.w - gxy.y)
				heap.push(gc + h, c)
	if found < 0:
		return []
	var path: Array = []
	var cur := found
	while cur != start:
		path.push_front(cur)
		cur = prev[cur]
	return path
