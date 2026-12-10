class_name UI
## Theme and small widget helpers for the code-built interface.

## Visual identity: "heritage enamel" - deep ink-blue panels with soft
## shadows, a brass rule, cream text, bevelled buttons and spaced capitals.
const BG := Color(0.075, 0.095, 0.125, 0.95)
const BG2 := Color(0.12, 0.15, 0.19, 0.97)
const INK := Color(0.045, 0.06, 0.08, 0.96)
const LINE := Color(0.24, 0.29, 0.36)
const TEXT := Color(0.94, 0.92, 0.87)
const DIM := Color(0.64, 0.67, 0.72)
const ACCENT := Color(0.95, 0.71, 0.32)
const BRASS := Color(0.78, 0.58, 0.28)
const GOOD := Color(0.45, 0.85, 0.45)
const BAD := Color(1.0, 0.42, 0.36)
const WARN := Color(1.0, 0.8, 0.35)
const BLUE := Color(0.45, 0.72, 1.0)

static var theme: Theme
static var _heading_font: FontVariation
static var _bold_font: FontVariation

## Spaced, emboldened variant of the default font for headings and titles.
static func heading_font() -> FontVariation:
	if _heading_font == null:
		_heading_font = FontVariation.new()
		_heading_font.base_font = ThemeDB.fallback_font
		_heading_font.variation_embolden = 0.55
		_heading_font.spacing_glyph = 2
	return _heading_font

static func bold_font() -> FontVariation:
	if _bold_font == null:
		_bold_font = FontVariation.new()
		_bold_font.base_font = ThemeDB.fallback_font
		_bold_font.variation_embolden = 0.6
	return _bold_font

static func make_theme() -> Theme:
	if theme:
		return theme
	theme = Theme.new()
	theme.default_font_size = 15
	theme.set_font("bold_font", "RichTextLabel", bold_font())
	var panel := panel_style()
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "Panel", panel)
	# Bevelled buttons: lighter top edge, dark bottom lip.
	var btn := _box(Color(0.15, 0.18, 0.23), 5, Color(0.29, 0.34, 0.41), 1)
	btn.border_width_bottom = 2
	btn.border_color = Color(0.27, 0.32, 0.39)
	btn.content_margin_left = 11; btn.content_margin_right = 11
	btn.content_margin_top = 5; btn.content_margin_bottom = 5
	var hov := btn.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.21, 0.25, 0.31)
	hov.border_color = BRASS
	var prs := btn.duplicate() as StyleBoxFlat
	prs.bg_color = Color(0.40, 0.29, 0.12)
	prs.border_color = ACCENT
	prs.border_width_bottom = 1
	prs.border_width_top = 2
	var dis := btn.duplicate() as StyleBoxFlat
	dis.bg_color = Color(0.11, 0.13, 0.16)
	dis.border_color = Color(0.2, 0.22, 0.26)
	for t in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", t, btn)
		theme.set_stylebox("hover", t, hov)
		theme.set_stylebox("pressed", t, prs)
		theme.set_stylebox("hover_pressed", t, prs)
		theme.set_stylebox("disabled", t, dis)
		theme.set_stylebox("focus", t, StyleBoxEmpty.new())
		theme.set_color("font_color", t, TEXT)
		theme.set_color("font_hover_color", t, Color.WHITE)
		theme.set_color("font_pressed_color", t, ACCENT.lightened(0.3))
		theme.set_color("font_hover_pressed_color", t, ACCENT.lightened(0.3))
		theme.set_color("font_disabled_color", t, Color(0.5, 0.52, 0.55))
	theme.set_color("font_color", "Label", TEXT)
	var le := _box(Color(0.08, 0.09, 0.11), 5, LINE, 1)
	le.content_margin_left = 8; le.content_margin_right = 8
	le.content_margin_top = 4; le.content_margin_bottom = 4
	theme.set_stylebox("normal", "LineEdit", le)
	theme.set_stylebox("focus", "LineEdit", _box(Color(0.08, 0.09, 0.11), 5, ACCENT, 1))
	var tip := _box(Color(0.05, 0.06, 0.08, 0.97), 5, BRASS.darkened(0.2), 1)
	tip.shadow_color = Color(0, 0, 0, 0.4)
	tip.shadow_size = 6
	tip.content_margin_left = 8; tip.content_margin_right = 8
	tip.content_margin_top = 5; tip.content_margin_bottom = 5
	theme.set_stylebox("panel", "TooltipPanel", tip)
	theme.set_color("font_color", "TooltipLabel", TEXT)
	var sb_bg := _box(Color(0.1, 0.11, 0.13), 4, Color(0, 0, 0, 0), 0)
	var sb_g := _box(Color(0.35, 0.4, 0.47), 4, Color(0, 0, 0, 0), 0)
	for o in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", o, sb_bg)
		theme.set_stylebox("grabber", o, sb_g)
		theme.set_stylebox("grabber_highlight", o, _box(Color(0.5, 0.55, 0.62), 4, Color(0, 0, 0, 0), 0))
		theme.set_stylebox("grabber_pressed", o, _box(ACCENT, 4, Color(0, 0, 0, 0), 0))
	var hs := _box(Color(0.1, 0.11, 0.13), 3, Color(0, 0, 0, 0), 0)
	hs.content_margin_top = 3; hs.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", hs)
	theme.set_stylebox("grabber_area", "HSlider", _box(ACCENT.darkened(0.25), 3, Color(0, 0, 0, 0), 0))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT, 3, Color(0, 0, 0, 0), 0))
	var pm := _box(Color(0.08, 0.1, 0.13, 0.98), 5, LINE, 1)
	pm.shadow_color = Color(0, 0, 0, 0.45)
	pm.shadow_size = 8
	theme.set_stylebox("panel", "PopupMenu", pm)
	theme.set_stylebox("hover", "PopupMenu", _box(Color(0.38, 0.28, 0.12), 3, Color(0, 0, 0, 0), 0))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_stylebox("panel", "ItemList", _box(Color(0.08, 0.09, 0.11), 5, LINE, 1))
	theme.set_stylebox("separator", "HSeparator", _line())
	theme.set_constant("separation", "HSeparator", 8)
	return theme

