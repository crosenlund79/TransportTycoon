class_name InfraMesher
## Roads, railway track, stations, stops, depots, bridges and signal posts,
## merged into one mesh per chunk. Also reports where street lamps stand so
## the world view can put light pools under them at night.

const ASPHALT := Color(0.27, 0.27, 0.29)
const SIDEWALK := Color(0.68, 0.66, 0.62)
const KERB := Color(0.78, 0.77, 0.74)
const VERGE := Color(0.52, 0.48, 0.40)
const BALLAST := Color(0.50, 0.47, 0.43)
const SLEEPER := Color(0.36, 0.27, 0.19)
const RAIL := Color(0.58, 0.57, 0.58)
const RAIL_TOP := Color(0.82, 0.82, 0.84)
const CONCRETE := Color(0.72, 0.70, 0.66)
const BRICK := Color(0.60, 0.33, 0.25)
const MARK := Color(0.93, 0.92, 0.86)
const ROAD_HW := 0.22

const F_LAMP := 2.0
const F_SHOP := 8.0
const F_ASPHALT := 9.0
const F_GRAVEL := 10.0
const F_TILES := 11.0
const F_BRICK := 12.0
const F_METAL := 13.0
const F_PAVING := 14.0
const F_WOOD := 15.0
const F_SHEET := 17.0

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

## Street and platform lamp positions (lamp head) in a chunk.
static func lamp_points(world: World, cx: int, cy: int) -> PackedVector3Array:
	var map := world.map
	var out := PackedVector3Array()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			if map.road[i] != 0 and _has_lamp(map, x, y, i):
				out.append(_lamp_pos(map, x, y, i))
			if map.occ_kind(i) == C.Occ.STATION and map.stile_kind(i) == C.STile.RAIL:
				var base := map.corner(x, y, 0) * C.H_STEP
				var along_x := map.stile_axis(i) == 1
				for side in [-1.0, 1.0]:
					var off := Vector3(0, 0, side * 0.4) if along_x else Vector3(side * 0.4, 0, 0)
					out.append(Vector3(x + 0.5, base + 0.38, y + 0.5) + off)
	return out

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
	var down := Vector3(0, -Track.RAIL_Y - 0.004, 0)
	if ballast:
		var tw := 0.16
		var bw := 0.27
		var top := Vector3(0, -0.026, 0)
		var at := a2 + top; var bt := b2 + top
		var ab := a2 + down; var bb := b2 + down
		mb.quad(at - r * tw, at + r * tw, bt + r * tw, bt - r * tw, BALLAST, F_GRAVEL, Vector3.UP)
		mb.quad(at + r * tw, ab + r * bw, bb + r * bw, bt + r * tw, BALLAST.darkened(0.15), F_GRAVEL, r + Vector3.UP * 0.3)
		mb.quad(at - r * tw, bt - r * tw, bb - r * bw, ab - r * bw, BALLAST.darkened(0.15), F_GRAVEL, -r + Vector3.UP * 0.3)
	var basis := Basis(r, Vector3.UP, -f)
	var n := maxi(2, int(L / 0.11))
	for k in n:
		var t := (k + 0.5) / n
		var c := a.lerp(b, t) + Vector3(0, -0.026, 0)
		mb.box(Transform3D(basis, c), Vector3(0.27, 0.013, 0.04), SLEEPER, F_WOOD)
	for s in [-1.0, 1.0]:
		var off: Vector3 = r * (0.075 * s)
		var mid := (a2 + b2) * 0.5 + off
		# foot, web and a bright worn head
		mb.box(Transform3D(basis, mid + Vector3(0, -0.014, 0)), Vector3(0.022, 0.004, L + 0.06), RAIL.darkened(0.4))
		mb.box(Transform3D(basis, mid + Vector3(0, -0.012, 0)), Vector3(0.008, 0.008, L + 0.06), RAIL.darkened(0.3), F_METAL)
		mb.box(Transform3D(basis, mid + Vector3(0, -0.005, 0)), Vector3(0.015, 0.007, L + 0.06), RAIL, F_METAL, false, RAIL_TOP)

static func _sy(map: MapData, x: int, y: int, lx: float, lz: float) -> float:
	return map.surface_y(x, y, lx, lz)

