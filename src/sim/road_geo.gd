class_name RoadGeo
## Lane geometry for road vehicles (right-hand traffic). A movement through a
## tile is described by the entry edge and exit edge; entry == exit means a
## U-turn. Polylines are in tile-local 2D coordinates and cached.

const LANE := 0.14
const ROAD_Y := 0.025
const BITS := [1, 2, 4, 8]
const DIRV := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
const EDGE_MID := [Vector2(0.5, 0.0), Vector2(1.0, 0.5), Vector2(0.5, 1.0), Vector2(0.0, 0.5)]

static var _cache: Dictionary = {}
static var _conflicts: Dictionary = {}

static func right_of(d: int) -> int:
	return (d + 1) & 3

## Local polyline for entering through edge ein and leaving through eout.
static func path(ein: int, eout: int) -> PackedVector2Array:
	var k := ein * 4 + eout
	if _cache.has(k):
		return _cache[k]
	var travel_in := C.opposite(ein)
	var p0: Vector2 = EDGE_MID[ein] + DIRV[right_of(travel_in)] * LANE
	var pts := PackedVector2Array()
	if ein == eout:
		# U-turn: drive in, loop to the opposite lane, drive out.
		var fwd: Vector2 = DIRV[travel_in]
		var depth := 0.36
		var c: Vector2 = EDGE_MID[ein] + fwd * depth
		pts.append(p0)
		var r := LANE
		var right: Vector2 = DIRV[right_of(travel_in)]
		var start_ang := atan2(right.y, right.x)
		for i in 9:
			var a := start_ang - PI * float(i) / 8.0
			pts.append(c + Vector2(cos(a), sin(a)) * r * 1.0 + fwd * sin(PI * float(i) / 8.0) * 0.12)
		pts.append(EDGE_MID[ein] + DIRV[right_of(eout)] * LANE)
	else:
		var p1: Vector2 = EDGE_MID[eout] + DIRV[right_of(eout)] * LANE
		if eout == travel_in:
			pts.append(p0)
			pts.append(p1)
		else:
			# Corner: quadratic Bezier through the lane intersection.
			var din: Vector2 = DIRV[travel_in]
			var ctrl: Vector2
			if din.x != 0:
				ctrl = Vector2(p1.x, p0.y)
			else:
				ctrl = Vector2(p0.x, p1.y)
			var n := 8
			for i in n + 1:
				var t := float(i) / n
				var q := (1 - t) * (1 - t) * p0 + 2 * (1 - t) * t * ctrl + t * t * p1
				pts.append(q)
	_cache[k] = pts
	return pts

static func path_length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i].distance_to(pts[i - 1])
	return l

## Movement (ein,eout) pairs that cross each other inside a junction tile.
static func conflicts(a: int, b: int) -> bool:
	var k := a * 16 + b
	if _conflicts.has(k):
		return _conflicts[k]
	var pa := path(a >> 2, a & 3)
	var pb := path(b >> 2, b & 3)
	var hit := false
	if a == b:
		hit = false
	elif (a >> 2) == (b >> 2):
		hit = false   # same entry lane: plain following
	elif (a & 3) == (b & 3):
		hit = true    # merging into the same exit lane
	else:
		for i in range(1, pa.size()):
			for j in range(1, pb.size()):
				if Geometry2D.segment_intersects_segment(pa[i - 1], pa[i], pb[j - 1], pb[j]) != null:
					hit = true
					break
			if hit:
				break
	_conflicts[k] = hit
	return hit
