shader_type spatial;
// Trees, hedges and ground dressing. Vertex colour carries the baked
// light/dark faceting; INSTANCE_CUSTOM.rgb tints each tree (MultiMesh only).
// UV.x = 6 marks swaying foliage, UV.y its height factor.
render_mode cull_back;
#include "res://shaders/common.gdshaderinc"
uniform bool instanced = true;
uniform float sway_strength = 1.0;
varying vec3 v_tint;
varying vec3 v_wpos;
varying float v_flag;

void vertex() {
	v_flag = UV.x;
	v_tint = instanced ? INSTANCE_CUSTOM.rgb : vec3(1.0);
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (v_flag > 5.5) {
		float ph = instanced ? origin.x * 0.7 + origin.z * 0.9 : wp.x * 0.8 + wp.z * 0.6;
		float gust = 0.6 + 0.4 * sin(wind_time * 0.35 + wp.x * 0.05);
		float s = sin(wind_time * 1.6 + ph) * 0.025 * max(VERTEX.y, 0.0) * gust * sway_strength;
		VERTEX.x += s;
		VERTEX.z += s * 0.6;
	}
	v_wpos = wp;
}

void fragment() {
	vec3 col = pow(COLOR.rgb * v_tint, vec3(2.2));
	col *= cloud_shadow(v_wpos);
	ALBEDO = col;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	if (v_flag > 5.5) {
		BACKLIGHT = col * 0.6;
	}
}
