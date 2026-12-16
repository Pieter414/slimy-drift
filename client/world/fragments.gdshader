shader_type spatial;
// Flat facets can sample the key light at their vertices. This keeps
// the per-pixel light loop out of the first roadside impact on WebGL.
render_mode vertex_lighting, cull_disabled, specular_disabled;

// Three affine rows for each of six independent rigid pieces. The whole
// broken object remains one mesh and costs at most one additional draw.
uniform vec4 poses[18];
uniform bool bright = false;

void vertex() {
	int i = int(UV.x + .5) * 3;
	vec4 p = vec4(VERTEX, 1.);
	VERTEX = vec3(dot(p, poses[i]), dot(p, poses[i+1]), dot(p, poses[i+2]));
	NORMAL = normalize(vec3(dot(NORMAL, poses[i].xyz), dot(NORMAL, poses[i+1].xyz),
			dot(NORMAL, poses[i+2].xyz)));
}

void fragment() {
	vec3 color = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	if (!FRONT_FACING) {
		color *= .64;
		NORMAL = -NORMAL;
	}
	ALBEDO = bright ? vec3(0.) : color;
	EMISSION = bright ? color : vec3(0.);
	ROUGHNESS = 1.;
}
