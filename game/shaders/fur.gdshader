shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Shell fur. The body is drawn once per shell; each pass keeps only the hairs
// that are still tall enough at its height. Vertex colour: R mouth interior,
// G fur length, B belly. UV and UV2.x hold the rest direction of each vertex,
// so hairs stay rooted while the mouth opens.

uniform float shell = 0.0; // 0 at the skin, 1 at the tips
uniform float fur_length = 0.2;
uniform float density = 58.0;
uniform vec3 base_colour : source_color = vec3(0.9, 0.12, 0.05);
uniform vec3 tip_colour : source_color = vec3(1.0, 0.45, 0.15);
uniform vec3 belly_colour : source_color = vec3(1.0, 0.78, 0.45);
uniform vec3 mouth_colour : source_color = vec3(0.10, 0.52, 0.62); // no colour of a ball
uniform vec3 push = vec3(0.0); // lean from wind or a hit, in model space

varying vec3 rest;
varying float clump; // worked out per vertex: far cheaper than per pixel

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float soft_noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = 0.0;
	for (int k = 0; k < 8; k++) {
		vec3 o = vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
		vec3 w = mix(1.0 - f, f, o);
		n += hash3(i + o).x * w.x * w.y * w.z;
	}
	return n;
}

void vertex() {
	rest = vec3(UV * 2.0 - 1.0, UV2.x * 2.0 - 1.0);
	clump = soft_noise(rest * 9.0);
	float len = COLOR.g * fur_length * (0.65 + 0.7 * soft_noise(rest * 5.0));
	vec3 sway = vec3(sin(TIME * 1.7 + rest.y * 5.0), 0.0, cos(TIME * 1.3 + rest.x * 4.0)) * 0.10;
	vec3 dir = normalize(NORMAL + shell * (vec3(0.0, -0.75, 0.0) + sway + push));
	VERTEX += dir * len * shell;
}

void fragment() {
	float mouth = COLOR.r;
	if (shell > 0.0) {
		vec3 p = rest * density + (clump - 0.5) * 2.2 * shell;
		vec3 cell = floor(p);
		vec3 h = hash3(cell);
		float d = length(fract(p) - 0.5 - (h - 0.5) * 0.4);
		float tall = 0.35 + 0.65 * h.x;
		if (COLOR.g < 0.04 || shell > tall || d > 0.62 * (1.0 - shell / tall) + 0.10) {
			discard;
		}
	}
	vec3 fur = mix(base_colour, belly_colour, COLOR.b * 0.85);
	fur = mix(fur * 0.42, mix(fur, tip_colour, 0.55 * (1.0 - COLOR.b)), pow(shell, 0.8));
	fur *= 0.82 + 0.36 * clump;
	ALBEDO = mix(fur, mouth_colour, mouth);
	ROUGHNESS = mix(0.85, 0.45, mouth);
	SPECULAR = mix(0.2, 0.35, mouth);
	EMISSION = mouth_colour * mouth * 0.35; // keeps the throat warm, not sky blue
	AO = mix(mix(0.35, 1.0, shell), 0.8, mouth);
	BACKLIGHT = fur * 0.30 * (1.0 - mouth) * shell;
}
