shader_type canvas_item;
// The cartoon face on a flat picture.
#include "res://shaders/face.gdshaderinc"

void fragment() {
	COLOR = face(vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0) * 1.12, TIME) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
