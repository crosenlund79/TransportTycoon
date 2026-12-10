class_name TownWindow
extends GameWindow
## Town: population, passengers, goods, growth and transport activity.

var town: Town
var info: RichTextLabel
var chart: Control

func _init(t: Town) -> void:
	super()
	town = t
	custom_minimum_size = Vector2(380, 0)
	set_title(town.name)
	info = UI.rich()
	body.add_child(info)
	chart = Control.new()
	chart.custom_minimum_size = Vector2(360, 60)
	chart.draw.connect(_draw_chart)
	body.add_child(chart)
	body.add_child(UI.button("Locate", func(): hud.game.rig.look_at_tile(town.cx + 0.5, town.cy + 0.5)))

func refresh() -> void:
	var w: World = hud.world
	var t := "Population: [b]%s[/b] in %d buildings\n" % [C.fmt_int(town.population), town.houses.size()]
	t += "Passengers last month: %d transported of %d waiting at stations\n" % [town.last_pass_trans, town.last_pass_gen]
	t += "Potential passengers: about %d per month if every house is served\n" % w.cargo.potential_passengers(town)
	t += "Goods delivered last month: %d\n" % town.last_goods
	var stn: Array = w.stations.values().filter(func(s): return s.town_id == town.id)
	t += "Stations: %s\n" % (", ".join(stn.map(func(s): return s.name)) if not stn.is_empty() else "none")
	var g := clampf(town.growth / CargoSystem.GROWTH_COST, 0.0, 1.0)
	t += "Growth: %s %s\n" % [StationWindow._bar(g), "%d buildings added so far" % town.houses_built]
	t += "[color=#%s]Towns grow faster when passengers travel and goods arrive.[/color]" % UI.color_hex(UI.DIM)
	info.text = t
	chart.queue_redraw()

func _draw_chart() -> void:
	var h: Array = town.history
	var sz := chart.size
	chart.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.09, 0.11))
	chart.draw_string(chart.get_theme_default_font(), Vector2(6, 14), "Population by month", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.DIM)
	if h.size() < 2:
		return
	var mn := 1e9
	var mx := -1e9
	for p in h:
		mn = minf(mn, p)
		mx = maxf(mx, p)
	if mx - mn < 10:
		mx = mn + 10
	var pts := PackedVector2Array()
	for i in h.size():
		pts.append(Vector2(6 + (sz.x - 12) * i / (h.size() - 1), sz.y - 6 - (sz.y - 24) * (h[i] - mn) / (mx - mn)))
	chart.draw_polyline(pts, UI.ACCENT, 2.0, true)
