class_name IndustryView
extends Node3D
## Procedural 3D model of one industry. While the industry works its smoke
## and steam rise, machinery moves, furnaces glow and windows are lit at
## night; when it is idle all of that stops (the `active` instance uniform of
## the object shader). Stockpiles grow and shrink with the cargo actually
## waiting (output stock) or delivered and not yet processed (input stock).
## Local space: origin at the north-west corner of the footprint, x east, z south.

const F_WIN := 1.0
const F_LAMP := 2.0
const F_ALWAYS := 3.0
const F_GLOW := 4.0
const F_SHOP := 8.0
const F_GRAVEL := 10.0
const F_TILES := 11.0
const F_BRICK := 12.0
const F_METAL := 13.0
const F_PAVING := 14.0
const F_WOOD := 15.0
const F_SHEET := 17.0

const BRICK := Color(0.60, 0.33, 0.25)
const BRICK2 := Color(0.52, 0.30, 0.24)
const ROOF := Color(0.30, 0.31, 0.34)
const STEEL := Color(0.34, 0.36, 0.40)
const RUST := Color(0.50, 0.30, 0.22)
const CONC := Color(0.70, 0.68, 0.64)
const IN_CAP := 1000.0

static var _smoke_mat: ShaderMaterial
static var _smoke_mesh: QuadMesh
static var _pool_mat: ShaderMaterial

var world: World
var ind: Industry
var mat: Material
var emitters: Array = []
var spinners: Array = []          # {node, axis, speed[, osc, base, t]}
var stock_nodes: Array = []       # {node, cargo, input}
var lamp_points := PackedVector3Array()
var meshes: Array = []            # GeometryInstance3D using the object material
var _was_working := false
var _stock_t := 0.0

static func smoke_material() -> ShaderMaterial:
	if _smoke_mat == null:
		_smoke_mat = ShaderMaterial.new()
		_smoke_mat.shader = load("res://shaders/smoke.gdshader")
		_smoke_mesh = QuadMesh.new()
		_smoke_mesh.size = Vector2(0.5, 0.5)
	return _smoke_mat

