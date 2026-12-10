class_name Train
extends Vehicle
## A train: a consist of locomotives and wagons moving along directed track
## states. `segs` holds the occupied states from tail to head; positions are
## measured on a running odometer (`head`) so that each unit can be placed by
## its bogie points. Movement authority comes from a lookahead that reserves
## signal blocks and stops behind other trains, crossings and buffers.

const BRAKE := 5.0             # service braking, tiles/day^2
const GAP := 0.05              # coupling gap between units
const STOP_MARGIN := 0.06
const LOOK_RUN := 0.12         # days between lookahead updates while running
const LOOK_WAIT := 0.04

var segs: Array = []           # Vector2i(key, dir), tail .. head
var seg_start := PackedFloat64Array()
var seg_len := PackedFloat64Array()
var seg_a := PackedVector3Array()
var seg_b := PackedVector3Array()
var head := 0.0
var length := 0.0
var route: Array = []          # upcoming Vector2i states
var route_rev := -1
var route_goal := {}
var reserved := {}             # block id -> true
var crossings := {}            # tile -> true
var auth := 0.0
var wait_kind := ""            # "", "signal", "train", "crossing", "route", "end"
var blocker := -1
var look_timer := 0.0
var repath_timer := 0.0
var plan_timer := 0.0
var entering_depot := false
var service_timer := 0.0
var _succ: Array = []

func _init(w: World) -> void:
	super(w)
	is_train = true

func type_name() -> String:
	return "Train"

func station_need() -> String:
	return "railway platform"

func can_use_station(st: Station) -> bool:
	return st.has_kind(world.map, C.STile.RAIL)

# =============================================================================
# Consist
# =============================================================================

func set_consist(models: Array) -> void:
	units.clear()
	for m in models:
		var d: Dictionary = C.VEHICLES[m]
		var cap: int = d.get("capacity", 0)
		units.append({"m": m, "c": d.get("cargo", 0), "cap": cap, "pk": [], "flip": false})
	recalc()

func recalc() -> void:
	_vmax = -1.0
	_accel = -1.0
	length = 0.0
	for u in units:
		length += C.VEHICLES[u.m].length + GAP
	length = maxf(0.3, length - GAP)

func has_loco() -> bool:
	for u in units:
		if C.VEHICLES[u.m].kind == C.VKind.LOCO:
			return true
	return false

func total_power() -> float:
	var p := 0.0
	for u in units:
		p += C.VEHICLES[u.m].get("power", 0.0)
	return p

func total_mass() -> float:
	var m := 0.0
	for u in units:
		var d: Dictionary = C.VEHICLES[u.m]
		m += d.mass + cargo_amount(u) * d.get("unit_mass", 0.0)
	return m

var _accel := -1.0
var _grade := 0

func accel() -> float:
	if _accel < 0.0:
		_accel = clampf(2.4 * total_power() / maxf(1.0, total_mass()), 0.4, 12.0)
	return _accel

func cargo_changed() -> void:
	_accel = -1.0

func lead_model() -> String:
	for u in units:
		if C.VEHICLES[u.m].kind == C.VKind.LOCO:
			return u.m
	return units[0].m if not units.is_empty() else ""

# =============================================================================
# Segments
# =============================================================================

func _push_seg(s: Vector2i) -> void:
	var l := Track.piece_length(world.map, s.x)
	var st := 0.0
	if not segs.is_empty():
		st = seg_start[seg_start.size() - 1] + seg_len[seg_len.size() - 1]
	segs.append(s)
	seg_start.append(st)
	seg_len.append(l)
	var pts := Track.state_points(world.map, s.x, s.y)
	seg_a.append(pts[0])
	seg_b.append(pts[1])
	world.rail.occupy(s.x, id)
	var lv := Track.state_levels(world.map, s.x, s.y)
	_grade = signi(lv.y - lv.x)

func _pop_tail() -> void:
	world.rail.release(segs[0].x, id)
	segs.remove_at(0)
	seg_start.remove_at(0)
	seg_len.remove_at(0)
	seg_a.remove_at(0)
	seg_b.remove_at(0)

func head_end() -> float:
	var n := segs.size() - 1
	return seg_start[n] + seg_len[n]

func head_state() -> Vector2i:
	return segs[segs.size() - 1]

## World position at odometer distance s (clamped to the occupied track).
func point_at(s: float) -> Vector3:
	var n := segs.size()
	if n == 0:
		return Vector3.ZERO
	var i := n - 1
	while i > 0 and s < seg_start[i]:
		i -= 1
	var t := clampf((s - seg_start[i]) / seg_len[i], 0.0, 1.0)
	return seg_a[i].lerp(seg_b[i], t)

