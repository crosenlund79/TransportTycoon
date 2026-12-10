class_name IndustryView
extends Node3D
## Procedural 3D model of one industry, with smoke/steam emitters and moving
## parts that run only while the industry is working.

static var _smoke_mat: ShaderMaterial
static var _smoke_mesh: QuadMesh

var world: World
var ind: Industry
var emitters: Array = []
var spinners: Array = []
var glow: Array = []
var _was_working := false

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
	pm.spread = 12.0
	pm.initial_velocity_min = rise * 0.7
	pm.initial_velocity_max = rise
	pm.gravity = Vector3(0.12, 0.02, 0.05)
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	pm.scale_min = size * 0.7
	pm.scale_max = size
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, 0.75))
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _smoke_mesh
	p.material_override = _smoke_mat
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 8, 6))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

func setup(w: World, i: Industry, mat: Material) -> void:
	world = w
	ind = i
	var map := w.map
	var base_y := map.corner(i.x, i.y, 0) * C.H_STEP
	position = Vector3(i.x, base_y, i.y)
	var mb := MB.new()
	match i.type:
		C.Ind.COAL_MINE: _mine(mb, false)
		C.Ind.IRON_MINE: _mine(mb, true)
		C.Ind.FOREST: _forest(mb)
		C.Ind.SAWMILL: _sawmill(mb)
		C.Ind.STEEL_MILL: _steel(mb)
		C.Ind.FACTORY: _factory(mb)
		C.Ind.POWER: _power(mb)
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit()
	mi.material_override = mat
	add_child(mi)
	for s in spinners:
		var node: MeshInstance3D = s.node
		node.material_override = mat
		add_child(node)

func _process(dt: float) -> void:
	var on := ind.working
	if on != _was_working:
		_was_working = on
		for e in emitters:
			e.emitting = on or e.get_meta("always", false)
	if on:
		for s in spinners:
			s.node.rotate_object_local(s.axis, s.speed * dt)

func _emit(pos: Vector3, color: Color, amount := 18, lifetime := 4.0, size := 0.45, rise := 0.35, always := false) -> void:
	var e := make_emitter(color, amount, lifetime, size, rise)
	e.position = pos
	e.emitting = always
	e.set_meta("always", always)
	add_child(e)
	emitters.append(e)

func _spinner(mesh: ArrayMesh, pos: Vector3, axis: Vector3, speed: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	spinners.append({"node": mi, "axis": axis, "speed": speed})

static func T(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))

func _pad(mb: MB, col: Color) -> void:
	mb.box(T(ind.w * 0.5, 0, ind.h * 0.5), Vector3(ind.w - 0.1, 0.03, ind.h - 0.1), col)

func _heap(mb: MB, x: float, z: float, r: float, h: float, col: Color) -> void:
	mb.lathe(T(x, 0, z), [[r, 0.0], [r * 0.75, h * 0.55], [r * 0.3, h * 0.9], [0.0, h]], 9, col)

