class_name SettingsPanel
extends PanelContainer
## Resolution, fullscreen, volumes, graphics quality and edge scrolling.

signal done()

var game: Game      # may be null in the main menu

func _init(g: Game) -> void:
	game = g
	theme = UI.make_theme()
	add_theme_stylebox_override("panel", UI.panel_style(UI.BG, 10))
	custom_minimum_size = Vector2(460, 0)
	var v := UI.vbox(10)
	add_child(v)
	v.add_child(UI.label("Settings", 22, UI.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	# Resolution
	grid.add_child(UI.label("Resolution", 15, UI.DIM))
	var res := OptionButton.new()
	for r in Settings.RESOLUTIONS:
		res.add_item("%d x %d" % [r.x, r.y])
	res.select(maxi(0, Settings.RESOLUTIONS.find(Settings.resolution)))
	res.item_selected.connect(func(i): Settings.resolution = Settings.RESOLUTIONS[i]; Settings.apply_window())
	grid.add_child(res)
	grid.add_child(UI.label("Fullscreen", 15, UI.DIM))
	var fs := CheckBox.new()
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(on): Settings.fullscreen = on; Settings.apply_window())
	grid.add_child(fs)
	grid.add_child(UI.label("Graphics quality", 15, UI.DIM))
	var q := OptionButton.new()
	for n in Settings.QUALITY_NAMES:
		q.add_item(n)
	q.select(Settings.quality)
	q.tooltip_text = "Low: fewer shadows, no ambient occlusion, lower render scale, shorter vehicle draw distance.\nHigh: sharper shadows, ambient occlusion and 4x anti-aliasing."
	q.item_selected.connect(func(i):
		Settings.quality = i
		if game: Settings.apply_quality(game))
	grid.add_child(q)
	grid.add_child(UI.label("Master volume", 15, UI.DIM))
	grid.add_child(_slider(Settings.master_volume, func(x): Settings.master_volume = x; Settings.apply_audio()))
	grid.add_child(UI.label("Effects volume", 15, UI.DIM))
	grid.add_child(_slider(Settings.effects_volume, func(x): Settings.effects_volume = x; Settings.apply_audio()))
	grid.add_child(UI.label("Scroll at screen edges", 15, UI.DIM))
	var es := CheckBox.new()
	es.button_pressed = Settings.edge_scroll
	es.toggled.connect(func(on):
		Settings.edge_scroll = on
		if game: game.rig.edge_scroll = on)
	grid.add_child(es)
	var row := UI.hbox(8)
	v.add_child(row)
	row.add_child(UI.spacer())
	row.add_child(UI.button("Done", func(): Settings.save_settings(); done.emit()))

func _slider(val: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = val
	s.custom_minimum_size = Vector2(220, 24)
	s.value_changed.connect(cb)
	return s
