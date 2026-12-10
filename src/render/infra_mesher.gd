class_name InfraMesher
## Roads, railway track, stations, stops, depots, bridges and signal posts,
## merged into one mesh per chunk.

const ASPHALT := Color(0.26, 0.26, 0.28)
const SIDEWALK := Color(0.66, 0.64, 0.60)
const BALLAST := Color(0.46, 0.43, 0.39)
const SLEEPER := Color(0.32, 0.24, 0.17)
const RAIL := Color(0.62, 0.62, 0.66)
const CONCRETE := Color(0.70, 0.69, 0.66)
const ROAD_HW := 0.22

static func build_chunk(world: World, cx: int, cy: int) -> ArrayMesh:
	var map := world.map
	var mb := MB.new()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			if map.road[i] != 0:
				_road_tile(mb, world, x, y, i)
			if map.rail[i] != 0:
				for p in 6:
					if map.rail[i] & (1 << p):
						var pts := Track.state_points(map, i * 8 + p, 0)
						track_segment(mb, pts[0], pts[1], true)
			match map.occ_kind(i):
				C.Occ.STATION:
					_station_tile(mb, world, x, y, i)
				C.Occ.DEPOT:
					_depot(mb, world, x, y, i)
	for bid in map.bridges:
		var b: Dictionary = map.bridges[bid]
		if b.x >= x0 and b.x < x0 + C.CHUNK and b.y >= y0 and b.y < y0 + C.CHUNK:
			_bridge(mb, world, b)
	for key in map.signals:
		var e := edge_from_key(map, key)
		if e.x >= x0 and e.x < x0 + C.CHUNK and e.y >= y0 and e.y < y0 + C.CHUNK:
			for head in signal_heads(map, key):
				_signal_post(mb, head)
	return mb.commit()

## Ballast, sleepers and rails along a straight segment (a, b at rail-top height).
static func track_segment(mb: MB, a: Vector3, b: Vector3, ballast: bool) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.001:
		return
	var f := d / L
	var r := f.cross(Vector3.UP).normalized()
	var ext := f * 0.03
	var a2 := a - ext
	var b2 := b + ext
	var down := Vector3(0, -Track.RAIL_Y, 0)
	if ballast:
		var tw := 0.17
		var bw := 0.25
		var top := Vector3(0, -0.022, 0)
		var at := a2 + top; var bt := b2 + top
		var ab := a2 + down; var bb := b2 + down
		mb.quad(at - r * tw, at + r * tw, bt + r * tw, bt - r * tw, BALLAST, 0.0, Vector3.UP)
		mb.quad(at + r * tw, ab + r * bw, bb + r * bw, bt + r * tw, BALLAST.darkened(0.12), 0.0, r + Vector3.UP * 0.3)
		mb.quad(at - r * tw, bt - r * tw, bb - r * bw, ab - r * bw, BALLAST.darkened(0.12), 0.0, -r + Vector3.UP * 0.3)
	var n := maxi(2, int(L / 0.14))
	for k in n:
		var t := (k + 0.5) / n
		var c := a.lerp(b, t) + Vector3(0, -0.02, 0)
		var basis := Basis(r, Vector3.UP, -f)
		mb.box(Transform3D(basis, c), Vector3(0.3, 0.012, 0.045), SLEEPER)
	for s in [-1.0, 1.0]:
		var off: Vector3 = r * (0.075 * s)
		var basis2 := Basis(r, Vector3.UP, -f)
		var mid := (a2 + b2) * 0.5 + off + Vector3(0, -0.018, 0)
		mb.box(Transform3D(basis2, mid), Vector3(0.018, 0.018, L + 0.06), RAIL, 0.0, false, RAIL.lightened(0.25))

static func _sy(map: MapData, x: int, y: int, lx: float, lz: float) -> float:
	return map.surface_y(x, y, lx, lz)

