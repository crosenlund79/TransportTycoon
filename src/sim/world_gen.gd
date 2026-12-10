class_name WorldGen
## Seeded procedural world: rolling terrain with hills, a river valley,
## woodland, four towns with streets, roads between some towns and eleven
## industries placed to create interesting transport distances.

const PREFIX := ["Ash", "Bram", "Cal", "Dun", "Elm", "Fair", "Glen", "Hart", "Kel", "Lark", "Marl", "Nor", "Oak",
	"Pen", "Rook", "Stan", "Thorn", "Wel", "Brook", "Cole", "Kings", "Mill", "Stone", "West", "High", "Red", "Alder",
	"Bex", "Cran", "Fen", "Hazel", "Lind", "Wren", "Sel", "Tarn"]
const SUFFIX := ["ford", "bury", "ton", "field", "wick", "dale", "mouth", "stead", "bridge", "ham", "ley", "worth",
	"haven", "moor", "gate", "by", "combe", "hurst", "well"]

static func generate(world: World, seed_value: int) -> void:
	var t0 := Time.get_ticks_msec()
	world.seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	world.rng.seed = seed_value * 7919 + 17
	var map := world.map
	var river := _make_river(map, rng)
	var hc := _make_heights(map, rng, river, seed_value)
	_apply_heights(map, hc, river)
	_ground_and_trees(map, rng, seed_value)
	_make_towns(world, rng)
	_connect_towns(world, rng)
	_make_industries(world, rng)
	_fields(world, rng, seed_value)
	world.cargo.recompute_all()
	world.rail.topology_changed()
	world.roads.topology_changed()
	print("World generated (seed %d) in %d ms" % [seed_value, Time.get_ticks_msec() - t0])

# -----------------------------------------------------------------------------
static func _make_river(map: MapData, rng: RandomNumberGenerator) -> Dictionary:
	var tiles := {}
	var horizontal := rng.randf() < 0.5
	var n := FastNoiseLite.new()
	n.seed = rng.randi()
	n.frequency = 0.02
	var length := map.w if horizontal else map.h
	var across := map.h if horizontal else map.w
	var base := rng.randf_range(across * 0.32, across * 0.68)
	var prev := -1
	for t in length:
		var off := n.get_noise_1d(t) * 26.0 + sin(t * 0.06 + rng.randf() * 0.0) * 6.0
		var c := clampi(int(round(base + off)), 14, across - 16)
		var lo := c
		var hi := c + 1
		if prev >= 0:
			lo = mini(lo, prev)
			hi = maxi(hi, prev + 1)
		for k in range(lo, hi + 1):
			var x := t if horizontal else k
			var y := k if horizontal else t
			tiles[map.idx(x, y)] = true
		prev = c
	return tiles

