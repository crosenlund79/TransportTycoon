class_name FinanceWindow
extends GameWindow
## Cash, loan, net worth, the yearly account by category, a monthly chart,
## the most and least profitable vehicles, and the station storage setting.

var info: RichTextLabel
var table: RichTextLabel
var chart: Control
var veh: RichTextLabel
var cap_opt: OptionButton

func _init() -> void:
	super()
	set_title("Finances")
	custom_minimum_size = Vector2(560, 0)
	info = UI.rich()
	body.add_child(info)
	var row := UI.hbox(5)
	body.add_child(row)
	row.add_child(UI.button("Borrow %s" % C.money(C.LOAN_STEP), _borrow, "Interest %.1f%% a year, charged monthly. Maximum %s." % [C.LOAN_INTEREST * 100.0, C.money(C.MAX_LOAN)]))
	row.add_child(UI.button("Repay %s" % C.money(C.LOAN_STEP), _repay))
	row.add_child(UI.spacer())
	row.add_child(UI.label("Station storage", 14, UI.DIM))
	cap_opt = OptionButton.new()
	cap_opt.focus_mode = Control.FOCUS_NONE
	cap_opt.tooltip_text = "How much of each cargo a station holds before new cargo is lost"
	for v in C.STORAGE_PRESETS:
		cap_opt.add_item("%d per cargo" % v, v)
	cap_opt.item_selected.connect(func(i): hud.world.storage_cap = C.STORAGE_PRESETS[i])
	row.add_child(cap_opt)
	table = UI.rich()
	body.add_child(table)
	chart = Control.new()
	chart.custom_minimum_size = Vector2(540, 110)
	chart.draw.connect(_draw_chart)
	body.add_child(chart)
	veh = UI.rich()
	body.add_child(veh)
	refresh_interval = 0.5

func _borrow() -> void:
	if not hud.world.borrow():
		hud.notify("You cannot borrow more than %s." % C.money(C.MAX_LOAN), World.Note.WARN)

func _repay() -> void:
	if not hud.world.repay():
		hud.notify("Not enough cash to repay %s." % C.money(C.LOAN_STEP), World.Note.WARN)

func refresh() -> void:
	var w: World = hud.world
	var c := w.company
	cap_opt.select(maxi(0, C.STORAGE_PRESETS.find(w.storage_cap)))
	info.text = "Cash [b]%s[/b]    Loan %s of %s    Net worth [b]%s[/b]" % [UI.money_bb(c.money), C.money(c.loan), C.money(C.MAX_LOAN), UI.money_bb(w.net_worth())]
	var y := w.year()
	var dim := UI.color_hex(UI.DIM)
	var t := "[table=3][cell][color=#%s]Category[/color]   [/cell][cell][color=#%s]%d (so far)[/color]   [/cell][cell][color=#%s]%d[/color][/cell]" % [dim, dim, y, dim, y - 1]
	var tot := 0.0
	var tot_l := 0.0
	for i in C.FIN_NAMES.size():
		var a: float = c.year_fin[i]
		var b: float = c.last_year_fin[i]
		tot += a
		tot_l += b
		t += "[cell]%s   [/cell][cell]%s   [/cell][cell]%s[/cell]" % [C.FIN_NAMES[i], _m(a), _m(b)]
	t += "[cell][b]Total[/b]   [/cell][cell][b]%s[/b]   [/cell][cell][b]%s[/b][/cell][/table]" % [UI.money_bb(tot), UI.money_bb(tot_l)]
	table.text = t
	var rank: Array = w.vehicle_profit_rank()
	if rank.is_empty():
		veh.text = "[color=#%s]Vehicle profits appear here once you run vehicles.[/color]" % dim
	else:
		var s := "[b]Most profitable[/b]: "
		s += ", ".join(rank.slice(0, 3).map(func(v): return "%s %s" % [v.name, UI.money_bb(v.profit_year + v.profit_last)]))
		if rank.size() > 3:
			var worst: Array = rank.slice(-3)
			worst.reverse()
			s += "\n[b]Least profitable[/b]: " + ", ".join(worst.map(func(v): return "%s %s" % [v.name, UI.money_bb(v.profit_year + v.profit_last)]))
		veh.text = s
	chart.queue_redraw()

static func _m(v: float) -> String:
	if absf(v) < 0.5:
		return "[color=#%s]-[/color]" % UI.color_hex(UI.DIM)
	return UI.money_bb(v)

func _draw_chart() -> void:
	var w: World = hud.world
	var m: Array = w.company.monthly
	var sz := chart.size
	chart.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.09, 0.11))
	var font := chart.get_theme_default_font()
	chart.draw_string(font, Vector2(6, 14), "Monthly income (green) and expenses (red)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.DIM)
	if m.is_empty():
		chart.draw_string(font, Vector2(6, 40), "The first month closes on the 1st.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.DIM)
		return
	var mx := 1.0
	for e in m:
		mx = maxf(mx, maxf(e.income, e.expense))
	var bw := (sz.x - 12) / 24.0
	var base := sz.y - 16
	var hh := sz.y - 36
	for i in m.size():
		var e: Dictionary = m[i]
		var x := 6 + i * bw
		var hi: float = hh * e.income / mx
		var he: float = hh * e.expense / mx
		chart.draw_rect(Rect2(x, base - hi, bw * 0.42, hi), UI.GOOD)
		chart.draw_rect(Rect2(x + bw * 0.45, base - he, bw * 0.42, he), UI.BAD)
		if e.m == 1 or i == 0:
			chart.draw_string(font, Vector2(x, sz.y - 3), "%s %d" % [C.MONTH_NAMES[e.m - 1], e.y], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.DIM)