static func _rect(mb: MB, map: MapData, x: int, y: int, x0: float, z0: float, x1: float, z1: float, h: float, col: Color, flag := 0.0) -> void:
	var p0 := Vector3(x + x0, _sy(map, x, y, x0, z0) + h, y + z0)
	var p1 := Vector3(x + x1, _sy(map, x, y, x1, z0) + h, y + z0)
	var p2 := Vector3(x + x1, _sy(map, x, y, x1, z1) + h, y + z1)
	var p3 := Vector3(x + x0, _sy(map, x, y, x0, z1) + h, y + z1)
	mb.quad(p0, p1, p2, p3, col, flag, Vector3.UP)

static func _road_tile(mb: MB, world: World, x: int, y: int, i: int) -> void:
	var map := world.map
	var bits: int = map.road[i]
	var hw := ROAD_HW
	var lo := 0.5 - hw
	var hi := 0.5 + hw
	var hgt := RoadGeo.ROAD_Y
	var town := map.road_owner[i] == 2
	var col := ASPHALT
	_rect(mb, map, x, y, lo, lo, hi, hi, hgt, col)
	if bits & 1: _rect(mb, map, x, y, lo, 0.0, hi, lo, hgt, col)
	if bits & 4: _rect(mb, map, x, y, lo, hi, hi, 1.0, hgt, col)
	if bits & 8: _rect(mb, map, x, y, 0.0, lo, lo, hi, hgt, col)
	if bits & 2: _rect(mb, map, x, y, hi, lo, 1.0, hi, hgt, col)
	var is_stop := map.occ_kind(i) == C.Occ.STATION
	# Lane markings on straight sections
	if (bits == 5 or bits == 10) and not is_stop:
		var mark := Color(0.92, 0.9, 0.8)
		for k in 3:
			var t0 := 0.08 + k * 0.33
			if bits == 5:
				_rect(mb, map, x, y, 0.49, t0, 0.51, t0 + 0.16, hgt + 0.002, mark)
			else:
				_rect(mb, map, x, y, t0, 0.49, t0 + 0.16, 0.51, hgt + 0.002, mark)
	# Kerbs / sidewalks for town streets
	if town or map.ground[i] == C.Ground.PAVED:
		var sw := 0.07
		var h2 := hgt + 0.012
		var sc := SIDEWALK
		# Along each side not opened by a connection
		if not (bits & 1): _rect(mb, map, x, y, lo - sw, lo - sw, hi + sw, lo, h2, sc)
		if not (bits & 4): _rect(mb, map, x, y, lo - sw, hi, hi + sw, hi + sw, h2, sc)
		if not (bits & 8): _rect(mb, map, x, y, lo - sw, lo, lo, hi, h2, sc)
		if not (bits & 2): _rect(mb, map, x, y, hi, lo, hi + sw, hi, h2, sc)
		if bits & 1:
			_rect(mb, map, x, y, lo - sw, 0.0, lo, lo, h2, sc); _rect(mb, map, x, y, hi, 0.0, hi + sw, lo, h2, sc)
		if bits & 4:
			_rect(mb, map, x, y, lo - sw, hi, lo, 1.0, h2, sc); _rect(mb, map, x, y, hi, hi, hi + sw, 1.0, h2, sc)
		if bits & 8:
			_rect(mb, map, x, y, 0.0, lo - sw, lo, lo, h2, sc); _rect(mb, map, x, y, 0.0, hi, lo, hi + sw, h2, sc)
		if bits & 2:
			_rect(mb, map, x, y, hi, lo - sw, 1.0, lo, h2, sc); _rect(mb, map, x, y, hi, hi, 1.0, hi + sw, h2, sc)
		# Street lamps
		if (x * 3 + y * 5) % 4 == 0 and not is_stop and map.rail[i] == 0:
			var lx := hi + sw * 0.5
			var lz := hi + sw * 0.5
			var base := Vector3(x + lx, _sy(map, x, y, lx, lz), y + lz)
			mb.cyl(Transform3D(Basis(), base), 0.008, 0.3, 4, Color(0.25, 0.25, 0.27))
			mb.box(Transform3D(Basis(), base + Vector3(-0.02, 0.29, -0.02)), Vector3(0.05, 0.02, 0.05), Color(1.0, 0.9, 0.6), 2.0)
	# Level crossing barriers
	if map.rail[i] != 0:
		var stripe := Color(0.9, 0.9, 0.9)
		for corner in [Vector2(0.18, 0.18), Vector2(0.82, 0.82)]:
			var base2 := Vector3(x + corner.x, _sy(map, x, y, corner.x, corner.y), y + corner.y)
			mb.cyl(Transform3D(Basis(), base2), 0.015, 0.16, 5, stripe)
			mb.box(Transform3D(Basis(), base2 + Vector3(0, 0.16, 0)), Vector3(0.05, 0.03, 0.05), Color(0.9, 0.15, 0.1), 2.0)

