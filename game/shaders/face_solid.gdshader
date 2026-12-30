shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, depth_draw_never;
// The cartoon face as a sticker on a solid thing.
#include "res://shaders/face.gdshaderinc"

void fragment() {
	vec4 c = face(vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0) * 1.12, TIME);
	ALBEDO = c.rgb * 0.92;
	ALPHA = c.a;
}
