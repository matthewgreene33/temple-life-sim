// HD-2D sprite layer, alpha-blended: ghosts, fading spirits, qi auras.
// Same data format as palette_sprite.gdshader. Does not cast shadows.
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, specular_disabled, shadows_disabled;

#define TRANSLUCENT
#include "res://shaders/hd2d/palette_sprite.gdshaderinc"
