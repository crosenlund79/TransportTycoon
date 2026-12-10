shader_type spatial;
// MultiMesh vehicles and dynamic props. INSTANCE_CUSTOM.rgb = livery tint for
// vertices flagged 4; flag 7 takes its colour entirely from INSTANCE_CUSTOM
// (signal lamps). Flag 2 = head/tail lamps (lit at night), 3 = glow, 5 = glass.
global uniform float night;
varying float v_flag;
varying vec4 v_custom;

void vertex() {
	v_flag = UV.x;
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.7;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	if (v_flag > 3.5 && v_flag < 4.5) {
		col *= v_custom.rgb * 1.6;
		ROUGHNESS = 0.35;
	}
	ALBEDO = col;
	float lit = smoothstep(0.2, 0.55, night);
	if (v_flag > 1.5 && v_flag < 2.5) {
		EMISSION = col * (0.25 + lit * 6.0) * v_custom.a;
	} else if (v_flag > 2.5 && v_flag < 3.5) {
		EMISSION = col * 2.0;
	} else if (v_flag > 4.5 && v_flag < 5.5) {
		ROUGHNESS = 0.08;
		METALLIC = 0.4;
		EMISSION = vec3(1.0, 0.8, 0.5) * lit * 0.6 * v_custom.a;
	} else if (v_flag > 6.5 && v_flag < 7.5) {
		ALBEDO = v_custom.rgb * 0.3;
		EMISSION = v_custom.rgb * (2.5 + lit * 2.0);
	}
}
