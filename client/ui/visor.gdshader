shader_type canvas_item;
render_mode unshaded;

// A tiny patch of asphalt and a glimpse of the hood. The surrounding
// mask stays opaque, including the side of an ultrawide viewport.
void fragment() {
	vec2 delta = (UV - vec2(.5, .61)) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float d = length(delta * vec2(.78, 1.22));
	float mask = smoothstep(.078, .157, d);
	float rim = 1.0 - smoothstep(.0, .004, abs(d - .158));
	vec3 stripe = mix(vec3(.080, .054, .15), vec3(.115, .084, .21), step(.5, fract((delta.x - delta.y) * 8.)));
	COLOR = vec4(mix(stripe, vec3(.68, .48, .91), rim * .55), .15 + .85 * mask);
}
