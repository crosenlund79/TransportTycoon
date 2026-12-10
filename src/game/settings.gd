class_name Settings
extends RefCounted
## Player settings stored in user://settings.cfg and applied to the window,
## audio buses and renderer.

const PATH := "user://settings.cfg"
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High"]

static var resolution := Vector2i(1920, 1080)
static var fullscreen := false
static var master_volume := 0.8
static var effects_volume := 0.8
static var quality := 1
static var edge_scroll := false
static var _loaded := false

static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	resolution = cf.get_value("display", "resolution", resolution)
	fullscreen = cf.get_value("display", "fullscreen", fullscreen)
	quality = cf.get_value("display", "quality", quality)
	master_volume = cf.get_value("audio", "master", master_volume)
	effects_volume = cf.get_value("audio", "effects", effects_volume)
	edge_scroll = cf.get_value("controls", "edge_scroll", edge_scroll)

static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("display", "resolution", resolution)
	cf.set_value("display", "fullscreen", fullscreen)
	cf.set_value("display", "quality", quality)
	cf.set_value("audio", "master", master_volume)
	cf.set_value("audio", "effects", effects_volume)
	cf.set_value("controls", "edge_scroll", edge_scroll)
	cf.save(PATH)

## Window mode and size. Skipped in headless runs and captures.
static func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var scr := DisplayServer.screen_get_size()
		var sz := Vector2i(mini(resolution.x, scr.x), mini(resolution.y, scr.y))
		DisplayServer.window_set_size(sz)
		DisplayServer.window_set_position((scr - sz) / 2)

static func apply_audio() -> void:
	_bus("Master", master_volume)
	_bus("Effects", effects_volume)

static func _bus(name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(name)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)

## Renderer quality: shadows, anti-aliasing, SSAO, glow and draw distance.
static func apply_quality(game: Game) -> void:
	var vp := game.get_viewport()
	match quality:
		0:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			vp.scaling_3d_scale = 0.85
		1:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			vp.scaling_3d_scale = 1.0
		_:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			RenderingServer.directional_shadow_atlas_set_size(8192, true)
			vp.scaling_3d_scale = 1.0
	if game.daynight:
		game.daynight.set_quality(quality)
	if game.vview:
		game.vview.cull_dist = [70.0, 100.0, 140.0][quality]
