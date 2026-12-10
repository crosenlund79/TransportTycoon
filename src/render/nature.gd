class_name Nature
## Vegetation and landscape dressing: six tree species (instanced per chunk
## with a per-tree tint), hedgerows along field edges, and near-camera ground
## detail (grass tufts, flowers, rocks, reeds, ferns, hay bales).

enum Sp { SPRUCE, OAK, BIRCH, POPLAR, PINE, BUSH }
const KINDS := 6

static func _h(x: int, y: int, k: int) -> int:
	return ((x * 92837111) ^ (y * 689287499) ^ (k * 283923481)) & 0x7FFFFFFF

static func _hf(x: int, y: int, k: int) -> float:
	return float(_h(x, y, k) % 10007) / 10007.0

# --- Tree meshes --------------------------------------------------------------

static func tree_mesh(kind: int) -> ArrayMesh:
	var mb := MB.new()
	var bark := Color(0.34, 0.25, 0.17)
	match kind:
		Sp.SPRUCE:
			mb.cyl(Transform3D(Basis(), Vector3.ZERO), 0.022, 0.1, 5, bark)
			var tiers := [[0.06, 0.19, 0.17], [0.16, 0.155, 0.15], [0.25, 0.12, 0.14], [0.33, 0.08, 0.13]]
			for i in tiers.size():
				var tr: Array = tiers[i]
				var c := Color(0.14, 0.28, 0.15).lightened(0.04 * i)
				_cone(mb, Vector3(0, tr[0], 0), tr[1], tr[2], 8, c, i)
		Sp.OAK:
			mb.cyl(Transform3D(Basis(), Vector3.ZERO), 0.03, 0.2, 6, bark, 0.0, 0.022)
			mb.box(Transform3D(Basis(Vector3(0, 0, 1), 0.7), Vector3(0.0, 0.14, 0)), Vector3(0.018, 0.1, 0.018), bark)
			var leaf := Color(0.25, 0.42, 0.16)
			mb.blob(Transform3D(Basis(), Vector3(0, 0.31, 0)), Vector3(0.19, 0.14, 0.19), leaf, 6.0, 1)
			mb.blob(Transform3D(Basis(), Vector3(0.1, 0.25, 0.04)), Vector3(0.12, 0.1, 0.12), leaf.darkened(0.05), 6.0, 2)
			mb.blob(Transform3D(Basis(), Vector3(-0.08, 0.27, -0.07)), Vector3(0.12, 0.1, 0.12), leaf.lightened(0.04), 6.0, 3)
			mb.blob(Transform3D(Basis(), Vector3(-0.02, 0.4, 0.05)), Vector3(0.11, 0.08, 0.11), leaf.lightened(0.08), 6.0, 4)
		Sp.BIRCH:
			mb.cyl(Transform3D(Basis(), Vector3.ZERO), 0.016, 0.34, 5, Color(0.86, 0.85, 0.80), 0.0, 0.01)
			for k in 3:
				mb.box(Transform3D(Basis(), Vector3(0, 0.06 + k * 0.08, 0)), Vector3(0.034, 0.012, 0.034), Color(0.2, 0.2, 0.2))
			var lb := Color(0.42, 0.55, 0.22)
			mb.blob(Transform3D(Basis(), Vector3(0, 0.34, 0)), Vector3(0.1, 0.16, 0.1), lb, 6.0, 5)
			mb.blob(Transform3D(Basis(), Vector3(0.06, 0.26, 0.03)), Vector3(0.08, 0.1, 0.08), lb.darkened(0.06), 6.0, 6)
			mb.blob(Transform3D(Basis(), Vector3(-0.05, 0.28, -0.04)), Vector3(0.07, 0.1, 0.07), lb.lightened(0.05), 6.0, 7)
		Sp.POPLAR:
			mb.cyl(Transform3D(Basis(), Vector3.ZERO), 0.02, 0.12, 5, bark)
			var lp := Color(0.28, 0.44, 0.18)
			mb.blob(Transform3D(Basis(), Vector3(0, 0.34, 0)), Vector3(0.085, 0.27, 0.085), lp, 6.0, 8, 0.5, 0.18)
			mb.blob(Transform3D(Basis(), Vector3(0.02, 0.5, 0.01)), Vector3(0.06, 0.13, 0.06), lp.lightened(0.06), 6.0, 9)
		Sp.PINE:
			mb.cyl(Transform3D(Basis(), Vector3.ZERO), 0.02, 0.38, 5, Color(0.52, 0.32, 0.2), 0.0, 0.014)
			var lpn := Color(0.17, 0.31, 0.17)
			mb.blob(Transform3D(Basis(), Vector3(0, 0.4, 0)), Vector3(0.16, 0.08, 0.16), lpn, 6.0, 10)
			mb.blob(Transform3D(Basis(), Vector3(0.05, 0.33, 0.03)), Vector3(0.11, 0.06, 0.11), lpn.darkened(0.06), 6.0, 11)
			mb.blob(Transform3D(Basis(), Vector3(-0.03, 0.47, -0.02)), Vector3(0.09, 0.05, 0.09), lpn.lightened(0.06), 6.0, 12)
		_:
			var lbs := Color(0.27, 0.42, 0.17)
			mb.blob(Transform3D(Basis(), Vector3(0, 0.05, 0)), Vector3(0.1, 0.07, 0.1), lbs, 6.0, 13)
			mb.blob(Transform3D(Basis(), Vector3(0.07, 0.04, 0.03)), Vector3(0.07, 0.05, 0.07), lbs.darkened(0.08), 6.0, 14)
			mb.blob(Transform3D(Basis(), Vector3(-0.05, 0.045, -0.05)), Vector3(0.07, 0.05, 0.07), lbs.lightened(0.05), 6.0, 15)
	return mb.commit()

