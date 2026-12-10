class_name VehicleMesher
## Procedural vehicle models. Local space: forward is -Z, origin at the centre
## on the running surface. Vertex flags (UV.x): 4 livery (tinted per vehicle),
## 2 lamps (lit at night), 3 always glowing, 5 glass, 8 bright steel, 9 brass.
## Steam driving wheels and rods are separate meshes animated by VehicleView.

const LIV := Color(0.62, 0.62, 0.62)       # tinted by the livery colour
const DARK := Color(0.13, 0.13, 0.14)
const BLACK := Color(0.07, 0.07, 0.08)
const GLASS := Color(0.16, 0.22, 0.28)
const METAL := Color(0.45, 0.46, 0.48)
const STEEL := Color(0.62, 0.63, 0.65)
const BRASS := Color(0.78, 0.62, 0.30)
const CREAM := Color(0.86, 0.82, 0.70)
const YELLOW := Color(0.92, 0.74, 0.12)
const RED := Color(0.62, 0.10, 0.08)
const HEAD := Color(1.0, 0.95, 0.8)
const TAIL := Color(0.9, 0.1, 0.08)
const F_LAMP := 2.0
const F_GLOW := 3.0
const F_LIV := 4.0
const F_GLASS := 5.0
const F_STEEL := 8.0
const F_BRASS := 9.0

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

## Steam locomotive running gear (used by VehicleView to animate it).
const STEAM_DRIVER_R := 0.064
const STEAM_DRIVERS := [-0.21, -0.075, 0.06]
const STEAM_CRANK := 0.03
const STEAM_ROD_X := 0.128
const STEAM_CROSSHEAD_Z := -0.27

static func _rot_z() -> Basis:
	return Basis(Vector3.UP, PI * 0.5)

static func X(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))

## Horizontal cylinder along z (boilers, buffers, tanks).
static func _zcyl(mb: MB, x: float, y: float, z: float, r: float, length: float, sides: int, col: Color, flag := 0.0) -> void:
	mb.hcyl(Transform3D(_rot_z(), Vector3(x, y, z)), r, length, sides, col, flag)

## Disc facing along z (smokebox door, headlamp lens, hub).
static func _zdisc(mb: MB, x: float, y: float, z: float, r: float, t: float, sides: int, col: Color, flag := 0.0) -> void:
	mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, y, z - t * 0.5)), r, t, sides, col, flag)

static func _lamps(mb: MB, z_front: float, z_back: float, y: float, half: float) -> void:
	for s in [-1.0, 1.0]:
		mb.box(X(s * half, y, z_front - 0.004), Vector3(0.035, 0.025, 0.012), HEAD, F_LAMP)
		mb.box(X(s * half, y, z_back + 0.004), Vector3(0.03, 0.02, 0.012), TAIL, F_LAMP)

## Pair of rail wheels on an axle: thin discs with flanges at the gauge.
static func _wheelset(mb: MB, z: float, r: float, col := DARK) -> void:
	for s in [-1.0, 1.0]:
		mb.hcyl(X(s * 0.1, r, z), r, 0.022, 10, col)
		mb.hcyl(X(s * 0.088, r, z), r + 0.006, 0.006, 10, BLACK)
		mb.hcyl(X(s * 0.112, r, z), r * 0.35, 0.006, 6, STEEL, F_STEEL)
	mb.hcyl(X(0, r, z), 0.008, 0.2, 5, BLACK)

## Two-axle bogie with cast side frames, springs and axle boxes.
static func _bogie(mb: MB, z: float, axles := 2, r := 0.033) -> void:
	var span := 0.075 if axles == 2 else 0.068
	var first := -span * 0.5 * (axles - 1)
	for k in axles:
		_wheelset(mb, z + first + span * k, r)
	var fl := span * (axles - 1) + 0.09
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.118, 0.03, z), Vector3(0.016, 0.045, fl), DARK)
		mb.box(X(s * 0.118, 0.012, z), Vector3(0.018, 0.012, fl * 0.7), BLACK)
		if MB.lod:
			continue
		for k in axles:
			mb.box(X(s * 0.126, r - 0.012, z + first + span * k), Vector3(0.012, 0.026, 0.026), BLACK)
		mb.box(X(s * 0.122, 0.045, z), Vector3(0.012, 0.03, 0.03), METAL)
	mb.box(X(0, 0.05, z), Vector3(0.22, 0.025, 0.05), BLACK)

## Buffer beam with two sprung buffers and a coupling hook at one end.
static func _buffers(mb: MB, z: float, dir: float, beam_col := BLACK) -> void:
	mb.box(X(0, 0.055, z), Vector3(0.25, 0.045, 0.018), beam_col)
	for s in [-1.0, 1.0]:
		if MB.lod:
			break
		_zcyl(mb, s * 0.085, 0.078, z + dir * 0.02, 0.011, 0.026, 6, BLACK)
		_zdisc(mb, s * 0.085, 0.078, z + dir * 0.035, 0.019, 0.006, 8, STEEL, F_STEEL)
	mb.box(X(0, 0.07, z + dir * 0.02), Vector3(0.02, 0.016, 0.03), DARK)

