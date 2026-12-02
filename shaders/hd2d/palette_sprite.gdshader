// HD-2D sprite layer: grey-index palette swap, normal-mapped lighting, glow.
// Opaque with an alpha cut-out, so sprites write depth and cast shadows.
// See palette_sprite.gdshaderinc for the data format.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_disabled;

#include "res://shaders/hd2d/palette_sprite.gdshaderinc"
