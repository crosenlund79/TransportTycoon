class_name HUD
extends Control
## In-game interface: top bar (money, date, speed), construction toolbar,
## minimap, notifications, cursor hints, floating income texts, windows.

signal menu_requested()

const TOOLBAR := [
	["inspect", "Inspect (Esc)  Click vehicles, stations, industries, towns and depots for details", KEY_NONE],
	["|", "", KEY_NONE],
	["road", "Build road (1)  Drag between two points", KEY_1],
	["bus", "Bus stop (2)  Place on a straight road or empty land. Joins nearby stations", KEY_2],
	["truck", "Truck stop (3)  For freight trucks", KEY_3],
	["road_depot", "Road vehicle depot (4)  Buy and service buses and trucks", KEY_4],
	["bridge_road", "Road bridge (5)  Drag across water, rail or valleys", KEY_5],
	["|", "", KEY_NONE],
	["rail", "Build railway (6)  Drag to lay track; curves and junctions follow automatically", KEY_6],
	["station", "Railway station (7)  [R] rotates; set length and platforms below", KEY_7],
	["rail_depot", "Train depot (8)  Buy trains and build their consists", KEY_8],
	["signal", "Signals (9)  Click a track tile edge: one-way, reversed, two-way, removed", KEY_9],
	["bridge_rail", "Rail bridge (0)  Drag across water, roads or valleys", KEY_0],
	["|", "", KEY_NONE],
	["demolish", "Demolish (Del)  Drag over an area. Shows the cost before you commit", KEY_DELETE],
]

var game: Game
var world: World
var tools: ToolController
var audio
var money_label: Label
var loan_label: Label
var date_label: Label
var clock_label: Label
var speed_buttons: Array = []
var tool_buttons := {}
var tool_opts: PanelContainer
var tool_opts_label: Label
var cursor_label: Label
var toast_box: VBoxContainer
var minimap: Minimap
var windows_layer: Control
var windows := {}
var f3: Label
var f3_on := false
var news: Array = []
var guide: GuidePanel
var _cascade := 0
var _fps_acc := 0.0
var _fps_frames := 0
var _fps := 0.0
var _frame_ms := 0.0

func setup(g: Game, audio_mgr) -> void:
	game = g
	world = g.world
	audio = audio_mgr
	theme = UI.make_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools = ToolController.new()
	add_child(tools)
	tools.setup(self, g)
	tools.tool_changed.connect(_on_tool_changed)
	windows_layer = Control.new()
	windows_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	windows_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_bar()
	_build_toolbar()
	add_child(windows_layer)
	minimap = Minimap.new()
	add_child(minimap)
	minimap.setup(self, g)
	toast_box = UI.vbox(4)
	toast_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toast_box.position = Vector2(12, -260)
	toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_box.custom_minimum_size = Vector2(420, 0)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)
	cursor_label = UI.label("", 14)
	cursor_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	cursor_label.add_theme_constant_override("outline_size", 5)
	cursor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cursor_label)
	f3 = UI.label("", 14, Color(0.8, 1.0, 0.8))
	f3.position = Vector2(12, 58)
	f3.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	f3.add_theme_constant_override("outline_size", 5)
	f3.visible = false
	add_child(f3)
	guide = GuidePanel.new()
	add_child(guide)
	guide.setup(self)
	world.notified.connect(func(t, k, p): notify(t, k, p))
	world.vehicle_income.connect(_on_income)
	world.town_grew.connect(func(_t, tile): if game.vview: game.vview.construction_dust(tile))
	g.speed_changed.connect(_on_speed)
	_on_speed(g.speed_idx)
	get_viewport().size_changed.connect(_layout)
	_layout()

# =============================================================================
# Layout
# =============================================================================

