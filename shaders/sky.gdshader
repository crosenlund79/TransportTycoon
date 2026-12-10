shader_type sky;
// Procedural sky: gradient set by the day/night cycle, sun disc and halo,
// soft drifting clouds lit by the sun, and stars with a moon at night.
render_mode use_half_res_pass;
global uniform float night;
global uniform float wind_time;
uniform vec3 top_color : source_color = vec3(0.25, 0.48, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.75, 0.82, 0.90);
uniform vec3 ground_color : source_color = vec3(0.30, 0.32, 0.28);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 cloud_lit : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cloud_shade : source_color = vec3(0.6, 0.65, 0.75);
uniform float cloud_cover = 0.5;
uniform float dusk = 0.0;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * n2(p); p = p * 2.1 + 3.7; a *= 0.5; }
	return s;
}

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 sky_c = mix(horizon_color, top_color, pow(clamp(y, 0.0, 1.0), 0.55));
	vec3 sun_d = LIGHT0_DIRECTION;
	float sun_dot = max(dot(d, sun_d), 0.0);
	// Warm glow around the sun near the horizon.
	sky_c += sun_color * pow(sun_dot, 8.0) * (0.25 + dusk * 0.9) * (1.0 - night);
	if (y < 0.0) {
		sky_c = mix(horizon_color, ground_color, clamp(-y * 4.0, 0.0, 1.0));
	} else if (!AT_CUBEMAP_PASS) {
		// Stars
		vec2 sp = d.xz / (y + 0.35) * 90.0;
		float st = step(0.996, h21(floor(sp))) * smoothstep(0.35, 0.0, length(fract(sp) - 0.5));
		sky_c += vec3(0.9, 0.92, 1.0) * st * night * smoothstep(0.02, 0.2, y) * 1.6;
		// Sun disc
		sky_c += sun_color * smoothstep(0.9993, 0.9997, sun_dot) * 12.0 * (1.0 - night);
		// Moon, opposite to the sun's azimuth when it is night.
		vec3 moon_d = normalize(vec3(-sun_d.x, 0.45, -sun_d.z));
		float md = dot(d, moon_d);
		sky_c += vec3(0.85, 0.9, 1.0) * smoothstep(0.9990, 0.9994, md) * 2.5 * night;
		sky_c += vec3(0.25, 0.32, 0.5) * pow(max(md, 0.0), 40.0) * 0.4 * night;
	}
	if (y > 0.0) {
		// Clouds on a flat layer above the camera.
		vec2 cp = d.xz / (y + 0.12) * 1.6 + vec2(wind_time * 0.012, wind_time * 0.006);
		float c = fbm(cp);
		float cov = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.35, c);
		float thick = smoothstep(0.45, 0.95, c);
		vec3 ccol = mix(cloud_lit, cloud_shade, thick);
		ccol += sun_color * pow(sun_dot, 6.0) * 0.5 * (1.0 - night);
		float fade = smoothstep(0.0, 0.15, y);
		sky_c = mix(sky_c, ccol, cov * fade * 0.9);
	}
	COLOR = sky_c;
}
