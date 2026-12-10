class_name ListWindow
extends GameWindow
## Base for scrolling tables (vehicle list, station list). Subclasses return
## rows as [key, columns (Array of String bbcode), on_click Callable].

var header: HBoxContainer
var rows_box: VBoxContainer
var scroll: ScrollContainer
var widths: Array = []
var summary: RichTextLabel
var _row_nodes := {}
var _order_sig := ""

func _setup_table(cols: Array, w: Array) -> void:
	widths = w
	summary = UI.rich()
	body.add_child(summary)
	header = UI.hbox(4)
	body.add_child(header)
	for i in cols.size():
		var l := UI.label(cols[i], 13, UI.DIM)
		l.custom_minimum_size = Vector2(w[i], 0)
		header.add_child(l)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	rows_box = UI.vbox(1)
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows_box)
	refresh_interval = 0.6

func rows() -> Array:
	return []

func refresh() -> void:
	var rs := rows()
	var sig := ",".join(rs.map(func(r): return str(r[0])))
	if sig != _order_sig:
		_order_sig = sig
		for c in rows_box.get_children():
			c.queue_free()
		_row_nodes.clear()
		for r in rs:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.flat = true
			b.custom_minimum_size = Vector2(0, 26)
			b.pressed.connect(r[2])
			var h := UI.hbox(4)
			h.set_anchors_preset(Control.PRESET_FULL_RECT)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(h)
			var labels: Array = []
			for i in widths.size():
				var l := UI.rich()
				l.autowrap_mode = TextServer.AUTOWRAP_OFF
				l.custom_minimum_size = Vector2(widths[i], 0)
				l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				h.add_child(l)
				labels.append(l)
			rows_box.add_child(b)
			_row_nodes[r[0]] = labels
	for r in rs:
		var labels: Array = _row_nodes[r[0]]
		for i in labels.size():
			if labels[i].text != r[1][i]:
				labels[i].text = r[1][i]
