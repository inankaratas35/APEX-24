shader_type spatial;

uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.01, 0.07, 0.12);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 a = texture(ripple_normal, world_pos.xz * 0.035 + vec2(TIME * 0.02, 0.0)).rgb;
	vec3 b = texture(ripple_normal, world_pos.xz * 0.09 - vec2(0.0, TIME * 0.03)).rgb;
	NORMAL_MAP = mix(a, b, 0.5);
	ALBEDO = deep;
	ROUGHNESS = 0.06;
	METALLIC = 0.4;
}
