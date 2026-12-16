shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix;
uniform float finish_opacity = 1.0;

void fragment() {
	vec2 p = abs(UV - vec2(0.5));
	float box = length(max((p - vec2(0.19, 0.28)) * vec2(1.0, 1.44), vec2(0.0)));
	ALBEDO = vec3(0.041, 0.041, 0.117);
	ALPHA = 0.54 * finish_opacity * (1.0 - smoothstep(0.05, 0.308, box));
}
