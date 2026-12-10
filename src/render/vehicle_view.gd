class_name VehicleView
extends Node3D
## Draws every vehicle with one MultiMesh per model (plus wheels, cargo loads,
## headlight pools and smoke puffs), signal lamps and level-crossing barriers.
## Instance buffers are rebuilt each frame from the simulation state.

const STRIDE := 16
const MAX_PUFFS := 900
const LIVERY := {
	"loco_steam": Color(1.78, 1.78, 1.78), "loco_diesel": Color(0.32, 0.62, 1.65),
	"wagon_pass": Color(1.25, 0.32, 0.26), "wagon_goods": Color(0.32, 0.62, 1.65),
	"bus": Color(1.7, 1.05, 0.22), "truck_light": Color(0.35, 0.7, 1.55), "truck_heavy": Color(1.5, 0.38, 0.26),
}

var world: World
var rig: CameraRig
var night := 0.0
var selected = null
var mat: ShaderMaterial
var beam_mat: ShaderMaterial
var puff_mat: ShaderMaterial
var kinds := {}
var _units: Array = []
var _puff_pos := PackedVector3Array()
var _puff_vel := PackedVector3Array()
var _puff_age := PackedFloat32Array()
var _puff_life := PackedFloat32Array()
var _puff_size := PackedFloat32Array()
var _puff_col := PackedColorArray()
var _puff_next := 0
var _spawn_acc := {}
var _signals: Array = []
var _crossings: Array = []      # {t, pivots: [[pos, dir_closed, axis]], phase}
var _sig_timer := 0.0
var _sig_state := {}
var _blink := 0.0
var marker: MeshInstance3D
var _t := 0.0
var cull := true
var cull_dist := 140.0
## Vehicles further than this from the camera (tiles) use the reduced meshes.
const LOD_DIST := 12.0
var _cam_pos := Vector3.ZERO
var drawn := 0

func setup(w: World, camera_rig: CameraRig) -> void:
	world = w
	rig = camera_rig
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/vehicle.gdshader")
	beam_mat = ShaderMaterial.new()
	beam_mat.shader = load("res://shaders/beam.gdshader")
	puff_mat = ShaderMaterial.new()
	puff_mat.shader = load("res://shaders/puff.gdshader")
	_puff_pos.resize(MAX_PUFFS)
	_puff_vel.resize(MAX_PUFFS)
	_puff_age.resize(MAX_PUFFS)
	_puff_life.resize(MAX_PUFFS)
	_puff_size.resize(MAX_PUFFS)
	_puff_col.resize(MAX_PUFFS)
	_puff_life.fill(0.0)
	_make_lod("loco_steam", VehicleMesher.steam)
	_make_lod("loco_diesel", VehicleMesher.diesel)
	_make_lod("steam_wheel", VehicleMesher.steam_wheel)
	_make_kind("steam_rod", VehicleMesher.steam_rod(), mat)
	_make_kind("steam_main_rod", VehicleMesher.steam_main_rod(), mat, false)
	for m in C.WAGONS:
		_make_lod(m, VehicleMesher.wagon.bind(m))
		var cg: int = C.VEHICLES[m].cargo
		if VehicleMesher.LOAD_BASE.has(m):
			_make_kind("load_" + m, VehicleMesher.load_mesh(cg, C.VEHICLES[m].length), mat)
	_make_lod("bus", VehicleMesher.bus)
	for m in ["truck_light", "truck_heavy"]:
		for c in C.VEHICLES[m].cargos:
			_make_lod("%s:%d" % [m, c], VehicleMesher.truck.bind(m, c))
			if c != C.Cargo.GOODS:
				_make_kind("tload_%s:%d" % [m, c], VehicleMesher.load_mesh(c, C.VEHICLES[m].length - 0.16), mat)
	_make_lod("wheel", VehicleMesher.wheel)
	_make_kind("beam", VehicleMesher.beam(), beam_mat, false)
	_make_kind("puff", VehicleMesher.puff(), puff_mat, false)
	_make_kind("lamp", VehicleMesher.lamp(), mat, false)
	_make_kind("barrier", VehicleMesher.barrier(), mat)
	marker = MeshInstance3D.new()
	marker.mesh = _ring_mesh()
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	add_child(marker)
	w.tiles_changed.connect(func(_r): _refresh_static())
	_refresh_static()