# =============================================================================
# Locomotives
# =============================================================================

static func steam() -> ArrayMesh:
	var mb := MB.new()
	var body := Color(0.15, 0.32, 0.22)       # deep green, glossed by the livery flag
	var lining := Color(0.82, 0.66, 0.30)
	# frames, pony truck, cylinders and valve chests
	mb.box(X(0, 0.035, -0.16), Vector3(0.15, 0.08, 0.46), BLACK)
	_wheelset(mb, -0.31, 0.034, RED.darkened(0.3))
	for s in [-1.0, 1.0]:
		_zcyl(mb, s * 0.112, 0.085, -0.3, 0.033, 0.1, 10, BLACK)
		_zdisc(mb, s * 0.112, 0.085, -0.351, 0.028, 0.004, 10, STEEL, F_STEEL)
		mb.box(X(s * 0.11, 0.115, -0.3), Vector3(0.035, 0.03, 0.08), BLACK)
		# slide bars the crosshead runs along
		mb.box(X(s * STEAM_ROD_X, 0.083, -0.225), Vector3(0.006, 0.006, 0.1), STEEL, F_STEEL)
	_buffers(mb, -0.375, -1.0, RED)
	# running plate with red valance and splashers over the drivers
	mb.box(X(0, 0.14, -0.155), Vector3(0.27, 0.012, 0.47), BLACK)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.135, 0.122, -0.155), Vector3(0.006, 0.024, 0.47), RED.darkened(0.1))
		for z in STEAM_DRIVERS:
			mb.box(X(s * 0.106, 0.15, z), Vector3(0.03, 0.022, 0.13), body, F_LIV)
			mb.box(X(s * 0.106, 0.172, z), Vector3(0.032, 0.004, 0.13), lining, F_BRASS)
	# boiler with brass bands, smokebox, chimney, dome and safety valves
	_zcyl(mb, 0, 0.225, -0.15, 0.078, 0.34, 16, body, F_LIV)
	for z in [-0.27, -0.17, -0.07, 0.015]:
		_zcyl(mb, 0, 0.225, z, 0.0795, 0.007, 16, lining, F_BRASS)
	_zcyl(mb, 0, 0.225, -0.345, 0.081, 0.06, 16, BLACK)
	_zdisc(mb, 0, 0.225, -0.377, 0.068, 0.006, 16, DARK)
	mb.box(X(0, 0.225, -0.381), Vector3(0.06, 0.006, 0.004), STEEL, F_STEEL)
	mb.box(X(0, 0.135, -0.36), Vector3(0.22, 0.012, 0.04), BLACK)
	mb.cyl(X(0, 0.29, -0.345), 0.024, 0.07, 10, BLACK, 0.0, 0.028)
	mb.cyl(X(0, 0.355, -0.345), 0.031, 0.012, 10, Color(0.65, 0.35, 0.2), F_BRASS)
	mb.lathe(X(0, 0.29, -0.17), [[0.04, 0.0], [0.036, 0.035], [0.024, 0.055], [0.0, 0.06]], 10, BRASS, F_BRASS)
	mb.cyl(X(0, 0.295, -0.02), 0.013, 0.035, 8, BRASS, F_BRASS)
	mb.cyl(X(0.02, 0.33, -0.02), 0.004, 0.02, 5, BRASS, F_BRASS)
	# handrails along the boiler
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.082, 0.26, -0.16), Vector3(0.004, 0.004, 0.32), STEEL, F_STEEL)
	# firebox and cab: open-backed, with spectacle windows and a glowing fire
	mb.box(X(0, 0.145, 0.03), Vector3(0.18, 0.1, 0.05), body, F_LIV)
	var cz := 0.055
	mb.box(X(0, 0.15, cz - 0.045), Vector3(0.25, 0.23, 0.012), body, F_LIV)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.12, 0.15, cz), Vector3(0.012, 0.12, 0.1), body, F_LIV)
		mb.box(X(s * 0.12, 0.27, cz - 0.035), Vector3(0.012, 0.11, 0.03), body, F_LIV)
		mb.box(X(s * 0.12, 0.27, cz + 0.042), Vector3(0.012, 0.11, 0.016), body, F_LIV)
		mb.box(X(s * 0.1265, 0.268, cz), Vector3(0.002, 0.004, 0.1), lining, F_BRASS)
		_zdisc(mb, s * 0.07, 0.31, cz - 0.052, 0.022, 0.004, 10, GLASS, F_GLASS)
		mb.box(X(s * 0.1265, 0.3, cz - 0.033), Vector3(0.002, 0.05, 0.024), GLASS, F_GLASS)
	mb.box(X(0, 0.375, cz + 0.005), Vector3(0.28, 0.012, 0.14), DARK)
	mb.box(X(0, 0.386, cz + 0.005), Vector3(0.2, 0.008, 0.13), DARK)
	mb.box(X(0, 0.15, cz + 0.02), Vector3(0.22, 0.01, 0.09), Color(0.3, 0.22, 0.15))
	mb.box(X(0, 0.17, cz - 0.035), Vector3(0.06, 0.04, 0.006), Color(1.0, 0.5, 0.15), F_GLOW)
	# tender: frames, three wheelsets, tank with lining, coal space
	mb.box(X(0, 0.035, 0.25), Vector3(0.17, 0.06, 0.27), BLACK)
	for z in [0.165, 0.25, 0.335]:
		_wheelset(mb, z, 0.036)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.115, 0.04, 0.25), Vector3(0.014, 0.04, 0.24), DARK)
		for z in [0.165, 0.25, 0.335]:
			mb.box(X(s * 0.123, 0.028, z), Vector3(0.012, 0.026, 0.026), BLACK)
	mb.box(X(0, 0.075, 0.25), Vector3(0.235, 0.16, 0.26), body, F_LIV)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.118, 0.095, 0.25), Vector3(0.002, 0.11, 0.23), lining, F_BRASS)
		mb.box(X(s * 0.1185, 0.1, 0.25), Vector3(0.002, 0.1, 0.22), body, F_LIV)
	mb.box(X(0, 0.235, 0.25), Vector3(0.245, 0.018, 0.265), BLACK)
	mb.blob(X(0, 0.245, 0.2), Vector3(0.1, 0.035, 0.09), Color(0.09, 0.09, 0.1), 0.0, 3, 0.3, 0.35)
	mb.cyl(X(0, 0.235, 0.33), 0.025, 0.02, 8, BLACK)
	_buffers(mb, 0.385, 1.0)
	# lamps: top lamp on the smokebox, buffer-beam lamps, tail lamps
	mb.box(X(0, 0.3, -0.385), Vector3(0.03, 0.03, 0.02), BLACK)
	mb.box(X(0, 0.305, -0.396), Vector3(0.022, 0.02, 0.004), HEAD, F_LAMP)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.06, 0.085, -0.392), Vector3(0.022, 0.02, 0.012), HEAD, F_LAMP)
		mb.box(X(s * 0.07, 0.12, 0.392), Vector3(0.022, 0.018, 0.01), TAIL, F_LAMP)
	return mb.commit()

