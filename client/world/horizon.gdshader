shader_type sky;

uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 glow : source_color;
uniform vec3 disc : source_color;
uniform vec3 direction;
uniform bool night;

float sparkle(vec2 id) {
	vec3 p = fract(vec3(id.xyx) * vec3(.1031, .1030, .0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	float high = smoothstep(-0.04, 0.40, EYEDIR.y);
	float radius = length(EYEDIR - direction);
	vec3 tone = mix(horizon, zenith, high);
	tone = mix(tone, glow, 0.54 * exp(-3.1 * radius));
	float size = night ? .083 : .103;
	tone += glow * .27 * exp(-11.0 * abs(radius - size));
	if (night) {
		vec2 sky_uv = vec2(atan(EYEDIR.x, EYEDIR.z), asin(EYEDIR.y)) * 64.0;
		float star = sparkle(floor(sky_uv));
		float offset = length(fract(sky_uv) - 0.5);
		float intensity = (1.0 - smoothstep(.015, .112, offset)) * step(.966, star);
		tone += disc * intensity * smoothstep(.0, .22, EYEDIR.y);
	}
	tone = mix(tone, disc, 1.0 - smoothstep(size - .001, size, radius));
	if (night && radius < size) {
		vec2 uv = (EYEDIR.xy - direction.xy) / size;
		if (length(uv - vec2(.30, .31)) < .20 || length(uv + vec2(.31, .17)) < .12 ||
				length(uv - vec2(.16, -.46)) < .14) {
			tone = mix(tone, glow, .29);
		}
	}
	COLOR = tone;
}
