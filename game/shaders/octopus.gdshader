shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Wet, spotted octopus skin. With bend on, a straight tube (y from 0 to 1,
// radius 1) is laid along a Bezier curve, which makes an arm.

uniform vec3 colour : source_color = vec3(0.62, 0.12, 0.75);
uniform vec3 pale : source_color = vec3(1.0, 0.62, 0.78);
uniform bool bend = true;
uniform bool suckers = true;
uniform vec3 p0;
uniform vec3 p1;
uniform vec3 p2;
uniform vec3 p3;
uniform float thick = 0.17;
uniform float thin = 0.045;
uniform float flash = 0.0; // lights up when it stops a ball

varying vec3 at;
varying vec2 lay; // along, around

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

void vertex() {
	at = VERTEX;
	if (bend) {
		float u = clamp(VERTEX.y, 0.0, 1.0), v = 1.0 - u;
		vec3 c = v * v * v * p0 + 3.0 * v * v * u * p1 + 3.0 * v * u * u * p2 + u * u * u * p3;
		vec3 along = normalize(3.0 * v * v * (p1 - p0) + 6.0 * v * u * (p2 - p1) + 3.0 * u * u * (p3 - p2) + vec3(1e-5));
		vec3 side = normalize(cross(along, vec3(0.0, 0.0, 1.0)) + vec3(0.0, 0.0, 1e-5));
		vec3 front = cross(side, along);
		vec2 ring = VERTEX.xz;
		float r = mix(thick, thin, pow(u, 0.8)) * (1.0 + 0.25 * flash);
		r *= sqrt(max(1.0 - pow(u, 24.0), 0.0)); // rounded tip
		vec2 turn = length(ring) > 0.001 ? normalize(ring) : vec2(0.0, 1.0);
		NORMAL = side * turn.x + front * turn.y;
		VERTEX = c + (side * ring.x + front * ring.y) * r;
		lay = vec2(u, atan(turn.x, turn.y));
		at = vec3(turn * 0.35, u * 5.0).xzy;
	}
}

void fragment() {
	float spots = smoothstep(0.60, 0.68, noise(at * 5.5)) + 0.5 * smoothstep(0.64, 0.70, noise(at * 13.0));
	vec3 c = mix(colour, colour * 0.45, clamp(spots, 0.0, 1.0) * 0.6);
	c = mix(c, colour * 1.25 + 0.03, noise(at * 2.0) * 0.5);
	float rough = 0.70; // a round shine on the head would look like a ball
	if (bend && suckers) {
		// Two rows of suckers down the front, smaller towards the tip.
		float belly = smoothstep(1.15, 0.85, abs(lay.y));
		c = mix(c, pale, belly * 0.85);
		float s = -log(1.0 - 0.82 * lay.x) * 8.5;
		float row = lay.y > 0.0 ? 0.0 : 0.5;
		vec2 q = vec2(fract(s + row) - 0.5, (abs(lay.y) - 0.48) * 1.15);
		float d = length(q);
		c = mix(c, pale * vec3(1.0, 0.92, 0.95) + 0.12, smoothstep(0.42, 0.36, d) * belly);
		c = mix(c, colour * 0.55, smoothstep(0.20, 0.14, d) * belly);
	}
	if (!bend) {
		// A plain round head would look like a big ball to the camera.
		float band = at.y + 0.06 * sin(atan(at.x, at.z) * 6.0);
		c = mix(c, pale, 0.80 * smoothstep(0.15, 0.35, sin(band * 21.0)) * smoothstep(0.42, 0.50, at.y));
	}
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.6;
	EMISSION = pale * edge * 0.35 + mix(pale, vec3(1.0, 0.9, 0.5), 0.5) * flash * 0.9;
}
