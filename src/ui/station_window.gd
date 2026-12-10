class_name StationWindow
extends GameWindow
## Station: facilities, waiting cargo, acceptance, catchment, deliveries,
## serving vehicles and cargo connections.

var st: Station
var info: RichTextLabel
var show_catch := false

func _init(s: Station) -> void:
	super()
	st = s
	custom_minimum_size = Vector2(430, 0)
	set_title(st.name)
	info = UI.rich()
	body.add_child(info)
	var row := UI.hbox(5)
	body.add_child(row)
	var cb := UI.button("Show catchment", _toggle_catch, "Tint the area this station serves")
	cb.toggle_mode = true
	row.add_child(cb)
	row.add_child(UI.button("Locate", func(): hud.game.rig.look_at_tile(st.x + 0.5, st.y + 0.5)))

func _toggle_catch() -> void:
	show_catch = not show_catch
	var tc: ToolController = hud.tools
	tc._clear_overlay()
	if show_catch:
		tc.show_station_catchment(st)
	tc._flush_overlay()

func close_window() -> void:
	if show_catch:
		_toggle_catch()
	super()

func refresh() -> void:
	var w: World = hud.world
	if not w.stations.has(st.id):
		close_window()
		return
	var map := w.map
	var kinds: Array = []
	var nr := 0
	var nb := 0
	var nt := 0
	for t in st.tiles:
		match map.stile_kind(t):
			C.STile.RAIL: nr += 1
			C.STile.BUS: nb += 1
			C.STile.TRUCK: nt += 1
	if nr > 0: kinds.append("%d platform tile%s" % [nr, "s" if nr > 1 else ""])
	if nb > 0: kinds.append("%d bus stop%s" % [nb, "s" if nb > 1 else ""])
	if nt > 0: kinds.append("%d truck stop%s" % [nt, "s" if nt > 1 else ""])
	var t := "[color=#%s]%s[/color]\n" % [UI.color_hex(UI.DIM), ", ".join(kinds)]
	t += "[b]Waiting cargo[/b] (storage limit %d per cargo)\n" % w.storage_cap
	var any := false
	for c in C.CARGO_COUNT:
		var n := st.waiting_amount(c)
		if n > 0:
			any = true
			var bar := _bar(float(n) / w.storage_cap)
			var srcs := {}
			for p in st.waiting[c]:
				var src: Station = w.stations.get(p.src)
				var nm: String = src.name if src and p.src != st.id else "here"
				srcs[nm] = srcs.get(nm, 0) + p.a
			var from: Array = []
			for k in srcs:
				if k != "here":
					from.append("%d from %s" % [srcs[k], k])
			t += "  [color=#%s]%s[/color]: %s %s%s\n" % [UI.cargo_hex(c), C.cargo_name(c), C.cargo_amount(c, n), bar,
				("  (" + ", ".join(from) + ")") if not from.is_empty() else ""]
	if not any:
		t += "  [color=#%s]None. Cargo appears once a vehicle has tried to load here.[/color]\n" % UI.color_hex(UI.DIM)
	t += "[b]Accepts[/b]: "
	var acc: Array = []
	for c in C.CARGO_COUNT:
		if w.cargo.station_accepts(st, c):
			acc.append("[color=#%s]%s[/color]" % [UI.cargo_hex(c), C.cargo_name(c)])
	t += (", ".join(acc) if not acc.is_empty() else "nothing") + "\n"
	# Supplies from catchment.
	var sup: Array = []
	for iid in st.industries:
		var ind: Industry = w.industries[iid]
		for c in ind.produces():
			sup.append("%s from %s" % [C.cargo_name(c), ind.name])
	if not st.houses.is_empty():
		sup.append("Passengers from %d houses" % st.houses.size())
	t += "[b]Supplies[/b]: %s\n" % (", ".join(sup) if not sup.is_empty() else "nothing nearby")
	# Last month
	var lm: Array = []
	for c in C.CARGO_COUNT:
		if st.last_picked[c] > 0 or st.last_received[c] > 0:
			lm.append("%s: %d picked up, %d delivered" % [C.cargo_name(c), st.last_picked[c], st.last_received[c]])
	if not lm.is_empty():
		t += "[b]Last month[/b]: " + "; ".join(lm) + "\n"
	# Serving vehicles
	var serving: Array = []
	var links := {}
	for v in w.vehicle_order:
		for o in v.orders:
			if o.kind == "station" and o.id == st.id:
				serving.append(v)
				for o2 in v.orders:
					if o2.kind == "station" and o2.id != st.id:
						var s2: Station = w.stations.get(o2.id)
						if s2:
							var caps: PackedInt32Array = v.cap_by_cargo()
							for c in C.CARGO_COUNT:
								if caps[c] > 0:
									links["%s to/from %s" % [C.cargo_name(c), s2.name]] = true
				break
	var served := "no vehicles yet"
	if not serving.is_empty():
		served = ", ".join(serving.slice(0, 8).map(func(v): return v.name))
		if serving.size() > 8:
			served += " and %d more" % (serving.size() - 8)
	t += "[b]Served by[/b]: %s\n" % served
	if not links.is_empty():
		t += "[b]Connections[/b]: %s\n" % ", ".join(links.keys().slice(0, 8))
	if not st.deliveries.is_empty():
		t += "[b]Recent deliveries[/b]\n"
		for d in st.deliveries.slice(0, 5):
			t += "  %s  %s%s  %s\n" % [w.date_string(d.day), C.cargo_amount(d.cargo, d.amount), "" if d.cargo == C.Cargo.PASSENGERS else " of " + C.cargo_name(d.cargo).to_lower(), UI.money_bb(d.income)]
	info.text = t.strip_edges()

static func _bar(f: float) -> String:
	var n := int(clampf(f, 0.0, 1.0) * 10.0 + 0.5)
	return "[color=#%s]%s[/color][color=#3a3f47]%s[/color]" % [UI.color_hex(UI.ACCENT if f < 0.9 else UI.BAD), "■".repeat(n), "■".repeat(10 - n)]