## Drooping cone tier for conifers, shaded darker underneath.
static func _cone(mb: MB, base: Vector3, h: float, r: float, sides: int, col: Color, seed_v: int) -> void:
	var top := base + Vector3(0, h, 0)
	var under := col.darkened(0.35)
	for i in sides:
		var a0 := TAU * (i + seed_v * 0.3) / sides
		var a1 := TAU * (i + 1 + seed_v * 0.3) / sides
		var j0 := 1.0 + 0.12 * sin(a0 * 3.0 + seed_v)
		var j1 := 1.0 + 0.12 * sin(a1 * 3.0 + seed_v)
		var p0 := base + Vector3(cos(a0) * r * j0, -0.02, sin(a0) * r * j0)
		var p1 := base + Vector3(cos(a1) * r * j1, -0.02, sin(a1) * r * j1)
		var shade := 0.88 + 0.12 * cos((a0 + a1) * 0.5 - 0.8)
		mb.tri(p0, top, p1, Color(col.r * shade, col.g * shade, col.b * shade), 6.0, (p0 + p1) * 0.5 - base + Vector3(0, 0.05, 0))
		mb.tri(p0, p1, base + Vector3(0, 0.03, 0), under, 6.0, Vector3.DOWN)

# --- Placement ----------------------------------------------------------------

static func _free(map: MapData, x: int, y: int) -> bool:
	var i := map.idx(x, y)
	return map.occ[i] == 0 and map.rail[i] == 0 and map.road[i] == 0 and not map.is_water(x, y) and not map.bridge_over.has(i)