func _mine(mb: MB, ore: bool) -> void:
	var ground := Color(0.35, 0.32, 0.30) if not ore else Color(0.50, 0.38, 0.30)
	_pad(mb, ground)
	var heap := Color(0.13, 0.13, 0.14) if not ore else Color(0.62, 0.30, 0.20)
	var brick := Color(0.62, 0.36, 0.28) if not ore else Color(0.70, 0.64, 0.55)
	# Winding house
	mb.box(T(0.9, 0.03, 0.75), Vector3(1.2, 0.5, 0.8), brick)
	mb.gable(T(0.9, 0.03, 0.75), 1.3, 0.9, 0.5, 0.25, Color(0.3, 0.3, 0.33), brick)
	for k in 3:
		mb.box(T(0.5 + k * 0.4, 0.25, 1.155), Vector3(0.12, 0.16, 0.01), Color(0.95, 0.8, 0.5), 1.0)
	# Headframe (A-frame)
	var hx := 2.3
	var hz := 1.2
	var steel := Color(0.45, 0.25, 0.20) if not ore else Color(0.3, 0.35, 0.4)
	for side in [-1, 1]:
		var leg := Transform3D(Basis(Vector3(0, 0, 1), side * 0.18), Vector3(hx + side * 0.25, 0.03, hz))
		mb.box(leg, Vector3(0.07, 1.5, 0.07), steel)
		var leg2 := Transform3D(Basis(Vector3(0, 0, 1), side * 0.18), Vector3(hx + side * 0.25, 0.03, hz + 0.35))
		mb.box(leg2, Vector3(0.07, 1.5, 0.07), steel)
	for yy in [0.45, 0.9, 1.3]:
		mb.box(T(hx, yy, hz + 0.17), Vector3(0.5, 0.04, 0.4), steel)
	# Strut back to winding house
	var strut := Transform3D(Basis(Vector3(0, 0, 1), 0.9), Vector3(hx - 0.6, 0.4, hz + 0.17))
	mb.box(strut, Vector3(0.06, 1.2, 0.06), steel)
	# Spinning winding wheel
	var wm := MB.new()
	wm.hcyl(Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), 0.28, 0.05, 14, Color(0.25, 0.25, 0.28))
	for s in 4:
		wm.box(Transform3D(Basis(Vector3(0, 0, 1), s * PI / 4), Vector3(0, -0.26, 0)), Vector3(0.03, 0.52, 0.06), Color(0.5, 0.5, 0.5))
	_spinner(wm.commit(), Vector3(hx, 1.55, hz + 0.17), Vector3(0, 0, 1), 3.0)
	# Heaps and conveyor
	_heap(mb, 3.3, 2.3, 0.55, 0.55, heap)
	_heap(mb, 2.5, 2.5, 0.4, 0.4, heap)
	if ore:
		# Open pit terraces
		mb.box(T(0.9, -0.02, 2.2), Vector3(1.3, 0.06, 1.0), Color(0.45, 0.30, 0.22))
		mb.box(T(0.9, -0.04, 2.2), Vector3(0.9, 0.08, 0.6), Color(0.38, 0.24, 0.18), 0.0, false, Color(0.40, 0.22, 0.16))
	else:
		mb.box(T(0.6, 0.03, 2.3), Vector3(0.9, 0.35, 0.6), Color(0.4, 0.4, 0.42))
		mb.cyl(T(0.3, 0.03, 2.1), 0.07, 1.1, 8, Color(0.55, 0.35, 0.3))
		_emit(Vector3(0.3, 1.2, 2.1), Color(0.35, 0.35, 0.36), 14, 4.5, 0.35, 0.3)
	var conv := Transform3D(Basis(Vector3(1, 0, 0), -0.5) * Basis(Vector3.UP, 0.0), Vector3(2.9, 0.3, 1.8))
	mb.box(conv, Vector3(0.15, 0.06, 1.0), Color(0.3, 0.3, 0.3))
	# Mine carts on rails
	for k in 3:
		mb.box(T(1.4 + k * 0.28, 0.06, 1.75), Vector3(0.2, 0.12, 0.14), Color(0.3, 0.3, 0.32), 0.0, false, heap)
	_emit(Vector3(hx, 0.5, hz), Color(0.55, 0.52, 0.5), 8, 3.0, 0.3, 0.15)

func _tree(mb: MB, x: float, z: float, s: float) -> void:
	mb.cyl(T(x, 0, z), 0.03 * s, 0.14 * s, 5, Color(0.36, 0.25, 0.16))
	mb.lathe(T(x, 0.09 * s, z), [[0.18 * s, 0.0], [0.0, 0.22 * s]], 7, Color(0.14, 0.31, 0.15), 6.0)
	mb.lathe(T(x, 0.21 * s, z), [[0.13 * s, 0.0], [0.0, 0.2 * s]], 7, Color(0.16, 0.34, 0.16), 6.0)

