class_name Track
## Rail piece definitions and geometry. A tile holds up to six pieces that
## connect edge midpoints; diagonal pieces join adjacent edges. Bridges are
## extra "pieces" spanning several tiles. A piece key is tile_index*8+piece,
## a directed state is (key, dir) where dir 0 travels from PIECE_EDGES[p][0]
## to PIECE_EDGES[p][1].

const PIECE_EDGES := [[C.N, C.S], [C.E, C.W], [C.N, C.E], [C.E, C.S], [C.S, C.W], [C.W, C.N]]
const PIECE_NAMES := ["N-S", "E-W", "N-E", "E-S", "S-W", "W-N"]
const BRIDGE_X := 6   # spans east-west, dir0 travels east
const BRIDGE_Y := 7   # spans north-south, dir0 travels south
const DIAG_LEN := 0.70710678
const RAIL_Y := 0.04
const EDGE_PT := [Vector2(0.5, 0.0), Vector2(1.0, 0.5), Vector2(0.5, 1.0), Vector2(0.0, 0.5)]
const HEADING_VEC := [Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1)]

static func is_diag(p: int) -> bool:
	return p >= 2 and p <= 5

static func entry_edge(p: int, dir: int) -> int:
	return PIECE_EDGES[p][dir]

static func exit_edge(p: int, dir: int) -> int:
	return PIECE_EDGES[p][1 - dir]

static func heading_of(p: int, dir: int) -> int:
	if p == BRIDGE_X:
		return 2 if dir == 0 else 6
	if p == BRIDGE_Y:
		return 4 if dir == 0 else 0
	var a: Vector2 = EDGE_PT[entry_edge(p, dir)]
	var b: Vector2 = EDGE_PT[exit_edge(p, dir)]
	var v := (b - a)
	var ang := atan2(v.x, -v.y)   # 0 = north, clockwise
	return int(round(ang / (PI / 4.0))) & 7

static func heading_diff(a: int, b: int) -> int:
	var d := absi(a - b) & 7
	return mini(d, 8 - d)

static func straight_axis_piece(edge: int) -> int:
	return 0 if edge == C.N or edge == C.S else 1

## Piece connecting two edges, or -1.
static func piece_for_edges(a: int, b: int) -> int:
	for p in 6:
		var pe: Array = PIECE_EDGES[p]
		if (pe[0] == a and pe[1] == b) or (pe[0] == b and pe[1] == a):
			return p
	return -1

static func key_tile(key: int) -> int:
	return key >> 3

static func key_piece(key: int) -> int:
	return key & 7

static func piece_length(map: MapData, key: int) -> float:
	var p := key & 7
	if p >= 6:
		return float(map.bridges[map.bridge_over[key >> 3]]["n"])
	return DIAG_LEN if is_diag(p) else 1.0

## Edge heights (levels) of a ground piece using the tile's own corners.
## Returns Vector2i(h_edge0, h_edge1) or NO_LEVEL components.
static func ground_piece_levels(map: MapData, x: int, y: int, p: int) -> Vector2i:
	var pe: Array = PIECE_EDGES[p]
	return Vector2i(map.edge_level(x, y, pe[0]), map.edge_level(x, y, pe[1]))

## Can piece p sit on the tile's current surface without levelling?
static func piece_fits_surface(map: MapData, x: int, y: int, p: int) -> bool:
	var lv := ground_piece_levels(map, x, y, p)
	if lv.x == MapData.NO_LEVEL or lv.y == MapData.NO_LEVEL:
		return false
	if lv.x == lv.y:
		return true
	return p <= 1 and absi(lv.x - lv.y) == 1

## Height level at the entry/exit of a directed state.
static func state_levels(map: MapData, key: int, dir: int) -> Vector2i:
	var t := key >> 3
	var p := key & 7
	if p >= 6:
		var b: Dictionary = map.bridges[map.bridge_over[t]]
		return Vector2i(b.level, b.level)
	var lv := ground_piece_levels(map, t % map.w, t / map.w, p)
	return lv if dir == 0 else Vector2i(lv.y, lv.x)

## Tile and edge through which a directed state leaves.
static func state_exit(map: MapData, key: int, dir: int) -> Vector3i:
	var t := key >> 3
	var p := key & 7
	var x := t % map.w
	var y := t / map.w
	if p == BRIDGE_X:
		var b: Dictionary = map.bridges[map.bridge_over[t]]
		return Vector3i(x + b.n - 1, y, C.E) if dir == 0 else Vector3i(x, y, C.W)
	if p == BRIDGE_Y:
		var b2: Dictionary = map.bridges[map.bridge_over[t]]
		return Vector3i(x, y + b2.n - 1, C.S) if dir == 0 else Vector3i(x, y, C.N)
	return Vector3i(x, y, exit_edge(p, dir))

