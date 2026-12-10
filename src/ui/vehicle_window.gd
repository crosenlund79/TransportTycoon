class_name VehicleWindow
extends GameWindow
## Details of one vehicle: status (with the reason when waiting), cargo,
## profit, controls (start/stop, depot, follow, sell, refit) and the route
## editor (orders with load instructions, reorder, skip, copy).

var v
var info: RichTextLabel
var orders_box: VBoxContainer
var warn_label: RichTextLabel
var log_label: RichTextLabel
var start_btn: Button
var depot_btn: Button
var sell_btn: Button
var refit_opt: OptionButton
var add_opt: OptionButton
var copy_opt: OptionButton
var _orders_sig := ""
var _stations_sig := ""

func _init(vehicle) -> void:
	super()
	v = vehicle
	custom_minimum_size = Vector2(440, 0)
	set_title(v.name)
	info = UI.rich()
	body.add_child(info)
	var row := UI.hbox(5)
	body.add_child(row)
	start_btn = UI.button("Start", _toggle_start, "Start or stop the vehicle")
	row.add_child(start_btn)
	depot_btn = UI.button("Go to depot", _depot, "Send to the nearest depot and stop there")
	row.add_child(depot_btn)
	row.add_child(UI.button("Follow", _follow, "Camera follows this vehicle (pan to stop)"))
	row.add_child(UI.button("Locate", _locate, "Centre the view on the vehicle"))
	sell_btn = UI.button("Sell", _sell, "Sell (only when stopped in a depot)")
	row.add_child(sell_btn)
	if not v.is_train and C.VEHICLES[v.model()].has("cargos"):
		var rr := UI.hbox(5)
		body.add_child(rr)
		rr.add_child(UI.label("Cargo:", 14, UI.DIM))
		refit_opt = OptionButton.new()
		refit_opt.focus_mode = Control.FOCUS_NONE
		for c in C.VEHICLES[v.model()].cargos:
			refit_opt.add_item(C.cargo_name(c), c)
		refit_opt.tooltip_text = "Change the cargo this truck carries (in a depot, empty)"
		refit_opt.item_selected.connect(_refit)
		rr.add_child(refit_opt)
	if v.is_train:
		body.add_child(UI.button("Edit consist in depot", _edit_consist, "Add or remove wagons (the train must be in a depot)"))
	body.add_child(UI.sep())
	var oh := UI.hbox(6)
	body.add_child(oh)
	oh.add_child(UI.label("Route", 16, UI.ACCENT))
	oh.add_child(UI.spacer())
	orders_box = UI.vbox(3)
	body.add_child(orders_box)
	var add_row := UI.hbox(5)
	body.add_child(add_row)
	add_opt = OptionButton.new()
	add_opt.focus_mode = Control.FOCUS_NONE
	add_opt.custom_minimum_size = Vector2(250, 0)
	add_opt.tooltip_text = "Stations this vehicle can use"
	add_row.add_child(add_opt)
	add_row.add_child(UI.button("Add stop", _add_order, "Append the chosen station to the route"))
	add_row.add_child(UI.button("Add depot visit", _add_depot, "Visit a depot for servicing on each round"))
	var copy_row := UI.hbox(5)
	body.add_child(copy_row)
	copy_opt = OptionButton.new()
	copy_opt.focus_mode = Control.FOCUS_NONE
	copy_opt.custom_minimum_size = Vector2(250, 0)
	copy_row.add_child(copy_opt)
	copy_row.add_child(UI.button("Copy route", _copy_orders, "Duplicate the route of another vehicle of the same kind"))
	warn_label = UI.rich()
	body.add_child(warn_label)
	body.add_child(UI.sep())
	body.add_child(UI.label("Recent activity", 14, UI.DIM))
	log_label = UI.rich()
	body.add_child(log_label)

