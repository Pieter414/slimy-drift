shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float focus_m = 8.0;
uniform float aperture = 0.0;
uniform float exposure = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec3 color = textureLod(frame, SCREEN_UV, 0.0).rgb;
	if (aperture > 0.0) {
		float z = textureLod(depth, SCREEN_UV, 0.0).r;
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			vec3 clip = vec3(SCREEN_UV, z) * 2.0 - 1.0;
		#else
			vec3 clip = vec3(SCREEN_UV * 2.0 - 1.0, z);
		#endif
		vec4 eye = INV_PROJECTION_MATRIX * vec4(clip, 1.0);
		float metres = max(-eye.z / max(0.00001, eye.w), 0.1);
		float coc = clamp(abs(metres - focus_m) / metres - 0.09, 0.0, 1.0);
		if (coc > 0.015) {
			// A fixed spiral limits the cost on mobile GL. Derive the disc
			// in pixels so its shape stays round in vertical recordings.
			float radius = aperture * coc * min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 720.0;
			vec2 direction = vec2(0.0, 1.0);
			mat2 twist = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
			for (int i = 1; i <= 16; i++) {
				direction = twist * direction;
				vec2 p = SCREEN_UV + direction * sqrt(float(i) / 16.0) * radius / VIEWPORT_SIZE;
				color += textureLod(frame, p, 0.0).rgb;
			}
			color *= 1.0 / 17.0;
		}
	}
	ALBEDO = color * exposure;
}