static func _rect(mb: MB, map: MapData, x: int, y: int, x0: float, z0: float, x1: float, z1: float, h: float, col: Color, flag := 0.0) -> void:
	var p0 := Vector3(x + x0, _sy(map, x, y, x0, z0) + h, y + z0)
	var p1 := Vector3(x + x1, _sy(map, x, y, x1, z0) + h, y + z0)
	var p2 := Vector3(x + x1, _sy(map, x, y, x1, z1) + h, y + z1)
	var p3 := Vector3(x + x0, _sy(map, x, y, x0, z1) + h, y + z1)
	mb.quad(p0, p1, p2, p3, col, flag, Vector3.UP)

## Vertical kerb face along an edge of a rectangle (dir: which side faces out).
static func _kerb_face(mb: MB, map: MapData, x: int, y: int, x0: float, z0: float, x1: float, z1: float, h0: float, h1: float, out: Vector3) -> void:
	var a := Vector3(x + x0, _sy(map, x, y, x0, z0), y + z0)
	var b := Vector3(x + x1, _sy(map, x, y, x1, z1), y + z1)
	mb.quad(a + Vector3(0, h0, 0), a + Vector3(0, h1, 0), b + Vector3(0, h1, 0), b + Vector3(0, h0, 0), KERB, F_PAVING, out)

static func _has_lamp(map: MapData, x: int, y: int, i: int) -> bool:
	var town := map.road_owner[i] == 2 or map.ground[i] == C.Ground.PAVED
	return town and (x * 3 + y * 5) % 4 == 0 and map.occ_kind(i) != C.Occ.STATION and map.rail[i] == 0

static func _lamp_pos(map: MapData, x: int, y: int, _i: int) -> Vector3:
	var lx := 0.5 + ROAD_HW + 0.05
	var lz := 0.5 + ROAD_HW + 0.05
	return Vector3(x + lx - 0.07, _sy(map, x, y, lx, lz) + 0.31, y + lz - 0.07)

