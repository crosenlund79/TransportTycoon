class_name RoadVehicle
extends Vehicle
## Bus or truck driving on the right-hand lane of roads. The vehicle follows
## a sequence of tile movements (entry edge -> exit edge); `s` is the front
## position along the current movement. It keeps a safe gap to vehicles
## ahead in its lane, waits for crossing traffic at junctions and level
## crossings, does not block junctions, and queues at stops.

const ACCEL := 3.0
const DECEL := 7.0
const GAP := 0.07
const STOP_AT := 0.86        # front position of the loading bay on a stop tile
const MIN_LOAD_POS := 0.28
const EMPTY: Array = []

var m := -1                  # current movement
var s := 0.0
var plen := 1.0
var pm := -1                 # previous movement (rear may still be on it)
var pplen := 1.0
var route: Array = []
var route_rev := -1
var goal := {}
var plan_timer := 0.0
var length := 0.5
var odo := 0.0
var wait_kind := ""
var blocker := -1
var junction_wait := 0.0
var _keys: Array = []        # occupancy keys registered

func _init(w: World) -> void:
	super(w)
	is_train = false

func setup(model: String, cargo: int) -> void:
	var d: Dictionary = C.VEHICLES[model]
	units = [{"m": model, "c": cargo, "cap": d.capacity, "pk": [], "flip": false}]
	length = d.length

func model() -> String:
	return units[0].m

func type_name() -> String:
	return "Bus" if C.VEHICLES[model()].kind == C.VKind.BUS else "Truck"

func stile_kind() -> int:
	return C.STile.BUS if C.VEHICLES[model()].kind == C.VKind.BUS else C.STile.TRUCK

func station_need() -> String:
	return "bus stop" if stile_kind() == C.STile.BUS else "truck stop"

func can_use_station(st: Station) -> bool:
	return st.has_kind(world.map, stile_kind())

## Change the carried cargo (trucks, in depot, empty).
func refit(c: int) -> bool:
	if not in_depot or total_load() > 0:
		return false
	if not c in C.VEHICLES[model()].get("cargos", [units[0].c]):
		return false
	units[0].c = c
	return true

# =============================================================================
# Occupancy
# =============================================================================

func _register(mm: int) -> void:
	var k := world.roads.occ_key(mm)
	world.roads.add(k, self)
	if not _keys.has(k):
		_keys.append(k)

func _unregister_prev() -> void:
	if pm < 0:
		return
	var k := world.roads.occ_key(pm)
	if k != world.roads.occ_key(m):
		world.roads.remove(k, self)
		_keys.erase(k)
	pm = -1

func _unregister_all() -> void:
	for k in _keys:
		world.roads.remove(k, self)
	_keys.clear()

## The movement this vehicle makes on occupancy key k (front or rear).
func move_on(k: int) -> int:
	if world.roads.occ_key(m) == k:
		return m
	return pm

# =============================================================================
# Placement
# =============================================================================

func front_pos() -> Vector3:
	return world.roads.point(m, s)

func rear_pos() -> Vector3:
	var r := s - length
	if r >= 0.0 or pm < 0:
		return world.roads.point(m, maxf(r, 0.0))
	return world.roads.point(pm, pplen + r)

func transform() -> Transform3D:
	var f := front_pos()
	var r := rear_pos()
	var mid := (f + r) * 0.5
	var d := f - r
	if d.length_squared() < 1e-6:
		return Transform3D(Basis(), mid)
	var z := -d.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x).normalized()
	return Transform3D(Basis(x, y, z), mid)

func world_position() -> Vector3:
	if in_depot:
		var d: Dictionary = world.depots.get(depot_id, {})
		if d.is_empty():
			return Vector3.ZERO
		return Vector3(d.x + 0.5, world.map.surface_y(d.x, d.y, 0.5, 0.5), d.y + 0.5)
	return (front_pos() + rear_pos()) * 0.5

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
			_plan()
		return
	var roads := world.roads
	if route_rev != world.road_rev:
		_plan()
	elif route.is_empty() and not _on_goal_tile():
		plan_timer -= dt
		if plan_timer <= 0.0:
			_plan()
	var vmax := max_speed() * _move_factor(m)
	var lim := _limit()
	if stopped:
		lim = minf(lim, s + speed * speed / (2.0 * DECEL))
	var avail := maxf(0.0, lim - s)
	var target := minf(vmax, sqrt(2.0 * DECEL * avail))
	if not route.is_empty():
		var vn := max_speed() * _move_factor(route[0])
		target = minf(target, sqrt(vn * vn + 2.0 * DECEL * maxf(0.0, plen - s)))
	if speed < target:
		speed = minf(target, speed + ACCEL * dt)
	else:
		speed = maxf(target, speed - DECEL * 2.0 * dt)
	var step := minf(speed * dt, avail)
	if step > 0.0:
		s += step
		odo += step
		while s >= plen and not route.is_empty():
			var nx: int = route.pop_front()
			if pm >= 0:
				_unregister_prev()
			pm = m
			pplen = plen
			m = nx
			plen = roads.move_length(m)
			s -= pplen
			_register(m)
		if pm >= 0 and s >= length:
			_unregister_prev()
	elif avail <= 0.0:
		speed = 0.0
	if speed < 0.01:
		_arrive_or_wait(dt)
	else:
		wait_days = 0.0
		junction_wait = 0.0
		stuck_noted = false
		if stopped:
			status = "Stopping"
		else:
			set_heading_status()

