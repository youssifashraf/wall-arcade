shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Grass blades. UV.y runs from root (0) to tip (1). INSTANCE_CUSTOM.x varies the hue.

uniform vec3 root_colour : source_color = vec3(0.07, 0.30, 0.05);
uniform vec3 tip_colour : source_color = vec3(0.44, 0.80, 0.10);
uniform vec3 dry_colour : source_color = vec3(0.80, 0.84, 0.18);

varying float hue;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = sin(TIME * 1.6 + w.x * 0.9 + w.z * 0.6) + 0.5 * sin(TIME * 3.7 + w.x * 2.3);
	float bend = UV.y * UV.y;
	VERTEX.x += gust * 0.07 * bend;
	VERTEX.z += cos(TIME * 1.2 + w.z * 1.4) * 0.05 * bend;
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, 0.25));
	hue = INSTANCE_CUSTOM.x;
}

void fragment() {
	// Antialiasing can sample just past the edge, so UV.y may dip below 0.
	float t = clamp(UV.y, 0.0, 1.0);
	vec3 tip = mix(tip_colour, dry_colour, hue * hue * 0.7);
	ALBEDO = mix(root_colour, tip, pow(t, 0.8));
	AO = mix(0.35, 1.0, t);
	ROUGHNESS = 0.65;
	SPECULAR = 0.25;
	BACKLIGHT = tip * 0.25 * t;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