## One axle of spoked driving wheels with counterweights and crank pins.
static func steam_wheel() -> ArrayMesh:
	var mb := MB.new()
	var r := STEAM_DRIVER_R
	var ri := r - 0.01
	var body := Color(0.15, 0.32, 0.22)
	if MB.lod:
		# far away: plain disc wheels with a tyre
		for s in [-1.0, 1.0]:
			mb.hcyl(X(s * 0.106, 0, 0), r, 0.016, 10, body, F_LIV)
			mb.hcyl(X(s * 0.097, 0, 0), r + 0.005, 0.004, 10, BLACK)
		return mb.commit()
	var n := 18
	for s in [-1.0, 1.0]:
		var x0: float = s * 0.098
		var x1: float = s * 0.114
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var o0 := Vector3(0, cos(a0), sin(a0))
			var o1 := Vector3(0, cos(a1), sin(a1))
			# tyre tread, outer and inner faces
			mb.quad(Vector3(x0, 0, 0) + o0 * r, Vector3(x1, 0, 0) + o0 * r, Vector3(x1, 0, 0) + o1 * r, Vector3(x0, 0, 0) + o1 * r, STEEL, F_STEEL, (o0 + o1))
			mb.quad(Vector3(x1, 0, 0) + o0 * r, Vector3(x1, 0, 0) + o0 * ri, Vector3(x1, 0, 0) + o1 * ri, Vector3(x1, 0, 0) + o1 * r, body, F_LIV, Vector3(s, 0, 0))
			mb.quad(Vector3(x0, 0, 0) + o0 * r, Vector3(x0, 0, 0) + o0 * ri, Vector3(x0, 0, 0) + o1 * ri, Vector3(x0, 0, 0) + o1 * r, body, F_LIV, Vector3(-s, 0, 0))
			# flange
			mb.quad(Vector3(x0, 0, 0) + o0 * (r + 0.006), Vector3(x0 + s * 0.004, 0, 0) + o0 * (r + 0.006), Vector3(x0 + s * 0.004, 0, 0) + o1 * (r + 0.006), Vector3(x0, 0, 0) + o1 * (r + 0.006), BLACK, 0.0, (o0 + o1))
		for k in 12:
			var a := TAU * k / 12.0
			mb.box(Transform3D(Basis(Vector3.RIGHT, a), Vector3(s * 0.106, 0, 0)).translated_local(Vector3(0, -0.002, 0)), Vector3(0.008, ri, 0.007), body, F_LIV)
		mb.hcyl(X(s * 0.106, 0, 0), 0.016, 0.018, 10, body, F_LIV)
		# counterweight opposite the crank
		mb.box(Transform3D(Basis(), Vector3(s * 0.107, -ri * 0.78, 0)), Vector3(0.012, 0.016, 0.05), body, F_LIV)
		mb.hcyl(X(s * 0.12, STEAM_CRANK, 0), 0.007, 0.02, 6, STEEL, F_STEEL)
	mb.hcyl(X(0, 0, 0), 0.01, 0.2, 6, BLACK)
	return mb.commit()

