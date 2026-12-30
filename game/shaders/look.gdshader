shader_type canvas_item;
// Changes the finished picture so that the camera finds the balls easily.
// vision/tools/bench_looks.py measures what it does; keep the two the same.
uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform bool grey = false;  // no colours at all
uniform bool neon = false;  // no orange and no yellow: these belong to the balls
uniform float brightness = 1.0;  // of the light on the wall

void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	if (grey) {
		// Red becomes light and blue dark, so the teams still look different.
		c = vec3(dot(c, vec3(0.58, 0.34, 0.08)));
	} else if (neon) {
		float top = max(c.r, max(c.g, c.b));
		float low = min(c.r, min(c.g, c.b));
		float span = max(top - low, 0.0001);
		float hue = 200.0;  // degrees; blue and pink stay as they are
		if (top == c.r) {
			hue = 60.0 * (c.g - c.b) / span;
		} else if (top == c.g) {
			hue = 120.0 + 60.0 * (c.b - c.r) / span;
		}
		// Yellowish greens, like grass, become a real green.
		float leaf = smoothstep(62.0, 74.0, hue) * (1.0 - smoothstep(110.0, 122.0, hue));
		c = mix(c, vec3(low, top, low + 0.12 * span), leaf);
		// Orange and yellow lose their colour.
		float part = 0.85 * smoothstep(6.0, 14.0, hue) * (1.0 - smoothstep(62.0, 74.0, hue));
		c = mix(c, vec3(dot(c, vec3(0.30, 0.59, 0.11))), part);
	}
	COLOR = vec4(c * pow(brightness, 1.0 / 2.2), 1.0);
}
