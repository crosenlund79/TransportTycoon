extends Node
## Application entry: main menu, new/loaded games, pause menu, autosave,
## benchmark, and command-line automation for screenshots and tests.
##
## Command-line options (after `--`):
##   --seed=N            start a new game directly with this map seed
##   --load=auto|manual  load a save slot directly
##   --bench=N           open the benchmark network (no measurement)
##   --benchrun=N        run the timed benchmark with N vehicles, print the report and quit
##   --benchsecs=S       measured seconds for --benchrun (default 30)
##   --quality=0..2      renderer quality for this run (Low, Medium, High), not saved
##   --presim=DAYS       simulate DAYS before showing the world
##   --speed=0..4        initial game speed
##   --cam=x,y,dist[,yaw]  --tod=0..1  --capture=out.png --frames=N  --nohud  --menu
##   --open=vehicle:ID,station:ID,industry:I,town:I,depot:ID,finances,vlist,slist,news  --follow=ID

var game: Game
var hud: HUD
var audio: AudioManager
var ui_layer: CanvasLayer
var menu: MainMenu
var pause: PauseMenu
var args := {}
var _menu_spin := false
var _months := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Settings.load_settings()
	if args.has("quality"):
		Settings.quality = clampi(int(args.quality), 0, 2)
	if not args.has("capture") and not args.has("benchrun"):
		Settings.apply_window()
	get_tree().auto_accept_quit = false
	audio = AudioManager.new()
	add_child(audio)
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	if args.has("benchrun"):
		start_benchmark(int(args.benchrun), float(args.get("benchsecs", "30")))
	elif args.has("bench"):
		_start(Benchmark.build(int(args.bench)), true)
	elif args.has("load"):
		load_game(args.load == "auto")
	elif args.has("seed") and not args.has("menu"):
		new_game(int(args.seed))
	else:
		show_menu()
	_apply_automation()

func _apply_automation() -> void:
	if game == null:
		return
	if args.has("presim"):
		game.world.advance(float(args.presim))
	if args.has("tod"):
		game.daynight.time_of_day = float(args.tod)
		game.daynight.apply()
	if args.has("cam"):
		var c: PackedStringArray = args.cam.split(",")
		if c.size() > 3:
			game.rig._t_yaw = deg_to_rad(float(c[3]))
		game.rig.look_at_tile(float(c[0]), float(c[1]), float(c[2]), true)
	if args.has("speed"):
		game.set_speed(int(args.speed))
	if args.has("open") and hud:
		for spec in args.open.split(","):
			var kv: PackedStringArray = spec.split(":")
			match kv[0]:
				"vehicle": hud.open_vehicle(game.world.vehicles[int(kv[1])])
				"station": hud.open_station(game.world.stations[int(kv[1])])
				"industry": hud.open_industry(game.world.industries[int(kv[1])])
				"town": hud.open_town(game.world.towns[int(kv[1])])
				"depot": hud.open_depot(int(kv[1]))
				"finances": hud.open_finances()
				"vlist": hud.open_vehicle_list()
				"slist": hud.open_station_list()
				"news": hud.open_news()
				"guide": hud.guide.visible = true
	if args.has("uitest") and hud:
		add_child(load("res://tests/ui_flow.gd").new())
	if args.has("follow"):
		game.rig.set_follow(game.world.vehicles[int(args.follow)])
	if args.has("capture"):
		_capture(args.capture, int(args.get("frames", "20")))

# =============================================================================
# Game lifecycle
# =============================================================================

func _clear() -> void:
	if menu:
		menu.queue_free()
		menu = null
	if pause:
		pause.queue_free()
		pause = null
	if hud:
		hud.queue_free()
		hud = null
	if game:
		audio.detach()
		var old := game
		var ow := game.world
		game = null
		remove_child(old)
		old.queue_free()
		ow.dispose()
	_menu_spin = false