## Coupling rod linking the three crank pins (origin at its centre).
static func steam_rod() -> ArrayMesh:
	var mb := MB.new()
	var L: float = STEAM_DRIVERS[2] - STEAM_DRIVERS[0] + 0.03
	mb.box(X(0, -0.006, 0), Vector3(0.007, 0.012, L), STEEL, F_STEEL)
	for z in STEAM_DRIVERS:
		mb.hcyl(X(0, 0, z - (STEAM_DRIVERS[0] + STEAM_DRIVERS[2]) * 0.5), 0.011, 0.009, 8, STEEL, F_STEEL)
	return mb.commit()

## Connecting rod, unit length along -Z from the origin (scaled per frame).
static func steam_main_rod() -> ArrayMesh:
	var mb := MB.new()
	mb.box(X(0, -0.005, -0.5), Vector3(0.006, 0.01, 1.0), STEEL, F_STEEL)
	return mb.commit()

static func diesel() -> ArrayMesh:
	var mb := MB.new()
	_bogie(mb, -0.27, 3, 0.032)
	_bogie(mb, 0.27, 3, 0.032)
	# underframe: fuel tank and air reservoirs
	mb.box(X(0, 0.035, 0), Vector3(0.17, 0.065, 0.3), DARK)
	for s in [-1.0, 1.0]:
		_zcyl(mb, s * 0.09, 0.06, 0, 0.018, 0.22, 8, BLACK)
	# deck with safety-yellow edges, ends with steps
	mb.box(X(0, 0.1, 0), Vector3(0.26, 0.028, 0.84), BLACK)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.131, 0.1, 0), Vector3(0.004, 0.028, 0.84), YELLOW)
		mb.box(X(0, 0.05, s * 0.415), Vector3(0.24, 0.05, 0.012), YELLOW)
		for k in 5:
			mb.box(X(0, 0.03 + k * 0.012, s * 0.42), Vector3(0.24, 0.003, 0.012), BLACK)
	# long hood with access doors and louvres
	var hood_z := 0.14
	mb.box(X(0, 0.128, hood_z), Vector3(0.19, 0.19, 0.52), LIV, F_LIV, false, LIV.darkened(0.12))
	for s in [-1.0, 1.0]:
		for k in 7:
			mb.box(X(s * 0.0955, 0.13, hood_z - 0.23 + k * 0.077), Vector3(0.003, 0.17, 0.004), LIV.darkened(0.35), F_LIV)
		for k in 3:
			mb.box(X(s * 0.0955, 0.27, hood_z - 0.15 + k * 0.12), Vector3(0.003, 0.03, 0.06), DARK)
		mb.box(X(s * 0.096, 0.16, hood_z), Vector3(0.003, 0.022, 0.52), CREAM)
	mb.box(X(0, 0.15, hood_z + 0.261), Vector3(0.14, 0.12, 0.003), DARK)
	# roof: radiator fans, exhaust
	for z in [0.25, 0.34]:
		mb.cyl(X(0, 0.318, z), 0.045, 0.008, 12, DARK)
		mb.cyl(X(0, 0.322, z), 0.01, 0.006, 6, METAL)
	mb.box(X(0, 0.318, 0.04), Vector3(0.05, 0.02, 0.03), BLACK)
	# cab
	var cz := -0.2
	mb.box(X(0, 0.114, cz), Vector3(0.25, 0.26, 0.17), LIV, F_LIV)
	mb.box(X(0, 0.374, cz), Vector3(0.26, 0.016, 0.18), LIV.darkened(0.15), F_LIV)
	mb.box(X(0, 0.39, cz), Vector3(0.18, 0.01, 0.16), LIV.darkened(0.15), F_LIV)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.126, 0.27, cz - 0.02), Vector3(0.003, 0.075, 0.09), GLASS, F_GLASS)
		mb.box(X(s * 0.05, 0.27, cz - 0.0865), Vector3(0.08, 0.075, 0.003), GLASS, F_GLASS)
		mb.box(X(s * 0.05, 0.27, cz + 0.0865), Vector3(0.08, 0.075, 0.003), GLASS, F_GLASS)
		mb.box(X(s * 0.126, 0.16, cz), Vector3(0.003, 0.022, 0.17), CREAM)
		mb.box(X(s * 0.1265, 0.18, cz + 0.05), Vector3(0.003, 0.11, 0.045), LIV.darkened(0.3), F_LIV)
	# horns
	for s in [-1.0, 1.0]:
		_zcyl(mb, s * 0.02, 0.405, cz - 0.04, 0.008, 0.04, 6, METAL, F_STEEL)
	# short nose with headlights and number boards
	var nz := -0.35
	mb.box(X(0, 0.114, nz), Vector3(0.17, 0.13, 0.13), LIV, F_LIV, false, LIV.darkened(0.12))
	mb.box(X(0, 0.15, nz - 0.0655), Vector3(0.17, 0.022, 0.003), CREAM)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.05, 0.215, nz - 0.067), Vector3(0.05, 0.022, 0.004), Color(1.0, 0.95, 0.8), F_GLOW)
	mb.box(X(0, 0.245, nz - 0.05), Vector3(0.06, 0.03, 0.02), DARK)
	# handrails and stanchions along the walkways
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.124, 0.19, 0.1), Vector3(0.004, 0.004, 0.62), YELLOW)
		for k in 6:
			mb.box(X(s * 0.124, 0.114, -0.2 + k * 0.12 + 0.1), Vector3(0.004, 0.08, 0.004), YELLOW)
	_lamps(mb, -0.416, 0.405, 0.24, 0.05)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.1, 0.085, -0.425), Vector3(0.02, 0.016, 0.006), HEAD, F_LAMP)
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
	mb.box(X(0, 0.065, 0), Vector3(0.22, 0.03, L - 0.04), BLACK)
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.1, 0.05, 0), Vector3(0.012, 0.03, L - 0.04), DARK)
	_buffers(mb, -hz + 0.01, -1.0)
	_buffers(mb, hz - 0.01, 1.0)
	match model:
		"wagon_pass":
			# coach: livery lower panels, cream window band, curved clerestory roof
			var bl := L - 0.05
			mb.box(X(0, 0.085, 0), Vector3(0.22, 0.095, bl), LIV, F_LIV)
			mb.box(X(0, 0.18, 0), Vector3(0.22, 0.075, bl), CREAM)
			mb.box(X(0, 0.255, 0), Vector3(0.22, 0.02, bl), LIV, F_LIV)
			for s in [-1.0, 1.0]:
				var n := 7
				for k in n:
					var z := -bl * 0.5 + 0.07 + (bl - 0.14) * (k + 0.5) / n
					mb.box(X(s * 0.1105, 0.188, z), Vector3(0.003, 0.05, (bl - 0.14) / n * 0.78), GLASS, F_GLASS)
				for z in [-bl * 0.5 + 0.035, bl * 0.5 - 0.035]:
					mb.box(X(s * 0.1108, 0.09, z), Vector3(0.003, 0.15, 0.04), LIV.darkened(0.25), F_LIV)
					mb.box(X(s * 0.1112, 0.2, z), Vector3(0.003, 0.03, 0.025), GLASS, F_GLASS)
				mb.box(X(s * 0.1108, 0.17, 0), Vector3(0.003, 0.004, bl - 0.02), BRASS)
			mb.box(X(0, 0.275, 0), Vector3(0.215, 0.018, bl + 0.01), Color(0.32, 0.32, 0.34))
			mb.box(X(0, 0.293, 0), Vector3(0.17, 0.014, bl), Color(0.34, 0.34, 0.36))
			mb.box(X(0, 0.307, 0), Vector3(0.1, 0.01, bl - 0.02), Color(0.36, 0.36, 0.38))
			for z in [-bl * 0.25, 0.0, bl * 0.25]:
				mb.cyl(X(0, 0.312, z), 0.012, 0.012, 6, DARK)
			# gangways
			for s in [-1.0, 1.0]:
				mb.box(X(0, 0.09, s * (hz - 0.012)), Vector3(0.09, 0.17, 0.025), BLACK)
		"wagon_coal", "wagon_ore":
			var col := Color(0.24, 0.24, 0.26) if model == "wagon_coal" else Color(0.46, 0.26, 0.17)
			_open_box(mb, L, 0.16, col)
			for z in [-0.12, 0.12]:
				mb.lathe(X(0, 0.075, z), [[0.03, -0.06], [0.08, 0.0]], 4, col.darkened(0.3))
			mb.box(X(0.1135, 0.17, -hz + 0.12), Vector3(0.003, 0.03, 0.08), CREAM)
		"wagon_timber":
			mb.box(X(0, 0.08, 0), Vector3(0.22, 0.02, L - 0.03), Color(0.40, 0.30, 0.20))
			for k in 4:
				var z2 := -hz + 0.07 + (L - 0.14) * k / 3.0
				mb.box(X(0, 0.1, z2), Vector3(0.21, 0.015, 0.025), BLACK)
				for s in [-1.0, 1.0]:
					mb.box(X(s * 0.1, 0.1, z2), Vector3(0.014, 0.15, 0.014), BLACK)
		"wagon_steel":
			mb.box(X(0, 0.08, 0), Vector3(0.22, 0.02, L - 0.03), Color(0.30, 0.32, 0.36))
			for s in [-1.0, 1.0]:
				mb.box(X(s * 0.105, 0.1, 0), Vector3(0.01, 0.025, L - 0.05), Color(0.30, 0.32, 0.36))
				mb.box(X(s * 0.112, 0.085, 0), Vector3(0.004, 0.03, L - 0.05), YELLOW.darkened(0.2))
			var k2 := int(L / 0.16)
			for k in k2:
				var z3 := -L * 0.5 + 0.1 + (L - 0.2) * k / maxf(1.0, k2 - 1.0)
				for s in [-1.0, 1.0]:
					mb.box(X(s * 0.04, 0.1, z3), Vector3(0.02, 0.02, 0.1), DARK)
		"wagon_goods":
			var van := Color(0.55, 0.40, 0.30)
			var bl2 := L - 0.04
			mb.box(X(0, 0.08, 0), Vector3(0.22, 0.2, bl2), van)
			for s in [-1.0, 1.0]:
				for k in int(bl2 / 0.035):
					mb.box(X(s * 0.1105, 0.08, -bl2 * 0.5 + 0.02 + k * 0.035), Vector3(0.002, 0.2, 0.003), van.darkened(0.25))
				mb.box(X(s * 0.112, 0.1, 0), Vector3(0.003, 0.16, 0.16), van.darkened(0.12))
				mb.box(X(s * 0.1135, 0.095, 0), Vector3(0.003, 0.004, 0.17), BLACK)
				mb.box(X(s * 0.113, 0.21, -bl2 * 0.3), Vector3(0.003, 0.04, 0.12), LIV, F_LIV)
				mb.box(X(s * 0.112, 0.09, -bl2 * 0.5 + 0.03), Vector3(0.004, 0.19, 0.012), DARK)
				mb.box(X(s * 0.112, 0.09, bl2 * 0.5 - 0.03), Vector3(0.004, 0.19, 0.012), DARK)
			mb.box(X(0, 0.28, 0), Vector3(0.23, 0.014, L - 0.02), Color(0.36, 0.36, 0.37))
			mb.box(X(0, 0.294, 0), Vector3(0.16, 0.01, L - 0.03), Color(0.38, 0.38, 0.39))
	return mb.commit()