static func _box(bg: Color, r: int, border: Color, bw: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(r)
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = 10; s.content_margin_right = 10
	s.content_margin_top = 8; s.content_margin_bottom = 8
	s.anti_aliasing = true
	return s

static func _line() -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = Color(0.24, 0.28, 0.34)
	l.thickness = 1
	return l

static func panel_style(bg: Color = BG, r: int = 8) -> StyleBoxFlat:
	var s := _box(bg, r, LINE, 1)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 3)
	return s

## Window / dialog frame: a panel with a brass rule along its top edge.
static func window_style(bg: Color = BG, r: int = 8) -> StyleBoxFlat:
	var s := panel_style(bg, r)
	s.border_width_top = 3
	s.border_color = BRASS.darkened(0.45)
	s.border_blend = false
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 16
	s.shadow_offset = Vector2(0, 6)
	return s

## Section heading in spaced capitals with a brass tint.
static func heading(text: String, size: int = 13, color: Color = ACCENT) -> Label:
	var l := label(text.to_upper(), size, color)
	l.add_theme_font_override("font", heading_font())
	return l

## Small rounded "pill" container (money, date, counters).
static func pill(bg: Color = Color(0.03, 0.04, 0.06, 0.65)) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _box(bg, 12, Color(1, 1, 1, 0.06), 1)
	s.content_margin_left = 12; s.content_margin_right = 12
	s.content_margin_top = 2; s.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p

static func label(text: String, size: int = 15, color: Color = TEXT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func rich(text: String = "", fit := true) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = fit
	r.scroll_active = not fit
	r.text = text
	r.add_theme_color_override("default_color", TEXT)
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 14)
	r.selection_enabled = false
	return r

static func button(text: String, cb: Callable = Callable(), tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

static func hbox(sep: int = 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func vbox(sep: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func sep() -> HSeparator:
	return HSeparator.new()

static func color_hex(c: Color) -> String:
	return c.to_html(false)

static func money_bb(v: float) -> String:
	return "[color=#%s]%s[/color]" % [color_hex(GOOD if v >= 0 else BAD), C.money(v)]

static func cargo_hex(c: int) -> String:
	return color_hex(C.CARGO[c].color.lightened(0.25))
