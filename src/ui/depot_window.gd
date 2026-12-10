class_name DepotWindow
extends GameWindow
## Depot: vehicles inside, purchases and (for rail depots) the consist editor.

var depot_id := -1
var kind := "road"
var list_box: VBoxContainer
var shop: VBoxContainer
var draft: Array = []            # consist being designed (rail)
var editing = null               # train whose consist is being edited
var draft_label: RichTextLabel
var draft_box: HBoxContainer
var buy_btn: Button
var truck_cargo := {}
var _sig := ""

func _init(id: int) -> void:
	super()
	depot_id = id
	custom_minimum_size = Vector2(520, 0)

func _ready() -> void:
	var d: Dictionary = hud.world.depots.get(depot_id, {})
	if d.is_empty():
		return
	kind = d.kind
	var t: Town = hud.world.nearest_town(d.x, d.y)
	set_title("%s depot%s" % ["Train" if kind == "rail" else "Road vehicle", (" near " + t.name) if t else ""])
	body.add_child(UI.label("Vehicles inside", 15, UI.ACCENT))
	list_box = UI.vbox(3)
	body.add_child(list_box)
	body.add_child(UI.sep())
	shop = UI.vbox(5)
	body.add_child(shop)
	if kind == "rail":
		_build_train_shop()
	else:
		_build_road_shop()

