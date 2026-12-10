class_name GuidePanel
extends PanelContainer
## Short, state-driven guidance toward the first profitable route (a bus
## line between two nearby towns), then suggestions for freight chains.
## Each step completes by itself when the world shows it is done.

var hud
var world: World
var title: Label
var text: RichTextLabel
var look_btn: Button
var step := -1
var done_income := false
var _t := 0.0
var _town_a: Town
var _town_b: Town

const STEPS := [
	["Your first route", "Passengers between two towns are the easiest start. [b]%s[/b] and [b]%s[/b] are close together. Press [b]Show me[/b] to look, then pick the [b]Bus stop[/b] tool (2) and place a stop on a straight road in each town."],
	["Second bus stop", "Place a bus stop in the other town as well. Each stop collects passengers from the houses inside its catchment."],
	["Road depot", "Build a [b]Road vehicle depot[/b] (4) next to a road. [R] turns the door; it must face a road."],
	["Buy a bus", "Click the depot to open it and buy a [b]Bus[/b]."],
	["Give it a route", "In the bus window, add both stops to the route with [b]Add stop[/b], then press [b]Start[/b]."],
	["Waiting for the first fare", "The bus collects passengers and is paid when it delivers them. Longer and faster trips pay more. Speed up time with the buttons at the top or the period (.) key."],
	["Next steps", "Well done. Try freight next: trucks or a train from a [b]Coal Mine[/b] to the [b]Power Station[/b]. Open an industry to see what it produces and accepts. Use signals on busy rail lines and check [b]Finances[/b] (F) for profit."],
]

func setup(h) -> void:
	hud = h
	world = h.world
	add_theme_stylebox_override("panel", UI.panel_style(Color(0.1, 0.13, 0.17, 0.94), 8))
	custom_minimum_size = Vector2(330, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UI.vbox(5)
	add_child(v)
	var top := UI.hbox(4)
	v.add_child(top)
	title = UI.label("", 15, UI.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(UI.button("×", func(): visible = false, "Hide (open again with the ? button)"))
	text = UI.rich()
	text.custom_minimum_size = Vector2(320, 0)
	v.add_child(text)
	look_btn = UI.button("Show me", _look)
	v.add_child(look_btn)
	_pick_towns()
	position = Vector2(12, 60)
	if world.benchmark or not world.vehicle_order.is_empty():
		visible = false
	_update()

func toggle() -> void:
	visible = not visible
	if visible:
		_update()

func _pick_towns() -> void:
	var best := 1e9
	for i in world.towns.size():
		for j in range(i + 1, world.towns.size()):
			var a: Town = world.towns[i]
			var b: Town = world.towns[j]
			var d := Vector2(a.cx - b.cx, a.cy - b.cy).length()
			if d < best:
				best = d
				_town_a = a
				_town_b = b

func _look() -> void:
	if step <= 1 and _town_a:
		var tw := _town_a if _bus_stops_in(_town_a) == 0 else _town_b
		hud.game.rig.look_at_tile(tw.cx + 0.5, tw.cy + 0.5, 30.0)
	elif step == 2 or step == 3:
		for d in world.depots.values():
			if d.kind == "road":
				hud.game.rig.look_at_tile(d.x + 0.5, d.y + 0.5, 20.0)
				hud.open_depot(d.id)
				return
		if _town_a:
			hud.game.rig.look_at_tile(_town_a.cx + 0.5, _town_a.cy + 0.5, 30.0)
	elif step == 4 or step == 5:
		for v in world.vehicle_order:
			if not v.is_train:
				hud.open_vehicle(v)
				return

func _bus_stops_in(t: Town) -> int:
	var n := 0
	for st in world.stations.values():
		if st.town_id == t.id and st.has_kind(world.map, C.STile.BUS):
			n += 1
	return n

func _compute_step() -> int:
	if done_income:
		return 6
	var stops := 0
	for st in world.stations.values():
		if st.has_kind(world.map, C.STile.BUS):
			stops += 1
	var depot := false
	for d in world.depots.values():
		if d.kind == "road":
			depot = true
	var bus = null
	var routed := false
	for v in world.vehicle_order:
		if not v.is_train:
			bus = v
			var n := 0
			for o in v.orders:
				if o.kind == "station":
					n += 1
			if n >= 2 and not v.stopped:
				routed = true
	if routed:
		return 5
	if bus != null:
		return 4
	if stops >= 2 and depot:
		return 3
	if stops >= 2:
		return 2
	if stops == 1:
		return 1
	return 0

func _process(dt: float) -> void:
	if not visible:
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		_update()

func _update() -> void:
	var s := _compute_step()
	if s == step:
		return
	step = s
	title.text = "Getting started (%d/%d): %s" % [mini(step + 1, STEPS.size()), STEPS.size(), STEPS[step][0]]
	var body: String = STEPS[step][1]
	if step == 0:
		body = body % [_town_a.name if _town_a else "Two towns", _town_b.name if _town_b else "another town"]
	text.text = body
	look_btn.visible = step <= 5
	reset_size()

func on_tool(_t: String) -> void:
	pass

func on_built(_kind: String, _r: Dictionary) -> void:
	_t = 0.0

func on_income(_v, _amount: float) -> void:
	if not done_income:
		done_income = true
		_t = 0.0
		if visible:
			hud.notify("First income earned. Keep the bus running and expand your network.", World.Note.GOOD)

func poke() -> void:
	_t = 0.0