static func _road_tile(mb: MB, world: World, x: int, y: int, i: int) -> void:
	var map := world.map
	var bits: int = map.road[i]
	var hw := ROAD_HW
	var lo := 0.5 - hw
	var hi := 0.5 + hw
	var hgt := RoadGeo.ROAD_Y
	var town := map.road_owner[i] == 2 or map.ground[i] == C.Ground.PAVED
	var col := ASPHALT if town else ASPHALT.lightened(0.04)
	var arms := 0
	for k in 4:
		if bits & (1 << k):
			arms += 1
	# Gravel verge under country roads so the edge does not float on the grass.
	if not town:
		var vw := 0.05
		_rect(mb, map, x, y, lo - vw, lo - vw, hi + vw, hi + vw, hgt - 0.012, VERGE, F_GRAVEL)
		if bits & 1: _rect(mb, map, x, y, lo - vw, 0.0, hi + vw, lo, hgt - 0.012, VERGE, F_GRAVEL)
		if bits & 4: _rect(mb, map, x, y, lo - vw, hi, hi + vw, 1.0, hgt - 0.012, VERGE, F_GRAVEL)
		if bits & 8: _rect(mb, map, x, y, 0.0, lo - vw, lo, hi + vw, hgt - 0.012, VERGE, F_GRAVEL)
		if bits & 2: _rect(mb, map, x, y, hi, lo - vw, 1.0, hi + vw, hgt - 0.012, VERGE, F_GRAVEL)
	_rect(mb, map, x, y, lo, lo, hi, hi, hgt, col, F_ASPHALT)
	if bits & 1: _rect(mb, map, x, y, lo, 0.0, hi, lo, hgt, col, F_ASPHALT)
	if bits & 4: _rect(mb, map, x, y, lo, hi, hi, 1.0, hgt, col, F_ASPHALT)
	if bits & 8: _rect(mb, map, x, y, 0.0, lo, lo, hi, hgt, col, F_ASPHALT)
	if bits & 2: _rect(mb, map, x, y, hi, lo, 1.0, hi, hgt, col, F_ASPHALT)
	var is_stop := map.occ_kind(i) == C.Occ.STATION
	var mh := hgt + 0.002
	# Centre dashes on straight sections, edge lines on country roads.
	if (bits == 5 or bits == 10) and not is_stop:
		for k in 3:
			var t0 := 0.06 + k * 0.33
			if bits == 5:
				_rect(mb, map, x, y, 0.492, t0, 0.508, t0 + 0.17, mh, MARK)
			else:
				_rect(mb, map, x, y, t0, 0.492, t0 + 0.17, 0.508, mh, MARK)
		if not town:
			for s in [-1.0, 1.0]:
				var e: float = 0.5 + s * (hw - 0.025)
				if bits == 5:
					_rect(mb, map, x, y, e - 0.006, 0.0, e + 0.006, 1.0, mh, MARK.darkened(0.08))
				else:
					_rect(mb, map, x, y, 0.0, e - 0.006, 1.0, e + 0.006, mh, MARK.darkened(0.08))
	# Zebra crossings on the arms of town junctions.
	if town and arms >= 3 and not is_stop and map.rail[i] == 0:
		for k in 4:
			if not (bits & (1 << k)):
				continue
			for s in 5:
				var a := lo + 0.02 + s * (hw * 2.0 - 0.04) / 5.0
				var b := a + 0.045
				match k:
					0: _rect(mb, map, x, y, a, 0.03, b, 0.12, mh, MARK)
					2: _rect(mb, map, x, y, a, 0.88, b, 0.97, mh, MARK)
					3: _rect(mb, map, x, y, 0.03, a, 0.12, b, mh, MARK)
					1: _rect(mb, map, x, y, 0.88, a, 0.97, b, mh, MARK)
	# Raised kerbs and pavements for town streets
	if town:
		var sw := 0.08
		var h2 := hgt + 0.014
		var sc := SIDEWALK
		if not (bits & 1): _rect(mb, map, x, y, lo - sw, lo - sw, hi + sw, lo, h2, sc, F_PAVING); _kerb_face(mb, map, x, y, lo, lo, hi, lo, hgt, h2, Vector3(0, 0, 1))
		if not (bits & 4): _rect(mb, map, x, y, lo - sw, hi, hi + sw, hi + sw, h2, sc, F_PAVING); _kerb_face(mb, map, x, y, lo, hi, hi, hi, hgt, h2, Vector3(0, 0, -1))
		if not (bits & 8): _rect(mb, map, x, y, lo - sw, lo, lo, hi, h2, sc, F_PAVING); _kerb_face(mb, map, x, y, lo, lo, lo, hi, hgt, h2, Vector3(1, 0, 0))
		if not (bits & 2): _rect(mb, map, x, y, hi, lo, hi + sw, hi, h2, sc, F_PAVING); _kerb_face(mb, map, x, y, hi, lo, hi, hi, hgt, h2, Vector3(-1, 0, 0))
		if bits & 1:
			_rect(mb, map, x, y, lo - sw, 0.0, lo, lo, h2, sc, F_PAVING); _rect(mb, map, x, y, hi, 0.0, hi + sw, lo, h2, sc, F_PAVING)
			_kerb_face(mb, map, x, y, lo, 0.0, lo, lo, hgt, h2, Vector3(1, 0, 0)); _kerb_face(mb, map, x, y, hi, 0.0, hi, lo, hgt, h2, Vector3(-1, 0, 0))
		if bits & 4:
			_rect(mb, map, x, y, lo - sw, hi, lo, 1.0, h2, sc, F_PAVING); _rect(mb, map, x, y, hi, hi, hi + sw, 1.0, h2, sc, F_PAVING)
			_kerb_face(mb, map, x, y, lo, hi, lo, 1.0, hgt, h2, Vector3(1, 0, 0)); _kerb_face(mb, map, x, y, hi, hi, hi, 1.0, hgt, h2, Vector3(-1, 0, 0))
		if bits & 8:
			_rect(mb, map, x, y, 0.0, lo - sw, lo, lo, h2, sc, F_PAVING); _rect(mb, map, x, y, 0.0, hi, lo, hi + sw, h2, sc, F_PAVING)
			_kerb_face(mb, map, x, y, 0.0, lo, lo, lo, hgt, h2, Vector3(0, 0, 1)); _kerb_face(mb, map, x, y, 0.0, hi, lo, hi, hgt, h2, Vector3(0, 0, -1))
		if bits & 2:
			_rect(mb, map, x, y, hi, lo - sw, 1.0, lo, h2, sc, F_PAVING); _rect(mb, map, x, y, hi, hi, 1.0, hi + sw, h2, sc, F_PAVING)
			_kerb_face(mb, map, x, y, hi, lo, 1.0, lo, hgt, h2, Vector3(0, 0, 1)); _kerb_face(mb, map, x, y, hi, hi, 1.0, hi, hgt, h2, Vector3(0, 0, -1))
		# Street lamp: post, arm and lantern
		if _has_lamp(map, x, y, i):
			var lx := hi + sw * 0.6
			var lz := hi + sw * 0.6
			var base := Vector3(x + lx, _sy(map, x, y, lx, lz), y + lz)
			mb.cyl(Transform3D(Basis(), base), 0.01, 0.33, 6, Color(0.20, 0.22, 0.22), F_METAL, 0.006)
			var arm := Transform3D(Basis(Vector3.UP, PI * 0.25), base + Vector3(0, 0.32, 0))
			mb.box(arm.translated_local(Vector3(0, 0, 0.05)), Vector3(0.008, 0.008, 0.1), Color(0.20, 0.22, 0.22), F_METAL)
			var head := base + Vector3(-0.07, 0.31, -0.07)
			mb.box(Transform3D(Basis(), head), Vector3(0.04, 0.018, 0.04), Color(0.18, 0.2, 0.2), F_METAL)
			mb.box(Transform3D(Basis(), head + Vector3(0, -0.008, 0)), Vector3(0.03, 0.01, 0.03), Color(1.0, 0.9, 0.65), F_LAMP)
	# Level crossing: crossbuck signs at the corners (barriers are dynamic)
	if map.rail[i] != 0:
		for corner in [Vector2(0.14, 0.14), Vector2(0.86, 0.86)]:
			var base2 := Vector3(x + corner.x, _sy(map, x, y, corner.x, corner.y), y + corner.y)
			mb.cyl(Transform3D(Basis(), base2), 0.012, 0.26, 5, Color(0.9, 0.9, 0.9), F_METAL)
			var yaw := PI * 0.25
			for s in [-1.0, 1.0]:
				mb.box(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), s * 0.7), base2 + Vector3(0, 0.25, 0)), Vector3(0.012, 0.13, 0.004), Color(0.95, 0.95, 0.95))
			mb.box(Transform3D(Basis(Vector3.UP, yaw), base2 + Vector3(0, 0.18, 0)), Vector3(0.05, 0.025, 0.015), Color(0.12, 0.12, 0.12))

