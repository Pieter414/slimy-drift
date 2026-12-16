shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://client/vehicles/panel_fold.gdshaderinc"

// Lens-sized additive sprites share a surface. They move in the camera
// plane but use the car's heading to fade out when seen edge-on.
uniform vec3 signals = vec3(0.);
uniform float braking = 0.;
uniform float finish_opacity = 1.0;
varying vec3 light_color;
varying float intensity;

void vertex() {
	if (roof_drop > .0001) {
		vec3 axis = vec3(0., 0., sign(VERTEX.z));
		VERTEX = fold_panel(VERTEX, axis);
	}
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	float side = VERTEX.x < 0. ? signals.y : signals.z;
	bool tail = VERTEX.z > 0.;
	vec3 facing = normalize(MODELVIEW_MATRIX[2].xyz) * sign(VERTEX.z);
	float oblique = smoothstep(.007, .53, dot(facing, normalize(-eye.xyz)));
	float power = tail ? .261 * signals.x + braking : signals.x;
	float scale = length(MODELVIEW_MATRIX[1].xyz);
	float size = (.297 + .297 * max(side, power)) * scale;
	eye.xy += UV * vec2(1., .73) * size;
	eye.z += .089 * scale;
	POSITION = PROJECTION_MATRIX * eye;
	intensity = oblique * max(.89 * side, power);
	light_color = mix(tail ? vec3(1., .035, .071) : vec3(.71, .89, 1.), vec3(1., .468, .016), side);
}

void fragment() {
	float r = dot(UV, UV);
	float falloff = max(0., 1. - r);
	ALBEDO = light_color;
	ALPHA = .69 * finish_opacity * intensity * falloff * falloff / (1. + 24. * r);
}
