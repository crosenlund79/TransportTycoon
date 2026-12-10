class_name BuildingMesher
## Town buildings, merged per chunk. Five architectural types keyed on the
## simulation's building style, each with variants:
##   0 cottage (stone, whitewash, half-timber or thatch), 1 family house (brick
##   or render, bay window, porch, garden, driveway), 2 shop row (shopfront,
##   fascia sign, striped awning, flats above), 3 apartment block (balconies,
##   stair tower, roof plant), 4 office (stone base, ribbon windows, setback
##   tower, antenna). Also street furniture on free paved town tiles.
## Local space: origin at the tile centre on the ground, +z faces the road.

const RENDER := [Color(0.93, 0.90, 0.82), Color(0.90, 0.84, 0.70), Color(0.86, 0.88, 0.86), Color(0.94, 0.86, 0.74),
	Color(0.80, 0.84, 0.80), Color(0.95, 0.93, 0.88), Color(0.88, 0.78, 0.66)]
const BRICK := [Color(0.62, 0.32, 0.24), Color(0.70, 0.42, 0.30), Color(0.55, 0.30, 0.25), Color(0.74, 0.55, 0.40), Color(0.60, 0.38, 0.30)]
const STONE := [Color(0.72, 0.68, 0.60), Color(0.62, 0.60, 0.56), Color(0.78, 0.74, 0.64)]
const ROOFS := [Color(0.55, 0.26, 0.20), Color(0.30, 0.32, 0.36), Color(0.44, 0.28, 0.22), Color(0.62, 0.34, 0.24), Color(0.36, 0.30, 0.30)]
const DOORS := [Color(0.20, 0.30, 0.45), Color(0.45, 0.14, 0.12), Color(0.18, 0.35, 0.22), Color(0.30, 0.22, 0.15), Color(0.85, 0.75, 0.30)]
const AWNINGS := [[Color(0.75, 0.18, 0.16), Color(0.95, 0.93, 0.88)], [Color(0.16, 0.38, 0.62), Color(0.95, 0.93, 0.88)],
	[Color(0.18, 0.46, 0.26), Color(0.95, 0.90, 0.75)], [Color(0.85, 0.62, 0.15), Color(0.40, 0.22, 0.12)]]
const GLASS := Color(0.20, 0.25, 0.32)
const FRAME := Color(0.92, 0.91, 0.88)
const DARK := Color(0.18, 0.18, 0.19)

const F_WIN := 1.0
const F_LAMP := 2.0
const F_SHOP := 8.0
const F_ASPHALT := 9.0
const F_GRAVEL := 10.0
const F_TILES := 11.0
const F_BRICK := 12.0
const F_METAL := 13.0
const F_PAVING := 14.0
const F_WOOD := 15.0
const F_THATCH := 16.0

static func T(xf: Transform3D, x: float, y: float, z: float) -> Transform3D:
	return xf.translated_local(Vector3(x, y, z))

static func _hv(v: int, k: int) -> int:
	return ((v + 1) * 2654435761 + k * 40503) & 0x7FFFFFFF

# --- Facade pieces --------------------------------------------------------------

## A window on a wall: frame, glass (lit at night), sill and optional shutters.
## c = local centre on the wall surface, out = local outward normal.
static func _win(mb: MB, xf: Transform3D, c: Vector3, out: Vector3, w: float, h: float, frame := FRAME, shutters = null, flag := F_WIN) -> void:
	var u := Vector3(-out.z, 0, out.x)
	var up := Vector3.UP
	var cf := c + out * 0.003
	var fw := w * 0.5 + 0.008
	var fh := h * 0.5 + 0.008
	var n := xf.basis * out
	mb.quad(xf * (cf - u * fw - up * fh), xf * (cf - u * fw + up * fh), xf * (cf + u * fw + up * fh), xf * (cf + u * fw - up * fh), frame, 0.0, n)
	var cg := c + out * 0.005
	mb.quad(xf * (cg - u * w * 0.5 - up * h * 0.5), xf * (cg - u * w * 0.5 + up * h * 0.5), xf * (cg + u * w * 0.5 + up * h * 0.5), xf * (cg + u * w * 0.5 - up * h * 0.5), GLASS, flag, n)
	# glazing bar
	if w > 0.05:
		mb.quad(xf * (cg + out * 0.001 - up * h * 0.5 - u * 0.003), xf * (cg + out * 0.001 + up * h * 0.5 - u * 0.003), xf * (cg + out * 0.001 + up * h * 0.5 + u * 0.003), xf * (cg + out * 0.001 - up * h * 0.5 + u * 0.003), frame, 0.0, n)
	# sill
	mb.box(Transform3D(xf.basis * Basis.looking_at(-out, Vector3.UP), xf * (c + out * 0.008 - up * (fh + 0.004))), Vector3(w + 0.03, 0.008, 0.016), frame.darkened(0.08))
	if shutters != null:
		for s in [-1.0, 1.0]:
			var sc: Vector3 = c + out * 0.004 + u * s * (fw + w * 0.28)
			mb.quad(xf * (sc - u * w * 0.24 - up * fh), xf * (sc - u * w * 0.24 + up * fh), xf * (sc + u * w * 0.24 + up * fh), xf * (sc + u * w * 0.24 - up * fh), shutters, 0.0, n)

static func _door(mb: MB, xf: Transform3D, c: Vector3, out: Vector3, w: float, h: float, col: Color, canopy := true) -> void:
	var u := Vector3(-out.z, 0, out.x)
	var n := xf.basis * out
	var cf := c + out * 0.003
	mb.quad(xf * (cf - u * (w * 0.5 + 0.01)), xf * (cf - u * (w * 0.5 + 0.01) + Vector3(0, h + 0.01, 0)), xf * (cf + u * (w * 0.5 + 0.01) + Vector3(0, h + 0.01, 0)), xf * (cf + u * (w * 0.5 + 0.01)), FRAME, 0.0, n)
	var cd := c + out * 0.005
	mb.quad(xf * (cd - u * w * 0.5), xf * (cd - u * w * 0.5 + Vector3(0, h, 0)), xf * (cd + u * w * 0.5 + Vector3(0, h, 0)), xf * (cd + u * w * 0.5), col, 0.0, n)
	# fanlight
	mb.quad(xf * (cd + out * 0.001 - u * w * 0.35 + Vector3(0, h * 0.82, 0)), xf * (cd + out * 0.001 - u * w * 0.35 + Vector3(0, h * 0.95, 0)), xf * (cd + out * 0.001 + u * w * 0.35 + Vector3(0, h * 0.95, 0)), xf * (cd + out * 0.001 + u * w * 0.35 + Vector3(0, h * 0.82, 0)), GLASS, F_WIN, n)
	# step
	var bs := xf.basis * Basis.looking_at(-out, Vector3.UP)
	mb.box(Transform3D(bs, xf * (c + out * 0.025)), Vector3(w + 0.04, 0.014, 0.05), Color(0.62, 0.60, 0.56), 0.0, true)
	if canopy:
		mb.box(Transform3D(bs, xf * (c + out * 0.03 + Vector3(0, h + 0.02, 0))), Vector3(w + 0.06, 0.012, 0.06), Color(0.30, 0.30, 0.32))
		mb.box(Transform3D(bs, xf * (c + out * 0.056 + Vector3(0, h + 0.03, 0))), Vector3(w + 0.06, 0.012, 0.008), Color(1.0, 0.85, 0.55), F_LAMP)

