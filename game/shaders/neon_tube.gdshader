shader_type spatial;
render_mode unshaded;
// A gas-filled glass tube: nearly white in the middle, coloured at the rim.

uniform vec3 colour : source_color = vec3(1.0, 0.1, 0.2);
uniform float power = 1.0; // 0 off, 1 on, more while celebrating

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float core = smoothstep(0.80, 1.0, facing);
	vec3 lit = colour * 1.7 + vec3(0.55) * core;
	float flicker = 1.0 + 0.04 * sin(TIME * 37.0);
	ALBEDO = mix(colour * 0.10 + vec3(0.05) * core, lit, min(power, 1.0)) * max(power, 1.0) * flicker;
}