func _start(w: World, with_hud: bool) -> void:
	_clear()
	game = Game.new()
	add_child(game)
	game.start(w)
	game.rig.edge_scroll = Settings.edge_scroll
	Settings.apply_quality(game)
	audio.attach(game)
	if with_hud and not args.has("nohud"):
		hud = HUD.new()
		ui_layer.add_child(hud)
		hud.setup(game, audio)
		hud.menu_requested.connect(_open_pause)
		pause = PauseMenu.new(self)
		pause.visible = false
		ui_layer.add_child(pause)
	_months = 0
	w.month_passed.connect(_on_month)

func new_game(seed_value: int) -> void:
	var w := World.new()
	WorldGen.generate(w, seed_value)
	_start(w, true)
	game.set_speed(1)
	hud.notify("Welcome to %s It is %s and you have %s. The guide on the left shows how to set up a first bus route." % [
		w.company.name, w.date_string(), C.money(w.company.money)], World.Note.GOOD)

func load_game(auto: bool) -> void:
	var w := SaveGame.load_slot(auto)
	if w == null:
		if menu:
			menu.status.text = "The save could not be loaded."
		elif hud:
			hud.notify("The save could not be loaded.", World.Note.BAD)
		return
	_start(w, true)
	game.set_speed(1)
	if hud:
		hud.guide.visible = false
		hud.notify("Game loaded: %s." % w.date_string(), World.Note.INFO)

func show_menu() -> void:
	var w := World.new()
	WorldGen.generate(w, 1950)
	_start(w, false)
	game.set_speed(1)
	game.daynight.time_of_day = 0.66
	game.rig.keyboard_enabled = false
	var t: Town = w.towns[0]
	game.rig._t_yaw = deg_to_rad(200.0)
	game.rig.look_at_tile(t.cx + 0.5, t.cy + 0.5, 24.0, true)
	menu = MainMenu.new(self)
	ui_layer.add_child(menu)
	_menu_spin = true

func start_benchmark(n: int, secs := 30.0) -> void:
	_start(Benchmark.build(n), true)
	hud.guide.visible = false
	var r := BenchmarkRunner.new()
	game.add_child(r)
	r.setup(game, n, secs)
	r.label = UI.label("", 18, UI.ACCENT)
	r.label.position = Vector2(20, 60)
	hud.add_child(r.label)
	r.finished.connect(_bench_done.bind(n))

func _bench_done(report: String, n: int) -> void:
	print(report)
	var f := FileAccess.open("user://benchmark_%d.txt" % n, FileAccess.WRITE)
	if f:
		f.store_string(report + "\n")
		f.close()
	if args.has("benchrun"):
		get_tree().quit()
		return
	game.set_speed(0)
	var p := PanelContainer.new()
	p.theme = UI.make_theme()
	p.add_theme_stylebox_override("panel", UI.panel_style(UI.BG, 10))
	var v := UI.vbox(8)
	p.add_child(v)
	v.add_child(UI.label("Benchmark result", 20, UI.ACCENT))
	var l := UI.label(report, 14, UI.TEXT, true)
	l.custom_minimum_size = Vector2(720, 0)
	v.add_child(l)
	v.add_child(UI.label("Saved to %s" % ProjectSettings.globalize_path("user://benchmark_%d.txt" % n), 12, UI.DIM))
	var row := UI.hbox(8)
	v.add_child(row)
	row.add_child(UI.button("Run again", func(): start_benchmark(n)))
	row.add_child(UI.button("Main menu", show_menu))
	ui_layer.add_child(p)
	p.reset_size()
	p.position = (get_viewport().get_visible_rect().size - p.size) * 0.5
	p.tree_exiting.connect(func(): pass)
	hud.tree_exiting.connect(p.queue_free)

func _open_pause() -> void:
	if pause and not pause.visible:
		pause.open()

func _on_month() -> void:
	_months += 1
	if hud and not game.world.benchmark and _months % 3 == 0:
		if SaveGame.save(game.world, true) == OK:
			hud.notify("Autosaved.", World.Note.INFO)

func quit_game() -> void:
	if hud and game and not game.world.benchmark:
		SaveGame.save(game.world, true)
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()

func _process(dt: float) -> void:
	if _menu_spin and game:
		game.rig._t_yaw += dt * 0.05

func _capture(path: String, frames: int) -> void:
	game.daynight.enabled = false
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("Captured ", path, " ", img.get_size())
	get_tree().quit()