func refresh() -> void:
	var w: World = hud.world
	if not w.vehicles.has(v.id):
		close_window()
		return
	set_title(v.name)
	var stc := UI.TEXT
	var waiting: bool = not v.in_depot and not v.loading and v.speed < 0.01 and not v.stopped
	if v.warning != "" or (waiting and v.wait_days > 3.0):
		stc = UI.WARN
	var t := "[b]%s[/b]  [color=#%s]%s[/color]\n" % [_model_name(), UI.color_hex(stc), v.status]
	t += "Speed: %s (max %s)   Age: %d years\n" % [C.kmh(v.speed), C.kmh(v.max_speed()), v.age_days / 365]
	t += "Load: %s\n" % v.cargo_summary()
	t += "Profit this year: %s   last year: %s\n" % [UI.money_bb(v.profit_year), UI.money_bb(v.profit_last)]
	t += "Running cost: %s/year   Value: %s" % [C.money(v.running_cost()), C.money(v.value())]
	if v.is_train:
		t += "\nConsist: %s\nLength %.1f tiles, power %d, weight %d t" % [_consist_text(), v.length, int(v.total_power()), int(v.total_mass())]
	info.text = t
	start_btn.text = "Stop" if not v.stopped else "Start"
	depot_btn.text = "Cancel depot" if v.send_to_depot else "Go to depot"
	depot_btn.disabled = v.in_depot
	sell_btn.disabled = not (v.in_depot and v.stopped)
	if refit_opt:
		refit_opt.disabled = not v.in_depot or v.total_load() > 0
		refit_opt.select(refit_opt.get_item_index(v.units[0].c))
	var sig := str(v.orders) + str(v.cur)
	if sig != _orders_sig:
		_orders_sig = sig
		_rebuild_orders()
	var ssig := str(w.stations.keys()) + str(w.vehicle_order.size())
	if ssig != _stations_sig:
		_stations_sig = ssig
		_fill_station_options()
	var probs: Array = v.order_problems()
	if v.warning != "" and not probs.has(v.warning):
		probs.push_front(v.warning)
	if v.orders.is_empty():
		probs = ["No route yet: add at least two stops, then press Start."]
	warn_label.text = "\n".join(probs.map(func(p): return "[color=#%s]! %s[/color]" % [UI.color_hex(UI.WARN), p]))
	warn_label.visible = not probs.is_empty()
	var lines: Array = []
	for e in v.trip_log:
		lines.append("[color=#%s]%s[/color]  %s" % [UI.color_hex(UI.DIM), w.date_string(e.day), e.text])
	log_label.text = "\n".join(lines) if not lines.is_empty() else "[color=#%s]Nothing yet[/color]" % UI.color_hex(UI.DIM)

func _model_name() -> String:
	if v.is_train:
		return C.VEHICLES[v.lead_model()].name if not v.units.is_empty() else "Train"
	var n: String = C.VEHICLES[v.model()].name
	if v.type_name() == "Truck":
		n += " (%s)" % C.cargo_name(v.units[0].c)
	return n

func _consist_text() -> String:
	var counts := {}
	var order: Array = []
	for u in v.units:
		var nm: String = C.VEHICLES[u.m].name
		if not counts.has(nm):
			order.append(nm)
		counts[nm] = counts.get(nm, 0) + 1
	return ", ".join(order.map(func(n): return "%d x %s" % [counts[n], n] if counts[n] > 1 else n))

func _rebuild_orders() -> void:
	for c in orders_box.get_children():
		c.queue_free()
	var w: World = hud.world
	if v.orders.is_empty():
		orders_box.add_child(UI.label("No stops yet.", 14, UI.DIM))
		return
	for i in v.orders.size():
		var o: Dictionary = v.orders[i]
		var row := UI.hbox(4)
		orders_box.add_child(row)
		var cur_mark := UI.button(">" if i == v.cur else "%d" % (i + 1), _skip_to.bind(i), "Go to this stop next")
		cur_mark.custom_minimum_size = Vector2(30, 0)
		if i == v.cur:
			cur_mark.add_theme_color_override("font_color", UI.ACCENT)
		row.add_child(cur_mark)
		var name: String = v.order_target_name(o) if o.kind == "station" else "Service at depot"
		var nl := UI.label(name, 14)
		nl.custom_minimum_size = Vector2(150, 0)
		nl.clip_text = true
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nl)
		if o.kind == "station":
			var mo := OptionButton.new()
			mo.focus_mode = Control.FOCUS_NONE
			for k in Vehicle.MODE_NAMES.size():
				mo.add_item(Vehicle.MODE_NAMES[k], k)
				mo.set_item_tooltip(k, Vehicle.MODE_HINTS[k])
			mo.select(o.mode)
			mo.tooltip_text = Vehicle.MODE_HINTS[o.mode]
			mo.item_selected.connect(func(idx): o.mode = idx; _orders_sig = "")
			row.add_child(mo)
			var st: Station = w.stations.get(o.id)
			if st:
				row.add_child(UI.button("View", func(): hud.open_station(st), "Open the station"))
		row.add_child(UI.button("↑", _move.bind(i, -1), "Move up"))
		row.add_child(UI.button("↓", _move.bind(i, 1), "Move down"))
		row.add_child(UI.button("✕", _remove.bind(i), "Remove this stop"))

