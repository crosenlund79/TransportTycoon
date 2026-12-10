class_name VehicleMesher
## Procedural vehicle models. Local space: forward is -Z, origin at the centre
## on the running surface. Vertex flags (UV.x): 4 livery (tinted per vehicle),
## 2 lamps (lit at night), 3 always glowing, 5 glass.

const LIV := Color(0.62, 0.62, 0.62)       # tinted by the livery colour
const DARK := Color(0.13, 0.13, 0.14)
const BLACK := Color(0.07, 0.07, 0.08)
const GLASS := Color(0.16, 0.22, 0.28)
const METAL := Color(0.45, 0.46, 0.48)
const CREAM := Color(0.86, 0.82, 0.70)
const HEAD := Color(1.0, 0.95, 0.8)
const TAIL := Color(0.9, 0.1, 0.08)

## Height of the cargo deck (base of the load mesh) per wagon / truck body.
const LOAD_BASE := {
	"wagon_coal": 0.11, "wagon_ore": 0.11, "wagon_timber": 0.1, "wagon_steel": 0.1,
	"truck_light": 0.1, "truck_heavy": 0.11,
}
## Road vehicle wheel positions (x, z) and radius.
const WHEELS := {
	"bus": [[0.085, -0.15], [-0.085, -0.15], [0.085, 0.16], [-0.085, 0.16]],
	"truck_light": [[0.08, -0.12], [-0.08, -0.12], [0.08, 0.12], [-0.08, 0.12]],
	"truck_heavy": [[0.09, -0.19], [-0.09, -0.19], [0.09, 0.1], [-0.09, 0.1], [0.09, 0.2], [-0.09, 0.2]],
}
const WHEEL_R := 0.038

static func _rot_z() -> Basis:
	return Basis(Vector3.UP, PI * 0.5)

static func _lamps(mb: MB, z_front: float, z_back: float, y: float, half: float) -> void:
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * half, y, z_front - 0.004)), Vector3(0.035, 0.025, 0.012), HEAD, 2.0)
		mb.box(Transform3D(Basis(), Vector3(s * half, y, z_back + 0.004)), Vector3(0.03, 0.02, 0.012), TAIL, 2.0)

static func _bogie(mb: MB, z: float) -> void:
	mb.box(Transform3D(Basis(), Vector3(0, 0.0, z)), Vector3(0.2, 0.05, 0.14), BLACK)
	for dz in [-0.04, 0.04]:
		mb.hcyl(Transform3D(Basis(), Vector3(0, 0.035, z + dz)), 0.033, 0.21, 8, DARK)

# =============================================================================
# Locomotives
# =============================================================================

static func steam() -> ArrayMesh:
	var mb := MB.new()
	var green := Color(0.16, 0.30, 0.22)
	# frame and wheels
	mb.box(Transform3D(Basis(), Vector3(0, 0.05, -0.02)), Vector3(0.22, 0.05, 0.74), BLACK)
	for z in [-0.2, -0.04, 0.12]:
		mb.hcyl(Transform3D(Basis(), Vector3(0, 0.07, z)), 0.07, 0.235, 12, Color(0.45, 0.12, 0.1))
	mb.hcyl(Transform3D(Basis(), Vector3(0, 0.04, -0.33)), 0.04, 0.22, 8, Color(0.45, 0.12, 0.1))
	# coupling rods
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * 0.122, 0.06, -0.04)), Vector3(0.01, 0.015, 0.34), METAL)
	# boiler along z
	var bx := Transform3D(_rot_z(), Vector3(0, 0.19, -0.14))
	mb.hcyl(bx, 0.085, 0.46, 14, green, 4.0)
	mb.hcyl(Transform3D(_rot_z(), Vector3(0, 0.19, -0.38)), 0.088, 0.03, 14, BLACK)
	# smokebox door
	mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.19, -0.395)), 0.07, 0.01, 12, DARK)
	# chimney, dome
	mb.cyl(Transform3D(Basis(), Vector3(0, 0.26, -0.31)), 0.028, 0.08, 8, BLACK, 0.0, 0.034)
	mb.lathe(Transform3D(Basis(), Vector3(0, 0.26, -0.13)), [[0.04, 0.0], [0.035, 0.04], [0.02, 0.06], [0.0, 0.065]], 8, Color(0.75, 0.6, 0.3))
	# running boards
	mb.box(Transform3D(Basis(), Vector3(0, 0.095, -0.14)), Vector3(0.25, 0.012, 0.48), BLACK)
	# cab
	mb.box(Transform3D(Basis(), Vector3(0, 0.08, 0.15)), Vector3(0.24, 0.24, 0.16), green, 4.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.32, 0.15)), Vector3(0.27, 0.02, 0.2), BLACK)
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * 0.121, 0.2, 0.15)), Vector3(0.003, 0.07, 0.08), GLASS, 5.0)
	# tender
	mb.box(Transform3D(Basis(), Vector3(0, 0.06, 0.31)), Vector3(0.23, 0.2, 0.15), green, 4.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.26, 0.31)), Vector3(0.18, 0.025, 0.12), BLACK)
	mb.hcyl(Transform3D(Basis(), Vector3(0, 0.035, 0.31)), 0.035, 0.22, 8, DARK)
	# lamps: one headlamp on the smokebox
	mb.box(Transform3D(Basis(), Vector3(0, 0.28, -0.39)), Vector3(0.04, 0.035, 0.02), HEAD, 2.0)
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * 0.08, 0.12, 0.385)), Vector3(0.025, 0.02, 0.01), TAIL, 2.0)
	return mb.commit()