func _forest(mb: MB) -> void:
	_pad(mb, Color(0.30, 0.36, 0.20))
	var rng := RandomNumberGenerator.new()
	rng.seed = ind.id * 77
	for k in 26:
		var x := rng.randf_range(0.2, ind.w - 0.2)
		var z := rng.randf_range(0.2, ind.h - 0.2)
		if x > 1.0 and x < 3.2 and z > 1.0 and z < 3.0:
			continue
		_tree(mb, x, z, rng.randf_range(0.9, 1.4))
	# Clearing with cabin, log stacks and a loader crane
	mb.box(T(1.5, 0.03, 1.4), Vector3(0.7, 0.3, 0.5), Color(0.55, 0.40, 0.25))
	mb.gable(T(1.5, 0.03, 1.4), 0.8, 0.6, 0.3, 0.2, Color(0.35, 0.25, 0.2), Color(0.55, 0.40, 0.25))
	mb.box(T(1.4, 0.15, 1.655), Vector3(0.12, 0.1, 0.01), Color(0.95, 0.8, 0.5), 1.0)
	var log_col := Color(0.62, 0.45, 0.28)
	for stack in [[2.6, 1.4], [2.6, 2.4], [1.8, 2.5]]:
		for row in 3:
			for k in 4 - row:
				mb.hcyl(T(stack[0], 0.06 + row * 0.1, stack[1] - 0.15 + k * 0.1 + row * 0.05), 0.05, 0.6, 7, log_col)
	mb.cyl(T(2.0, 0.03, 1.9), 0.04, 0.9, 6, Color(0.8, 0.6, 0.15))
	mb.box(Transform3D(Basis(Vector3(0, 0, 1), 1.2), Vector3(2.0, 0.9, 1.9)), Vector3(0.05, 0.8, 0.05), Color(0.8, 0.6, 0.15))
	_emit(Vector3(1.7, 0.5, 1.3), Color(0.7, 0.7, 0.72), 6, 3.5, 0.25, 0.2)

func _sawmill(mb: MB) -> void:
	_pad(mb, Color(0.52, 0.47, 0.38))
	var wood := Color(0.62, 0.42, 0.26)
	mb.box(T(1.6, 0.03, 1.1), Vector3(2.4, 0.55, 1.0), wood)
	mb.gable(T(1.6, 0.03, 1.1), 2.5, 1.15, 0.55, 0.32, Color(0.36, 0.36, 0.40), wood)
	for k in 5:
		mb.box(T(0.7 + k * 0.45, 0.25, 1.605), Vector3(0.18, 0.18, 0.01), Color(0.95, 0.8, 0.5), 1.0)
	mb.box(T(3.4, 0.03, 0.9), Vector3(0.7, 0.75, 0.7), Color(0.55, 0.38, 0.24))
	mb.cyl(T(3.5, 0.78, 0.8), 0.08, 0.6, 8, Color(0.4, 0.4, 0.42))
	_emit(Vector3(3.5, 1.45, 0.8), Color(0.85, 0.85, 0.85), 16, 4.0, 0.4, 0.3)
	var log_col := Color(0.6, 0.45, 0.3)
	for row in 3:
		for k in 5 - row:
			mb.hcyl(T(1.0, 0.06 + row * 0.1, 2.15 + k * 0.1 + row * 0.05), 0.05, 1.2, 7, log_col)
	for k in 3:
		mb.box(T(2.5 + k * 0.4, 0.03, 2.3), Vector3(0.32, 0.18 + k * 0.04, 0.5), Color(0.85, 0.70, 0.48))

