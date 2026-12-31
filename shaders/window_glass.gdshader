shader_type spatial;
// Window glass of the town: a dark mirror by day; at night some rooms have their lamps on.
// UV2.x numbers the window within its building, so neighbours light differently.

uniform float night = 0.0;

varying flat float seed;

void vertex() {
	vec3 home = MODEL_MATRIX[3].xyz;
	seed = fract(sin(dot(vec3(floor(home.xz), UV2.x), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	// Behind some panes hangs a curtain.
	float curtain = step(0.78, fract(seed * 7.31)) * step(0.45, fract(UV.y * 0.5 + seed));
	ALBEDO = mix(vec3(0.05, 0.085, 0.12), vec3(0.45, 0.40, 0.34), curtain);
	METALLIC = 0.72 * (1.0 - curtain);
	ROUGHNESS = mix(0.06, 0.6, curtain);
	SPECULAR = 0.6;
	if (night > 0.5 && seed < 0.34) {
		vec3 lamp = mix(vec3(1.0, 0.70, 0.34), vec3(0.72, 0.84, 1.0), step(0.27, seed));
		ALBEDO = lamp * 0.25;
		METALLIC = 0.0;
		ROUGHNESS = 0.4;
		EMISSION = lamp * (0.55 + fract(seed * 13.7) * 0.8) * (1.0 - curtain * 0.5);
	}
}
