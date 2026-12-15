shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Recycle a fixed, seeded batch inside a volume centred on each camera.
// No screen reads, particle simulation or separate pass for a second player.
uniform int previous;
uniform int phase;
uniform float transition;
uniform float seconds;
uniform vec4 gust; // XZ displacement in metres, then the current XZ wind.
varying flat vec4 tint;
varying flat int kind;

const int RAIN = 1;
const int SNOW = 2;
const int WIND = 4;
const int LEAF = 5;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float change = transition - mix(.07, .93, seed.w);
	kind = change < 0. ? previous : phase;
	float fade = smoothstep(.0, .07, abs(change));
	float speed = mix(.78, 1.25, seed.x);
	float clock = seconds * speed;
	float turn = seed.y * 6.28318;
	vec3 offset = MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD;
	vec3 direction = vec3(0., -1., 0.);
	vec2 size = vec2(0.);
	tint = vec4(0.);
	if (kind == RAIN) {
		direction = vec3(5., -29., 2.2);
		offset += direction * clock;
		size = vec2(.63 * speed, mix(.018, .032, seed.z));
		tint = vec4(.81, .93, 1., .54);
	} else if (kind == SNOW) {
		offset += vec3(1.31, -2.92, .18) * clock;
		offset.x += .61 * sin(turn + clock * 1.8);
		offset.z += .55 * cos(turn + clock);
		size = vec2(mix(.05, .17, seed.z));
		turn += clock * 1.8;
		tint = vec4(.98, 1., 1., .88);
	} else if (kind == WIND && seed.z < .26) {
		offset.xz += gust.xy * speed;
		offset.y += 1.3 * sin(clock * 1.8 + turn);
		direction = vec3(gust.z, .15 * cos(turn + clock * 1.8), gust.w);
		if (seed.z < .17) {
			kind = LEAF;
			turn += clock * 6.;
			size = vec2(.25, mix(.03, .14, abs(cos(turn)))) * speed;
			tint = mix(vec4(.92, .46, .16, .90), vec4(1., .96, .52, .90), seed.y);
		} else {
			size = vec2(2.2, .19) * speed;
			tint = vec4(1., .99, .86, .56 * smoothstep(.05, 1.4, length(gust.zw)));
		}
	}
	vec3 extent = vec3(40., 20., 40.);
	offset = mod(offset + extent * .5, extent) - .5 * extent;
	vec3 eye = mat3(VIEW_MATRIX) * offset;
	vec2 tangent = vec2(cos(turn), sin(turn));
	if (kind == RAIN || kind == WIND) {
		vec3 axis = mat3(VIEW_MATRIX) * normalize(direction);
		vec2 along = axis.xy - eye.xy * axis.z / min(-1., eye.z);
		float span = max(length(along), .001);
		tangent = along / span;
		size.x *= min(span, 1.15);
	}
	vec2 v = VERTEX.xy * size;
	VERTEX = vec3(tangent * v.x + vec2(-tangent.y, tangent.x) * v.y, 0.);
	MODELVIEW_MATRIX = mat4(
		vec4(1., 0., 0., 0.), vec4(0., 1., 0., 0.), vec4(0., 0., 1., 0.), vec4(eye, 1.)
	);
	float distance_to_eye = length(offset);
	fade *= smoothstep(1.6, 3.8, distance_to_eye) * (1. - smoothstep(14., 20., distance_to_eye));
	tint.a *= fade * (1. - smoothstep(7., 10., abs(offset.y)));
}

void fragment() {
	vec2 p = abs(UV * 2. - 1.);
	float alpha = tint.a;
	if (kind == RAIN) {
		alpha *= (1. - smoothstep(.25, 1., p.y)) * (1. - p.x * p.x);
	} else if (kind == SNOW) {
		float hex = max(p.x, dot(p, vec2(.5, .866)));
		alpha *= 1. - smoothstep(.71, 1., hex);
	} else if (kind == LEAF) {
		alpha *= 1. - smoothstep(.8, 1., p.x * p.x + p.y);
	} else {
		float curl = abs(UV.y - .35 - p.x * p.x * .44);
		alpha *= (1. - smoothstep(.07, .16, curl)) * (1. - p.x * p.x);
	}
	ALBEDO = tint.rgb;
	ALPHA = alpha;
}
