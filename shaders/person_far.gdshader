shader_type spatial;
render_mode cull_disabled;
// A spectator far away: a card facing the camera (red = skin, green = shirt, alpha = cover).

uniform sampler2D silhouette : filter_linear_mipmap, repeat_disable;

varying vec3 shirt;

void vertex() {
	shirt = INSTANCE_CUSTOM.rgb;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(cross(side, vec3(0.0, 1.0, 0.0)) * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec4 part = texture(silhouette, UV);
	ALBEDO = mix(mix(vec3(0.02, 0.025, 0.05), shirt, part.g), vec3(0.45, 0.24, 0.15), part.r);
	ALPHA = part.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 1.0));
	ROUGHNESS = 0.95;
	SPECULAR = 0.08;
}