func _fill_station_options() -> void:
	var w: World = hud.world
	add_opt.clear()
	var sts: Array = w.stations.values().filter(func(s): return v.can_use_station(s))
	sts.sort_custom(func(a, b): return a.name < b.name)
	for s in sts:
		add_opt.add_item(s.name, s.id)
	if sts.is_empty():
		add_opt.add_item("(no suitable %s yet)" % v.station_need(), -1)
	copy_opt.clear()
	var n := 0
	for o in w.vehicles_list_sorted():
		if o != v and o.type_name() == v.type_name() and not o.orders.is_empty():
			copy_opt.add_item("%s (%d stops)" % [o.name, o.orders.size()], o.id)
			n += 1
	if n == 0:
		copy_opt.add_item("(no other %s with a route)" % v.type_name().to_lower(), -1)

func _toggle_start() -> void:
	if v.stopped and v.orders.is_empty():
		hud.notify("%s has no route. Add stops first." % v.name, World.Note.WARN)
		return
	v.stopped = not v.stopped
	hud.play_ui("click")
	if hud.guide:
		hud.guide.poke()

func _depot() -> void:
	v.send_to_depot = not v.send_to_depot
	v.route_rev = -1
	if v.send_to_depot and v.stopped:
		v.stopped = false

func _follow() -> void:
	if v.in_depot:
		hud.notify("%s is inside a depot." % v.name, World.Note.INFO)
		return
	hud.game.rig.set_follow(v)
	hud.game.vview.selected = v

func _locate() -> void:
	var p: Vector3 = v.world_position()
	hud.game.rig.look_at_tile(p.x, p.z)
	hud.game.vview.selected = v

func _sell() -> void:
	var r: Dictionary = hud.world.sell_vehicle(v)
	if r.ok:
		hud.notify("%s sold for %s." % [v.name, C.money(r.value)], World.Note.INFO)
		close_window()
	else:
		hud.notify(r.err, World.Note.WARN)

func _refit(idx: int) -> void:
	var c := refit_opt.get_item_id(idx)
	if not v.refit(c):
		hud.notify("Refit needs the truck empty and inside a depot.", World.Note.WARN)

func _edit_consist() -> void:
	if not v.in_depot:
		hud.notify("Send the train to a depot first.", World.Note.WARN)
		return
	var dw = hud.open_window("dep%d" % v.depot_id, DepotWindow.new(v.depot_id))
	dw.edit_train(v)

func _add_order() -> void:
	var sid := add_opt.get_selected_id()
	if sid < 0:
		return
	v.orders.append({"kind": "station", "id": sid, "mode": Vehicle.Mode.NORMAL})
	v.route_rev = -1
	_orders_sig = ""
	refresh()
	if hud.guide:
		hud.guide.poke()

func _add_depot() -> void:
	var w: World = hud.world
	var kind := "rail" if v.is_train else "road"
	var best := -1
	var bd := 1e9
	var p: Vector3 = v.world_position()
	for d in w.depots.values():
		if d.kind == kind:
			var dd := Vector2(d.x - p.x, d.y - p.z).length()
			if dd < bd:
				bd = dd
				best = d.id
	if best < 0:
		hud.notify("Build a %s depot first." % ("train" if v.is_train else "road vehicle"), World.Note.WARN)
		return
	v.orders.append({"kind": "depot", "id": best, "mode": 0})
	_orders_sig = ""

func _copy_orders() -> void:
	var oid := copy_opt.get_selected_id()
	var o = hud.world.vehicles.get(oid)
	if o == null:
		return
	v.orders = o.orders.duplicate(true)
	v.cur = 0
	v.route_rev = -1
	_orders_sig = ""

func _skip_to(i: int) -> void:
	if v.loading:
		return
	v.cur = i
	v.route_rev = -1
	_orders_sig = ""

func _move(i: int, d: int) -> void:
	var j := i + d
	if j < 0 or j >= v.orders.size():
		return
	var tmp = v.orders[i]
	v.orders[i] = v.orders[j]
	v.orders[j] = tmp
	if v.cur == i:
		v.cur = j
	elif v.cur == j:
		v.cur = i
	v.route_rev = -1
	_orders_sig = ""

func _remove(i: int) -> void:
	v.orders.remove_at(i)
	if v.cur > i or v.cur >= v.orders.size():
		v.cur = maxi(0, v.cur - 1)
	v.route_rev = -1
	_orders_sig = ""

func close_window() -> void:
	if hud and hud.game.vview.selected == v:
		hud.game.vview.selected = null
	super()