static func make_emitter(color: Color, amount: int, lifetime: float, size: float, rise: float) -> GPUParticles3D:
	smoke_material()
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 10.0
	pm.initial_velocity_min = rise * 0.7
	pm.initial_velocity_max = rise
	pm.gravity = Vector3(0.14, 0.03, 0.06)
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	pm.scale_min = size * 0.7
	pm.scale_max = size
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(0.3, 0.75))
	curve.add_point(Vector2(1, 1.25))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, 0.0))
	grad.add_point(0.08, Color(color.r, color.g, color.b, 0.8))
	grad.set_color(grad.get_point_count() - 1, Color(color.r * 1.1, color.g * 1.1, color.b * 1.1, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _smoke_mesh
	p.material_override = _smoke_mat
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 10, 8))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func setup(w: World, i: Industry, m: Material) -> void:
	world = w
	ind = i
	mat = m
	var map := w.map
	var base_y := map.corner(i.x, i.y, 0) * C.H_STEP
	position = Vector3(i.x, base_y, i.y)
	var mb := MB.new()
	match i.type:
		C.Ind.COAL_MINE: _coal_mine(mb)
		C.Ind.IRON_MINE: _iron_mine(mb)
		C.Ind.FOREST: _forest(mb)
		C.Ind.SAWMILL: _sawmill(mb)
		C.Ind.STEEL_MILL: _steel(mb)
		C.Ind.FACTORY: _factory(mb)
		C.Ind.POWER: _power(mb)
	_foundation(mb, map, base_y)
	_add_mesh(mb.commit(), Transform3D())
	for s in spinners:
		var node: MeshInstance3D = s.node
		node.material_override = mat
		add_child(node)
		meshes.append(node)
	if not lamp_points.is_empty():
		if _pool_mat == null:
			_pool_mat = ShaderMaterial.new()
			_pool_mat.shader = load("res://shaders/pool.gdshader")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = WorldView.pool_quad(1.3)
		mm.instance_count = lamp_points.size()
		for k in lamp_points.size():
			mm.set_instance_transform(k, Transform3D(Basis(), Vector3(lamp_points[k].x, 0.02, lamp_points[k].z)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _pool_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	_set_active(false)
	_update_stock()

func _add_mesh(mesh: Mesh, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = mat
	add_child(mi)
	meshes.append(mi)
	return mi

func _set_active(on: bool) -> void:
	for mi in meshes:
		(mi as GeometryInstance3D).set_instance_shader_parameter("active", 1.0 if on else 0.0)

func _process(dt: float) -> void:
	var on := ind.working
	if on != _was_working:
		_was_working = on
		for e in emitters:
			e.emitting = on or e.get_meta("always", false)
		_set_active(on)
	if on:
		for s in spinners:
			var node: Node3D = s.node
			if s.has("osc"):
				s.t += dt
				node.basis = (s.base as Basis) * Basis(s.axis, sin(s.t * s.speed) * s.osc)
			else:
				node.rotate_object_local(s.axis, s.speed * dt)
	_stock_t -= dt
	if _stock_t <= 0.0:
		_stock_t = 0.5
		_update_stock()

## Stockpile size follows the stock; an empty yard shows nothing.
func _update_stock() -> void:
	for s in stock_nodes:
		var c: int = s.cargo
		var f := 0.0
		if s.input:
			f = ind.in_stock[c] / IN_CAP
		else:
			var cap := maxf(300.0, ind.rate[c] * 3.0) if ind.is_primary() else 600.0
			f = ind.out_stock[c] / cap
		f = clampf(f, 0.0, 1.0)
		var node: Node3D = s.node
		node.visible = f > 0.01
		var k := 0.3 + 0.7 * sqrt(f)
		node.scale = Vector3(0.6 + 0.4 * k, k, 0.6 + 0.4 * k)

func _stock(mesh: Mesh, pos: Vector3, cargo: int, input: bool, yaw := 0.0) -> void:
	var mi := _add_mesh(mesh, Transform3D(Basis(Vector3.UP, yaw), pos))
	stock_nodes.append({"node": mi, "cargo": cargo, "input": input})

func _emit(pos: Vector3, color: Color, amount := 18, lifetime := 4.0, size := 0.45, rise := 0.35, always := false) -> void:
	var e := make_emitter(color, amount, lifetime, size, rise)
	e.position = pos
	e.emitting = always
	e.set_meta("always", always)
	add_child(e)
	emitters.append(e)

## A moving part: rotates continuously about `axis`, or swings back and forth
## by `osc` radians when osc > 0.
func _spinner(mesh: ArrayMesh, pos: Vector3, axis: Vector3, speed: float, osc := 0.0, basis := Basis()) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = Transform3D(basis, pos)
	var s := {"node": mi, "axis": axis, "speed": speed}
	if osc > 0.0:
		s["osc"] = osc
		s["base"] = basis
		s["t"] = float(ind.id) * 1.7
	spinners.append(s)

static func T(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))

# --- Shared parts ----------------------------------------------------------------

## Masonry retaining walls along the plot edges wherever the neighbouring
## ground is higher or lower than the levelled plot.
func _foundation(mb: MB, map: MapData, base_y: float) -> void:
	var wall := Color(0.58, 0.55, 0.50)
	# [edge tile offset, neighbour delta, corner pair on the neighbour, along axis]
	for side in 4:
		var n := ind.w if side % 2 == 0 else ind.h
		for k in n:
			var tx: int
			var ty: int
			var ca: int
			var cb: int
			match side:
				0: tx = ind.x + k; ty = ind.y - 1; ca = 3; cb = 2
				1: tx = ind.x + ind.w; ty = ind.y + k; ca = 0; cb = 3
				2: tx = ind.x + k; ty = ind.y + ind.h; ca = 3; cb = 2
				_: tx = ind.x - 1; ty = ind.y + k; ca = 1; cb = 2
			if not map.inb(tx, ty):
				continue
			var ha := map.corner(tx, ty, ca) * C.H_STEP - base_y
			var hb := map.corner(tx, ty, cb) * C.H_STEP - base_y
			var lo := minf(0.0, minf(ha, hb)) - 0.04
			var hi := maxf(0.0, maxf(ha, hb)) + 0.03
			if hi - lo < 0.1:
				continue
			var c: Vector3
			var size: Vector3
			match side:
				0: c = Vector3(k + 0.5, lo, 0.0); size = Vector3(1.04, hi - lo, 0.05)
				2: c = Vector3(k + 0.5, lo, ind.h); size = Vector3(1.04, hi - lo, 0.05)
				1: c = Vector3(ind.w, lo, k + 0.5); size = Vector3(0.05, hi - lo, 1.04)
				_: c = Vector3(0.0, lo, k + 0.5); size = Vector3(0.05, hi - lo, 1.04)
			mb.box(Transform3D(Basis(), c), size, wall.darkened(0.04 * float((k + side) % 3)), F_PAVING, false, Color(0.66, 0.64, 0.60))

## Square-section member from a to b (centre line), t thick.
static func beam(mb: MB, a: Vector3, b: Vector3, t: float, col: Color, flag := F_METAL) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.001:
		return
	var dir := d / L
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	mb.box(Transform3D(basis, a + d * 0.5).translated_local(Vector3(0, -t * 0.5, 0)), Vector3(t, t, L), col, flag)

## Tapered square lattice tower with cross bracing.
static func lattice(mb: MB, c: Vector3, w0: float, w1: float, h: float, col: Color, levels := 4) -> void:
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var pts: Array = []
	for lv in levels + 1:
		var t := float(lv) / levels
		var w := lerpf(w0, w1, t) * 0.5
		var ring: Array = []
		for cc in corners:
			ring.append(c + Vector3(cc.x * w, h * t, cc.y * w))
		pts.append(ring)
	for k in 4:
		for lv in levels:
			beam(mb, pts[lv][k], pts[lv + 1][k], 0.035, col)
	for lv in range(1, levels + 1):
		for k in 4:
			beam(mb, pts[lv][k], pts[lv][(k + 1) % 4], 0.02, col)
	for lv in levels:
		for k in 4:
			beam(mb, pts[lv][k], pts[lv + 1][(k + 1) % 4], 0.014, col)

func yard(mb: MB, col: Color, flag := F_GRAVEL, inset := 0.04) -> void:
	var w := float(ind.w)
	var h := float(ind.h)
	mb.quad(Vector3(inset, 0.008, inset), Vector3(w - inset, 0.008, inset), Vector3(w - inset, 0.008, h - inset), Vector3(inset, 0.008, h - inset), col, flag, Vector3.UP)

## Chain-link perimeter fence with a gate gap in the middle of one side
## (0 north, 1 east, 2 south, 3 west).
func fence(mb: MB, gate_side := 2) -> void:
	var w := float(ind.w)
	var h := float(ind.h)
	var c := Color(0.42, 0.44, 0.45)
	var sides := [[Vector3(0.03, 0, 0.03), Vector3(w - 0.03, 0, 0.03)], [Vector3(w - 0.03, 0, 0.03), Vector3(w - 0.03, 0, h - 0.03)],
		[Vector3(w - 0.03, 0, h - 0.03), Vector3(0.03, 0, h - 0.03)], [Vector3(0.03, 0, h - 0.03), Vector3(0.03, 0, 0.03)]]
	for si in 4:
		var a: Vector3 = sides[si][0]
		var b: Vector3 = sides[si][1]
		var n := int(a.distance_to(b) / 0.25)
		for k in n + 1:
			var t := float(k) / n
			if si == gate_side and absf(t - 0.5) < 0.12:
				continue
			mb.box(Transform3D(Basis(), a.lerp(b, t)), Vector3(0.012, 0.09, 0.012), c, F_METAL)
		for yy in [0.03, 0.08]:
			var off := Vector3(0, yy, 0)
			if si == gate_side:
				beam(mb, a + off, a.lerp(b, 0.38) + off, 0.006, c)
				beam(mb, a.lerp(b, 0.62) + off, b + off, 0.006, c)
			else:
				beam(mb, a + off, b + off, 0.006, c)

## Yard floodlight on a pole, with a light pool on the ground at night.
func lamp(mb: MB, x: float, z: float) -> void:
	mb.cyl(T(x, 0, z), 0.012, 0.42, 6, Color(0.25, 0.26, 0.27), F_METAL, 0.008)
	mb.box(T(x, 0.42, z), Vector3(0.06, 0.02, 0.04), Color(0.2, 0.2, 0.2), F_METAL)
	mb.box(T(x, 0.405, z), Vector3(0.05, 0.012, 0.03), Color(1.0, 0.9, 0.7), F_LAMP)
	lamp_points.append(Vector3(x, 0.4, z))

## North-light (sawtooth) roofed hall: steep glazed faces lit when working.
static func sawtooth(mb: MB, xf: Transform3D, w: float, d: float, h: float, bays: int, wall: Color, wflag := F_BRICK) -> void:
	mb.box(xf, Vector3(w, h, d), wall, wflag)
	var bw := w / bays
	for k in bays:
		var x0 := -w * 0.5 + k * bw
		var a := xf * Vector3(x0, h, -d * 0.5)
		var b := xf * Vector3(x0, h, d * 0.5)
		var c := xf * Vector3(x0 + bw * 0.75, h + bw * 0.45, d * 0.5)
		var e := xf * Vector3(x0 + bw * 0.75, h + bw * 0.45, -d * 0.5)
		var f := xf * Vector3(x0 + bw, h, d * 0.5)
		var g := xf * Vector3(x0 + bw, h, -d * 0.5)
		mb.quad(a, b, c, e, ROOF, F_SHEET, xf.basis * Vector3(-0.5, 1, 0))
		mb.quad(e, c, f, g, Color(0.55, 0.62, 0.68), F_SHOP, xf.basis * Vector3(1, 0.4, 0))
		mb.tri(b, f, c, wall, wflag, xf.basis * Vector3(0, 0, 1))
		mb.tri(a, e, g, wall, wflag, xf.basis * Vector3(0, 0, -1))

## Tapered brick chimney with a dark cap and optional painted bands.
static func chimney(mb: MB, x: float, z: float, h: float, r: float, col: Color, bands := true) -> void:
	mb.cyl(T(x, 0, z), r, h, 12, col, 0.0, r * 0.72)
	mb.cyl(T(x, h - 0.06, z), r * 0.8, 0.06, 12, col.darkened(0.3), 0.0, r * 0.82)
	if bands:
		for k in 2:
			var y := h - 0.25 - k * 0.22
			var rr := lerpf(r, r * 0.72, y / h) + 0.004
			mb.cyl(T(x, y, z), rr, 0.07, 12, Color(0.85, 0.2, 0.15) if k == 0 else Color(0.92, 0.92, 0.9), 0.0, rr - 0.004)

## Irregular conical heap of loose material, origin at its centre on the ground.
static func heap_mesh(r: float, h: float, col: Color, seed_v: int) -> ArrayMesh:
	var mb := MB.new()
	var rings := 5
	var sides := 12
	var pts: Array = []
	for ri in rings + 1:
		var t := float(ri) / rings
		var rad := r * (1.0 - pow(t, 1.4))
		var yy := h * (1.0 - pow(1.0 - t, 1.6))
		var ring: Array = []
		for k in sides:
			var a := TAU * k / sides
			var j := 1.0 + 0.16 * sin(a * 3.0 + seed_v + ri) * (1.0 - t)
			ring.append(Vector3(cos(a) * rad * j, yy, sin(a) * rad * j * 0.85))
		pts.append(ring)
	for ri in rings:
		for k in sides:
			var a: Vector3 = pts[ri][k]
			var b: Vector3 = pts[ri][(k + 1) % sides]
			var c: Vector3 = pts[ri + 1][(k + 1) % sides]
			var d: Vector3 = pts[ri + 1][k]
			var mid := (a + b + c + d) * 0.25
			var sh := 0.85 + 0.2 * float(ri) / rings + 0.05 * sin(k * 1.7)
			mb.quad(a, d, c, b, Color(col.r * sh, col.g * sh, col.b * sh), F_GRAVEL, Vector3(mid.x, 0.3, mid.z))
	return mb.commit()

static func _rails(mb: MB, a: Vector3, b: Vector3, gauge: float) -> void:
	var d := (b - a).normalized()
	var side := Vector3(-d.z, 0, d.x) * gauge * 0.5
	var n := int(a.distance_to(b) / 0.12)
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		mb.box(Transform3D(Basis.looking_at(side.normalized(), Vector3.UP), p), Vector3(0.025, 0.012, gauge * 1.6), Color(0.34, 0.27, 0.2), F_WOOD)
	for s in [-1.0, 1.0]:
		beam(mb, a + side * s + Vector3(0, 0.022, 0), b + side * s + Vector3(0, 0.022, 0), 0.012, Color(0.52, 0.52, 0.54))

# --- Coal mine: headframe, winding house, screens, spoil tip -----------------------

func _coal_mine(mb: MB) -> void:
	yard(mb, Color(0.30, 0.29, 0.28))
	fence(mb, 2)
	_rails(mb, Vector3(0.35, 0, 1.95), Vector3(3.65, 0, 1.95), 0.08)
	for k in 4:
		var tx := 1.0 + k * 0.24
		mb.box(T(tx, 0.025, 1.95), Vector3(0.18, 0.1, 0.12), RUST, F_METAL)
		mb.blob(T(tx, 0.12, 1.95), Vector3(0.08, 0.03, 0.05), Color(0.1, 0.1, 0.11), 0.0, k)
	# headframe: lattice tower with twin sheaves, raked back stays
	var hf := Vector3(2.75, 0.0, 1.0)
	var blue := Color(0.22, 0.30, 0.42)
	lattice(mb, hf, 0.55, 0.26, 1.75, blue, 5)
	mb.box(T(hf.x, 1.75, hf.z), Vector3(0.36, 0.04, 0.36), blue, F_METAL)
	for s in [-1.0, 1.0]:
		beam(mb, hf + Vector3(-0.12, 1.72, s * 0.12), Vector3(1.6, 0.05, hf.z + s * 0.22), 0.04, blue)
	mb.box(T(hf.x, 0.0, hf.z), Vector3(0.5, 0.3, 0.5), BRICK, F_BRICK)
	for s in [-1.0, 1.0]:
		var wm := MB.new()
		wm.hcyl(Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), 0.2, 0.03, 18, Color(0.25, 0.25, 0.28), F_METAL)
		for k in 6:
			wm.box(Transform3D(Basis(Vector3(0, 0, 1), k * PI / 6), Vector3.ZERO).translated_local(Vector3(0, -0.19, 0)), Vector3(0.014, 0.38, 0.014), Color(0.55, 0.55, 0.56), F_METAL)
		_spinner(wm.commit(), Vector3(hf.x - 0.05, 1.92, hf.z + s * 0.09), Vector3(0, 0, 1), 3.2 * s)
		beam(mb, Vector3(hf.x - 0.2, 1.95, hf.z + s * 0.09), Vector3(1.45, 0.42, 1.0 + s * 0.08), 0.008, Color(0.12, 0.12, 0.12))
	# winding engine house with tall chimney
	var wh := T(1.0, 0, 1.0)
	mb.box(wh, Vector3(0.95, 0.55, 0.6), BRICK, F_BRICK)
	BuildingMesher._roof(mb, wh, 0.95, 0.6, 0.55, 0.22, ROOF, BRICK, F_TILES)
	for k in 3:
		BuildingMesher._win(mb, wh, Vector3(-0.3 + k * 0.3, 0.28, 0.3), Vector3(0, 0, 1), 0.12, 0.28)
		BuildingMesher._win(mb, wh, Vector3(-0.3 + k * 0.3, 0.28, -0.3), Vector3(0, 0, -1), 0.12, 0.28)
	chimney(mb, 0.35, 0.45, 1.5, 0.09, BRICK2)
	_emit(Vector3(0.35, 1.55, 0.45), Color(0.32, 0.31, 0.31), 16, 5.0, 0.45, 0.35)
	# screening plant on stilts, conveyor up from the shaft
	var sp := Vector3(2.75, 0.0, 2.38)
	var shc := Color(0.46, 0.44, 0.40)
	for cx in [-0.28, 0.28]:
		for cz in [-0.2, 0.2]:
			mb.box(T(sp.x + cx, 0, sp.z + cz), Vector3(0.05, 0.4, 0.05), STEEL, F_METAL)
	mb.box(T(sp.x, 0.4, sp.z), Vector3(0.7, 0.42, 0.5), shc, F_SHEET)
	BuildingMesher._roof(mb, T(sp.x, 0.4, sp.z), 0.7, 0.5, 0.42, 0.14, ROOF, shc, F_SHEET)
	for k in 3:
		BuildingMesher._win(mb, T(sp.x, 0.4, sp.z), Vector3(-0.2 + k * 0.2, 0.25, 0.25), Vector3(0, 0, 1), 0.08, 0.1)
	beam(mb, Vector3(hf.x, 0.6, hf.z + 0.25), Vector3(sp.x, 0.72, sp.z - 0.25), 0.09, Color(0.40, 0.38, 0.35), F_SHEET)
	mb.lathe(T(sp.x, 0.12, sp.z), [[0.05, 0.0], [0.2, 0.28]], 4, STEEL, F_METAL)
	# coal stockpile (output) and the spoil tip
	_stock(heap_mesh(0.45, 0.4, Color(0.11, 0.11, 0.12), 3), Vector3(3.5, 0.0, 2.5), C.Cargo.COAL, false)
	mb.lathe(T(0.55, 0.0, 2.35), [[0.5, 0.0], [0.42, 0.14], [0.3, 0.34], [0.14, 0.5], [0.0, 0.54]], 14, Color(0.20, 0.19, 0.19), F_GRAVEL)
	# pit-head offices by the gate
	var of := T(1.5, 0, 2.6)
	var ofc := Color(0.80, 0.75, 0.66)
	mb.box(of, Vector3(0.45, 0.22, 0.3), ofc, F_BRICK)
	BuildingMesher._roof(mb, of, 0.45, 0.3, 0.22, 0.1, ROOF, ofc)
	BuildingMesher._facades(mb, of, 0.225, 0.15, 0.0, 1, 0.2, 0.12, 0.05, 0.07, false)
	lamp(mb, 2.0, 1.6)
	lamp(mb, 3.4, 1.6)
	_emit(Vector3(hf.x, 0.4, hf.z), Color(0.75, 0.74, 0.72), 8, 3.0, 0.3, 0.15)

# --- Iron ore mine: terraced quarry, power shovel, crusher --------------------------

func _iron_mine(mb: MB) -> void:
	yard(mb, Color(0.46, 0.33, 0.26))
	fence(mb, 2)
	# terraced quarry hill of red rock, worked in benches
	var q := Vector3(1.05, 0, 1.0)
	var benches := [[0.95, 0.72, 0.0, 0.22], [0.74, 0.54, 0.22, 0.2], [0.5, 0.34, 0.42, 0.2]]
	for k in benches.size():
		var bn: Array = benches[k]
		var col := Color(0.58, 0.32, 0.22).lerp(Color(0.66, 0.42, 0.30), k * 0.3)
		var xf := Transform3D(Basis().scaled(Vector3(1.0, 1.0, 0.8)), q + Vector3(0, bn[2], 0))
		mb.lathe(xf, [[bn[0], 0.0], [bn[1], bn[3]], [0.0, bn[3] + 0.001]], 10, col, F_GRAVEL)
	for k in 6:
		var a := 0.4 + k * 0.5
		mb.blob(T(q.x + cos(a) * 0.98, 0.03, q.z + sin(a) * 0.8), Vector3(0.07, 0.05, 0.06), Color(0.55, 0.32, 0.24), 0.0, k)
	# power shovel facing the face: tracks fixed, house swings back and forth
	var sx := 2.15
	var sz := 1.55
	for s in [-1.0, 1.0]:
		mb.box(T(sx, 0.0, sz + s * 0.1, 0.0), Vector3(0.3, 0.06, 0.06), Color(0.15, 0.15, 0.16), F_METAL)
	var sm := MB.new()
	var yel := Color(0.85, 0.62, 0.12)
	sm.box(Transform3D(Basis(), Vector3(0.04, 0.0, 0)), Vector3(0.24, 0.1, 0.2), yel, F_METAL)
	sm.box(Transform3D(Basis(), Vector3(0.08, 0.1, 0)), Vector3(0.1, 0.08, 0.14), yel, F_METAL)
	sm.box(Transform3D(Basis(), Vector3(0.08, 0.12, 0.071)), Vector3(0.06, 0.04, 0.002), Color(0.2, 0.25, 0.3), F_WIN)
	beam(sm, Vector3(-0.04, 0.08, 0), Vector3(-0.36, 0.36, 0), 0.025, Color(0.25, 0.25, 0.27))
	beam(sm, Vector3(-0.2, 0.22, 0), Vector3(-0.34, 0.06, 0), 0.018, Color(0.25, 0.25, 0.27))
	sm.box(Transform3D(Basis(), Vector3(-0.36, 0.0, 0)), Vector3(0.08, 0.07, 0.08), Color(0.3, 0.3, 0.32), F_METAL)
	_spinner(sm.commit(), Vector3(sx, 0.06, sz), Vector3.UP, 0.9, 0.6, Basis(Vector3.UP, -0.5))
	# dump truck
	var dt := T(2.7, 0.0, 2.45, 0.4)
	mb.box(dt.translated_local(Vector3(0, 0.04, -0.12)), Vector3(0.17, 0.12, 0.08), Color(0.85, 0.65, 0.15), F_METAL)
	mb.box(dt.translated_local(Vector3(0, 0.06, 0.06)), Vector3(0.18, 0.1, 0.24), Color(0.8, 0.6, 0.12), F_METAL)
	mb.blob(dt.translated_local(Vector3(0, 0.16, 0.06)), Vector3(0.07, 0.03, 0.09), Color(0.55, 0.28, 0.18), 0.0, 4)
	for z in [-0.1, 0.1]:
		for s in [-1.0, 1.0]:
			mb.hcyl(dt.translated_local(Vector3(s * 0.095, 0.045, z)), 0.045, 0.04, 10, Color(0.1, 0.1, 0.11))
	# crusher house fed by an inclined conveyor from the quarry
	var cr := T(3.3, 0, 0.9)
	var crc := Color(0.60, 0.55, 0.50)
	mb.box(cr, Vector3(0.55, 0.65, 0.55), crc, F_SHEET)
	BuildingMesher._roof(mb, cr, 0.55, 0.55, 0.65, 0.12, ROOF, crc, F_SHEET)
	for k in 2:
		BuildingMesher._win(mb, cr, Vector3(-0.12 + k * 0.24, 0.45, 0.275), Vector3(0, 0, 1), 0.08, 0.12)
	beam(mb, Vector3(1.85, 0.3, 0.95), Vector3(3.02, 0.6, 0.9), 0.07, Color(0.38, 0.36, 0.34), F_SHEET)
	for k in 2:
		var p := Vector3(1.85, 0.3, 0.95).lerp(Vector3(3.02, 0.6, 0.9), (k + 1) / 3.0)
		mb.box(T(p.x, 0, p.z), Vector3(0.035, p.y, 0.035), STEEL, F_METAL)
	# ore bin over the loading road
	for s in [-1.0, 1.0]:
		mb.box(T(3.3 + s * 0.13, 0, 1.5), Vector3(0.04, 0.3, 0.04), STEEL, F_METAL)
	mb.lathe(T(3.3, 0.22, 1.5), [[0.04, 0.0], [0.18, 0.18], [0.18, 0.34], [0.0, 0.341]], 8, RUST, F_METAL)
	_stock(heap_mesh(0.45, 0.38, Color(0.56, 0.28, 0.18), 5), Vector3(3.4, 0.0, 2.4), C.Cargo.IRON_ORE, false)
	_emit(Vector3(3.3, 0.8, 0.9), Color(0.72, 0.55, 0.45), 10, 3.5, 0.4, 0.2)
	_emit(Vector3(1.7, 0.45, 1.4), Color(0.70, 0.50, 0.40), 6, 3.0, 0.5, 0.1)
	lamp(mb, 2.45, 1.1)
	lamp(mb, 3.7, 1.8)

# --- Forest: lumber camp in a clearing -----------------------------------------------

func _tree(mb: MB, x: float, z: float, s: float, kind: int) -> void:
	if kind == 0:
		mb.cyl(T(x, 0, z), 0.025 * s, 0.12 * s, 5, Color(0.34, 0.25, 0.17))
		for k in 4:
			Nature._cone(mb, Vector3(x, (0.07 + k * 0.1) * s, z), (0.2 - k * 0.035) * s, (0.2 - k * 0.04) * s, 8, Color(0.14, 0.28, 0.15).lightened(0.04 * k), k + int(x * 10))
	else:
		mb.cyl(T(x, 0, z), 0.03 * s, 0.2 * s, 6, Color(0.34, 0.25, 0.17))
		mb.blob(T(x, 0.32 * s, z), Vector3(0.19, 0.15, 0.19) * s, Color(0.25, 0.42, 0.16), 6.0, int(x * 13 + z * 7))
		mb.blob(T(x + 0.08 * s, 0.26 * s, z), Vector3(0.12, 0.1, 0.12) * s, Color(0.23, 0.40, 0.16), 6.0, int(x * 5 + z))

func _forest(mb: MB) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ind.id * 77 + 5
	mb.lathe(T(2.0, 0.0, 2.0), [[1.3, 0.006], [0.0, 0.01]], 16, Color(0.40, 0.33, 0.23), F_GRAVEL)
	for k in 44:
		var x := rng.randf_range(0.15, ind.w - 0.15)
		var z := rng.randf_range(0.15, ind.h - 0.15)
		if Vector2(x - 2.0, z - 2.0).length() < 1.4:
			continue
		_tree(mb, x, z, rng.randf_range(0.95, 1.5), rng.randi() % 2)
	for k in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.75, 1.2)
		mb.cyl(T(2.0 + cos(a) * r, 0, 2.0 + sin(a) * r), 0.035, 0.04, 6, Color(0.55, 0.42, 0.28), F_WOOD)
	for k in 2:
		mb.hcyl(T(2.75 + k * 0.1, 0.035, 1.3 + k * 0.25, 0.4 + k), 0.035, 0.6, 7, Color(0.40, 0.30, 0.2))
	# log cabin with smoking stove pipe, and a bunkhouse
	var cb := T(1.35, 0, 1.45, 0.2)
	var logc := Color(0.48, 0.34, 0.22)
	mb.box(cb, Vector3(0.48, 0.24, 0.36), logc, F_WOOD)
	BuildingMesher._roof(mb, cb, 0.48, 0.36, 0.24, 0.16, Color(0.30, 0.24, 0.20), logc, F_WOOD)
	BuildingMesher._win(mb, cb, Vector3(-0.12, 0.13, 0.18), Vector3(0, 0, 1), 0.07, 0.07)
	BuildingMesher._door(mb, cb, Vector3(0.1, 0, 0.18), Vector3(0, 0, 1), 0.06, 0.14, Color(0.3, 0.2, 0.12), false)
	mb.box(cb.translated_local(Vector3(0.18, 0.24, -0.08)), Vector3(0.05, 0.2, 0.05), Color(0.5, 0.48, 0.45), F_BRICK)
	_emit(cb * Vector3(0.18, 0.48, -0.08), Color(0.75, 0.75, 0.76), 6, 4.0, 0.25, 0.18, true)
	var bh := T(1.1, 0, 2.45, -0.15)
	mb.box(bh, Vector3(0.36, 0.2, 0.3), Color(0.44, 0.32, 0.21), F_WOOD)
	BuildingMesher._roof(mb, bh, 0.36, 0.3, 0.2, 0.12, Color(0.28, 0.30, 0.28), Color(0.44, 0.32, 0.21), F_SHEET)
	BuildingMesher._win(mb, bh, Vector3(0.0, 0.11, 0.15), Vector3(0, 0, 1), 0.07, 0.06)
	# log decks (output timber)
	var logs := MB.new()
	for row in 4:
		for k in 6 - row:
			logs.hcyl(Transform3D(Basis(), Vector3(0, 0.045 + row * 0.08, -0.22 + k * 0.085 + row * 0.04)), 0.045, 0.75, 8, Color(0.62, 0.46, 0.30).darkened(0.05 * (k % 2)))
	var logs_mesh := logs.commit()
	_stock(logs_mesh, Vector3(2.6, 0, 2.25), C.Cargo.TIMBER, false, PI * 0.5)
	_stock(logs_mesh, Vector3(2.15, 0, 2.8), C.Cargo.TIMBER, false, 0.1)
	# slewing log loader
	mb.cyl(T(2.05, 0, 1.75), 0.06, 0.1, 8, Color(0.25, 0.25, 0.27), F_METAL)
	var cm := MB.new()
	cm.box(Transform3D(Basis(), Vector3.ZERO), Vector3(0.14, 0.12, 0.14), Color(0.85, 0.62, 0.12), F_METAL)
	beam(cm, Vector3(0, 0.1, 0), Vector3(0.0, 0.55, 0.45), 0.03, Color(0.85, 0.62, 0.12))
	beam(cm, Vector3(0, 0.55, 0.45), Vector3(0.0, 0.25, 0.55), 0.008, Color(0.1, 0.1, 0.1))
	cm.box(Transform3D(Basis(), Vector3(0, 0.2, 0.55)), Vector3(0.08, 0.05, 0.05), Color(0.25, 0.25, 0.27), F_METAL)
	_spinner(cm.commit(), Vector3(2.05, 0.1, 1.75), Vector3.UP, 0.7, 1.1, Basis(Vector3.UP, 0.6))
	# timber truck waiting
	var tt := T(3.0, 0, 1.8, 0.3)
	mb.box(tt.translated_local(Vector3(0, 0.05, -0.2)), Vector3(0.14, 0.12, 0.12), Color(0.25, 0.40, 0.30), F_METAL)
	mb.box(tt.translated_local(Vector3(0, 0.05, 0.08)), Vector3(0.14, 0.03, 0.42), Color(0.2, 0.2, 0.2), F_METAL)
	for k in 3:
		mb.hcyl(Transform3D(tt.basis * Basis(Vector3.UP, PI * 0.5), tt * Vector3(-0.035 + k * 0.035, 0.11, 0.08)), 0.03, 0.4, 7, Color(0.6, 0.45, 0.3))
	for z in [-0.2, 0.0, 0.2]:
		for s in [-1.0, 1.0]:
			mb.hcyl(tt.translated_local(Vector3(s * 0.07, 0.04, z)), 0.038, 0.03, 8, Color(0.1, 0.1, 0.11))
	lamp(mb, 1.65, 2.0)