## Rows of windows on the four walls of a box of half-size (hx, hz).
static func _facades(mb: MB, xf: Transform3D, hx: float, hz: float, y0: float, floors: int, fh: float, spacing: float, ww: float, wh: float, door_gap: bool, frame := FRAME, shutters = null, sides := true) -> void:
	var outs := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	for side in (4 if sides else 2):
		var out: Vector3 = outs[side]
		var along := hx if side < 2 else hz
		var depth := hz if side < 2 else hx
		var n := maxi(1, int(along * 2.0 / spacing))
		var u := Vector3(-out.z, 0, out.x)
		for f in floors:
			var cy := y0 + fh * (f + 0.55)
			for k in n:
				var t := (k + 0.5) / n * 2.0 - 1.0
				if door_gap and f == 0 and side == 0 and absf(t) < 1.0 / n + 0.01:
					continue
				_win(mb, xf, out * depth + u * (t * along * 0.86) + Vector3(0, cy, 0), out, ww, wh, frame, shutters)

## Wall box with a darker plinth and a cornice band at the top.
static func _walls(mb: MB, xf: Transform3D, size: Vector3, col: Color, flag := 0.0, cornice := true) -> void:
	mb.box(xf, size, col, flag)
	mb.box(xf, Vector3(size.x + 0.012, 0.03, size.z + 0.012), col.darkened(0.3), F_PAVING)
	if cornice:
		mb.box(xf.translated_local(Vector3(0, size.y - 0.018, 0)), Vector3(size.x + 0.02, 0.018, size.z + 0.02), col.lightened(0.25).lerp(FRAME, 0.4))

## Gable roof with overhang, ridge tiles and gutter line. Ridge along local x.
static func _roof(mb: MB, xf: Transform3D, w: float, d: float, y0: float, h: float, col: Color, gable_col: Color, flag := F_TILES) -> void:
	var ow := w + 0.05
	var od := d + 0.06
	var hx := ow * 0.5
	var hz := od * 0.5
	var a := xf * Vector3(-hx, y0, hz)
	var b := xf * Vector3(hx, y0, hz)
	var e := xf * Vector3(hx, y0, -hz)
	var f := xf * Vector3(-hx, y0, -hz)
	var r0 := xf * Vector3(-hx, y0 + h, 0)
	var r1 := xf * Vector3(hx, y0 + h, 0)
	var ctr := xf * Vector3(0, y0, 0)
	mb.quad(a, r0, r1, b, col, flag, ((a + b) * 0.5 + (r0 + r1) * 0.5) * 0.5 - ctr)
	mb.quad(e, r1, r0, f, col.darkened(0.1), flag, ((e + f) * 0.5 + (r0 + r1) * 0.5) * 0.5 - ctr)
	# undersides (visible from low angles)
	mb.quad(a, b, r1, r0, col.darkened(0.5), 0.0, -(((a + b) * 0.5 + (r0 + r1) * 0.5) * 0.5 - ctr) + Vector3(0, -0.5, 0))
	mb.quad(e, f, r0, r1, col.darkened(0.5), 0.0, -(((e + f) * 0.5 + (r0 + r1) * 0.5) * 0.5 - ctr) + Vector3(0, -0.5, 0))
	# gable walls (inside the overhang)
	var gx := w * 0.5
	var gz := d * 0.5
	var gh := h * (d / od)
	mb.tri(xf * Vector3(gx, y0, gz), xf * Vector3(gx, y0 + gh, 0), xf * Vector3(gx, y0, -gz), gable_col, 0.0, xf.basis * Vector3(1, 0, 0))
	mb.tri(xf * Vector3(-gx, y0, -gz), xf * Vector3(-gx, y0 + gh, 0), xf * Vector3(-gx, y0, gz), gable_col, 0.0, xf.basis * Vector3(-1, 0, 0))
	# ridge
	mb.box(Transform3D(xf.basis, xf * Vector3(0, y0 + h - 0.008, 0)), Vector3(ow + 0.01, 0.016, 0.022), col.darkened(0.25))
	# gutters
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(xf.basis, xf * Vector3(0, y0 - 0.012, s * hz)), Vector3(ow, 0.012, 0.012), DARK)

static func _hip(mb: MB, xf: Transform3D, w: float, d: float, y0: float, h: float, col: Color, flag := F_TILES) -> void:
	var hx := w * 0.5 + 0.03
	var hz := d * 0.5 + 0.03
	var ridge := maxf(0.0, hx - hz) * 0.9
	var p := [xf * Vector3(-hx, y0, -hz), xf * Vector3(hx, y0, -hz), xf * Vector3(hx, y0, hz), xf * Vector3(-hx, y0, hz)]
	var r0 := xf * Vector3(-ridge, y0 + h, 0)
	var r1 := xf * Vector3(ridge, y0 + h, 0)
	var ctr := xf * Vector3(0, y0, 0)
	mb.quad(p[3], r0, r1, p[2], col, flag, (p[3] + p[2]) * 0.5 - ctr + Vector3(0, 0.1, 0))
	mb.quad(p[1], r1, r0, p[0], col.darkened(0.1), flag, (p[1] + p[0]) * 0.5 - ctr + Vector3(0, 0.1, 0))
	mb.tri(p[2], r1, p[1], col.darkened(0.05), flag, (p[2] + p[1]) * 0.5 - ctr + Vector3(0, 0.1, 0))
	mb.tri(p[0], r0, p[3], col.darkened(0.05), flag, (p[0] + p[3]) * 0.5 - ctr + Vector3(0, 0.1, 0))
	mb.quad(p[0], p[1], p[2], p[3], col.darkened(0.5), 0.0, Vector3.DOWN)

