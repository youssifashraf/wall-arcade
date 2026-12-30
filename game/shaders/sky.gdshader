shader_type sky;
render_mode use_half_res_pass;
// Storybook daytime sky with drifting, lit clouds.

uniform vec3 top_colour : source_color = vec3(0.03, 0.28, 0.85);
uniform vec3 horizon_colour : source_color = vec3(0.42, 0.78, 0.98);
uniform vec3 ground_colour : source_color = vec3(0.45, 0.68, 0.30);

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float cloud(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 c = mix(horizon_colour, top_colour, pow(clamp(EYEDIR.y, 0.0, 1.0), 0.55));
	if (AT_HALF_RES_PASS) {
		vec4 out_cloud = vec4(0.0);
		if (EYEDIR.y > 0.015) {
			vec2 p = EYEDIR.xz / (EYEDIR.y + 0.16) * 1.15 + vec2(TIME * 0.008, 0.0);
			float d = cloud(p);
			float lit = clamp((d - cloud(p + LIGHT0_DIRECTION.xz * 0.16)) * 3.2 + 0.62, 0.0, 1.0);
			float cover = smoothstep(0.52, 0.64, d) * smoothstep(0.015, 0.10, EYEDIR.y);
			out_cloud = vec4(mix(vec3(0.62, 0.74, 0.95), vec3(0.98, 0.96, 0.92), lit), cover);
		}
		COLOR = out_cloud.rgb;
		ALPHA = out_cloud.a;
	} else {
		if (!AT_CUBEMAP_PASS) {
			c = mix(c, HALF_RES_COLOR.rgb, HALF_RES_COLOR.a);
		}
		float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		c += vec3(1.0, 0.85, 0.55) * (pow(s, 24.0) * 0.25 + pow(s, 900.0) * 4.0);
		COLOR = mix(ground_colour, c, smoothstep(-0.02, 0.0, EYEDIR.y));
	}
}
