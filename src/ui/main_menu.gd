class_name MainMenu
extends Control
## Title screen over a slowly orbiting, late-afternoon view of a generated
## world: emblem and title, new game (with seed), continue, load, benchmark,
## settings, quit.

var app        # main.gd
var seed_edit: LineEdit
var bench_opt: OptionButton
var panel: Control
var status: Label
var cont_btn: Button
var load_btn: Button

func _init(a) -> void:
	app = a
	theme = UI.make_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Cinematic grade: a dark band behind the menu column and a soft vignette.
	add_child(_gradient_rect(false))
	add_child(_gradient_rect(true))
	panel = MarginContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	add_child(panel)
	var v := UI.vbox(10)
	panel.add_child(v)
	var em := Emblem.new()
	em.custom_minimum_size = Vector2(170, 74)
	em.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(em)
	var t1 := UI.label("TRANSPORT", 52, UI.TEXT)
	var big := FontVariation.new()
	big.base_font = ThemeDB.fallback_font
	big.variation_embolden = 0.9
	big.spacing_glyph = 7
	t1.add_theme_font_override("font", big)
	t1.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	t1.add_theme_constant_override("shadow_offset_y", 3)
	v.add_child(t1)
	var t2 := UI.label("TYCOON", 52, UI.ACCENT)
	t2.add_theme_font_override("font", big)
	t2.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	t2.add_theme_constant_override("shadow_offset_y", 3)
	v.add_child(t2)
	var rule := ColorRect.new()
	rule.color = UI.BRASS
	rule.custom_minimum_size = Vector2(140, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(rule)
	var sub := UI.label("Rails, roads and cargo  ·  1950 onwards", 16, UI.DIM)
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	sub.add_theme_constant_override("shadow_offset_y", 1)
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	v.add_child(gap)
	var sr := UI.hbox(8)
	v.add_child(sr)
	sr.add_child(UI.heading("Map seed", 12, UI.DIM))
	seed_edit = LineEdit.new()
	seed_edit.text = str(randi_range(1, 99999))
	seed_edit.custom_minimum_size = Vector2(130, 0)
	seed_edit.tooltip_text = "The same seed always creates the same map"
	sr.add_child(seed_edit)
	sr.add_child(UI.button("Random", func(): seed_edit.text = str(randi_range(1, 99999))))
	var ng := _menu_button("New game", _new_game, "Start a new company in 1950 with $500,000", true)
	v.add_child(ng)
	cont_btn = _menu_button("Continue", _continue, "Load the most recent save (manual or autosave)")
	v.add_child(cont_btn)
	load_btn = _menu_button("Load saved game", func(): app.load_game(false), "Load the manual save slot")
	v.add_child(load_btn)
	var br := UI.hbox(6)
	v.add_child(br)
	var bb := _menu_button("Benchmark", _bench, "Run a 30 second performance test on a shared network")
	bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.add_child(bb)
	bench_opt = OptionButton.new()
	for n in [50, 100, 250, 500]:
		bench_opt.add_item("%d vehicles" % n, n)
	bench_opt.select(1)
	br.add_child(bench_opt)
	v.add_child(_menu_button("Settings", _settings))
	v.add_child(_menu_button("Quit", func(): app.quit_game()))
	status = UI.label("", 13, UI.DIM, true)
	status.custom_minimum_size = Vector2(420, 0)
	status.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	v.add_child(status)
	var foot := UI.label("Visual Pass 01", 12, Color(UI.TEXT, 0.55))
	foot.add_theme_font_override("font", UI.heading_font())
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	foot.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	foot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(foot)
	_update_slots()
	resized.connect(_layout)
	_layout.call_deferred()

## Wide left-aligned menu entry with a brass edge that lights up on hover.
func _menu_button(text: String, cb: Callable, tip := "", primary := false) -> Button:
	var b := UI.button(text, cb, tip)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 46 if primary else 40)
	b.add_theme_font_size_override("font_size", 18 if primary else 16)
	b.add_theme_font_override("font", UI.heading_font())
	var base := StyleBoxFlat.new()
	base.bg_color = Color(0.40, 0.29, 0.12, 0.92) if primary else Color(0.06, 0.08, 0.11, 0.78)
	base.border_width_left = 4
	base.border_color = UI.ACCENT if primary else Color(0.26, 0.31, 0.38)
	base.set_corner_radius_all(3)
	base.content_margin_left = 18
	base.content_margin_right = 14
	base.anti_aliasing = true
	var hov := base.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.48, 0.35, 0.14, 0.95) if primary else Color(0.13, 0.16, 0.21, 0.9)
	hov.border_color = UI.ACCENT.lightened(0.2)
	var prs := base.duplicate() as StyleBoxFlat
	prs.bg_color = Color(0.55, 0.40, 0.16, 0.95)
	prs.border_color = UI.ACCENT.lightened(0.3)
	var dis := base.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.05, 0.06, 0.08, 0.55)
	dis.border_color = Color(0.18, 0.2, 0.24)
	b.add_theme_stylebox_override("normal", base)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", prs)
	b.add_theme_stylebox_override("hover_pressed", prs)
	b.add_theme_stylebox_override("disabled", dis)
	b.add_theme_color_override("font_color", UI.TEXT)
	return b

func _gradient_rect(vignette: bool) -> TextureRect:
	var g := Gradient.new()
	var gt := GradientTexture2D.new()
	gt.width = 256
	gt.height = 256
	if vignette:
		g.set_color(0, Color(0, 0, 0, 0.0))
		g.set_offset(0, 0.55)
		g.set_color(1, Color(0.01, 0.015, 0.03, 0.55))
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.15, 1.15)
	else:
		g.set_color(0, Color(0.02, 0.03, 0.05, 0.86))
		g.add_point(0.32, Color(0.02, 0.03, 0.05, 0.62))
		g.set_color(g.get_point_count() - 1, Color(0.02, 0.03, 0.05, 0.0))
		g.set_offset(g.get_point_count() - 1, 0.62)
		gt.fill_from = Vector2(0, 0.5)
		gt.fill_to = Vector2(1, 0.5)
	gt.gradient = g
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func _layout() -> void:
	panel.reset_size()
	panel.position = Vector2(maxf(40.0, size.x * 0.07), (size.y - panel.size.y) * 0.5)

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