static func diesel() -> ArrayMesh:
	var mb := MB.new()
	_bogie(mb, -0.26)
	_bogie(mb, 0.26)
	mb.box(Transform3D(Basis(), Vector3(0, 0.07, 0)), Vector3(0.24, 0.04, 0.84), BLACK)
	# long hood with cab at the front
	mb.box(Transform3D(Basis(), Vector3(0, 0.11, 0.07)), Vector3(0.2, 0.18, 0.62), LIV, 4.0, false, LIV.darkened(0.1))
	mb.box(Transform3D(Basis(), Vector3(0, 0.11, -0.3)), Vector3(0.24, 0.24, 0.2), LIV, 4.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.35, -0.3)), Vector3(0.25, 0.025, 0.22), DARK)
	# cream stripe
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * 0.101, 0.15, 0.07)), Vector3(0.003, 0.03, 0.6), CREAM)
		mb.box(Transform3D(Basis(), Vector3(s * 0.121, 0.24, -0.3)), Vector3(0.003, 0.07, 0.12), GLASS, 5.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.24, -0.401)), Vector3(0.18, 0.07, 0.003), GLASS, 5.0)
	# radiator grilles and exhaust
	for z in [0.05, 0.2]:
		mb.box(Transform3D(Basis(), Vector3(0, 0.29, z)), Vector3(0.12, 0.012, 0.08), DARK)
	mb.cyl(Transform3D(Basis(), Vector3(0, 0.29, -0.08)), 0.018, 0.035, 6, BLACK)
	# nose
	mb.box(Transform3D(Basis(), Vector3(0, 0.09, -0.42)), Vector3(0.22, 0.06, 0.03), Color(0.85, 0.7, 0.15))
	_lamps(mb, -0.415, 0.385, 0.18, 0.07)
	return mb.commit()

# =============================================================================
# Wagons
# =============================================================================

