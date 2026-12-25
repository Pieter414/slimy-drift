shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://client/world/sky_reflection.gdshaderinc"
#include "res://client/vehicles/glass.gdshaderinc"
#include "res://client/vehicles/panel_fold.gdshaderinc"
#include "res://client/vehicles/finish_fade.gdshaderinc"
#include "res://client/render/detail.gdshaderinc"

global uniform bool realistic_rendering;
uniform sampler2D grain_map : repeat_enable, filter_linear_mipmap;
uniform vec4 paint : source_color = vec4(0.3, 0.6, 1.0, 1.0);
uniform float braking : hint_range(0.0, 1.0) = 0.0;
uniform vec3 signals = vec3(0.0);
uniform vec4 window = vec4(.73, .91, .52, -.19);
uniform vec2 pivot;
uniform float attachment_angle = 0.0;
uniform vec2 hinge;
// Swing angles (left/right) followed by loose part states (hood/bumper).
uniform vec4 panel_state = vec4(0.0);
uniform mat4 hood_pose;
uniform mat4 bumper_pose;
uniform float fork_lift = 0.0;
uniform mat4 prop_pose;
uniform float cloth_phase = 0.0;
uniform int livery = 0;
uniform int sticker = 0;
uniform vec2 sticker_offset = vec2(0.0);
uniform float door_open = 0.0;
uniform int number = 0;
uniform vec3 badge = vec3(0.0, 0.57, 0.45);
varying vec2 glazing;
varying vec4 panel;
varying vec2 finish_uv;

// Approximate the crown of a stamped bonnet and laminated glass with the
// shading normal alone. The low-poly silhouette and door seams stay intact.
vec3 panel_normal(vec3 p, vec3 n, float part, float joint) {
	if (part > 2.5 && part < 3.5) {
		bool side = abs(n.x) > .5;
		vec3 across = side ? vec3(0., 0., 1.) : vec3(1., 0., 0.);
		float u = side ? p.z * .71 : p.x / window.x;
		float v = (p.y - window.y) / window.z - .48;
		vec3 rise = vec3(0., 1., 0.) - n * n.y;
		vec3 curve = across * clamp(u, -1., 1.) * (side ? .22 : .55)
				+ rise * clamp(v, -.52, .52) * .88 / max(length(rise), .17);
		return normalize(n + curve);
	}
	if (part > 1.5 && part < 2.5 && joint >= 0. && joint < 6.5) {
		vec3 bend = vec3(p.x / shell_size.x, p.y - .53, p.z / (p.z < 0. ? shell_size.y : shell_size.z));
		bend.x *= 1. + .57 * smoothstep(.67, 1., abs(bend.x));
		return normalize(n + .207 * (bend - n * dot(bend, n)));
	}
	return n;
}

