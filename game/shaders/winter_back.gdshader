shader_type canvas_item;
// A clear winter evening: snowy mountains and hills under a blue sky.

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float ridge(float x, float seed) {
	return 0.60 * abs(noise(vec2(x * 2.4 + seed, seed)) - 0.5) * 2.0 + 0.28 * noise(vec2(x * 7.0 + seed, 3.0)) + 0.12 * noise(vec2(x * 21.0 + seed, 9.0));
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 1.7778, UV.y);
	vec3 col = mix(vec3(0.05, 0.17, 0.46), vec3(0.42, 0.66, 0.90), smoothstep(0.0, 0.70, UV.y));
	// Northern lights.
	float band = noise(vec2(p.x * 2.2 + TIME * 0.04, 2.0)) * 0.22 + 0.10;
	col += vec3(0.10, 0.55, 0.42) * exp(-pow((UV.y - band) * 9.0, 2.0)) * (0.35 + 0.5 * noise(vec2(p.x * 14.0, TIME * 0.12)));
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float top = 0.66 - 0.34 * ridge(p.x * (1.0 + 0.15 * k) + 4.0 * k + 0.6, 2.9 * k + 1.0) + 0.085 * k;
		float below = UV.y - top;
		vec3 rock = mix(vec3(0.24, 0.40, 0.66), vec3(0.34, 0.52, 0.78), k / 2.0);
		vec3 snow = mix(vec3(0.55, 0.72, 0.92), vec3(0.70, 0.83, 0.97), k / 2.0);
		float cap = smoothstep(0.13, 0.02, below + 0.07 * noise(p * vec2(26.0, 14.0) + k));
		col = mix(col, mix(rock, snow, max(cap, 0.45 * k)), smoothstep(0.0, 0.004, below));
	}
	COLOR = vec4(col, 1.0);
}
