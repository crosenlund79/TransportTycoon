shader_type spatial;
// Terrain: vertex colours with procedural detail, optional build grid and
// a catchment highlight mask sampled from a map-sized texture.
global uniform float night;
uniform bool show_grid = false;
uniform sampler2D highlight : filter_nearest;
uniform bool highlight_on = false;
uniform vec2 map_size = vec2(128.0, 128.0);
varying vec3 v_wpos;
varying vec3 v_normal_w;

float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), u.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal_w = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	float n = vnoise(v_wpos.xz * 3.1) * 0.6 + vnoise(v_wpos.xz * 11.0) * 0.4;
	col *= 0.88 + n * 0.22;
	// Steep faces (foundations, banks) look like soil and stone.
	float up = clamp(normalize(v_normal_w).y, 0.0, 1.0);
	col = mix(vec3(0.17, 0.12, 0.08) * (0.8 + n * 0.3), col, smoothstep(0.35, 0.7, up));
	if (highlight_on) {
		vec2 uv = (floor(v_wpos.xz) + 0.5) / map_size;
		vec4 h = texture(highlight, uv);
		col = mix(col, h.rgb, h.a);
		EMISSION = h.rgb * h.a * 0.35 * night;
	}
	if (show_grid) {
		vec2 g = abs(fract(v_wpos.xz) - 0.5);
		float line = 1.0 - smoothstep(0.47, 0.495, max(g.x, g.y));
		col = mix(col * 0.72, col, line);
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
