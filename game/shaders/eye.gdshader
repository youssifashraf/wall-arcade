shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// A wet cartoon eye. look steers the iris; lid closes from the top.

uniform vec3 look = vec3(0.0, 0.0, 1.0);
uniform float pupil : hint_range(0.1, 0.9) = 0.45;
uniform float lid : hint_range(0.0, 1.0) = 0.0;
uniform vec3 iris_colour : source_color = vec3(0.15, 0.6, 0.95);
uniform vec3 lid_colour : source_color = vec3(0.6, 0.06, 0.03);

uniform float dizzy = 0.0; // 1: a spiral turns in the eye

varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(dir);
	vec3 l = normalize(look);
	float a = acos(clamp(dot(d, l), -1.0, 1.0)) / 0.62; // 1 at the iris rim
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), l));
	float spoke = atan(dot(d, cross(l, side)), dot(d, side));
	float fibre = 0.75 + 0.25 * sin(spoke * 34.0 + 5.0 * sin(spoke * 7.0));
	vec3 iris = iris_colour * mix(1.5, 0.45, smoothstep(pupil, 1.0, a)) * fibre;
	vec3 white = mix(vec3(0.97, 0.96, 0.93), vec3(0.93, 0.72, 0.66), smoothstep(1.4, 3.0, a));
	vec3 c = mix(iris, white, smoothstep(0.96, 1.04, a));
	c = mix(c, vec3(0.02, 0.03, 0.06), smoothstep(0.80, 0.95, a) * (1.0 - smoothstep(0.98, 1.08, a)) * 0.8);
	c = mix(vec3(0.005), c, smoothstep(pupil - 0.04, pupil + 0.04, a));
	if (dizzy > 0.5) {
		c = mix(vec3(0.02, 0.03, 0.06), vec3(0.97), smoothstep(-0.25, 0.25, sin(a * 7.0 - spoke - TIME * 11.0)));
	}
	float edge = mix(1.02, -0.75, lid) - 0.12 * d.x * d.x;
	// Behind the lid the eye is not drawn at all: a closed lid would be a smooth
	// round thing, and the camera would take it for a ball. A dark lash remains.
	if (d.y > edge) {
		discard;
	}
	float closed = smoothstep(edge - 0.16, edge - 0.10, d.y) * step(0.02, lid);
	ALBEDO = mix(c, lid_colour * 0.25, closed);
	ROUGHNESS = mix(0.06, 0.7, closed);
	SPECULAR = 0.6;
	CLEARCOAT = 1.0 - closed;
	CLEARCOAT_ROUGHNESS = 0.03;
	EMISSION = c * 0.10 * (1.0 - closed);
}