void vertex() {
	// Keep numbers and wraps anchored in the original sheet metal.
	finish_uv = detail_uv(VERTEX, NORMAL) * 1.45;
	glazing = vec2(abs(NORMAL.x) > 0.5 ? VERTEX.z : VERTEX.x, VERTEX.y);
	panel = vec4(VERTEX, abs(NORMAL.x) > 0.70 ? sign(NORMAL.x) : 0.0);
	if (realistic_rendering && reflection_quality > 0) {
		NORMAL = panel_normal(VERTEX, NORMAL, UV.x, UV.y);
	}
	// Fold the struck corner towards the axle. Posed wheels use joint -1.
	// A low crease and a buckled roof give each direction a distinct profile.
	if (UV.y >= 0. && roof_drop > .0001) {
		VERTEX = fold_panel(VERTEX, NORMAL);
	}
	if (UV.x > 8.5 && (number > 0 || sticker > 0)) {
		VERTEX = vec3(0.0);
	} else if (UV.y > 6.5) {
		float phase = cloth_phase - VERTEX.z * 3.2 + VERTEX.x;
		float wave = smoothstep(0.26, 1.8, abs(VERTEX.z)) * 0.095;
		VERTEX.y += wave * sin(phase);
		NORMAL = normalize(NORMAL + NORMAL.y * wave * cos(phase) * vec3(-1., 0., 3.2));
	} else if (UV.y > 5.5) {
		VERTEX = (prop_pose * vec4(VERTEX, 1.0)).xyz;
		NORMAL = mat3(prop_pose) * NORMAL;
	} else if (UV.y > 4.5) {
		VERTEX.y += fork_lift;
	} else if (UV.y > 2.5) {
		float state = UV.y < 3.5 ? panel_state.z : panel_state.w;
		if (state > 1.5) {
			VERTEX = vec3(0.0);
		} else if (state > 0.5) {
			mat4 pose = UV.y < 3.5 ? hood_pose : bumper_pose;
			VERTEX = (pose * vec4(VERTEX, 1.0)).xyz;
			NORMAL = normalize(mat3(pose) * NORMAL);
		}
	} else if (UV.y > 0.5) {
		vec2 anchor = vec2(UV.y < 1.5 ? -hinge.x : hinge.x, hinge.y);
		float angle = UV.y < 1.5 ? -max(panel_state.x, door_open) : max(panel_state.y, door_open);
		float c = cos(angle);
		float s = sin(angle);
		mat2 turn = mat2(vec2(c, -s), vec2(s, c));
		VERTEX.xz = anchor + turn * (VERTEX.xz - anchor);
		NORMAL.xz = turn * NORMAL.xz;
	} else if (UV.x > 7.5 && UV.x < 8.5) {
		float c = cos(attachment_angle);
		float s = sin(attachment_angle);
		mat2 rotation = mat2(vec2(c, s), vec2(-s, c));
		VERTEX.xy = pivot + rotation * (VERTEX.xy - pivot);
		NORMAL.xy = rotation * NORMAL.xy;
	}
}

// Paint follows the existing shell in model space. Doors have opposite U
// directions so both numbers read correctly without another draw call.
vec3 wrap_color(vec3 base, vec3 p, bool side) {
	vec3 ink = vec3(0.060, 0.054, 0.18);
	vec3 white = vec3(1.0, 0.97, 0.85);
	bool light = dot(base, vec3(0.30, 0.58, 0.12)) > 0.63;
	vec3 trim = light ? ink : white;
	float u = side ? p.y - badge.y : p.x;
	if (livery == 1) {
		float stripe = abs(abs(u) - 0.145);
		base = mix(base, trim, 1.0 - smoothstep(0.08, 0.091, stripe));
	} else if (livery == 2) {
		float grid = mod(floor(u * 5.0) + floor(p.z * 5.0), 2.0);
		base = mix(base, mix(ink, white, grid), 1.0 - smoothstep(0.285, 0.305, abs(u)));
	} else if (livery == 3) {
		float wave = abs(u + 0.136 * sin(p.z * 4.0 - TIME * 1.6));
		vec3 sea = mix(vec3(0.07, 0.29, 0.77), vec3(0.2, 1.0, 0.89), smoothstep(0.02, 0.127, wave));
		base = mix(base, sea, 1.0 - smoothstep(0.144, 0.155, wave));
		base = mix(base, white, 1.0 - smoothstep(0.011, 0.019, abs(wave - 0.175)));
	} else if (livery == 4) {
		float band = fract((p.z - abs(u) * 0.72 - TIME * 0.54) * 1.12);
		base = mix(base, trim, 1.0 - smoothstep(0.11, 0.14, band));
		base = mix(base, vec3(1.0, 0.39, 0.13), 1.0 - smoothstep(0.02, 0.037, abs(band - 0.224)));
	} else if (livery == 5) {
		float channel = abs(abs(u) - 0.218);
		float glow = 0.5 + 0.5 * cos(4.1 * p.z - TIME * 2.0);
		base = mix(base * 0.55, ink, 1.0 - smoothstep(0.07, 0.134, channel));
		base += vec3(0.12, 0.92, 1.0) * (0.24 + glow) * (1.0 - smoothstep(0.02, 0.093, channel));
	} else if (livery == 6) {
		vec3 prism = 0.61 + 0.39 * cos(vec3(0.0, 4.1888, 2.0944) + p.z * 1.84 + u - TIME);
		float stripe = 1.0 - smoothstep(0.05, 0.068, abs(abs(u) - 0.26));
		base = mix(prism, base, 0.16 + 0.77 * stripe);
	} else if (livery == 7) {
		float foil = 0.5 + 0.5 * cos(p.z * 3.1 - u * 3.3 - TIME * 1.61);
		vec3 gold = mix(vec3(0.87, 0.425, 0.037), vec3(1.18, 0.96, 0.49), foil);
		float cut = abs(u) - 0.125 + 0.035 * sin(p.z * 4.0);
		base = mix(base * 0.36, gold, smoothstep(-0.012, 0.006, cut));
		base = mix(base, gold, 1.0 - smoothstep(0.008, 0.023, abs(cut + 0.055)));
	}
	return base;
}

