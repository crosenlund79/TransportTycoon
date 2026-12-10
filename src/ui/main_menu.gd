class_name MainMenu
extends Control
## Title screen over a slowly orbiting view of a generated world:
## new game (with seed), continue, load, benchmark, settings, quit.

var app        # main.gd
var seed_edit: LineEdit
var bench_opt: OptionButton
var panel: PanelContainer
var status: Label
var cont_btn: Button
var load_btn: Button

func _init(a) -> void:
	app = a
	theme = UI.make_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.05, 0.25)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(Color(0.08, 0.1, 0.13, 0.9), 12))
	panel.custom_minimum_size = Vector2(420, 0)
	add_child(panel)
	var v := UI.vbox(10)
	panel.add_child(v)
	var title := UI.label("Transport Tycoon", 40, UI.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := UI.label("Prototype 001  ·  Rails, roads and cargo, 1950 onwards", 14, UI.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(UI.sep())
	var sr := UI.hbox(6)
	v.add_child(sr)
	sr.add_child(UI.label("Map seed", 15, UI.DIM))
	seed_edit = LineEdit.new()
	seed_edit.text = str(randi_range(1, 99999))
	seed_edit.custom_minimum_size = Vector2(130, 0)
	seed_edit.tooltip_text = "The same seed always creates the same map"
	sr.add_child(seed_edit)
	sr.add_child(UI.button("Random", func(): seed_edit.text = str(randi_range(1, 99999))))
	var ng := UI.button("New game", _new_game, "Start a new company in 1950 with $500,000")
	ng.custom_minimum_size = Vector2(0, 44)
	v.add_child(ng)
	cont_btn = UI.button("Continue", _continue, "Load the most recent save (manual or autosave)")
	cont_btn.custom_minimum_size = Vector2(0, 38)
	v.add_child(cont_btn)
	load_btn = UI.button("Load saved game", func(): app.load_game(false), "Load the manual save slot")
	v.add_child(load_btn)
	var br := UI.hbox(6)
	v.add_child(br)
	var bb := UI.button("Benchmark", _bench, "Run a 30 second performance test on a shared network")
	bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.add_child(bb)
	bench_opt = OptionButton.new()
	for n in [50, 100, 250, 500]:
		bench_opt.add_item("%d vehicles" % n, n)
	bench_opt.select(1)
	br.add_child(bench_opt)
	v.add_child(UI.button("Settings", _settings))
	v.add_child(UI.button("Quit", func(): app.quit_game()))
	status = UI.label("", 13, UI.DIM, true)
	status.custom_minimum_size = Vector2(400, 0)
	v.add_child(status)
	_update_slots()
	resized.connect(_layout)
	_layout.call_deferred()

func _layout() -> void:
	panel.reset_size()
	panel.position = Vector2(size.x * 0.08, (size.y - panel.size.y) * 0.5)

func _update_slots() -> void:
	var a := SaveGame.slot_info(true)
	var m := SaveGame.slot_info(false)
	cont_btn.disabled = a.is_empty() and m.is_empty()
	load_btn.disabled = m.is_empty()
	var lines: Array = []
	if not m.is_empty():
		lines.append("Saved game: %s, %s" % [m.date, C.money(m.money)])
	if not a.is_empty():
		lines.append("Autosave: %s, %s" % [a.date, C.money(a.money)])
	status.text = "\n".join(lines)

func _new_game() -> void:
	var s := seed_edit.text.strip_edges()
	var sv := int(s) if s.is_valid_int() else absi(hash(s)) % 1000000
	status.text = "Generating map..."
	await get_tree().process_frame
	await get_tree().process_frame
	app.new_game(sv)

func _continue() -> void:
	var a := SaveGame.slot_info(true)
	var m := SaveGame.slot_info(false)
	var use_auto := not a.is_empty() and (m.is_empty() or int(a.mtime) >= int(m.mtime))
	app.load_game(use_auto)

func _bench() -> void:
	status.text = "Building benchmark network..."
	await get_tree().process_frame
	await get_tree().process_frame
	app.start_benchmark(bench_opt.get_selected_id())

func _settings() -> void:
	panel.visible = false
	var sp := SettingsPanel.new(null)
	add_child(sp)
	sp.reset_size()
	sp.position = (size - sp.size) * 0.5
	sp.done.connect(func(): sp.queue_free(); panel.visible = true)
