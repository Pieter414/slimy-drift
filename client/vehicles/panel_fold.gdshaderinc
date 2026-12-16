// The same model-space crease must move the metal, the lenses in it and
// any decals on top. Normals bend along the fold to catch changing light.
uniform vec4 crumple = vec4(0.0);
uniform vec4 shell_size = vec4(.8, 2., 2., 1.5);
uniform float roof_drop = 0.;

vec3 fold_panel(vec3 p, inout vec3 normal) {
	float across = p.x / shell_size.x;
	float lengthwise = p.z / (p.z < 0. ? shell_size.y : shell_size.z);
	float flank = (across < 0. ? crumple.x : crumple.y) * smoothstep(.36, 1., abs(across));
	float end_crush = (lengthwise < 0. ? crumple.z : crumple.w) * smoothstep(.59, .985, abs(lengthwise));
	float roof = smoothstep(.48, .967, p.y / shell_size.w);
	float waist = 1. - smoothstep(.326, .831, abs(lengthwise));
	float ripple = sin(p.y * 18. + p.x * 3.2) * .026;
	normal = normalize(normal + vec3(.158 * end_crush * sin(p.x * 6.4),
			.237 * (flank + end_crush) * sin(p.y * 18.), -.131 * roof * lengthwise));
	return p + vec3(-sign(across) * flank * waist * (.191 + ripple),
			end_crush * (.053 + .059 * cos(p.x * 6.4)) - roof_drop * roof * (1. - .39 * abs(across)),
			-sign(lengthwise) * end_crush * (.266 + ripple));
}
