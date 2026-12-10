class_name IndustryWindow
extends GameWindow
## Industry: status, production, stocks, acceptance and history.

var ind: Industry
var info: RichTextLabel
var chart: Control

func _init(i: Industry) -> void:
	super()
	ind = i
	custom_minimum_size = Vector2(400, 0)
	set_title(ind.name)
	info = UI.rich()
	body.add_child(info)
	chart = Control.new()
	chart.custom_minimum_size = Vector2(380, 70)
	chart.draw.connect(_draw_chart)
	body.add_child(chart)
	body.add_child(UI.button("Locate", func(): hud.game.rig.look_at_tile(ind.center().x, ind.center().y)))

func refresh() -> void:
	var w: World = hud.world
	var t := "[color=#%s]%s[/color]\n" % [UI.color_hex(UI.GOOD if ind.working else UI.WARN), ind.status]
	for c in ind.produces():
		var prod := ind.last_prod[c]
		var tr := ind.last_trans[c]
		var pct := int(round(100.0 * tr / prod)) if prod > 0 else 0
		t += "Produced last month: [color=#%s]%s[/color] (%d%% transported)\n" % [UI.cargo_hex(c), C.cargo_amount(c, prod), pct]
		if ind.is_primary():
			t += "Production rate: about %s per month\n" % C.cargo_amount(c, int(ind.rate[c]))
		t += "Awaiting collection: %s %s\n" % [C.cargo_amount(c, int(ind.out_stock[c])), StationWindow._bar(ind.out_stock[c] / maxf(1.0, w.cargo._out_cap(ind, c)))]
	var acc: Array = ind.accepts_list()
	if not acc.is_empty():
		t += "[b]Accepts[/b]\n"
		for c in acc:
			t += "  [color=#%s]%s[/color]: in stock %s %s, received last month %d\n" % [UI.cargo_hex(c), C.cargo_name(c),
				C.cargo_amount(c, int(ind.in_stock[c])), StationWindow._bar(ind.in_stock[c] / CargoSystem.IND_IN_CAP), ind.last_recv[c]]
		if ind.type != C.Ind.POWER:
			t += "[color=#%s]Processes up to %d units a month; output depends on deliveries.[/color]\n" % [UI.color_hex(UI.DIM), C.PROCESS_CAPACITY]
	var near: Array = w.cargo.stations_near_industry(ind)
	t += "[b]Stations in range[/b]: %s" % (", ".join(near.map(func(s): return s.name)) if not near.is_empty() else "none. Build one within 3-4 tiles.")
	info.text = t
	chart.queue_redraw()

func _draw_chart() -> void:
	var h: Array = ind.history
	var sz := chart.size
	chart.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.09, 0.11))
	chart.draw_string(chart.get_theme_default_font(), Vector2(6, 14), "Last 12 months: produced / transported", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.DIM)
	if h.is_empty():
		return
	var mx := 1.0
	for e in h:
		mx = maxf(mx, e.p)
	var n := h.size()
	var bw := (sz.x - 12) / 12.0
	for i in n:
		var e: Dictionary = h[i]
		var x := 6 + i * bw
		var hp: float = (sz.y - 22) * e.p / mx
		var ht: float = (sz.y - 22) * e.t / mx
		chart.draw_rect(Rect2(x, sz.y - 4 - hp, bw * 0.42, hp), Color(0.55, 0.6, 0.7))
		chart.draw_rect(Rect2(x + bw * 0.45, sz.y - 4 - ht, bw * 0.42, ht), UI.ACCENT)