static func _make_heights(map: MapData, rng: RandomNumberGenerator, river: Dictionary, s: int) -> PackedInt32Array:
	var cw := map.w + 1
	var ch := map.h + 1
	var hills := FastNoiseLite.new()
	hills.seed = s + 11
	hills.frequency = 0.011
	hills.fractal_octaves = 4
	var detail := FastNoiseLite.new()
	detail.seed = s + 23
	detail.frequency = 0.06
	# Distance (in corners) to the river.
	var dist := PackedInt32Array()
	dist.resize(cw * ch)
	dist.fill(9999)
	var queue: Array[int] = []
	for t in river:
		var x: int = t % map.w
		var y: int = t / map.w
		for c in [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x, y + 1), Vector2i(x + 1, y + 1)]:
			var ci: int = c.y * cw + c.x
			if dist[ci] != 0:
				dist[ci] = 0
				queue.append(ci)
	var head := 0
	while head < queue.size():
		var ci: int = queue[head]
		head += 1
		var cx := ci % cw
		var cy := ci / cw
		for d in 4:
			var nx: int = cx + C.DX[d]
			var ny: int = cy + C.DY[d]
			if nx < 0 or ny < 0 or nx >= cw or ny >= ch:
				continue
			var ni := ny * cw + nx
			if dist[ni] > dist[ci] + 1:
				dist[ni] = dist[ci] + 1
				queue.append(ni)
	var hc := PackedInt32Array()
	hc.resize(cw * ch)
	for y in ch:
		for x in cw:
			var raw := hills.get_noise_2d(x, y) * 0.5 + 0.5
			var hv := pow(maxf(0.0, raw - 0.40) / 0.60, 1.25) * 11.0 + detail.get_noise_2d(x, y) * 0.7 + 0.6
			var dv: float = maxf(0.0, (dist[y * cw + x] - 2.0) * 0.55)
			hv = minf(hv, dv)
			# Lower toward the map border for a tidy diorama edge.
			var border := mini(mini(x, y), mini(cw - 1 - x, ch - 1 - y))
			hv = minf(hv, border * 0.8 + 1.0)
			hc[y * cw + x] = clampi(int(round(hv)), 0, 12)
	# Slope limit: neighbouring corners differ by at most one level.
	var changed := true
	var guard := 0
	while changed and guard < 40:
		changed = false
		guard += 1
		for y in ch:
			for x in cw:
				var i := y * cw + x
				var v := hc[i]
				if x > 0: v = mini(v, hc[i - 1] + 1)
				if y > 0: v = mini(v, hc[i - cw] + 1)
				if v != hc[i]:
					hc[i] = v
					changed = true
		for y in range(ch - 1, -1, -1):
			for x in range(cw - 1, -1, -1):
				var i := y * cw + x
				var v := hc[i]
				if x < cw - 1: v = mini(v, hc[i + 1] + 1)
				if y < ch - 1: v = mini(v, hc[i + cw] + 1)
				if v != hc[i]:
					hc[i] = v
					changed = true
	return hc

static func _apply_heights(map: MapData, hc: PackedInt32Array, river: Dictionary) -> void:
	var cw := map.w + 1
	for y in map.h:
		for x in map.w:
			var i := map.idx(x, y)
			if river.has(i):
				map.set_corners(x, y, -1, -1, -1, -1)
				map.ground[i] = C.Ground.WATER
			else:
				map.set_corners(x, y, hc[y * cw + x], hc[y * cw + x + 1], hc[(y + 1) * cw + x + 1], hc[(y + 1) * cw + x])

static func _ground_and_trees(map: MapData, rng: RandomNumberGenerator, s: int) -> void:
	var wood := FastNoiseLite.new()
	wood.seed = s + 41
	wood.frequency = 0.035
	wood.fractal_octaves = 3
	var meadow := FastNoiseLite.new()
	meadow.seed = s + 57
	meadow.frequency = 0.05
	for y in map.h:
		for x in map.w:
			var i := map.idx(x, y)
			if map.ground[i] == C.Ground.WATER:
				continue
			var g := C.Ground.GRASS
			var near_water := false
			for d in 4:
				var nx: int = x + C.DX[d]
				var ny: int = y + C.DY[d]
				if map.inb(nx, ny) and map.is_water(nx, ny):
					near_water = true
			var mx := map.tile_max(x, y)
			if near_water:
				g = C.Ground.SAND
			elif mx >= 7 or (mx >= 5 and mx - map.tile_min(x, y) >= 1 and rng.randf() < 0.35):
				g = C.Ground.ROCK
			elif meadow.get_noise_2d(x, y) > 0.35:
				g = C.Ground.MEADOW
			map.ground[i] = g
			var wv := wood.get_noise_2d(x, y) + (0.12 if mx >= 3 else 0.0)
			if g != C.Ground.SAND and wv > 0.18:
				map.trees[i] = clampi(int((wv - 0.18) * 14.0) + 1, 1, 4)
				if map.trees[i] >= 3:
					map.ground[i] = C.Ground.FOREST
			elif g != C.Ground.SAND and rng.randf() < 0.025:
				map.trees[i] = 1

