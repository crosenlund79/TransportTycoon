class_name PauseMenu
extends Control
## In-game menu (Esc). The game is paused while it is open.

var app
var panel: PanelContainer
var msg: Label
var _prev_speed := 1

func _init(a) -> void:
	app = a
	theme = UI.make_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.45)
	add_child(shade)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(UI.BG, 12))
	panel.custom_minimum_size = Vector2(320, 0)
	add_child(panel)
	var v := UI.vbox(8)
	panel.add_child(v)
	var t := UI.label("Paused", 24, UI.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	for spec in [["Resume", close_menu], ["Save game", _save], ["Load saved game", _load],
			["Settings", _settings], ["Main menu", _main_menu], ["Quit to desktop", func(): app.quit_game()]]:
		var b := UI.button(spec[0], spec[1])
		b.custom_minimum_size = Vector2(0, 36)
		v.add_child(b)
	msg = UI.label("", 13, UI.DIM, true)
	v.add_child(msg)
	var info := SaveGame.slot_info(false)
	if not info.is_empty():
		msg.text = "Saved game: %s" % info.date

func open() -> void:
	_prev_speed = app.game.speed_idx
	app.game.set_speed(0)
	visible = true
	_layout.call_deferred()

func _layout() -> void:
	panel.reset_size()
	panel.position = (size - panel.size) * 0.5

func close_menu() -> void:
	visible = false
	app.game.set_speed(_prev_speed)

func _unhandled_input(ev: InputEvent) -> void:
	if visible and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		close_menu()
		get_viewport().set_input_as_handled()

func _save() -> void:
	var e := SaveGame.save(app.game.world, false)
	msg.text = "Saved (%s)." % app.game.world.date_string() if e == OK else "Saving failed: %s" % error_string(e)
	app.hud.play_ui("good" if e == OK else "error")

func _load() -> void:
	if not SaveGame.exists(false):
		msg.text = "There is no saved game yet."
		return
	app.load_game(false)

func _settings() -> void:
	panel.visible = false
	var sp := SettingsPanel.new(app.game)
	add_child(sp)
	sp.reset_size()
	sp.position = (size - sp.size) * 0.5
	sp.done.connect(func(): sp.queue_free(); panel.visible = true)

func _main_menu() -> void:
	SaveGame.save(app.game.world, true)
	app.show_menu()
