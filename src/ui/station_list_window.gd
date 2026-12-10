class_name StationListWindow
extends ListWindow
## Every station with waiting cargo and the number of vehicles serving it.

func _init() -> void:
	super()
	set_title("Stations")
	custom_minimum_size = Vector2(640, 0)
	_setup_table(["Station", "Facilities", "Waiting", "Vehicles"], [170, 120, 240, 70])

func rows() -> Array:
	var w: World = hud.world
	var serving := {}
	for v in w.vehicle_order:
		var seen := {}
		for o in v.orders:
			if o.kind == "station" and not seen.has(o.id):
				seen[o.id] = true
				serving[o.id] = serving.get(o.id, 0) + 1
	var ids: Array = w.stations.keys()
	ids.sort()
	var out: Array = []
	for id in ids:
		var st: Station = w.stations[id]
		var fac: Array = []
		if st.has_kind(w.map, C.STile.RAIL): fac.append("Rail")
		if st.has_kind(w.map, C.STile.BUS): fac.append("Bus")
		if st.has_kind(w.map, C.STile.TRUCK): fac.append("Truck")
		var wt: Array = []
		for c in C.CARGO_COUNT:
			var n := st.waiting_amount(c)
			if n > 0:
				wt.append("[color=#%s]%d %s[/color]" % [UI.cargo_hex(c), n, C.cargo_name(c).to_lower()])
		out.append([id, [st.name, ", ".join(fac), " ".join(wt) if not wt.is_empty() else "[color=#%s]-[/color]" % UI.color_hex(UI.DIM),
			str(serving.get(id, 0))], hud.open_station.bind(st)])
	summary.text = "%d stations" % out.size() if not out.is_empty() else "No stations yet. Use the bus stop, truck stop or railway station tools."
	return out