func _steel(mb: MB) -> void:
	_pad(mb, Color(0.36, 0.35, 0.36))
	var rust := Color(0.48, 0.30, 0.24)
	var grey := Color(0.5, 0.52, 0.56)
	# Blast furnace
	mb.lathe(T(1.0, 0.03, 1.2), [[0.42, 0.0], [0.42, 0.4], [0.35, 0.9], [0.28, 1.6], [0.18, 1.8], [0.0, 1.8]], 12, rust)
	mb.cyl(T(1.0, 1.8, 1.2), 0.07, 0.5, 8, Color(0.35, 0.3, 0.3))
	mb.box(T(1.0, 0.05, 1.63), Vector3(0.24, 0.24, 0.03), Color(1.0, 0.45, 0.1), 3.0)
	# Hot stoves
	for k in 3:
		mb.lathe(T(1.9 + k * 0.42, 0.03, 0.7), [[0.18, 0.0], [0.18, 1.2], [0.1, 1.35], [0.0, 1.38]], 10, grey)
	# Rolling mill halls with sawtooth roof
	mb.box(T(3.3, 0.03, 2.5), Vector3(2.8, 0.6, 1.6), Color(0.55, 0.52, 0.48))
	for k in 5:
		var xf := T(2.2 + k * 0.55, 0.63, 2.5)
		mb.quad(xf * Vector3(-0.27, 0, -0.8), xf * Vector3(-0.27, 0, 0.8), xf * Vector3(0.2, 0.25, 0.8), xf * Vector3(0.2, 0.25, -0.8), Color(0.42, 0.42, 0.45), 0.0, Vector3(-0.5, 1, 0))
		mb.quad(xf * Vector3(0.2, 0.25, -0.8), xf * Vector3(0.2, 0.25, 0.8), xf * Vector3(0.28, 0, 0.8), xf * Vector3(0.28, 0, -0.8), Color(0.75, 0.8, 0.85), 1.0, Vector3(1, 0.3, 0))
	# Chimneys
	for cx in [[4.4, 0.7], [4.7, 1.3]]:
		mb.cyl(T(cx[0], 0.03, cx[1]), 0.12, 2.3, 10, Color(0.6, 0.45, 0.4), 0.0, 0.09)
		mb.cyl(T(cx[0], 1.6, cx[1]), 0.13, 0.1, 10, Color(0.9, 0.9, 0.9))
		_emit(Vector3(cx[0], 2.4, cx[1]), Color(0.32, 0.30, 0.30), 26, 6.0, 0.7, 0.4)
	_emit(Vector3(1.0, 2.35, 1.2), Color(0.75, 0.72, 0.7), 14, 3.5, 0.45, 0.3)
	# Steel coils
	for k in 4:
		mb.hcyl(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0.6 + k * 0.3, 0.12, 3.4)), 0.09, 0.12, 10, Color(0.6, 0.65, 0.72))

