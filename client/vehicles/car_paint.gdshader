shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 paint : source_color = vec4(0.3, 0.6, 1.0, 1.0);
uniform float braking : hint_range(0.0, 1.0) = 0.0;
uniform vec2 pivot;
uniform float attachment_angle = 0.0;
varying vec2 glazing;

void vertex() {
	if (UV.x > 7.5) {
		float c = cos(attachment_angle);
		float s = sin(attachment_angle);
		mat2 rotation = mat2(vec2(c, s), vec2(-s, c));
		VERTEX.xy = pivot + rotation * (VERTEX.xy - pivot);
		NORMAL.xy = rotation * NORMAL.xy;
	}
	glazing = vec2(abs(NORMAL.x) > 0.5 ? VERTEX.z : VERTEX.x, VERTEX.y);
}

// One surface handles pigment, lacquer, glass, lamps and machined metal.
void fragment() {
	vec3 base = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float edge = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	ROUGHNESS = 0.77;
	SPECULAR = 0.24;
	if (UV.x > 6.5 && UV.x < 7.5) {
		float luminance = dot(paint.rgb, vec3(0.3, 0.58, 0.12));
		vec3 accent = luminance > 0.61 ? vec3(0.09, 0.135, 0.23) : vec3(0.907, 0.976, 1.0);
		base *= accent;
		ROUGHNESS = 0.45;
	} else if (UV.x > 5.5) {
		METALLIC = 0.24;
		SPECULAR = 0.48;
		ROUGHNESS = 0.36;
	} else if (UV.x > 4.5) {
		EMISSION = base * (0.48 + 1.5 * braking) + braking * vec3(0.26, 0.025, 0.012);
	} else if (UV.x > 3.5) {
		EMISSION = base * 0.52;
	} else if (UV.x > 2.5) {
		// A sky reflection gives the windows depth without transparency sorting.
		vec3 reflection = reflect(-VIEW, NORMAL);
		float sky = smoothstep(-0.35, 0.9, (INV_VIEW_MATRIX * vec4(reflection, 0.0)).y);
		float stripe = glazing.x - 0.55 * (glazing.y - 1.1) + 0.17 * reflection.x;
		float broad = 1.0 - smoothstep(0.076, 0.087, abs(stripe + 0.25));
		float fine = 1.0 - smoothstep(0.014, 0.021, abs(stripe + 0.118));
		float tint = smoothstep(0.77, 1.68, glazing.y);
		base *= 0.41 + 0.39 * sky + 0.316 * tint;
		EMISSION = base * (0.244 + 0.249 * edge)
			+ vec3(0.064, 0.082, 0.122) * (0.64 * broad + 0.48 * fine);
		ROUGHNESS = 0.24;
		SPECULAR = 0.27;
	} else if (UV.x > 1.5) {
		base *= paint.rgb;
		EMISSION = base * 0.09 + vec3(0.09, 0.14, 0.18) * edge;
		ROUGHNESS = 0.38;
		SPECULAR = 0.42;
	}
	ALBEDO = base * 0.81;
}
