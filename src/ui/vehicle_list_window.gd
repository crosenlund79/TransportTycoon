class_name VehicleListWindow
extends ListWindow
## All vehicles with status and profit. Sort by number or by profit.

var sort_profit := false
var filter := 0     # 0 all, 1 trains, 2 road

func _init() -> void:
	super()
	set_title("Vehicles")
	custom_minimum_size = Vector2(720, 0)
	var top := UI.hbox(5)
	body.add_child(top)
	for spec in [["All", 0], ["Trains", 1], ["Road vehicles", 2]]:
		top.add_child(UI.button(spec[0], func(): filter = spec[1]; refresh()))
	top.add_child(UI.spacer())
	top.add_child(UI.button("Sort by number", func(): sort_profit = false; refresh()))
	top.add_child(UI.button("Sort by profit", func(): sort_profit = true; refresh(), "Most profitable first (this year plus last year)"))
	_setup_table(["Vehicle", "Type", "Status", "Profit this year", "Last year"], [130, 120, 230, 110, 100])

func rows() -> Array:
	var w: World = hud.world
	var vs: Array = w.vehicle_profit_rank() if sort_profit else w.vehicles_list_sorted()
	var out: Array = []
	var total_y := 0.0
	var total_l := 0.0
	var losing := 0
	for v in vs:
		if filter == 1 and not v.is_train or filter == 2 and v.is_train:
			continue
		total_y += v.profit_year
		total_l += v.profit_last
		if v.age_days > 365 and v.profit_last < 0:
			losing += 1
		var st: String = v.status
		var col := UI.TEXT
		if v.warning != "":
			col = UI.WARN
			st = v.warning
		elif v.stopped:
			col = UI.DIM
		out.append([v.id, [v.name, v.type_name(), "[color=#%s]%s[/color]" % [UI.color_hex(col), st],
			UI.money_bb(v.profit_year), UI.money_bb(v.profit_last)], hud.open_vehicle.bind(v)])
	summary.text = "%d vehicles. Profit this year %s, last year %s.%s" % [out.size(), UI.money_bb(total_y), UI.money_bb(total_l),
		("  [color=#%s]%d lost money last year.[/color]" % [UI.color_hex(UI.WARN), losing]) if losing > 0 else ""]
	if out.is_empty():
		summary.text = "No vehicles yet. Build a depot, open it and buy a bus, truck or train."
	return out
