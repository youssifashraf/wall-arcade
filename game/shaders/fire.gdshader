shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// One lick of flame, or of smoke, on a particle that always faces the camera.

uniform float smoke = 0.0; // 0 flame, 1 smoke

uniform float cool = 0.0; // 1: a green and blue flame, which no camera takes for a ball

varying float age;
varying float pick;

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

void vertex() {
	age = INSTANCE_CUSTOM.y;
	pick = fract(float(INSTANCE_ID) * 0.618034);
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = pick * TAU + (pick - 0.5) * age * 3.0;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	vec3 middle = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	POSITION = PROJECTION_MATRIX * vec4(middle + vec3(corner, 0.0), 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	vec2 q = p * 1.7 + pick * 37.0;
	float n = 0.6 * noise(q * 1.6 + vec2(0.0, TIME * 1.6)) + 0.4 * noise(q * 3.7 - vec2(TIME, 0.0));
	// The puff is eaten away from the outside as it grows older.
	float body = 1.0 - length(p) - (1.0 - n) * (0.35 + 0.75 * age);
	if (smoke > 0.5) {
		ALBEDO = mix(vec3(0.16, 0.13, 0.15), vec3(0.42, 0.36, 0.40), clamp(body * 1.5 + age * 0.4, 0.0, 1.0));
		ALPHA = smoothstep(0.0, 0.35, body) * 0.55 * smoothstep(0.0, 0.12, age);
	} else {
		float heat = clamp(body * 2.4 + 0.45 - age * 0.75, 0.0, 1.0);
		vec3 c = mix(vec3(0.75, 0.05, 0.01), vec3(1.7, 0.42, 0.03), smoothstep(0.0, 0.45, heat));
		c = mix(c, vec3(2.8, 1.75, 0.35), smoothstep(0.45, 0.95, heat));
		ALBEDO = mix(c, vec3(0.25, 0.55, 1.0) * c.b + vec3(0.02, 0.75, 0.35) * c.g + vec3(0.02, 0.05, 0.35) * c.r, cool);
		ALPHA = smoothstep(0.0, 0.16, body);
	}
}
