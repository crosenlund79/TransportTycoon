extends Node
## Application entry: main menu, game start/load, command-line automation.

var game: Game
var args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var seed_value := int(args.get("seed", "1950"))
	var w: World
	if args.has("bench"):
		w = Benchmark.build(int(args.bench))
	else:
		w = World.new()
		WorldGen.generate(w, seed_value)
	if args.has("presim"):
		w.advance(float(args.presim))
	game = Game.new()
	add_child(game)
	game.start(w)
	if args.has("tod"):
		game.daynight.time_of_day = float(args.tod)
		game.daynight.apply()
	if args.has("cam"):
		var c: PackedStringArray = args.cam.split(",")
		game.rig._t_yaw = deg_to_rad(float(c[3])) if c.size() > 3 else game.rig._t_yaw
		game.rig.look_at_tile(float(c[0]), float(c[1]), float(c[2]), true)
	if args.has("speed"):
		game.set_speed(int(args.speed))
	if args.has("capture"):
		_capture(args.capture, int(args.get("frames", "20")))

func _capture(path: String, frames: int) -> void:
	game.daynight.enabled = false
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("Captured ", path, " ", img.get_size())
	get_tree().quit()
