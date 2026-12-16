// Keep solid surfaces and their shadows in the opaque pass on mobile and
// Web. Matching screen-space coverage also hides the wheels behind panels.
uniform float finish_opacity = 1.0;

bool finish_fade(vec2 pixel) {
	return finish_opacity < 1.0 &&
		fract(52.982 * fract(dot(floor(pixel), vec2(.06711, .00584)))) > finish_opacity;
}
