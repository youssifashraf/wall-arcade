shader_type canvas_item;
// Slow sunburst with drifting paint-like bubbles behind the menu.

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.42)) * vec2(1.7778, 1.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float ray = smoothstep(-0.06, 0.06, sin(a * 12.0 + TIME * 0.10));
	vec3 col = mix(vec3(0.27, 0.10, 0.62), vec3(0.33, 0.14, 0.72), ray);
	col = mix(col + vec3(0.24, 0.10, 0.20) * exp(-r * 2.6), vec3(0.08, 0.04, 0.27), smoothstep(0.35, 1.25, r));
	vec3 tones[5] = {vec3(1.0, 0.25, 0.30), vec3(1.0, 0.75, 0.10), vec3(0.15, 0.65, 1.0), vec3(0.30, 0.90, 0.40), vec3(1.0, 0.40, 0.80)};
	for (int i = 0; i < 16; i++) {
		float k = float(i) + 1.0;
		float speed = 0.02 + 0.03 * hash(k);
		vec2 c = vec2((hash(k + 20.0) - 0.5) * 2.0 + 0.05 * sin(TIME * 0.4 + k), 0.8 - fract(hash(k + 40.0) + TIME * speed) * 1.5);
		float size = 0.02 + 0.055 * hash(k + 60.0);
		float d = length(p - c);
		vec3 tone = tones[i % 5];
		float shine = smoothstep(0.45, 0.0, length(p - c + size * 0.35) / size);
		col = mix(col, tone * (0.75 + 0.35 * shine), smoothstep(size, size - 0.004, d) * 0.55);
	}
	COLOR = vec4(col, 1.0);
}