## Is odometer position s inside a depot building (hidden)?
func hidden_at(s: float) -> bool:
	var n := segs.size()
	if n == 0:
		return true
	var i := n - 1
	while i > 0 and s < seg_start[i]:
		i -= 1
	var tile: int = segs[i].x >> 3
	if world.map.occ_kind(tile) != C.Occ.DEPOT:
		return false
	# Inside when past the middle of the depot tile toward its closed end.
	var p: int = segs[i].x & 7
	var entry: int = world.map.stile[tile] >> 4
	var local := clampf((s - seg_start[i]) / seg_len[i], 0.0, 1.0)
	var from_entry := local if Track.PIECE_EDGES[p][segs[i].y] == entry else 1.0 - local
	if s < seg_start[0] or s > head_end():
		return true
	return from_entry > 0.45

## Per-unit placement: Array of [Transform3D, visible, unit index]
func unit_transforms(out: Array) -> void:
	out.clear()
	var off := 0.0
	for i in units.size():
		var u: Dictionary = units[i]
		var l: float = C.VEHICLES[u.m].length
		var c := head - off - l * 0.5
		var f := point_at(c + l * 0.36)
		var r := point_at(c - l * 0.36)
		var mid := (f + r) * 0.5
		var fwd := f - r
		var xf := Transform3D()
		if fwd.length_squared() > 1e-6:
			var z := -fwd.normalized()
			if u.flip:
				z = -z
			var x := Vector3.UP.cross(z).normalized()
			var y := z.cross(x).normalized()
			xf = Transform3D(Basis(x, y, z), mid)
		else:
			xf = Transform3D(Basis(), mid)
		out.append([xf, not hidden_at(c), i])
		off += l + GAP

func world_position() -> Vector3:
	if in_depot:
		var d: Dictionary = world.depots.get(depot_id, {})
		if d.is_empty():
			return Vector3.ZERO
		return Vector3(d.x + 0.5, world.map.surface_y(d.x, d.y, 0.5, 0.5), d.y + 0.5)
	return point_at(head - length * 0.3)

# =============================================================================
# Update
# =============================================================================

func update(dt: float) -> void:
	if in_depot:
		_depot_tick(dt)
		return
	if loading:
		speed = 0.0
		if station_tick(dt):
			finish_station_stop()
			route_rev = -1
			_plan(true)
		return
	if stopped:
		speed = maxf(0.0, speed - BRAKE * 1.5 * dt)
		if speed > 0.0:
			_move(dt, 0.0)
		status = "Stopped" if speed == 0.0 else "Stopping"
		return
	if route_rev != world.rail_rev:
		plan_timer = 0.0
		_plan(speed < 0.05)
	elif route.is_empty() and not _at_route_end():
		plan_timer -= dt
		if plan_timer <= 0.0:
			_plan(speed < 0.05)
	look_timer -= dt
	if look_timer <= 0.0:
		_lookahead()
	var a := accel()
	if _grade > 0:
		a -= 1.6
	elif _grade < 0:
		a += 0.8
	_move(dt, a)
	if speed < 0.01 and not loading:
		_arrive_or_wait(dt)
	else:
		wait_days = 0.0
		stuck_noted = false
		set_heading_status()
		if speed > max_speed() * 0.85 and randf() < 0.0005:
			world.vehicle_sound.emit(self, "horn")

func _move(dt: float, a: float) -> void:
	var vmax := max_speed()
	if _grade > 0:
		vmax *= clampf(0.55 + 0.45 * accel() / 4.0, 0.55, 1.0)
	var avail := maxf(0.0, auth - head)
	var vlim := sqrt(2.0 * BRAKE * avail)
	var target := minf(vmax, vlim)
	if stopped:
		target = 0.0
	if speed < target:
		speed = minf(target, speed + maxf(a, 0.25) * dt)
	else:
		speed = maxf(target, speed - BRAKE * 2.0 * dt)
	var step := minf(speed * dt, avail)
	if step <= 0.0:
		if avail <= 0.0:
			speed = 0.0
		return
	head += step
	_advance_segments()