static func _open_box(mb: MB, L: float, h: float, col: Color) -> void:
	var hz := L * 0.5 - 0.025
	mb.box(X(0, 0.08, 0), Vector3(0.21, 0.02, L - 0.05), col.darkened(0.2))
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.1, 0.08, 0), Vector3(0.015, h, L - 0.05), col)
		mb.box(X(0, 0.08, s * hz), Vector3(0.21, h, 0.015), col)
		mb.box(X(s * 0.1, 0.08 + h, 0), Vector3(0.022, 0.008, L - 0.04), col.darkened(0.3))
		mb.box(X(0, 0.08 + h, s * hz), Vector3(0.22, 0.008, 0.022), col.darkened(0.3))
		for k in 5:
			mb.box(X(s * 0.108, 0.08, -hz + 0.02 + (2.0 * hz - 0.04) * k / 4.0), Vector3(0.006, h, 0.014), col.darkened(0.25))

# =============================================================================
# Loads (base at y = 0, height ~ full load; scaled by fill fraction)
# =============================================================================

static func load_mesh(cargo: int, L: float) -> ArrayMesh:
	var mb := MB.new()
	match cargo:
		C.Cargo.COAL, C.Cargo.IRON_ORE:
			var col := Color(0.1, 0.1, 0.11) if cargo == C.Cargo.COAL else Color(0.55, 0.27, 0.17)
			var hz := L * 0.5 - 0.05
			mb.box(X(0, 0, 0), Vector3(0.18, 0.1, L - 0.1), col)
			var top := 0.1
			var n := maxi(2, int(L / 0.12))
			for k in n:
				var z := -hz + (2.0 * hz) * (k + 0.5) / n
				mb.blob(X(0, top, z), Vector3(0.085, 0.045, hz / n * 1.1), col, 0.0, k + cargo * 7, 0.4, 0.4)
		C.Cargo.TIMBER:
			var n := 3
			for row in 2:
				for k in n:
					var x := -0.06 + 0.06 * k + (0.03 if row == 1 else 0.0)
					if row == 1 and k == n - 1:
						continue
					_zcyl(mb, x, 0.03 + row * 0.055, 0, 0.03, L - 0.06, 8, Color(0.55, 0.38, 0.22).darkened(0.05 * ((k + row) % 2)))
					_zdisc(mb, x, 0.03 + row * 0.055, -(L - 0.06) * 0.5 - 0.001, 0.026, 0.002, 8, Color(0.78, 0.62, 0.42))
			for z in [-L * 0.3, L * 0.3]:
				mb.box(X(0, 0.12, z), Vector3(0.2, 0.006, 0.01), DARK)
		C.Cargo.STEEL:
			var k2 := int(L / 0.16)
			for k in k2:
				var z := -L * 0.5 + 0.1 + (L - 0.2) * k / maxf(1.0, k2 - 1.0)
				mb.hcyl(X(0, 0.05, z), 0.05, 0.12, 12, Color(0.6, 0.66, 0.74), F_STEEL)
				mb.hcyl(X(0, 0.05, z), 0.022, 0.122, 8, Color(0.25, 0.26, 0.28))
		C.Cargo.GOODS:
			for k in 3:
				mb.box(X(0, 0, -0.1 + 0.1 * k), Vector3(0.12, 0.08, 0.08), Color(0.72, 0.55, 0.35))
	return mb.commit()