static func _chimney(mb: MB, xf: Transform3D, x: float, z: float, y0: float, h: float, col: Color) -> void:
	mb.box(T(xf, x, y0, z), Vector3(0.05, h, 0.07), col, F_BRICK)
	mb.box(T(xf, x, y0 + h, z), Vector3(0.06, 0.012, 0.08), col.lightened(0.2))
	for k in 2:
		mb.cyl(T(xf, x, y0 + h + 0.012, z - 0.016 + k * 0.032), 0.008, 0.022, 6, Color(0.62, 0.36, 0.26))

static func _fence(mb: MB, xf: Transform3D, a: Vector3, b: Vector3, col: Color) -> void:
	var d := b - a
	var L := d.length()
	var n := maxi(2, int(L / 0.05))
	for k in n + 1:
		var p := a + d * (float(k) / n)
		mb.box(T(xf, p.x, 0, p.z), Vector3(0.008, 0.045, 0.008), col)
	var basis := xf.basis * Basis.looking_at(d.normalized(), Vector3.UP)
	for yy in [0.015, 0.035]:
		mb.box(Transform3D(basis, xf * ((a + b) * 0.5 + Vector3(0, yy, 0))), Vector3(0.006, 0.006, L), col)

static func _hedge(mb: MB, xf: Transform3D, a: Vector3, b: Vector3, seed_v: int) -> void:
	var d := b - a
	var n := maxi(1, int(d.length() / 0.18))
	for k in n:
		var p := a + d * ((k + 0.5) / n)
		var basis := xf.basis * Basis.looking_at(d.normalized(), Vector3.UP)
		mb.blob(Transform3D(basis, xf * (p + Vector3(0, 0.03, 0))), Vector3(0.035, 0.04, d.length() / n * 0.6), Color(0.22, 0.38, 0.16), 0.0, seed_v + k)

static func _car(mb: MB, xf: Transform3D, seed_v: int) -> void:
	var cols := [Color(0.55, 0.10, 0.10), Color(0.15, 0.25, 0.45), Color(0.85, 0.82, 0.72), Color(0.18, 0.32, 0.22), Color(0.12, 0.12, 0.13)]
	var c: Color = cols[seed_v % cols.size()]
	mb.box(T(xf, 0, 0.018, 0), Vector3(0.085, 0.038, 0.19), c, F_METAL)
	mb.box(T(xf, 0, 0.056, 0.01), Vector3(0.075, 0.035, 0.1), c, F_METAL)
	for s in [-1.0, 1.0]:
		mb.box(T(xf, s * 0.0385, 0.058, 0.01), Vector3(0.001, 0.024, 0.08), GLASS, F_METAL)
		for z in [-0.06, 0.06]:
			mb.hcyl(T(xf, s * 0.04, 0.016, z), 0.016, 0.014, 8, DARK)
	mb.box(T(xf, 0, 0.058, -0.0405), Vector3(0.064, 0.024, 0.001), GLASS, F_METAL)

# --- Building types --------------------------------------------------------------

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
	var yaw: float = [PI, PI * 0.5, 0.0, -PI * 0.5][face]
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(x + 0.5, base_y, y + 0.5))
	var v: int = b.variant + x * 7 + y * 13
	match int(b.style):
		0: _cottage(mb, xf, v)
		1: _house(mb, xf, v)
		2: _shop(mb, xf, v, int(b.floors))
		3: _apartments(mb, xf, v, int(b.floors))
		_: _office(mb, xf, v, int(b.floors))

static func _yard(mb: MB, xf: Transform3D, v: int, lawn := true) -> void:
	if lawn:
		mb.quad(xf * Vector3(-0.47, 0.004, -0.47), xf * Vector3(0.47, 0.004, -0.47), xf * Vector3(0.47, 0.004, 0.47), xf * Vector3(-0.47, 0.004, 0.47), Color(0.36, 0.52, 0.24).lightened((v % 5) * 0.02), 0.0, Vector3.UP)
	# path from the door to the road
	mb.quad(xf * Vector3(-0.035, 0.007, 0.15), xf * Vector3(0.035, 0.007, 0.15), xf * Vector3(0.035, 0.007, 0.5), xf * Vector3(-0.035, 0.007, 0.5), Color(0.66, 0.62, 0.55), F_PAVING, Vector3.UP)
	match _hv(v, 1) % 3:
		0:
			_fence(mb, xf, Vector3(-0.46, 0, 0.45), Vector3(-0.06, 0, 0.45), FRAME)
			_fence(mb, xf, Vector3(0.06, 0, 0.45), Vector3(0.46, 0, 0.45), FRAME)
		1:
			_hedge(mb, xf, Vector3(-0.46, 0, 0.44), Vector3(-0.07, 0, 0.44), v)
			_hedge(mb, xf, Vector3(0.07, 0, 0.44), Vector3(0.46, 0, 0.44), v + 9)
		_:
			mb.box(T(xf, -0.26, 0, 0.45), Vector3(0.4, 0.03, 0.025), Color(0.62, 0.58, 0.52), F_BRICK)
			mb.box(T(xf, 0.26, 0, 0.45), Vector3(0.4, 0.03, 0.025), Color(0.62, 0.58, 0.52), F_BRICK)
	# side hedges
	_hedge(mb, xf, Vector3(-0.47, 0, -0.45), Vector3(-0.47, 0, 0.4), v + 3)
	# garden tree or flower beds
	if _hv(v, 2) % 3 == 0:
		mb.cyl(T(xf, 0.33, 0, -0.33), 0.014, 0.12, 5, Color(0.34, 0.25, 0.17))
		mb.blob(T(xf, 0.33, 0.17, -0.33), Vector3(0.09, 0.08, 0.09), Color(0.30, 0.46, 0.18), 6.0, v)
	else:
		var fc: Color = [Color(0.9, 0.3, 0.3), Color(0.95, 0.8, 0.3), Color(0.75, 0.5, 0.85)][v % 3]
		for k in 3:
			mb.blob(T(xf, -0.3 + k * 0.08, 0.012, 0.36), Vector3(0.03, 0.018, 0.03), fc.lerp(Color(0.3, 0.5, 0.2), 0.3 * (k % 2)), 0.0, v + k)