func _advance_segments() -> void:
	while head > head_end():
		if route.is_empty():
			if entering_depot:
				break
			head = head_end()
			speed = 0.0
			break
		var nx: Vector2i = route[0]
		var who := _entry_blocked(head_state(), nx)
		if who != -2:
			head = head_end()
			speed = 0.0
			auth = head
			look_timer = 0.0
			break
		route.pop_front()
		_push_seg(nx)
	var tail := head - length
	while segs.size() > 1 and tail >= seg_start[0] + seg_len[0]:
		_pop_tail()
	if entering_depot and head - length >= seg_start[segs.size() - 1] + 0.02:
		_enter_depot()

## -2 if the train may move from state `cur_s` onto `nx`, else a blocker code.
func _entry_blocked(cur_s: Vector2i, nx: Vector2i) -> int:
	var rail := world.rail
	var who := rail.piece_conflict(nx.x, id)
	if who != -1:
		return who
	var ex := Track.state_exit(world.map, cur_s.x, cur_s.y)
	if world.map.signal_faces(ex.x, ex.y, ex.z):
		var b: int = rail.piece_block.get(nx.x, -1)
		var r := rail.try_reserve_block(b, id)
		if r != -1:
			return r
		reserved[b] = true
	var t: int = nx.x >> 3
	if (nx.x & 7) < 6 and world.map.road[t] != 0:
		if not rail.reserve_crossing(t, id):
			return -3
		crossings[t] = true
	return -2

func _lookahead() -> void:
	var rail := world.rail
	var map := world.map
	var vmax := max_speed()
	var horizon := vmax * vmax / (2.0 * BRAKE) + 1.2
	var pos := head_end()
	var prev: Vector2i = head_state()
	wait_kind = ""
	blocker = -1
	var i := 0
	while true:
		if i >= route.size():
			if entering_depot:
				auth = pos + length + 0.2
			else:
				auth = pos - STOP_MARGIN if not _route_goal_is_end() else pos - 0.02
				wait_kind = "end" if route_goal.is_empty() else ""
			break
		if pos - head > horizon:
			auth = pos
			break
		var nx: Vector2i = route[i]
		var who := rail.piece_conflict(nx.x, id)
		if who != -1:
			auth = pos - STOP_MARGIN - 0.06
			wait_kind = "train"
			blocker = who
			break
		var ex := Track.state_exit(map, prev.x, prev.y)
		if map.signal_faces(ex.x, ex.y, ex.z):
			var b: int = rail.piece_block.get(nx.x, -1)
			var r := rail.try_reserve_block(b, id)
			if r != -1:
				auth = pos - STOP_MARGIN
				wait_kind = "signal"
				blocker = r
				break
			reserved[b] = true
		var t: int = nx.x >> 3
		if (nx.x & 7) < 6 and map.road[t] != 0:
			if not rail.reserve_crossing(t, id):
				auth = pos - STOP_MARGIN
				wait_kind = "crossing"
				break
			crossings[t] = true
		pos += Track.piece_length(map, nx.x)
		prev = nx
		i += 1
	look_timer = LOOK_WAIT if wait_kind != "" else LOOK_RUN
	if wait_kind == "signal" or wait_kind == "train":
		repath_timer -= look_timer
		if repath_timer <= 0.0 and not route_goal.is_empty():
			repath_timer = 0.5
			_try_alternative()

func _route_goal_is_end() -> bool:
	return not route_goal.is_empty()

## When blocked, look for a free alternative (other loop track or platform).
func _try_alternative() -> void:
	var hs: Vector2i = head_state()
	# Only worth it if a switch lies ahead before the blocking point.
	var has_choice: bool = world.rail.branch.has(hs.x * 2 + hs.y)
	if not has_choice:
		var dist := head_end() - head
		for s0 in route:
			if dist > 8.0:
				break
			if world.rail.branch.has(s0.x * 2 + s0.y):
				has_choice = true
				break
			dist += Track.piece_length(world.map, s0.x)
	if not has_choice:
		return
	var alt := world.rail.find_path(hs.x, hs.y, route_goal, id)
	if alt.is_empty() or _same_prefix(alt, route):
		return
	# Accept only if the alternative is not blocked right away.
	var prev := hs
	var pos := head_end()
	for s in alt:
		if pos - head > 6.0:
			break
		if world.rail.piece_conflict(s.x, id) != -1:
			return
		var ex := Track.state_exit(world.map, prev.x, prev.y)
		if world.map.signal_faces(ex.x, ex.y, ex.z):
			var b: int = world.rail.piece_block.get(s.x, -1)
			if world.rail.block_blocked_for(b, id):
				return
			break
		pos += Track.piece_length(world.map, s.x)
		prev = s
	_release_reservations()
	route = alt
	look_timer = 0.0

