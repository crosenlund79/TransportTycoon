class_name RailNet
extends RefCounted
## Railway network state: signal blocks (track pieces connected without a
## signal in between), which trains occupy or have reserved each block,
## per-piece occupancy, level-crossing reservations and route finding.

var world: World
var map: MapData
var piece_block := {}        # piece key -> block id
var block_trains := {}       # block id -> {train_id: piece_count}
var block_res := {}          # block id -> train id
var piece_occ := {}          # piece key -> {train_id: true}
var tile_occ := {}           # tile index -> number of occupied piece entries
var branch := {}             # state (key*2+dir) -> true where more than one way leads on
var crossing_res := {}       # tile index -> train id
var _path_cache := {}
var _cache_rev := -1
var _succ: Array = []

func _init(w: World) -> void:
	world = w
	map = w.map

func begin_tick() -> void:
	pass

# =============================================================================
# Blocks
# =============================================================================

func topology_changed() -> void:
	_path_cache.clear()
	_compute_blocks()
	# Rebuild occupancy from trains on the line.
	block_trains.clear()
	block_res.clear()
	for v in world.vehicle_order:
		if v.is_train:
			v.reserved.clear()
			for s in v.segs:
				_block_add(piece_block.get(s.x, -1), v.id, 1)

func _all_pieces() -> Array:
	var out: Array = []
	for i in map.w * map.h:
		var bits: int = map.rail[i]
		if bits == 0:
			continue
		for p in 6:
			if bits & (1 << p):
				out.append(i * 8 + p)
	for bid in map.bridges:
		var b: Dictionary = map.bridges[bid]
		if b.type == "rail":
			out.append(map.idx(b.x, b.y) * 8 + (Track.BRIDGE_X if b.axis == 1 else Track.BRIDGE_Y))
	return out

## Pieces touching the boundary of state (key,dir) exit, regardless of turn angle.
func _neighbours_across(key: int, dir: int, out: Array) -> void:
	out.clear()
	var ex := Track.state_exit(map, key, dir)
	var lv := Track.state_levels(map, key, dir).y
	var nx: int = ex.x + C.DX[ex.z]
	var ny: int = ex.y + C.DY[ex.z]
	var tmp: Array = []
	Track.states_from_edge(map, nx, ny, C.opposite(ex.z), lv, tmp)
	for s in tmp:
		out.append(s.x)
	# Other pieces on the same tile sharing this edge.
	var same: Array = []
	Track.states_from_edge(map, ex.x, ex.y, ex.z, lv, same)
	for s in same:
		if s.x != key:
			out.append(s.x)

func _compute_blocks() -> void:
	piece_block.clear()
	branch.clear()
	for k in _all_pieces():
		for d in 2:
			Track.successors(map, k, d, _succ)
			if _succ.size() > 1:
				branch[k * 2 + d] = true
	var next_block := 1
	var nb: Array = []
	for start in _all_pieces():
		if piece_block.has(start):
			continue
		var bid := next_block
		next_block += 1
		piece_block[start] = bid
		var stack: Array = [start]
		while not stack.is_empty():
			var k: int = stack.pop_back()
			for d in 2:
				var ex := Track.state_exit(map, k, d)
				if map.signals.has(map.edge_key(ex.x, ex.y, ex.z)):
					continue
				_neighbours_across(k, d, nb)
				for nk in nb:
					if not piece_block.has(nk):
						piece_block[nk] = bid
						stack.append(nk)

func _block_add(b: int, tid: int, n: int) -> void:
	if b < 0:
		return
	var d: Dictionary = block_trains.get(b, {})
	var c: int = d.get(tid, 0) + n
	if c <= 0:
		d.erase(tid)
		if block_res.get(b, -1) == tid:
			block_res.erase(b)
	else:
		d[tid] = c
	block_trains[b] = d

func occupy(key: int, tid: int) -> void:
	var d: Dictionary = piece_occ.get(key, {})
	if not d.has(tid):
		var t := key >> 3
		tile_occ[t] = tile_occ.get(t, 0) + 1
	d[tid] = true
	piece_occ[key] = d
	_block_add(piece_block.get(key, -1), tid, 1)

func release(key: int, tid: int) -> void:
	var d: Dictionary = piece_occ.get(key, {})
	if d.has(tid):
		var t := key >> 3
		var c: int = tile_occ.get(t, 0) - 1
		if c <= 0:
			tile_occ.erase(t)
		else:
			tile_occ[t] = c
	d.erase(tid)
	if d.is_empty():
		piece_occ.erase(key)
	if (key & 7) < 6:
		release_crossing(key >> 3, tid)
	_block_add(piece_block.get(key, -1), tid, -1)