static func _cottage(mb: MB, xf: Transform3D, v: int) -> void:
	_yard(mb, xf, v)
	var kind := _hv(v, 3) % 4
	var wall: Color = STONE[v % STONE.size()] if kind == 0 else RENDER[v % RENDER.size()]
	var bx := T(xf, 0, 0, -0.06)
	var w := 0.46
	var d := 0.34
	var h := 0.19
	_walls(mb, bx, Vector3(w, h, d), wall, F_BRICK if kind == 0 else 0.0, false)
	if kind == 2:
		# half-timbering
		var beam := Color(0.22, 0.16, 0.12)
		for s in [-1.0, 1.0]:
			for k in 3:
				var xx: float = -w * 0.5 + 0.03 + k * (w - 0.06) / 2.0
				mb.box(T(bx, xx, 0.02, s * (d * 0.5 + 0.002)), Vector3(0.014, h - 0.02, 0.004), beam)
			mb.box(T(bx, 0, h * 0.55, s * (d * 0.5 + 0.002)), Vector3(w, 0.012, 0.004), beam)
	_facades(mb, bx, w * 0.5, d * 0.5, 0.0, 1, h * 0.9, 0.16, 0.05, 0.06, true, FRAME, DOORS[(v + 2) % DOORS.size()] if kind != 2 else null, false)
	_door(mb, bx, Vector3(0, 0, d * 0.5), Vector3(0, 0, 1), 0.06, 0.11, DOORS[v % DOORS.size()], kind != 3)
	if kind == 3:
		# thatched hip roof, thick and rounded
		_hip(mb, bx, w + 0.04, d + 0.04, h, 0.22, Color(0.66, 0.56, 0.36), F_THATCH)
		mb.box(T(bx, 0, h + 0.2, 0), Vector3(w * 0.4, 0.03, 0.05), Color(0.55, 0.45, 0.28), F_THATCH)
	else:
		_roof(mb, bx, w, d, h, 0.2, ROOFS[v % ROOFS.size()], wall)
		# dormer
		if _hv(v, 4) % 2 == 0:
			var dx := T(bx, 0.06, h + 0.04, d * 0.25)
			mb.box(dx, Vector3(0.09, 0.08, 0.09), wall)
			_roof(mb, Transform3D(dx.basis * Basis(Vector3.UP, PI * 0.5), dx.origin), 0.1, 0.1, 0.08, 0.05, ROOFS[v % ROOFS.size()], wall)
			_win(mb, dx, Vector3(0, 0.04, 0.045), Vector3(0, 0, 1), 0.04, 0.045)
	_chimney(mb, bx, w * 0.5 - 0.04, 0.0, h + 0.06, 0.2, BRICK[v % BRICK.size()])
	if _hv(v, 5) % 3 == 0:
		# garden shed
		mb.box(T(xf, -0.3, 0, -0.33), Vector3(0.12, 0.09, 0.1), Color(0.45, 0.33, 0.22), F_WOOD)
		_roof(mb, T(xf, -0.3, 0, -0.33), 0.12, 0.1, 0.09, 0.04, Color(0.25, 0.25, 0.27), Color(0.45, 0.33, 0.22), 0.0)

static func _house(mb: MB, xf: Transform3D, v: int) -> void:
	_yard(mb, xf, v)
	var brick := _hv(v, 6) % 2 == 0
	var wall: Color = BRICK[v % BRICK.size()] if brick else RENDER[v % RENDER.size()]
	var bx := T(xf, -0.05 if _hv(v, 7) % 2 == 0 else 0.05, 0, -0.07)
	var w := 0.46
	var d := 0.38
	var fh := 0.17
	var h := fh * 2.0
	_walls(mb, bx, Vector3(w, h, d), wall, F_BRICK if brick else 0.0)
	# string course between floors
	mb.box(T(bx, 0, fh, 0), Vector3(w + 0.008, 0.01, d + 0.008), FRAME.darkened(0.1))
	_facades(mb, bx, w * 0.5, d * 0.5, 0.0, 2, fh, 0.15, 0.055, 0.07, true)
	_door(mb, bx, Vector3(0.1, 0, d * 0.5), Vector3(0, 0, 1), 0.06, 0.12, DOORS[v % DOORS.size()])
	# bay window
	var bay := T(bx, -0.1, 0, d * 0.5 + 0.035)
	mb.box(bay, Vector3(0.16, 0.14, 0.07), wall, F_BRICK if brick else 0.0)
	_win(mb, bay, Vector3(0, 0.075, 0.035), Vector3(0, 0, 1), 0.11, 0.08)
	_win(mb, bay, Vector3(0.08, 0.075, 0.0), Vector3(1, 0, 0), 0.04, 0.08)
	_win(mb, bay, Vector3(-0.08, 0.075, 0.0), Vector3(-1, 0, 0), 0.04, 0.08)
	mb.box(T(bay, 0, 0.14, 0), Vector3(0.18, 0.02, 0.085), ROOFS[(v + 1) % ROOFS.size()].darkened(0.2))
	var roof: Color = ROOFS[(v + 2) % ROOFS.size()]
	if _hv(v, 8) % 3 == 0:
		_hip(mb, bx, w, d, h, 0.17, roof)
	else:
		_roof(mb, bx, w, d, h, 0.18, roof, wall)
	_chimney(mb, bx, -w * 0.5 + 0.05, 0.0, h + 0.05, 0.19, BRICK[(v + 1) % BRICK.size()])
	_chimney(mb, bx, w * 0.5 - 0.05, 0.0, h + 0.05, 0.19, BRICK[(v + 1) % BRICK.size()])
	# driveway with a car or a garage
	var side := 0.36 if bx.origin.distance_to(T(xf, 0.05, 0, 0).origin) > 0.01 else -0.36
	mb.quad(T(xf, side - 0.07, 0.006, -0.2) * Vector3.ZERO, T(xf, side + 0.07, 0.006, -0.2) * Vector3.ZERO, T(xf, side + 0.07, 0.006, 0.5) * Vector3.ZERO, T(xf, side - 0.07, 0.006, 0.5) * Vector3.ZERO, Color(0.48, 0.46, 0.44), F_GRAVEL, Vector3.UP)
	if _hv(v, 9) % 3 == 0:
		_car(mb, T(xf, side, 0.006, 0.15), v)
	elif _hv(v, 9) % 3 == 1:
		mb.box(T(xf, side, 0, -0.25), Vector3(0.13, 0.1, 0.18), wall, F_BRICK if brick else 0.0)
		mb.box(T(xf, side, 0.1, -0.25), Vector3(0.14, 0.012, 0.19), Color(0.3, 0.3, 0.32))
		mb.box(T(xf, side, 0.005, -0.16 + 0.001), Vector3(0.1, 0.08, 0.002), Color(0.75, 0.72, 0.68), F_WOOD)

