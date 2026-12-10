shader_type spatial;
// MultiMesh vehicles. INSTANCE_CUSTOM.rgb = livery tint for vertices flagged 4,
// INSTANCE_CUSTOM.a = 1 when lights are on. Flag 2 = head/tail lamps, 3 = glow.
global uniform float night;
varying float v_flag;
varying vec4 v_custom;

void vertex() {
	v_flag = UV.x;
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 col = pow(COLOR.rgb, vec3(2.2));
	if (v_flag > 3.5 && v_flag < 4.5) {
		col *= v_custom.rgb * 1.6;
	}
	ALBEDO = col;
	ROUGHNESS = 0.55;
	METALLIC = 0.1;
	if (v_flag > 1.5 && v_flag < 2.5) {
		float lit = max(smoothstep(0.2, 0.55, night), 0.0);
		EMISSION = col * (0.3 + lit * 5.0);
	} else if (v_flag > 2.5 && v_flag < 3.5) {
		EMISSION = col * 2.0;
	}
}