# --- Sawmill: timber mill shed, log pond, burner, lumber stacks ---------------------

func _sawmill(mb: MB) -> void:
	yard(mb, Color(0.50, 0.44, 0.34))
	fence(mb, 2)
	mb.blob(T(2.65, 0.0, 1.75), Vector3(0.3, 0.04, 0.2), Color(0.80, 0.68, 0.45), F_GRAVEL, 3)
	# main mill: long timber-clad shed with a clerestory
	var ml := T(1.55, 0, 0.95)
	var wood := Color(0.50, 0.36, 0.24)
	var metal_roof := Color(0.34, 0.35, 0.37)
	mb.box(ml, Vector3(2.2, 0.5, 0.85), wood, F_WOOD)
	BuildingMesher._roof(mb, ml, 2.2, 0.85, 0.5, 0.2, metal_roof, wood, F_SHEET)
	var cl := ml.translated_local(Vector3(0, 0.62, 0))
	mb.box(cl, Vector3(1.6, 0.12, 0.22), wood, F_WOOD)
	BuildingMesher._roof(mb, cl, 1.6, 0.22, 0.12, 0.06, metal_roof, wood, F_SHEET)
	for k in 6:
		BuildingMesher._win(mb, ml, Vector3(-0.85 + k * 0.34, 0.28, 0.425), Vector3(0, 0, 1), 0.14, 0.16)
		BuildingMesher._win(mb, cl, Vector3(-0.6 + k * 0.24, 0.06, 0.11), Vector3(0, 0, 1), 0.12, 0.05)
	# open saw bay, glowing while working
	mb.box(ml.translated_local(Vector3(1.105, 0.0, 0)), Vector3(0.01, 0.36, 0.4), Color(1.0, 0.75, 0.45), F_GLOW)
	# log pond with floating logs and a chain conveyor up into the mill
	var lp := Vector3(0.75, 0, 2.25)
	mb.cyl(T(lp.x, 0.0, lp.z), 0.64, 0.03, 16, Color(0.42, 0.36, 0.28), F_WOOD, -1.0, false)
	mb.lathe(T(lp.x, 0.0, lp.z), [[0.62, 0.02], [0.0, 0.022]], 16, Color(0.15, 0.25, 0.27), F_METAL)
	var rng := RandomNumberGenerator.new()
	rng.seed = ind.id * 31
	for k in 7:
		mb.hcyl(T(lp.x + rng.randf_range(-0.35, 0.35), 0.03, lp.z + rng.randf_range(-0.3, 0.3), rng.randf() * PI), 0.03, 0.4, 7, Color(0.5, 0.38, 0.26))
	beam(mb, Vector3(1.05, 0.03, 1.95), Vector3(1.05, 0.3, 1.42), 0.08, Color(0.30, 0.30, 0.32))
	# log deck (input timber)
	var logs := MB.new()
	for row in 3:
		for k in 5 - row:
			logs.hcyl(Transform3D(Basis(), Vector3(0, 0.045 + row * 0.08, -0.18 + k * 0.085 + row * 0.04)), 0.045, 0.7, 8, Color(0.58, 0.43, 0.28))
	_stock(logs.commit(), Vector3(1.9, 0, 2.35), C.Cargo.TIMBER, true, PI * 0.5)
	# sticker-stacked sawn lumber (output goods)
	var lm := MB.new()
	for k in 3:
		var sx := -0.25 + k * 0.25
		for layer in 5:
			lm.box(Transform3D(Basis(), Vector3(sx, layer * 0.045, 0)), Vector3(0.2, 0.035, 0.5), Color(0.86, 0.72, 0.50).darkened(layer % 2 * 0.06), F_WOOD)
			lm.box(Transform3D(Basis(), Vector3(sx, layer * 0.045 + 0.035, 0)), Vector3(0.2, 0.01, 0.03), Color(0.4, 0.3, 0.2))
	_stock(lm.commit(), Vector3(3.15, 0, 2.3), C.Cargo.GOODS, false)
	# wigwam sawdust burner, glowing at the top and the door while working
	var bx := Vector3(3.45, 0, 0.8)
	mb.lathe(T(bx.x, 0, bx.z), [[0.32, 0.0], [0.32, 0.12], [0.12, 0.8], [0.1, 0.86]], 14, Color(0.36, 0.26, 0.20), F_METAL)
	mb.lathe(T(bx.x, 0.86, bx.z), [[0.1, 0.0], [0.08, 0.06], [0.0, 0.08]], 10, Color(0.85, 0.35, 0.12), F_GLOW)
	mb.box(T(bx.x, 0.02, bx.z + 0.3), Vector3(0.12, 0.08, 0.025), Color(1.0, 0.45, 0.12), F_GLOW)
	beam(mb, Vector3(2.65, 0.45, 1.0), Vector3(bx.x - 0.15, 0.62, bx.z), 0.05, Color(0.30, 0.30, 0.32))
	_emit(Vector3(bx.x, 1.0, bx.z), Color(0.48, 0.46, 0.45), 18, 5.0, 0.55, 0.35)
	# dust cyclone on the roof
	mb.cyl(T(0.85, 0.72, 0.95), 0.07, 0.14, 10, Color(0.62, 0.62, 0.62), F_METAL)
	mb.lathe(T(0.85, 0.6, 0.95), [[0.0, 0.0], [0.07, 0.12]], 10, Color(0.62, 0.62, 0.62), F_METAL)
	_emit(Vector3(0.85, 0.9, 0.95), Color(0.9, 0.86, 0.78), 8, 3.0, 0.3, 0.2)
	lamp(mb, 2.6, 2.0)
	lamp(mb, 0.3, 1.55)

