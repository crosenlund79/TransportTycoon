extends SceneTree
## Builds a demo network on seed 1950 (bus line, coal train, timber/goods
## trains), runs it for a while and writes it to the manual save slot.
## Used for screenshots: godot --path . -- --load=manual --capture=...
const S := preload("res://tests/scenarios.gd")
func _initialize() -> void:
	var days := 75.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="):
			days = float(a.trim_prefix("--days="))
	var w := S.world()
	var bl := S.bus_line(w, 3)
	print("bus line: ", bl.msg)
	var pair := S.closest_pair(S.ind_of(w, C.Ind.COAL_MINE), S.ind_of(w, C.Ind.POWER))
	var l := S.rail_link(w, pair[0], pair[1], 4)
	if l.ok:
		for i in 2:
			var t: Train = w.buy_train(l.depot.id, ["loco_steam", "wagon_coal", "wagon_coal", "wagon_coal"]).vehicle
			t.orders = [S.order(l.a, Vehicle.Mode.FULL), S.order(l.b, Vehicle.Mode.UNLOAD)]
			t.stopped = false
	print("coal: ", l.ok, " ", l.msg)
	for i in 4:
		w.borrow()
	print("money before timber line: ", C.money(w.company.money))
	var p2 := S.closest_pair(S.ind_of(w, C.Ind.FOREST), S.ind_of(w, C.Ind.SAWMILL))
	var l2 := S.rail_link(w, p2[0], p2[1], 4)
	if l2.ok:
		var bt := w.buy_train(l2.depot.id, ["loco_diesel", "wagon_timber", "wagon_timber", "wagon_timber", "wagon_timber"])
		print("buy timber train: ", bt.ok, " ", bt.err)
		var t2: Train = bt.vehicle
		t2.orders = [S.order(l2.a, Vehicle.Mode.FULL), S.order(l2.b, Vehicle.Mode.UNLOAD)]
		t2.stopped = false
	print("timber: ", l2.ok, " ", l2.msg)
	var e := S.run_fast(w, days)
	print("ran %d days: %s; money %s" % [days, e if e != "" else "ok", C.money(w.company.money)])
	print("save: ", error_string(SaveGame.save(w, false)))
	for v in w.vehicle_order:
		var p: Vector3 = v.world_position()
		print("  %s at %.1f,%.1f  %s" % [v.name, p.x, p.z, v.status])
	for st in w.stations.values():
		print("  station %d %s at %d,%d" % [st.id, st.name, st.x, st.y])
	quit()