// Slanted, seven-segment race lettering. A stock car needs no decal texture.
float numeral(vec2 q, int digit) {
	const int digits[10] = int[10](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
	int mask = digits[digit];
	vec2 p = vec2(q.x - 0.087 * q.y, abs(q.y));
	int upright = q.y > 0.0 ? (p.x > 0.0 ? 2 : 32) : (p.x > 0.0 ? 4 : 16);
	int crosspiece = p.y < 0.127 ? 64 : (q.y > 0.0 ? 1 : 8);
	float strokes = 1.0;
	if ((mask & upright) != 0) {
		strokes = min(strokes, max(abs(abs(p.x) - 0.118), abs(p.y - 0.127) - 0.091));
	}
	if ((mask & crosspiece) != 0) {
		strokes = min(strokes, max(abs(p.x) - 0.075, abs(p.y - (p.y < 0.127 ? 0.0 : 0.254))));
	}
	return 1.0 - smoothstep(0.032, 0.049, strokes);
}

vec3 door_art(vec3 base, vec2 p) {
	vec3 paper = vec3(1.0, 0.977, 0.87);
	vec3 ink = vec3(0.076, 0.06, 0.21);
	vec3 gold = vec3(1.0, 0.77, 0.08);
	if (number > 0) {
		vec2 q = p + vec2(sticker > 0 ? 0.191 : 0.0, 0.0);
		float radius = number < 10 ? 0.41 : 0.466;
		float d = length(q);
		base = mix(base, ink, 1.0 - smoothstep(radius, radius + 0.018, d));
		base = mix(base, paper, 1.0 - smoothstep(radius - 0.061, radius - 0.043, d));
		float text = numeral(q - vec2(number >= 10 ? 0.189 : 0.0, 0.0), number % 10);
		if (number >= 10) {
			text = max(text, numeral(q + vec2(0.189, 0.0), number / 10));
		}
		base = mix(base, ink, text);
	}
	if (sticker > 0) {
		vec2 q = (p - sticker_offset - vec2(number > 0 ? 0.666 : 0.0, 0.0)) * (number > 0 ? 1.25 : 1.0);
		float r = length(q);
		float a = atan(q.y, q.x + 0.00001);
		float edge;
		vec3 fill = gold;
		if (sticker == 1) {
			float angle = abs(mod(a - 0.94248, 1.25664) - 0.62832);
			edge = r * cos(angle - 1.12) - 0.19;
		} else if (sticker == 2) {
			float side = q.y >= 0.0 ? 1.0 : -1.0;
			float t = abs(q.y);
			edge = max(t - 0.428, abs(q.x * side + 0.117 - 0.71 * t) + 0.49 * t - 0.238);
			fill = vec3(0.13, 0.93, 1.0);
		} else {
			edge = r - 0.324 - 0.093 * sin(a * 5.0);
			fill = mix(gold, vec3(1.0, 0.24, 0.53), smoothstep(0.105, 0.132, r));
		}
		base = mix(base, ink, 1.0 - smoothstep(0.036, 0.054, edge));
		base = mix(base, fill, 1.0 - smoothstep(-0.01, 0.009, edge));
	}
	return base;
}

// One surface handles pigment, lacquer, glass, lamps and machined metal.
void fragment() {
	vec3 base = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float edge = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	float grain_strength = .083;
	ROUGHNESS = 0.77;
	SPECULAR = 0.24;
	if (UV.x > 6.5 && UV.x < 7.5) {
		float luminance = dot(paint.rgb, vec3(0.3, 0.58, 0.12));
		vec3 accent = luminance > 0.61 ? vec3(0.09, 0.135, 0.23) : vec3(0.907, 0.976, 1.0);
		base *= accent;
		ROUGHNESS = realistic_rendering ? .34 : .45;
		grain_strength = .042;
	} else if (UV.x > 5.5 && UV.x < 8.5) {
		// Metal rims and hinges need an environment to reflect. Fall
		// back to a satin finish when reflections have been disabled.
		METALLIC = realistic_rendering && reflection_quality > 0 ? .76 : .24;
		SPECULAR = 0.48;
		ROUGHNESS = realistic_rendering ? .255 : .36;
		grain_strength = .051;
	} else if (UV.x > 8.5) {
		ROUGHNESS = 0.68;
	} else if (UV.x > 3.5) {
		float turn = panel.x < 0. ? signals.y : signals.z;
		float orange = step(.27, COLOR.r - COLOR.b);
		// Keep the innermost strip clear so braking stays legible while
		// hazards are flashing. Custom wheel neon has a negative joint.
		float blink = turn * smoothstep(.32, .59, abs(panel.x) / shell_size.x) * step(-.5, UV.y);
		if (UV.x > 4.5) {
			EMISSION = base * (.48 + signals.x * .27 + 1.5 * braking) + braking * vec3(.26, .025, .012);
		} else {
			EMISSION = base * (.52 + signals.x * (1. - orange) * step(-.5, UV.y) * .89);
		}
		base = mix(base, vec3(1., .51, .063), blink);
		EMISSION = mix(EMISSION, vec3(1.44, .51, .011), blink);
		if (realistic_rendering) {
			ROUGHNESS = .21;
			grain_strength = .025;
			float power = UV.x > 4.5 ? max(signals.x, braking) : signals.x;
			EMISSION *= 1. + .51 * max(blink, power);
		}
	} else if (UV.x > 2.5) {
		// The opaque glass proxy keeps the cockpit, labels and loose doors
		// in the depth buffer. Only Default paints a sky into the glass.
		base *= .59 + .316 * smoothstep(.77, 1.68, glazing.y);
		if (!realistic_rendering) EMISSION = base * (.244 + .249 * edge);
		if (!realistic_rendering && reflection_quality > 0) {
			vec3 reflected = reflect(-VIEW, NORMAL);
			vec3 ray = mat3(INV_VIEW_MATRIX) * reflected;
			float stripe = glazing.x - .55 * (glazing.y - 1.1) + .17 * reflected.x;
			float broad = 1. - smoothstep(.076, .087, abs(stripe + .25));
			float fine = 1. - smoothstep(.014, .021, abs(stripe + .118));
			EMISSION += mirrored_sky(ray) * (.09 + .24 * edge + .057 * broad + .046 * fine);
		}
		ROUGHNESS = 0.24;
		SPECULAR = 0.27;
		float glass_film = 0.;
		if (windshield.x + windshield.y > .01) {
			vec2 pane = vec2(.5 - panel.x / (2. * window.x), (panel.y - window.y) / window.z);
			if (panel.z < window.w && abs(panel.w) < .5) {
				vec4 dirt = glass_marks(pane, .013);
				base = mix(base, dirt.rgb, dirt.a);
				EMISSION *= 1. - dirt.a;
				glass_film = dirt.a;
			} else {
				float dust = scatter(floor(glazing * 16.));
				base = mix(base, vec3(.419, .264, .152), windshield.y * dust * .61);
				glass_film = windshield.y * dust * .61;
			}
		}
		if (realistic_rendering) {
			// A thin metallic solar film catches the HDR sky and the scene
			// reflected in the glass. The upper sun strip has a deeper tint.
			float height = (glazing.y - window.y) / window.z;
			float solar = 1. - .51 * smoothstep(.63, .94, height);
			if (reflection_quality > 0) {
				vec3 tint = OUTPUT_IS_SRGB ? vec3(.35, .48, .61) : vec3(.27, .42, .58);
				base = mix(tint * solar, base, glass_film);
				METALLIC = .89 * (1. - glass_film);
				CLEARCOAT = .79 * (1. - glass_film);
				CLEARCOAT_ROUGHNESS = .071;
			}
			ROUGHNESS = .065 + .58 * glass_film;
			grain_strength = .007 + .14 * glass_film;
		}
	} else if (UV.x > 1.5) {
		base *= paint.rgb;
		if (livery > 0) {
			base = wrap_color(base, panel.xyz, abs(panel.w) > 0.5);
		}
		if (!realistic_rendering) EMISSION = base * 0.09 + vec3(0.09, 0.14, 0.18) * edge;
		if (!realistic_rendering && reflection_quality > 0) {
			vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
			float gloss = reflection_quality == 1 ? .037 : .068;
			EMISSION += mirrored_sky(ray) * (gloss + .117 * edge);
		}
		ROUGHNESS = 0.38;
		SPECULAR = 0.42;
		if (realistic_rendering && UV.y < 6.5) {
			// Weather wets the varnish over wraps and race numbers too.
			float wet = windshield.x;
			METALLIC = .34;
			ROUGHNESS = .197 - .065 * wet;
			CLEARCOAT = reflection_quality > 0 ? .83 + .17 * wet : 0.;
			CLEARCOAT_ROUGHNESS = .147 - .055 * wet;
			grain_strength = .037 - .021 * wet;
		}
	} else if (realistic_rendering && UV.y < -.5) {
		// A negative joint tags wheels, even after one breaks loose.
		ROUGHNESS = .825 - .31 * windshield.x;
		grain_strength = .213;
	}
	if (realistic_rendering) {
		// One packed, mip-filtered read for the entire car. Keep derivative
		// calculations outside the per-part conditions above.
		vec4 grain = texture(grain_map, finish_uv);
		AO = mix(1., grain.a, grain_strength);
		NORMAL = detail_normal(NORMAL, VERTEX, finish_uv, grain.rg, grain_strength);
		ROUGHNESS = clamp(ROUGHNESS + (grain.b - .5) * min(.36, grain_strength * 4.), .06, 1.);
		if (reflection_quality == 0) {
			ROUGHNESS = max(.84, ROUGHNESS);
			METALLIC = 0.;
			SPECULAR = 0.;
		} else {
			SPECULAR = UV.x > 2.5 && UV.x < 3.5 ? .94 : .50;
		}
	}
	if (finish_fade(FRAGCOORD.xy)) discard;
	// Project over the small trim and sponsor stripes as well as the paint.
	if ((number > 0 || sticker > 0) && abs(panel.x) > min(0.65, hinge.x - 0.095)) {
		vec2 door = vec2((badge.x - panel.z) * sign(panel.x), panel.y - badge.y) / badge.z;
		if (abs(door.x) < 1.82 && abs(door.y) < 0.70) {
			base = door_art(base, door);
		}
	}
	ALBEDO = base * (realistic_rendering ? .94 : .81);
}
