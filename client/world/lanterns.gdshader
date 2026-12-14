shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// One lightweight billboard batch for the lantern halos and drifting fireflies.
varying flat float intensity;
varying flat float firefly;

void vertex() {
	float phase = INSTANCE_CUSTOM.y;
	firefly = INSTANCE_CUSTOM.z;
	vec4 center = MODEL_MATRIX[3];
	center.xyz += vec3(cos(TIME + phase), sin(1.5 * TIME + phase), .0) * .24 * firefly;
	MODELVIEW_MATRIX = mat4(
		vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), VIEW_MATRIX * center
	);
	VERTEX.xy *= INSTANCE_CUSTOM.x;
	float distance_fade = 1.0 - smoothstep(45., 125., length(center.xyz - CAMERA_POSITION_WORLD));
	intensity = (.77 + .23 * cos(TIME * 2.2 + phase)) * distance_fade;
}

void fragment() {
	float weight = max(1.0 - 2.0 * length(UV - .5), 0.0);
	vec3 tint = mix(vec3(1., .42, .12), vec3(.49, 1., .75), firefly);
	ALBEDO = tint;
	ALPHA = intensity * mix(weight * weight * .7, weight, firefly);
}
