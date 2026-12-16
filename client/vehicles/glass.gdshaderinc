// Same sweep and droplet phase on the driver's lens and the exterior glass.
// Coordinates run from bottom left (0,0) to top right (1,1).
uniform vec4 windshield = vec4(0.0);

float scatter(vec2 p) {
	vec3 n = fract(p.xyx * vec3(.1031, .103, .0973));
	n += dot(n, n.yzx + 33.33);
	return fract((n.x + n.y) * n.z);
}

vec2 sweep(vec2 p, vec2 axis, float thickness) {
	float reach = dot(p, axis);
	float d = abs(dot(p, vec2(axis.y, -axis.x)));
	float blade = (1. - smoothstep(thickness * .3, thickness, d)) *
			smoothstep(.0, .027, reach) * (1. - smoothstep(.409, .427, reach));
	float arm = (1. - smoothstep(.112, .136, reach)) * blade;
	blade = max(arm * .97, blade * smoothstep(.109, .125, reach));
	// Dust builds in the unswept corners. A faint wet edge follows the
	// blade and evaporates quickly before the next pass.
	float radius = length(p);
	float swept = (1. - smoothstep(.414, .439, radius)) * smoothstep(.092, .126, radius);
	swept *= 1. - smoothstep(.215, .287, p.x / max(.05, radius));
	swept *= smoothstep(.0, .034, p.y);
	return vec2(blade, swept);
}

vec4 glass_marks(vec2 p, float thickness) {
	float angle = .08 + 1.72 * windshield.z;
	vec2 axis = vec2(-cos(angle), sin(angle));
	vec2 glass = vec2(p.x, p.y * .593);
	vec2 left = sweep(glass - vec2(.438, .027), axis, thickness);
	vec2 right = sweep(glass - vec2(.893, .027), axis, thickness);
	vec2 wipes = max(left, right);
	vec2 grid = glass * vec2(23., 21.);
	float sand = scatter(floor(grid * .63));
	vec2 fleck = fract(grid * .63) - vec2(.5);
	float spots = (1. - smoothstep(.065, .31, dot(fleck, fleck))) * smoothstep(.59, .93, sand);
	float dirt = (spots + .117) * windshield.y * (1. - .919 * wipes.y);
	vec2 drops = grid + vec2(.24, 1.28) * windshield.w;
	float hash = scatter(floor(drops));
	vec2 delta = fract(drops) - .27 - vec2(.366 * hash, .46 * fract(hash * 29.));
	delta.y *= .68;
	float dist = dot(delta, delta);
	float drop = 1. - smoothstep(.003, .019, dist);
	float rain = windshield.x * drop * smoothstep(.47, .77, hash) * (1. - .693 * wipes.y);
	vec3 tint = mix(vec3(.433, .23, .104), vec3(.76, .931, 1.), step(dirt, rain));
	vec4 film = vec4(tint, min(.64, .58 * dirt + .47 * rain));
	return mix(film, vec4(.062, .076, .135, .93), wipes.x);
}