static func _shop(mb: MB, xf: Transform3D, v: int, floors: int) -> void:
	var brick := _hv(v, 10) % 3 != 0
	var wall: Color = BRICK[v % BRICK.size()] if brick else RENDER[(v + 3) % RENDER.size()]
	floors = maxi(floors, 1)
	var fh := 0.19
	var h := fh * floors + 0.04
	var w := 0.8
	var d := 0.62
	var bx := T(xf, 0, 0, -0.02)
	# pavement in front
	mb.quad(xf * Vector3(-0.5, 0.006, 0.29), xf * Vector3(0.5, 0.006, 0.29), xf * Vector3(0.5, 0.006, 0.5), xf * Vector3(-0.5, 0.006, 0.5), Color(0.66, 0.64, 0.60), F_PAVING, Vector3.UP)
	_walls(mb, bx, Vector3(w, h, d), wall, F_BRICK if brick else 0.0)
	# shopfront: pilasters, glazing, stall riser, fascia with lettering
	var fz := d * 0.5
	var sf := T(bx, 0, 0, fz)
	mb.box(T(sf, 0, 0.0, 0.006), Vector3(w - 0.04, 0.03, 0.012), Color(0.25, 0.22, 0.2))
	mb.quad(sf * Vector3(-0.34, 0.03, 0.006), sf * Vector3(-0.34, 0.14, 0.006), sf * Vector3(0.24, 0.14, 0.006), sf * Vector3(0.24, 0.03, 0.006), GLASS, F_SHOP, xf.basis.z)
	for px in [-0.36, -0.05, 0.26, 0.38]:
		mb.box(T(sf, px, 0, 0.008), Vector3(0.02, 0.16, 0.016), FRAME.darkened(0.15))
	_door(mb, sf, Vector3(0.32, 0.0, 0.0), Vector3(0, 0, 1), 0.07, 0.13, DOORS[(v + 1) % DOORS.size()], false)
	var fascia: Color = AWNINGS[v % AWNINGS.size()][0].darkened(0.25)
	mb.box(T(sf, 0, 0.15, 0.01), Vector3(w - 0.02, 0.04, 0.02), fascia)
	for k in 6:
		mb.box(T(sf, -0.2 + k * 0.06, 0.158, 0.021), Vector3(0.035, 0.022, 0.002), Color(0.95, 0.9, 0.75), F_LAMP)
	# striped awning
	var aw: Array = AWNINGS[(v / 2) % AWNINGS.size()]
	var stripes := 10
	for k in stripes:
		var x0 := -0.34 + 0.6 * k / stripes
		var x1 := -0.34 + 0.6 * (k + 1) / stripes
		var col: Color = aw[k % 2]
		mb.quad(sf * Vector3(x0, 0.145, 0.02), sf * Vector3(x1, 0.145, 0.02), sf * Vector3(x1, 0.1, 0.12), sf * Vector3(x0, 0.1, 0.12), col, 0.0, xf.basis * Vector3(0, 1, 0.5))
		mb.quad(sf * Vector3(x0, 0.1, 0.12), sf * Vector3(x1, 0.1, 0.12), sf * Vector3(x1, 0.08, 0.12), sf * Vector3(x0, 0.08, 0.12), col.darkened(0.1), 0.0, xf.basis.z)
	# upper floors
	if floors > 1:
		mb.box(T(bx, 0, fh + 0.02, 0), Vector3(w + 0.01, 0.012, d + 0.01), FRAME.darkened(0.1))
		_facades(mb, T(bx, 0, fh + 0.04, 0), w * 0.5, d * 0.5, 0.0, floors - 1, fh, 0.16, 0.06, 0.09, false, FRAME, null, true)
	# roof: parapet with chimney stacks, or a mansard
	if _hv(v, 11) % 2 == 0:
		mb.box(T(bx, 0, h, 0), Vector3(w - 0.02, 0.01, d - 0.02), Color(0.32, 0.32, 0.34), F_GRAVEL)
		mb.box(T(bx, 0, h, d * 0.5 - 0.01), Vector3(w, 0.04, 0.02), wall, F_BRICK if brick else 0.0)
		mb.box(T(bx, 0, h, -d * 0.5 + 0.01), Vector3(w, 0.04, 0.02), wall, F_BRICK if brick else 0.0)
		for s in [-1.0, 1.0]:
			mb.box(T(bx, s * (w * 0.5 - 0.01), h, 0), Vector3(0.02, 0.04, d), wall, F_BRICK if brick else 0.0)
			_chimney(mb, bx, s * (w * 0.5 - 0.06), 0.0, h, 0.1, BRICK[(v + 2) % BRICK.size()])
	else:
		_hip(mb, bx, w, d, h, 0.14, ROOFS[(v + 1) % ROOFS.size()])
		for s in [-0.2, 0.2]:
			var dx := T(bx, s, h + 0.02, d * 0.36)
			mb.box(dx, Vector3(0.08, 0.07, 0.06), wall)
			_win(mb, dx, Vector3(0, 0.035, 0.03), Vector3(0, 0, 1), 0.04, 0.04)
			mb.box(T(dx, 0, 0.07, 0), Vector3(0.09, 0.012, 0.07), Color(0.3, 0.3, 0.32))