static func town_name(rng: RandomNumberGenerator, used: Dictionary) -> String:
	for attempt in 50:
		var n: String = PREFIX[rng.randi_range(0, PREFIX.size() - 1)] + SUFFIX[rng.randi_range(0, SUFFIX.size() - 1)]
		if not used.has(n):
			used[n] = true
			return n
	return "Newtown %d" % used.size()

# -----------------------------------------------------------------------------
static func _flatness(map: MapData, cx: int, cy: int, r: int) -> int:
	var score := 0
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if not map.inb(x, y) or map.is_water(x, y):
				score -= 3
				continue
			if map.tile_max(x, y) - map.tile_min(x, y) <= 1:
				score += 1
			if map.is_flat(x, y):
				score += 1
	return score

static func _make_towns(world: World, rng: RandomNumberGenerator) -> void:
	var map := world.map
	var sizes := [1350, 720, 620, 300]
	var arms := [9, 7, 6, 4]
	var used_names := {}
	var centers: Array[Vector2i] = []
	for ti in 4:
		var best := Vector2i(-1, -1)
		var best_score := -1e9
		var min_sep := 40.0
		for attempt in 500:
			var cx := rng.randi_range(14, map.w - 15)
			var cy := rng.randi_range(14, map.h - 15)
			if map.is_water(cx, cy):
				continue
			var sep_ok := true
			for c in centers:
				if Vector2(c - Vector2i(cx, cy)).length() < min_sep - attempt * 0.03:
					sep_ok = false
					break
			if not sep_ok:
				continue
			var score := float(_flatness(map, cx, cy, 5)) + rng.randf() * 20.0 - map.tile_max(cx, cy) * 2.0
			# Keep a little distance from the river.
			for r in range(1, 5):
				for d in 4:
					var wx: int = cx + C.DX[d] * r
					var wy: int = cy + C.DY[d] * r
					if map.inb(wx, wy) and map.is_water(wx, wy):
						score -= 30
			if score > best_score:
				best_score = score
				best = Vector2i(cx, cy)
		if best.x < 0:
			continue
		centers.append(best)
		var town := Town.new()
		town.id = world.towns.size()
		town.name = town_name(rng, used_names)
		town.cx = best.x
		town.cy = best.y
		town.radius = arms[ti] + 1
		world.towns.append(town)
		_build_town(world, town, rng, sizes[ti], arms[ti])