## A model and its reduced copy (key + "~": half the sides on round parts, no
## small fittings), drawn for vehicles further than LOD_DIST from the camera.
func _make_lod(key: String, build: Callable) -> void:
	_make_kind(key, build.call(), mat)
	MB.lod = true
	_make_kind(key + "~", build.call(), mat)
	MB.lod = false

func _make_kind(key: String, mesh: Mesh, material: Material, shadows := true) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 16
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.custom_aabb = AABB(Vector3(-20, -20, -20), Vector3(world.map.w + 40, 80, world.map.h + 40))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	var buf := PackedFloat32Array()
	buf.resize(16 * STRIDE)
	kinds[key] = {"mm": mm, "mmi": mmi, "buf": buf, "n": 0, "cap": 16}

func _put(key: String, xf: Transform3D, custom: Color) -> void:
	var k: Dictionary = kinds[key]
	var n: int = k.n
	if n >= k.cap:
		var cap: int = k.cap * 2
		k.cap = cap
		k.buf.resize(cap * STRIDE)
		k.mm.instance_count = cap
	var b: PackedFloat32Array = k.buf
	var o := n * STRIDE
	var bs := xf.basis
	b[o] = bs.x.x; b[o + 1] = bs.y.x; b[o + 2] = bs.z.x; b[o + 3] = xf.origin.x
	b[o + 4] = bs.x.y; b[o + 5] = bs.y.y; b[o + 6] = bs.z.y; b[o + 7] = xf.origin.y
	b[o + 8] = bs.x.z; b[o + 9] = bs.y.z; b[o + 10] = bs.z.z; b[o + 11] = xf.origin.z
	b[o + 12] = custom.r; b[o + 13] = custom.g; b[o + 14] = custom.b; b[o + 15] = custom.a
	k.buf = b
	k.n = n + 1

func _flush() -> void:
	for key in kinds:
		var k: Dictionary = kinds[key]
		var mm: MultiMesh = k.mm
		if k.n > 0 or mm.visible_instance_count != 0:
			mm.buffer = k.buf
			mm.visible_instance_count = k.n
		k.n = 0

# =============================================================================
# Per-frame
# =============================================================================

func _process(dt: float) -> void:
	if world == null:
		return
	_t += dt
	_blink += dt
	drawn = 0
	var focus := rig.target if rig else Vector3(64, 0, 64)
	var radius := minf(rig.dist * 1.9 + 10.0, cull_dist) if rig else 1e9
	var r2 := radius * radius
	var show_beams := night > 0.15
	var cam := get_viewport().get_camera_3d()
	_cam_pos = cam.global_position if cam else Vector3(1e6, 1e6, 1e6)
	for v in world.vehicle_order:
		if v.in_depot:
			continue
		var tint: Color = _tint(v)
		if v.is_train:
			var hp: Vector3 = v.point_at(v.head)
			if cull and Vector2(hp.x - focus.x, hp.z - focus.z).length_squared() > r2 + v.length * v.length * 4.0:
				continue
			_draw_train(v, tint, show_beams, dt)
		else:
			var p: Vector3 = v.world_position()
			if cull and Vector2(p.x - focus.x, p.z - focus.z).length_squared() > r2:
				continue
			_draw_road(v, tint, show_beams, dt)
		drawn += 1
	_update_puffs(dt)
	_sig_timer -= dt
	if _sig_timer <= 0.0:
		_sig_timer = 0.15
		_update_signal_states()
	_draw_signals()
	_draw_crossings(dt)
	_flush()
	_update_marker()

func _tint(v) -> Color:
	var base: Color = LIVERY.get(v.units[0].m if not v.is_train else v.lead_model(), Color(1.7, 1.7, 1.7))
	var f := 0.92 + 0.16 * fmod(v.id * 0.618, 1.0)
	return Color(base.r * f, base.g * f, base.b * f, 1.0)