static func _station_tile(mb: MB, world: World, x: int, y: int, i: int) -> void:
	var map := world.map
	var kind := map.stile_kind(i)
	var axis := map.stile_axis(i)
	var base := map.corner(x, y, 0) * C.H_STEP
	var st: Station = world.stations.get(map.occ_id(i))
	var hue := fposmod(float(st.id if st else 0) * 0.137, 1.0)
	var roof := Color(0.36, 0.38, 0.42).lerp(Color.from_hsv(hue, 0.55, 0.55), 0.35)
	var along_x := axis == 1
	var basis := Basis(Vector3.UP, PI * 0.5) if along_x else Basis()
	var xf := Transform3D(basis, Vector3(x + 0.5, base, y + 0.5))
	if kind == C.STile.RAIL:
		for side in [-1.0, 1.0]:
			# Platform
			mb.box(xf.translated_local(Vector3(side * 0.37, 0, 0)), Vector3(0.24, 0.07, 1.0), CONCRETE, 0.0, false, CONCRETE.lightened(0.08))
			mb.box(xf.translated_local(Vector3(side * 0.26, 0.069, 0)), Vector3(0.02, 0.003, 1.0), Color(0.95, 0.8, 0.1))
			# Canopy
			for zz in [-0.35, 0.35]:
				mb.cyl(xf.translated_local(Vector3(side * 0.42, 0.07, zz)), 0.012, 0.32, 4, Color(0.35, 0.35, 0.38))
			mb.box(xf.translated_local(Vector3(side * 0.41, 0.39, 0)), Vector3(0.19, 0.025, 0.98), roof, 0.0, false, roof)
			mb.box(xf.translated_local(Vector3(side * 0.40, 0.36, 0)), Vector3(0.03, 0.02, 0.9), Color(1.0, 0.9, 0.6), 2.0)
			# Bench
			mb.box(xf.translated_local(Vector3(side * 0.43, 0.07, 0.1)), Vector3(0.05, 0.04, 0.16), Color(0.45, 0.3, 0.2))
	else:
		var truck := kind == C.STile.TRUCK
		for side in [-1.0, 1.0]:
			var sx: float = side * (ROAD_HW + 0.07)
			if truck:
				mb.box(xf.translated_local(Vector3(sx, 0, 0)), Vector3(0.12, 0.07, 0.9), Color(0.6, 0.58, 0.55))
				mb.box(xf.translated_local(Vector3(sx + side * 0.1, 0, 0)), Vector3(0.1, 0.32, 0.8), Color(0.55, 0.48, 0.38), 0.0, false, Color(0.4, 0.4, 0.42))
				mb.box(xf.translated_local(Vector3(sx, 0.07, 0.2)), Vector3(0.07, 0.07, 0.07), Color(0.75, 0.55, 0.3))
			else:
				var sh := xf.translated_local(Vector3(sx + side * 0.02, 0.0, side * 0.2))
				mb.box(sh, Vector3(0.12, 0.2, 0.3), Color(0.55, 0.75, 0.85), 0.0, false, roof)
				mb.box(sh.translated_local(Vector3(0, 0.2, 0)), Vector3(0.16, 0.02, 0.34), roof)
				mb.cyl(xf.translated_local(Vector3(sx, 0, -side * 0.3)), 0.01, 0.28, 4, Color(0.3, 0.3, 0.3))
				mb.box(xf.translated_local(Vector3(sx, 0.24, -side * 0.3)), Vector3(0.02, 0.08, 0.08), Color(0.15, 0.45, 0.85), 2.0)
		# Bay markings
		for side2 in [-1.0, 1.0]:
			var lx: float = 0.5 + side2 * 0.14
			if along_x:
				_rect(mb, map, x, y, 0.1, lx - 0.01, 0.9, lx + 0.01, RoadGeo.ROAD_Y + 0.003, Color(0.95, 0.8, 0.1))
			else:
				_rect(mb, map, x, y, lx - 0.01, 0.1, lx + 0.01, 0.9, RoadGeo.ROAD_Y + 0.003, Color(0.95, 0.8, 0.1))

