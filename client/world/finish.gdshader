shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://client/render/detail.gdshaderinc"

// The baked and procedural meshes have flat normals and colour per face.
// Use a single dominant-axis projection in rest space, including for moving
// hazards and each individual instance in a MultiMesh.
uniform sampler2D detail_map : repeat_enable, filter_linear_mipmap;
uniform vec4 finish;
uniform float glow = 0.;
uniform int reflection_quality = 1;
varying vec2 surface_uv;

void vertex() {
	surface_uv = detail_uv(VERTEX, NORMAL) * finish.w;
}

void fragment() {
	vec4 detail = texture(detail_map, surface_uv);
	AO = mix(1., detail.a, finish.z);
	float grain = detail.b - .5;
	vec3 pigment = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	NORMAL = detail_normal(NORMAL, VERTEX, surface_uv, detail.rg, finish.z);
	ALBEDO = pigment * (1.0 + grain * finish.z * .47);
	ROUGHNESS = clamp(finish.x + grain * .5, .14, .98);
	SPECULAR = .46;
	METALLIC = finish.y;
	if (reflection_quality == 0) {
		ROUGHNESS = max(.84, ROUGHNESS);
		SPECULAR = 0.;
		METALLIC = 0.;
	}
	if (glow > .0) {
		// Let painted supports receive shadows and preserve the contrast
		// between their dark frames and the luminous glass or lava seams.
		float lamp = smoothstep(.21, .86, max(max(COLOR.r, COLOR.g), COLOR.b));
		ALBEDO *= .62 - .46 * lamp;
		EMISSION = pigment * mix(.43, glow, lamp);
	}
}