func _build_road_shop() -> void:
	shop.add_child(UI.label("Buy a road vehicle", 15, UI.ACCENT))
	for m in C.ROAD_VEHICLES:
		var d: Dictionary = C.VEHICLES[m]
		var row := UI.hbox(6)
		shop.add_child(row)
		var info := UI.rich("[b]%s[/b]  %s\n[color=#%s]%s. Capacity %d, speed %s, running %s/yr[/color]" % [
			d.name, C.money(d.price), UI.color_hex(UI.DIM), d.desc, d.capacity, C.kmh(d.speed), C.money(d.running)])
		info.custom_minimum_size = Vector2(330, 0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		if d.has("cargos"):
			var opt := OptionButton.new()
			opt.focus_mode = Control.FOCUS_NONE
			for c in d.cargos:
				opt.add_item(C.cargo_name(c), c)
			opt.tooltip_text = "Cargo configuration"
			truck_cargo[m] = opt
			row.add_child(opt)
		row.add_child(UI.button("Buy", _buy_road.bind(m), "Buy for %s" % C.money(d.price)))

func _buy_road(m: String) -> void:
	var cargo := -1
	if truck_cargo.has(m):
		cargo = truck_cargo[m].get_selected_id()
	var r: Dictionary = hud.world.buy_road_vehicle(depot_id, m, cargo)
	if not r.ok:
		hud.notify(r.err, World.Note.BAD)
		return
	hud.play_ui("buy")
	hud.notify("Bought %s. Give it a route and press Start." % r.vehicle.name, World.Note.INFO)
	hud.open_vehicle(r.vehicle)
	if hud.guide:
		hud.guide.poke()

func _build_train_shop() -> void:
	shop.add_child(UI.label("Consist editor", 15, UI.ACCENT))
	var lr := UI.hbox(5)
	shop.add_child(lr)
	lr.add_child(UI.label("Locomotives:", 14, UI.DIM))
	for m in C.LOCOS:
		var d: Dictionary = C.VEHICLES[m]
		lr.add_child(UI.button(d.name, _add_unit.bind(m), "%s\n%s, top speed %s, power %d, running %s/yr\n%s" % [
			d.name, C.money(d.price), C.kmh(d.speed), int(d.power), C.money(d.running), d.desc]))
	var wr := HFlowContainer.new()
	wr.add_theme_constant_override("h_separation", 5)
	wr.add_theme_constant_override("v_separation", 5)
	shop.add_child(wr)
	wr.add_child(UI.label("Wagons:", 14, UI.DIM))
	for m in C.WAGONS:
		var d2: Dictionary = C.VEHICLES[m]
		var b := UI.button(d2.name, _add_unit.bind(m), "%s\n%s, carries %d %s of %s" % [d2.name, C.money(d2.price), d2.capacity,
			C.CARGO[d2.cargo].unit, C.cargo_name(d2.cargo).to_lower()])
		b.add_theme_color_override("font_color", C.CARGO[d2.cargo].color.lightened(0.35))
		wr.add_child(b)
	draft_box = UI.hbox(3)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(480, 44)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(draft_box)
	shop.add_child(sc)
	draft_label = UI.rich()
	shop.add_child(draft_label)
	var br := UI.hbox(6)
	shop.add_child(br)
	buy_btn = UI.button("Buy train", _buy_train)
	br.add_child(buy_btn)
	br.add_child(UI.button("Clear", func(): draft.clear(); _refresh_draft()))
	br.add_child(UI.button("Cancel edit", func(): editing = null; draft.clear(); _refresh_draft(), "Stop editing the selected train"))
	_refresh_draft()

func _add_unit(m: String) -> void:
	if draft.size() >= 13:
		hud.notify("Trains are limited to 13 vehicles.", World.Note.WARN)
		return
	if C.VEHICLES[m].kind == C.VKind.LOCO:
		var n_loco := 0
		for x in draft:
			if C.VEHICLES[x].kind == C.VKind.LOCO:
				n_loco += 1
		if n_loco == 0:
			draft.push_front(m)
		else:
			draft.insert(n_loco, m)
	else:
		draft.append(m)
	_refresh_draft()

func edit_train(t: Train) -> void:
	editing = t
	draft = t.units.map(func(u): return u.m)
	_refresh_draft()

func _refresh_draft() -> void:
	if draft_box == null:
		return
	for c in draft_box.get_children():
		c.queue_free()
	for i in draft.size():
		var m: String = draft[i]
		var d: Dictionary = C.VEHICLES[m]
		var short: String = "Loco" if d.kind == C.VKind.LOCO else C.CARGO[d.cargo].name.substr(0, 5)
		var b := UI.button(short + " ✕", _remove_unit.bind(i), "Remove %s" % d.name)
		if d.kind == C.VKind.WAGON:
			b.add_theme_color_override("font_color", C.CARGO[d.cargo].color.lightened(0.35))
		else:
			b.add_theme_color_override("font_color", UI.ACCENT)
		draft_box.add_child(b)
	if draft.is_empty():
		draft_box.add_child(UI.label("Add a locomotive, then wagons.", 14, UI.DIM))
	var price := 0.0
	var power := 0.0
	var mass := 0.0
	var vmax := 99.0
	var caps := {}
	var running := 0.0
	var length := 0.0
	for m in draft:
		var d2: Dictionary = C.VEHICLES[m]
		price += d2.price
		power += d2.get("power", 0.0)
		mass += d2.mass
		vmax = minf(vmax, d2.speed)
		running += d2.running
		length += d2.length + 0.05
		if d2.has("capacity"):
			caps[d2.cargo] = caps.get(d2.cargo, 0) + d2.capacity
	var full_mass := mass
	for m in draft:
		var d3: Dictionary = C.VEHICLES[m]
		full_mass += d3.get("capacity", 0) * d3.get("unit_mass", 0.0)
	var t := ""
	if not draft.is_empty():
		var cap_txt: Array = []
		for c in caps:
			cap_txt.append("[color=#%s]%d %s[/color]" % [UI.cargo_hex(c), caps[c], C.cargo_name(c).to_lower()])
		var acc := 2.4 * power / maxf(1.0, full_mass)
		t = "Price %s   Running %s/yr\nTop speed %s   Length %.1f tiles\nCapacity: %s\nAcceleration when full: %s" % [
			C.money(price), C.money(running), C.kmh(vmax if vmax < 99 else 0), length,
			", ".join(cap_txt) if not cap_txt.is_empty() else "none",
			"good" if acc > 5.0 else ("fair" if acc > 2.5 else ("slow: consider a stronger locomotive" if power > 0 else "no locomotive!"))]
		if C.VEHICLES[draft[0]].kind != C.VKind.LOCO:
			t += "\n[color=#%s]The first vehicle must be a locomotive.[/color]" % UI.color_hex(UI.BAD)
	if editing != null:
		var old_price: float = hud.world.consist_price(editing.units.map(func(u): return u.m))
		t += "\n[color=#%s]Editing %s. Changes cost about %s.[/color]" % [UI.color_hex(UI.BLUE), editing.name, C.money(maxf(0.0, price - old_price))]
		buy_btn.text = "Apply to %s" % editing.name
	else:
		buy_btn.text = "Buy train (%s)" % C.money(price) if price > 0 else "Buy train"
	draft_label.text = t
	buy_btn.disabled = draft.is_empty() or C.VEHICLES[draft[0]].kind != C.VKind.LOCO
	reset_size()

func _remove_unit(i: int) -> void:
	draft.remove_at(i)
	_refresh_draft()

func _buy_train() -> void:
	var w: World = hud.world
	if editing != null:
		if not w.vehicles.has(editing.id):
			editing = null
			return
		var r0: Dictionary = w.set_train_consist(editing, draft)
		if not r0.ok:
			hud.notify(r0.err, World.Note.BAD)
			return
		hud.notify("%s now has %d vehicles." % [editing.name, draft.size()], World.Note.INFO)
		hud.play_ui("buy")
		editing = null
		draft.clear()
		_refresh_draft()
		return
	var r: Dictionary = w.buy_train(depot_id, draft)
	if not r.ok:
		hud.notify(r.err, World.Note.BAD)
		return
	hud.play_ui("buy")
	hud.notify("Bought %s. Give it a route and press Start." % r.vehicle.name, World.Note.INFO)
	hud.open_vehicle(r.vehicle)

func refresh() -> void:
	var w: World = hud.world
	if not w.depots.has(depot_id):
		close_window()
		return
	if list_box == null:
		return
	var inside: Array = w.vehicles_in_depot(depot_id)
	var sig := str(inside.map(func(v): return [v.id, v.stopped, v.status]))
	if sig == _sig:
		return
	_sig = sig
	for c in list_box.get_children():
		c.queue_free()
	if inside.is_empty():
		list_box.add_child(UI.label("Empty", 14, UI.DIM))
	for v in inside:
		var row := UI.hbox(5)
		list_box.add_child(row)
		var l := UI.label("%s - %s" % [v.name, v.status], 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		row.add_child(UI.button("Open", func(): hud.open_vehicle(v)))
		if v.is_train:
			row.add_child(UI.button("Edit", func(): edit_train(v), "Load this train into the consist editor"))
		row.add_child(UI.button("Start" if v.stopped else "Stop", func():
			if v.stopped and v.orders.is_empty():
				hud.notify("%s has no route yet." % v.name, World.Note.WARN)
				hud.open_vehicle(v)
			else:
				v.stopped = not v.stopped
			_sig = ""))
		row.add_child(UI.button("Sell", func():
			var r: Dictionary = w.sell_vehicle(v)
			if not r.ok:
				hud.notify(r.err, World.Note.WARN)
			_sig = ""))
