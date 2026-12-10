extends SceneTree
## Benchmark world, simulation only: safety and cost of the simulation step.
const L := preload("res://tests/tlib.gd")
func _initialize() -> void:
	for n in [50, 100, 250, 500]:
		var t0 := Time.get_ticks_msec()
		var w := Benchmark.build(n)
		var build_ms := Time.get_ticks_msec() - t0
		var trains := 0
		for v in w.vehicle_order:
			if v.is_train: trains += 1
		var err := ""
		var moving_samples := 0
		var samples := 0
		var visits := 0
		var t1 := Time.get_ticks_usec()
		var days := 20
		for step in days * 24:
			w.advance(1.0 / 24.0)
			if step % 6 == 0:
				var e1: String = L.collision_check(w)
				var e2: String = L.road_overlap_check(w)
				if e1 != "" or e2 != "":
					err = e1 + e2
					break
				for v in w.vehicle_order:
					samples += 1
					if v.speed > 0.05: moving_samples += 1
					if v.loading: visits += 1
		var us := Time.get_ticks_usec() - t1
		print("N=%d trains=%d road=%d build=%dms  sim %.2f ms per game day (%.3f ms per 1/24 step)  moving %.0f%%  loading %.0f%%  err: %s" % [
			n, trains, n - trains, build_ms, us / 1000.0 / days, us / 1000.0 / (days * 24), 100.0 * moving_samples / maxf(1, samples), 100.0 * visits / maxf(1, samples), err if err != "" else "none"])
	quit()
