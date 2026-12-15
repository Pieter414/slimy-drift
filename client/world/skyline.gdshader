shader_type spatial;
render_mode unshaded;

// A single batch of box facades. Project the windows in metres so their
// spacing stays consistent on tall towers and on the smaller office blocks.
varying flat float seed;
varying flat float side;
varying vec2 wall;
varying float crown;

float noise(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1213, .792, .472));
	q += dot(q, q.zyx + 4.17);
	return fract((q.x + q.z) * q.y);
}

void vertex() {
	seed = noise(MODEL_MATRIX[3].xz);
	side = abs(NORMAL.y) > .5 ? 0. : (abs(NORMAL.x) > .5 ? 1. : .77);
	float across = side == 1. ? VERTEX.z * length(MODEL_MATRIX[2].xyz) : VERTEX.x * length(MODEL_MATRIX[0].xyz);
	wall = vec2(across, VERTEX.y * length(MODEL_MATRIX[1].xyz));
	crown = (1.0 - VERTEX.y) * length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	vec3 paint = mix(vec3(.075,.071,.24), vec3(.20,.23,.42), seed) * (.76 + .24 * side);
	if (side > .0) {
		vec2 uv = wall / vec2(1.86, 3.0);
		vec2 grid = abs(fract(uv) - .5);
		vec2 pixel = clamp(fwidth(uv), vec2(.01), vec2(.36));
		vec2 tile = 1. - smoothstep(vec2(.29,.18)-pixel, vec2(.29,.18)+pixel, grid);
		float light = noise(floor(uv) + seed * 64.);
		vec3 tint = mix(vec3(.24,.68,1.), vec3(.86,.93,1.), seed);
		if (seed > .73) tint = vec3(1., .74, .49);
		if (light > .86) tint = vec3(.99, .92, .81);
		float lit = step(.61, light) * step(1.8, crown);
		paint = mix(paint, mix(.64 * paint, tint, lit), tile.x * tile.y);
		if (crown < .67 && seed > .39) paint = seed > .68 ? vec3(1.,.25,.55) : vec3(.18,.85,.95);
	}
	ALBEDO = paint;
}
