shader_type spatial;
render_mode unshaded;
// Rain lamp and endplate strips: a white-hot core in a saturated red surround, well over the
// glow threshold.  It pulses softly and never goes fully out.

uniform float blink = 1.0;
uniform float brightness = 4.0;
uniform vec2 half_size = vec2(0.055, 0.039);    // of the lamp's face, for the hot centre

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float wave = 0.5 + 0.5 * sin(TIME * 25.13);
	float pulse = mix(1.0, 0.45 + 0.55 * smoothstep(0.2, 0.8, wave), blink);
	vec2 face = local.xy - vec2(0.0, 0.36);
	float hot = 1.0 - smoothstep(0.2, 0.9, length(face / half_size));
	vec3 colour = mix(vec3(1.0, 0.015, 0.008), vec3(1.0, 0.55, 0.40), hot);
	vec3 off = vec3(0.07, 0.004, 0.004);
	ALBEDO = mix(off, colour * brightness * pulse * (1.0 + 0.5 * hot), step(0.01, brightness));
}