static func state_entry(map: MapData, key: int, dir: int) -> Vector3i:
	var ex := state_exit(map, key, 1 - dir)
	return ex

## Rail states that begin at edge e of tile (x,y) (entering the tile), at height level lvl.
static func states_from_edge(map: MapData, x: int, y: int, e: int, lvl: int, out: Array) -> void:
	if not map.inb(x, y):
		return
	var t := map.idx(x, y)
	var bits: int = map.rail[t]
	if bits != 0:
		for p in 6:
			if bits & (1 << p) == 0:
				continue
			var pe: Array = PIECE_EDGES[p]
			var d := -1
			if pe[0] == e:
				d = 0
			elif pe[1] == e:
				d = 1
			if d < 0:
				continue
			if map.edge_level(x, y, e) != lvl:
				continue
			out.append(Vector2i(t * 8 + p, d))
	if map.bridge_over.has(t):
		var b: Dictionary = map.bridges[map.bridge_over[t]]
		if b.type == "rail" and b.level == lvl:
			var first := map.idx(b.x, b.y)
			if b.axis == 1:
				if e == C.W and x == b.x:
					out.append(Vector2i(first * 8 + BRIDGE_X, 0))
				elif e == C.E and x == b.x + b.n - 1:
					out.append(Vector2i(first * 8 + BRIDGE_X, 1))
			else:
				if e == C.N and y == b.y:
					out.append(Vector2i(first * 8 + BRIDGE_Y, 0))
				elif e == C.S and y == b.y + b.n - 1:
					out.append(Vector2i(first * 8 + BRIDGE_Y, 1))

## Successor states a train may take after (key, dir). Honours the 45-degree
## turn limit, edge heights, one-way signals and closed depot ends.
static func successors(map: MapData, key: int, dir: int, out: Array) -> void:
	out.clear()
	var ex := state_exit(map, key, dir)
	var lv := state_levels(map, key, dir).y
	if map.signal_blocks(ex.x, ex.y, ex.z):
		return
	if is_depot_closed_edge(map, ex.x, ex.y, ex.z):
		return
	var nx: int = ex.x + C.DX[ex.z]
	var ny: int = ex.y + C.DY[ex.z]
	if not map.inb(nx, ny):
		return
	if is_depot_closed_edge(map, nx, ny, C.opposite(ex.z)):
		return
	var cands: Array = []
	states_from_edge(map, nx, ny, C.opposite(ex.z), lv, cands)
	var hd := heading_of(key & 7, dir)
	for s in cands:
		if heading_diff(hd, heading_of(s.x & 7, s.y)) <= 1:
			out.append(s)

static func is_depot_closed_edge(map: MapData, x: int, y: int, e: int) -> bool:
	if not map.inb(x, y):
		return false
	var i := map.idx(x, y)
	if map.occ_kind(i) != C.Occ.DEPOT:
		return false
	# Depot tiles store their entry edge in stile's axis bits (see World).
	return e != (map.stile[i] >> 4) and map.rail[i] != 0

## World-space start and end points of a directed state.
static func state_points(map: MapData, key: int, dir: int) -> PackedVector3Array:
	var t := key >> 3
	var p := key & 7
	var x := t % map.w
	var y := t / map.w
	var a: Vector3
	var b: Vector3
	if p >= 6:
		var br: Dictionary = map.bridges[map.bridge_over[t]]
		var hy: float = br.level * C.H_STEP + RAIL_Y
		if p == BRIDGE_X:
			a = Vector3(x, hy, y + 0.5)
			b = Vector3(x + br.n, hy, y + 0.5)
		else:
			a = Vector3(x + 0.5, hy, y)
			b = Vector3(x + 0.5, hy, y + br.n)
	else:
		var lv := ground_piece_levels(map, x, y, p)
		var pa: Vector2 = EDGE_PT[PIECE_EDGES[p][0]]
		var pb: Vector2 = EDGE_PT[PIECE_EDGES[p][1]]
		a = Vector3(x + pa.x, lv.x * C.H_STEP + RAIL_Y, y + pa.y)
		b = Vector3(x + pb.x, lv.y * C.H_STEP + RAIL_Y, y + pb.y)
	if dir == 0:
		return PackedVector3Array([a, b])
	return PackedVector3Array([b, a])
