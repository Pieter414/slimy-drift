shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix;
global uniform bool realistic_rendering;
uniform float finish_opacity = 1.0;
uniform vec4 belly; // Half track, floor clearance, nose and tail in metres.
uniform vec3 contacts[5]; // XZ and tyre radius, intact wheels only.
uniform int contact_count = 0;
varying vec2 footprint;

void vertex() {
	footprint = VERTEX.xz;
}

// Preserve a soft penumbra in the distance, with much tighter occlusion
// where each wheel meets the ground. The plane already follows road grade.
float contact_occlusion(vec2 p) {
	float clearance = clamp(belly.y, .10, .55);
	vec2 half_size = vec2(belly.x, (belly.w - belly.z) * .5);
	vec2 center = vec2(0., (belly.z + belly.w) * .5);
	vec2 edge = abs(p - center) - half_size + vec2(.14, .17);
	float distance_to_car = length(max(edge, vec2(0.)));
	float shade = (1. - smoothstep(.05, .61 + clearance * .64, distance_to_car)) * (.71 - .55 * clearance);
	float nearest = 1.;
	for (int i = 0; i < contact_count; i++) {
		vec2 d = (p - contacts[i].xy) / max(contacts[i].z, .10);
		nearest = min(nearest, dot(d, d));
	}
	return shade + (1. - shade) * .72 * (1. - smoothstep(.043, .73, nearest));
}

void fragment() {
	vec2 p = abs(UV - vec2(0.5));
	if (realistic_rendering) {
		float border = 1. - smoothstep(.42, .50, max(p.x, p.y));
		ALBEDO = OUTPUT_IS_SRGB ? vec3(.038, .035, .067) : vec3(.003, .003, .006);
		ALPHA = contact_occlusion(footprint) * border * finish_opacity;
	} else {
		float box = length(max((p - vec2(0.19, 0.28)) * vec2(1.0, 1.44), vec2(0.0)));
		ALBEDO = vec3(0.041, 0.041, 0.117);
		ALPHA = 0.54 * finish_opacity * (1.0 - smoothstep(0.05, 0.308, box));
	}
}