func _same_prefix(a: Array, b: Array) -> bool:
	var n := mini(mini(a.size(), b.size()), 8)
	for i in n:
		if a[i] != b[i]:
			return false
	return a.size() > 0 and b.size() > 0

func _release_reservations() -> void:
	for b in reserved:
		world.rail.release_reservation(b, id)
	reserved.clear()
	for t in crossings:
		world.rail.release_crossing(t, id)
	crossings.clear()

func _at_route_end() -> bool:
	return route.is_empty() and head >= head_end() - 0.05

# =============================================================================
# Planning
# =============================================================================

func _goal() -> Dictionary:
	if send_to_depot:
		return {"kind": "any_depot"}
	var o := current_order()
	if o.is_empty():
		return {}
	if o.kind == "depot":
		return {"kind": "depot", "id": o.id}
	return {"kind": "station", "id": o.id}

func _plan(may_reverse: bool) -> void:
	route_rev = world.rail_rev
	plan_timer = 1.0
	entering_depot = false
	_release_reservations()
	var g := _goal()
	route_goal = g
	if g.is_empty():
		route = []
		warning = "No orders"
		return
	# Skip orders the train cannot use.
	if g.kind == "station":
		var st: Station = world.stations.get(g.id)
		if st == null or not can_use_station(st):
			warning = "Order %d is invalid: %s" % [cur + 1, "station removed" if st == null else "no platform at %s" % st.name]
			route = []
			next_order()
			return
	var hs: Vector2i = head_state()
	var fwd := world.rail.find_path(hs.x, hs.y, g, id)
	var rev: Array = []
	if may_reverse:
		var ts: Vector2i = segs[0]
		var tail_rev := Vector2i(ts.x, 1 - ts.y)
		var r2 := world.rail.find_path(tail_rev.x, tail_rev.y, g, id)
		if not r2.is_empty():
			if fwd.is_empty() or _path_len(fwd) > _path_len(r2) + length * 2.0 + 4.0:
				rev = r2
	if not rev.is_empty():
		_reverse()
		route = rev
	else:
		route = fwd
	if route.is_empty():
		route_goal = {}
		warning = "Cannot find a route to %s" % (order_target_name(current_order()) if g.kind != "any_depot" else "a depot")
		status = warning
	else:
		warning = ""
		if g.kind != "station":
			entering_depot = true
	look_timer = 0.0

func _path_len(p: Array) -> float:
	var l := 0.0
	for s in p:
		l += Track.piece_length(world.map, s.x)
	return l

func _reverse() -> void:
	_release_reservations()
	var total := head_end() - seg_start[0]
	var t0 := (head - length) - seg_start[0]
	var old := segs.duplicate()
	old.reverse()
	# Rebuild segment arrays without touching occupancy.
	var keys := old.map(func(s): return Vector2i(s.x, 1 - s.y))
	segs.clear()
	seg_start.clear()
	seg_len.clear()
	seg_a.clear()
	seg_b.clear()
	var st := 0.0
	for s in keys:
		var l := Track.piece_length(world.map, s.x)
		segs.append(s)
		seg_start.append(st)
		seg_len.append(l)
		var pts := Track.state_points(world.map, s.x, s.y)
		seg_a.append(pts[0])
		seg_b.append(pts[1])
		st += l
	head = total - t0
	units.reverse()
	for u in units:
		u.flip = not u.flip
	speed = 0.0
	route = []
	world.vehicle_sound.emit(self, "horn")

# =============================================================================
# Arrival / waiting
# =============================================================================

func _arrive_or_wait(dt: float) -> void:
	if route.is_empty() and not route_goal.is_empty() and _at_route_end():
		if route_goal.kind == "station":
			var st: Station = world.stations.get(route_goal.id)
			var hs: Vector2i = head_state()
			var t: int = hs.x >> 3
			if st and world.map.occ_kind(t) == C.Occ.STATION and world.map.occ_id(t) == st.id:
				begin_station_stop(st)
				status = "Unloading at %s" % st.name
				world.vehicle_sound.emit(self, "brake")
				return
		route_rev = -1
		return
	wait_days += dt
	status = waiting_text()
	if wait_days > 25.0 and not stuck_noted:
		stuck_noted = true
		world.note("%s has been waiting for %d days: %s." % [name, int(wait_days), status.to_lower()], World.Note.WARN, Vector2i(int(world_position().x), int(world_position().z)))