## Per kind: [transforms (Array), tints (PackedColorArray)].
static func tree_instances(map: MapData, cx: int, cy: int) -> Array:
	var out: Array = []
	for k in KINDS:
		out.append([[], PackedColorArray()])
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			var n: int = map.trees[i]
			if n == 0 or not _free(map, x, y):
				continue
			var hilly := map.tile_max(x, y) >= 5
			var forest := map.ground[i] == C.Ground.FOREST
			for k in n:
				var hsh := _h(x, y, k)
				var fx := 0.12 + float(hsh % 1000) / 1000.0 * 0.76
				var fz := 0.12 + float((hsh / 1000) % 1000) / 1000.0 * 0.76
				var r := float((hsh / 1000000) % 628) / 100.0
				var s := 0.8 + float((hsh / 7) % 100) / 100.0 * 0.6
				var pick := (hsh / 13) % 100
				var kind: int
				if hilly:
					kind = Sp.SPRUCE if pick < 45 else (Sp.PINE if pick < 75 else (Sp.BIRCH if pick < 88 else Sp.BUSH))
				elif forest:
					kind = Sp.OAK if pick < 40 else (Sp.SPRUCE if pick < 62 else (Sp.BIRCH if pick < 78 else (Sp.PINE if pick < 90 else Sp.BUSH)))
				else:
					kind = Sp.OAK if pick < 42 else (Sp.BUSH if pick < 62 else (Sp.BIRCH if pick < 76 else (Sp.POPLAR if pick < 88 else Sp.SPRUCE)))
				if kind == Sp.BUSH:
					s *= 1.3
				var py := map.surface_y(x, y, fx, fz)
				var sx := s * (0.92 + 0.16 * _hf(x, y, k + 9))
				out[kind][0].append(Transform3D(Basis(Vector3.UP, r).scaled(Vector3(sx, s, sx)), Vector3(x + fx, py - 0.01, y + fz)))
				# Tint: brightness and hue variation, a few early-autumn crowns.
				var v := 0.9 + 0.18 * _hf(x, y, k + 3)
				var tint := Color(v, v, v)
				var au := _hf(x, y, k + 5)
				if kind != Sp.SPRUCE and kind != Sp.PINE and au < 0.07:
					tint = Color(1.22, 1.0, 0.7) * v
				elif au < 0.35:
					tint = Color(v * 1.04, v, v * 0.92)
				elif au > 0.8:
					tint = Color(v * 0.95, v, v * 0.98)
				out[kind][1].append(tint)
	return out

# --- Hedgerows ------------------------------------------------------------------

static func hedges_chunk(map: MapData, cx: int, cy: int) -> ArrayMesh:
	var mb := MB.new()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	var hedge := Color(0.22, 0.36, 0.15)
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			if map.ground[i] == C.Ground.ROCK and _free(map, x, y):
				# Boulder outcrop, seen from any distance
				for k in 2 + _h(x, y, 300) % 3:
					var bp := _spot(map, x, y, k + 301)
					var sc := 0.7 + _hf(x, y, k + 302) * 1.1
					var col := Color(0.50, 0.48, 0.44).lerp(Color(0.60, 0.57, 0.50), _hf(x, y, k + 303))
					mb.blob(Transform3D(Basis(Vector3.UP, _hf(x, y, k + 304) * TAU), bp + Vector3(0, 0.02 * sc, 0)), Vector3(0.12, 0.07, 0.1) * sc, col, 0.0, x * 17 + y * 3 + k, 0.5, 0.4)
				continue
			if map.ground[i] != C.Ground.FIELD or not _free(map, x, y):
				continue
			for e in 4:
				var nx: int = x + C.DX[e]
				var ny: int = y + C.DY[e]
				if map.inb(nx, ny):
					var j := map.idx(nx, ny)
					if map.ground[j] == C.Ground.FIELD and _free(map, nx, ny):
						continue
					# Only one side of a shared edge builds the hedge, roads get none.
					if map.road[j] != 0 or map.rail[j] != 0 or map.is_water(nx, ny):
						continue
				var along := Vector3(1, 0, 0) if (e == 0 or e == 2) else Vector3(0, 0, 1)
				var ctr := Vector3(x + 0.5 + C.DX[e] * 0.46, 0, y + 0.5 + C.DY[e] * 0.46)
				if _hf(x, y, e + 40) < 0.18:
					continue  # gap
				for k in 3:
					var p := ctr + along * (-0.33 + 0.33 * k + (_hf(x, y, e * 3 + k) - 0.5) * 0.08)
					p.y = map.height_at(clampf(p.x, 0, map.w - 0.01), clampf(p.z, 0, map.h - 0.01)) + 0.025
					var sz := Vector3(0.19, 0.055 + _hf(x, y, k + e) * 0.03, 0.05)
					var basis := Basis() if along.x > 0.5 else Basis(Vector3.UP, PI * 0.5)
					mb.blob(Transform3D(basis, p), sz, hedge.lightened(_hf(x, y, k * 7 + e) * 0.12), 6.0, x * 31 + y * 17 + k)
				# Occasional hedgerow tree
				if _hf(x, y, e + 77) < 0.12:
					var tp := ctr + along * 0.2
					tp.y = map.height_at(clampf(tp.x, 0, map.w - 0.01), clampf(tp.z, 0, map.h - 0.01))
					mb.cyl(Transform3D(Basis(), tp), 0.022, 0.16, 5, Color(0.34, 0.25, 0.17))
					mb.blob(Transform3D(Basis(), tp + Vector3(0, 0.25, 0)), Vector3(0.14, 0.12, 0.14), Color(0.24, 0.40, 0.16), 6.0, x + y * 3)
	return mb.commit()

