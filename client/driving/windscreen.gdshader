shader_type canvas_item;
render_mode unshaded;

#include "res://client/vehicles/glass.gdshaderinc"

void fragment() {
	vec2 point = vec2(UV.x, (.907 - UV.y) * 1.39);
	vec4 film = glass_marks(point, .005);
	// Keep grime on the edges and the driving line readable, including
	// small split-screen lenses. Only the moving wiper blade is opaque.
	vec2 radial = (point - vec2(.5, .55)) * vec2(1.86, 1.69);
	float edge = smoothstep(.29, .92, dot(radial, radial));
	film.a *= mix(.27 + edge * .49, .89, smoothstep(.63, .93, film.a));
	film.a *= smoothstep(-.04, .014, point.y);
	COLOR = film;
}