func _draw_train(t: Train, tint: Color, beams: bool, dt: float) -> void:
	t.unit_transforms(_units)
	var lo := t.point_at(t.head).distance_squared_to(_cam_pos) > LOD_DIST * LOD_DIST
	var sfx := "~" if lo else ""
	for e in _units:
		if not e[1]:
			continue
		var xf: Transform3D = e[0]
		var u: Dictionary = t.units[e[2]]
		var m: String = u.m
		var ut: Color = LIVERY.get(m, tint) if C.VEHICLES[m].kind == C.VKind.WAGON else tint
		_put(m + sfx, xf, Color(ut.r, ut.g, ut.b, 1.0))
		if u.cap > 0 and kinds.has("load_" + m):
			var fill := float(t.cargo_amount(u)) / float(u.cap)
			if fill > 0.02:
				var lx := xf * Transform3D(Basis().scaled(Vector3(1, fill, 1)), Vector3(0, VehicleMesher.LOAD_BASE[m], 0))
				_put("load_" + m, lx, Color(1, 1, 1, 1))
		if e[2] == 0 and C.VEHICLES[m].kind == C.VKind.LOCO:
			var fwd: Vector3 = -xf.basis.z if not u.flip else xf.basis.z
			if beams:
				var bx := Transform3D(Basis.looking_at(fwd, Vector3.UP), xf.origin + fwd * (C.VEHICLES[m].length * 0.5) + Vector3(0, 0.02, 0))
				_put("beam", bx, Color(1, 1, 1, 1))
		if C.VEHICLES[m].kind == C.VKind.LOCO:
			_loco_smoke(t, m, xf, u.flip, dt)
			if m == "loco_steam":
				_steam_gear(t, xf, u.flip, tint, lo)

## Spoked driving wheels turning with the distance run, coupling rods riding
## on the crank pins (quartered: the two sides are 90 degrees apart) and
## connecting rods back to the crossheads.
func _steam_gear(t: Train, xf: Transform3D, flip: bool, tint: Color, lo: bool) -> void:
	var r := VehicleMesher.STEAM_DRIVER_R
	var a: float = (t.head / r) * (1.0 if flip else -1.0)
	var wb := Basis(Vector3.RIGHT, a)
	var custom := Color(tint.r, tint.g, tint.b, 1.0)
	for z in VehicleMesher.STEAM_DRIVERS:
		_put("steam_wheel~" if lo else "steam_wheel", xf * Transform3D(wb, Vector3(0, r, z)), custom)
	if lo:
		return
	var zs: Array = VehicleMesher.STEAM_DRIVERS
	var mid: float = (zs[0] + zs[2]) * 0.5
	var rc := VehicleMesher.STEAM_CRANK
	for s in [-1.0, 1.0]:
		var ph := a + (PI * 0.5 if s > 0.0 else 0.0)
		var off := Vector3(0, cos(ph) * rc, sin(ph) * rc)
		var x: float = s * VehicleMesher.STEAM_ROD_X
		_put("steam_rod", xf * Transform3D(Basis(), Vector3(x, r, mid) + off), Color(1, 1, 1, 1))
		var pin := Vector3(x + s * 0.008, r + off.y, float(zs[1]) + off.z)
		var head := Vector3(x + s * 0.008, 0.083, VehicleMesher.STEAM_CROSSHEAD_Z + off.z)
		var d := head - pin
		var rb := Basis.looking_at(d.normalized(), Vector3.UP) * Basis.from_scale(Vector3(1, 1, d.length()))
		_put("steam_main_rod", xf * Transform3D(rb, pin), Color(1, 1, 1, 1))

func _loco_smoke(t: Train, m: String, xf: Transform3D, _flip: bool, dt: float) -> void:
	var key := t.id * 16 + 1
	var acc: float = _spawn_acc.get(key, randf())
	if m == "loco_steam":
		var moving: float = clampf(t.speed / 3.3, 0.0, 1.0)
		acc += dt * (1.2 + moving * 7.0)
		while acc >= 1.0:
			acc -= 1.0
			var p := xf * Vector3(0, 0.37, -0.345)
			var g := 0.86 + randf() * 0.1
			_spawn_puff(p, Vector3(randf_range(-0.05, 0.05), 0.35 + moving * 0.2, randf_range(-0.05, 0.05)), 2.2 + randf(), 0.08, Color(g, g, g, 0.55))
	else:
		var working := t.speed > 0.05 and t.speed < t.max_speed() * 0.9
		acc += dt * (2.0 if working else 0.3)
		while acc >= 1.0:
			acc -= 1.0
			var p2 := xf * Vector3(0, 0.34, 0.04)
			_spawn_puff(p2, Vector3(0, 0.3, 0), 1.4, 0.05, Color(0.25, 0.25, 0.26, 0.35))
	_spawn_acc[key] = acc