# --- Steel mill: blast furnace, stoves, gas holder, rolling halls --------------------

func _steel(mb: MB) -> void:
	yard(mb, Color(0.34, 0.33, 0.33))
	fence(mb, 2)
	_rails(mb, Vector3(0.2, 0, 2.05), Vector3(4.8, 0, 2.05), 0.15)
	# torpedo ladle car with a glowing charge
	mb.box(T(1.3, 0.04, 2.05), Vector3(0.36, 0.05, 0.2), Color(0.15, 0.15, 0.16), F_METAL)
	mb.lathe(T(1.3, 0.09, 2.05), [[0.09, 0.0], [0.13, 0.08], [0.12, 0.16]], 10, Color(0.25, 0.22, 0.20), F_METAL)
	mb.cyl(T(1.3, 0.25, 2.05), 0.105, 0.004, 10, Color(1.0, 0.5, 0.15), F_GLOW)
	# blast furnace: hearth house, bosh, stack, top with uptakes
	var bf := Vector3(1.15, 0, 1.1)
	mb.box(T(bf.x, 0, bf.z), Vector3(0.9, 0.3, 0.8), Color(0.40, 0.36, 0.34), F_SHEET)
	mb.lathe(T(bf.x, 0.3, bf.z), [[0.25, 0.0], [0.29, 0.28], [0.22, 1.05], [0.16, 1.38], [0.13, 1.45], [0.0, 1.46]], 14, RUST, F_METAL)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		beam(mb, Vector3(bf.x + cos(a) * 0.14, 1.72, bf.z + sin(a) * 0.14), Vector3(bf.x + cos(a) * 0.08, 2.15, bf.z + sin(a) * 0.08), 0.05, Color(0.42, 0.40, 0.38))
	mb.cyl(T(bf.x, 2.12, bf.z), 0.12, 0.08, 10, Color(0.42, 0.40, 0.38), F_METAL)
	# work platform rings
	mb.cyl(T(bf.x, 1.05, bf.z), 0.42, 0.02, 14, STEEL, F_METAL)
	mb.cyl(T(bf.x, 1.62, bf.z), 0.3, 0.02, 14, STEEL, F_METAL)
	# downcomer to the dust catcher
	beam(mb, Vector3(bf.x, 2.12, bf.z), Vector3(bf.x - 0.7, 1.3, bf.z + 0.55), 0.07, Color(0.42, 0.40, 0.38))
	mb.cyl(T(bf.x - 0.7, 0.3, bf.z + 0.55), 0.13, 1.0, 12, Color(0.45, 0.42, 0.40), F_METAL)
	mb.lathe(T(bf.x - 0.7, 0.05, bf.z + 0.55), [[0.0, 0.0], [0.13, 0.25]], 12, Color(0.45, 0.42, 0.40), F_METAL)
	for s in [-1.0, 1.0]:
		mb.box(T(bf.x - 0.7 + s * 0.1, 0, bf.z + 0.55), Vector3(0.03, 0.32, 0.03), STEEL, F_METAL)
	# skip incline up to the furnace top
	var sk0 := Vector3(bf.x + 1.25, 0.05, bf.z + 0.45)
	var sk1 := Vector3(bf.x + 0.12, 1.95, bf.z + 0.05)
	for s in [-0.05, 0.05]:
		beam(mb, sk0 + Vector3(0, 0, s), sk1 + Vector3(0, 0, s), 0.035, Color(0.30, 0.32, 0.36))
	for k in 5:
		var p := sk0.lerp(sk1, (k + 1) / 6.0)
		mb.box(T(p.x, 0, p.z), Vector3(0.03, p.y, 0.03), STEEL, F_METAL)
	# cast house glow at the tap hole, iron runner
	mb.box(T(bf.x, 0.03, bf.z + 0.405), Vector3(0.26, 0.18, 0.01), Color(1.0, 0.42, 0.1), F_GLOW)
	mb.box(T(bf.x, 0.0, bf.z + 0.62), Vector3(0.06, 0.015, 0.42), Color(1.0, 0.5, 0.15), F_GLOW)
	_emit(Vector3(bf.x, 2.25, bf.z), Color(0.74, 0.70, 0.66), 14, 3.5, 0.45, 0.3)
	_emit(Vector3(bf.x, 0.4, bf.z + 0.5), Color(0.85, 0.62, 0.42), 8, 2.0, 0.3, 0.3)
	# hot-blast stoves and the bustle main
	for k in 3:
		var sx := 2.15 + k * 0.38
		mb.lathe(T(sx, 0, 0.55), [[0.16, 0.0], [0.16, 1.25], [0.12, 1.38], [0.0, 1.42]], 12, Color(0.50, 0.50, 0.52), F_METAL)
		mb.cyl(T(sx, 1.0, 0.55), 0.165, 0.03, 12, RUST, F_METAL)
	beam(mb, Vector3(2.15, 0.9, 0.75), Vector3(bf.x + 0.3, 0.9, bf.z - 0.15), 0.06, Color(0.42, 0.40, 0.38))
	beam(mb, Vector3(2.15, 0.9, 0.75), Vector3(2.91, 0.9, 0.75), 0.06, Color(0.42, 0.40, 0.38))
	# gas holder
	mb.cyl(T(4.3, 0, 0.75), 0.48, 0.95, 18, Color(0.40, 0.46, 0.44), F_METAL)
	mb.lathe(T(4.3, 0.95, 0.75), [[0.48, 0.0], [0.0, 0.1]], 18, Color(0.36, 0.42, 0.40), F_METAL)
	for k in 9:
		var a2 := TAU * k / 9.0
		mb.box(T(4.3 + cos(a2) * 0.49, 0, 0.75 + sin(a2) * 0.49), Vector3(0.03, 1.0, 0.03), STEEL, F_METAL)
	# rolling mill halls
	var rm := T(3.3, 0, 3.15)
	sawtooth(mb, rm, 2.8, 1.25, 0.5, 7, Color(0.55, 0.52, 0.48), F_SHEET)
	for k in 5:
		BuildingMesher._win(mb, rm, Vector3(-1.1 + k * 0.55, 0.25, -0.625), Vector3(0, 0, -1), 0.2, 0.14, BuildingMesher.FRAME, null, F_SHOP)
	mb.box(T(4.705, 0.0, 3.15), Vector3(0.01, 0.32, 0.4), Color(1.0, 0.45, 0.12), F_GLOW)
	chimney(mb, 3.35, 1.4, 2.4, 0.12, BRICK2)
	chimney(mb, 3.75, 1.6, 2.1, 0.11, BRICK2)
	_emit(Vector3(3.35, 2.45, 1.4), Color(0.30, 0.28, 0.28), 24, 6.0, 0.75, 0.4)
	_emit(Vector3(3.75, 2.15, 1.6), Color(0.36, 0.34, 0.33), 20, 6.0, 0.65, 0.4)
	# stockyards: ore and coal in, coils out
	_stock(heap_mesh(0.42, 0.34, Color(0.56, 0.28, 0.18), 7), Vector3(0.5, 0, 3.3), C.Cargo.IRON_ORE, true)
	_stock(heap_mesh(0.38, 0.3, Color(0.11, 0.11, 0.12), 9), Vector3(1.35, 0, 3.4), C.Cargo.COAL, true)
	var coils := MB.new()
	for k in 6:
		coils.hcyl(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.3 + (k % 3) * 0.3, 0.09 + (k / 3) * 0.17, 0)), 0.085, 0.12, 12, Color(0.62, 0.66, 0.72), F_METAL)
	_stock(coils.commit(), Vector3(4.3, 0, 1.6), C.Cargo.STEEL, false)
	lamp(mb, 1.9, 1.9)
	lamp(mb, 3.0, 2.3)
	lamp(mb, 0.4, 2.6)