static func wagon(model: String) -> ArrayMesh:
	var mb := MB.new()
	var L: float = C.VEHICLES[model].length
	var hz := L * 0.5
	_bogie(mb, -hz + 0.13)
	_bogie(mb, hz - 0.13)
	mb.box(Transform3D(Basis(), Vector3(0, 0.065, 0)), Vector3(0.22, 0.035, L - 0.02), BLACK)
	match model:
		"wagon_pass":
			var body := Color(0.55, 0.15, 0.13)
			mb.box(Transform3D(Basis(), Vector3(0, 0.09, 0)), Vector3(0.22, 0.2, L - 0.03), LIV, 4.0)
			for s in [-1.0, 1.0]:
				var n := 6
				for k in n:
					var z := -hz + 0.08 + (L - 0.16) * (k + 0.5) / n
					mb.box(Transform3D(Basis(), Vector3(s * 0.111, 0.19, z)), Vector3(0.003, 0.055, (L - 0.2) / n * 0.75), GLASS, 5.0)
				mb.box(Transform3D(Basis(), Vector3(s * 0.111, 0.13, 0)), Vector3(0.003, 0.015, L - 0.06), CREAM)
			mb.box(Transform3D(Basis(), Vector3(0, 0.29, 0)), Vector3(0.21, 0.025, L - 0.04), Color(0.3, 0.3, 0.32))
			mb.box(Transform3D(Basis(), Vector3(0, 0.315, 0)), Vector3(0.15, 0.015, L - 0.08), Color(0.32, 0.32, 0.34))
			var _b := body
		"wagon_coal", "wagon_ore":
			var col := Color(0.2, 0.2, 0.22) if model == "wagon_coal" else Color(0.42, 0.24, 0.16)
			_open_box(mb, L, 0.16, col)
			# hopper chutes
			for z in [-0.12, 0.12]:
				mb.box(Transform3D(Basis(), Vector3(0, 0.03, z)), Vector3(0.14, 0.05, 0.08), col.darkened(0.3))
		"wagon_timber":
			mb.box(Transform3D(Basis(), Vector3(0, 0.08, 0)), Vector3(0.22, 0.025, L - 0.02), Color(0.4, 0.3, 0.2))
			for k in 4:
				var z2 := -hz + 0.06 + (L - 0.12) * k / 3.0
				for s in [-1.0, 1.0]:
					mb.box(Transform3D(Basis(), Vector3(s * 0.1, 0.1, z2)), Vector3(0.015, 0.14, 0.015), BLACK)
		"wagon_steel":
			mb.box(Transform3D(Basis(), Vector3(0, 0.08, 0)), Vector3(0.22, 0.025, L - 0.02), Color(0.3, 0.32, 0.36))
			for s in [-1.0, 1.0]:
				mb.box(Transform3D(Basis(), Vector3(s * 0.105, 0.1, 0)), Vector3(0.01, 0.03, L - 0.04), Color(0.3, 0.32, 0.36))
		"wagon_goods":
			var van := Color(0.55, 0.4, 0.3)
			mb.box(Transform3D(Basis(), Vector3(0, 0.085, 0)), Vector3(0.22, 0.2, L - 0.03), van)
			for s in [-1.0, 1.0]:
				mb.box(Transform3D(Basis(), Vector3(s * 0.111, 0.11, 0)), Vector3(0.003, 0.15, 0.16), van.darkened(0.25))
				mb.box(Transform3D(Basis(), Vector3(s * 0.112, 0.2, -0.12)), Vector3(0.003, 0.04, 0.12), LIV, 4.0)
			mb.box(Transform3D(Basis(), Vector3(0, 0.285, 0)), Vector3(0.23, 0.02, L - 0.02), Color(0.35, 0.35, 0.35))
	return mb.commit()

static func _open_box(mb: MB, L: float, h: float, col: Color) -> void:
	var hz := L * 0.5 - 0.02
	mb.box(Transform3D(Basis(), Vector3(0, 0.08, 0)), Vector3(0.21, 0.02, L - 0.04), col.darkened(0.2))
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * 0.1, 0.08, 0)), Vector3(0.015, h, L - 0.04), col)
		mb.box(Transform3D(Basis(), Vector3(0, 0.08, s * hz)), Vector3(0.21, h, 0.015), col)
		# ribs
		for k in 3:
			mb.box(Transform3D(Basis(), Vector3(s * 0.108, 0.08, -0.12 + 0.12 * k)), Vector3(0.006, h, 0.015), col.darkened(0.2))

# =============================================================================
# Loads (base at y = 0, height ~ full load; scaled by fill fraction)
# =============================================================================

