shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://client/render/detail.gdshaderinc"

uniform vec3 shallow : source_color = vec3(0.16, 0.86, 0.83);
uniform vec3 deep : source_color = vec3(0.03, 0.42, 0.67);
uniform vec3 glitter : source_color = vec3(1.0, 0.96, 0.76);
uniform bool magma;
uniform int reflection_quality = 1;
uniform sampler2D detail_map : repeat_enable, filter_linear_mipmap;
varying vec2 ocean;

void vertex() {
	ocean = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Opposing wind and swell. The mesh remains at the original height.
	vec2 uv = ocean * vec2(.031, .081);
	float clock = TIME * (magma ? .24 : 1.);
	vec4 small = texture(detail_map, uv + vec2(.008, -.031) * clock);
	vec3 large = texture(detail_map, uv * .37 + vec2(.014, .009) * clock).rgb;
	vec3 ripple = mix(small.rgb, large, .58);
	float far_mix = smoothstep(12., 260., length(VERTEX));
	float band = sin(ocean.y * .15 + sin(ocean.x * .18) + TIME * .32);
	vec2 slope = ripple.rg + vec2(.047 * band, .038 * sin(ocean.x * .45 + clock));
	NORMAL = detail_normal(NORMAL, VERTEX, uv, slope, mix(.57, .15, far_mix));
	if (magma) {
		// Hot seams radiate while dark plates still catch the horizon.
		vec2 p = ocean * .235 + (large.rg - .5) * .67;
		float lava = sin(p.x + 1.2*sin(p.y + TIME * .39)) + sin(1.5*p.y - .52*p.x + TIME * .40);
		float molten = smoothstep(-1.14, -.65, lava + .46 * (ripple.b - .5));
		vec3 fire = mix(deep, shallow, smoothstep(-1.85, 1.15, lava));
		fire = mix(fire, glitter, smoothstep(1.40, 1.79, lava));
		ALBEDO = mix(vec3(.14, .016, .052), fire * .24, molten);
		EMISSION = fire * molten * (1.02 + 1.17 * smoothstep(.35, 1.76, lava));
		ROUGHNESS = mix(.85, .57, molten);
		AO = mix(small.a, 1., molten);
		SPECULAR = .21;
	} else {
		float depth = .25 + .54 * far_mix + .12 * band + .28 * (ripple.b - .5);
		vec3 scatter = mix(shallow, deep, depth);
		ALBEDO = scatter * .81;
		EMISSION = scatter * .083;
		ROUGHNESS = clamp(.16 + .13 * far_mix + .21 * (ripple.b - .5), .11, .38);
		SPECULAR = .354; // Water's normal-incidence reflectance is about 2%.
	}
	if (reflection_quality == 0) {
		SPECULAR = 0.;
		ROUGHNESS = .85;
	}
}