static func _build_town(world: World, town: Town, rng: RandomNumberGenerator, target_pop: int, arm: int) -> void:
	var map := world.map
	var b := world.builder
	var c := Vector2i(town.cx, town.cy)
	# Flatten the town centre gently.
	var lvl := map.tile_max(c.x, c.y)
	for y in range(c.y - 1, c.y + 2):
		for x in range(c.x - 1, c.x + 2):
			if map.inb(x, y) and not map.is_water(x, y) and b._corners_within(x, y, lvl):
				map.level_tile(x, y, lvl)
	var arm_ends: Array[Vector2i] = []
	for d in 4:
		var l: int = arm + rng.randi_range(-1, 1)
		var e := Vector2i(clampi(c.x + C.DX[d] * l, 2, map.w - 3), clampi(c.y + C.DY[d] * l, 2, map.h - 3))
		var res := b.build_road(c, e, 2, true)
		if res.ok:
			arm_ends.append(e)
	# Side streets
	for d in 4:
		for s in range(2, arm + 1, 3):
			var p := Vector2i(c.x + C.DX[d] * s, c.y + C.DY[d] * s)
			if not map.inb(p.x, p.y) or map.road[map.idx(p.x, p.y)] == 0:
				continue
			for side in [1, 3]:
				if rng.randf() < (0.75 if arm >= 7 else 0.45):
					var pd: int = (d + side) & 3
					var l2: int = rng.randi_range(2, 4 if arm >= 7 else 3)
					var e2 := Vector2i(clampi(p.x + C.DX[pd] * l2, 2, map.w - 3), clampi(p.y + C.DY[pd] * l2, 2, map.h - 3))
					b.build_road(p, e2, 2, true)
	# Connect some side-street ends into loops for bigger towns.
	if arm >= 7:
		for d in 4:
			var p1 := Vector2i(c.x + C.DX[d] * 3 + C.DX[(d + 1) & 3] * 3, c.y + C.DY[d] * 3 + C.DY[(d + 1) & 3] * 3)
			var p2 := Vector2i(c.x + C.DX[d] * 3, c.y + C.DY[d] * 3)
			if map.inb(p1.x, p1.y) and rng.randf() < 0.7:
				b.build_road(p2, p1, 2, true)
				b.build_road(p1, Vector2i(c.x + C.DX[(d + 1) & 3] * 3, c.y + C.DY[(d + 1) & 3] * 3), 2, true)
	# Houses
	var r := arm + 2
	var cand: Array = []
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			if map.inb(x, y):
				cand.append([Vector2(x - c.x, y - c.y).length() + rng.randf() * 2.5, x, y])
	cand.sort_custom(func(a, bb): return a[0] < bb[0])
	for item in cand:
		if town.population >= target_pop:
			break
		var x: int = item[1]
		var y: int = item[2]
		if not world.cargo.house_spot_ok(x, y):
			continue
		if not map.is_flat(x, y):
			map.level_tile(x, y, map.tile_max(x, y))
		world.cargo.add_house(town, x, y, world.cargo.style_for(town, x, y, rng), rng)
		var i := map.idx(x, y)
		if item[0] < arm * 0.35:
			map.ground[i] = C.Ground.PAVED
	# Clear trees within the town.
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			if map.inb(x, y) and Vector2(x - c.x, y - c.y).length() < r:
				map.trees[map.idx(x, y)] = 0
				if map.road[map.idx(x, y)] != 0 and Vector2(x - c.x, y - c.y).length() < arm * 0.4:
					map.ground[map.idx(x, y)] = C.Ground.PAVED

static func _connect_towns(world: World, rng: RandomNumberGenerator) -> void:
	var pairs: Array = []
	var ts := world.towns
	for a in ts.size():
		for b in range(a + 1, ts.size()):
			pairs.append([Vector2(ts[a].cx - ts[b].cx, ts[a].cy - ts[b].cy).length(), a, b])
	pairs.sort_custom(func(p, q): return p[0] < q[0])
	var built := 0
	for p in pairs:
		if built >= 2:
			break
		var ta: Town = ts[p[1]]
		var tb: Town = ts[p[2]]
		var res := world.builder.build_road(Vector2i(ta.cx, ta.cy), Vector2i(tb.cx, tb.cy), 2, true)
		if res.ok:
			built += 1
	var _u := rng

# -----------------------------------------------------------------------------
static func _land_sides(map: MapData) -> PackedInt32Array:
	var side := PackedInt32Array()
	side.resize(map.w * map.h)
	side.fill(-1)
	var label := 0
	for start in map.w * map.h:
		if side[start] >= 0 or map.ground[start] == C.Ground.WATER:
			continue
		var q: Array[int] = [start]
		side[start] = label
		var head := 0
		while head < q.size():
			var i: int = q[head]
			head += 1
			var x := i % map.w
			var y := i / map.w
			for d in 4:
				var nx: int = x + C.DX[d]
				var ny: int = y + C.DY[d]
				if not map.inb(nx, ny):
					continue
				var ni := map.idx(nx, ny)
				if side[ni] < 0 and map.ground[ni] != C.Ground.WATER:
					side[ni] = label
					q.append(ni)
		label += 1
	return side

