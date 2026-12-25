shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// All eight gates share a single mesh. UV.x is one revolution, UV.y spans
// the beam and its glow. The next gate receives a moving gold tracer.
uniform int next_gate = 1;
global uniform bool realistic_rendering;
varying flat float active_gate;
varying float visibility;

void vertex() {
	active_gate = int(UV2.x + .5) == next_gate ? 1.0 : 0.0;
	vec3 offset = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float plane = abs(dot(offset, NORMAL));
	visibility = smoothstep(.45, 3.4, plane) * (1.0 - smoothstep(126., 210., length(offset)));
}

void fragment() {
	float d = abs(UV.y);
	float blur = clamp(fwidth(UV.y), .016, .17);
	float core = 1. - smoothstep(.21 - blur, .21 + blur, d);
	float rim = 1. - smoothstep(.36 - blur, .36 + blur, d);
	float halo = pow(max(0., 1. - d), 2.);
	float tracer = smoothstep(.64, .81, sin(UV.x * 37.699 - TIME * 4.));
	float ticks = step(.31, UV.y) * step(UV.y, .55) * step(.77, fract(UV.x * 32.));
	vec3 outside = mix(vec3(.03, .84, 1.), vec3(1., .45, .02), active_gate);
	vec3 inside = mix(vec3(.48, 1., .97), vec3(1., .97, .27), active_gate);
	vec3 color = mix(outside, inside, core);
	color = mix(color, vec3(1., 1., .95), core * (.47 + .53 * tracer) + ticks);
	ALBEDO = color;
	if (realistic_rendering && !OUTPUT_IS_SRGB) {
		// Stay legible through the tone mapper. Only the travelling core
		// of the next checkpoint reaches bloom intensity.
		ALBEDO = color * color * (1. + .71 * active_gate * core * tracer);
	}
	ALPHA = max(max(rim, ticks), halo * .9) * visibility * mix(.77, 1., active_gate);
}
