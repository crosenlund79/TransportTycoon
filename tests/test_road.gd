extends SceneTree
## Road traffic: buses in both directions, a junction with turning traffic,
## a level crossing with a shuttling train. Checks spacing, crossing safety
## and that every vehicle keeps completing its route.

const L := preload("res://tests/tlib.gd")

func _initialize() -> void:
	var w := World.new()
	var b := w.builder
	var r1 := b.build_road(Vector2i(8, 10), Vector2i(52, 10), 1, true)
	var r2 := b.build_road(Vector2i(30, 4), Vector2i(30, 17), 1, true)
	print("roads: ", r1.ok, " ", r2.ok, " ", r1.err, r2.err)
	var rr := b.build_rail(Vector2i(40, 3), Vector2i(40, 17), true)
	print("rail across road: ", rr.ok, " ", rr.err)
	var sa: Station = b.build_stop(Vector2i(14, 10), C.STile.BUS, 1, true).station
	var sb: Station = b.build_stop(Vector2i(46, 10), C.STile.BUS, 1, true).station
	var scr := b.build_stop(Vector2i(30, 15), C.STile.BUS, 0, true)
	print("stop C: ", scr.ok, " ", scr.err)
	var sc: Station = scr.station
	var da := b.build_depot(Vector2i(12, 11), "road", C.N, true)
	var db := b.build_depot(Vector2i(48, 9), "road", C.S, true)
	print("depots: ", da.ok, " ", db.ok, da.err, db.err)
	var ta := b.build_station(Rect2i(40, 1, 1, 2), 0, true)
	var tb := b.build_station(Rect2i(40, 18, 1, 2), 0, true)
	var rr2 := b.build_rail(Vector2i(40, 2), Vector2i(40, 18), true)
	var dt := b.build_depot(Vector2i(40, 0), "rail", C.S, true)
	print("rail stations: ", ta.ok, tb.ok, " link ", rr2.ok, rr2.err, " depot ", dt.ok, dt.err)
	var buses: Array = []
	for i in 4:
		var v: RoadVehicle = w.buy_road_vehicle(da.depot.id, "bus", -1, true).vehicle
		v.orders = [{"kind": "station", "id": sa.id, "mode": 0}, {"kind": "station", "id": sb.id, "mode": 0}]
		buses.append(v)
	for i in 4:
		var v2: RoadVehicle = w.buy_road_vehicle(db.depot.id, "bus", -1, true).vehicle
		v2.orders = [{"kind": "station", "id": sb.id, "mode": 0}, {"kind": "station", "id": sa.id, "mode": 0}]
		buses.append(v2)
	for i in 3:
		var v3: RoadVehicle = w.buy_road_vehicle(da.depot.id, "truck_heavy", C.Cargo.COAL, true).vehicle
		v3.orders = [{"kind": "station", "id": sc.id, "mode": 0}, {"kind": "station", "id": sb.id, "mode": 0}]
		buses.append(v3)
	# Trucks need truck stops: give C a truck stop next to the bus stop.
	var tc := b.build_stop(Vector2i(30, 14), C.STile.TRUCK, 0, true)
	var td := b.build_stop(Vector2i(47, 10), C.STile.TRUCK, 1, true)
	print("truck stops: ", tc.ok, td.ok, tc.err, td.err)
	var train: Train = w.buy_train(dt.depot.id, ["loco_steam", "wagon_coal"], true).vehicle
	train.orders = [{"kind": "station", "id": ta.station.id, "mode": 0}, {"kind": "station", "id": tb.station.id, "mode": 0}]
	for v in buses:
		v.stopped = false
	train.stopped = false
	var visits := {}
	var last := {}
	var err := ""
	var crossing := w.map.idx(40, 10)
	var train_cross := 0
	for step in 24 * 150:
		w.advance(1.0 / 24.0)
		err = L.road_overlap_check(w)
		if err == "" and w.roads.tile_has_vehicle(crossing):
			for p in 6:
				if w.rail.piece_occ.has(crossing * 8 + p):
					err = "road vehicle and train on the crossing"
		if err != "":
			break
		if w.rail.piece_occ.has(crossing * 8 + 0):
			train_cross += 1
		for v in w.vehicle_order:
			if v.loading and last.get(v.id, -1) != v.cur_station:
				visits[v.id] = visits.get(v.id, 0) + 1
			last[v.id] = v.cur_station if v.loading else -1
	print("error: ", err if err != "" else "none")
	var low := []
	for v in w.vehicle_order:
		print("  %s visits %d status: %s" % [v.name, visits.get(v.id, 0), v.status])
		if visits.get(v.id, 0) < 4:
			low.append(v.name)
	print("train ticks on crossing: ", train_cross)
	var ok: bool = err == "" and low.is_empty() and train_cross > 0
	print("RESULT test_road: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