static func _make_industries(world: World, rng: RandomNumberGenerator) -> void:
	var map := world.map
	var sides := _land_sides(map)
	# (type, rule) in placement order. Rules reference earlier placements.
	var plan := [
		[C.Ind.POWER, {}],
		[C.Ind.STEEL_MILL, {"from": 0, "range": [34, 70]}],
		[C.Ind.FACTORY, {"from": 1, "range": [26, 48], "town": [10, 26]}],
		[C.Ind.SAWMILL, {"from": 2, "range": [24, 60], "town": [12, 30]}],
		[C.Ind.COAL_MINE, {"from": 0, "range": [20, 32], "hills": true}],
		[C.Ind.COAL_MINE, {"from": 1, "range": [24, 44], "away": 0, "away_min": 30, "hills": true}],
		[C.Ind.IRON_MINE, {"from": 1, "range": [26, 50], "across": 1, "hills": true}],
		[C.Ind.IRON_MINE, {"from": 1, "range": [36, 66], "hills": true}],
		[C.Ind.FOREST, {"from": 3, "range": [16, 30], "woods": true}],
		[C.Ind.FOREST, {"from": 3, "range": [30, 56], "woods": true}],
	]
	var placed: Array = []
	for item in plan:
		var type: int = item[0]
		var rule: Dictionary = item[1]
		var d: Dictionary = C.INDUSTRIES[type]
		var best := Vector2i(-1, -1)
		var best_score := -1e9
		var best_lvl := 0
		for attempt in 900:
			var x := rng.randi_range(3, map.w - 4 - d.w)
			var y := rng.randi_range(3, map.h - 4 - d.h)
			var lvl := _footprint_level(world, x, y, d.w, d.h)
			if lvl == -999:
				continue
			var ctr := Vector2(x + d.w * 0.5, y + d.h * 0.5)
			var score := rng.randf() * 6.0
			var ok := true
			for t in world.towns:
				var td := ctr.distance_to(Vector2(t.cx, t.cy))
				if td < t.radius + 6:
					ok = false
					break
				if rule.has("town") and td >= rule.town[0] and td <= rule.town[1]:
					score += 12
			if not ok:
				continue
			for other in placed:
				if ctr.distance_to(other.center()) < 11:
					ok = false
					break
			if not ok:
				continue
			if rule.has("from") and rule.from < placed.size():
				var dd := ctr.distance_to(placed[rule.from].center())
				var lo: float = rule.range[0]
				var hi: float = rule.range[1]
				if dd < lo:
					score -= (lo - dd) * 3.0
				elif dd > hi:
					score -= (dd - hi) * 3.0
				else:
					score += 20
			if rule.has("away") and rule.away < placed.size():
				if ctr.distance_to(placed[rule.away].center()) < rule.away_min:
					score -= 25
			if rule.has("across") and rule.across < placed.size():
				var other_ind: Industry = placed[rule.across]
				if sides[map.idx(x, y)] != sides[map.idx(other_ind.x, other_ind.y)]:
					score += 18
			if rule.get("hills", false):
				score += lvl * 1.5
			if rule.get("woods", false):
				score += _tree_count(map, x - 2, y - 2, d.w + 4, d.h + 4) * 0.6
			if type == C.Ind.POWER:
				score += 10.0 if _near_water(map, x, y, d.w, d.h, 5) else 0.0
			if score > best_score:
				best_score = score
				best = Vector2i(x, y)
				best_lvl = lvl
		if best.x < 0:
			push_warning("Could not place industry %s" % d.name)
			continue
		placed.append(_place_industry(world, type, best.x, best.y, best_lvl, rng))

static func _footprint_level(world: World, x: int, y: int, w: int, h: int) -> int:
	var map := world.map
	var lo := 99
	var hi := -99
	for yy in range(y - 1, y + h + 1):
		for xx in range(x - 1, x + w + 1):
			if not map.inb(xx, yy):
				return -999
			var i := map.idx(xx, yy)
			if map.is_water(xx, yy) or map.road[i] != 0 or map.rail[i] != 0 or map.occ[i] != 0:
				return -999
			if xx >= x and yy >= y and xx < x + w and yy < y + h:
				lo = mini(lo, map.tile_min(xx, yy))
				hi = maxi(hi, map.tile_max(xx, yy))
	if hi - lo > 2:
		return -999
	var lvl := int(round((hi + lo) / 2.0))
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			for c in 4:
				if absi(map.corner(xx, yy, c) - lvl) > 1:
					return -999
	return lvl