static func load_mesh(cargo: int, L: float) -> ArrayMesh:
	var mb := MB.new()
	match cargo:
		C.Cargo.COAL, C.Cargo.IRON_ORE:
			var col := Color(0.1, 0.1, 0.11) if cargo == C.Cargo.COAL else Color(0.55, 0.27, 0.17)
			var hz := L * 0.5 - 0.05
			mb.box(Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(0.18, 0.1, L - 0.1), col)
			var top := 0.1
			var a := Vector3(-0.09, top, -hz); var b := Vector3(0.09, top, -hz)
			var c := Vector3(0.09, top, hz); var d := Vector3(-0.09, top, hz)
			var r0 := Vector3(0, top + 0.05, -hz + 0.06); var r1 := Vector3(0, top + 0.05, hz - 0.06)
			mb.quad(d, r1, r0, a, col.lightened(0.05), 0.0, Vector3(-1, 1, 0))
			mb.quad(b, r0, r1, c, col, 0.0, Vector3(1, 1, 0))
			mb.tri(a, r0, b, col, 0.0, Vector3(0, 1, -1))
			mb.tri(c, r1, d, col, 0.0, Vector3(0, 1, 1))
		C.Cargo.TIMBER:
			var n := 3
			for row in 2:
				for k in n:
					var x := -0.06 + 0.06 * k + (0.03 if row == 1 else 0.0)
					if row == 1 and k == n - 1:
						continue
					mb.hcyl(Transform3D(_rot_z(), Vector3(x, 0.03 + row * 0.055, 0)), 0.03, L - 0.06, 7, Color(0.55, 0.38, 0.22))
		C.Cargo.STEEL:
			var k2 := int(L / 0.16)
			for k in k2:
				var z := -L * 0.5 + 0.1 + (L - 0.2) * k / maxf(1.0, k2 - 1.0)
				mb.hcyl(Transform3D(Basis(), Vector3(0, 0.05, z)), 0.05, 0.12, 10, Color(0.6, 0.66, 0.74))
		C.Cargo.GOODS:
			for k in 3:
				mb.box(Transform3D(Basis(), Vector3(0, 0, -0.1 + 0.1 * k)), Vector3(0.12, 0.08, 0.08), Color(0.72, 0.55, 0.35))
	return mb.commit()

# =============================================================================
# Road vehicles (wheels are separate instances)
# =============================================================================

static func bus() -> ArrayMesh:
	var mb := MB.new()
	var L := 0.5
	mb.box(Transform3D(Basis(), Vector3(0, 0.028, 0)), Vector3(0.17, 0.16, L), LIV, 4.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.028, 0)), Vector3(0.172, 0.035, L + 0.002), Color(0.25, 0.25, 0.27))
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * 0.086, 0.1, 0.02)), Vector3(0.003, 0.06, L - 0.12), GLASS, 5.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.08, -L * 0.5 - 0.001)), Vector3(0.15, 0.08, 0.003), GLASS, 5.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.188, 0)), Vector3(0.16, 0.012, L - 0.04), CREAM)
	mb.box(Transform3D(Basis(), Vector3(0, 0.168, -0.24)), Vector3(0.1, 0.02, 0.005), Color(1.0, 0.8, 0.2), 3.0)
	_lamps(mb, -L * 0.5, L * 0.5, 0.055, 0.06)
	return mb.commit()

