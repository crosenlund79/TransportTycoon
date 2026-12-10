extends Node
## Drives the real game UI with synthesized mouse and keyboard events:
## hotkeys, construction tools (click and drag), the depot shop, the vehicle
## route editor, speed buttons, pause-time building and demolition.
## Run: godot --path . -- --seed=1950 --uitest   (add --headless for no window)

const S := preload("res://tests/scenarios.gd")

var app
var game: Game
var hud: HUD
var w: World
var fails: Array = []
var shots := false

func _ready() -> void:
	app = get_parent()
	game = app.game
	hud = app.hud
	w = game.world
	shots = DisplayServer.get_name() != "headless"
	_run.call_deferred()

func check(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	if not cond:
		fails.append(what)

func frames(n: int = 2) -> void:
	for i in n:
		await get_tree().process_frame

func screen_of(t: Vector2i) -> Vector2:
	var p := Vector3(t.x + 0.5, w.map.height_at(t.x + 0.5, t.y + 0.5), t.y + 0.5)
	return game.rig.cam.unproject_position(p)

func look(t: Vector2i, d: float = 22.0) -> void:
	game.rig.look_at_tile(t.x + 0.5, t.y + 0.5, d, true)
	await frames(3)

func key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await frames(1)
	var e2 := e.duplicate()
	e2.pressed = false
	Input.parse_input_event(e2)
	await frames(1)

func mouse(pos: Vector2, pressed: bool, motion := true) -> void:
	if motion:
		var m := InputEventMouseMotion.new()
		m.position = pos
		m.global_position = pos
		Input.parse_input_event(m)
		await frames(1)
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = pressed
	b.position = pos
	b.global_position = pos
	Input.parse_input_event(b)
	await frames(1)

func click_tile(t: Vector2i) -> void:
	var p := screen_of(t)
	await mouse(p, true)
	await mouse(p, false, false)

func drag_tiles(a: Vector2i, b: Vector2i, shot := "") -> void:
	await mouse(screen_of(a), true)
	var m := InputEventMouseMotion.new()
	m.position = screen_of(b)
	Input.parse_input_event(m)
	await frames(3)
	if shot != "":
		await capture(shot)
	print("  debug drag: dragging ", hud.tools.dragging, " start ", hud.tools.drag_start, " hover ", hud.tools.hover, " plan ok ", hud.tools.plan.get("ok"), " ", hud.tools.plan.get("err"))
	await mouse(screen_of(b), false, false)
	print("  debug after release: dragging ", hud.tools.dragging)

func capture(name: String) -> void:
	if not shots:
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://captures/" + name + ".png")
	print("  captured ", name)

func find_button(root: Node, text: String) -> Button:
	for c in root.get_children():
		if c is Button and (c.text == text or c.text.begins_with(text + " (")) and c.is_visible_in_tree() and not c.disabled:
			return c
		var r := find_button(c, text)
		if r:
			return r
	return null

func press(root: Node, text: String) -> bool:
	var b := find_button(root, text)
	if b == null:
		return false
	b.pressed.emit()
	await frames(2)
	return true

func _run() -> void:
	await frames(5)
	if str(app.args.get("uitest")) == "2":
		await _run_part2()
		return
	print("UI flow test on seed ", w.seed)
	hud.guide.visible = true
	var bl_pair := _town_pair()
	var ta: Town = bl_pair[0]
	var tb: Town = bl_pair[1]
	# --- Pause, then build while paused --------------------------------------
	await key(KEY_SPACE)
	check(game.speed_idx == 0, "Space pauses the game")
	var day0 := w.day
	# --- Bus stops via hotkey 2 and clicks ------------------------------------
	await key(KEY_2)
	check(hud.tools.tool == "bus", "hotkey 2 selects the bus stop tool")
	var pa := S.stop_site(w, ta.cx, ta.cy, C.STile.BUS)
	var pb := S.stop_site(w, tb.cx, tb.cy, C.STile.BUS)
	var money0 := w.company.money
	await look(pa)
	var sp0 := screen_of(pa)
	var mm := InputEventMouseMotion.new()
	mm.position = sp0
	Input.parse_input_event(mm)
	await frames(2)
	print("  debug: tile ", pa, " screen ", sp0, " hover ", hud.tools.hover, " pick ", game.rig.pick_ground(sp0), " vp ", get_viewport().get_visible_rect().size, " plan ", hud.tools.plan)
	await capture("ui_stop_preview")
	await click_tile(pa)
	check(w.map.stile_kind(w.map.idx(pa.x, pa.y)) == C.STile.BUS, "bus stop built in %s by clicking (%d,%d)" % [ta.name, pa.x, pa.y])
	check(w.company.money < money0, "construction is paid (%s)" % C.money(money0 - w.company.money))
	await look(pb)
	await click_tile(pb)
	check(w.map.stile_kind(w.map.idx(pb.x, pb.y)) == C.STile.BUS, "bus stop built in %s" % tb.name)
	# --- Road depot -------------------------------------------------------------
	await key(KEY_4)
	var ds := S.road_depot_site(w, pa)
	await look(ds[0])
	await click_tile(ds[0])
	var depot_id := -1
	for d in w.depots.values():
		if d.x == ds[0].x and d.y == ds[0].y:
			depot_id = d.id
	check(depot_id >= 0, "road depot built by clicking")
	check(w.day == day0, "building works while paused (date unchanged)")
	# --- Road drag: a short new road from a town road outward -----------------
	await key(KEY_1)
	var ra := _road_end(ta)
	if ra.size() == 2:
		await look(ra[0], 26.0)
		var before := _road_tiles()
		await drag_tiles(ra[0], ra[1], "ui_road_drag")
		check(_road_tiles() > before, "road drag builds road (%d new tiles)" % (_road_tiles() - before))
	# --- Inspect the depot and buy a bus through the depot window -------------
	await key(KEY_ESCAPE)
	check(hud.tools.tool == "inspect", "Esc returns to the inspect tool")
	await look(ds[0])
	await click_tile(ds[0])
	var dw = hud.windows.get("dep%d" % depot_id)
	check(dw != null, "clicking the depot opens the depot window")
	var nveh := w.vehicle_order.size()
	if dw:
		await press(dw, "Buy")
	check(w.vehicle_order.size() == nveh + 1, "Buy button purchases a bus")
	var bus: Vehicle = w.vehicle_order.back() if w.vehicle_order.size() > nveh else null
	if bus:
		var vw = hud.windows.get("veh%d" % bus.id)
		check(vw != null, "the new bus's window opens")
		if vw:
			for st in w.stations.values():
				var idx: int = vw.add_opt.get_item_index(st.id)
				if idx >= 0:
					vw.add_opt.select(idx)
					await press(vw, "Add stop")
			check(bus.orders.size() == 2, "route editor adds both stops (%d orders)" % bus.orders.size())
			# Full load at the first stop through the mode selector.
			await frames(3)
			await capture("ui_vehicle_window")
			await press(vw, "Start")
			check(not bus.stopped, "Start button starts the bus")
	# --- Rail: drag track, a signal, then demolish ------------------------------
	while not hud.windows.is_empty():
		await key(KEY_ESCAPE)
	var rx := _empty_strip()
	if rx.x >= 0:
		await key(KEY_6)
		await look(rx + Vector2i(4, 0), 24.0)
		var tracks0 := _rail_tiles()
		await drag_tiles(rx, rx + Vector2i(9, 0), "ui_rail_drag")
		check(_rail_tiles() >= tracks0 + 10, "rail drag lays 10 tiles of track")
		await key(KEY_9)
		var sig0 := w.map.signals.size()
		var st4 := rx + Vector2i(4, 0)
		var sp := game.rig.cam.unproject_position(Vector3(st4.x + 0.9, w.map.height_at(st4.x + 0.9, st4.y + 0.5), st4.y + 0.5))
		await mouse(sp, true)
		await mouse(sp, false, false)
		check(w.map.signals.size() == sig0 + 1, "signal tool places a signal on the tile edge under the cursor")
		await capture("ui_signal")
		await key(KEY_DELETE)
		var m1 := w.company.money
		await drag_tiles(rx + Vector2i(7, 0), rx + Vector2i(9, 0))
		check(w.map.rail[w.map.idx(rx.x + 8, rx.y)] == 0 and w.company.money < m1, "demolish drag removes track and charges %s" % C.money(m1 - w.company.money))
		await key(KEY_ESCAPE)
	# --- Speeds -------------------------------------------------------------------
	await key(KEY_PERIOD)
	check(game.speed_idx == 1, "'.' raises the speed from pause to 1x")
	hud.set_speed(4)
	var d1 := w.day
	await get_tree().create_timer(3.0).timeout
	check(w.day - d1 >= 8, "8x speed advances about 12 days in 3 s (got %d)" % (w.day - d1))
	# --- Windows ---------------------------------------------------------------------
	hud.open_finances()
	hud.open_vehicle_list()
	hud.open_station_list()
	await frames(5)
	check(hud.windows.has("fin") and hud.windows.has("vlist") and hud.windows.has("slist"), "finance, vehicle and station lists open")
	await capture("ui_windows")
	for k in hud.windows.size():
		await key(KEY_ESCAPE)
	check(hud.windows.is_empty(), "Esc closes windows one by one")
	print("UI FLOW: %s (%d failures)" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	get_tree().quit(0 if fails.is_empty() else 1)

func _town_pair() -> Array:
	var best := 1e9
	var pair := []
	for i in w.towns.size():
		for j in range(i + 1, w.towns.size()):
			var d := Vector2(w.towns[i].cx - w.towns[j].cx, w.towns[i].cy - w.towns[j].cy).length()
			if d < best:
				best = d
				pair = [w.towns[i], w.towns[j]]
	return pair

func _road_tiles() -> int:
	var n := 0
	for r in w.map.road:
		if r != 0:
			n += 1
	return n

func _rail_tiles() -> int:
	var n := 0
	for r in w.map.rail:
		if r != 0:
			n += 1
	return n

## A dead-end town road and an empty tile 4 steps further in the same direction.
func _road_end(t: Town) -> Array:
	for y in range(t.cy - 8, t.cy + 9):
		for x in range(t.cx - 8, t.cx + 9):
			var i := w.map.idx(x, y)
			var bits: int = w.map.road[i]
			if bits == 0 or w.map.occ[i] != 0:
				continue
			for e in 4:
				if bits == (1 << C.opposite(e)):
					var b := Vector2i(x + C.DX[e] * 4, y + C.DY[e] * 4)
					if w.map.inb(b.x, b.y) and w.builder.plan_road(Vector2i(x, y), b).ok:
						return [Vector2i(x, y), b]
	return []

## Ten empty, buildable tiles in a row, away from towns.
func _empty_strip() -> Vector2i:
	for y in range(20, 110, 3):
		for x in range(20, 100, 3):
			if w.builder.plan_rail(Vector2i(x, y), Vector2i(x + 9, y)).ok:
				var p: Dictionary = w.builder.plan_rail(Vector2i(x, y), Vector2i(x + 9, y))
				if p.steps.size() == 10 and p.new == 10:
					var straight := true
					for s in p.steps:
						if s[1] != y:
							straight = false
					if straight:
						return Vector2i(x, y)
	return Vector2i(-1, -1)

## Part 2, on the demo save (tests/make_demo_save.gd, then --load=manual --uitest=2):
## consist editor, load modes, station catchment, send to depot, F3, pause-menu save/load.
func _run_part2() -> void:
	print("UI flow part 2 on a loaded game (%d vehicles)" % w.vehicle_order.size())
	await key(KEY_F3)
	check(hud.f3_on and hud.f3.visible, "F3 shows the performance overlay")
	await frames(10)
	print("  overlay: ", hud.f3.text.replace("\n", " | "))
	# Rail depot of the coal line: build a consist in the depot window.
	var rail_depot := -1
	for d in w.depots.values():
		if d.kind == "rail":
			rail_depot = d.id
			break
	var dep: Dictionary = w.depots[rail_depot]
	await look(Vector2i(dep.x, dep.y), 16.0)
	await click_tile(Vector2i(dep.x, dep.y))
	var dw = hud.windows.get("dep%d" % rail_depot)
	check(dw != null, "clicking a train depot opens the consist editor")
	var n0 := w.vehicle_order.size()
	while w.borrow():
		pass
	if dw:
		await press(dw, C.VEHICLES["loco_diesel"].name)
		for i in 3:
			await press(dw, C.VEHICLES["wagon_coal"].name)
		await press(dw, C.VEHICLES["wagon_ore"].name)
		check(dw.draft.size() == 5, "consist editor drafts 1 locomotive + 4 wagons")
		await capture("ui_consist_editor")
		await press(dw, "Buy train")
	check(w.vehicle_order.size() == n0 + 1 and w.vehicle_order.back().is_train, "Buy train purchases the drafted train")
	var t: Train = w.vehicle_order.back()
	var vw = hud.windows.get("veh%d" % t.id)
	if vw:
		var ids: Array = []
		for o in w.vehicles[4].orders:
			ids.append(o.id)
		for sid in ids:
			vw.add_opt.select(vw.add_opt.get_item_index(sid))
			await press(vw, "Add stop")
		await frames(3)
		var mode_opt: OptionButton = null
		for row in vw.orders_box.get_children():
			for c in row.get_children():
				if c is OptionButton and mode_opt == null:
					mode_opt = c
		if mode_opt:
			mode_opt.select(Vehicle.Mode.FULL)
			mode_opt.item_selected.emit(Vehicle.Mode.FULL)
		check(t.orders.size() == 2 and t.orders[0].mode == Vehicle.Mode.FULL, "route editor: two stops, first set to full load")
		await press(vw, "Start")
		check(not t.stopped, "the new train starts")
		await frames(3)
		await capture("ui_train_window")
	while not hud.windows.is_empty():
		await key(KEY_ESCAPE)
	# Station window with catchment overlay.
	var st: Station = w.stations.values()[0]
	hud.open_station(st)
	await frames(3)
	var sw = hud.windows.get("st%d" % st.id)
	await press(sw, "Show catchment")
	check(sw.show_catch, "station window toggles the catchment overlay")
	await look(Vector2i(st.x, st.y), 24.0)
	await capture("ui_station_catchment")
	while not hud.windows.is_empty():
		await key(KEY_ESCAPE)
	# Send a running train to the depot.
	var t1: Vehicle = w.vehicles[4]
	hud.open_vehicle(t1)
	await frames(2)
	await press(hud.windows["veh4"], "Go to depot")
	check(t1.send_to_depot, "Go to depot sets the vehicle heading for a depot")
	while not hud.windows.is_empty():
		await key(KEY_ESCAPE)
	# Pause menu: save, then load.
	await key(KEY_ESCAPE)
	check(app.pause.visible and game.speed_idx == 0, "Esc with no windows opens the pause menu and pauses")
	var m0 := FileAccess.get_modified_time(SaveGame.MANUAL)
	var date := w.date_string()
	var nsaved := w.vehicle_order.size()
	await get_tree().create_timer(1.1).timeout
	await press(app.pause, "Save game")
	check(FileAccess.get_modified_time(SaveGame.MANUAL) > m0, "Save game writes the manual slot")
	await capture("ui_pause_menu")
	var old_world := w
	await press(app.pause, "Load saved game")
	await frames(5)
	check(app.game.world != old_world and app.game.world.date_string() == date and app.game.world.vehicle_order.size() == nsaved, "Load saved game restores the saved state (%s, %d vehicles)" % [app.game.world.date_string(), app.game.world.vehicle_order.size()])
	print("UI FLOW 2: %s (%d failures)" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	get_tree().quit(0 if fails.is_empty() else 1)
