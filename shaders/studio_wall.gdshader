shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;
// The curved wall of the studio: dim panels with a band of light low down, fading to night.

uniform float height = 18.0;

varying vec3 at;

void vertex() {
	at = VERTEX + vec3(0.0, height * 0.5, 0.0);
}

void fragment() {
	float up = clamp(at.y / height, 0.0, 1.0);
	vec3 colour = mix(vec3(0.050, 0.060, 0.092), vec3(0.008, 0.010, 0.018), smoothstep(0.08, 0.75, up));
	float turn = atan(at.z, at.x) * 24.0 / 6.2831853;
	// Upright seams between the panels, and a light strip in every other one.
	float seam = smoothstep(0.0, 0.018, abs(fract(turn) - 0.5) * 2.0);
	colour *= 0.72 + 0.28 * seam;
	float strip = (1.0 - smoothstep(0.010, 0.035, abs(fract(turn + 0.5) - 0.5))) * step(0.5, fract(turn * 0.5 + 0.25));
	colour += vec3(0.16, 0.22, 0.34) * strip * smoothstep(0.62, 0.05, up);
	// The band of light, with its glow.
	colour += vec3(0.75, 0.10, 0.12) * (1.0 - smoothstep(0.0, 0.0035, abs(up - 0.205)));
	colour += vec3(0.20, 0.26, 0.40) * pow(max(1.0 - abs(up - 0.205) * 5.0, 0.0), 3.0) * 0.45;
	ALBEDO = colour;
}
