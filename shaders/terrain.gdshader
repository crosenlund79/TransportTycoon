shader_type spatial;
// Terrain. Ground types come from two map-sized data textures sampled with a
// noisy, sharpened bilinear blend so neighbouring tiles fade into each other
// naturally. Adds macro colour variation, grass detail, crop rows in fields,
// rock on steep faces, wet shorelines, cloud shadows, the build grid and the
// catchment highlight.
#include "res://shaders/common.gdshaderinc"

uniform bool show_grid = false;
uniform sampler2D highlight : filter_nearest;
uniform bool highlight_on = false;
uniform vec2 map_size = vec2(128.0, 128.0);
uniform sampler2D ground_tex : filter_nearest;   // rgb base colour (sRGB)
uniform sampler2D mask_tex : filter_nearest;     // r field, g shore, b rock, a forest floor
varying vec3 v_wpos;
varying vec3 v_nrm;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec4 fetch(sampler2D t, ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(map_size) - 1);
	return texelFetch(t, c, 0);
}

// Blend of the 4 nearest tile texels, with noise-perturbed weights.
void soft_sample(vec2 wp, out vec4 g, out vec4 m) {
	vec2 p = wp - 0.5;
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 j = vec2(c_noise(wp * 2.7), c_noise(wp * 2.7 + 31.0)) - 0.5;
	j += (vec2(c_noise(wp * 9.0), c_noise(wp * 9.0 + 7.0)) - 0.5) * 0.35;
	f = clamp(f + j * 0.55, 0.0, 1.0);
	f = smoothstep(0.2, 0.8, f);
	ivec2 c = ivec2(i);
	vec4 g00 = fetch(ground_tex, c), g10 = fetch(ground_tex, c + ivec2(1, 0));
	vec4 g01 = fetch(ground_tex, c + ivec2(0, 1)), g11 = fetch(ground_tex, c + ivec2(1, 1));
	vec4 m00 = fetch(mask_tex, c), m10 = fetch(mask_tex, c + ivec2(1, 0));
	vec4 m01 = fetch(mask_tex, c + ivec2(0, 1)), m11 = fetch(mask_tex, c + ivec2(1, 1));
	g = mix(mix(g00, g10, f.x), mix(g01, g11, f.x), f.y);
	m = mix(mix(m00, m10, f.x), mix(m01, m11, f.x), f.y);
}

vec3 crop_colour(vec2 blk, out float dir, out float stubble) {
	float h = c_hash2(blk * 1.37 + 0.5);
	dir = step(0.5, c_hash2(blk + 11.0));
	stubble = 0.0;
	if (h < 0.22) return vec3(0.80, 0.66, 0.30);        // ripe wheat
	if (h < 0.40) return vec3(0.52, 0.60, 0.22);        // young barley
	if (h < 0.55) { stubble = 1.0; return vec3(0.50, 0.38, 0.24); }   // ploughed soil
	if (h < 0.70) return vec3(0.70, 0.68, 0.34);        // hay
	if (h < 0.85) return vec3(0.40, 0.52, 0.20);        // root crops
	return vec3(0.82, 0.74, 0.42);                       // straw
}

