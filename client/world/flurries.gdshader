shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Windblown sprites repeat in a small world-space volume around the eye.
// A rear camera samples the same weather independently, with no CPU work.
uniform bool snow;
varying float fade;
varying flat vec3 tint;

void vertex() {
	vec3 extent = vec3(52., 21., 52.);
	float phase = INSTANCE_CUSTOM.x * 6.283;
	float speed = mix(1., 1.9, INSTANCE_CUSTOM.y);
	vec3 offset = MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD;
	offset.y -= TIME * speed;
	offset.x += sin(TIME * speed + phase) + TIME * .72;
	offset.z += 1.7 * cos(TIME + phase);
	offset = mod(offset + extent * .5, extent) - .5 * extent;
	vec3 eye = mat3(VIEW_MATRIX) * offset;
	float turn = TIME * speed + phase;
	float size = mix(.09, .19, INSTANCE_CUSTOM.z);
	if (snow) size *= .60;
	vec2 v = VERTEX.xy * vec2(1., snow ? 1. : 1.5);
	v.x *= mix(.4, 1., abs(sin(turn)));
	v = mat2(vec2(cos(turn), sin(turn)),vec2(-sin(turn), cos(turn))) * v * size;
	MODELVIEW_MATRIX = mat4(
		vec4(1., 0., 0., 0.), vec4(0., 1., 0., 0.), vec4(0., 0., 1., 0.), vec4(eye, 1.)
	);
	VERTEX.xy = v;
	float range = length(offset);
	fade = smoothstep(1.5, 4., range) * (1. - smoothstep(18., 26., range));
	fade *= 1. - smoothstep(7., 10., abs(offset.y));
	tint = snow ? vec3(1.) : mix(vec3(1., .43, .64), vec3(1., .92, .89), INSTANCE_CUSTOM.w);
}

void fragment() {
	float rim = length(UV - .5);
	ALBEDO = tint;
	ALPHA = fade * (1. - smoothstep(.38, .5, rim));
}