static func _station_tile(mb: MB, world: World, x: int, y: int, i: int) -> void:
	var map := world.map
	var kind := map.stile_kind(i)
	var axis := map.stile_axis(i)
	var base := map.corner(x, y, 0) * C.H_STEP
	var st: Station = world.stations.get(map.occ_id(i))
	var hue := fposmod(float(st.id if st else 0) * 0.137, 1.0)
	var accent := Color.from_hsv(hue, 0.55, 0.62)
	var roof := Color(0.32, 0.34, 0.37)
	var along_x := axis == 1
	var basis := Basis(Vector3.UP, PI * 0.5) if along_x else Basis()
	var xf := Transform3D(basis, Vector3(x + 0.5, base, y + 0.5))
	# Neighbouring station tiles along the axis (for platform ends).
	var dvec := Vector2i(1, 0) if along_x else Vector2i(0, 1)
	var prev_same := _same_station(map, x - dvec.x, y - dvec.y, map.occ_id(i), kind)
	var next_same := _same_station(map, x + dvec.x, y + dvec.y, map.occ_id(i), kind)
	if kind == C.STile.RAIL:
		for side in [-1.0, 1.0]:
			# Platform with coping stones and a yellow safety line
			mb.box(xf.translated_local(Vector3(side * 0.37, 0, 0)), Vector3(0.24, 0.075, 1.0), CONCRETE.darkened(0.15), F_BRICK, false, CONCRETE)
			mb.box(xf.translated_local(Vector3(side * 0.265, 0.075, 0)), Vector3(0.03, 0.006, 1.0), Color(0.85, 0.84, 0.8), F_PAVING)
			mb.box(xf.translated_local(Vector3(side * 0.29, 0.0755, 0)), Vector3(0.012, 0.006, 1.0), Color(0.95, 0.8, 0.12))
			mb.box(xf.translated_local(Vector3(side * 0.385, 0.0752, 0)), Vector3(0.2, 0.002, 1.0), CONCRETE, F_PAVING)
			# Canopy: columns, valance, glazed roof light, lamps
			for zz in [-0.3, 0.3]:
				mb.cyl(xf.translated_local(Vector3(side * 0.43, 0.075, zz)), 0.011, 0.3, 6, Color(0.24, 0.30, 0.28), F_METAL)
				mb.box(xf.translated_local(Vector3(side * 0.40, 0.33, zz)), Vector3(0.08, 0.012, 0.012), Color(0.24, 0.30, 0.28), F_METAL)
			var cz0 := -0.5 if prev_same else -0.42
			var cz1 := 0.5 if next_same else 0.42
			var cl := cz1 - cz0
			var cm := (cz0 + cz1) * 0.5
			var cxf := xf.translated_local(Vector3(side * 0.40, 0.375, cm))
			mb.quad(cxf * Vector3(-side * 0.13, -0.01, -cl * 0.5), cxf * Vector3(-side * 0.13, -0.01, cl * 0.5), cxf * Vector3(side * 0.1, 0.03, cl * 0.5), cxf * Vector3(side * 0.1, 0.03, -cl * 0.5), roof, F_SHEET, Vector3.UP)
			mb.quad(cxf * Vector3(-side * 0.13, -0.01, -cl * 0.5), cxf * Vector3(side * 0.1, 0.03, -cl * 0.5), cxf * Vector3(side * 0.1, 0.03, cl * 0.5), cxf * Vector3(-side * 0.13, -0.01, cl * 0.5), roof.darkened(0.4), 0.0, Vector3.DOWN)
			mb.box(xf.translated_local(Vector3(side * 0.27, 0.33, cm)), Vector3(0.008, 0.04, cl), accent)
			mb.box(xf.translated_local(Vector3(side * 0.40, 0.355, 0)), Vector3(0.03, 0.012, 0.5), Color(1.0, 0.9, 0.65), F_LAMP)
			# Furniture: bench, bin, name board on the ends
			mb.box(xf.translated_local(Vector3(side * 0.44, 0.095, 0.1)), Vector3(0.05, 0.012, 0.15), Color(0.45, 0.30, 0.18), F_WOOD)
			mb.box(xf.translated_local(Vector3(side * 0.465, 0.105, 0.1)), Vector3(0.006, 0.03, 0.15), Color(0.45, 0.30, 0.18), F_WOOD)
			mb.cyl(xf.translated_local(Vector3(side * 0.45, 0.075, -0.15)), 0.015, 0.04, 6, Color(0.2, 0.3, 0.25), F_METAL)
			if not prev_same or not next_same:
				var ez := -0.36 if not prev_same else 0.36
				for pz in [-0.06, 0.06]:
					mb.cyl(xf.translated_local(Vector3(side * 0.47, 0.075, ez + pz)), 0.006, 0.15, 4, Color(0.2, 0.2, 0.2))
				mb.box(xf.translated_local(Vector3(side * 0.47, 0.2, ez)), Vector3(0.008, 0.04, 0.16), accent.darkened(0.2))
				mb.box(xf.translated_local(Vector3(side * 0.465, 0.205, ez)), Vector3(0.002, 0.026, 0.13), Color(0.95, 0.95, 0.92))
			# Ramp at the open platform ends
			if not prev_same:
				mb.quad(xf * Vector3(side * 0.26, 0.075, -0.5), xf * Vector3(side * 0.49, 0.075, -0.5), xf * Vector3(side * 0.49, 0.0, -0.58), xf * Vector3(side * 0.26, 0.0, -0.58), CONCRETE.darkened(0.1), F_PAVING, xf.basis * Vector3(0, 1, -1))
			if not next_same:
				mb.quad(xf * Vector3(side * 0.26, 0.075, 0.5), xf * Vector3(side * 0.26, 0.0, 0.58), xf * Vector3(side * 0.49, 0.0, 0.58), xf * Vector3(side * 0.49, 0.075, 0.5), CONCRETE.darkened(0.1), F_PAVING, xf.basis * Vector3(0, 1, 1))
	else:
		var truck := kind == C.STile.TRUCK
		for side in [-1.0, 1.0]:
			var sx: float = side * (ROAD_HW + 0.07)
			if truck:
				# Loading dock with a corrugated shed, roller doors and pallets
				mb.box(xf.translated_local(Vector3(sx, 0, 0)), Vector3(0.12, 0.07, 0.9), CONCRETE.darkened(0.1), F_PAVING)
				var sh := xf.translated_local(Vector3(sx + side * 0.1, 0, 0))
				mb.box(sh, Vector3(0.1, 0.3, 0.84), Color(0.62, 0.55, 0.42), F_SHEET, false, Color(0.4, 0.4, 0.42))
				for zz in [-0.25, 0.05, 0.3]:
					mb.box(sh.translated_local(Vector3(-side * 0.051, 0.07, zz)), Vector3(0.002, 0.16, 0.18), Color(0.35, 0.36, 0.38), F_SHEET)
				mb.box(sh.translated_local(Vector3(-side * 0.07, 0.25, 0)), Vector3(0.06, 0.01, 0.86), Color(0.3, 0.3, 0.32), F_METAL)
				for zz in [-0.2, 0.15]:
					mb.box(xf.translated_local(Vector3(sx, 0.07, zz)), Vector3(0.07, 0.01, 0.07), Color(0.6, 0.45, 0.25), F_WOOD)
					mb.box(xf.translated_local(Vector3(sx, 0.08, zz)), Vector3(0.06, 0.05, 0.06), Color(0.75, 0.60, 0.38), F_WOOD)
				mb.box(xf.translated_local(Vector3(sx, 0.07, 0.35)), Vector3(0.05, 0.12, 0.05), accent)
			else:
				# Bus shelter: glass, roof, timetable and a stop flag
				var sh := xf.translated_local(Vector3(sx + side * 0.03, 0.0, side * 0.2))
				mb.box(sh.translated_local(Vector3(side * 0.04, 0, 0)), Vector3(0.006, 0.17, 0.28), Color(0.55, 0.7, 0.8), F_SHOP)
				for zz in [-0.14, 0.14]:
					mb.cyl(sh.translated_local(Vector3(side * 0.04, 0, zz)), 0.006, 0.19, 4, Color(0.25, 0.25, 0.27), F_METAL)
					mb.box(sh.translated_local(Vector3(0, 0, zz)), Vector3(0.08, 0.17, 0.004), Color(0.55, 0.7, 0.8), F_SHOP)
				mb.box(sh.translated_local(Vector3(0, 0.19, 0)), Vector3(0.12, 0.014, 0.32), accent)
				mb.box(sh.translated_local(Vector3(side * 0.02, 0.03, 0)), Vector3(0.03, 0.01, 0.22), Color(0.4, 0.3, 0.2), F_WOOD)
				mb.cyl(xf.translated_local(Vector3(sx, 0, -side * 0.3)), 0.007, 0.28, 5, Color(0.3, 0.3, 0.3), F_METAL)
				mb.box(xf.translated_local(Vector3(sx, 0.25, -side * 0.3)), Vector3(0.012, 0.07, 0.07), accent, F_LAMP)
		# Bay markings
		for side2 in [-1.0, 1.0]:
			var lx: float = 0.5 + side2 * 0.14
			if along_x:
				_rect(mb, map, x, y, 0.1, lx - 0.008, 0.9, lx + 0.008, RoadGeo.ROAD_Y + 0.003, Color(0.95, 0.8, 0.1))
			else:
				_rect(mb, map, x, y, lx - 0.008, 0.1, lx + 0.008, 0.9, RoadGeo.ROAD_Y + 0.003, Color(0.95, 0.8, 0.1))

