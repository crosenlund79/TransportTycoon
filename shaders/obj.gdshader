shader_type spatial;
// Static world objects: vertex colours plus a per-vertex material flag in UV.x.
//  0 plain              1 window (some lit at night)   2 lamp (lit at night)
//  3 always glowing     4 process glow (industries, only while active)
//  6 foliage (wind sway)          8 shop / station glazing (lit at night)
//  9 asphalt           10 gravel / ballast            11 roof tiles
// 12 brick             13 metal (painted, slightly glossy) 14 paving / concrete slabs
// 15 wood planks       16 thatch                       17 corrugated sheet
// Patterns are procedural in world space and fade out with distance.
#include "res://shaders/common.gdshaderinc"
// Industries set this to 0 while idle: windows dim, process glow goes out.
instance uniform float active = 1.0;
varying float v_flag;
varying vec3 v_wpos;
varying vec3 v_wnrm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	v_flag = UV.x;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (v_flag > 5.5 && v_flag < 6.5) {
		float sway = sin(wind_time * 1.7 + wp.x * 0.8 + wp.z * 0.6) * 0.02 * max(VERTEX.y, 0.0);
		VERTEX.x += sway;
		VERTEX.z += sway * 0.6;
	}
	v_wpos = wp;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Line pattern 0..1 (1 = mortar/groove) for coordinate c with given frequency;
// fades to its average when lines get smaller than a pixel.
float lines(float c, float freq, float width) {
	float x = c * freq;
	float fw = fwidth(x);
	float l = smoothstep(width + fw, width, abs(fract(x) - 0.5) * 2.0 - (1.0 - 2.0 * width));
	float f = 1.0 - smoothstep(0.25, 0.6, fw);
	return l * f;
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 n = normalize(v_wnrm);
	vec3 wp = v_wpos;
	// Wall coordinate along a vertical face.
	vec2 t2 = normalize(vec2(n.z, -n.x) + 1e-5);
	float along = dot(wp.xz, t2);
	float rough = 0.85;
	float spec = 0.25;
	float metal = 0.0;
	int f = int(v_flag + 0.5);
	if (f == 9) {
		float g = c_noise(wp.xz * 31.0) * 0.5 + c_noise(wp.xz * 7.0) * 0.5;
		col *= 0.86 + g * 0.22;
		col *= 0.92 + 0.08 * c_noise(wp.xz * 1.3);
		rough = 0.8;
	} else if (f == 10) {
		float g = c_noise(wp.xz * 70.0);
		col *= 0.72 + g * 0.5;
		rough = 0.95;
	} else if (f == 11) {
		float courses = lines(wp.y, 70.0, 0.18);
		float joints = lines(along + floor(wp.y * 70.0) * 0.5 / 45.0, 45.0, 0.1);
		float tile_v = hash(floor(vec3(along * 45.0, wp.y * 70.0, 1.0)));
		col *= (0.9 + tile_v * 0.16) * (1.0 - courses * 0.35) * (1.0 - joints * 0.15);
		rough = 0.75;
	} else if (f == 12) {
		float row = floor(wp.y * 85.0);
		float mortar = max(lines(wp.y, 85.0, 0.12), lines(along + mod(row, 2.0) * 0.5 / 40.0, 40.0, 0.07));
		float bv = hash(floor(vec3(along * 40.0 + mod(row, 2.0) * 0.5, row, 3.0)));
		col *= 0.9 + bv * 0.18;
		col = mix(col, vec3(0.72, 0.68, 0.62), mortar * 0.55);
	} else if (f == 13) {
		rough = 0.45;
		spec = 0.5;
		metal = 0.3;
	} else if (f == 14) {
		float slabs = max(lines(wp.x, 9.0, 0.05), lines(wp.z, 9.0, 0.05));
		col *= (0.92 + 0.1 * hash(floor(vec3(wp.x * 9.0, 2.0, wp.z * 9.0)))) * (1.0 - slabs * 0.25);
		col *= 0.95 + 0.08 * c_noise(wp.xz * 3.0);
	} else if (f == 15) {
		float planks = lines(abs(n.y) > 0.5 ? wp.x + wp.z : wp.y, 60.0, 0.1);
		col *= (0.9 + 0.12 * c_noise(vec2(along, wp.y) * vec2(4.0, 60.0))) * (1.0 - planks * 0.3);
	} else if (f == 16) {
		float st = c_noise(vec2(along * 90.0, wp.y * 14.0));
		col *= 0.82 + st * 0.3;
		rough = 1.0;
	} else if (f == 17) {
		col *= 0.88 + 0.14 * sin(along * 260.0) * (1.0 - smoothstep(0.3, 0.8, fwidth(along * 41.0)));
		rough = 0.5;
		metal = 0.2;
	}
	col *= cloud_shadow(wp);
	vec3 lin = pow(col, vec3(2.2));
	ALBEDO = lin;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	if (f == 1) {
		float on = step(0.38, hash(floor(wp * 6.0)));
		float warm = hash(floor(wp * 6.0) + 7.0);
		float lit = smoothstep(0.25, 0.7, night) * on * mix(0.25, 1.0, active);
		vec3 lamp = mix(vec3(1.0, 0.72, 0.38), vec3(1.0, 0.86, 0.62), warm);
		ALBEDO = mix(lin, vec3(0.05, 0.05, 0.06), lit);
		EMISSION = lamp * lit * 2.6;
		ROUGHNESS = 0.12;
		SPECULAR = 0.6;
	} else if (f == 8) {
		float lit = smoothstep(0.2, 0.6, night) * mix(0.2, 1.0, active);
		ALBEDO = mix(lin, vec3(0.05), lit);
		EMISSION = vec3(1.0, 0.80, 0.52) * lit * 3.2;
		ROUGHNESS = 0.1;
		SPECULAR = 0.7;
	} else if (f == 2) {
		float lit = smoothstep(0.2, 0.6, night);
		EMISSION = vec3(1.0, 0.82, 0.52) * lit * 6.0;
	} else if (f == 3) {
		EMISSION = lin * 2.5;
	} else if (f == 4) {
		// process glow (furnaces, burners): flickers while the industry works
		float fl = 0.75 + 0.25 * c_noise(vec2(TIME * 6.0, wp.x * 3.0 + wp.z));
		EMISSION = lin * 6.0 * fl * active;
		ALBEDO = mix(lin, lin * 0.15, active);
	}
}
