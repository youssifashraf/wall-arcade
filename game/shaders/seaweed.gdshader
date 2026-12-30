shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Ribbons of seaweed swaying in the current.

varying float up;
varying vec3 tone;

void vertex() {
	up = 1.0 - UV.y;
	vec3 root = MODEL_MATRIX[3].xyz;
	float s = TIME * 1.1 + root.x * 1.3 + root.z * 2.0;
	VERTEX.x *= sin(up * 2.6 + 0.35) * (1.0 + 0.25 * sin(up * 22.0));
	VERTEX.x += (sin(s + up * 3.0) * 0.16 + 0.05 * sin(s * 2.3 + up * 7.0)) * up;
	VERTEX.z += cos(s * 0.8 + up * 2.5) * 0.10 * up;
	NORMAL = normalize(vec3(0.5 * cos(s + up * 3.0), 0.3, 1.0));
	tone = COLOR.rgb;
}

void fragment() {
	ALBEDO = tone * (0.35 + 0.85 * up);
	BACKLIGHT = tone * 0.5;
	ROUGHNESS = 0.5;
}
