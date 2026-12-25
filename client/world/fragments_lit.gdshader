shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#define REALISTIC_SHARDS
#include "res://client/render/detail.gdshaderinc"
uniform sampler2D detail_map : repeat_enable, filter_linear_mipmap;
uniform int reflection_quality = 1;
varying vec2 surface_uv;
#include "res://client/world/shards.gdshaderinc"
