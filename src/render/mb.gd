class_name MB
extends RefCounted
## Procedural low-poly mesh builder. Faces get flat normals; winding is fixed
## automatically from an outward hint so primitives are always front-facing.
## UV.x carries a material flag (see shaders/obj.gdshader).

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()

func clear() -> void:
	v.clear(); n.clear(); c.clear(); uv.clear()

func is_empty() -> bool:
	return v.is_empty()

func tri(a: Vector3, b: Vector3, cc: Vector3, col: Color, flag: float = 0.0, hint := Vector3.ZERO) -> void:
	var nn := (cc - a).cross(b - a)
	if hint != Vector3.ZERO and nn.dot(hint) < 0.0:
		var t := b; b = cc; cc = t
		nn = -nn
	if nn.length_squared() < 1e-12:
		return
	nn = nn.normalized()
	v.append(a); v.append(b); v.append(cc)
	n.append(nn); n.append(nn); n.append(nn)
	c.append(col); c.append(col); c.append(col)
	var f := Vector2(flag, 0)
	uv.append(f); uv.append(f); uv.append(f)

## Smooth-shaded triangle with explicit per-vertex normals/colours (terrain).
func tri_n(a: Vector3, b: Vector3, cc: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, ccol: Color) -> void:
	v.append(a); v.append(b); v.append(cc)
	n.append(na); n.append(nb); n.append(nc)
	c.append(ca); c.append(cb); c.append(ccol)
	uv.append(Vector2.ZERO); uv.append(Vector2.ZERO); uv.append(Vector2.ZERO)

func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, col: Color, flag: float = 0.0, hint := Vector3.ZERO) -> void:
	if hint == Vector3.ZERO:
		hint = (cc - a).cross(b - a)
	tri(a, b, cc, col, flag, hint)
	tri(a, cc, d, col, flag, hint)

## Box centred on local x/z, spanning y 0..size.y.
func box(xf: Transform3D, size: Vector3, col: Color, flag: float = 0.0, bottom: bool = false, top_col = null) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var sy := size.y
	var p := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz),
		Vector3(-hx, sy, -hz), Vector3(hx, sy, -hz), Vector3(hx, sy, hz), Vector3(-hx, sy, hz)]
	for i in 8:
		p[i] = xf * p[i]
	var ctr := xf * Vector3(0, sy * 0.5, 0)
	var tc: Color = top_col if top_col != null else col
	_face4(p[4], p[5], p[6], p[7], tc, flag, ctr)
	_face4(p[0], p[1], p[5], p[4], col, flag, ctr)
	_face4(p[1], p[2], p[6], p[5], col.darkened(0.06), flag, ctr)
	_face4(p[2], p[3], p[7], p[6], col, flag, ctr)
	_face4(p[3], p[0], p[4], p[7], col.darkened(0.06), flag, ctr)
	if bottom:
		_face4(p[0], p[1], p[2], p[3], col.darkened(0.3), flag, ctr)

func _face4(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, col: Color, flag: float, ctr: Vector3) -> void:
	var mid := (a + b + cc + d) * 0.25
	quad(a, b, cc, d, col, flag, mid - ctr)

## Gable roof with the ridge along local x, base at y0.
func gable(xf: Transform3D, w: float, d: float, y0: float, h: float, col: Color, gable_col: Color) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var a := xf * Vector3(-hx, y0, hz)
	var b := xf * Vector3(hx, y0, hz)
	var e := xf * Vector3(hx, y0, -hz)
	var f := xf * Vector3(-hx, y0, -hz)
	var r0 := xf * Vector3(-hx, y0 + h, 0)
	var r1 := xf * Vector3(hx, y0 + h, 0)
	var ctr := xf * Vector3(0, y0, 0)
	quad(a, r0, r1, b, col, 0.0, ((a + b) * 0.5 + (r0 + r1) * 0.5) * 0.5 - ctr)
	quad(e, r1, r0, f, col.darkened(0.12), 0.0, ((e + f) * 0.5 + (r0 + r1) * 0.5) * 0.5 - ctr)
	tri(b, r1, e, gable_col, 0.0, xf.basis * Vector3(1, 0, 0))
	tri(f, r0, a, gable_col, 0.0, xf.basis * Vector3(-1, 0, 0))

## Pyramid / hip roof.
func pyramid(xf: Transform3D, w: float, d: float, y0: float, h: float, col: Color) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var p := [xf * Vector3(-hx, y0, -hz), xf * Vector3(hx, y0, -hz), xf * Vector3(hx, y0, hz), xf * Vector3(-hx, y0, hz)]
	var top := xf * Vector3(0, y0 + h, 0)
	var ctr := xf * Vector3(0, y0, 0)
	for i in 4:
		var a: Vector3 = p[i]
		var b: Vector3 = p[(i + 1) % 4]
		tri(a, top, b, col.darkened(0.08 * (i % 2)), 0.0, (a + b) * 0.5 - ctr + Vector3(0, 0.01, 0))