static func _depot(mb: MB, world: World, x: int, y: int, i: int) -> void:
	var map := world.map
	var dep: Dictionary = world.depots[map.occ_id(i)]
	var base := map.corner(x, y, 0) * C.H_STEP
	var e: int = dep.entry
	var yaw: float = [PI, PI * 0.5, 0.0, -PI * 0.5][e]
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(x + 0.5, base, y + 0.5))
	if dep.kind == "road":
		mb.box(xf.translated_local(Vector3(0, 0, -0.08)), Vector3(0.7, 0.36, 0.62), Color(0.72, 0.66, 0.56))
		mb.gable(Transform3D(xf.basis * Basis(Vector3.UP, PI * 0.5), xf.origin + xf.basis * Vector3(0, 0, -0.08)), 0.68, 0.76, 0.36, 0.16, Color(0.35, 0.4, 0.5), Color(0.72, 0.66, 0.56))
		mb.box(xf.translated_local(Vector3(0, 0, 0.225)), Vector3(0.42, 0.28, 0.01), Color(0.25, 0.25, 0.28))
		mb.box(xf.translated_local(Vector3(0, 0.3, 0.226)), Vector3(0.3, 0.05, 0.01), Color(0.95, 0.85, 0.3), 2.0)
	else:
		var wall := Color(0.62, 0.38, 0.30)
		mb.box(xf.translated_local(Vector3(-0.31, 0, -0.05)), Vector3(0.06, 0.5, 0.86), wall)
		mb.box(xf.translated_local(Vector3(0.31, 0, -0.05)), Vector3(0.06, 0.5, 0.86), wall)
		mb.box(xf.translated_local(Vector3(0, 0, -0.47)), Vector3(0.68, 0.5, 0.06), wall)
		mb.box(xf.translated_local(Vector3(0, 0.38, 0.37)), Vector3(0.68, 0.12, 0.04), wall)
		mb.gable(Transform3D(xf.basis * Basis(Vector3.UP, PI * 0.5), xf.origin + xf.basis * Vector3(0, 0, -0.05)), 0.92, 0.76, 0.5, 0.22, Color(0.3, 0.3, 0.34), wall)
		mb.box(xf.translated_local(Vector3(0, 0.44, 0.395)), Vector3(0.2, 0.05, 0.01), Color(0.95, 0.85, 0.3), 2.0)