func _move_factor(mm: int) -> float:
	if mm < 0 or RoadNet.mv_bridge(mm):
		return 1.0
	var a := RoadNet.mv_in(mm)
	var b := RoadNet.mv_out(mm)
	if a == b:
		return 0.4
	if b != C.opposite(a):
		return 0.6
	return 1.0

var _goal_cache_m := -1
var _goal_cache_rev := -1
var _goal_cache := false
var _goal_ver := 0

func _on_goal_tile() -> bool:
	if goal.is_empty() or RoadNet.mv_bridge(m):
		return false
	if _goal_cache_m != m or _goal_cache_rev != _goal_ver:
		_goal_cache_m = m
		_goal_cache_rev = _goal_ver
		_goal_cache = world.roads.is_goal(RoadNet.mv_tile(m), RoadNet.mv_in(m), goal)
	return _goal_cache

## Furthest front position allowed this tick.
func _limit() -> float:
	var roads := world.roads
	wait_kind = ""
	blocker = -1
	var lim := plen
	for i in mini(2, route.size()):
		lim += roads.move_length(route[i])
	var here := _on_goal_tile() and route.is_empty()
	if here:
		lim = plen * (0.5 if goal.kind != "station" else STOP_AT)
		wait_kind = "goal"
	# Vehicles ahead on the current movement.
	var k0 := roads.occ_key(m)
	for o in roads.on_tile.get(k0, EMPTY):
		if o == self or o.in_depot:
			continue
		if roads.occ_key(o.m) == k0 and o.s > s and _same_lane(o.m, m, o.s):
			var g: float = o.s - o.length - GAP
			if g < lim:
				lim = g
				wait_kind = "vehicle"
				blocker = o.id
	if here or route.is_empty():
		if route.is_empty() and not here:
			lim = minf(lim, plen - 0.02)
			wait_kind = "route"
		return lim
	# Next movements.
	var base := plen
	for i in mini(2, route.size()):
		var nm: int = route[i]
		var k := roads.occ_key(nm)
		for o in roads.on_tile.get(k, EMPTY):
			if o == self or o.in_depot:
				continue
			if roads.occ_key(o.m) == k and _same_lane(o.m, nm, o.s):
				var g2: float = base + o.s - o.length - GAP
				if g2 < lim:
					lim = g2
					wait_kind = "vehicle"
					blocker = o.id
		if i == 0 and not _may_enter(nm):
			if plen - 0.02 < lim:
				lim = plen - 0.02
		base += roads.move_length(nm)
	return lim

func _same_lane(om: int, mine: int, os: float) -> bool:
	if RoadNet.mv_bridge(om) or RoadNet.mv_bridge(mine):
		return RoadNet.mv_out(om) == RoadNet.mv_out(mine)
	var a := RoadNet.mv_in(om)
	var b := RoadNet.mv_in(mine)
	if a == b:
		return true
	return RoadNet.mv_out(om) == RoadNet.mv_out(mine) and RoadNet.mv_out(om) != a and os > 0.55

## May the vehicle drive onto movement nm (junction, crossing, box rule)?
func _may_enter(nm: int) -> bool:
	var roads := world.roads
	if RoadNet.mv_bridge(nm):
		return true
	var t := RoadNet.mv_tile(nm)
	if world.map.rail[t] != 0 and world.rail.crossing_closed(t):
		wait_kind = "crossing"
		return false
	if not roads.is_junction(t):
		return true
	if junction_wait > 5.0:
		return true    # last-resort deadlock breaker
	var code := nm & 15
	for o in roads.on_tile.get(t, EMPTY):
		if o == self or o.in_depot:
			continue
		var om: int = o.move_on(t)
		if om < 0 or RoadNet.mv_bridge(om):
			continue
		if RoadGeo.conflicts(om & 15, code):
			wait_kind = "junction"
			blocker = o.id
			return false
	# Do not block the junction: room after it?
	if route.size() >= 2:
		var after: int = route[1]
		var ka := roads.occ_key(after)
		for o2 in roads.on_tile.get(ka, EMPTY):
			if o2 == self or o2.in_depot:
				continue
			if roads.occ_key(o2.m) == ka and _same_lane(o2.m, after, o2.s) and o2.s - o2.length < length + GAP:
				wait_kind = "junction_full"
				blocker = o2.id
				return false
	return true

