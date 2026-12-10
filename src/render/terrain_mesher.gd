class_name TerrainMesher
## Builds smooth-shaded terrain chunks with foundation skirts, the terrain
## data textures and the water mesh.

const SKIRT_PAIRS := [[[0, 3], [1, 2]], [[1, 0], [2, 3]], [[2, 1], [3, 0]], [[3, 2], [0, 1]]]
const CORNER_OFF := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
const BASE_LEVEL := -4
const WATER_Y := -0.13

static func ground_color(g: int, x: int, y: int, lvl: float) -> Color:
	var hsh := float(((x * 73856093) ^ (y * 19349663)) & 1023) / 1023.0
	var col: Color
	match g:
		C.Ground.GRASS: col = Color(0.33, 0.47, 0.21)
		C.Ground.MEADOW: col = Color(0.42, 0.51, 0.24)
		C.Ground.FIELD: col = Color(0.55, 0.58, 0.28)
		C.Ground.SAND: col = Color(0.74, 0.68, 0.48)
		C.Ground.ROCK: col = Color(0.50, 0.48, 0.44)
		C.Ground.FOREST: col = Color(0.30, 0.42, 0.18)
		C.Ground.PAVED: col = Color(0.56, 0.55, 0.52)
		C.Ground.WATER: col = Color(0.40, 0.36, 0.26)
		_: col = Color(0.42, 0.55, 0.25)
	var v := 0.94 + hsh * 0.12
	col = Color(col.r * v, col.g * v, col.b * v)
	if g == C.Ground.GRASS or g == C.Ground.MEADOW or g == C.Ground.FOREST:
		# Higher ground is drier and lighter.
		col = col.lerp(Color(0.62, 0.62, 0.40), clampf(lvl / 14.0, 0.0, 0.35))
	return col

## Height of the lattice point (X, Y), averaged over the tiles that share it.
static func _lattice(map: MapData, X: int, Y: int) -> float:
	var s := 0.0
	var n := 0
	for k in 4:
		var tx: int = X - (1 if k == 1 or k == 2 else 0)
		var ty: int = Y - (1 if k >= 2 else 0)
		if map.inb(tx, ty):
			# corner of tile (tx, ty) that sits on (X, Y)
			var c: int = [2, 3, 0, 1][k]
			s += map.corner(tx, ty, c)
			n += 1
	return s / maxf(1.0, n) * C.H_STEP

static func build_chunk(map: MapData, cx: int, cy: int) -> ArrayMesh:
	var mb := MB.new()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	var hs := C.H_STEP
	var x1 := mini(x0 + C.CHUNK, map.w)
	var y1 := mini(y0 + C.CHUNK, map.h)
	# Lattice heights with a one-point margin for central differences.
	var lw := x1 - x0 + 3
	var lat := PackedFloat32Array()
	lat.resize(lw * (y1 - y0 + 3))
	for Y in range(y0 - 1, y1 + 2):
		for X in range(x0 - 1, x1 + 2):
			lat[(Y - y0 + 1) * lw + (X - x0 + 1)] = _lattice(map, clampi(X, 0, map.w), clampi(Y, 0, map.h))
	for y in range(y0, y1):
		for x in range(x0, x1):
			var i := map.idx(x, y)
			var hh := [map.corner(x, y, 0), map.corner(x, y, 1), map.corner(x, y, 2), map.corner(x, y, 3)]
			var p := []
			var nrm := []
			for k in 4:
				var X := x + int(CORNER_OFF[k].x)
				var Y := y + int(CORNER_OFF[k].y)
				var py: float = hh[k] * hs
				p.append(Vector3(X, py, Y))
				var li := (Y - y0 + 1) * lw + (X - x0 + 1)
				if absf(lat[li] - py) <= hs * 1.01:
					var dx := lat[li + 1] - lat[li - 1]
					var dz := lat[li + lw] - lat[li - lw]
					nrm.append(Vector3(-dx * 0.5, 1.0, -dz * 0.5).normalized())
				else:
					nrm.append(Vector3.ZERO)
			var g: int = map.ground[i]
			var col := ground_color(g, x, y, (hh[0] + hh[2]) * 0.5)
			var tris: Array = [[0, 1, 3], [1, 2, 3]] if (hh[1] == hh[3] and hh[0] != hh[2]) else [[0, 1, 2], [0, 2, 3]]
			for t in tris:
				var a: Vector3 = p[t[0]]
				var b: Vector3 = p[t[1]]
				var c: Vector3 = p[t[2]]
				var fn := (c - a).cross(b - a).normalized()
				if fn.y < 0.0:
					fn = -fn
				var na: Vector3 = nrm[t[0]] if nrm[t[0]] != Vector3.ZERO else fn
				var nb: Vector3 = nrm[t[1]] if nrm[t[1]] != Vector3.ZERO else fn
				var nc: Vector3 = nrm[t[2]] if nrm[t[2]] != Vector3.ZERO else fn
				# Winding: MB.tri_n takes vertices as given; keep the face up.
				if (c - a).cross(b - a).y >= 0.0:
					mb.tri_n(a, b, c, na, nb, nc, col, col, col)
				else:
					mb.tri_n(a, c, b, na, nc, nb, col, col, col)
			# Skirts toward lower neighbours (foundations, river banks, map edge).
			for e in 4:
				var nx: int = x + C.DX[e]
				var ny: int = y + C.DY[e]
				var inside := map.inb(nx, ny)
				var pr: Array = SKIRT_PAIRS[e]
				var ca: int = pr[0][0]
				var cb: int = pr[1][0]
				var ta: float = hh[ca] * hs
				var tb: float = hh[cb] * hs
				var ba: float
				var bb: float
				if inside:
					ba = map.corner(nx, ny, pr[0][1]) * hs
					bb = map.corner(nx, ny, pr[1][1]) * hs
				else:
					ba = BASE_LEVEL * hs
					bb = BASE_LEVEL * hs
				if ta <= ba + 0.001 and tb <= bb + 0.001:
					continue
				var pa := Vector3(x + CORNER_OFF[ca].x, 0, y + CORNER_OFF[ca].y)
				var pb := Vector3(x + CORNER_OFF[cb].x, 0, y + CORNER_OFF[cb].y)
				var out := Vector3(C.DX[e], 0, C.DY[e])
				var scol := Color(0.42, 0.34, 0.26)
				if ta > ba and tb > bb:
					mb.quad(Vector3(pa.x, ta, pa.z), Vector3(pb.x, tb, pb.z), Vector3(pb.x, bb, pb.z), Vector3(pa.x, ba, pa.z), scol, 0.0, out)
				elif ta > ba:
					var s := (ta - ba) / ((ta - ba) - (tb - bb))
					var cp := pa.lerp(pb, s)
					mb.tri(Vector3(pa.x, ta, pa.z), Vector3(cp.x, lerpf(ta, tb, s), cp.z), Vector3(pa.x, ba, pa.z), scol, 0.0, out)
				else:
					var s2 := (tb - bb) / ((tb - bb) - (ta - ba))
					var cp2 := pb.lerp(pa, s2)
					mb.tri(Vector3(pb.x, tb, pb.z), Vector3(cp2.x, lerpf(tb, ta, s2), cp2.z), Vector3(pb.x, bb, pb.z), scol, 0.0, out)
	return mb.commit()