func _draw_road(v: RoadVehicle, tint: Color, beams: bool, dt: float) -> void:
	var xf := v.transform()
	var m := v.model()
	var key := m if m == "bus" else "%s:%d" % [m, v.units[0].c]
	var sfx := "~" if xf.origin.distance_squared_to(_cam_pos) > LOD_DIST * LOD_DIST else ""
	_put(key + sfx, xf, tint)
	var u: Dictionary = v.units[0]
	if m != "bus":
		var lk := "tload_%s:%d" % [m, u.c]
		if kinds.has(lk):
			var fill := float(v.cargo_amount(u)) / float(u.cap)
			if fill > 0.02:
				var cab: float = 0.13 if m == "truck_heavy" else 0.12
				var off := Vector3(0, VehicleMesher.LOAD_BASE[m], cab * 0.5 + 0.015)
				_put(lk, xf * Transform3D(Basis().scaled(Vector3(0.75, fill, 1.0)), off), Color(1, 1, 1, 1))
	var ang := v.odo / VehicleMesher.WHEEL_R
	var wb := Basis(Vector3.RIGHT, -ang)
	for wpos in VehicleMesher.WHEELS[m]:
		_put("wheel" + sfx, xf * Transform3D(wb, Vector3(wpos[0], VehicleMesher.WHEEL_R, wpos[1])), Color(1, 1, 1, 1))
	if beams:
		var L: float = v.length
		_put("beam", xf * Transform3D(Basis(), Vector3(0, -0.0, -L * 0.5)), Color(1, 1, 1, 1))
	# exhaust when pulling away
	if v.speed > 0.02 and v.speed < 1.2:
		var k := v.id * 16 + 2
		var acc: float = _spawn_acc.get(k, randf()) + dt * 2.5
		if acc >= 1.0:
			acc -= 1.0
			var hz: float = v.length * 0.5
			_spawn_puff(xf * Vector3(0.05, 0.05, hz), Vector3(0, 0.15, 0), 1.0, 0.03, Color(0.4, 0.4, 0.42, 0.3))
		_spawn_acc[k] = acc

# =============================================================================
# Puffs
# =============================================================================

## A burst of builders' dust where a town has just put up a new building.
func construction_dust(tile: int) -> void:
	var map := world.map
	var x := tile % map.w
	var y := tile / map.w
	var base := Vector3(x + 0.5, map.surface_y(x, y, 0.5, 0.5), y + 0.5)
	for k in 14:
		var a := randf() * TAU
		var r := randf_range(0.1, 0.45)
		var p := base + Vector3(cos(a) * r, randf_range(0.02, 0.25), sin(a) * r)
		var g := randf_range(0.72, 0.86)
		_spawn_puff(p, Vector3(cos(a) * 0.12, randf_range(0.08, 0.22), sin(a) * 0.12), randf_range(1.8, 3.2), randf_range(0.12, 0.2), Color(g, g * 0.94, g * 0.84, 0.5))

func _spawn_puff(p: Vector3, vel: Vector3, life: float, size: float, col: Color) -> void:
	var i := _puff_next
	_puff_next = (_puff_next + 1) % MAX_PUFFS
	_puff_pos[i] = p
	_puff_vel[i] = vel
	_puff_age[i] = 0.0
	_puff_life[i] = life
	_puff_size[i] = size
	_puff_col[i] = col

func _update_puffs(dt: float) -> void:
	var wind := Vector3(0.08, 0, 0.05)
	for i in MAX_PUFFS:
		var life := _puff_life[i]
		if life <= 0.0:
			continue
		var age := _puff_age[i] + dt
		if age >= life:
			_puff_life[i] = 0.0
			continue
		_puff_age[i] = age
		var v := _puff_vel[i]
		_puff_pos[i] += (v + wind * age) * dt
		_puff_vel[i] = v * (1.0 - 0.6 * dt)
		var f := age / life
		var s := _puff_size[i] * (1.0 + f * 3.5)
		var c := _puff_col[i]
		_put("puff", Transform3D(Basis().scaled(Vector3(s, s, s)), _puff_pos[i]), Color(c.r, c.g, c.b, c.a * (1.0 - f) * minf(1.0, age * 6.0)))

# =============================================================================
# Signals and crossings
# =============================================================================

