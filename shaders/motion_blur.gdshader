shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength = 0.0;

void fragment() {
	vec2 centre = vec2(0.5, 0.46);
	vec2 offset = SCREEN_UV - centre;
	// Only the periphery streaks; the car in the middle stays sharp.
	float mask = smoothstep(0.16, 0.62, length(offset * vec2(1.0, 1.25)));
	vec3 col = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		col += texture(screen_tex, SCREEN_UV - offset * strength * mask * float(i) / 8.0).rgb;
	}
	COLOR = vec4(col / 8.0, 1.0);
}
