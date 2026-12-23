shader_type spatial;
render_mode unshaded;
uniform float clock;
global uniform bool realistic_rendering;

// Keep each block together on its ballistic path by deriving the phase
// from its box center. The normalised phase repeats in a third of a second.
void vertex() {
	float slot = round(VERTEX.z * 17.0);
	float t = fract(slot / 17.0 + clock * 2.9);
	VERTEX.x += sign(VERTEX.x) * t * (0.32 + 0.23 * cos(slot));
	VERTEX.z += t * 1.9;
	VERTEX.y *= 4.0 * t * (1.0 - t);
}

void fragment() {
	ALBEDO = realistic_rendering && !OUTPUT_IS_SRGB ? pow(COLOR.rgb, vec3(2.2)) : COLOR.rgb;
}
