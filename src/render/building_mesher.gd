class_name BuildingMesher
## Town buildings (merged per chunk) and scenery tree meshes.

const WALLS := [Color(0.92, 0.88, 0.78), Color(0.78, 0.45, 0.35), Color(0.95, 0.93, 0.90), Color(0.84, 0.75, 0.58),
	Color(0.66, 0.70, 0.74), Color(0.86, 0.80, 0.66), Color(0.70, 0.40, 0.30), Color(0.93, 0.85, 0.70)]
const ROOFS := [Color(0.62, 0.30, 0.22), Color(0.32, 0.34, 0.38), Color(0.45, 0.30, 0.25), Color(0.55, 0.35, 0.28)]
const GLASS := Color(0.22, 0.27, 0.34)

static func _windows(mb: MB, xf: Transform3D, hx: float, hz: float, y0: float, floors: int, fh: float, per_side: int, skip_door: bool) -> void:
	var ww := 0.07
	var wh := fh * 0.42
	var outs := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	var us := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, 0, 1)]
	for f in floors:
		var cy := y0 + fh * (f + 0.55)
		for side in 4:
			var along := hx if side < 2 else hz
			var depth := hz if side < 2 else hx
			var n := maxi(1, int(per_side * along / 0.3))
			var out: Vector3 = outs[side]
			var u: Vector3 = us[side]
			for k in n:
				var t := (k + 0.5) / n * 2.0 - 1.0
				if skip_door and f == 0 and side == 0 and absf(t) < 0.3:
					continue
				var c := out * (depth + 0.004) + u * (t * along * 0.8) + Vector3(0, cy, 0)
				var du := u * ww * 0.5
				var dv := Vector3(0, wh * 0.5, 0)
				mb.quad(xf * (c - du - dv), xf * (c - du + dv), xf * (c + du + dv), xf * (c + du - dv), GLASS, 1.0, xf.basis * out)

static func add_building(mb: MB, map: MapData, b: Dictionary) -> void:
	var t: int = b.tile
	var x := t % map.w
	var y := t / map.w
	var base_y := map.corner(x, y, 0) * C.H_STEP
	# Face the nearest road.
	var face := int(b.rot)
	for e in 4:
		var nx: int = x + C.DX[e]
		var ny: int = y + C.DY[e]
		if map.inb(nx, ny) and map.road[map.idx(nx, ny)] != 0:
			face = e
			break
	# Local +z faces the road.
	var yaw: float = [PI, PI * 0.5, 0.0, -PI * 0.5][face]
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(x + 0.5, base_y, y + 0.5))
	var var_i: int = b.variant
	var wall: Color = WALLS[var_i % WALLS.size()]
	var roof: Color = ROOFS[(var_i / 2) % ROOFS.size()]
	var floors: int = b.floors
	match int(b.style):
		0:
			mb.box(xf.translated_local(Vector3(0, 0, -0.04)), Vector3(0.48, 0.2, 0.4), wall)
			mb.gable(xf.translated_local(Vector3(0, 0, -0.04)), 0.56, 0.48, 0.2, 0.17, roof, wall)
			mb.box(xf.translated_local(Vector3(0.14, 0.24, -0.1)), Vector3(0.06, 0.16, 0.06), Color(0.5, 0.35, 0.3))
			mb.box(xf.translated_local(Vector3(0, 0, 0.165)), Vector3(0.08, 0.13, 0.01), Color(0.35, 0.22, 0.15))
			_windows(mb, xf.translated_local(Vector3(0, 0, -0.04)), 0.24, 0.2, 0.0, 1, 0.2, 2, true)
			_garden(mb, xf, var_i)
		1:
			mb.box(xf.translated_local(Vector3(0, 0, -0.03)), Vector3(0.56, 0.4, 0.46), wall)
			if var_i % 3 == 0:
				mb.pyramid(xf.translated_local(Vector3(0, 0, -0.03)), 0.62, 0.52, 0.4, 0.2, roof)
			else:
				mb.gable(xf.translated_local(Vector3(0, 0, -0.03)), 0.64, 0.54, 0.4, 0.2, roof, wall)
			mb.box(xf.translated_local(Vector3(0, 0, 0.2)), Vector3(0.09, 0.14, 0.01), Color(0.3, 0.2, 0.14))
			_windows(mb, xf.translated_local(Vector3(0, 0, -0.03)), 0.28, 0.23, 0.0, 2, 0.2, 2, true)
			_garden(mb, xf, var_i)
		2:
			var h := floors * 0.2
			mb.box(xf, Vector3(0.74, h, 0.62), wall, 0.0, false, wall.darkened(0.25))
			mb.box(xf.translated_local(Vector3(0, h, 0)), Vector3(0.78, 0.04, 0.66), wall.darkened(0.15))
			# Shop front and awning
			var awn: Color = [Color(0.75, 0.2, 0.2), Color(0.2, 0.45, 0.7), Color(0.25, 0.55, 0.3), Color(0.85, 0.65, 0.2)][var_i % 4]
			mb.box(xf.translated_local(Vector3(0, 0.02, 0.312)), Vector3(0.6, 0.12, 0.01), Color(0.95, 0.85, 0.55), 1.0)
			var aw := xf.translated_local(Vector3(0, 0.16, 0.36))
			mb.quad(aw * Vector3(-0.32, 0, -0.05), aw * Vector3(0.32, 0, -0.05), aw * Vector3(0.32, -0.05, 0.07), aw * Vector3(-0.32, -0.05, 0.07), awn, 0.0, Vector3.UP)
			if floors > 1:
				_windows(mb, xf.translated_local(Vector3(0, 0.2, 0)), 0.37, 0.31, 0.0, floors - 1, 0.2, 3, false)
		3:
			var h3 := floors * 0.19
			mb.box(xf, Vector3(0.76, h3, 0.66), wall, 0.0, false, Color(0.45, 0.45, 0.46))
			mb.box(xf.translated_local(Vector3(0.15, h3, -0.1)), Vector3(0.22, 0.08, 0.2), Color(0.6, 0.6, 0.6))
			mb.box(xf.translated_local(Vector3(0, 0, 0.335)), Vector3(0.14, 0.15, 0.01), Color(0.3, 0.28, 0.25))
			_windows(mb, xf, 0.38, 0.33, 0.0, floors, 0.19, 3, true)
		_:
			var h4 := floors * 0.2
			var glass_wall := Color(0.50, 0.58, 0.66) if var_i % 2 == 0 else Color(0.70, 0.66, 0.60)
			mb.box(xf, Vector3(0.66, 0.12, 0.66), Color(0.55, 0.55, 0.55))
			mb.box(xf.translated_local(Vector3(0, 0.12, 0)), Vector3(0.6, h4, 0.6), glass_wall, 0.0, false, Color(0.4, 0.42, 0.45))
			_windows(mb, xf.translated_local(Vector3(0, 0.12, 0)), 0.3, 0.3, 0.0, floors, 0.2, 4, false)
			mb.cyl(xf.translated_local(Vector3(0.12, 0.12 + h4, 0.12)), 0.012, 0.3, 4, Color(0.6, 0.6, 0.6))
			mb.box(xf.translated_local(Vector3(0.12, 0.40 + h4, 0.12)), Vector3(0.03, 0.03, 0.03), Color(1, 0.2, 0.1), 2.0)

