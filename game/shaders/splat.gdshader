shader_type canvas_item;
// One splat of thick, glossy paint on a square.

uniform vec4 paint : source_color = vec4(1.0);
uniform float seed = 0.0;
uniform float grow = 1.0; // 0..1, how far it has burst open
uniform float run = 0.0; // 0..1, how far the drips have run

float hash(float n) {
	return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453);
}

float wave(float a, float n) {
	// Smooth noise around the circle that joins up with itself.
	float x = a / TAU * n;
	float i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(mod(i, n)), hash(mod(i + 1.0, n)), f);
}

// Rounded blending of two distances, so drips melt into the splat.
float melt(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float shape(vec2 p) {
	float a = atan(p.y, p.x) + PI;
	float r = length(p);
	float arms = pow(wave(a, 11.0), 3.0) * 0.34 + wave(a, 5.0) * 0.12;
	float d = r - (0.30 + arms) * grow;
	for (int i = 0; i < 9; i++) {
		float k = float(i) + 20.0;
		float t = hash(k) * TAU;
		float far = mix(0.52, 0.90, hash(k + 40.0)) * grow;
		// Streaks flying outwards; round dots would look like balls to the camera.
		float size = mix(0.012, 0.026, hash(k + 80.0));
		vec2 out_dir = vec2(cos(t), sin(t));
		float reach = clamp(dot(p, out_dir), far - mix(0.10, 0.22, hash(k + 60.0)) * grow, far);
		float thin = mix(0.35, 1.0, clamp((reach - far) / 0.16 + 1.0, 0.0, 1.0));
		d = min(d, length(p - reach * out_dir) - size * thin * grow);
	}
	for (int i = 0; i < 5; i++) {
		float k = float(i) + 130.0;
		float x = (hash(k) - 0.5) * 0.62;
		float len = run * mix(0.15, 0.62, hash(k + 9.0));
		float wide = mix(0.016, 0.034, hash(k + 17.0));
		vec2 q = p - vec2(x, 0.12);
		q.y -= clamp(q.y, 0.0, len + 0.12);
		float drop = length(p - vec2(x, 0.24 + len)) - wide * 1.45;
		d = melt(d, min(length(q) - wide, drop), 0.05);
	}
	return d;
}

// Thickness of the paint: a rounded bank at the edge, flat in the middle.
float bank(vec2 p) {
	float t = clamp(-shape(p) / 0.075, 0.0, 1.0);
	return sqrt(t * (2.0 - t));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = shape(p);
	if (d > 0.02) {
		discard;
	}
	float e = 0.012;
	float h = bank(p);
	vec2 slope = vec2(bank(p + vec2(e, 0.0)) - h, bank(p + vec2(0.0, e)) - h) / e * 0.075;
	vec3 n = normalize(vec3(-slope, 1.0));
	vec3 light = normalize(vec3(-0.45, -0.80, 0.75));
	float lit = 0.55 + 0.62 * max(dot(n, light), 0.0);
	float shine = pow(max(dot(n, normalize(light + vec3(0.0, 0.0, 1.0))), 0.0), 70.0);
	float steep = smoothstep(0.05, 0.4, length(slope));
	COLOR = vec4(paint.rgb * lit + vec3(0.85) * shine * steep, smoothstep(0.008, -0.004, d));
}
