shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Carved stone, or wood when grain is on. Patterns stick to the block itself.

uniform vec3 colour : source_color = vec3(0.8, 0.6, 0.5);
uniform float seed = 0.0;
uniform float grain = 0.0; // 0 stone, 1 wooden planks
uniform float burnt = 0.0; // 0..1, soot
uniform float heat = 0.0; // 0..1, glowing embers
uniform float moss = 0.0; // green on upward faces (for rocks)
uniform vec3 moss_colour : source_color = vec3(0.484, 0.748, 0.332); // snow in winter

varying vec3 at;
varying vec3 face;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float relief(vec3 p) {
	if (grain > 0.5) {
		float plank = abs(fract(p.x * 4.5) - 0.5) * 2.0;
		return smoothstep(1.0, 0.86, plank) + 0.25 * noise(p * vec3(26.0, 2.0, 26.0));
	}
	return 0.65 * noise(p * 6.0) + 0.35 * noise(p * 17.0);
}

void vertex() {
	at = VERTEX + seed * vec3(3.1, 1.7, 2.3);
	face = NORMAL;
}

void fragment() {
	float h = relief(at);
	float e = 0.02;
	vec3 slope = vec3(relief(at + vec3(e, 0, 0)), relief(at + vec3(0, e, 0)), relief(at + vec3(0, 0, e))) - h;
	vec3 n = normalize(face - slope * 1.1);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	vec3 c = colour * (0.70 + 0.45 * h);
	float top = smoothstep(0.35, 0.75, face.y + 0.5 * (noise(at * 3.0) - 0.5));
	c = mix(c, moss_colour * (0.7 + 0.6 * h), moss * top);
	float patchy = noise(at * 4.0 + 9.0);
	float soot = smoothstep(patchy, patchy + 0.35, burnt * 1.2);
	ALBEDO = mix(c, vec3(0.045, 0.035, 0.035), soot * 0.85);
	EMISSION = vec3(2.2, 0.45, 0.04) * heat * soot * smoothstep(0.45, 0.75, noise(at * 9.0 + TIME * 0.4));
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	AO = 0.6 + 0.4 * h;
}
