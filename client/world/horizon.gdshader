shader_type sky;

uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform vec3 glow : source_color;
uniform vec3 disc : source_color;
uniform vec3 direction;
uniform bool night;
uniform bool aurora;
uniform bool orbital;
#include "res://client/render/skylight.gdshaderinc"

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
		if (aurora) {
			// Long folds of polar light above the ridge, with vertical rays.
			float az = sky_uv.x / 64.0;
			float y = sky_uv.y / 64.0;
			for (int i = 0; i < 2; i++) {
				float u = az + float(i) * 1.73 + y * 0.25;
				float edge = 0.29 + float(i)*.18 + .11*sin(4.0*u + 1.4*sin(3.0*u)) + .035*sin(13.0*u);
				float band = max(0.0, y - edge);
				float rays = .77 + .13*sin(u*54.0) + .10*sin(191.0*u + 3.0*sin(45.0*u));
				float intensity = rays * smoothstep(-.044, .036, y - edge) * exp(-band*8.0);
				vec3 lights = mix(vec3(.035, .93, .62), vec3(.56, .16, .85), smoothstep(0., .21, band));
				tone = mix(tone, lights, intensity * .85);
			}
		}
		float star = sparkle(floor(sky_uv));
		float offset = length(fract(sky_uv) - 0.5);
		float intensity = (1.0 - smoothstep(.015, .112, offset)) * step(.966, star);
		tone += disc * intensity * (orbital ? 1. : smoothstep(.0, .22, EYEDIR.y));
		if (orbital) {
			float band = EYEDIR.x * .33 + EYEDIR.y * .78 - EYEDIR.z * .43;
			vec2 cloud_uv = sky_uv * .19;
			vec2 cell = floor(cloud_uv);
			vec2 fade = smoothstep(vec2(0.), vec2(1.), fract(cloud_uv));
			float cloud = mix(
				mix(sparkle(cell), sparkle(cell + vec2(1., 0.)), fade.x),
				mix(sparkle(cell + vec2(0., 1.)), sparkle(cell + vec2(1.)), fade.x),
				fade.y);
			float dust = exp(-7.0 * abs(band));
			tone += vec3(.10,.03,.15) * dust * (.3 + .7 * cloud);
			tone += vec3(.22,.64,.94) * dust * step(.67, cloud) * intensity;
		}
	}
	tone = mix(tone, disc, 1.0 - smoothstep(size - .001, size, radius));
	if (night && radius < size) {
		vec2 uv = (EYEDIR.xy - direction.xy) / size;
		if (length(uv - vec2(.30, .31)) < .20 || length(uv + vec2(.31, .17)) < .12 ||
				length(uv - vec2(.16, -.46)) < .14) {
			tone = mix(tone, glow, .29);
		}
	}
	COLOR = image_lighting ? radiance(EYEDIR, tone, AT_CUBEMAP_PASS) : tone;
}