func piece_free_for(key: int, tid: int) -> int:
	## Returns -1 if free (or only us), else the blocking train id.
	var d: Dictionary = piece_occ.get(key, {})
	for t in d:
		if t != tid:
			return t
	return -1

## -1 if the block may be entered by tid (and reserves it), else blocking train id.
func try_reserve_block(b: int, tid: int) -> int:
	if b < 0:
		return -1
	var d: Dictionary = block_trains.get(b, {})
	for t in d:
		if t != tid:
			return t
	var r: int = block_res.get(b, -1)
	if r != -1 and r != tid:
		return r
	block_res[b] = tid
	return -1

func release_reservation(b: int, tid: int) -> void:
	if block_res.get(b, -1) == tid:
		var d: Dictionary = block_trains.get(b, {})
		if not d.has(tid):
			block_res.erase(b)

func block_busy(b: int) -> bool:
	var d: Dictionary = block_trains.get(b, {})
	return not d.is_empty() or block_res.has(b)

## Is the block blocked for train tid (occupied or reserved by another train)?
func block_blocked_for(b: int, tid: int) -> bool:
	if b < 0:
		return false
	var d: Dictionary = block_trains.get(b, {})
	for t in d:
		if t != tid:
			return true
	var r: int = block_res.get(b, -1)
	return r != -1 and r != tid

## Pieces that may not be used at the same time (all except parallel diagonals).
static func _parallel(p: int, q: int) -> bool:
	return (p == 2 and q == 4) or (p == 4 and q == 2) or (p == 3 and q == 5) or (p == 5 and q == 3)

## -1 if the piece and every conflicting piece on its tile are free of other trains.
func piece_conflict(key: int, tid: int) -> int:
	if not tile_occ.has(key >> 3):
		return -1
	var p := key & 7
	if p >= 6:
		return piece_free_for(key, tid)
	var base := (key >> 3) * 8
	for q in 6:
		var k2 := base + q
		if not piece_occ.has(k2):
			continue
		if q != p and _parallel(p, q):
			continue
		var who := piece_free_for(k2, tid)
		if who != -1:
			return who
	return -1

func reserve_crossing(t: int, tid: int) -> bool:
	var r: int = crossing_res.get(t, -1)
	if r == tid:
		return true
	if r != -1:
		return false
	if world.roads.tile_has_vehicle(t):
		return false
	crossing_res[t] = tid
	return true

func release_crossing(t: int, tid: int) -> void:
	if crossing_res.get(t, -1) == tid:
		# Keep it while the train still stands on the tile.
		for p in 6:
			if piece_occ.get(t * 8 + p, {}).has(tid):
				return
		crossing_res.erase(t)

func crossing_closed(t: int) -> bool:
	if crossing_res.has(t):
		return true
	for p in 6:
		if piece_occ.has(t * 8 + p):
			return true
	return false

## For signal rendering: green when the block beyond the signal is empty.
func signal_state(key: int, bit: int) -> bool:
	var e := InfraMesher.edge_from_key(map, key)
	var tx: int
	var ty: int
	var edge_into: int
	if e.z == 0:
		if bit == 1:
			tx = e.x; ty = e.y; edge_into = C.N
		else:
			tx = e.x; ty = e.y - 1; edge_into = C.S
	else:
		if bit == 1:
			tx = e.x; ty = e.y; edge_into = C.W
		else:
			tx = e.x - 1; ty = e.y; edge_into = C.E
	if not map.inb(tx, ty):
		return false
	var cands: Array = []
	Track.states_from_edge(map, tx, ty, edge_into, map.edge_level(tx, ty, edge_into), cands)
	if cands.is_empty():
		return false
	var b: int = piece_block.get(cands[0].x, -1)
	var d: Dictionary = block_trains.get(b, {})
	return d.is_empty()

## Rebuild per-piece occupancy from trains (after loading a save).
func rebuild_occupancy() -> void:
	piece_occ.clear()
	tile_occ.clear()
	crossing_res.clear()
	for v in world.vehicle_order:
		if v.is_train and not v.in_depot:
			for s in v.segs:
				occupy_raw(s.x, v.id)
	topology_changed()

func occupy_raw(key: int, tid: int) -> void:
	var d: Dictionary = piece_occ.get(key, {})
	if not d.has(tid):
		tile_occ[key >> 3] = tile_occ.get(key >> 3, 0) + 1
	d[tid] = true
	piece_occ[key] = d