# --- Near-camera ground detail ----------------------------------------------------

static func dressing_chunk(map: MapData, cx: int, cy: int) -> ArrayMesh:
	var mb := MB.new()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	var flowers := [Color(0.95, 0.95, 0.9), Color(0.98, 0.85, 0.2), Color(0.7, 0.45, 0.85), Color(0.9, 0.3, 0.25), Color(0.4, 0.55, 0.95)]
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			if not _free(map, x, y):
				continue
			var i := map.idx(x, y)
			var g: int = map.ground[i]
			var near_water := false
			for e in 4:
				if map.inb(x + C.DX[e], y + C.DY[e]) and map.is_water(x + C.DX[e], y + C.DY[e]):
					near_water = true
			if near_water:
				for k in 5:
					var p := _spot(map, x, y, k + 100)
					_reeds(mb, p, _hf(x, y, k + 3))
			match g:
				C.Ground.GRASS, C.Ground.MEADOW:
					var nt := 4 if g == C.Ground.MEADOW else 3
					for k in nt:
						_tuft(mb, _spot(map, x, y, k), _hf(x, y, k + 20), g == C.Ground.MEADOW)
					if g == C.Ground.MEADOW or _hf(x, y, 50) < 0.25:
						for k in 3:
							var fc: Color = flowers[_h(x, y, k + 60) % flowers.size()]
							_flowers(mb, _spot(map, x, y, k + 30), fc)
					if _hf(x, y, 51) < 0.08 or map.tile_max(x, y) >= 6 and _hf(x, y, 52) < 0.3:
						var rp := _spot(map, x, y, 70)
						mb.blob(Transform3D(Basis(Vector3.UP, _hf(x, y, 71) * 6.0), rp + Vector3(0, 0.01, 0)), Vector3(0.05, 0.03, 0.04) * (0.7 + _hf(x, y, 72)), Color(0.52, 0.5, 0.46), 0.0, x * 5 + y)
				C.Ground.ROCK, C.Ground.SAND:
					for k in 3:
						var rp2 := _spot(map, x, y, k + 80)
						var sc := 0.5 + _hf(x, y, k + 81) * 1.2
						var rc := Color(0.5, 0.48, 0.44) if g == C.Ground.ROCK else Color(0.62, 0.58, 0.48)
						mb.blob(Transform3D(Basis(Vector3.UP, _hf(x, y, k) * 6.0), rp2), Vector3(0.07, 0.045, 0.06) * sc, rc, 0.0, x * 13 + y * 7 + k)
					_tuft(mb, _spot(map, x, y, 90), 0.3, false)
				C.Ground.FOREST:
					for k in 3:
						_fern(mb, _spot(map, x, y, k + 110), _hf(x, y, k + 111))
					if _hf(x, y, 120) < 0.15:
						var lp := _spot(map, x, y, 121)
						var yaw := _hf(x, y, 122) * TAU
						mb.hcyl(Transform3D(Basis(Vector3.UP, yaw), lp + Vector3(0, 0.025, 0)), 0.025, 0.3, 6, Color(0.36, 0.27, 0.18))
				C.Ground.FIELD:
					if _hf(x, y, 130) < 0.1:
						for k in 3:
							var bp := _spot(map, x, y, k + 131)
							mb.hcyl(Transform3D(Basis(Vector3.UP, _hf(x, y, k + 132) * TAU), bp + Vector3(0, 0.04, 0)), 0.04, 0.07, 9, Color(0.82, 0.70, 0.40))
	return mb.commit()

