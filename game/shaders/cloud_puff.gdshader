shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
// Soft, bright cloud lumps for the sea of clouds.

uniform vec3 light_colour : source_color = vec3(1.0, 0.97, 0.94);
uniform vec3 shade_colour : source_color = vec3(0.72, 0.70, 0.92);

varying float high;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	VERTEX *= 1.0 + 0.05 * sin(TIME * 0.7 + w.x * 1.3 + w.z);
	high = normalize(NORMAL).y;
}

void fragment() {
	ALBEDO = mix(shade_colour, light_colour, smoothstep(-0.6, 0.7, high));
	EMISSION = ALBEDO * 0.22;
	RIM = 0.25;
	ROUGHNESS = 1.0;
}