# =============================================================================
# Road vehicles (wheels are separate instances)
# =============================================================================

static func _arch(mb: MB, x: float, z: float, w: float) -> void:
	mb.box(X(x, 0.0, z), Vector3(w, 0.075, 0.095), BLACK)

static func bus() -> ArrayMesh:
	var mb := MB.new()
	var L := 0.5
	var hz := L * 0.5
	var w := 0.17
	# skirt and lower body
	mb.box(X(0, 0.022, 0), Vector3(w, 0.085, L), LIV, F_LIV)
	mb.box(X(0, 0.02, 0), Vector3(w + 0.002, 0.018, L + 0.004), Color(0.22, 0.22, 0.24))
	for wp in WHEELS["bus"]:
		_arch(mb, wp[0], wp[1], 0.03)
	for s in [-1.0, 1.0]:
		mb.box(X(s * (w * 0.5 + 0.001), 0.092, 0), Vector3(0.003, 0.012, L - 0.01), CREAM)
	# window band with pillars, upper body and a rounded roof
	mb.box(X(0, 0.105, 0.005), Vector3(w - 0.004, 0.065, L - 0.03), GLASS, F_GLASS)
	for s in [-1.0, 1.0]:
		for k in 7:
			mb.box(X(s * (w * 0.5 - 0.001), 0.105, -hz + 0.04 + k * 0.07), Vector3(0.004, 0.065, 0.012), LIV, F_LIV)
	mb.box(X(0, 0.17, 0), Vector3(w, 0.022, L), LIV, F_LIV)
	mb.box(X(0, 0.192, 0), Vector3(w - 0.016, 0.008, L - 0.02), CREAM)
	mb.box(X(0, 0.2, 0.02), Vector3(w - 0.05, 0.006, L - 0.12), CREAM.darkened(0.05))
	mb.box(X(0, 0.198, 0.17), Vector3(0.08, 0.02, 0.06), DARK)
	# front: big windscreen, destination blind, grille, bumper
	mb.box(X(0, 0.07, -hz - 0.002), Vector3(w - 0.02, 0.1, 0.004), GLASS, F_GLASS)
	mb.box(X(0, 0.172, -hz - 0.003), Vector3(w - 0.04, 0.018, 0.004), Color(1.0, 0.72, 0.18), F_GLOW)
	mb.box(X(0, 0.035, -hz - 0.002), Vector3(0.08, 0.025, 0.004), DARK)
	mb.box(X(0, 0.012, -hz - 0.006), Vector3(w + 0.006, 0.02, 0.012), Color(0.2, 0.2, 0.21))
	for s in [-1.0, 1.0]:
		mb.box(X(s * 0.093, 0.13, -hz + 0.01), Vector3(0.016, 0.004, 0.006), BLACK)
		mb.box(X(s * 0.1, 0.115, -hz + 0.01), Vector3(0.004, 0.03, 0.012), BLACK)
	# passenger door on the kerb side, rear engine grille
	mb.box(X(w * 0.5 + 0.0015, 0.07, -hz + 0.06), Vector3(0.003, 0.12, 0.06), GLASS.darkened(0.2), F_GLASS)
	mb.box(X(w * 0.5 + 0.002, 0.07, -hz + 0.06), Vector3(0.003, 0.12, 0.004), Color(0.7, 0.7, 0.7))
	mb.box(X(0, 0.04, hz + 0.002), Vector3(0.12, 0.04, 0.004), DARK)
	mb.box(X(0, 0.12, hz + 0.002), Vector3(w - 0.03, 0.04, 0.004), GLASS, F_GLASS)
	_lamps(mb, -hz - 0.002, hz + 0.002, 0.048, 0.065)
	return mb.commit()