## While set, round solids are built with half the sides (vehicle LOD meshes).
static var lod := false

static func sd(sides: int) -> int:
	return maxi(mini(sides, 4), sides / 2) if lod else sides

## Vertical cylinder / frustum. r1 < 0 means same as r0.
func cyl(xf: Transform3D, r0: float, h: float, sides: int, col: Color, flag: float = 0.0, r1: float = -1.0, cap: bool = true) -> void:
	_cyl(xf, r0, h, sd(sides), col, flag, r1, cap)

func _cyl(xf: Transform3D, r0: float, h: float, sides: int, col: Color, flag: float, r1: float, cap: bool) -> void:
	if r1 < 0.0:
		r1 = r0
	var ctr := xf * Vector3(0, h * 0.5, 0)
	var top_c := xf * Vector3(0, h, 0)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var b0 := xf * Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := xf * Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := xf * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := xf * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var mid := (b0 + b1 + t0 + t1) * 0.25
		var shade := 1.0 - 0.12 * absf(sin((a0 + a1) * 0.5))
		quad(b0, t0, t1, b1, Color(col.r * shade, col.g * shade, col.b * shade), flag, mid - ctr)
		if cap and r1 > 0.0:
			tri(t0, top_c, t1, col.lightened(0.05), flag, xf.basis * Vector3.UP)

## Profile-of-revolution solid: rings = [[radius, y], ...] bottom to top.
func lathe(xf: Transform3D, rings: Array, sides: int, col: Color, flag: float = 0.0) -> void:
	sides = sd(sides)
	for r in range(rings.size() - 1):
		var ra: float = rings[r][0]
		var ya: float = rings[r][1]
		var rb: float = rings[r + 1][0]
		var yb: float = rings[r + 1][1]
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var p0 := xf * Vector3(cos(a0) * ra, ya, sin(a0) * ra)
			var p1 := xf * Vector3(cos(a1) * ra, ya, sin(a1) * ra)
			var q0 := xf * Vector3(cos(a0) * rb, yb, sin(a0) * rb)
			var q1 := xf * Vector3(cos(a1) * rb, yb, sin(a1) * rb)
			var outward := xf.basis * Vector3(cos((a0 + a1) * 0.5), (ra - rb) * 0.5, sin((a0 + a1) * 0.5))
			if rb < 0.001:
				tri(p0, q0, p1, col, flag, outward)
			else:
				quad(p0, q0, q1, p1, col, flag, outward)

## Horizontal cylinder along local x (wheels, boilers, tanks).
func hcyl(xf: Transform3D, r: float, length: float, sides: int, col: Color, flag: float = 0.0) -> void:
	sides = sd(sides)
	var rot := xf * Transform3D(Basis(Vector3(0, 0, 1), -PI / 2), Vector3(-length * 0.5, 0, 0))
	_cyl(rot, r, length, sides, col, flag, -1.0, true)
	# cap at the start
	var ctr := rot * Vector3(0, 0, 0)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		tri(rot * Vector3(cos(a0) * r, 0, sin(a0) * r), ctr, rot * Vector3(cos(a1) * r, 0, sin(a1) * r), col.darkened(0.1), flag, rot.basis * Vector3.DOWN)

const _ICO_F := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
	[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]

## Lumpy low-poly ball (displaced icosahedron), centred at xf.origin, with
## faces shaded lighter on top and darker below (baked ambient light).
func blob(xf: Transform3D, size: Vector3, col: Color, flag: float = 0.0, seed_v: int = 0, shade := 0.45, lumpy := 0.28) -> void:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var raw := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var pts := []
	for k in 12:
		var h := float(((seed_v * 7919 + k * 104729) * 2654435761) & 0xFFFF) / 65535.0
		var d: Vector3 = (raw[k] as Vector3).normalized() * (1.0 + (h - 0.5) * lumpy)
		pts.append(xf * Vector3(d.x * size.x, d.y * size.y, d.z * size.z))
	var ctr := xf.origin
	for f in _ICO_F:
		var a: Vector3 = pts[f[0]]
		var b: Vector3 = pts[f[1]]
		var c2: Vector3 = pts[f[2]]
		var mid := (a + b + c2) / 3.0
		var ny := clampf((mid - ctr).normalized().y, -1.0, 1.0)
		var k2 := 1.0 - shade * 0.5 + shade * 0.5 * ny
		tri(a, b, c2, Color(col.r * k2, col.g * k2, col.b * k2), flag, mid - ctr)

func commit(mesh: ArrayMesh = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if v.is_empty():
		return mesh
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
