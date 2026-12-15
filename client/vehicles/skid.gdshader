shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform float now;
uniform vec4 ink : source_color = vec4(0.045, 0.041, 0.1, 1.0);
varying float rubber;

void vertex() {
	float age = max(now - INSTANCE_CUSTOM.x, 0.0);
	rubber = INSTANCE_CUSTOM.y * (1.0 - smoothstep(0.42, 1.68, age));
}

void fragment() {
	ALBEDO = ink.rgb;
	float edge = smoothstep(0.0, 0.09, min(UV.x, 1.0 - UV.x));
	float grooves = 0.89 + 0.11 * cos(UV.x * 31.416);
	ALPHA = rubber * edge * grooves;
}
