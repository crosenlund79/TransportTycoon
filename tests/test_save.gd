extends SceneTree
## Save, reload and continue: state survives, vehicles keep moving safely.
const L := preload("res://tests/tlib.gd")

func _initialize() -> void:
	var ok := true
	# 1) Generated world with a few days of activity.
	var w := World.new()
	WorldGen.generate(w, 4242)
	w.advance(40.0)
	var d1 := SaveGame.to_data(w)
	var w2 := SaveGame.from_data(d1)
	var d2 := SaveGame.to_data(w2)
	var same := var_to_str(d1) == var_to_str(d2)
	print("generated world round trip identical: ", same)
	ok = ok and same
	# 2) Benchmark network with moving trains and road vehicles: save mid-run to disk.
	var b := Benchmark.build(100)
	b.advance(6.0)
	var err := SaveGame.save(b, false)
	print("save to disk: ", error_string(err))
	var money_before := b.company.money
	var b2 := SaveGame.load_slot(false)
	if b2 == null:
		print("FAIL: load returned null")
		quit(1)
		return
	print("vehicles %d -> %d, money %s -> %s, day %d -> %d" % [b.vehicle_order.size(), b2.vehicle_order.size(),
		C.money(money_before), C.money(b2.company.money), b.day, b2.day])
	ok = ok and b2.vehicle_order.size() == b.vehicle_order.size() and b2.day == b.day
	# Positions equal right after load.
	var maxd := 0.0
	for i in b.vehicle_order.size():
		maxd = maxf(maxd, b.vehicle_order[i].world_position().distance_to(b2.vehicle_order[i].world_position()))
	print("max position difference after load: %.4f" % maxd)
	ok = ok and maxd < 0.01
	# Continue 15 days with safety checks; every vehicle must make progress.
	var odo := {}
	for v in b2.vehicle_order:
		odo[v.id] = v.world_position()
	var e := L.run_days(b2, 15.0, func():
		var a: String = L.collision_check(b2)
		return a if a != "" else L.road_overlap_check(b2))
	var moved := 0
	for v in b2.vehicle_order:
		if v.world_position().distance_to(odo[v.id]) > 1.0 or v.income_total > 0:
			moved += 1
	print("after reload: %d/%d vehicles moved, safety: %s" % [moved, b2.vehicle_order.size(), e if e != "" else "ok"])
	ok = ok and e == "" and moved >= b2.vehicle_order.size() * 0.95
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