static func _apartments(mb: MB, xf: Transform3D, v: int, floors: int) -> void:
	floors = maxi(floors, 2)
	var wall: Color = BRICK[(v + 1) % BRICK.size()] if _hv(v, 12) % 3 != 0 else STONE[v % STONE.size()]
	var brick := wall in BRICK
	var fh := 0.18
	var h := fh * floors + 0.03
	var w := 0.76
	var d := 0.6
	var bx := T(xf, 0, 0, -0.04)
	mb.quad(xf * Vector3(-0.5, 0.005, -0.5), xf * Vector3(0.5, 0.005, -0.5), xf * Vector3(0.5, 0.005, 0.5), xf * Vector3(-0.5, 0.005, 0.5), Color(0.36, 0.50, 0.24), 0.0, Vector3.UP)
	mb.quad(xf * Vector3(-0.06, 0.008, 0.2), xf * Vector3(0.06, 0.008, 0.2), xf * Vector3(0.06, 0.008, 0.5), xf * Vector3(-0.06, 0.008, 0.5), Color(0.66, 0.64, 0.6), F_PAVING, Vector3.UP)
	_walls(mb, bx, Vector3(w, h, d), wall, F_BRICK if brick else 0.0)
	# stair tower strip
	mb.box(T(bx, 0, 0, d * 0.5 + 0.01), Vector3(0.1, h + 0.04, 0.03), wall.darkened(0.08), F_BRICK if brick else 0.0)
	for f in floors:
		_win(mb, T(bx, 0, 0, d * 0.5 + 0.025), Vector3(0, fh * (f + 0.6), 0), Vector3(0, 0, 1), 0.04, 0.1)
	_door(mb, bx, Vector3(0, 0, d * 0.5 + 0.025), Vector3(0, 0, 1), 0.07, 0.12, Color(0.3, 0.24, 0.18))
	# windows on the four sides, balconies at the front
	for f in floors:
		var cy := fh * (f + 0.55)
		for k in 4:
			var xx := -0.3 + k * 0.2 + (0.0 if k < 2 else 0.0)
			if absf(xx) < 0.08:
				continue
			var x2 := xx if absf(xx) > 0.12 else xx * 1.3
			_win(mb, bx, Vector3(x2, cy, d * 0.5), Vector3(0, 0, 1), 0.07, 0.09)
			_win(mb, bx, Vector3(x2, cy, -d * 0.5), Vector3(0, 0, -1), 0.07, 0.09)
			if f > 0 and (k == 0 or k == 3):
				var bp := T(bx, x2, fh * f, d * 0.5 + 0.04)
				mb.box(bp, Vector3(0.14, 0.012, 0.08), Color(0.7, 0.68, 0.64))
				mb.box(T(bp, 0, 0.012, 0.035), Vector3(0.14, 0.04, 0.006), Color(0.25, 0.27, 0.3), F_METAL)
		for k in 3:
			var zz := -0.2 + k * 0.2
			_win(mb, bx, Vector3(w * 0.5, cy, zz), Vector3(1, 0, 0), 0.07, 0.09)
			_win(mb, bx, Vector3(-w * 0.5, cy, zz), Vector3(-1, 0, 0), 0.07, 0.09)
	# flat roof: parapet, lift house, water tank, vents
	mb.box(T(bx, 0, h, 0), Vector3(w - 0.02, 0.008, d - 0.02), Color(0.30, 0.30, 0.32), F_GRAVEL)
	for s in [-1.0, 1.0]:
		mb.box(T(bx, 0, h, s * (d * 0.5 - 0.01)), Vector3(w + 0.01, 0.035, 0.02), wall.lightened(0.1))
		mb.box(T(bx, s * (w * 0.5 - 0.01), h, 0), Vector3(0.02, 0.035, d), wall.lightened(0.1))
	mb.box(T(bx, 0.15, h, -0.1), Vector3(0.16, 0.08, 0.14), wall.darkened(0.1), F_BRICK if brick else 0.0)
	mb.cyl(T(bx, -0.2, h, -0.12), 0.05, 0.08, 8, Color(0.45, 0.42, 0.38), F_WOOD)
	mb.cyl(T(bx, -0.2, h + 0.08, -0.12), 0.055, 0.015, 8, Color(0.3, 0.3, 0.3), 0.0, 0.0)
	for k in 3:
		mb.cyl(T(bx, 0.3, h, 0.15 - k * 0.1), 0.01, 0.04, 5, DARK)

static func _office(mb: MB, xf: Transform3D, v: int, floors: int) -> void:
	floors = maxi(floors, 3)
	var stone: Color = STONE[v % STONE.size()].lightened(0.1)
	var glass_tint := Color(0.34, 0.42, 0.50) if v % 2 == 0 else Color(0.40, 0.38, 0.34)
	var fh := 0.18
	var base_f := 2
	var bh := fh * base_f + 0.04
	var w := 0.8
	var d := 0.72
	mb.quad(xf * Vector3(-0.5, 0.006, -0.5), xf * Vector3(0.5, 0.006, -0.5), xf * Vector3(0.5, 0.006, 0.5), xf * Vector3(-0.5, 0.006, 0.5), Color(0.68, 0.66, 0.62), F_PAVING, Vector3.UP)
	_walls(mb, xf, Vector3(w, bh, d), stone, 0.0)
	# lobby glazing and entrance canopy
	mb.quad(xf * Vector3(-0.25, 0.03, d * 0.5 + 0.004), xf * Vector3(-0.25, 0.15, d * 0.5 + 0.004), xf * Vector3(0.25, 0.15, d * 0.5 + 0.004), xf * Vector3(0.25, 0.03, d * 0.5 + 0.004), GLASS, F_SHOP, xf.basis.z)
	mb.box(T(xf, 0, 0.16, d * 0.5 + 0.05), Vector3(0.3, 0.015, 0.1), Color(0.25, 0.26, 0.28), F_METAL)
	_facades(mb, T(xf, 0, fh, 0), w * 0.5, d * 0.5, 0.0, 1, fh, 0.13, 0.07, 0.1, false)
	# tower with ribbon windows and vertical fins
	var tf := floors - base_f
	var tw := 0.6
	var td := 0.54
	var th := fh * tf
	var tx := T(xf, 0, bh, -0.03)
	mb.box(tx, Vector3(tw, th, td), stone.darkened(0.05))
	for f in tf:
		var cy := fh * (f + 0.5)
		for s in [-1.0, 1.0]:
			mb.box(T(tx, 0, cy - fh * 0.26, s * (td * 0.5 + 0.002)), Vector3(tw - 0.04, fh * 0.52, 0.002), glass_tint, F_WIN)
			mb.box(T(tx, s * (tw * 0.5 + 0.002), cy - fh * 0.26, 0), Vector3(0.002, fh * 0.52, td - 0.04), glass_tint, F_WIN)
	for k in 7:
		var fx := -tw * 0.5 + 0.02 + k * (tw - 0.04) / 6.0
		for s in [-1.0, 1.0]:
			mb.box(T(tx, fx, 0, s * (td * 0.5 + 0.008)), Vector3(0.014, th, 0.014), stone.lightened(0.15))
	# crown: setback storey, plant, antenna with an aircraft warning lamp
	mb.box(T(tx, 0, th, 0), Vector3(tw + 0.03, 0.025, td + 0.03), stone.lightened(0.2))
	mb.box(T(tx, 0, th + 0.025, 0), Vector3(tw * 0.55, 0.1, td * 0.55), stone.darkened(0.1))
	mb.cyl(T(tx, 0.08, th + 0.125, 0.04), 0.008, 0.32, 5, Color(0.55, 0.55, 0.58), F_METAL, 0.004)
	mb.box(T(tx, 0.08, th + 0.44, 0.04), Vector3(0.025, 0.025, 0.025), Color(1, 0.2, 0.1), 3.0)
	mb.box(T(tx, -0.15, th + 0.025, -0.12), Vector3(0.12, 0.05, 0.1), Color(0.5, 0.52, 0.55), F_METAL)

