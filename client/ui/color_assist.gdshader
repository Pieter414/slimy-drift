shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D view_color : hint_screen_texture, filter_nearest, repeat_disable;
uniform int mode = 0;

// Send part of a hard-to-distinguish hue difference into luminance and
// a second channel. Keep neutrals neutral so UI text stays legible.
void fragment() {
	vec3 c = textureLod(view_color, SCREEN_UV, 0.0).rgb;
	vec3 result = c;
	if (mode == 1) {
		float delta = c.r - c.g;
		result += vec3(0.05, 0.26, 0.55) * delta;
	} else if (mode == 2) {
		float delta = c.g - c.r;
		result += vec3(0.26, 0.05, 0.55) * delta;
	} else if (mode == 3) {
		float delta = c.b - c.g;
		result += vec3(0.55, 0.28, 0.04) * delta;
	} else if (mode == 4) {
		result = (c - 0.5) * 1.34 + 0.5;
	}
	COLOR = vec4(clamp(result, vec3(0.0), vec3(1.0)), 1.0);
}
