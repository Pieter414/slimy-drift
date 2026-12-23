shader_type spatial;
render_mode unshaded, cull_disabled;
global uniform bool realistic_rendering;

// Ash and ballistic cinders share one instanced mesh. Animated offsets
// live in world space, independent of each piece's tiny scale.
void vertex() {
	float phase = fract(TIME * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x);
	float angle = INSTANCE_CUSTOM.z;
	bool ash = INSTANCE_CUSTOM.w > .5;
	vec3 motion = vec3(cos(angle), 0., sin(angle)) * (ash ? 7. : 28.) * phase;
	motion.y = ash ? phase * 74.0 : 4.0 * phase * (1.0 - phase) * (18.0 + INSTANCE_CUSTOM.x * 48.0);
	if (ash) {
		motion.x += phase * phase * 34.;
	}
	VERTEX *= smoothstep(.0, .09, phase) * (1.0 - smoothstep(.66, 1., phase));
	VERTEX += inverse(mat3(MODEL_MATRIX)) * motion;
	COLOR.rgb = ash ? mix(vec3(.68, .21, .25), vec3(.20, .12, .26), phase)
	                : mix(vec3(1., .92, .12), vec3(1., .12, .01), phase);
	if (realistic_rendering && !OUTPUT_IS_SRGB) {
		COLOR.rgb = COLOR.rgb * COLOR.rgb * (ash ? 1. : 1.95);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
