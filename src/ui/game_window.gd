class_name GameWindow
extends PanelContainer
## Draggable floating window with a title bar and close button. Subclasses
## fill `body` and override refresh(), which is called a few times a second.

signal closed(win)

var hud
var key := ""
var title_label: Label
var body: VBoxContainer
var _drag := false
var _drag_off := Vector2.ZERO
var _refresh_t := 0.0
var refresh_interval := 0.3

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UI.window_style(Color(UI.BG, 0.97), 8))
	var outer := UI.vbox(6)
	add_child(outer)
	var bar := UI.hbox(6)
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	outer.add_child(bar)
	var mark := Emblem.new()
	mark.custom_minimum_size = Vector2(22, 22)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(mark)
	title_label = UI.label("", 15, UI.ACCENT)
	title_label.add_theme_font_override("font", UI.heading_font())
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	bar.add_child(title_label)
	var close := UI.button("×", close_window, "Close")
	close.custom_minimum_size = Vector2(28, 26)
	close.add_theme_font_size_override("font_size", 17)
	bar.add_child(close)
	outer.add_child(UI.sep())
	body = UI.vbox(6)
	outer.add_child(body)
	bar.gui_input.connect(_bar_input)

func set_title(t: String) -> void:
	title_label.text = t

func _bar_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_drag = ev.pressed
		_drag_off = get_global_mouse_position() - global_position
		if ev.pressed:
			get_parent().move_child(self, -1)
	elif ev is InputEventMouseMotion and _drag:
		var vp := get_viewport_rect().size
		global_position = (get_global_mouse_position() - _drag_off).clamp(Vector2(-size.x + 80, 0), vp - Vector2(80, 30))

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		get_parent().move_child(self, -1)

func close_window() -> void:
	closed.emit(self)
	queue_free()

func _process(dt: float) -> void:
	_refresh_t -= dt
	if _refresh_t <= 0.0 and is_visible_in_tree():
		_refresh_t = refresh_interval
		refresh()
		_fit.call_deferred()

## Shrink to the content (fit-content labels can report a tall size before their width is known).
func _fit() -> void:
	var m := get_combined_minimum_size()
	if absf(size.y - m.y) > 1.0 or absf(size.x - m.x) > 1.0:
		reset_size()

func refresh() -> void:
	pass

func clear_body() -> void:
	for c in body.get_children():
		c.queue_free()