static func _same_station(map: MapData, x: int, y: int, sid: int, kind: int) -> bool:
	if not map.inb(x, y):
		return false
	var j := map.idx(x, y)
	return map.occ_kind(j) == C.Occ.STATION and map.occ_id(j) == sid and map.stile_kind(j) == kind

static func _depot(mb: MB, world: World, x: int, y: int, i: int) -> void:
	var map := world.map
	var dep: Dictionary = world.depots[map.occ_id(i)]
	var base := map.corner(x, y, 0) * C.H_STEP
	var e: int = dep.entry
	var yaw: float = [PI, PI * 0.5, 0.0, -PI * 0.5][e]
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(x + 0.5, base, y + 0.5))
	if dep.kind == "road":
		var wall := Color(0.74, 0.68, 0.58)
		mb.box(xf.translated_local(Vector3(0, 0, -0.08)), Vector3(0.74, 0.34, 0.66), wall, F_BRICK)
		mb.gable(Transform3D(xf.basis * Basis(Vector3.UP, PI * 0.5), xf.origin + xf.basis * Vector3(0, 0, -0.08)), 0.72, 0.8, 0.34, 0.14, Color(0.30, 0.36, 0.44), wall)
		for s in [-0.17, 0.17]:
			mb.box(xf.translated_local(Vector3(s, 0, 0.252)), Vector3(0.28, 0.25, 0.006), Color(0.42, 0.44, 0.46), F_SHEET)
		mb.box(xf.translated_local(Vector3(0, 0.27, 0.26)), Vector3(0.5, 0.045, 0.012), Color(0.2, 0.35, 0.6))
		mb.box(xf.translated_local(Vector3(0, 0.278, 0.268)), Vector3(0.36, 0.028, 0.004), Color(1.0, 0.9, 0.5), F_LAMP)
		mb.quad(xf * Vector3(-0.38, 0.008, 0.25), xf * Vector3(0.38, 0.008, 0.25), xf * Vector3(0.38, 0.008, 0.5), xf * Vector3(-0.38, 0.008, 0.5), Color(0.34, 0.34, 0.35), F_ASPHALT, Vector3.UP)
	else:
		var wall := BRICK
		for s in [-1.0, 1.0]:
			mb.box(xf.translated_local(Vector3(s * 0.31, 0, -0.05)), Vector3(0.06, 0.48, 0.86), wall, F_BRICK)
			for k in 3:
				mb.box(xf.translated_local(Vector3(s * 0.342, 0.2, -0.32 + k * 0.27)), Vector3(0.004, 0.14, 0.12), Color(0.22, 0.26, 0.32), 1.0)
		mb.box(xf.translated_local(Vector3(0, 0, -0.47)), Vector3(0.68, 0.48, 0.06), wall, F_BRICK)
		mb.box(xf.translated_local(Vector3(0, 0.36, 0.37)), Vector3(0.68, 0.14, 0.05), wall, F_BRICK)
		mb.box(xf.translated_local(Vector3(0, 0.34, 0.398)), Vector3(0.5, 0.02, 0.01), Color(0.85, 0.8, 0.7))
		mb.gable(Transform3D(xf.basis * Basis(Vector3.UP, PI * 0.5), xf.origin + xf.basis * Vector3(0, 0, -0.05)), 0.94, 0.78, 0.5, 0.22, Color(0.28, 0.28, 0.32), wall)
		# roof vent lantern and a smoke chimney
		mb.box(xf.translated_local(Vector3(0, 0.64, -0.05)), Vector3(0.12, 0.08, 0.6), Color(0.3, 0.3, 0.33), F_SHEET)
		mb.cyl(xf.translated_local(Vector3(0.22, 0.5, -0.35)), 0.035, 0.32, 8, wall.darkened(0.1), F_BRICK)
		mb.box(xf.translated_local(Vector3(0, 0.44, 0.405)), Vector3(0.22, 0.05, 0.01), Color(0.95, 0.85, 0.4), F_LAMP)
		# inspection pit apron
		mb.quad(xf * Vector3(-0.3, 0.006, 0.4), xf * Vector3(0.3, 0.006, 0.4), xf * Vector3(0.3, 0.006, 0.5), xf * Vector3(-0.3, 0.006, 0.5), Color(0.4, 0.38, 0.36), F_PAVING, Vector3.UP)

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
	var rail: bool = b.type == "rail"
	var steel := Color(0.30, 0.36, 0.44) if rail else Color(0.62, 0.62, 0.6)
	mb.box(Transform3D(basis, mid), Vector3(0.62, 0.08, len + 0.05), Color(0.48, 0.47, 0.46), F_PAVING, true, ASPHALT if not rail else BALLAST)
	if rail:
		var a := start + Vector3(0, lvl_y + Track.RAIL_Y, 0)
		track_segment(mb, a, a + along * len, false)
		# Pratt truss: chords, verticals, diagonals, top bracing
		for s in [-1.0, 1.0]:
			var off: Vector3 = side * (0.3 * s)
			mb.box(Transform3D(basis, mid + off + Vector3(0, 0.08, 0)), Vector3(0.035, 0.035, len), steel, F_METAL)
			mb.box(Transform3D(basis, mid + off + Vector3(0, 0.42, 0)), Vector3(0.035, 0.035, len - 0.36), steel, F_METAL)
			var segs := n * 2
			for k in segs + 1:
				var p := start + along * (len * k / segs) + off + Vector3(0, lvl_y, 0)
				var hgt := 0.42 if (k > 0 and k < segs) else 0.1
				mb.box(Transform3D(Basis(), p), Vector3(0.028, hgt, 0.028), steel, F_METAL)
				if k < segs:
					var q := start + along * (len * (k + 0.5) / segs) + off + Vector3(0, lvl_y + 0.02, 0)
					var tilt := Basis(side, 0.68 if k < segs / 2 else -0.68)
					if k > 0 and k < segs - 1:
						mb.box(Transform3D(tilt, q), Vector3(0.018, 0.46, 0.018), steel, F_METAL)
			# rivet-line highlight on the top chord
			mb.box(Transform3D(basis, mid + off + Vector3(0, 0.44, 0)), Vector3(0.04, 0.006, len - 0.36), steel.lightened(0.2), F_METAL)
		for k in n * 2 - 1:
			var p2 := start + along * (len * (k + 1) / (n * 2)) + Vector3(0, lvl_y + 0.42, 0)
			mb.box(Transform3D(basis * Basis(Vector3.UP, PI * 0.5), p2), Vector3(0.02, 0.02, 0.6), steel, F_METAL)
	else:
		var a2 := start + Vector3(0, lvl_y + RoadGeo.ROAD_Y, 0)
		var w := ROAD_HW
		mb.quad(a2 - side * w, a2 + side * w, a2 + side * w + along * len, a2 - side * w + along * len, ASPHALT, F_ASPHALT, Vector3.UP)
		for k in 3:
			var t0 := 0.1 + k * len / 3.0
			var c0 := a2 + along * t0 + Vector3(0, 0.002, 0)
			mb.quad(c0 - side * 0.008, c0 + side * 0.008, c0 + side * 0.008 + along * 0.2, c0 - side * 0.008 + along * 0.2, MARK, 0.0, Vector3.UP)
		for s2 in [-1.0, 1.0]:
			mb.box(Transform3D(basis, mid + side * (0.29 * s2) + Vector3(0, 0.08, 0)), Vector3(0.04, 0.03, len), Color(0.7, 0.7, 0.68), F_PAVING)
			mb.box(Transform3D(basis, mid + side * (0.29 * s2) + Vector3(0, 0.17, 0)), Vector3(0.012, 0.012, len), steel, F_METAL)
			var posts := int(len / 0.2)
			for k in posts + 1:
				mb.box(Transform3D(Basis(), start + along * (len * k / posts) + side * (0.29 * s2) + Vector3(0, lvl_y, 0)), Vector3(0.01, 0.17, 0.01), steel, F_METAL)
	# Masonry piers with a cutwater in the river
	for k in n:
		var c := start + along * (k + 0.5)
		var tx := int(floor(c.x))
		var tz := int(floor(c.z))
		var gy := map.tile_min(tx, tz) * C.H_STEP if map.inb(tx, tz) else 0.0
		var wet := map.inb(tx, tz) and map.is_water(tx, tz)
		if wet:
			gy = -0.45
		var h := lvl_y - 0.08 - gy
		if h > 0.05:
			mb.box(Transform3D(basis, Vector3(c.x, gy, c.z)), Vector3(0.52, h, 0.16), Color(0.62, 0.58, 0.52), F_BRICK)
			mb.box(Transform3D(basis, Vector3(c.x, gy + h - 0.03, c.z)), Vector3(0.58, 0.03, 0.2), Color(0.70, 0.67, 0.62), F_PAVING)
			if wet:
				mb.box(Transform3D(basis * Basis(Vector3.UP, PI * 0.25), Vector3(c.x, gy, c.z) + side * 0.26), Vector3(0.11, 0.55, 0.11), Color(0.58, 0.55, 0.5), F_BRICK)
				mb.box(Transform3D(basis * Basis(Vector3.UP, PI * 0.25), Vector3(c.x, gy, c.z) - side * 0.26), Vector3(0.11, 0.55, 0.11), Color(0.58, 0.55, 0.5), F_BRICK)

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

