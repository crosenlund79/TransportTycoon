shader_type spatial;
// Static world objects: vertex colours plus per-vertex flags in UV.x
// 0 plain, 1 window (lit at night, some randomly dark), 2 street/vehicle lamp (lit at night),
// 3 always glowing, 6 foliage (wind sway).
global uniform float night;
global uniform float wind_time;
varying float v_flag;
varying vec3 v_wpos;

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
}

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = col;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	if (v_flag > 0.5 && v_flag < 1.5) {
		float on = step(0.35, hash(floor(v_wpos * 6.0)));
		float lit = smoothstep(0.25, 0.7, night) * on;
		ALBEDO = mix(col, vec3(0.08, 0.08, 0.1), lit);
		EMISSION = vec3(1.0, 0.78, 0.45) * lit * 2.2;
		ROUGHNESS = 0.2;
	} else if (v_flag > 1.5 && v_flag < 2.5) {
		float lit = smoothstep(0.2, 0.6, night);
		EMISSION = vec3(1.0, 0.85, 0.55) * lit * 4.0;
	} else if (v_flag > 2.5 && v_flag < 3.5) {
		EMISSION = col * 2.5;
	}
}