static func _bridge(mb: MB, world: World, b: Dictionary) -> void:
	var map := world.map
	var lvl_y: float = b.level * C.H_STEP
	var along := Vector3(1, 0, 0) if b.axis == 1 else Vector3(0, 0, 1)
	var side := Vector3(0, 0, 1) if b.axis == 1 else Vector3(1, 0, 0)
	var start := Vector3(b.x, 0, b.y) + (Vector3(0, 0, 0.5) if b.axis == 1 else Vector3(0.5, 0, 0))
	var n: int = b.n
	var len := float(n)
	var basis := Basis.looking_at(along, Vector3.UP)
	var mid := start + along * (len * 0.5) + Vector3(0, lvl_y - 0.08, 0)
	var steel := Color(0.35, 0.42, 0.52) if b.type == "rail" else Color(0.62, 0.62, 0.6)
	mb.box(Transform3D(basis, mid), Vector3(0.62, 0.08, len + 0.05), Color(0.5, 0.5, 0.5), 0.0, true, ASPHALT if b.type == "road" else BALLAST)
	if b.type == "rail":
		var a := start + Vector3(0, lvl_y + Track.RAIL_Y, 0)
		track_segment(mb, a, a + along * len, false)
		# Truss girders
		for s in [-1.0, 1.0]:
			var off: Vector3 = side * (0.3 * s)
			mb.box(Transform3D(basis, mid + off + Vector3(0, 0.08, 0)), Vector3(0.03, 0.03, len), steel)
			mb.box(Transform3D(basis, mid + off + Vector3(0, 0.34, 0)), Vector3(0.03, 0.03, len - 0.3), steel)
			var segs := n * 2
			for k in segs + 1:
				var p := start + along * (len * k / segs) + off + Vector3(0, lvl_y, 0)
				mb.box(Transform3D(Basis(), p), Vector3(0.03, 0.34, 0.03), steel)
				if k < segs:
					var q := start + along * (len * (k + 0.5) / segs) + off + Vector3(0, lvl_y + 0.02, 0)
					var tilt := Basis(side, 0.75 if k % 2 == 0 else -0.75)
					mb.box(Transform3D(tilt, q), Vector3(0.02, 0.38, 0.02), steel)
	else:
		var a2 := start + Vector3(0, lvl_y + RoadGeo.ROAD_Y, 0)
		var w := ROAD_HW
		mb.quad(a2 - side * w, a2 + side * w, a2 + side * w + along * len, a2 - side * w + along * len, ASPHALT, 0.0, Vector3.UP)
		for s2 in [-1.0, 1.0]:
			mb.box(Transform3D(basis, mid + side * (0.29 * s2) + Vector3(0, 0.08, 0)), Vector3(0.03, 0.1, len), steel)
	# Piers
	for k in n:
		var c := start + along * (k + 0.5)
		var tx := int(floor(c.x))
		var tz := int(floor(c.z))
		var gy := map.tile_min(tx, tz) * C.H_STEP if map.inb(tx, tz) else 0.0
		if map.inb(tx, tz) and map.is_water(tx, tz):
			gy = -0.4
		var h := lvl_y - 0.08 - gy
		if h > 0.05:
			mb.box(Transform3D(basis, Vector3(c.x, gy, c.z)), Vector3(0.5, h, 0.14), Color(0.6, 0.58, 0.55))

## Lattice edge key -> tile (x, y) owning the edge as north (k=0) or west (k=1).
static func edge_from_key(map: MapData, key: int) -> Vector3i:
	var k := key & 1
	var cell := key >> 1
	return Vector3i(cell % (map.w + 1), cell / (map.w + 1), k)

## Signal heads on an edge: [{pos, dir (travel direction vector), bit}]
static func signal_heads(map: MapData, key: int) -> Array:
	var e := edge_from_key(map, key)
	var mask: int = map.signals.get(key, 0)
	var out: Array = []
	var mid: Vector3
	var axis_v: Vector3
	if e.z == 0:
		mid = Vector3(e.x + 0.5, 0, e.y)
		axis_v = Vector3(0, 0, 1)
	else:
		mid = Vector3(e.x, 0, e.y + 0.5)
		axis_v = Vector3(1, 0, 0)
	var hy := map.height_at(mid.x + axis_v.x * -0.2, mid.z + axis_v.z * -0.2)
	hy = maxf(hy, map.height_at(mid.x + axis_v.x * 0.2, mid.z + axis_v.z * 0.2))
	for bit in [1, 2]:
		if mask & bit == 0:
			continue
		var travel: Vector3 = axis_v if bit == 1 else -axis_v
		var right := travel.cross(Vector3.UP).normalized()
		var pos := mid - travel * 0.12 + right * 0.3
		pos.y = hy
		out.append({"pos": pos, "dir": travel, "bit": bit, "key": key})
	return out

static func _signal_post(mb: MB, head: Dictionary) -> void:
	var p: Vector3 = head.pos
	mb.cyl(Transform3D(Basis(), p), 0.014, 0.42, 5, Color(0.3, 0.3, 0.32))
	var yaw := atan2(-head.dir.x, -head.dir.z)
	mb.box(Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, 0.33, 0)), Vector3(0.07, 0.13, 0.05), Color(0.12, 0.12, 0.13))
