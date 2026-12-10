extends RefCounted
## Helpers shared by headless tests.

static func set_piece(w: World, x: int, y: int, p: int) -> void:
	w.map.rail[w.map.idx(x, y)] |= 1 << p

static func rail_line_x(w: World, x0: int, x1: int, y: int) -> void:
	for x in range(x0, x1 + 1):
		set_piece(w, x, y, 1)

static func done_rail(w: World) -> void:
	w.rail_rev += 1
	w.rail.topology_changed()

## Return a description of any physical conflict between trains, or "".
static func collision_check(w: World) -> String:
	var per_tile := {}
	for v in w.vehicle_order:
		if not v.is_train or v.in_depot:
			continue
		for s in v.segs:
			var t: int = s.x >> 3
			var p: int = s.x & 7
			var a: Array = per_tile.get(t if p < 6 else -1 - s.x, [])
			a.append([v.id, p])
			per_tile[t if p < 6 else -1 - s.x] = a
	for t in per_tile:
		var a: Array = per_tile[t]
		for i in a.size():
			for j in range(i + 1, a.size()):
				if a[i][0] != a[j][0] and (a[i][1] == a[j][1] or not RailNet._parallel(a[i][1], a[j][1])):
					return "trains %d and %d share tile %d (pieces %d/%d)" % [a[i][0], a[j][0], t, a[i][1], a[j][1]]
	return ""

## Road vehicles overlapping in the same lane (front-to-rear distance negative).
static func road_overlap_check(w: World) -> String:
	for k in w.roads.on_tile:
		var arr: Array = w.roads.on_tile[k]
		for a in arr:
			for b in arr:
				if a == b or a.in_depot or b.in_depot:
					continue
				if a.m == b.m and b.s > a.s and b.s - b.length < a.s - 0.02:
					return "%s and %s overlap on movement %d (%.2f / %.2f)" % [a.name, b.name, a.m, a.s, b.s]
	return ""

static func run_days(w: World, days: float, check: Callable = Callable()) -> String:
	var steps := int(days * 24.0)
	for i in steps:
		w.advance(1.0 / 24.0)
		if check.is_valid():
			var r: String = check.call()
			if r != "":
				return "day %.1f: %s" % [w.day + w.day_frac, r]
	return ""