static func _tree_count(map: MapData, x: int, y: int, w: int, h: int) -> int:
	var n := 0
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			if map.inb(xx, yy):
				n += map.trees[map.idx(xx, yy)]
	return n

static func _near_water(map: MapData, x: int, y: int, w: int, h: int, r: int) -> bool:
	for yy in range(y - r, y + h + r):
		for xx in range(x - r, x + w + r):
			if map.inb(xx, yy) and map.is_water(xx, yy):
				return true
	return false

static func _place_industry(world: World, type: int, x: int, y: int, lvl: int, rng: RandomNumberGenerator) -> Industry:
	var map := world.map
	var d: Dictionary = C.INDUSTRIES[type]
	var ind := Industry.new()
	ind.id = world.industries.size()
	ind.type = type
	ind.x = x
	ind.y = y
	ind.w = d.w
	ind.h = d.h
	var town := world.nearest_town(x + d.w * 0.5, y + d.h * 0.5)
	ind.town_id = town.id if town else -1
	var base_name: String = d.name
	ind.name = (town.name + " " + base_name) if town else base_name
	for other in world.industries:
		if other.name == ind.name:
			ind.name = town.name + " " + ["North", "South", "East", "West", "Upper", "Lower"][rng.randi_range(0, 5)] + " " + base_name
	for c in d.produces:
		if ind.is_primary():
			ind.rate[c] = rng.randi_range(d.rate[0], d.rate[1])
	for yy in range(y, y + d.h):
		for xx in range(x, x + d.w):
			var i := map.idx(xx, yy)
			map.level_tile(xx, yy, lvl)
			map.set_occ(i, C.Occ.INDUSTRY, ind.id)
			map.trees[i] = 0
			match type:
				C.Ind.FOREST: map.ground[i] = C.Ground.FOREST
				C.Ind.COAL_MINE, C.Ind.IRON_MINE: map.ground[i] = C.Ground.ROCK
				_: map.ground[i] = C.Ground.PAVED
	if type == C.Ind.FOREST:
		for yy in range(y - 3, y + d.h + 3):
			for xx in range(x - 3, x + d.w + 3):
				if map.inb(xx, yy) and map.occ[map.idx(xx, yy)] == 0 and not map.is_water(xx, yy) \
						and map.road[map.idx(xx, yy)] == 0 and rng.randf() < 0.85:
					map.trees[map.idx(xx, yy)] = maxi(map.trees[map.idx(xx, yy)], rng.randi_range(2, 4))
					map.ground[map.idx(xx, yy)] = C.Ground.FOREST
	world.industries.append(ind)
	return ind

static func _fields(world: World, rng: RandomNumberGenerator, s: int) -> void:
	var map := world.map
	var n := FastNoiseLite.new()
	n.seed = s + 77
	n.frequency = 0.09
	for t in world.towns:
		var r0: int = t.radius + 1
		var r1: int = t.radius + 9
		for y in range(t.cy - r1, t.cy + r1 + 1):
			for x in range(t.cx - r1, t.cx + r1 + 1):
				if not map.inb(x, y):
					continue
				var dd := Vector2(x - t.cx, y - t.cy).length()
				if dd < r0 or dd > r1:
					continue
				var i := map.idx(x, y)
				if map.occ[i] != 0 or map.road[i] != 0 or map.is_water(x, y) or map.trees[i] > 1:
					continue
				if map.is_flat(x, y) and n.get_noise_2d(x, y) > 0.1:
					map.ground[i] = C.Ground.FIELD
					map.trees[i] = 0
	var _u := rng