func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	top_bar = bar
	bar.name = "TopBar"
	bar.add_theme_stylebox_override("panel", _bar_style())
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	var h := UI.hbox(10)
	bar.add_child(h)
	var mark := Emblem.new()
	mark.custom_minimum_size = Vector2(62, 30)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(mark)
	var cname := UI.heading(world.company.name, 14, UI.ACCENT)
	cname.tooltip_text = "Your company"
	cname.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(cname)
	var mp := UI.pill()
	h.add_child(mp)
	var mh := UI.hbox(10)
	mp.add_child(mh)
	money_label = UI.label("", 18, UI.GOOD)
	money_label.add_theme_font_override("font", UI.bold_font())
	money_label.tooltip_text = "Cash available. Click to open finances."
	money_label.mouse_filter = Control.MOUSE_FILTER_STOP
	money_label.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: open_finances())
	mh.add_child(money_label)
	loan_label = UI.label("", 13, UI.DIM)
	mh.add_child(loan_label)
	h.add_child(UI.spacer())
	var dp := UI.pill()
	h.add_child(dp)
	var dh := UI.hbox(10)
	dp.add_child(dh)
	date_label = UI.label("", 17)
	date_label.add_theme_font_override("font", UI.bold_font())
	date_label.custom_minimum_size = Vector2(120, 0)
	date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	date_label.tooltip_text = "Game date. One day lasts 2 seconds at 1x speed."
	date_label.mouse_filter = Control.MOUSE_FILTER_PASS
	dh.add_child(date_label)
	clock_label = UI.label("", 13, UI.ACCENT.darkened(0.1))
	clock_label.tooltip_text = "Time of day (cosmetic)"
	clock_label.mouse_filter = Control.MOUSE_FILTER_PASS
	dh.add_child(clock_label)
	var names := ["II", "1x", "2x", "4x", "8x"]
	var tips := ["Pause (Space). Building and inspection still work.", "Normal speed: 1 day = 2 s", "Double speed", "4x speed", "8x speed: 1 day = 0.25 s"]
	for i in 5:
		var b := UI.button(names[i], set_speed.bind(i), tips[i])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(40, 0)
		speed_buttons.append(b)
		h.add_child(b)
	h.add_child(UI.spacer())
	for spec in [["vehicles", "Vehicles (V)", open_vehicle_list], ["stations", "Stations", open_station_list],
			["finance", "Finances (F)", open_finances], ["news", "Messages", open_news],
			["guide", "Getting started", func(): guide.toggle()], ["menu", "Menu (Esc)", func(): menu_requested.emit()]]:
		var b2 := Button.new()
		b2.tooltip_text = spec[1]
		b2.focus_mode = Control.FOCUS_NONE
		b2.custom_minimum_size = Vector2(40, 34)
		var ic := ToolIcon.new(spec[0])
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		b2.add_child(ic)
		b2.pressed.connect(spec[2])
		h.add_child(b2)

func _bar_style() -> StyleBoxFlat:
	var s := UI.panel_style(Color(0.06, 0.075, 0.10, 0.92), 0)
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	s.content_margin_left = 8
	s.border_width_top = 0
	s.border_width_left = 0
	s.border_width_right = 0
	s.border_width_bottom = 2
	s.border_color = UI.BRASS.darkened(0.35)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 2)
	return s

var toolbar: PanelContainer
var top_bar: PanelContainer

