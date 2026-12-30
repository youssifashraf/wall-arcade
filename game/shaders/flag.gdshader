shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// A flag flying from its left edge.

uniform vec3 colour : source_color = vec3(0.9, 0.1, 0.1);

void vertex() {
	float t = UV.x;
	float phase = TIME * 7.0 - t * 6.5 + MODEL_MATRIX[3].x;
	VERTEX.z += sin(phase) * 0.07 * t;
	VERTEX.y *= 1.0 - 0.75 * t; // a pointed pennant
	NORMAL = normalize(vec3(-cos(phase) * 0.45 * t, 0.0, 1.0));
}

void fragment() {
	ALBEDO = colour;
	ROUGHNESS = 0.7;
	BACKLIGHT = colour * 0.5;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
