shader_type spatial;
render_mode unshaded, fog_disabled;

// The cut-paper clouds normally ignore depth fog. Tint them by the same
// amount as the sky so they fade naturally into an approaching storm.
uniform vec4 mist : source_color;
global uniform bool realistic_rendering;

void fragment() {
	vec3 cloud = realistic_rendering && !OUTPUT_IS_SRGB ? pow(COLOR.rgb, vec3(2.2)) : COLOR.rgb;
	ALBEDO = mix(cloud, mist.rgb, mist.a);
}
