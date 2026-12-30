shader_type spatial;

// Mediterranean water.  COLOR.r is how far out this is: turquoise by the quay, deep blue beyond.
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 shallow : source_color = vec3(0.04, 0.46, 0.52);
uniform vec3 deep : source_color = vec3(0.01, 0.17, 0.36);
uniform float open_sea = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 a = texture(ripple_normal, world_pos.xz * 0.045 + vec2(TIME * 0.018, TIME * 0.007)).rgb;
	vec3 b = texture(ripple_normal, world_pos.xz * 0.13 - vec2(TIME * 0.012, TIME * 0.026)).rgb;
	NORMAL_MAP = mix(a, b, 0.5);
	NORMAL_MAP_DEPTH = 0.55;
	float out_to_sea = max(open_sea, COLOR.r);
	float swell = texture(ripple_normal, world_pos.xz * 0.008 + vec2(TIME * 0.004)).r;
	ALBEDO = mix(shallow, deep, smoothstep(0.0, 1.0, out_to_sea)) * (0.85 + 0.3 * swell);
	ROUGHNESS = 0.08;
	METALLIC = 0.25;
	SPECULAR = 0.7;
}
