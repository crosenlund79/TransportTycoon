class_name NewsWindow
extends GameWindow
## Message history. Messages with a location can be clicked to look there.

var box: VBoxContainer
var _count := -1
var _first := ""

func _init() -> void:
	super()
	set_title("Messages")
	custom_minimum_size = Vector2(480, 0)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 380)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	box = UI.vbox(4)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)

func refresh() -> void:
	var news: Array = hud.news
	var first: String = news[0].text if not news.is_empty() else ""
	if news.size() == _count and first == _first:
		return
	_count = news.size()
	_first = first
	for c in box.get_children():
		c.queue_free()
	if news.is_empty():
		box.add_child(UI.label("No messages yet.", 14, UI.DIM))
		return
	for n in news:
		var col: Color = [UI.TEXT, UI.GOOD, UI.WARN, UI.BAD][n.kind]
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(440, 0)
		b.text = "%s   %s" % [n.date, n.text]
		b.add_theme_color_override("font_color", col)
		b.add_theme_font_size_override("font_size", 13)
		var pos: Vector2i = n.pos
		if pos.x >= 0:
			b.tooltip_text = "Click to look"
			b.pressed.connect(func(): hud.game.rig.look_at_tile(pos.x + 0.5, pos.y + 0.5))
		box.add_child(b)
