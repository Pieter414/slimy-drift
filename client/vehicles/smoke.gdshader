shader_type spatial;
render_mode unshaded, depth_draw_never;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = COLOR.rgb * (0.8 + 0.19 * facing);
	ALPHA = COLOR.a * smoothstep(0.12, 0.95, facing);
}