func _build_toolbar() -> void:
	toolbar = PanelContainer.new()
	toolbar.add_theme_stylebox_override("panel", UI.window_style(Color(0.06, 0.075, 0.10, 0.93), 10))
	toolbar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(toolbar)
	var h := UI.hbox(4)
	toolbar.add_child(h)
	for spec in TOOLBAR:
		if spec[0] == "|":
			var sp := VSeparator.new()
			h.add_child(sp)
			continue
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(46, 42)
		b.tooltip_text = spec[1]
		var ic := ToolIcon.new(spec[0])
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 7; ic.offset_top = 5; ic.offset_right = -7; ic.offset_bottom = -5
		b.add_child(ic)
		b.pressed.connect(func(): select_tool(spec[0]))
		h.add_child(b)
		tool_buttons[spec[0]] = b
	tool_opts = PanelContainer.new()
	tool_opts.add_theme_stylebox_override("panel", UI.window_style(Color(0.06, 0.075, 0.10, 0.93), 8))
	tool_opts.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(tool_opts)
	var oh := UI.hbox(6)
	tool_opts.add_child(oh)
	tool_opts_label = UI.label("", 14)
	oh.add_child(tool_opts_label)
	oh.add_child(UI.button("Length -", func(): _station_opt(-1, 0), "Shorter platforms"))
	oh.add_child(UI.button("Length +", func(): _station_opt(1, 0), "Longer platforms"))
	oh.add_child(UI.button("Platforms -", func(): _station_opt(0, -1), "Fewer tracks"))
	oh.add_child(UI.button("Platforms +", func(): _station_opt(0, 1), "More tracks"))
	oh.add_child(UI.button("Rotate (R)", func(): tools.rot = (tools.rot + 1) % 2; tools.plan_key = ""; _update_tool_opts(), "Turn the station"))
	tool_opts.visible = false
	select_tool("inspect")

func _station_opt(dl: int, dp: int) -> void:
	tools.station_len = clampi(tools.station_len + dl, 2, 8)
	tools.station_platforms = clampi(tools.station_platforms + dp, 1, 4)
	tools.plan_key = ""
	_update_tool_opts()

func _update_tool_opts() -> void:
	tool_opts.visible = tools.tool == "station"
	tool_opts_label.text = "Platform length %d, %d track%s, %s " % [tools.station_len, tools.station_platforms,
		"s" if tools.station_platforms > 1 else "", "north-south" if tools.rot == 0 else "east-west"]
	_layout()

func _layout() -> void:
	var vs := get_viewport_rect().size
	top_bar.position = Vector2.ZERO
	top_bar.size = Vector2(vs.x, top_bar.get_combined_minimum_size().y)
	toolbar.reset_size()
	toolbar.position = Vector2((vs.x - toolbar.size.x) * 0.5, vs.y - toolbar.size.y - 10)
	tool_opts.reset_size()
	tool_opts.position = Vector2((vs.x - tool_opts.size.x) * 0.5, toolbar.position.y - tool_opts.size.y - 8)
	if minimap:
		minimap.position = Vector2(vs.x - minimap.size.x - 12, vs.y - minimap.size.y - 12)
	if toast_box:
		toast_box.position = Vector2(12, vs.y - 20 - toast_box.size.y)

func select_tool(t: String) -> void:
	tools.set_tool(t)

func _on_tool_changed(t: String) -> void:
	for k in tool_buttons:
		tool_buttons[k].button_pressed = k == t
	_update_tool_opts()
	if guide:
		guide.on_tool(t)

func set_speed(i: int) -> void:
	game.set_speed(i)
	play_ui("click")

func _on_speed(i: int) -> void:
	for k in speed_buttons.size():
		speed_buttons[k].button_pressed = k == i

# =============================================================================
# Per frame
# =============================================================================

func _process(dt: float) -> void:
	var c := world.company
	money_label.text = C.money(c.money)
	money_label.add_theme_color_override("font_color", UI.GOOD if c.money >= 0 else UI.BAD)
	loan_label.text = "Loan %s" % C.money(c.loan) if c.loan > 0 else ""
	date_label.text = world.date_string()
	clock_label.text = game.daynight.clock_string()
	var mp := get_viewport().get_mouse_position()
	cursor_label.position = mp + Vector2(18, 16)
	cursor_label.visible = cursor_label.text != "" and not _mouse_over_ui()
	_fps_acc += dt
	_fps_frames += 1
	if _fps_acc >= 0.5:
		_fps = _fps_frames / _fps_acc
		_frame_ms = 1000.0 * _fps_acc / _fps_frames
		_fps_acc = 0.0
		_fps_frames = 0
	if f3_on:
		var trains := 0
		var active := 0
		for v in world.vehicle_order:
			if v.is_train:
				trains += 1
			if not v.in_depot:
				active += 1
		f3.text = "FPS %.0f   frame %.1f ms\nSimulation %.2f ms per frame   speed %dx\nVehicles %d (%d trains, %d road), %d active, %d drawn\nSim date %s, day %d  (%.2f days per real second)" % [
			_fps, _frame_ms, world.sim_usec / 1000.0, C.SPEEDS[game.speed_idx], world.vehicle_order.size(), trains,
			world.vehicle_order.size() - trains, active, game.vview.drawn, world.date_string(), world.day,
			C.SPEEDS[game.speed_idx] / C.SECONDS_PER_DAY]