func edge_occupied(t: Vector2i, _e: int) -> bool:
	var i := map.idx(t.x, t.y)
	for p in 6:
		if piece_occ.has(i * 8 + p):
			return true
	return false

func tile_occupied(x: int, y: int) -> bool:
	var i := map.idx(x, y)
	for p in 8:
		if piece_occ.has(i * 8 + p):
			return true
	if map.bridge_over.has(i):
		var b: Dictionary = map.bridges[map.bridge_over[i]]
		var k := map.idx(b.x, b.y) * 8 + (Track.BRIDGE_X if b.axis == 1 else Track.BRIDGE_Y)
		if piece_occ.has(k):
			return true
	return false

# =============================================================================
# Route finding
# =============================================================================

## Goal descriptor: {"kind": "station", "id": sid} or {"kind": "depot", "id": did} or {"kind": "any_depot"}
func is_goal(key: int, dir: int, goal: Dictionary) -> bool:
	var t := key >> 3
	var p := key & 7
	if p >= 6:
		return false
	match goal.kind:
		"station":
			return map.occ_kind(t) == C.Occ.STATION and map.occ_id(t) == goal.id and map.stile_kind(t) == C.STile.RAIL
		"depot", "any_depot":
			if map.occ_kind(t) != C.Occ.DEPOT or map.rail[t] == 0:
				return false
			if goal.kind == "depot" and map.occ_id(t) != goal.id:
				return false
			# Must be heading into the depot (entering through its door).
			return Track.PIECE_EDGES[p][dir] == (map.stile[t] >> 4)
	return false

func _goal_xy(goal: Dictionary) -> Vector2i:
	match goal.kind:
		"station":
			var st: Station = world.stations.get(goal.id)
			return Vector2i(st.x, st.y) if st else Vector2i(-1, -1)
		"depot":
			var d: Dictionary = world.depots.get(goal.id, {})
			return Vector2i(d.x, d.y) if not d.is_empty() else Vector2i(-1, -1)
	return Vector2i(-1, -1)

## A* from directed state (key,dir) (exclusive) to a goal. Returns Array of
## Vector2i states (pieces after the start) or [] if unreachable.
func find_path(key: int, dir: int, goal: Dictionary, tid: int = -1) -> Array:
	var gxy := _goal_xy(goal)
	var heap := MinHeap.new()
	var g := {}
	var prev := {}
	var start := key * 2 + dir
	g[start] = 0.0
	heap.push(0.0, start)
	var found := -1
	var closed := {}
	var n := 0
	while not heap.is_empty():
		var s := heap.pop()
		if closed.has(s):
			continue
		closed[s] = true
		n += 1
		if n > 60000:
			break
		var k := s >> 1
		var d := s & 1
		if s != start and is_goal(k, d, goal):
			found = s
			break
		Track.successors(map, k, d, _succ)
		var gs: float = g[s]
		for nx in _succ:
			var ns: int = nx.x * 2 + nx.y
			var c := gs + Track.piece_length(map, nx.x)
			# Prefer free tracks (other platforms, other loop side).
			var b: int = piece_block.get(nx.x, -1)
			if tid >= 0 and b >= 0:
				if block_blocked_for(b, tid):
					c += 8.0
			if not g.has(ns) or c < g[ns]:
				g[ns] = c
				prev[ns] = s
				var h := 0.0
				if gxy.x >= 0:
					var t: int = nx.x >> 3
					h = absi(t % map.w - gxy.x) + absi(t / map.w - gxy.y)
					h *= 0.7
				heap.push(c + h, ns)
	if found < 0:
		return []
	var path: Array = []
	var cur := found
	while cur != start:
		path.push_front(Vector2i(cur >> 1, cur & 1))
		cur = prev[cur]
	if goal.kind == "station":
		_extend_platform(path, goal.id)
	return path

## Continue straight through the remaining platform tiles of the station.
func _extend_platform(path: Array, sid: int) -> void:
	var guard := 0
	while guard < 20:
		guard += 1
		var last: Vector2i = path[path.size() - 1]
		Track.successors(map, last.x, last.y, _succ)
		var nxt := Vector2i(-1, -1)
		for s in _succ:
			var t: int = s.x >> 3
			if (s.x & 7) == (last.x & 7) and map.occ_kind(t) == C.Occ.STATION and map.occ_id(t) == sid:
				nxt = s
				break
		if nxt.x < 0:
			return
		path.append(nxt)

## Nearest reachable depot from a state.
func find_depot(key: int, dir: int) -> Array:
	return find_path(key, dir, {"kind": "any_depot"})
