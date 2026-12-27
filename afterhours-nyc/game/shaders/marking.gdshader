shader_type spatial;
render_mode cull_back, depth_draw_never;
// Road paint. Kept apart from ground.gdshader because a shader that writes POSITION anywhere must
// write it for every vertex.
#define MARKING
#include "res://game/shaders/ground_common.gdshaderinc"
