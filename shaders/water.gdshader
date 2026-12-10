shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float wind_time;
varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_wpos.xz;
	float t = wind_time;
	vec3 n1 = vec3(sin(p.x * 3.1 + t * 1.3) * 0.5 + sin(p.y * 2.3 - t * 0.9) * 0.4, 1.0,
		cos(p.y * 3.7 + t * 1.1) * 0.5 + cos((p.x + p.y) * 2.1 + t) * 0.3);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n1 * vec3(0.12, 1.0, 0.12)), 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 deep = vec3(0.07, 0.24, 0.32);
	vec3 shallow = vec3(0.18, 0.45, 0.48);
	ALBEDO = mix(deep, shallow, 0.35 + fres * 0.5);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	ALPHA = 0.86;
}
