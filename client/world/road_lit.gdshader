shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define REALISTIC_ROAD
#include "res://client/render/detail.gdshaderinc"
uniform sampler2D detail_map : repeat_enable, filter_linear_mipmap_anisotropic;
#include "res://client/world/road_surface.gdshaderinc"