# --- Goods factory: sawtooth halls, office with clock tower, water tower -------------

func _factory(mb: MB) -> void:
	yard(mb, Color(0.56, 0.54, 0.50), F_PAVING)
	fence(mb, 2)
	var hall := T(1.55, 0, 1.55)
	sawtooth(mb, hall, 2.6, 1.9, 0.52, 6, BRICK)
	for k in 7:
		BuildingMesher._win(mb, hall, Vector3(-1.1 + k * 0.366, 0.26, 0.95), Vector3(0, 0, 1), 0.18, 0.22)
	for k in 5:
		BuildingMesher._win(mb, hall, Vector3(1.3, 0.26, -0.75 + k * 0.37), Vector3(1, 0, 0), 0.16, 0.22)
		BuildingMesher._win(mb, hall, Vector3(-1.3, 0.26, -0.75 + k * 0.37), Vector3(-1, 0, 0), 0.16, 0.22)
	# office block with a clock tower
	var ob := T(3.45, 0, 0.75)
	var stone := Color(0.80, 0.74, 0.64)
	mb.box(ob, Vector3(0.8, 0.6, 0.6), stone, F_BRICK)
	mb.box(ob.translated_local(Vector3(0, 0.6, 0)), Vector3(0.84, 0.04, 0.64), Color(0.88, 0.85, 0.78))
	BuildingMesher._facades(mb, ob, 0.4, 0.3, 0.0, 3, 0.19, 0.14, 0.06, 0.1, true)
	BuildingMesher._door(mb, ob, Vector3(0, 0, 0.3), Vector3(0, 0, 1), 0.1, 0.16, Color(0.25, 0.2, 0.15))
	var ct := ob.translated_local(Vector3(0, 0.64, 0))
	mb.box(ct, Vector3(0.2, 0.42, 0.2), stone, F_BRICK)
	mb.lathe(ct.translated_local(Vector3(0, 0.42, 0)), [[0.15, 0.0], [0.0, 0.22]], 4, Color(0.30, 0.42, 0.38), F_METAL)
	for s in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]:
		var cf: Vector3 = ct * (s * 0.1 + Vector3(0, 0.3, 0))
		var bs := Basis.looking_at(-(ct.basis * s), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
		mb.cyl(Transform3D(bs, cf), 0.065, 0.008, 14, Color(0.95, 0.93, 0.85), F_LAMP)
	# riveted water tower
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			beam(mb, Vector3(0.45 + cx * 0.16, 0, 3.35 + cz * 0.16), Vector3(0.45 + cx * 0.1, 0.9, 3.35 + cz * 0.1), 0.03, STEEL)
	mb.cyl(T(0.45, 0.9, 3.35), 0.24, 0.3, 14, Color(0.62, 0.64, 0.66), F_METAL)
	mb.lathe(T(0.45, 1.2, 3.35), [[0.25, 0.0], [0.0, 0.14]], 14, Color(0.40, 0.42, 0.45), F_METAL)
	chimney(mb, 2.95, 2.85, 1.9, 0.1, BRICK2)
	_emit(Vector3(2.95, 1.95, 2.85), Color(0.40, 0.39, 0.39), 18, 5.0, 0.55, 0.35)
	# loading dock with crates (goods out); steel beams in
	mb.box(T(1.5, 0, 2.75), Vector3(2.1, 0.08, 0.4), CONC, F_PAVING)
	var crates := MB.new()
	for k in 8:
		crates.box(Transform3D(Basis(), Vector3(-0.35 + (k % 4) * 0.22, (k / 4) * 0.16, 0)), Vector3(0.18, 0.15, 0.18), Color(0.78, 0.58, 0.35).darkened((k % 3) * 0.06), F_WOOD)
	_stock(crates.commit(), Vector3(1.2, 0.08, 2.75), C.Cargo.GOODS, false)
	var beams := MB.new()
	for k in 5:
		beams.box(Transform3D(Basis(), Vector3(0, k * 0.04, -0.12 + (k % 2) * 0.03)), Vector3(0.7, 0.035, 0.05), Color(0.42, 0.45, 0.50), F_METAL)
		beams.box(Transform3D(Basis(), Vector3(0, k * 0.04, 0.12 - (k % 2) * 0.03)), Vector3(0.7, 0.035, 0.05), Color(0.42, 0.45, 0.50), F_METAL)
	_stock(beams.commit(), Vector3(1.9, 0, 3.45), C.Cargo.STEEL, true)
	# lorry parked by the office
	var lr := T(3.45, 0, 2.1)
	mb.box(lr.translated_local(Vector3(0, 0.05, -0.2)), Vector3(0.15, 0.13, 0.12), Color(0.2, 0.35, 0.6), F_METAL)
	mb.box(lr.translated_local(Vector3(0, 0.05, -0.135)), Vector3(0.12, 0.05, 0.002), Color(0.2, 0.25, 0.3), F_WIN)
	mb.box(lr.translated_local(Vector3(0, 0.05, 0.08)), Vector3(0.16, 0.18, 0.4), Color(0.86, 0.82, 0.72), F_METAL)
	for z in [-0.2, 0.15]:
		for s in [-1.0, 1.0]:
			mb.hcyl(lr.translated_local(Vector3(s * 0.075, 0.04, z)), 0.038, 0.03, 8, Color(0.1, 0.1, 0.11))
	lamp(mb, 3.0, 1.5)
	lamp(mb, 2.9, 3.4)

# --- Power station: cooling towers, turbine hall, chimneys, switchyard ---------------

func _power(mb: MB) -> void:
	yard(mb, Color(0.50, 0.50, 0.48), F_PAVING)
	fence(mb, 2)
	for ct in [[0.85, 0.95], [0.85, 2.75]]:
		var cx: float = ct[0]
		var cz: float = ct[1]
		var rings := [[0.74, 0.0], [0.64, 0.3], [0.52, 0.75], [0.47, 1.1], [0.49, 1.4], [0.55, 1.65]]
		for k in rings.size() - 1:
			var stain := 1.0 - 0.1 * float(k) / rings.size()
			mb.lathe(T(cx, 0.12, cz), [rings[k], rings[k + 1]], 20, Color(0.80 * stain, 0.78 * stain, 0.74 * stain), F_PAVING)
		mb.lathe(T(cx, 1.77, cz), [[0.55, 0.0], [0.0, -0.4]], 20, Color(0.22, 0.22, 0.22))
		for k in 14:
			var a := TAU * k / 14.0
			beam(mb, Vector3(cx + cos(a) * 0.74, 0.0, cz + sin(a) * 0.74), Vector3(cx + cos(a + 0.2) * 0.74, 0.13, cz + sin(a + 0.2) * 0.74), 0.03, Color(0.7, 0.68, 0.64), F_PAVING)
		_emit(Vector3(cx, 1.85, cz), Color(0.96, 0.96, 0.98), 34, 6.0, 1.4, 0.55)
	# boiler house and turbine hall
	var bh := T(2.55, 0, 1.25)
	mb.box(bh, Vector3(0.9, 1.15, 0.9), BRICK, F_BRICK)
	mb.box(bh.translated_local(Vector3(0, 1.15, 0)), Vector3(0.94, 0.04, 0.94), Color(0.42, 0.40, 0.38))
	for k in 3:
		BuildingMesher._win(mb, bh, Vector3(-0.3 + k * 0.3, 0.6, 0.45), Vector3(0, 0, 1), 0.1, 0.7)
		BuildingMesher._win(mb, bh, Vector3(0.45, 0.6, -0.3 + k * 0.3), Vector3(1, 0, 0), 0.1, 0.7)
		BuildingMesher._win(mb, bh, Vector3(-0.45, 0.6, -0.3 + k * 0.3), Vector3(-1, 0, 0), 0.1, 0.7)
	var th := T(2.55, 0, 2.55)
	var thc := BRICK.lightened(0.05)
	mb.box(th, Vector3(0.9, 0.72, 1.6), thc, F_BRICK)
	BuildingMesher._roof(mb, Transform3D(th.basis * Basis(Vector3.UP, PI * 0.5), th.origin), 1.6, 0.9, 0.72, 0.18, ROOF, thc, F_SHEET)
	for k in 5:
		BuildingMesher._win(mb, th, Vector3(0.45, 0.38, -0.64 + k * 0.32), Vector3(1, 0, 0), 0.12, 0.48)
		BuildingMesher._win(mb, th, Vector3(-0.45, 0.38, -0.64 + k * 0.32), Vector3(-1, 0, 0), 0.12, 0.48)
	for c2 in [[3.35, 0.55], [3.65, 0.95]]:
		var x2: float = c2[0]
		var z2: float = c2[1]
		chimney(mb, x2, z2, 3.1, 0.14, Color(0.62, 0.60, 0.58))
		mb.box(T(x2, 3.1, z2), Vector3(0.04, 0.04, 0.04), Color(1, 0.15, 0.1), F_ALWAYS)
		_emit(Vector3(x2, 3.2, z2), Color(0.38, 0.37, 0.37), 22, 6.0, 0.65, 0.4)
	# coal stockpile (input) and conveyor gantry into the boiler house
	_stock(heap_mesh(0.5, 0.4, Color(0.11, 0.11, 0.12), 11), Vector3(3.45, 0, 3.4), C.Cargo.COAL, true)
	var cv0 := Vector3(3.3, 0.12, 3.0)
	var cv1 := Vector3(3.0, 1.0, 1.5)
	beam(mb, cv0, cv1, 0.08, Color(0.40, 0.40, 0.42), F_SHEET)
	for k in 3:
		var p := cv0.lerp(cv1, (k + 1) / 4.0)
		mb.box(T(p.x, 0, p.z), Vector3(0.04, p.y, 0.04), STEEL, F_METAL)
	# switchyard: transformers, gantries, insulators
	for k in 3:
		var tx := 1.85 + k * 0.3
		mb.box(T(tx, 0, 0.35), Vector3(0.2, 0.18, 0.16), Color(0.42, 0.46, 0.48), F_METAL)
		for f in 4:
			mb.box(T(tx - 0.09 + f * 0.06, 0.02, 0.44), Vector3(0.008, 0.14, 0.03), Color(0.36, 0.40, 0.42), F_METAL)
		for s in 3:
			mb.cyl(T(tx - 0.06 + s * 0.06, 0.18, 0.35), 0.012, 0.1, 6, Color(0.55, 0.35, 0.25))
	lattice(mb, Vector3(2.15, 0, 0.12), 0.12, 0.08, 0.7, STEEL, 2)
	lattice(mb, Vector3(1.65, 0, 0.12), 0.12, 0.08, 0.7, STEEL, 2)
	beam(mb, Vector3(1.65, 0.7, 0.12), Vector3(2.15, 0.7, 0.12), 0.02, STEEL)
	lamp(mb, 1.75, 1.85)
	lamp(mb, 3.5, 2.2)