static func truck(model: String, cargo: int) -> ArrayMesh:
	var mb := MB.new()
	var heavy := model == "truck_heavy"
	var L: float = C.VEHICLES[model].length
	var hz := L * 0.5
	var w := 0.17 if heavy else 0.15
	var cab_l := 0.13 if heavy else 0.12
	var cab_z := -hz + cab_l * 0.5
	# chassis, mudguards, fuel tank
	mb.box(X(0, 0.03, 0), Vector3(w - 0.05, 0.03, L - 0.02), BLACK)
	for wp in WHEELS[model]:
		mb.box(X(wp[0], 0.075, wp[1]), Vector3(0.036, 0.006, 0.09), BLACK)
	mb.box(X(-w * 0.5 + 0.02, 0.025, cab_z + cab_l * 0.5 + 0.04), Vector3(0.025, 0.03, 0.06), METAL, F_STEEL)
	# cab with windscreen, side windows, grille, bumper, mirrors and roof lights
	mb.box(X(0, 0.035, cab_z), Vector3(w, 0.15, cab_l), LIV, F_LIV)
	mb.box(X(0, 0.185, cab_z + 0.005), Vector3(w - 0.01, 0.012, cab_l - 0.01), LIV.darkened(0.15), F_LIV)
	mb.box(X(0, 0.12, -hz - 0.001), Vector3(w - 0.025, 0.055, 0.003), GLASS, F_GLASS)
	for s in [-1.0, 1.0]:
		mb.box(X(s * w * 0.5, 0.12, cab_z + 0.01), Vector3(0.003, 0.045, cab_l * 0.55), GLASS, F_GLASS)
		mb.box(X(s * (w * 0.5 + 0.012), 0.11, -hz + 0.02), Vector3(0.006, 0.03, 0.01), BLACK)
		mb.box(X(s * (w * 0.5 + 0.006), 0.13, -hz + 0.022), Vector3(0.012, 0.003, 0.003), BLACK)
	for k in 3:
		mb.box(X(-0.03 + k * 0.03, 0.198, -hz + 0.015), Vector3(0.012, 0.008, 0.006), Color(1.0, 0.6, 0.15), F_LAMP)
	mb.box(X(0, 0.06, -hz - 0.002), Vector3(w - 0.05, 0.04, 0.004), Color(0.7, 0.7, 0.72), F_STEEL)
	for k in 3:
		mb.box(X(0, 0.068 + k * 0.012, -hz - 0.004), Vector3(w - 0.06, 0.004, 0.003), DARK)
	mb.box(X(0, 0.025, -hz - 0.006), Vector3(w + 0.004, 0.022, 0.012), Color(0.24, 0.24, 0.25))
	# exhaust stack behind the cab
	mb.cyl(X(w * 0.5 - 0.012, 0.1, cab_z + cab_l * 0.5 + 0.008), 0.009, 0.13, 6, STEEL, F_STEEL)
	# body
	var bl := L - cab_l - 0.03
	var bz := hz - bl * 0.5
	match cargo:
		C.Cargo.COAL, C.Cargo.IRON_ORE:
			var col := Color(0.55, 0.45, 0.2) if heavy else Color(0.5, 0.36, 0.2)
			mb.box(X(0, 0.06, bz), Vector3(w, 0.02, bl), col.darkened(0.2))
			for s in [-1.0, 1.0]:
				mb.box(X(s * (w * 0.5 - 0.006), 0.06, bz), Vector3(0.012, 0.1, bl), col)
				mb.box(X(0, 0.06, bz + s * (bl * 0.5 - 0.006)), Vector3(w, 0.1, 0.012), col)
				for k in 4:
					mb.box(X(s * (w * 0.5 + 0.001), 0.06, bz - bl * 0.4 + bl * 0.8 * k / 3.0), Vector3(0.004, 0.1, 0.01), col.darkened(0.25))
			mb.box(X(0, 0.17, bz - bl * 0.5 - 0.005), Vector3(w, 0.01, 0.04), col.darkened(0.2))
		C.Cargo.TIMBER, C.Cargo.STEEL:
			mb.box(X(0, 0.06, bz), Vector3(w, 0.02, bl), Color(0.36, 0.30, 0.24))
			if cargo == C.Cargo.TIMBER:
				for k in 3:
					for s in [-1.0, 1.0]:
						mb.box(X(s * (w * 0.5 - 0.008), 0.08, bz - bl * 0.4 + bl * 0.4 * k), Vector3(0.012, 0.11, 0.012), BLACK)
			else:
				for s in [-1.0, 1.0]:
					mb.box(X(s * (w * 0.5 - 0.004), 0.08, bz), Vector3(0.008, 0.02, bl), YELLOW.darkened(0.3))
			mb.box(X(0, 0.08, hz - bl - 0.004), Vector3(w, 0.08, 0.01), DARK)
		_:
			mb.box(X(0, 0.06, bz), Vector3(w + 0.004, 0.16, bl), CREAM)
			for s in [-1.0, 1.0]:
				mb.box(X(s * (w * 0.5 + 0.003), 0.15, bz), Vector3(0.003, 0.035, bl * 0.7), LIV, F_LIV)
				mb.box(X(s * (w * 0.5 + 0.003), 0.065, bz), Vector3(0.003, 0.006, bl), Color(0.6, 0.58, 0.52))
			mb.box(X(0, 0.14, hz + 0.003), Vector3(0.004, 0.15, 0.003), Color(0.6, 0.58, 0.52))
	_lamps(mb, -hz - 0.002, hz, 0.06, w * 0.36)
	return mb.commit()

