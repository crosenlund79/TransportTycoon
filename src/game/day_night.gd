class_name DayNight
extends Node
## Gradual day/night cycle. One full cycle lasts CYCLE_SECONDS of real time
## while the game runs (it is cosmetic and independent of game speed so that
## 8x speed does not strobe). Drives the sun/moon light, sky, ambient light,
## fog and the global `night` shader parameter used for windows and lamps.

const CYCLE_SECONDS := 420.0

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var time_of_day := 0.36        # 0 midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset
var enabled := true
var night_amount := 0.0
var shadow_quality := 2

func setup(parent: Node3D) -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	parent.add_child(sun)
	var we := WorldEnvironment.new()
	env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12
	sky_mat.ground_curve = 0.05
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.86)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	we.environment = env
	parent.add_child(we)
	apply()

func set_quality(q: int) -> void:
	shadow_quality = q
	sun.shadow_enabled = q > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	env.ssao_enabled = q >= 2
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.2
	env.glow_enabled = q >= 1

func advance(dt: float) -> void:
	if enabled:
		time_of_day = fposmod(time_of_day + dt / CYCLE_SECONDS, 1.0)
	apply()

func apply() -> void:
	var ang := (time_of_day - 0.25) * TAU          # 0 at sunrise
	var elev := sin(ang)                            # -1..1
	var azim := deg_to_rad(35.0) + time_of_day * TAU * 0.5
	var day := smoothstep(-0.12, 0.25, elev)
	night_amount = 1.0 - smoothstep(-0.18, 0.08, elev)
	var dusk := clampf(1.0 - absf(elev) / 0.35, 0.0, 1.0) * smoothstep(-0.2, 0.05, elev)
	# Sun above the horizon, moon (opposite side) when below.
	var use_sun := elev > -0.05
	var e := absf(elev) if use_sun else absf(elev) * 0.9 + 0.25
	var light_elev := maxf(0.12, e) * PI * 0.42
	var light_azim := azim if use_sun else azim + PI
	sun.rotation = Vector3(-light_elev, light_azim, 0)
	if use_sun:
		var warm := Color(1.0, 0.62, 0.38).lerp(Color(1.0, 0.96, 0.88), smoothstep(0.0, 0.45, elev))
		sun.light_color = warm
		sun.light_energy = lerpf(0.15, 1.35, smoothstep(-0.05, 0.3, elev))
	else:
		sun.light_color = Color(0.55, 0.65, 0.95)
		sun.light_energy = 0.32
	var top_day := Color(0.30, 0.52, 0.85)
	var hor_day := Color(0.72, 0.80, 0.90)
	var top_night := Color(0.03, 0.05, 0.12)
	var hor_night := Color(0.10, 0.13, 0.24)
	var hor_dusk := Color(0.95, 0.55, 0.35)
	sky_mat.sky_top_color = top_night.lerp(top_day, day)
	var hor := hor_night.lerp(hor_day, day)
	sky_mat.sky_horizon_color = hor.lerp(hor_dusk, dusk * 0.8)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.1).lerp(Color(0.3, 0.32, 0.28), day)
	sky_mat.sun_angle_max = 30.0
	env.ambient_light_energy = lerpf(0.55, 1.0, day)
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_color = Color(0.32, 0.36, 0.55).lerp(Color(0.86, 0.83, 0.76), day)
	env.fog_light_color = Color(0.12, 0.15, 0.25).lerp(Color(0.74, 0.80, 0.88), day).lerp(Color(0.9, 0.65, 0.5), dusk * 0.5)
	env.tonemap_exposure = lerpf(1.25, 1.0, day)
	RenderingServer.global_shader_parameter_set("night", night_amount)

func clock_string() -> String:
	var mins := int(time_of_day * 24 * 60)
	return "%02d:%02d" % [mins / 60, mins % 60]
