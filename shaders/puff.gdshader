shader_type spatial;
// Smoke and steam puffs: camera-facing quads, colour and alpha per instance.
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
global uniform float night;
varying vec4 v_col;
void vertex() {
	v_col = INSTANCE_CUSTOM;
	float s = length(MODEL_MATRIX[0].xyz);
	mat4 bb = mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
}
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = smoothstep(1.0, 0.1, d);
	ALBEDO = v_col.rgb * mix(1.0, 0.25, night);
	ALPHA = a * v_col.a;
}
