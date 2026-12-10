shader_type spatial;
// Headlight beams and light pools: additive, only visible at night.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
global uniform float night;
uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.65, 1.0);
uniform float strength = 0.35;
void fragment() {
	float edge = 1.0 - smoothstep(0.0, 1.0, length(UV - vec2(0.5, 0.0)) * 1.25);
	float fade = 1.0 - UV.y;
	ALBEDO = tint.rgb * edge * fade * strength * smoothstep(0.25, 0.65, night);
}
