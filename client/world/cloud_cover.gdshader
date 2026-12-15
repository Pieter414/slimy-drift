shader_type spatial;
render_mode unshaded, fog_disabled;

// The cut-paper clouds normally ignore depth fog. Tint them by the same
// amount as the sky so they fade naturally into an approaching storm.
uniform vec4 mist : source_color;

void fragment() {
	ALBEDO = mix(COLOR.rgb, mist.rgb, mist.a);
}
