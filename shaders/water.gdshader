shader_type spatial;
// River water: depth-tinted colour from the depth buffer, soft foam along the
// banks, layered animated ripples, sky reflection and moonlit/sunlit glints.
render_mode cull_disabled, depth_draw_always, specular_schlick_ggx;
#include "res://shaders/common.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ripple_grad(vec2 p, float t) {
	float e = 0.05;
	float h0 = c_noise(p + vec2(t * 0.35, t * 0.12)) + 0.5 * c_noise(p * 2.3 - vec2(t * 0.2, t * 0.4));
	float hx = c_noise(p + vec2(e, 0) + vec2(t * 0.35, t * 0.12)) + 0.5 * c_noise((p + vec2(e, 0)) * 2.3 - vec2(t * 0.2, t * 0.4));
	float hz = c_noise(p + vec2(0, e) + vec2(t * 0.35, t * 0.12)) + 0.5 * c_noise((p + vec2(0, e)) * 2.3 - vec2(t * 0.2, t * 0.4));
	return vec2(hx - h0, hz - h0) / e;
}

void fragment() {
	vec2 p = v_wpos.xz;
	float t = wind_time;
	vec2 gr = ripple_grad(p * 2.2, t) * 0.08 + ripple_grad(p * 7.0, t * 1.6) * 0.035;
	vec3 n = normalize(vec3(-gr.x, 1.0, -gr.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Water depth below the surface from the depth buffer.
	float d_raw = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, d_raw, 1.0);
	vec4 vpos = INV_PROJECTION_MATRIX * ndc;
	vpos.xyz /= vpos.w;
	float depth = clamp(-vpos.z - (-VERTEX.z), 0.0, 4.0);
	float shallow = 1.0 - smoothstep(0.0, 0.55, depth);

	vec3 deep_c = vec3(0.04, 0.17, 0.22);
	vec3 shallow_c = vec3(0.16, 0.40, 0.38);
	vec3 col = mix(deep_c, shallow_c, shallow);
	// Refraction of the river bed in the shallows.
	vec3 bed = texture(screen_tex, SCREEN_UV + gr * 0.004).rgb;
	col = mix(col, bed * vec3(0.55, 0.75, 0.75), shallow * 0.55);

	// Foam where the water meets the bank, broken up by noise.
	float foam_line = 1.0 - smoothstep(0.0, 0.07, depth);
	float foam_n = smoothstep(0.45, 0.8, c_noise(p * 9.0 + vec2(t * 0.6, -t * 0.3)));
	float foam = clamp(foam_line * (0.55 + foam_n * 0.6), 0.0, 1.0);
	// Streaks drifting with the current.
	float streak = smoothstep(0.72, 0.9, c_noise(vec2(p.x * 1.6 + t * 0.25, p.y * 6.0)));
	foam = max(foam, streak * 0.18 * (1.0 - shallow));
	col = mix(col, vec3(0.86, 0.90, 0.90) * mix(1.0, 0.25, night), foam);
	col *= cloud_shadow(v_wpos);

	ALBEDO = col;
	ROUGHNESS = mix(0.05, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.6;
	ALPHA = clamp(0.80 + depth * 0.25, 0.80, 0.97);
}