static func _garden(mb: MB, xf: Transform3D, v: int) -> void:
	var hedge := Color(0.22, 0.42, 0.18)
	mb.box(xf.translated_local(Vector3(-0.44, 0, 0.0)), Vector3(0.04, 0.06, 0.8), hedge)
	if v % 2 == 0:
		mb.box(xf.translated_local(Vector3(0.44, 0, 0.0)), Vector3(0.04, 0.06, 0.8), hedge)
	if v % 3 == 1:
		mb.lathe(xf.translated_local(Vector3(0.3, 0, 0.3)), [[0.0, 0.04], [0.09, 0.08], [0.1, 0.14], [0.06, 0.2], [0.0, 0.22]], 6, Color(0.3, 0.5, 0.22), 6.0)

static func build_chunk(map: MapData, buildings: Dictionary, cx: int, cy: int) -> ArrayMesh:
	var mb := MB.new()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			if map.occ_kind(i) == C.Occ.HOUSE:
				add_building(mb, map, buildings[map.occ_id(i)])
	return mb.commit()

# --- Trees -------------------------------------------------------------------
static func tree_mesh(kind: int) -> ArrayMesh:
	var mb := MB.new()
	var xf := Transform3D.IDENTITY
	match kind:
		0:  # conifer
			mb.cyl(xf, 0.025, 0.12, 5, Color(0.36, 0.25, 0.16))
			mb.lathe(xf.translated(Vector3(0, 0.08, 0)), [[0.17, 0.0], [0.0, 0.2]], 7, Color(0.13, 0.30, 0.15), 6.0)
			mb.lathe(xf.translated(Vector3(0, 0.19, 0)), [[0.13, 0.0], [0.0, 0.18]], 7, Color(0.15, 0.33, 0.16), 6.0)
			mb.lathe(xf.translated(Vector3(0, 0.29, 0)), [[0.09, 0.0], [0.0, 0.16]], 7, Color(0.17, 0.36, 0.17), 6.0)
		1:  # broadleaf
			mb.cyl(xf, 0.028, 0.16, 5, Color(0.38, 0.27, 0.17))
			mb.lathe(xf, [[0.0, 0.12], [0.15, 0.17], [0.2, 0.27], [0.17, 0.37], [0.08, 0.44], [0.0, 0.46]], 7, Color(0.27, 0.47, 0.19), 6.0)
		_:  # darker broadleaf
			mb.cyl(xf, 0.025, 0.14, 5, Color(0.35, 0.25, 0.16))
			mb.lathe(xf, [[0.0, 0.1], [0.13, 0.15], [0.17, 0.24], [0.14, 0.33], [0.0, 0.38]], 6, Color(0.22, 0.40, 0.17), 6.0)
	return mb.commit()

## Returns 3 arrays of Transform3D (one per tree kind) for the chunk.
static func tree_transforms(map: MapData, cx: int, cy: int) -> Array:
	var out := [[], [], []]
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			var n: int = map.trees[i]
			if n == 0 or map.occ[i] != 0 or map.rail[i] != 0 or map.road[i] != 0 or map.is_water(x, y):
				continue
			var hilly := map.tile_max(x, y) >= 4 or map.ground[i] == C.Ground.FOREST
			for k in n:
				var hsh := ((x * 92837111) ^ (y * 689287499) ^ (k * 283923481)) & 0x7FFFFFFF
				var fx := 0.15 + float(hsh % 1000) / 1000.0 * 0.7
				var fz := 0.15 + float((hsh / 1000) % 1000) / 1000.0 * 0.7
				var r := float((hsh / 1000000) % 628) / 100.0
				var s := 0.8 + float((hsh / 7) % 100) / 100.0 * 0.55
				var kind := 0
				var pick := (hsh / 13) % 100
				if hilly:
					kind = 0 if pick < 65 else 2
				else:
					kind = 1 if pick < 55 else (2 if pick < 80 else 0)
				var py := map.surface_y(x, y, fx, fz)
				out[kind].append(Transform3D(Basis(Vector3.UP, r).scaled(Vector3(s, s, s)), Vector3(x + fx, py, y + fz)))
	return out