func waiting_text() -> String:
	match wait_kind:
		"signal":
			var b = world.vehicles.get(blocker)
			return "Waiting at red signal: the block ahead is %s" % ("occupied by %s" % b.name if b else "occupied")
		"train":
			var b2 = world.vehicles.get(blocker)
			return "Waiting for %s ahead" % (b2.name if b2 else "a train")
		"crossing":
			return "Waiting at a level crossing for road traffic"
	if route.is_empty() and route_goal.is_empty():
		return warning if warning != "" else "No route"
	return "Waiting"

# =============================================================================
# Depots
# =============================================================================

func _enter_depot() -> void:
	_release_reservations()
	var hs: Vector2i = head_state()
	var t: int = hs.x >> 3
	depot_id = world.map.occ_id(t)
	while not segs.is_empty():
		_pop_tail()
	route = []
	route_goal = {}
	in_depot = true
	entering_depot = false
	speed = 0.0
	head = 0.0
	if send_to_depot:
		send_to_depot = false
		stopped = true
		status = "Stopped in depot"
		world.note("%s has arrived at the depot." % name, World.Note.INFO)
	else:
		service_timer = 0.5
		status = "Servicing in depot"
		var o := current_order()
		if not o.is_empty() and o.kind == "depot":
			next_order()

func _depot_tick(dt: float) -> void:
	if stopped:
		status = "Stopped in depot"
		return
	if service_timer > 0.0:
		service_timer -= dt
		return
	if orders.is_empty():
		status = "Waiting in depot: give the train orders"
		return
	if not has_loco():
		status = "Cannot leave: the train has no locomotive"
		return
	var d: Dictionary = world.depots.get(depot_id, {})
	if d.is_empty():
		return
	var map := world.map
	var t := map.idx(d.x, d.y)
	var p := Track.straight_axis_piece(d.entry)
	var key := t * 8 + p
	var dir := 0 if Track.PIECE_EDGES[p][1] == d.entry else 1
	var rail := world.rail
	if rail.piece_conflict(key, id) != -1:
		status = "Waiting to leave the depot: track blocked"
		return
	var b: int = rail.piece_block.get(key, -1)
	if rail.block_blocked_for(b, id):
		status = "Waiting to leave the depot: the line is occupied"
		return
	# Check the first piece outside too.
	Track.successors(map, key, dir, _succ)
	for s in _succ:
		if rail.piece_conflict(s.x, id) != -1:
			status = "Waiting to leave the depot: track blocked"
			return
	in_depot = false
	segs.clear()
	seg_start.clear()
	seg_len.clear()
	seg_a.clear()
	seg_b.clear()
	_push_seg(Vector2i(key, dir))
	head = 0.0
	speed = 0.0
	route_rev = -1
	_plan(false)
	world.vehicle_sound.emit(self, "horn")

## Put the train directly on the line with its head on the last of `states`
## (used by the benchmark). The states must cover the train length.
func place_on(states: Array) -> void:
	in_depot = false
	segs.clear()
	seg_start.clear(); seg_len.clear(); seg_a.clear(); seg_b.clear()
	for st in states:
		_push_seg(st)
	head = head_end() - 0.01
	speed = 0.0
	route_rev = -1

func start_from_depot() -> void:
	stopped = false

func on_removed() -> void:
	_release_reservations()
	while not segs.is_empty():
		_pop_tail()

# =============================================================================
# Persistence
# =============================================================================

func to_dict() -> Dictionary:
	var d := base_dict()
	d["type"] = "train"
	var ss: Array = []
	for s in segs:
		ss.append([s.x, s.y])
	d["segs"] = ss
	d["head_off"] = head - (seg_start[0] if not segs.is_empty() else 0.0)
	d["entering_depot"] = entering_depot
	d["service_timer"] = service_timer
	return d

func from_dict(d: Dictionary) -> void:
	base_from(d)
	recalc()
	segs.clear()
	seg_start.clear(); seg_len.clear(); seg_a.clear(); seg_b.clear()
	var st := 0.0
	for s in d.get("segs", []):
		var v := Vector2i(int(s[0]), int(s[1]))
		var l := Track.piece_length(world.map, v.x)
		segs.append(v)
		seg_start.append(st)
		seg_len.append(l)
		var pts := Track.state_points(world.map, v.x, v.y)
		seg_a.append(pts[0])
		seg_b.append(pts[1])
		st += l
	head = float(d.get("head_off", 0.0))
	entering_depot = d.get("entering_depot", false)
	service_timer = float(d.get("service_timer", 0.0))
	route_rev = -1
