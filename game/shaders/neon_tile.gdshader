shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Dark glass square with a glowing tube around its edge, on both faces.

uniform vec3 line : source_color = vec3(0.35, 0.55, 1.0);
uniform float power = 1.6;
uniform float fill = 0.0; // light inside the glass
uniform float half_size = 0.585;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 q = abs(at.xy) - vec2(half_size - 0.20);
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.12; // 0 along the tube
	float flat_part = smoothstep(half_size, half_size - 0.02, max(abs(at.x), abs(at.y)));
	float tube = smoothstep(0.022, 0.008, abs(d)) * flat_part;
	float halo = exp(-abs(d) * 13.0) * flat_part;
	float inside = smoothstep(0.0, -0.45, d);
	// Faint lines in the glass give it depth.
	float scan = 0.85 + 0.15 * sin(at.y * 90.0);
	ALBEDO = vec3(0.022, 0.020, 0.055) + line * 0.03;
	METALLIC = 0.2;
	ROUGHNESS = 0.16;
	EMISSION = (mix(line, vec3(1.0), 0.18) * tube * 1.5 + line * halo * 0.55) * power;
	EMISSION += line * fill * (0.55 - 0.35 * inside) * scan;
}