# --- Town squares and street furniture --------------------------------------------

static func _plaza(mb: MB, map: MapData, x: int, y: int, paved: bool) -> void:
	var base := Vector3(x, map.corner(x, y, 0) * C.H_STEP, y)
	var xf := Transform3D(Basis(), base + Vector3(0.5, 0, 0.5))
	var h := _hv(x * 31 + y, 1) % 10
	if not paved:
		h = [4, 4, 5, 6, 7, 4, 5, 8, 6, 4][h]
	elif h >= 4:
		h = h % 4
	if paved or h == 0 or h == 1:
		mb.quad(base + Vector3(0, 0.006, 0), base + Vector3(1, 0.006, 0), base + Vector3(1, 0.006, 1), base + Vector3(0, 0.006, 1), Color(0.70, 0.67, 0.62), F_PAVING, Vector3.UP)
	match h:
		0, 1:
			# trees in planters with benches
			for p in [Vector2(-0.25, -0.25), Vector2(0.25, 0.25)]:
				mb.box(T(xf, p.x, 0, p.y), Vector3(0.14, 0.04, 0.14), Color(0.55, 0.52, 0.48))
				mb.cyl(T(xf, p.x, 0.04, p.y), 0.013, 0.12, 5, Color(0.34, 0.25, 0.17))
				mb.blob(T(xf, p.x, 0.2, p.y), Vector3(0.1, 0.09, 0.1), Color(0.28, 0.45, 0.18), 6.0, x + y)
			for p2 in [Vector2(0.25, -0.25), Vector2(-0.25, 0.25)]:
				mb.box(T(xf, p2.x, 0.02, p2.y), Vector3(0.12, 0.012, 0.04), Color(0.45, 0.32, 0.2), F_WOOD)
				mb.box(T(xf, p2.x, 0.032, p2.y - 0.02), Vector3(0.12, 0.03, 0.006), Color(0.45, 0.32, 0.2), F_WOOD)
		2:
			# fountain
			mb.cyl(xf, 0.3, 0.05, 16, Color(0.72, 0.70, 0.66))
			mb.cyl(T(xf, 0, 0.05, 0), 0.26, 0.002, 16, Color(0.25, 0.45, 0.55), 0.0)
			mb.cyl(T(xf, 0, 0.0, 0), 0.04, 0.16, 8, Color(0.7, 0.68, 0.64))
			mb.cyl(T(xf, 0, 0.16, 0), 0.1, 0.02, 10, Color(0.7, 0.68, 0.64))
		3:
			# statue on a plinth with flower beds
			mb.box(xf, Vector3(0.14, 0.12, 0.14), Color(0.72, 0.70, 0.66))
			mb.cyl(T(xf, 0, 0.12, 0), 0.025, 0.1, 6, Color(0.30, 0.42, 0.38), F_METAL)
			mb.blob(T(xf, 0, 0.24, 0), Vector3(0.03, 0.035, 0.03), Color(0.30, 0.42, 0.38), F_METAL)
			for k in 4:
				var a := TAU * k / 4.0 + 0.78
				mb.blob(T(xf, cos(a) * 0.3, 0.015, sin(a) * 0.3), Vector3(0.08, 0.02, 0.08), [Color(0.85, 0.25, 0.25), Color(0.95, 0.85, 0.3)][k % 2], 0.0, k)
		5:
			# allotments: soil beds with rows, a shed and a fence
			for k in 3:
				var z0 := -0.4 + k * 0.28
				mb.quad(base + Vector3(0.08, 0.008, 0.5 + z0), base + Vector3(0.62, 0.008, 0.5 + z0), base + Vector3(0.62, 0.008, 0.5 + z0 + 0.22), base + Vector3(0.08, 0.008, 0.5 + z0 + 0.22), Color(0.36, 0.27, 0.18), F_GRAVEL, Vector3.UP)
				for r in 4:
					var rz := 0.5 + z0 + 0.03 + r * 0.055
					for q in 6:
						mb.blob(Transform3D(Basis(), base + Vector3(0.12 + q * 0.09, 0.02, rz)), Vector3(0.025, 0.018, 0.02), Color(0.30, 0.50, 0.18).lightened((k + r) % 3 * 0.06), 0.0, x + y + r * 7 + q)
			mb.box(T(xf, 0.3, 0, -0.25), Vector3(0.14, 0.11, 0.12), Color(0.42, 0.34, 0.24), F_WOOD)
			_roof(mb, T(xf, 0.3, 0, -0.25), 0.14, 0.12, 0.11, 0.04, Color(0.22, 0.24, 0.26), Color(0.42, 0.34, 0.24), 0.0)
			mb.cyl(T(xf, 0.33, 0, 0.2), 0.03, 0.06, 8, Color(0.3, 0.42, 0.5), F_METAL)
		6:
			# small car park
			mb.quad(base + Vector3(0.05, 0.008, 0.05), base + Vector3(0.95, 0.008, 0.05), base + Vector3(0.95, 0.008, 0.95), base + Vector3(0.05, 0.008, 0.95), Color(0.30, 0.30, 0.31), F_ASPHALT, Vector3.UP)
			for k in 5:
				var lx := 0.1 + k * 0.2
				mb.quad(base + Vector3(lx - 0.006, 0.01, 0.08), base + Vector3(lx + 0.006, 0.01, 0.08), base + Vector3(lx + 0.006, 0.01, 0.36), base + Vector3(lx - 0.006, 0.01, 0.36), Color(0.9, 0.9, 0.85), 0.0, Vector3.UP)
				if k < 4 and _hv(x * 7 + y, k) % 3 != 0:
					_car(mb, Transform3D(Basis(), base + Vector3(lx + 0.1, 0.008, 0.22)), _hv(x, y + k))
			_hedge(mb, Transform3D(Basis(), base), Vector3(0.05, 0, 0.97), Vector3(0.95, 0, 0.97), x + y)
		7:
			# playground: sandpit, swings, slide
			mb.quad(base + Vector3(0.1, 0.008, 0.1), base + Vector3(0.9, 0.008, 0.1), base + Vector3(0.9, 0.008, 0.9), base + Vector3(0.1, 0.008, 0.9), Color(0.36, 0.53, 0.24), 0.0, Vector3.UP)
			mb.box(T(xf, -0.2, 0.0, -0.2), Vector3(0.24, 0.025, 0.24), Color(0.80, 0.72, 0.52), F_GRAVEL)
			for s in [-1.0, 1.0]:
				mb.box(Transform3D(Basis(Vector3(0, 0, 1), s * 0.25), xf * Vector3(0.2 + s * 0.12, 0, 0.15)), Vector3(0.012, 0.17, 0.012), Color(0.85, 0.25, 0.2), F_METAL)
			mb.box(T(xf, 0.2, 0.16, 0.15), Vector3(0.26, 0.012, 0.012), Color(0.85, 0.25, 0.2), F_METAL)
			for s in [-0.05, 0.05]:
				mb.box(T(xf, 0.2 + s, 0.05, 0.15), Vector3(0.04, 0.008, 0.02), Color(0.2, 0.4, 0.7))
			mb.box(Transform3D(Basis(Vector3(1, 0, 0), 0.6), xf * Vector3(-0.2, 0.05, 0.25)), Vector3(0.05, 0.006, 0.18), Color(0.85, 0.75, 0.2), F_METAL)
			_fence(mb, xf, Vector3(-0.45, 0, -0.45), Vector3(0.45, 0, -0.45), Color(0.25, 0.4, 0.25))
		8:
			# a little chapel
			var cw := Color(0.80, 0.76, 0.68)
			mb.quad(base + Vector3(0.05, 0.006, 0.05), base + Vector3(0.95, 0.006, 0.05), base + Vector3(0.95, 0.006, 0.95), base + Vector3(0.05, 0.006, 0.95), Color(0.35, 0.50, 0.24), 0.0, Vector3.UP)
			var cx := T(xf, 0, 0, -0.05)
			mb.box(cx, Vector3(0.26, 0.2, 0.5), cw, F_BRICK)
			_roof(mb, Transform3D(cx.basis * Basis(Vector3.UP, PI * 0.5), cx.origin), 0.5, 0.26, 0.2, 0.16, Color(0.30, 0.32, 0.36), cw)
			mb.box(T(cx, 0, 0, 0.28), Vector3(0.12, 0.42, 0.12), cw, F_BRICK)
			mb.lathe(T(cx, 0, 0.42, 0.28), [[0.09, 0.0], [0.0, 0.2]], 4, Color(0.30, 0.32, 0.36))
			for k in 3:
				_win(mb, cx, Vector3(0.13, 0.11, -0.15 + k * 0.15), Vector3(1, 0, 0), 0.03, 0.09, FRAME, null, F_SHOP)
				_win(mb, cx, Vector3(-0.13, 0.11, -0.15 + k * 0.15), Vector3(-1, 0, 0), 0.03, 0.09, FRAME, null, F_SHOP)
			_door(mb, cx, Vector3(0, 0, 0.34), Vector3(0, 0, 1), 0.05, 0.1, Color(0.3, 0.2, 0.12), false)
			for k in 4:
				mb.box(T(xf, -0.35 + (k % 2) * 0.1, 0, 0.25 + (k / 2) * 0.12), Vector3(0.03, 0.04, 0.012), Color(0.6, 0.6, 0.58))
		_:
			# small park: lawn, trees, a bench, lamp
			mb.quad(base + Vector3(0.06, 0.009, 0.06), base + Vector3(0.94, 0.009, 0.06), base + Vector3(0.94, 0.009, 0.94), base + Vector3(0.06, 0.009, 0.94), Color(0.36, 0.53, 0.24), 0.0, Vector3.UP)
			for k in 3:
				var a2 := TAU * k / 3.0 + float(x)
				var tp := T(xf, cos(a2) * 0.25, 0, sin(a2) * 0.25)
				mb.cyl(tp, 0.014, 0.14, 5, Color(0.34, 0.25, 0.17))
				mb.blob(T(tp, 0, 0.21, 0), Vector3(0.11, 0.1, 0.11), Color(0.26, 0.44, 0.17).lightened(k * 0.04), 6.0, x * 3 + k)
			mb.box(T(xf, 0, 0.02, 0), Vector3(0.12, 0.012, 0.04), Color(0.45, 0.32, 0.2), F_WOOD)

