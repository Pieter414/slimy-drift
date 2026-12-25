#include "res://client/world/sky_reflection.gdshaderinc"

// U is lateral distance from the racing line, V follows the lap. Painting
// directly on the road avoids depth fighting over crests and bends.
uniform bool breaking = false;
// A positive V marks a missing deck. A negative V marks a warning.
uniform float faults[8];
uniform float half_width;
uniform float lane_ratio = 1.0;
uniform float lap_length;
uniform vec3 asphalt : source_color;
uniform vec3 curb : source_color;
uniform bool desert;
uniform bool night;
uniform bool expressway;
uniform bool two_way;
uniform int particle_level = 2;
uniform vec2 precipitation = vec2(0.0); // Rain and snow, as fractions of full cover.
varying vec2 ground_position;

float grain(vec2 id) {
	vec3 p = fract(vec3(id.xyx) * .1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	ground_position = VERTEX.xz;
}

// Low-contrast frozen streaks, a grazing reflection, and occasional ice crystals.
vec3 frost(vec3 paint, float fade, vec2 uv) {
	vec2 swept = vec2(uv.x + sin(uv.y * .083) * .36, uv.y);
	float sheet = sin(swept.x * 2.7 + swept.y * .13);
	float streak = smoothstep(.62, .99, sheet) * grain(floor(swept * vec2(9., .085)));
	float sheen = .14 + .096 * sheet + streak * .15;
	vec3 cool = night ? vec3(.40, .65, .88) : vec3(.56, .85, .96);
#ifdef REALISTIC_ROAD
	// Sky radiance supplies the highlights. Retain the colour and the
	// traces of swept frost in the diffuse layer below the ice.
	sheen *= .53;
	if (!OUTPUT_IS_SRGB) cool *= cool;
#endif
	if (particle_level == 0) return mix(paint, cool, sheen);
	vec2 cell = uv / 1.45;
	float seed = grain(floor(cell));
	vec2 offset = abs(fract(cell) - vec2(.35, .5) - vec2(.35 * fract(seed * 44.), .27 * sin(seed * 78.)));
	float fleck = max(0., 1. - min(offset.x + offset.y * 5., offset.y + offset.x * 5.) * 6.);
	fleck *= step(.95 - float(particle_level) * .08, seed) * smoothstep(.55, 1., sin(seed * 320. + TIME * 2.6));
	return mix(paint, cool, sheen) + fleck * fade * vec3(.56, .72, .89);
}

void fragment() {
	float edge = half_width - abs(UV.x);
	float pixel = clamp(fwidth(UV.x), .015, .2);
	float along_pixel = max(fwidth(UV.y), .018);
	float fade = 1.0 - smoothstep(11., 50., length(ground_position - CAMERA_POSITION_WORLD.xz));
	float fine = grain(floor(ground_position * 19.));
	float coarse = grain(floor(ground_position * 1.85));
	vec3 paint = asphalt;
	bool launch = UV2.y >= 0.;
	bool landing = UV2.y <= -3.;
	if (launch) {
		// Three wide chevrons climb the ramp. A continuous stripe marks the cut.
		float arrow = fract(UV2.y * .5 + abs(UV.x) * .13);
		paint = vec3(.15, .13, .29);
		if (arrow > .39) paint = vec3(1., .34, .065);
		if (arrow > .72 || edge < 1.24 || UV2.y > 5.72) paint = vec3(1., .85, .16);
	} else if (landing) {
		// The far bank has a mint runway and a white, foreshortened target.
		float distance_on_deck = (-UV2.y - 3.) * 2.8;
		float radius = length(vec2(UV.x, (distance_on_deck - 7.) * .56));
		paint = vec3(.05, .38, .43);
		if (radius < 3.5 || edge < 1.25 || distance_on_deck < 1.4) paint = vec3(.11, .94, .73);
		if (abs(radius - 2.75) < .29 || radius < .9 || distance_on_deck < .58) paint = vec3(.94, 1., .94);
	} else if (UV2.y > -1.5) {
		float board = floor(UV.y);
		// A narrow plank joint becomes subpixel well before the next bend.
		float joint = abs(fract(UV.y + .5) - .5);
		float seam = 1.0 - smoothstep(.0, .025 + along_pixel * .65, joint);
		seam *= min(1.0, .058 / along_pixel);
		paint = vec3(.65, .438, .348) * (.94 + .10 * grain(vec2(board, 1.0)) - .35 * seam * fade);
		paint = mix(paint, frost(paint, fade, UV), .48);
	} else {
		paint = frost(paint, fade, UV);
		float rubber = abs(abs(UV.x + UV2.x * 2.3 - sin(UV.y * .075)) - .86);
		float wear = smoothstep(.16, .27, abs(UV2.x));
		paint *= 1.0 - wear * .22 * (1. - smoothstep(.08, .18 + pixel, rubber));
	}
	paint *= 1.0 - .23 * (1.0 - smoothstep(.7, 2.6, edge));
	if (!launch && !landing && (precipitation.x > 0.0 || precipitation.y > 0.0)) {
		// Keep hazard markings and lane paint clear in every phase.
		paint *= 1. - .31 * precipitation.x;
		float drift = .18 + .56 * (1. - smoothstep(.12, 2.8, edge - coarse));
		float tracks = 1. - .51 * (1. - smoothstep(.15, .41 + pixel, abs(abs(UV.x) - .96)));
		paint = mix(paint, vec3(.83, .94, 1.), precipitation.y * tracks * drift);
	}
#ifndef REALISTIC_ROAD
	if (reflection_quality > 0 && !launch && !landing) {
		float grazed = pow(1. - clamp(dot(VIEW, NORMAL), 0., 1.), 3.);
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float pool = .55 + .18 * sin(UV.y * .43 + UV.x * 1.24) + .27 * coarse;
		float gloss = (reflection_quality == 1 ? .14 : .215) + .57 * precipitation.x * pool;
		float coating = (UV2.y > -1.5 ? .47 : 1.) * (1. - .78 * precipitation.y);
		paint = mix(paint, mirrored_sky(ray), grazed * gloss * coating);
	}
#endif
	if (night) {
		float side = UV.x > 0.0 ? 0.0 : 11.2;
		float along = mod(UV.y + side + 11.2, 22.4) - 11.2;
		vec3 lamp = vec3(.45, .19, .01);
		if (expressway) {
			lamp = mix(vec3(.92, .08, .38), vec3(.05, .66, .90), step(0., UV.x));
			if (!launch && !landing) {
				float lit = .13 + .06 * sin(UV.y * .3 + sin(UV.x * 6.) * 3.);
				paint += lamp * lit * (1. - smoothstep(.6, 4.5, edge));
			}
		}
		paint += lamp * (1.0 - smoothstep(0., 5., length(vec2(along, edge))));
	}
	if (two_way && !launch && !landing && UV.y > 4.0 && UV.y < lap_length - 4.0) {
		// Oncoming traffic. Amber twin lines, opposing lane arrows.
		float line = abs(abs(UV.x) - .18);
		float lane = abs(abs(UV.x) - half_width * .48);
		float arrow = abs(mod(UV.y * sign(UV.x) + lane * 1.2, 19.6) - 9.8);
		paint = mix(paint, vec3(1., .68, .07), 1. - smoothstep(.09 - pixel, .09 + pixel, line));
		paint = mix(paint, vec3(.93, .95, .91), .78 * (1. - smoothstep(.14 - pixel, .14 + pixel, arrow)) * (1. - smoothstep(.58, .66, lane)));
	} else if (!launch && !landing && UV.y > 4.0 && UV.y < lap_length - 31.0 && mod(UV.y, 8.0) < 3.25) {
		float x = desert ? abs(abs(UV.x) - .19) : abs(UV.x);
		vec3 center = desert ? vec3(1., .76, .15) : vec3(.88, .88, .91);
		paint = mix(paint, center, 1.0 - smoothstep(.115 - pixel, .115 + pixel, x));
	}
	vec3 white = vec3(.96, .94, .89);
	paint = mix(paint, white, 1. - smoothstep(.08 - pixel, .08 + pixel, abs(edge - .78)));
	vec3 block = mod(UV.y, 4.) < 2. ? curb : white;
	paint = mix(paint, block, 1. - smoothstep(.54 - pixel, .54 + pixel, edge));
	if (lane_ratio < 1.) {
		// The red hatch is playable run-off. Keep it distinct from the
		// ice and the yellow takeoff arrows, even in fog and snow.
		float margin = abs(UV.x) - half_width * lane_ratio;
		float chevron = mod(UV.y - margin, 1.9);
		float band = 1. - smoothstep(.34 - pixel, .34 + pixel, abs(chevron - .95));
		vec3 stripe = mix(vec3(.25, .045, .12), vec3(1., .18, .21), mix(.4, band, fade));
		paint = mix(paint, stripe, smoothstep(-pixel, pixel, margin));
		paint = mix(paint, white, 1. - smoothstep(.075 - pixel, .075 + pixel, abs(margin)));
	}
	paint += ((fine - .5) * .031 + (coarse - .5) * .012) * fade;
#ifdef REALISTIC_ROAD
	// Sample before a broken bridge can discard a fragment. Using metres
	// along the course keeps aggregate and wet wheel tracks aligned on hills.
	vec2 grain_uv = UV / 4.8;
	vec4 aggregate = texture(detail_map, grain_uv);
	vec3 pools = texture(detail_map, UV * vec2(.096, .054)).rgb;
	float moisture = smoothstep(.25, .77, pools.b);
	float tires = 1. - smoothstep(.12, .46, abs(abs(UV.x) - .86));
	float wet = precipitation.x * (.47 + .53 * moisture);
	float snow = precipitation.y * (1. - .45 * tires);
	float grit = aggregate.b - .5;
	// The curb, paint and jump cues are matte even in freezing rain.
	bool marker = launch || landing || edge < .88 || abs(UV.x) > half_width * lane_ratio
			|| min(paint.r, min(paint.g, paint.b)) > .67;
	float rough = UV2.y > -1.5 ? .56 : (night ? .45 : .42) - .05 * tires;
	rough = mix(rough + grit * .38, .18 + .15 * (1. - moisture), wet);
	rough = mix(rough, .86, snow);
	ROUGHNESS = marker ? .76 : clamp(rough, .19, .93);
	SPECULAR = marker ? .17 : .36;
	if (reflection_quality == 0) {
		SPECULAR = 0.;
		ROUGHNESS = .88;
	}
	float grit_scale = marker ? .09 : .27 * (1. - .72 * wet);
	AO = mix(1., aggregate.a, grit_scale * fade * (1. - snow));
	vec2 xy = mix(aggregate.rg, pools.rg, .13 + .35 * wet);
	NORMAL = detail_normal(NORMAL, VERTEX, grain_uv, xy, grit_scale * fade);
	paint *= 1. + grit * .39 * fade;
#endif
	if (breaking) {
		for (int i = 0; i < 8; i++) {
			float span = faults[i];
			if (span == 0. || abs(UV.y - abs(span)) >= 5.6) continue;
			if (span > 0.) discard;
			float fault = abs(fract(UV.x * .08 + sin(UV.y * 2.7) * .08 + UV.y * .22) - .5);
			paint = mix(paint, vec3(.84, .087, .11), .63);
			paint = mix(paint, vec3(.085, .045, .1), 1. - smoothstep(.028, .06, fault));
#ifdef REALISTIC_ROAD
			ROUGHNESS = .85;
#endif
		}
	}
	ALBEDO = paint;
	EMISSION = (launch || landing) ? paint * .26 : vec3(0.);
	if (expressway) EMISSION += paint * .16;
#ifndef REALISTIC_ROAD
	ROUGHNESS = 1.0;
#endif
}
