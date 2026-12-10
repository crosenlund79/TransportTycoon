shader_type spatial;
// MultiMesh vehicles and dynamic props. INSTANCE_CUSTOM.rgb = livery tint for
// vertices flagged 4; flag 7 takes its colour entirely from INSTANCE_CUSTOM
// (signal lamps). Flag 2 = head/tail lamps (lit at night), 3 = glow, 5 = glass,
// 8 = bright steel (rods, tyres, buffers), 9 = brass and lining.
#include "res://shaders/common.gdshaderinc"

varying float v_flag;
varying vec4 v_custom;
varying vec3 v_wpos;

void vertex() {
	v_flag = UV.x;
	v_custom = INSTANCE_CUSTOM;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	float shade = cloud_shadow(v_wpos);
	ROUGHNESS = 0.7;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	int f = int(v_flag + 0.5);
	if (f == 4) {
		col *= v_custom.rgb * 1.6;
		ROUGHNESS = 0.28;
		SPECULAR = 0.55;
		CLEARCOAT = 0.3;
		CLEARCOAT_ROUGHNESS = 0.2;
	} else if (f == 8) {
		ROUGHNESS = 0.3;
		METALLIC = 0.85;
		SPECULAR = 0.6;
	} else if (f == 9) {
		ROUGHNESS = 0.32;
		METALLIC = 0.9;
		SPECULAR = 0.6;
	}
	ALBEDO = col * shade;
	float lit = smoothstep(0.2, 0.55, night);
	if (f == 2) {
		EMISSION = col * (0.25 + lit * 6.0) * v_custom.a;
	} else if (f == 3) {
		EMISSION = col * 2.0;
	} else if (f == 5) {
		ROUGHNESS = 0.06;
		METALLIC = 0.4;
		SPECULAR = 0.7;
		EMISSION = vec3(1.0, 0.8, 0.5) * lit * 0.6 * v_custom.a;
	} else if (f == 7) {
		ALBEDO = v_custom.rgb * 0.3;
		EMISSION = v_custom.rgb * (2.5 + lit * 2.0);
	}
}
