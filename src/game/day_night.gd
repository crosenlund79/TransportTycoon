class_name DayNight
extends Node
## Gradual day/night cycle. One full cycle lasts CYCLE_SECONDS of real time
## while the game runs (it is cosmetic and independent of game speed so that
## 8x speed does not strobe). Drives the sun/moon light, the procedural sky,
## ambient light, fog, colour grading and the global `night` shader parameter
## used for windows, lamps and light pools.
##
## The palette is keyed on sun elevation: midday (neutral, clear), golden hour
## (warm low sun, long shadows), blue hour (cool dusk with the lamps coming on)
## and night (moonlit blue, ambient kept high enough to stay playable).

const CYCLE_SECONDS := 420.0

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var time_of_day := 0.36        # 0 midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset
var enabled := true
var night_amount := 0.0
var shadow_quality := 2

func setup(parent: Node3D) -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.6
	parent.add_child(sun)
	var we := WorldEnvironment.new()
	env = Environment.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_normalized = true
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.5)
	env.glow_intensity = 0.7
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 420.0
	env.fog_depth_curve = 1.6
	env.fog_density = 0.55
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.0
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	we.environment = env
	parent.add_child(we)
	apply()

func set_quality(q: int) -> void:
	shadow_quality = q
	sun.shadow_enabled = q > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	env.ssao_enabled = q >= 1
	env.ssao_radius = 0.7 if q >= 2 else 1.0
	env.ssil_enabled = q >= 2
	env.ssil_radius = 2.0
	env.ssil_intensity = 0.6
	env.glow_enabled = q >= 1
	RenderingServer.global_shader_parameter_set("cloud_amount", 1.0 if q >= 1 else 0.0)

## Shadow range follows the zoom so close-ups get crisp shadows and
## overviews still have them in the middle distance.
func set_view_distance(d: float) -> void:
	sun.directional_shadow_max_distance = clampf(d * 2.6 + 12.0, 30.0, 260.0)

func advance(dt: float) -> void:
	if enabled:
		time_of_day = fposmod(time_of_day + dt / CYCLE_SECONDS, 1.0)
	apply()

static func _ramp(e: float, keys: Array) -> Color:
	# keys: [[elevation, Color], ...] sorted by elevation
	if e <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if e <= keys[i][0]:
			var t: float = (e - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0])
			return (keys[i - 1][1] as Color).lerp(keys[i][1], smoothstep(0.0, 1.0, t))
	return keys[keys.size() - 1][1]

static func _rampf(e: float, keys: Array) -> float:
	if e <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if e <= keys[i][0]:
			var t: float = (e - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0])
			return lerpf(keys[i - 1][1], keys[i][1], smoothstep(0.0, 1.0, t))
	return keys[keys.size() - 1][1]

func apply() -> void:
	var ang := (time_of_day - 0.25) * TAU          # 0 at sunrise
	var elev := sin(ang)                            # -1..1
	var azim := deg_to_rad(35.0) + time_of_day * TAU * 0.5
	night_amount = 1.0 - smoothstep(-0.20, 0.10, elev)
	var dusk := clampf(1.0 - absf(elev) / 0.32, 0.0, 1.0) * smoothstep(-0.22, 0.02, elev)
	# Sun above the horizon, moon (opposite side) when below.
	var use_sun := elev > -0.06
	var e := absf(elev) if use_sun else absf(elev) * 0.7 + 0.35
	var light_elev := maxf(0.10, e) * PI * 0.40
	var light_azim := azim if use_sun else azim + PI
	sun.rotation = Vector3(-light_elev, light_azim, 0)
	if use_sun:
		sun.light_color = _ramp(elev, [[-0.06, Color(1.0, 0.42, 0.22)], [0.08, Color(1.0, 0.62, 0.36)], [0.25, Color(1.0, 0.86, 0.68)], [0.5, Color(1.0, 0.97, 0.92)]])
		sun.light_energy = _rampf(elev, [[-0.06, 0.3], [0.0, 0.75], [0.06, 1.15], [0.2, 1.9], [0.5, 2.4]])
	else:
		sun.light_color = Color(0.55, 0.66, 1.0)
		sun.light_energy = lerpf(0.3, 0.55, smoothstep(-0.06, -0.25, elev))
	var top := _ramp(elev, [[-0.35, Color(0.015, 0.03, 0.08)], [-0.12, Color(0.05, 0.08, 0.2)], [0.0, Color(0.16, 0.24, 0.48)], [0.15, Color(0.24, 0.44, 0.80)], [0.5, Color(0.22, 0.46, 0.86)]])
	var hor := _ramp(elev, [[-0.35, Color(0.05, 0.07, 0.14)], [-0.12, Color(0.20, 0.20, 0.36)], [-0.02, Color(0.85, 0.45, 0.32)], [0.06, Color(1.0, 0.68, 0.44)], [0.2, Color(0.80, 0.84, 0.88)], [0.5, Color(0.74, 0.84, 0.94)]])
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("ground_color", hor.darkened(0.45))
	sky_mat.set_shader_parameter("sun_color", sun.light_color if use_sun else Color(1.0, 0.6, 0.4))
	sky_mat.set_shader_parameter("cloud_lit", _ramp(elev, [[-0.3, Color(0.10, 0.12, 0.2)], [-0.05, Color(0.75, 0.45, 0.45)], [0.08, Color(1.0, 0.78, 0.6)], [0.3, Color(1.0, 1.0, 1.0)]]))
	sky_mat.set_shader_parameter("cloud_shade", _ramp(elev, [[-0.3, Color(0.05, 0.06, 0.12)], [-0.05, Color(0.35, 0.28, 0.42)], [0.08, Color(0.62, 0.52, 0.58)], [0.3, Color(0.70, 0.75, 0.84)]]))
	sky_mat.set_shader_parameter("cloud_cover", 0.42)
	sky_mat.set_shader_parameter("dusk", dusk)
	env.ambient_light_color = _ramp(elev, [[-0.35, Color(0.24, 0.32, 0.62)], [-0.1, Color(0.30, 0.32, 0.55)], [0.02, Color(0.62, 0.50, 0.52)], [0.2, Color(0.68, 0.74, 0.86)], [0.5, Color(0.72, 0.80, 0.92)]])
	env.ambient_light_energy = _rampf(elev, [[-0.35, 0.62], [-0.1, 0.62], [0.0, 0.72], [0.1, 0.62], [0.3, 0.62]])
	env.fog_light_color = _ramp(elev, [[-0.35, Color(0.05, 0.07, 0.14)], [-0.05, Color(0.40, 0.30, 0.38)], [0.06, Color(0.92, 0.62, 0.45)], [0.25, Color(0.70, 0.78, 0.88)]])
	env.tonemap_exposure = _rampf(elev, [[-0.35, 1.45], [-0.05, 1.38], [0.05, 1.2], [0.2, 1.0]])
	env.adjustment_saturation = _rampf(elev, [[-0.3, 0.72], [-0.1, 0.85], [0.0, 1.12], [0.2, 1.0]])
	RenderingServer.global_shader_parameter_set("night", night_amount)
	RenderingServer.global_shader_parameter_set("sun_dir", -sun.global_transform.basis.z if sun.is_inside_tree() else Vector3.UP)

func clock_string() -> String:
	var mins := int(time_of_day * 24 * 60)
	return "%02d:%02d" % [mins / 60, mins % 60]
