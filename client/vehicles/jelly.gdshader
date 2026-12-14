shader_type spatial;
render_mode unshaded;

uniform vec4 jelly : source_color;
uniform vec4 base : source_color;
uniform vec2 sway;
uniform vec3 crown;
uniform vec2 arms;
uniform float stretch = 1.0;
uniform float detached = 0.0;
uniform float eyes = 1.0;
uniform float mouth = 1.0;
uniform float surprised = 0.0;

varying float height;
varying vec3 light_normal;

void vertex() {
	float part = UV.x;
	if (part > 1.5 && part < 2.5) {
		VERTEX.y = 0.358 + (VERTEX.y - 0.358) * eyes;
		VERTEX.x += (VERTEX.x - sign(VERTEX.x) * 0.156) * 0.18 * surprised;
	} else if (part > 2.5 && part < 3.5) {
		VERTEX.y = 0.249 + (VERTEX.y - 0.249) * mouth;
		VERTEX.y -= VERTEX.x * VERTEX.x * 7.6 * surprised;
		VERTEX.x *= 1.0 - 0.32 * surprised;
	} else if (part > 4.5 && part < 5.5) {
		// Stretch and pivot each hand around a soft shoulder. The inner
		// end stays tucked into the body when the hands fly up.
		float angle = (VERTEX.x < 0.0 ? arms.x : arms.y) * 2.57;
		vec2 axis = vec2(cos(angle), sin(angle));
		vec2 arm = vec2(abs(VERTEX.x) - 0.322, VERTEX.y - 0.144);
		arm.x *= 1.0 + 0.73 * abs(angle);
		VERTEX.x = sign(VERTEX.x) * (0.322 + axis.x * arm.x - axis.y * arm.y);
		VERTEX.y = 0.144 + dot(axis.yx, arm);
	} else if ((part > 5.5 && part < 6.5) || (part > 7.5 && part < 8.5)) {
		VERTEX += crown;
	} else if (part > 8.5) {
		VERTEX += crown * smoothstep(0.54, 0.85, VERTEX.y) * 0.58;
	}
	height = clamp((VERTEX.y - 0.013) / 0.692, 0.0, 1.0);
	float root = 1.0 - height;
	float bend = 1.0 - root * root * root;
	// The wide, sticky base rounds off when the slime leaves its seat.
	float peel = detached * (1.0 - smoothstep(0.0, 0.41, height));
	VERTEX.xz *= 1.0 - 0.48 * peel;
	VERTEX.y -= 0.098 * peel;
	// Preserve apparent volume and keep the contact patch planted.
	VERTEX.xz = VERTEX.xz * inversesqrt(stretch) + sway * bend;
	VERTEX.y *= stretch;
	NORMAL.y -= dot(NORMAL.xz, sway) * 3.0 * root * root;
	light_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float part = UV.x;
	if (part < 1.5 || (part > 4.5 && part < 6.5)) {
		vec3 sun = normalize(vec3(0.38, 0.92, -0.42));
		float light = clamp(dot(light_normal, sun), 0.0, 1.0);
		float rim = pow(1.0 - max(0.0, dot(NORMAL, VIEW)), 3.0);
		vec3 color = mix(base.rgb, jelly.rgb, smoothstep(0.02, 0.76, height));
		ALBEDO = color * (0.91 + 0.095 * light) + 0.11 * light + rim * vec3(0.09, 0.14, 0.1);
	} else {
		ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	}
}