func _refresh_static() -> void:
	_signals.clear()
	var map := world.map
	for key in map.signals:
		for h in InfraMesher.signal_heads(map, key):
			_signals.append(h)
	var old := {}
	for c in _crossings:
		old[c.t] = c.phase
	_crossings.clear()
	for i in map.w * map.h:
		if map.rail[i] == 0 or map.road[i] == 0:
			continue
		var x := i % map.w
		var y := i / map.w
		var road_ns: bool = (map.road[i] & 5) != 0
		var along := Vector3(0, 0, 1) if road_ns else Vector3(1, 0, 0)
		var across := Vector3(1, 0, 0) if road_ns else Vector3(0, 0, 1)
		var ctr := Vector3(x + 0.5, map.surface_y(x, y, 0.5, 0.5) + 0.2, y + 0.5)
		var piv: Array = []
		for s in [-1.0, 1.0]:
			var p: Vector3 = ctr + along * (0.36 * s) + across * (0.3 * s)
			piv.append([p, -across * s, along])
		_crossings.append({"t": i, "piv": piv, "phase": old.get(i, 0.0)})

func _update_signal_states() -> void:
	_sig_state.clear()
	for h in _signals:
		_sig_state[h.key * 4 + h.bit] = world.rail.signal_state(h.key, h.bit)

func _draw_signals() -> void:
	for h in _signals:
		var green: bool = _sig_state.get(h.key * 4 + h.bit, true)
		var d: Vector3 = h.dir
		var p: Vector3 = h.pos + Vector3(0, 0.42 if green else 0.38, 0) - d * 0.03
		var yaw := atan2(-d.x, -d.z)
		var col := Color(0.15, 1.0, 0.35) if green else Color(1.0, 0.12, 0.08)
		_put("lamp", Transform3D(Basis(Vector3.UP, yaw), p), col)

func _draw_crossings(dt: float) -> void:
	var on := fmod(_blink, 0.8) < 0.4
	for c in _crossings:
		var closed := world.rail.crossing_closed(c.t)
		c.phase = move_toward(c.phase, 1.0 if closed else 0.0, dt * 1.6)
		var ang: float = (1.0 - c.phase) * 1.35
		for pv in c.piv:
			var p: Vector3 = pv[0]
			var dirc: Vector3 = pv[1]
			var axis: Vector3 = pv[2]
			# Arm points along dirc when closed, rotates upward when open.
			var x_axis := dirc.normalized()
			var up := Vector3.UP
			var arm := x_axis * cos(ang) + up * sin(ang)
			var z_axis := arm.cross(up).normalized() if absf(arm.dot(up)) < 0.99 else axis
			var y_axis := z_axis.cross(arm).normalized()
			_put("barrier", Transform3D(Basis(arm, y_axis, z_axis), p), Color(1, 1, 1, 1))
			if c.phase > 0.05:
				_put("lamp", Transform3D(Basis(), p + Vector3(0, -0.06, 0) - dirc * 0.02), Color(1, 0.1, 0.05) if on else Color(0.15, 0.02, 0.02))

# =============================================================================
# Selection and picking
# =============================================================================

func _ring_mesh() -> ArrayMesh:
	var mb := MB.new()
	var n := 32
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var r0 := 0.42
		var r1 := 0.5
		var p0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var q0 := Vector3(cos(a0) * r1, 0, sin(a0) * r1)
		var q1 := Vector3(cos(a1) * r1, 0, sin(a1) * r1)
		mb.quad(p0, q0, q1, p1, Color(1.0, 0.85, 0.2), 3.0, Vector3.UP)
	return mb.commit()

func _update_marker() -> void:
	if selected == null or not world.vehicles.has(selected.id) or selected.in_depot:
		marker.visible = false
		return
	marker.visible = true
	var p: Vector3 = selected.world_position()
	var s := 1.0
	if selected.is_train:
		s = clampf(selected.length * 0.6, 0.8, 3.0)
	s *= 1.0 + 0.08 * sin(_t * 5.0)
	marker.transform = Transform3D(Basis().scaled(Vector3(s, 1, s)), p + Vector3(0, 0.03, 0))

func pick(screen: Vector2, cam: Camera3D) -> Object:
	var best: Object = null
	var bd := 22.0
	for v in world.vehicle_order:
		if v.in_depot:
			continue
		var pts: Array = []
		if v.is_train:
			var step := 0.45
			var s: float = v.head
			while s > v.head - v.length:
				pts.append(v.point_at(s))
				s -= step
		else:
			pts.append(v.world_position())
		for p in pts:
			if cam.is_position_behind(p):
				continue
			var sp := cam.unproject_position(p + Vector3(0, 0.12, 0))
			var d := sp.distance_to(screen)
			if d < bd:
				bd = d
				best = v
	return best