## A free tile inside a town: next to a house and to a town street.
static func _in_town(map: MapData, x: int, y: int) -> bool:
	var g: int = map.ground[map.idx(x, y)]
	if g == C.Ground.FIELD or g == C.Ground.FOREST or map.trees[map.idx(x, y)] > 0:
		return false
	var houses := 0
	var street := false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if (dx == 0 and dy == 0) or not map.inb(x + dx, y + dy):
				continue
			var j := map.idx(x + dx, y + dy)
			if map.occ_kind(j) == C.Occ.HOUSE:
				houses += 1
			if map.road_owner[j] == 2 and (dx == 0 or dy == 0):
				street = true
	return (street and houses >= 1) or houses >= 3

static func build_chunk(map: MapData, buildings: Dictionary, cx: int, cy: int) -> ArrayMesh:
	var mb := MB.new()
	var x0 := cx * C.CHUNK
	var y0 := cy * C.CHUNK
	for y in range(y0, mini(y0 + C.CHUNK, map.h)):
		for x in range(x0, mini(x0 + C.CHUNK, map.w)):
			var i := map.idx(x, y)
			var k := map.occ_kind(i)
			if k == C.Occ.HOUSE:
				add_building(mb, map, buildings[map.occ_id(i)])
			elif k == C.Occ.NONE and map.road[i] == 0 and map.rail[i] == 0 and map.is_flat(x, y) and not map.is_water(x, y) and _in_town(map, x, y):
				_plaza(mb, map, x, y, map.ground[i] == C.Ground.PAVED)
	return mb.commit()
