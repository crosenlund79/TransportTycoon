extends SceneTree
## Acceptance 3: two trains on a single line with a signalled passing loop.
## Checks that both trains keep running round trips and never share track.

const L := preload("res://tests/tlib.gd")

func _initialize() -> void:
	var w := World.new()
	w.map.ground.fill(C.Ground.GRASS)
	var y := 20
	# Main line with a passing loop south of it between x=30 and x=40.
	L.rail_line_x(w, 13, 59, y)
	L.set_piece(w, 30, y, 4)        # S-W: diverge from the west
	L.set_piece(w, 30, y + 1, 2)    # N-E
	L.rail_line_x(w, 31, 39, y + 1)
	L.set_piece(w, 40, y + 1, 5)    # W-N
	L.set_piece(w, 40, y, 3)        # E-S
	L.done_rail(w)
	var b := w.builder
	var ra := b.build_station(Rect2i(10, y, 3, 1), 1, true)
	var rb := b.build_station(Rect2i(60, y, 3, 1), 1, true)
	var d1 := b.build_depot(Vector2i(9, y), "rail", C.E, true)
	var d2 := b.build_depot(Vector2i(63, y), "rail", C.W, true)
	assert(ra.ok and rb.ok and d1.ok and d2.ok)
	# One-way signals: eastbound on the main track, westbound on the loop track.
	b.cycle_signal(Vector2i(31, y), C.E, true)        # leaving east: facing eastbound
	b.cycle_signal(Vector2i(39, y), C.E, true)
	var s3 := b.cycle_signal(Vector2i(39, y + 1), C.W, true)   # facing westbound
	b.cycle_signal(Vector2i(31, y + 1), C.W, true)
	print("signals: ", w.map.signals.size(), " mask ", s3.mask)
	var sa: Station = ra.station
	var sb: Station = rb.station
	var t1: Train = w.buy_train(d1.depot.id, ["loco_diesel", "wagon_pass", "wagon_pass"], true).vehicle
	var t2: Train = w.buy_train(d2.depot.id, ["loco_steam", "wagon_coal", "wagon_coal", "wagon_coal"], true).vehicle
	t1.orders = [{"kind": "station", "id": sa.id, "mode": 0}, {"kind": "station", "id": sb.id, "mode": 0}]
	t2.orders = [{"kind": "station", "id": sb.id, "mode": 0}, {"kind": "station", "id": sa.id, "mode": 0}]
	t1.stopped = false
	t2.stopped = false
	var visits := {t1.id: [], t2.id: []}
	var last := {t1.id: -1, t2.id: -1}
	var max_wait := 0.0
	var waits_seen := {}
	var err := ""
	for step in 24 * 240:
		w.advance(1.0 / 24.0)
		err = L.collision_check(w)
		if err != "":
			break
		for t in [t1, t2]:
			if t.loading and t.cur_station != last[t.id]:
				visits[t.id].append(t.cur_station)
			last[t.id] = t.cur_station if t.loading else -1
			if not t.loading and not t.in_depot and t.speed < 0.01:
				max_wait = maxf(max_wait, t.wait_days)
				waits_seen[t.status] = true
	print("collision: ", err if err != "" else "none")
	print("t1 visits: ", visits[t1.id].size(), " t2 visits: ", visits[t2.id].size())
	print("t1: ", t1.status, " | t2: ", t2.status)
	print("longest wait (days): %.1f" % max_wait)
	print("wait reasons seen: ", waits_seen.keys())
	var ok: bool = err == "" and visits[t1.id].size() >= 6 and visits[t2.id].size() >= 6 and max_wait < 25.0
	print("RESULT test_signals: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