func _mouse_over_ui() -> bool:
	var h := get_viewport().gui_get_hovered_control()
	return h != null and h != self

func set_cursor_info(text: String, col: Color) -> void:
	if cursor_label == null:
		return
	cursor_label.text = text
	cursor_label.add_theme_color_override("font_color", col)

# =============================================================================
# Input
# =============================================================================

func _unhandled_input(ev: InputEvent) -> void:
	if tools.handle_input(ev):
		get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k := ev as InputEventKey
		match k.keycode:
			KEY_SPACE:
				set_speed(0 if game.speed_idx != 0 else maxi(1, _last_speed))
				if game.speed_idx != 0:
					_last_speed = game.speed_idx
			KEY_PERIOD:
				set_speed(mini(4, game.speed_idx + 1))
			KEY_COMMA:
				set_speed(maxi(0, game.speed_idx - 1))
			KEY_F3:
				f3_on = not f3_on
				f3.visible = f3_on
			KEY_V:
				open_vehicle_list()
			KEY_F:
				if not k.ctrl_pressed:
					open_finances()
			KEY_ESCAPE:
				if _close_top_window():
					pass
				else:
					menu_requested.emit()
			_:
				for spec in TOOLBAR:
					if spec[2] != KEY_NONE and spec[2] == k.keycode:
						select_tool(spec[0] if tools.tool != spec[0] else "inspect")
						break
		get_viewport().set_input_as_handled()

var _last_speed := 1

func _close_top_window() -> bool:
	var n := windows_layer.get_child_count()
	if n == 0:
		return false
	var w = windows_layer.get_child(n - 1)
	if w is GameWindow:
		w.close_window()
		return true
	return false

# =============================================================================
# Notifications
# =============================================================================

func notify(text: String, kind: int = World.Note.INFO, pos: Vector2i = Vector2i(-1, -1)) -> void:
	news.push_front({"text": text, "kind": kind, "date": world.date_string(), "pos": pos})
	if news.size() > 60:
		news.pop_back()
	var col: Color = [UI.TEXT, UI.GOOD, UI.WARN, UI.BAD][kind]
	var p := PanelContainer.new()
	var ts := UI.panel_style(Color(0.06, 0.075, 0.10, 0.93), 5)
	ts.set_border_width_all(0)
	ts.border_width_left = 4
	ts.border_color = col if kind != World.Note.INFO else UI.BRASS
	ts.content_margin_left = 12
	p.add_theme_stylebox_override("panel", ts)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var l := UI.label(text, 14, col, true)
	l.custom_minimum_size = Vector2(400, 0)
	p.add_child(l)
	if pos.x >= 0:
		p.tooltip_text = "Click to look"
		p.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: game.rig.look_at_tile(pos.x + 0.5, pos.y + 0.5))
	toast_box.add_child(p)
	while toast_box.get_child_count() > 5:
		toast_box.get_child(0).queue_free()
		toast_box.remove_child(toast_box.get_child(0))
	p.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval(7.0)
	tw.tween_property(p, "modulate:a", 0.0, 1.0)
	tw.tween_callback(p.queue_free)
	if kind == World.Note.BAD:
		play_ui("error")
	elif kind == World.Note.GOOD:
		play_ui("good")
	else:
		play_ui("note")
	_layout.call_deferred()

