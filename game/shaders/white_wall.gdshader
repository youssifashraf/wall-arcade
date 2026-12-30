shader_type canvas_item;
// A whitewashed brick wall. Paint lies over it and dips into the joints.

uniform sampler2D painted : filter_linear, repeat_disable;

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

const vec2 BRICK = vec2(192.0, 90.0);

float height(vec2 q) {
	float row = floor(q.y / BRICK.y);
	vec2 b = vec2(q.x + 0.5 * BRICK.x * mod(row, 2.0), q.y);
	vec2 id = floor(b / BRICK);
	vec2 local = (fract(b / BRICK) - 0.5) * BRICK;
	local += (vec2(noise(q * 0.03), noise(q * 0.03 + 40.0)) - 0.5) * 5.0;
	vec2 away = 0.5 * BRICK - abs(local);
	float face = smoothstep(2.0, 12.0, min(away.x, away.y));
	return face * (7.0 + 3.0 * hash(id)) + 1.6 * noise(q * 0.09) + 0.8 * noise(q * 0.31);
}

void fragment() {
	vec2 q = UV * vec2(1920.0, 1080.0);
	float h = height(q);
	vec2 slope = vec2(height(q + vec2(2.0, 0.0)) - h, height(q + vec2(0.0, 2.0)) - h) * 0.5;
	vec3 light = normalize(vec3(-0.45, -0.80, 0.90));
	float lit = 0.40 + 0.80 * max(dot(normalize(vec3(-slope * 0.55, 1.0)), light), 0.0);
	vec3 wall = vec3(0.985, 0.975, 0.955) * lit;
	wall *= 0.90 + 0.10 * smoothstep(1.0, 7.0, h);
	vec4 paint = texture(painted, UV);
	// Thick paint half hides the bricks beneath it.
	vec3 coat = paint.rgb / max(paint.a, 0.001) * mix(1.0, lit * 1.02, 0.45);
	vec3 col = mix(wall, coat, paint.a);
	float line = abs(UV.x - 0.5) * 1920.0;
	col = mix(vec3(0.12, 0.10, 0.22), col, smoothstep(6.0, 7.5, line));
	COLOR = vec4(col, 1.0);
}
