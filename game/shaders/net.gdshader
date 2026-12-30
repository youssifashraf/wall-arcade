shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The goal net. It bulges where a ball lands in it.

uniform vec2 size = vec2(7.1, 3.6);
uniform vec2 dent; // where, in the net's own metres
uniform float depth = 0.0;

void vertex() {
	float d = distance(VERTEX.xy, dent);
	VERTEX.z -= depth * exp(-d * d * 2.2);
	VERTEX.z += 0.05 * sin(TIME * 1.3 + VERTEX.x * 2.0 + VERTEX.y);
}

void fragment() {
	vec2 p = UV * size * 4.6;
	vec2 q = vec2(p.x + p.y, p.x - p.y) * 0.7071;
	vec2 near = abs(fract(q) - 0.5);
	vec2 px = fwidth(q);
	vec2 line = smoothstep(vec2(0.055) + px, vec2(0.055) - px * 0.2, near);
	float rope = max(line.x, line.y);
	ALBEDO = vec3(0.80, 0.97, 1.0);
	ALPHA = rope * 0.62;
}