static func _spot(map: MapData, x: int, y: int, k: int) -> Vector3:
	var fx := 0.08 + _hf(x, y, k * 2 + 1) * 0.84
	var fz := 0.08 + _hf(x, y, k * 2 + 2) * 0.84
	return Vector3(x + fx, map.surface_y(x, y, fx, fz), y + fz)

static func _tuft(mb: MB, p: Vector3, r: float, lush: bool) -> void:
	var base := Color(0.30, 0.47, 0.18) if lush else Color(0.36, 0.48, 0.20)
	base = base.lerp(Color(0.55, 0.55, 0.28), r * 0.5)
	var h := 0.04 + r * 0.04
	for k in 4:
		var a := TAU * (k / 4.0 + r)
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x) * 0.012
		var tip := p + d * 0.03 + Vector3(0, h * (0.8 + 0.4 * ((k + 1) % 2)), 0)
		mb.tri(p - side, tip, p + side, base.lightened(0.08 * k), 6.0, Vector3(-d.z, 0.2, d.x))
		mb.tri(p + side, tip, p - side, base.darkened(0.08), 6.0, Vector3(d.z, 0.2, -d.x))

static func _flowers(mb: MB, p: Vector3, col: Color) -> void:
	for k in 4:
		var a := TAU * k / 4.0 + p.x * 3.0
		var q := p + Vector3(cos(a) * 0.035, 0.035 + 0.01 * (k % 2), sin(a) * 0.035)
		mb.tri(q + Vector3(-0.012, 0, 0), q + Vector3(0.012, 0, -0.006), q + Vector3(0, 0, 0.013), col, 6.0, Vector3.UP)
		mb.tri(q - Vector3(0, 0.035, 0), q + Vector3(0.003, 0, 0), q + Vector3(-0.003, 0, 0), Color(0.3, 0.45, 0.2), 6.0, Vector3(0, 0, 1))

static func _reeds(mb: MB, p: Vector3, r: float) -> void:
	var col := Color(0.45, 0.50, 0.25).lerp(Color(0.62, 0.58, 0.35), r)
	for k in 5:
		var a := TAU * k / 5.0 + r * 4.0
		var off := Vector3(cos(a), 0, sin(a)) * 0.03
		var h := 0.09 + 0.05 * ((k + int(r * 10.0)) % 3)
		var q := p + off
		mb.tri(q + Vector3(-0.007, 0, 0), q + Vector3(0, h, 0) + off * 0.5, q + Vector3(0.007, 0, 0), col, 6.0, Vector3(0, 0, 1))
		mb.tri(q + Vector3(0.007, 0, 0), q + Vector3(0, h, 0) + off * 0.5, q + Vector3(-0.007, 0, 0), col.darkened(0.1), 6.0, Vector3(0, 0, -1))
		if k % 2 == 0:
			mb.box(Transform3D(Basis(), q + Vector3(0, h * 0.8, 0) + off * 0.4), Vector3(0.012, 0.03, 0.012), Color(0.36, 0.24, 0.14))

static func _fern(mb: MB, p: Vector3, r: float) -> void:
	var col := Color(0.24, 0.40, 0.16).lerp(Color(0.34, 0.46, 0.18), r)
	for k in 5:
		var a := TAU * (k / 5.0 + r)
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x) * 0.02
		var tip := p + d * 0.09 + Vector3(0, 0.03, 0)
		var midp := p + d * 0.045 + Vector3(0, 0.045, 0)
		mb.tri(p, midp + side, tip, col, 6.0, Vector3.UP)
		mb.tri(p, tip, midp - side, col.darkened(0.08), 6.0, Vector3.UP)