## Map-sized data textures for the terrain shader: base colour per tile and
## a mask (r field, g shoreline, b rock, a forest floor).
static func data_images(map: MapData) -> Array:
	var gi := Image.create(map.w, map.h, false, Image.FORMAT_RGBA8)
	var mi := Image.create(map.w, map.h, false, Image.FORMAT_RGBA8)
	update_images(map, gi, mi, Rect2i(0, 0, map.w, map.h))
	return [gi, mi]

static func update_images(map: MapData, gi: Image, mi: Image, r: Rect2i) -> void:
	var x0 := maxi(0, r.position.x - 3)
	var y0 := maxi(0, r.position.y - 3)
	var x1 := mini(map.w, r.end.x + 3)
	var y1 := mini(map.h, r.end.y + 3)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var i := map.idx(x, y)
			var g: int = map.ground[i]
			var lvl := (map.corner(x, y, 0) + map.corner(x, y, 2)) * 0.5
			var col := ground_color(g, x, y, lvl)
			if g == C.Ground.FIELD:
				col = Color(0.55, 0.58, 0.28)
			elif g == C.Ground.PAVED:
				col = ground_color(C.Ground.GRASS, x, y, lvl)   # drawn crisp by the shader
			gi.set_pixel(x, y, col)
			# Shoreline: distance to the nearest water tile (0..3).
			var shore := 0.0
			if map.is_water(x, y):
				shore = 1.0
			else:
				for d in range(1, 4):
					var hit := false
					for yy in range(y - d, y + d + 1):
						for xx in range(x - d, x + d + 1):
							if map.inb(xx, yy) and map.is_water(xx, yy):
								hit = true
								break
						if hit:
							break
					if hit:
						shore = [0.0, 0.85, 0.4, 0.15][d]
						break
			var rock := 1.0 if g == C.Ground.ROCK else clampf((lvl - 9.0) / 6.0, 0.0, 0.6)
			mi.set_pixel(x, y, Color(1.0 if g == C.Ground.FIELD else (0.5 if g == C.Ground.PAVED else 0.0), shore, rock, 1.0 if g == C.Ground.FOREST else 0.0))

static func build_water(map: MapData) -> ArrayMesh:
	var mb := MB.new()
	var col := Color(0.2, 0.4, 0.45)
	for y in map.h:
		for x in map.w:
			if map.is_water(x, y):
				mb.quad(Vector3(x, WATER_Y, y), Vector3(x + 1, WATER_Y, y), Vector3(x + 1, WATER_Y, y + 1), Vector3(x, WATER_Y, y + 1), col, 0.0, Vector3.UP)
	# Map-edge water walls
	for y in map.h:
		for x in map.w:
			if not map.is_water(x, y):
				continue
			for e in 4:
				var nx: int = x + C.DX[e]
				var ny: int = y + C.DY[e]
				if map.inb(nx, ny):
					continue
				var a := Vector3(x + CORNER_OFF[SKIRT_PAIRS[e][0][0]].x, WATER_Y, y + CORNER_OFF[SKIRT_PAIRS[e][0][0]].y)
				var b := Vector3(x + CORNER_OFF[SKIRT_PAIRS[e][1][0]].x, WATER_Y, y + CORNER_OFF[SKIRT_PAIRS[e][1][0]].y)
				var by := BASE_LEVEL * C.H_STEP
				mb.quad(a, b, Vector3(b.x, by, b.z), Vector3(a.x, by, a.z), col, 0.0, Vector3(C.DX[e], 0, C.DY[e]))
	return mb.commit()