void fragment() {
	vec2 wp = v_wpos.xz;
	vec4 g; vec4 m;
	soft_sample(wp, g, m);
	vec3 col = g.rgb;
	float dist = length(CAMERA_POSITION_WORLD - v_wpos);
	float detail = 1.0 - smoothstep(25.0, 90.0, dist);

	// Macro variation: broad lighter/drier and darker/lusher patches.
	float macro = c_fbm(wp * 0.045);
	float macro2 = c_noise(wp * 0.17);
	col *= 0.86 + macro * 0.30;
	col = mix(col, col * vec3(1.12, 1.05, 0.78), smoothstep(0.55, 0.8, macro2) * 0.5);
	col = mix(col, col * vec3(0.78, 0.92, 0.86), smoothstep(0.5, 0.25, c_fbm(wp * 0.09 + 40.0)) * 0.6);
	// Fine grass speckle (fades with distance to avoid shimmer).
	float fine = c_noise(wp * 23.0) * 0.6 + c_noise(vec2(wp.x * 41.0, wp.y * 13.0)) * 0.4;
	col *= mix(1.0, 0.86 + fine * 0.26, detail);

	// Fields: per-block crops with rows, crisp at the tile edges.
	float field = fetch(mask_tex, ivec2(floor(wp))).r;
	if (field > 0.25 && field < 0.75) {
		// Town pavement: slabs, crisp at the tile edge.
		vec2 sl = abs(fract(wp * 6.0) - 0.5);
		float joint = smoothstep(0.44, 0.5, max(sl.x, sl.y)) * detail;
		vec3 pave = vec3(0.60, 0.58, 0.54) * (0.92 + 0.12 * c_hash2(floor(wp * 6.0))) * (1.0 - joint * 0.25);
		pave *= 0.9 + 0.12 * c_noise(wp * 2.0);
		col = pave;
	} else if (field > 0.75) {
		vec2 blk = floor(vec2(floor(wp.x) / 3.0, floor(wp.y) / 2.0));
		float dir; float stubble;
		vec3 crop = crop_colour(blk, dir, stubble);
		float coord = mix(wp.x, wp.y, dir);
		float rows = 0.5 + 0.5 * sin(coord * 6.2831 * (stubble > 0.5 ? 7.0 : 5.0));
		crop *= mix(1.0, 0.80 + rows * 0.28, max(detail, 0.35));
		crop *= 0.92 + c_noise(wp * 1.3) * 0.16;
		// darker margin along the field edge
		vec2 fe = abs(fract(wp) - 0.5);
		float edge = 0.0;
		ivec2 tc = ivec2(floor(wp));
		if (fetch(mask_tex, tc + ivec2(1, 0)).r < 0.5) edge = max(edge, smoothstep(0.40, 0.5, fract(wp.x)));
		if (fetch(mask_tex, tc - ivec2(1, 0)).r < 0.5) edge = max(edge, smoothstep(0.60, 0.5, fract(wp.x)));
		if (fetch(mask_tex, tc + ivec2(0, 1)).r < 0.5) edge = max(edge, smoothstep(0.40, 0.5, fract(wp.y)));
		if (fetch(mask_tex, tc - ivec2(0, 1)).r < 0.5) edge = max(edge, smoothstep(0.60, 0.5, fract(wp.y)));
		col = mix(crop, col * 0.9, edge * 0.7);
	}
	// Forest floor: darker, mossy, with needle litter.
	col = mix(col, vec3(0.20, 0.25, 0.12) * (0.8 + fine * 0.4), m.a * 0.75);

	// Wet shoreline: sand and mud toward the water.
	float sh = m.g;
	float wet = smoothstep(0.35, 1.0, sh);
	vec3 sand = vec3(0.70, 0.63, 0.45) * (0.9 + fine * 0.2);
	vec3 mud = vec3(0.33, 0.29, 0.20);
	col = mix(col, sand, smoothstep(0.15, 0.7, sh) * 0.75);
	col = mix(col, mud, wet * smoothstep(0.0, -0.25, v_wpos.y) );

	// Rock: steep faces and rocky ground show layered stone.
	float up = clamp(v_nrm.y, 0.0, 1.0);
	float steep = 1.0 - smoothstep(0.55, 0.85, up);
	float strata = 0.5 + 0.5 * sin(v_wpos.y * 26.0 + c_noise(wp * 3.0) * 3.0);
	vec3 rock = mix(vec3(0.36, 0.33, 0.29), vec3(0.52, 0.49, 0.44), strata) * (0.85 + fine * 0.3);
	float rockiness = max(steep, m.b * smoothstep(0.45, 0.6, c_noise(wp * 2.3) * 0.7 + c_noise(wp * 7.0) * 0.3) * 0.85);
	// Lower parts of steep cuts are earthy.
	vec3 soil = vec3(0.30, 0.22, 0.15) * (0.85 + fine * 0.3);
	vec3 cut = mix(soil, rock, smoothstep(0.35, 0.65, c_noise(v_wpos.xz * 2.0 + v_wpos.y * 3.0)));
	col = mix(col, steep > 0.5 ? cut : rock, rockiness);
	// Vertical faces only occur where building levelled a tile: dressed-stone
	// retaining wall with coursed blocks and a capping course.
	float wall = 1.0 - smoothstep(0.04, 0.12, abs(v_nrm.y));
	if (wall > 0.0) {
		vec2 t2 = normalize(vec2(v_nrm.z, -v_nrm.x) + 1e-5);
		float along = dot(v_wpos.xz, t2);
		float row = floor(v_wpos.y * 9.0);
		vec2 bc = vec2(along * 5.0 + mod(row, 2.0) * 0.5, v_wpos.y * 9.0);
		vec2 bf = fract(bc);
		float joint = max(1.0 - smoothstep(0.0, 0.06, min(bf.x, 1.0 - bf.x)), 1.0 - smoothstep(0.0, 0.1, min(bf.y, 1.0 - bf.y)));
		float bv = c_hash2(floor(bc));
		vec3 stone = vec3(0.56, 0.53, 0.48) * (0.82 + bv * 0.28) * (0.9 + fine * 0.15);
		stone = mix(stone, vec3(0.30, 0.29, 0.27), joint * 0.6);
		col = mix(col, stone, wall);
	}
	// Gentle slopes facing away from the sun are slightly lusher.
	col *= 0.95 + 0.05 * up;

	col *= cloud_shadow(v_wpos);

	vec3 lin = pow(col, vec3(2.2));
	if (highlight_on) {
		vec2 uv = (floor(wp) + 0.5) / map_size;
		vec4 h = texture(highlight, uv);
		lin = mix(lin, pow(h.rgb, vec3(2.2)), h.a);
		EMISSION = pow(h.rgb, vec3(2.2)) * h.a * 0.4 * night;
	}
	if (show_grid) {
		vec2 gg = abs(fract(wp) - 0.5);
		float line = 1.0 - smoothstep(0.46, 0.495, max(gg.x, gg.y));
		lin = mix(lin * 0.6, lin, line);
	}
	ALBEDO = lin;
	ROUGHNESS = mix(0.92, 0.55, wet);
	SPECULAR = mix(0.2, 0.45, wet);
}
