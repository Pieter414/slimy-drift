// Three affine rows for each of six independent rigid pieces. The whole
// broken object remains one mesh and costs at most one additional draw.
uniform vec4 poses[18];
uniform bool bright = false;

void vertex() {
#ifdef REALISTIC_SHARDS
	surface_uv = detail_uv(VERTEX, NORMAL) * .5;
#endif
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
#ifdef REALISTIC_SHARDS
	vec4 detail = texture(detail_map, surface_uv);
	AO = mix(1., detail.a, .23);
	NORMAL = detail_normal(NORMAL, VERTEX, surface_uv, detail.rg, .26);
	ROUGHNESS = .43 + .44 * detail.b;
	SPECULAR = reflection_quality == 0 ? 0. : .42;
	if (bright) EMISSION *= 1.32;
#else
	ROUGHNESS = 1.;
#endif
}