func _factory(mb: MB) -> void:
	_pad(mb, Color(0.55, 0.53, 0.50))
	var brick := Color(0.66, 0.36, 0.28)
	mb.box(T(1.6, 0.03, 1.8), Vector3(2.6, 0.55, 2.0), brick)
	for k in 5:
		var xf := T(0.5 + k * 0.52, 0.58, 1.8)
		mb.quad(xf * Vector3(-0.26, 0, -1.0), xf * Vector3(-0.26, 0, 1.0), xf * Vector3(0.18, 0.28, 1.0), xf * Vector3(0.18, 0.28, -1.0), Color(0.36, 0.36, 0.4), 0.0, Vector3(-0.5, 1, 0))
		mb.quad(xf * Vector3(0.18, 0.28, -1.0), xf * Vector3(0.18, 0.28, 1.0), xf * Vector3(0.26, 0, 1.0), xf * Vector3(0.26, 0, -1.0), Color(0.8, 0.85, 0.9), 1.0, Vector3(1, 0.3, 0))
	for k in 6:
		mb.box(T(0.5 + k * 0.42, 0.22, 2.805), Vector3(0.22, 0.18, 0.01), Color(0.95, 0.8, 0.5), 1.0)
	# Office block
	mb.box(T(3.4, 0.03, 0.8), Vector3(0.9, 0.8, 0.8), Color(0.82, 0.78, 0.70))
	BuildingMesher._facades(mb, T(3.4, 0.03, 0.8), 0.45, 0.4, 0.0, 3, 0.25, 0.2, 0.1, 0.12, false)
	# Water tower
	mb.cyl(T(0.5, 0.03, 0.5), 0.04, 0.9, 5, Color(0.4, 0.4, 0.42))
	mb.cyl(T(0.5, 0.9, 0.5), 0.22, 0.3, 10, Color(0.7, 0.72, 0.75), 0.0, 0.22)
	mb.lathe(T(0.5, 1.2, 0.5), [[0.23, 0.0], [0.0, 0.15]], 10, Color(0.4, 0.42, 0.45))
	# Chimney
	mb.cyl(T(3.6, 0.03, 2.9), 0.1, 1.9, 10, brick.darkened(0.1), 0.0, 0.075)
	_emit(Vector3(3.6, 2.0, 2.9), Color(0.45, 0.44, 0.44), 18, 5.0, 0.55, 0.35)
	# Crates at the dock
	for k in 5:
		mb.box(T(0.4 + k * 0.25, 0.03, 3.4 + (k % 2) * 0.12), Vector3(0.18, 0.18, 0.18), Color(0.8, 0.55, 0.3))

func _power(mb: MB) -> void:
	_pad(mb, Color(0.50, 0.50, 0.48))
	var conc := Color(0.78, 0.76, 0.72)
	for ct in [[0.9, 1.0], [0.9, 2.8]]:
		mb.lathe(T(ct[0], 0.03, ct[1]), [[0.72, 0.0], [0.6, 0.4], [0.48, 0.9], [0.46, 1.1], [0.52, 1.5]], 16, conc)
		mb.lathe(T(ct[0], 0.03, ct[1]), [[0.48, 1.45], [0.0, 1.4]], 16, Color(0.25, 0.25, 0.25))
		_emit(Vector3(ct[0], 1.6, ct[1]), Color(0.95, 0.95, 0.97), 30, 5.0, 1.2, 0.5)
	# Boiler house
	mb.box(T(2.6, 0.03, 1.4), Vector3(1.2, 1.0, 1.4), Color(0.66, 0.60, 0.55))
	mb.box(T(2.6, 1.03, 1.4), Vector3(1.25, 0.05, 1.45), Color(0.45, 0.45, 0.45))
	BuildingMesher._facades(mb, T(2.6, 0.03, 1.4), 0.6, 0.7, 0.0, 3, 0.3, 0.2, 0.1, 0.14, false)
	mb.cyl(T(3.5, 0.03, 0.6), 0.14, 3.0, 12, Color(0.65, 0.62, 0.6), 0.0, 0.1)
	for k in 3:
		mb.cyl(T(3.5, 0.6 + k * 0.9, 0.6), 0.145, 0.08, 12, Color(0.85, 0.2, 0.15) if k % 2 == 0 else Color(0.95, 0.95, 0.95))
	mb.box(T(3.5, 3.03, 0.6), Vector3(0.05, 0.05, 0.05), Color(1, 0.15, 0.1), 2.0)
	_emit(Vector3(3.5, 3.1, 0.6), Color(0.40, 0.38, 0.38), 22, 6.0, 0.6, 0.4)
	# Coal bunker and transformer yard
	_heap(mb, 2.5, 3.1, 0.55, 0.45, Color(0.12, 0.12, 0.13))
	for k in 3:
		mb.box(T(3.4, 0.03, 2.4 + k * 0.45), Vector3(0.3, 0.3, 0.25), Color(0.45, 0.47, 0.5))
	mb.box(T(3.75, 0.03, 2.9), Vector3(0.05, 1.0, 0.05), Color(0.5, 0.5, 0.52))