static func wheel() -> ArrayMesh:
	var mb := MB.new()
	mb.hcyl(Transform3D(), WHEEL_R, 0.03, 12, Color(0.07, 0.07, 0.08))
	mb.hcyl(Transform3D(), WHEEL_R * 0.62, 0.034, 10, Color(0.62, 0.62, 0.64), F_STEEL)
	mb.hcyl(Transform3D(), WHEEL_R * 0.25, 0.038, 6, Color(0.3, 0.3, 0.32))
	for k in 4:
		var a := TAU * k / 4.0
		mb.box(Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO).translated_local(Vector3(0, WHEEL_R * 0.4, 0)), Vector3(0.039, 0.004, 0.004), Color(0.4, 0.4, 0.42))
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
	mb.box(X(0, -0.015, 0), Vector3(0.03, 0.03, 0.012), Color(1, 1, 1), F_GLOW)
	return mb.commit()

static func barrier() -> ArrayMesh:
	var mb := MB.new()
	# arm along +x from the pivot
	for k in 4:
		var col := Color(0.92, 0.9, 0.88) if k % 2 == 0 else Color(0.85, 0.12, 0.1)
		mb.box(X(0.05 + 0.09 * k, -0.007, 0), Vector3(0.09, 0.014, 0.014), col)
	return mb.commit()
