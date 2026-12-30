shader_type canvas_item;
// Looking through clear water: light shafts from above and reefs far away.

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

float hills(float x, float seed) {
	return 0.6 * noise(vec2(x * 2.2 + seed, seed)) + 0.28 * noise(vec2(x * 6.0 + seed, 3.0)) + 0.12 * noise(vec2(x * 17.0 + seed, 9.0));
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 1.7778, UV.y);
	vec3 col = mix(vec3(0.16, 0.78, 0.92), vec3(0.01, 0.20, 0.50), smoothstep(0.0, 0.85, UV.y));
	col += vec3(0.55, 0.75, 0.65) * exp(-length((p - vec2(-0.25, -0.12)) * vec2(0.8, 1.6)) * 3.2);
	vec2 sun = vec2(-0.35, -0.7);
	float a = atan(p.x - sun.x, p.y - sun.y);
	float shafts = noise(vec2(a * 13.0 + TIME * 0.10, TIME * 0.13)) * noise(vec2(a * 29.0 - TIME * 0.16, 4.0));
	col += vec3(0.55, 0.95, 0.95) * smoothstep(0.22, 0.75, shafts) * smoothstep(0.95, 0.05, UV.y) * 0.55;
	// Each reef is bluer and paler the further away it is.
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float top = 0.80 - 0.40 * hills(p.x * (1.0 + 0.25 * k) + 5.0 * k + 0.3, 3.7 * k + 1.0) + 0.085 * k;
		vec3 reef = mix(vec3(0.05, 0.42, 0.68), vec3(0.01, 0.13, 0.32), k / 2.0);
		reef *= 0.85 + 0.3 * noise(p * vec2(22.0, 30.0) + k * 9.0);
		col = mix(col, reef, smoothstep(top, top + 0.006 + 0.012 * (2.0 - k), UV.y) * (0.65 + 0.15 * k));
	}
	COLOR = vec4(col, 1.0);
}
