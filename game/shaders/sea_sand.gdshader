shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// Rippled sand with dancing light, melting into the blue in the distance.

uniform float snow = 0.0; // 1: a field of snow
uniform vec3 far_colour : source_color = vec3(0.01, 0.17, 0.42);

varying vec3 w;

float wave(vec2 p) {
	return sin(p.y * 9.0 + 1.6 * sin(p.x * 1.7) + 0.7 * sin(p.x * 4.1 + p.y));
}

float web(vec2 p, float t) {
	// Bright, wobbling lines like sunlight through ripples.
	float c = 1.0;
	vec2 i = p;
	for (int n = 0; n < 4; n++) {
		float s = t * (1.0 - 0.3 / float(n + 1));
		i = p + vec2(cos(s - i.x) + sin(s + i.y), sin(s - i.y) + cos(s + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + s) / 0.0065), p.y / (cos(i.y + s) / 0.0065)));
	}
	return pow(abs(1.17 - pow(c / 4.0, 1.4)), 8.0);
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = w.xz;
	float slope = wave(p + vec2(0.0, 0.03)) - wave(p);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(0.0, 1.0, -slope * 1.3)), 0.0)).xyz);
	ALBEDO = vec3(0.80, 0.68, 0.42) * (0.93 + 0.07 * wave(p));
	ROUGHNESS = 1.0;
	float light = clamp(web(mod(p * 1.9, TAU) - 250.0, TIME * 0.6 + 23.0), 0.0, 1.0);
	float away = smoothstep(1.0, -7.0, w.z);
	EMISSION = vec3(0.55, 0.85, 0.80) * light * 0.45 * (1.0 - away) + far_colour * away;
	ALBEDO *= 1.0 - away;
	if (snow > 0.5) {
		ALBEDO = vec3(0.72, 0.80, 0.92) * (0.96 + 0.04 * wave(p * 0.6));
		EMISSION = vec3(0.0);
	}
}
