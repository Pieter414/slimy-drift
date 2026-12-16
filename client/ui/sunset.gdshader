shader_type canvas_item;
render_mode unshaded;
uniform vec4 zenith : source_color = vec4(0.35,0.2,0.81,1.);
uniform vec4 horizon : source_color = vec4(1.,0.69,0.42,1.);
uniform vec4 glow : source_color = vec4(1.,0.89,0.62,1.);
uniform float drift = 0.;
uniform float skyline = 0.31;
uniform vec2 sun = vec2(.47,.234);
uniform float aspect = 1.6;

void fragment() {
	vec2 p = (UV-sun)*vec2(aspect,1.);
	float d = length(p);
	vec3 sky = mix(zenith.rgb, horizon.rgb, smoothstep(-.06,skyline*1.09,UV.y));
	sky += (glow.rgb-sky)*.36*exp(-7.*d);
	float edge = max(fwidth(d),.0001);
	float disc = 1.-smoothstep(.098-edge,.098+edge,d);
	float bands = smoothstep(.04,.07,p.y)*step(0.72,fract(p.y*67.));
	sky = mix(sky,mix(vec3(1.),glow.rgb,smoothstep(-.1,.09,p.y)),disc*(1.-.75*bands));
	vec2 field = UV*vec2(16.*aspect,16.);
	vec2 cell = floor(field);
	float k = fract(sin(dot(cell, vec2(4.739, 47.177)))*115.13);
	vec2 star = abs(fract(field)-vec2(.2+.6*k,.37+.31*sin(k*75.)));
	float sparkle = 1.-smoothstep(.0009,.004,star.x*star.y+dot(star,star)*.14);
	sky += sparkle*step(.77,k)*max(.0,1.-UV.y/skyline)*(.87+.11*sin(drift+k*92.));
	COLOR = vec4(sky,1.);
}
