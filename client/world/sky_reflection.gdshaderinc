// Reflect each circuit's actual sky palette and sun bearing without a
// screen copy, reflection probe or extra viewport. Also works in split views.
uniform int reflection_quality = 1;
uniform vec3 reflected_zenith : source_color = vec3(.37, .49, .9);
uniform vec3 reflected_horizon : source_color = vec3(1., .89, .84);
uniform vec3 reflected_disc : source_color = vec3(1., .97, .82);
uniform vec3 reflected_sun = vec3(-.695, .175, -.695);

vec3 mirrored_sky(vec3 ray) {
	float high = smoothstep(-.04, .4, ray.y);
	vec3 sky = mix(reflected_horizon, reflected_zenith, high);
	float horizon = smoothstep(-.12, .08, ray.y);
	if (reflection_quality > 1) {
		// Broaden and soften the sun so small facets never flash white.
		float spot = max(dot(ray, reflected_sun), 0.);
		sky += reflected_disc * (.21 * smoothstep(.91, 1., spot) + .36 * smoothstep(.989, 1., spot));
		// Long sweeping cloud bands move over paint as the car yaws.
		float band = abs(ray.y + .19 * ray.x + .12 * ray.z - .37);
		sky = mix(sky, reflected_horizon, .30 * (1. - smoothstep(.016, .088, band)));
	}
	return mix(reflected_zenith * .22, sky, horizon);
}
