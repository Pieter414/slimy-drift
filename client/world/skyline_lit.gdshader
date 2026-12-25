shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define REALISTIC_TOWERS
#include "res://client/render/detail.gdshaderinc"
uniform sampler2D detail_map : repeat_enable, filter_linear_mipmap;
uniform int reflection_quality = 1;
#include "res://client/world/skyline_surface.gdshaderinc"
