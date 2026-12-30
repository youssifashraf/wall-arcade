// A cartoon face: two eyes, brows and a mouth. p runs from -1 to 1, y upwards.
// The eyes are tall and stand close together: the camera would take round
// white ones for balls.

uniform vec2 look = vec2(0.0); // where the pupils point, -1 to 1
uniform float mood = 1.0; // 1 happy, -1 sad
uniform float open = 0.0; // how far the mouth is open
uniform float lid = 0.0; // 0 wide awake, 1 eyes shut
uniform float dizzy = 0.0; // 1: spirals instead of pupils
uniform float crossed = 0.0; // 1: both eyes look at the nose
uniform float tongue = 0.0; // how far the tongue hangs out
uniform vec4 line_colour : source_color = vec4(0.03, 0.02, 0.06, 1.0); // of the mouth and the brows
uniform vec4 lid_colour : source_color = vec4(0.5, 0.5, 0.5, 1.0);

float oval(vec2 p, vec2 r) {
	return (length(p / r) - 1.0) * min(r.x, r.y);
}

float cover(float d, float soft) {
	return smoothstep(soft, -soft, d);
}

vec4 over(vec4 below, vec3 colour, float much) {
	return vec4(mix(below.rgb, colour, much), max(below.a, much));
}

vec4 face(vec2 p, float time) {
	const vec3 INK = vec3(0.03, 0.02, 0.06);
	float soft = max(fwidth(p.x), 0.004) * 1.2;
	vec4 c = vec4(INK, 0.0);
	for (int i = 0; i < 2; i++) {
		float side = i == 0 ? -1.0 : 1.0;
		vec2 q = p - vec2(side * 0.27, 0.34);
		vec2 r = vec2(0.27, 0.46);
		float white = oval(q, r);
		c = over(c, INK, cover(white - 0.05, soft));
		c = over(c, vec3(0.96), cover(white, soft));
		vec2 to = mix(look * vec2(0.11, 0.20), vec2(-side * 0.15, -0.10), crossed);
		float inside = cover(white, soft);
		if (dizzy > 0.5) {
			float a = atan(q.y / 0.46, q.x / 0.27) * side;
			float swirl = sin(length(q / r) * 13.0 - a - time * 11.0);
			c = over(c, INK, smoothstep(-0.2, 0.2, swirl) * inside);
		} else {
			c = over(c, INK, cover(oval(q - to, vec2(0.115, 0.19)), soft) * inside);
			c = over(c, vec3(1.0), cover(oval(q - to - vec2(0.03, 0.08), vec2(0.03, 0.05)), soft) * inside);
		}
		// The lid comes from above; brows slant with the mood.
		float edge = r.y * (1.0 - 2.0 * clamp(lid + 0.25 * max(-mood, 0.0), 0.0, 1.0)) + side * q.x * min(mood, 0.0) * 0.5;
		c = over(c, lid_colour.rgb, smoothstep(-soft, soft, q.y - edge) * inside);
		c = over(c, INK, cover(abs(q.y - edge) - 0.025, soft) * inside * step(0.02, lid + max(-mood, 0.0)));
		vec2 b = q - vec2(0.0, 0.66 + 0.06 * mood);
		b.y += side * b.x * -0.45 * mood * step(mood, 0.0) + b.x * b.x * 1.2 * step(0.0, mood);
		c = over(c, line_colour.rgb, cover(max(abs(b.x) - 0.20, abs(b.y) - 0.05), soft));
	}
	// The mouth lies between two curves.
	float wide = 0.46 - 0.12 * open * step(mood, 0.0);
	float x = p.x / wide;
	float bow = 1.0 - x * x;
	float upper = -0.46 - 0.16 * mood * bow + 0.08 * mood + 0.10 * open;
	float lower = upper - 0.48 * open * sqrt(max(bow, 0.0));
	float gap = max(max(p.y - upper, lower - p.y), (abs(x) - 1.0) * wide);
	c = over(c, line_colour.rgb, cover(gap - 0.045, soft));
	float hole = cover(gap, soft) * step(0.05, open);
	c = over(c, vec3(0.16, 0.02, 0.18), hole);
	c = over(c, vec3(0.96), hole * smoothstep(-soft, soft, p.y - upper + 0.09));
	if (tongue > 0.01) {
		// Violet, because the balls of one team are red-pink.
		vec2 t = p - vec2(0.10, upper - 0.05);
		t.x += 0.03 * sin(time * 14.0) * -t.y * 4.0;
		t.y -= clamp(t.y, -0.42 * tongue, 0.0);
		float d = length(t) - 0.14;
		float under = smoothstep(soft, -soft, p.y - upper + 0.02);
		c = over(c, INK, cover(d - 0.035, soft) * under);
		c = over(c, vec3(0.42, 0.25, 0.85), cover(d, soft) * under);
		c = over(c, INK, cover(max(abs(p.x - 0.10) - 0.012, abs(t.y) - 0.05), soft) * under * 0.6);
	}
	return c;
}
