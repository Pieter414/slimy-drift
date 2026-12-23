shader_type spatial;
// Flat facets can sample the key light at their vertices. This keeps
// the per-pixel light loop out of the first roadside impact on WebGL.
render_mode vertex_lighting, cull_disabled, specular_disabled;
#include "res://client/world/shards.gdshaderinc"
