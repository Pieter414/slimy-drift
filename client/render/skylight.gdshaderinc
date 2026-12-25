// A latitude / longitude HDR panorama drives the diffuse and GGX
// convolutions. Match its sun to the map without moving the horizon.
uniform bool image_lighting;
uniform bool outdoors;
uniform sampler2D light_probe : filter_linear, repeat_enable;

vec3 radiance(vec3 ray, vec3 painted, bool cube) {
	vec2 bearing = normalize(direction.xz);
	float azimuth = atan(dot(ray.xz, vec2(-bearing.y, bearing.x)), dot(ray.xz, bearing));
	float elevation = asin(clamp(ray.y, -1.0, 1.0));
	float altitude = asin(direction.y);
	// Compress the angular offset into the upper hemisphere only.
	elevation += (0.33 - altitude) * smoothstep(0., altitude, elevation) *
			(1. - smoothstep(altitude, 1.57, elevation));
	vec2 uv = vec2(0.5 + azimuth / TAU, clamp(0.5 - elevation / PI, .002, .998));
	vec3 light = textureLod(light_probe, uv, 0.).rgb;
	vec3 palette = mix(horizon, zenith, smoothstep(-.05, .75, ray.y));
	light *= mix(vec3(1.), palette, night ? .41 : .52);
	float alignment = max(0., dot(ray, direction));
	if (cube) {
		// The lower hemisphere carries the road bounce and lava. A little
		// of the original sky keeps the aurora and neon in mirror finishes.
		return light + painted * (.28 * smoothstep(-.14, .15, ray.y));
	}
	// Leave the authored stars, aurora folds, moon and orbital dust intact.
	// Outdoor daytime maps pick up the panorama's broad cloud patterns.
	float cloud = outdoors && !night ? .19 * smoothstep(.05, .25, ray.y) : .0;
	vec3 result = mix(painted, light, cloud);
	float highlight = smoothstep(.987, .997, alignment);
	return result * (1. + highlight * (night ? .48 : 1.18));
}