func _arrive_or_wait(dt: float) -> void:
	if wait_kind == "goal" or (_on_goal_tile() and route.is_empty() and s >= plen * MIN_LOAD_POS):
		if goal.kind == "station":
			if s >= plen * MIN_LOAD_POS:
				var st: Station = world.stations.get(goal.id)
				if st:
					begin_station_stop(st)
					status = "Unloading at %s" % st.name
					return
		elif s >= plen * 0.5 - 0.02:
			_enter_depot()
			return
	wait_days += dt
	if wait_kind == "junction" or wait_kind == "junction_full" or wait_kind == "vehicle":
		junction_wait += dt
	status = waiting_text()
	if wait_days > 25.0 and not stuck_noted:
		stuck_noted = true
		var p := world_position()
		world.note("%s has been waiting for %d days: %s." % [name, int(wait_days), status.to_lower()], World.Note.WARN, Vector2i(int(p.x), int(p.z)))

func waiting_text() -> String:
	if stopped:
		return "Stopped"
	match wait_kind:
		"vehicle":
			var b = world.vehicles.get(blocker)
			return "Queueing behind %s" % (b.name if b else "traffic")
		"junction":
			return "Giving way at a junction"
		"junction_full":
			return "Waiting for space beyond the junction"
		"crossing":
			return "Waiting at a level crossing"
		"route":
			return warning if warning != "" else "Cannot find a route"
	return "Waiting"

# =============================================================================
# Planning
# =============================================================================

func _goal_for_order() -> Dictionary:
	if send_to_depot:
		return {"kind": "any_depot"}
	var o := current_order()
	if o.is_empty():
		return {}
	if o.kind == "depot":
		return {"kind": "depot", "id": o.id}
	return {"kind": "station", "id": o.id, "stile": stile_kind()}

func _plan() -> void:
	route_rev = world.road_rev
	plan_timer = 1.0
	goal = _goal_for_order()
	_goal_ver += 1
	if goal.is_empty():
		route = []
		warning = "No orders"
		return
	if goal.kind == "station":
		var st: Station = world.stations.get(goal.id)
		if st == null or not can_use_station(st):
			warning = "Order %d is invalid: %s" % [cur + 1, "station removed" if st == null else "%s has no %s" % [st.name, station_need()]]
			route = []
			goal = {}
			next_order()
			return
	if _on_goal_tile():
		route = []
		warning = ""
		return
	route = world.roads.find_path(m, goal)
	if route.is_empty():
		warning = "Cannot find a route to %s" % (order_target_name(current_order()) if goal.kind != "any_depot" else "a depot")
		status = warning
	else:
		warning = ""

# =============================================================================
# Depot
# =============================================================================

func _enter_depot() -> void:
	var t := RoadNet.mv_tile(m)
	depot_id = world.map.occ_id(t)
	_unregister_all()
	pm = -1
	route = []
	in_depot = true
	speed = 0.0
	if send_to_depot:
		send_to_depot = false
		stopped = true
		status = "Stopped in depot"
		world.note("%s has arrived at the depot." % name, World.Note.INFO)
	else:
		status = "Servicing in depot"
		dwell = 0.4
		var o := current_order()
		if not o.is_empty() and o.kind == "depot":
			next_order()

func _depot_tick(dt: float) -> void:
	if stopped:
		status = "Stopped in depot"
		return
	if dwell > 0.0:
		dwell -= dt
		return
	if orders.is_empty():
		status = "Waiting in depot: give the vehicle orders"
		return
	var d: Dictionary = world.depots.get(depot_id, {})
	if d.is_empty():
		return
	var roads := world.roads
	var t := world.map.idx(d.x, d.y)
	var start := RoadNet.mv(t, d.entry, d.entry)
	if roads.on_tile.has(t):
		status = "Waiting to leave the depot"
		return
	var ne := roads.next_entry(start)
	if ne.x >= 0:
		for o in roads.on_tile.get(ne.x, []):
			if o.in_depot:
				continue
			var om: int = o.move_on(ne.x)
			if om >= 0 and (RoadNet.mv_in(om) == ne.y or RoadNet.mv_out(om) == C.opposite(ne.y)) and o.s < length + 0.4:
				status = "Waiting to leave the depot"
				return
	in_depot = false
	m = start
	plen = roads.move_length(m)
	s = plen * 0.5
	pm = -1
	speed = 0.0
	_register(m)
	_plan()
	world.vehicle_sound.emit(self, "start")

## Put the vehicle directly on the road (benchmark).
func place(mm: int, pos: float) -> void:
	in_depot = false
	m = mm
	plen = world.roads.move_length(m)
	s = clampf(pos, length, plen)
	pm = -1
	_register(m)
	route_rev = -1

func on_removed() -> void:
	_unregister_all()

# =============================================================================
# Persistence
# =============================================================================

func to_dict() -> Dictionary:
	var d := base_dict()
	d["type"] = "road"
	d["m"] = m; d["s"] = s; d["pm"] = pm; d["odo"] = odo
	return d

func from_dict(d: Dictionary) -> void:
	base_from(d)
	length = C.VEHICLES[model()].length
	m = int(d.get("m", -1))
	s = float(d.get("s", 0.0))
	pm = int(d.get("pm", -1))
	odo = float(d.get("odo", 0.0))
	route_rev = -1
	if not in_depot and m >= 0:
		plen = world.roads.move_length(m)
		_register(m)
		if pm >= 0:
			pplen = world.roads.move_length(pm)
			if s < length:
				_register(pm)
			else:
				pm = -1
