shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(0.3, 1.0, 0.4, 0.45);
void fragment() {
	ALBEDO = color.rgb * (0.85 + 0.15 * sin(TIME * 5.0));
	ALPHA = color.a;
}