func _on_income(v, amount: float) -> void:
	var p: Vector3 = v.world_position()
	float_text(p + Vector3(0, 0.5, 0), "+" + C.money(amount), UI.GOOD)
	if audio:
		audio.play_at("cash", p)
	if guide:
		guide.on_income(v, amount)

func float_text(pos: Vector3, text: String, col: Color) -> void:
	var cam := game.rig.cam
	if cam.global_position.distance_to(pos) > 90.0:
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.font_size = 30
	l.outline_size = 8
	l.modulate = col
	l.position = pos
	game.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position", pos + Vector3(0, 0.9, 0), 2.2)
	tw.tween_property(l, "modulate:a", 0.0, 2.2).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)

# =============================================================================
# Audio hooks
# =============================================================================

func play_ui(kind: String) -> void:
	if audio:
		audio.play_ui(kind)

func play_build(pos: Vector3, demolish: bool) -> void:
	if audio:
		audio.play_at("demolish" if demolish else "build", pos)

func on_built(t: String, r: Dictionary) -> void:
	if guide:
		guide.on_built(t, r)

# =============================================================================
# Windows
# =============================================================================

func open_window(key: String, win: GameWindow, at := Vector2(-1, -1)) -> GameWindow:
	if windows.has(key) and is_instance_valid(windows[key]):
		win.free()
		var w0: GameWindow = windows[key]
		windows_layer.move_child(w0, -1)
		return w0
	win.hud = self
	win.key = key
	windows[key] = win
	windows_layer.add_child(win)
	win.closed.connect(func(wn): windows.erase(wn.key))
	win.refresh()
	var vs := get_viewport_rect().size
	win.reset_size()
	if at.x < 0:
		_cascade = (_cascade + 1) % 6
		at = Vector2(vs.x * 0.5 - win.size.x - 40 + _cascade * 26, 80 + _cascade * 26)
		if win.size.x < 380:
			at.x = 60 + _cascade * 26
	win.position = at.clamp(Vector2(0, 50), vs - Vector2(120, 80))
	play_ui("open")
	return win

func open_vehicle(v) -> void:
	game.vview.selected = v
	open_window("veh%d" % v.id, VehicleWindow.new(v))

func open_vehicle_list() -> void:
	open_window("vlist", VehicleListWindow.new())

func open_station_list() -> void:
	open_window("slist", StationListWindow.new())

func open_finances() -> void:
	open_window("fin", FinanceWindow.new())

func open_news() -> void:
	open_window("news", NewsWindow.new())

func open_depot(id: int) -> void:
	open_window("dep%d" % id, DepotWindow.new(id))

func open_station(st: Station) -> void:
	open_window("st%d" % st.id, StationWindow.new(st))

func open_industry(ind: Industry) -> void:
	open_window("ind%d" % ind.id, IndustryWindow.new(ind))

func open_town(t: Town) -> void:
	open_window("town%d" % t.id, TownWindow.new(t))

func inspect_tile(t: Vector2i) -> void:
	var i := world.map.idx(t.x, t.y)
	match world.map.occ_kind(i):
		C.Occ.STATION:
			open_station(world.stations[world.map.occ_id(i)])
		C.Occ.INDUSTRY:
			open_industry(world.industries[world.map.occ_id(i)])
		C.Occ.HOUSE:
			var tw := world.town_at_tile(t.x, t.y)
			if tw:
				open_town(tw)
		C.Occ.DEPOT:
			open_depot(world.map.occ_id(i))
		_:
			var nt := world.nearest_town(t.x, t.y)
			if nt and Vector2(nt.cx - t.x, nt.cy - t.y).length() <= nt.radius:
				open_town(nt)
			else:
				game.vview.selected = null
