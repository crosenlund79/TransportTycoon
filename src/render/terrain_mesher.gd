class_name TerrainMesher
## Builds faceted terrain chunks with foundation skirts, plus the water mesh.

const SKIRT_PAIRS := [[[0, 3], [1, 2]], [[1, 0], [2, 3]], [[2, 1], [3, 0]], [[3, 2], [0, 1]]]
const CORNER_OFF := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
const BASE_LEVEL := -4
const WATER_Y := -0.13

static func ground_color(g: int, x: int, y: int, lvl: float) -> Color:
	var hsh := float(((x * 73856093) ^ (y * 19349663)) & 1023) / 1023.0
	var col: Color
	match g:
		C.Ground.GRASS: col = Color(0.40, 0.56, 0.25)
		C.Ground.MEADOW: col = Color(0.52, 0.60, 0.28)
		C.Ground.FIELD:
			var crops := [Color(0.74, 0.64, 0.30), Color(0.55, 0.60, 0.24), Color(0.60, 0.46, 0.28), Color(0.78, 0.72, 0.42)]
			col = crops[((x / 3) * 7 + (y / 2) * 13) & 3]
		C.Ground.SAND: col = Color(0.74, 0.68, 0.48)
		C.Ground.ROCK: col = Color(0.50, 0.48, 0.44)
		C.Ground.FOREST: col = Color(0.26, 0.40, 0.18)
		C.Ground.PAVED: col = Color(0.60, 0.58, 0.54)
		C.Ground.WATER: col = Color(0.36, 0.34, 0.26)
		_: col = Color(0.4, 0.55, 0.25)
	var v := 0.94 + hsh * 0.12
	col = Color(col.r * v, col.g * v, col.b * v)
	if g == C.Ground.GRASS or g == C.Ground.MEADOW or g == C.Ground.FOREST:
		# Higher ground is drier and lighter.
		col = col.lerp(Color(0.62, 0.62, 0.40), clampf(lvl / 14.0, 0.0, 0.35))
	return col

static func build_chunk(map: MapData, cx: int, cy: int) -> ArrayMesh:
	var mb := MB.new()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	var hs := C.H_STEP
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			var hh := [map.corner(x, y, 0), map.corner(x, y, 1), map.corner(x, y, 2), map.corner(x, y, 3)]
			var p := []
			for k in 4:
				p.append(Vector3(x + CORNER_OFF[k].x, hh[k] * hs, y + CORNER_OFF[k].y))
			var g: int = map.ground[i]
			var col := ground_color(g, x, y, (hh[0] + hh[2]) * 0.5)
			if map.road[i] != 0 and g != C.Ground.PAVED:
				col = col.lerp(Color(0.48, 0.44, 0.36), 0.25)
			if hh[1] == hh[3] and hh[0] != hh[2]:
				mb.tri(p[0], p[1], p[3], col, 0.0, Vector3.UP)
				mb.tri(p[1], p[2], p[3], col.darkened(0.02), 0.0, Vector3.UP)
			else:
				mb.tri(p[0], p[1], p[2], col, 0.0, Vector3.UP)
				mb.tri(p[0], p[2], p[3], col.darkened(0.02), 0.0, Vector3.UP)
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
				var scol := Color(0.42, 0.34, 0.26) if g != C.Ground.ROCK else Color(0.45, 0.44, 0.42)
				if not inside:
					scol = Color(0.36, 0.29, 0.22)
				if g == C.Ground.WATER or (inside and map.is_water(nx, ny)):
					scol = Color(0.55, 0.50, 0.38)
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
