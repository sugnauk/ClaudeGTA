shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.6, 0.65, 0.75, 0.35);
void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (1.0 - abs(UV.y - 0.5) * 2.0);
}
