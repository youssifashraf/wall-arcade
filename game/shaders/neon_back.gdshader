shader_type canvas_item;
// A night sky over a glowing grid that runs towards the horizon.

uniform vec3 left_colour : source_color = vec3(1.0, 0.08, 0.15);
uniform vec3 right_colour : source_color = vec3(0.05, 0.35, 1.0);
uniform float turn = 0.0; // -1 left team, 1 right team
uniform float beat = 0.0;
uniform float snow = 0.0; // 1: snow lies on the floor

const float HORIZON = 0.60;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 1.7778, UV.y);
	float left = smoothstep(0.9, -0.9, p.x);
	vec3 side = mix(right_colour, left_colour, left);
	// The side whose turn it is shines.
	float active = 0.40 + 0.60 * smoothstep(-0.7, 0.7, p.x * turn * 1.4);
	vec3 col = mix(vec3(0.010, 0.006, 0.040), vec3(0.075, 0.018, 0.150), smoothstep(0.0, HORIZON, UV.y));
	if (UV.y < HORIZON) {
		vec2 cell = floor(p * 70.0);
		float star = step(0.985, hash(cell));
		float twinkle = 0.5 + 0.5 * sin(TIME * (1.0 + 3.0 * hash(cell + 7.0)) + hash(cell + 3.0) * TAU);
		col += vec3(0.75, 0.80, 1.0) * star * twinkle * smoothstep(0.35, 0.0, length(fract(p * 70.0) - 0.5));
		// Search lights sweeping up behind the board.
		for (int i = 0; i < 4; i++) {
			float s = i < 2 ? -1.0 : 1.0;
			vec2 foot = vec2(s * (0.45 + 0.32 * float(i % 2)), HORIZON);
			float lean = s * 0.25 + 0.35 * sin(TIME * (0.35 + 0.07 * float(i)) + float(i) * 1.9);
			vec2 d = p - foot;
			float off = abs(d.x + d.y * lean) / (0.02 + 0.10 * -d.y);
			col += (s < 0.0 ? left_colour : right_colour) * exp(-off * off) * 0.20 * smoothstep(-HORIZON, 0.0, d.y) * active;
		}
		col += side * exp((UV.y - HORIZON) * 13.0) * 0.55 * active;
		if (snow > 0.5) {
			// Snowy mountains in the moonlight.
			float x = p.x * 3.1 + 5.0;
			float peak = 0.17 * abs(fract(x) - 0.5) * 2.0 + 0.09 * abs(fract(x * 2.3 + 0.4) - 0.5) + 0.03;
			float below = UV.y - (HORIZON - peak);
			vec3 hill = mix(vec3(0.46, 0.55, 0.80), vec3(0.12, 0.12, 0.30), smoothstep(0.02, 0.09, below + 0.02 * sin(p.x * 60.0)));
			col = mix(col, hill + side * 0.10 * active, smoothstep(0.0, 0.003, below));
		}
	} else {
		float depth = 0.16 / (UV.y - HORIZON + 0.004);
		vec2 g = vec2(p.x * depth * 2.2, depth * 2.6 + TIME * 0.55);
		vec2 width = fwidth(g) * 1.3 + 0.012;
		vec2 near = abs(fract(g + 0.5) - 0.5);
		vec2 lines = 1.0 - smoothstep(width * 0.6, width * 1.6, near);
		float glow = max(lines.x, lines.y);
		float soft = max(exp(-near.x * 9.0), exp(-near.y * 9.0)) * 0.22;
		float fade = smoothstep(26.0, 3.0, depth);
		vec3 floor_colour = mix(vec3(0.020, 0.008, 0.055), vec3(0.30, 0.37, 0.56) * smoothstep(0.0, 0.20, UV.y - HORIZON + 0.06), snow);
		col = floor_colour + side * (glow * 1.1 + soft) * fade * active * (1.0 + beat);
		col += side * exp((HORIZON - UV.y) * 24.0) * 0.55 * active;
	}
	COLOR = vec4(col, 1.0);
}