static func truck(model: String, cargo: int) -> ArrayMesh:
	var mb := MB.new()
	var heavy := model == "truck_heavy"
	var L: float = C.VEHICLES[model].length
	var hz := L * 0.5
	var w := 0.17 if heavy else 0.15
	var cab_l := 0.13 if heavy else 0.12
	var cab_z := -hz + cab_l * 0.5
	# chassis
	mb.box(Transform3D(Basis(), Vector3(0, 0.03, 0)), Vector3(w - 0.04, 0.03, L - 0.02), BLACK)
	# cab
	mb.box(Transform3D(Basis(), Vector3(0, 0.035, cab_z)), Vector3(w, 0.15, cab_l), LIV, 4.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.12, -hz - 0.001)), Vector3(w - 0.03, 0.05, 0.003), GLASS, 5.0)
	for s in [-1.0, 1.0]:
		mb.box(Transform3D(Basis(), Vector3(s * w * 0.5, 0.12, cab_z + 0.01)), Vector3(0.003, 0.045, cab_l * 0.55), GLASS, 5.0)
	mb.box(Transform3D(Basis(), Vector3(0, 0.035, -hz + 0.005)), Vector3(w - 0.02, 0.03, 0.01), DARK)
	# exhaust stack
	mb.cyl(Transform3D(Basis(), Vector3(w * 0.5 - 0.01, 0.1, cab_z + cab_l * 0.5 + 0.01)), 0.009, 0.12, 5, BLACK)
	# body
	var bl := L - cab_l - 0.03
	var bz := hz - bl * 0.5
	match cargo:
		C.Cargo.COAL, C.Cargo.IRON_ORE:
			var col := Color(0.55, 0.45, 0.2) if heavy else Color(0.5, 0.36, 0.2)
			mb.box(Transform3D(Basis(), Vector3(0, 0.06, bz)), Vector3(w, 0.02, bl), col.darkened(0.2))
			for s in [-1.0, 1.0]:
				mb.box(Transform3D(Basis(), Vector3(s * (w * 0.5 - 0.006), 0.06, bz)), Vector3(0.012, 0.1, bl), col)
				mb.box(Transform3D(Basis(), Vector3(0, 0.06, bz + s * (bl * 0.5 - 0.006))), Vector3(w, 0.1, 0.012), col)
		C.Cargo.TIMBER, C.Cargo.STEEL:
			mb.box(Transform3D(Basis(), Vector3(0, 0.06, bz)), Vector3(w, 0.02, bl), Color(0.36, 0.3, 0.24))
			if cargo == C.Cargo.TIMBER:
				for k in 3:
					for s in [-1.0, 1.0]:
						mb.box(Transform3D(Basis(), Vector3(s * (w * 0.5 - 0.008), 0.08, bz - bl * 0.4 + bl * 0.4 * k)), Vector3(0.012, 0.11, 0.012), BLACK)
			mb.box(Transform3D(Basis(), Vector3(0, 0.08, hz - bl - 0.004)), Vector3(w, 0.08, 0.01), DARK)
		_:
			mb.box(Transform3D(Basis(), Vector3(0, 0.06, bz)), Vector3(w + 0.004, 0.16, bl), CREAM)
			for s in [-1.0, 1.0]:
				mb.box(Transform3D(Basis(), Vector3(s * (w * 0.5 + 0.003), 0.15, bz)), Vector3(0.003, 0.035, bl * 0.7), LIV, 4.0)
	_lamps(mb, -hz, hz, 0.06, w * 0.35)
	return mb.commit()

static func wheel() -> ArrayMesh:
	var mb := MB.new()
	mb.hcyl(Transform3D(), WHEEL_R, 0.03, 10, Color(0.08, 0.08, 0.09))
	mb.hcyl(Transform3D(Basis(), Vector3(0, 0, 0)), WHEEL_R * 0.55, 0.034, 6, Color(0.6, 0.6, 0.62))
	mb.box(Transform3D(Basis(), Vector3(0, -WHEEL_R * 0.15, 0)), Vector3(0.036, WHEEL_R * 0.3, 0.008), Color(0.55, 0.55, 0.57))
	return mb.commit()

## Ground-hugging light pool in front of a vehicle: apex at origin, extends to -Z.
static func beam() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w0 := 0.06
	var w1 := 0.36
	var l := 1.1
	var pts := [Vector3(-w0, 0, 0), Vector3(w0, 0, 0), Vector3(w1, 0, -l), Vector3(-w1, 0, -l)]
	var uvs := [Vector2(0.4, 0), Vector2(0.6, 0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[i])
	return st.commit()

static func puff() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.set_normal(Vector3.BACK)
		st.add_vertex(pts[i])
	return st.commit()

static func lamp() -> ArrayMesh:
	var mb := MB.new()
	mb.box(Transform3D(Basis(), Vector3(0, -0.015, 0)), Vector3(0.03, 0.03, 0.012), Color(1, 1, 1), 3.0)
	return mb.commit()

static func barrier() -> ArrayMesh:
	var mb := MB.new()
	# arm along +x from the pivot
	for k in 4:
		var col := Color(0.92, 0.9, 0.88) if k % 2 == 0 else Color(0.85, 0.12, 0.1)
		mb.box(Transform3D(Basis(), Vector3(0.05 + 0.09 * k, -0.007, 0)), Vector3(0.09, 0.014, 0.014), col)
	return mb.commit()
