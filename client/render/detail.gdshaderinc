// The meshes store part IDs or route data in UV. Project in rest space in
// vertex() so detail follows moving panels, wheels and animated scenery.
vec2 detail_uv(vec3 p, vec3 n) {
	vec3 axis = abs(n);
	if (axis.y >= max(axis.x, axis.z)) return p.xz;
	return axis.x > axis.z ? p.zy : p.xy;
}

// Recover the texture directions on the deformed face in view space. Keeping
// their relative lengths accounts for non-uniform scale. Correct for screen
// orientation and backfaces without losing the handedness of a mirrored UV.
vec3 detail_normal(vec3 n, vec3 p, vec2 uv, vec2 encoded_xy, float strength) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec2 du = dFdx(uv);
	vec2 dv = dFdy(uv);
	vec3 x = cross(dy, n);
	vec3 y = cross(n, dx);
	vec3 tangent = x * du.x + y * dv.x;
	vec3 bitangent = x * du.y + y * dv.y;
	float scale = max(dot(tangent, tangent), dot(bitangent, bitangent));
	if (scale <= 1e-18) return n;
	vec2 offset = (encoded_xy * 2.0 - 1.0) * strength;
	float facing = sign(dot(dx, x));
	return normalize(n + (tangent * offset.x + bitangent * offset.y) * facing * inversesqrt(scale));
}
