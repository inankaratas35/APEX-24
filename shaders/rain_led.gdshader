shader_type spatial;
render_mode unshaded;

uniform float blink = 1.0;
uniform float brightness = 9.0;

void fragment() {
	float pulse = mix(1.0, step(0.5, fract(TIME * 4.0)), blink);
	ALBEDO = vec3(1.0, 0.02, 0.01) * (0.25 + brightness * pulse);
}
