shader_type spatial;
render_mode unshaded;

uniform vec3 shallow : source_color = vec3(0.16, 0.86, 0.83);
uniform vec3 deep : source_color = vec3(0.03, 0.42, 0.67);
uniform vec3 glitter : source_color = vec3(1.0, 0.96, 0.76);
varying vec2 ocean;

void vertex() {
	ocean = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 cell = floor(ocean * vec2(.9, 3.7));
	float ripple = sin(cell.y * 71.3 + TIME * 1.65 + sin(cell.x * .33));
	float wave = sin(cell.x + cell.y * 16.0 - TIME * .75);
	float band = sin(ocean.y * .15 + sin(ocean.x * .18) + TIME * .32);
	float depth = smoothstep(8.0, 120.0, length(ocean - CAMERA_POSITION_WORLD.xz));
	vec3 water = mix(shallow, deep, .15 + .65 * depth + band * .11);
	water = mix(water, glitter, .8 * smoothstep(1.83, 1.97, ripple + wave));
	ALBEDO = water;
}
