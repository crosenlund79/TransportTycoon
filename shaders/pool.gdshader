shader_type spatial;
// Warm pool of lamplight on the ground: additive, fades in at dusk.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
global uniform float night;
uniform vec4 tint : source_color = vec4(1.0, 0.78, 0.48, 1.0);
uniform float strength = 0.38;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float f = pow(clamp(1.0 - d, 0.0, 1.0), 1.8);
	ALBEDO = tint.rgb * f * strength * smoothstep(0.25, 0.7, night);
}
