class_name BenchmarkRunner
extends Node
## Runs the benchmark: a fixed camera path over the shared network at 1x
## speed (a warm-up, an overview orbit, then a low close pass), records frame
## times and simulation cost, and reports the result with the conditions.

signal finished(report: String)

const WARMUP := 4.0

var game: Game
var duration := 30.0
var n_vehicles := 0
var _t := 0.0
var frames := PackedFloat32Array()
var sim_ms := PackedFloat32Array()
var drawn := 0
var _drawn_n := 0
var label: Label
var done := false
var render_cpu := PackedFloat32Array()
var render_gpu := PackedFloat32Array()
var draw_calls := PackedFloat32Array()
var prims := PackedFloat32Array()

func setup(g: Game, n: int, secs: float) -> void:
	game = g
	n_vehicles = n
	duration = secs
	game.set_speed(1)
	game.daynight.time_of_day = 0.42
	game.daynight.enabled = false
	game.rig.keyboard_enabled = false
	RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(), true)

func _process(dt: float) -> void:
	if done:
		return
	_t += dt
	var total := WARMUP + duration
	var u := clampf((_t - WARMUP) / duration, 0.0, 1.0)
	var c := Vector3(63, 0, 63)
	var rig := game.rig
	if u < 0.5:
		var a := u * 2.0
		rig._t_yaw = deg_to_rad(30.0 + a * 220.0)
		rig.look_at_tile(c.x, c.z, 85.0, true)
		rig.yaw = rig._t_yaw
	else:
		var a := (u - 0.5) * 2.0
		rig._t_yaw = deg_to_rad(45.0)
		rig.yaw = rig._t_yaw
		rig.look_at_tile(lerpf(20.0, 106.0, a), lerpf(24.0, 100.0, a), 22.0, true)
	if _t > WARMUP:
		frames.append(dt * 1000.0)
		sim_ms.append(game.world.sim_usec / 1000.0)
		drawn += game.vview.drawn
		_drawn_n += 1
		var rid := game.get_viewport().get_viewport_rid()
		render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
		render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		draw_calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		prims.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	if label:
		label.text = "Benchmark: %d vehicles   %.0f s left" % [n_vehicles, maxf(0.0, total - _t)]
	if _t >= total:
		done = true
		finished.emit(report())

func _ms_per_day(ssum: float) -> float:
	var days := 0.0
	for f in frames:
		days += minf(f / 1000.0, 0.1) / C.SECONDS_PER_DAY
	return ssum / maxf(0.0001, days)

static func _avg(a: PackedFloat32Array) -> float:
	var t := 0.0
	for x in a:
		t += x
	return t / maxf(1, a.size())

func report() -> String:
	var sorted := frames.duplicate()
	sorted.sort()
	var n := sorted.size()
	var sum := 0.0
	for f in sorted:
		sum += f
	var avg := sum / maxf(1, n)
	var p50: float = sorted[n / 2] if n > 0 else 0.0
	var p99: float = sorted[mini(n - 1, int(n * 0.99))] if n > 0 else 0.0
	var ssum := 0.0
	for s in sim_ms:
		ssum += s
	var trains := 0
	for v in game.world.vehicle_order:
		if v.is_train:
			trains += 1
	var vp := game.get_viewport()
	var lines: Array = [
		"Transport Tycoon benchmark (%s)" % Time.get_datetime_string_from_system(true),
		"Vehicles: %d (%d trains, %d road vehicles) on a shared network (9 cells, each with two rail loops and a road grid)" % [game.world.vehicle_order.size(), trains, game.world.vehicle_order.size() - trains],
		"Measured %.0f s after %.0f s warm-up at 1x speed, %d frames" % [duration, WARMUP, n],
		"Average %.1f FPS (%.2f ms), median %.2f ms, 99th percentile %.2f ms (1%% low %.1f FPS)" % [1000.0 / maxf(0.01, avg), avg, p50, p99, 1000.0 / maxf(0.01, p99)],
		"Render: CPU %.2f ms, GPU %.2f ms per frame (averages); %.0f draw calls, %.0f k primitives per frame" % [_avg(render_cpu), _avg(render_gpu), _avg(draw_calls), _avg(prims) / 1000.0],
		"Simulation %.2f ms per frame on average; %.0f vehicles drawn per frame on average" % [ssum / maxf(1, sim_ms.size()), float(drawn) / maxf(1, _drawn_n)],
		"Simulation cost %.0f ms per game day: at most about %.1f game days per real second (1x = 0.5, 8x = 4)" % [_ms_per_day(ssum), 1000.0 / maxf(0.01, _ms_per_day(ssum))],
		"Resolution %dx%d, quality %s, renderer %s, vsync %s" % [vp.get_visible_rect().size.x, vp.get_visible_rect().size.y, Settings.QUALITY_NAMES[Settings.quality],
			ProjectSettings.get_setting("rendering/renderer/rendering_method"), "on" if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else "off"],
		"GPU: %s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()],
		"CPU: %s, %d threads; OS: %s; Godot %s" % [OS.get_processor_name(), OS.get_processor_count(), OS.get_name(), Engine.get_version_info().string],
	]
	return "\n".join(lines)