## Colour-light signal: mast with ladder, target plate with hoods, base.
static func _signal_post(mb: MB, head: Dictionary) -> void:
	var p: Vector3 = head.pos
	var yaw := atan2(-head.dir.x, -head.dir.z)
	var b := Basis(Vector3.UP, yaw)
	mb.box(Transform3D(b, p), Vector3(0.06, 0.02, 0.06), CONCRETE.darkened(0.1), F_PAVING)
	mb.cyl(Transform3D(Basis(), p), 0.012, 0.46, 6, Color(0.28, 0.28, 0.3), F_METAL)
	# ladder behind the mast
	var back := b * Vector3(0, 0, -0.035)
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(b, p + back + b * Vector3(s * 0.012, 0, 0)), Vector3(0.004, 0.32, 0.004), Color(0.35, 0.35, 0.37), F_METAL)
	for k in 6:
		mb.box(Transform3D(b, p + back + Vector3(0, 0.03 + k * 0.05, 0)), Vector3(0.026, 0.003, 0.003), Color(0.35, 0.35, 0.37), F_METAL)
	# head with a black target plate and white border
	mb.box(Transform3D(b, p + Vector3(0, 0.32, 0)), Vector3(0.06, 0.14, 0.04), Color(0.1, 0.1, 0.11), F_METAL)
	mb.box(Transform3D(b, p + Vector3(0, 0.31, -0.022) + b * Vector3(0, 0, 0)), Vector3(0.1, 0.17, 0.004), Color(0.92, 0.92, 0.9))
	mb.box(Transform3D(b, p + Vector3(0, 0.315, -0.025)), Vector3(0.085, 0.155, 0.004), Color(0.08, 0.08, 0.09))
	for yy in [0.42, 0.38]:
		mb.box(Transform3D(b, p + Vector3(0, yy + 0.017, 0) + b * Vector3(0, 0, 0.035)), Vector3(0.036, 0.005, 0.025), Color(0.08, 0.08, 0.09), F_METAL)
