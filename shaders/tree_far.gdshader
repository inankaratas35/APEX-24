shader_type spatial;
render_mode cull_disabled;
// Distant trees: a card turning to face the camera, cut from the billboard atlas
// (red = leaf brightness, green = bark brightness, alpha = cover).

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 bark_color : source_color = vec3(0.27, 0.20, 0.14);

varying float kind;

void vertex() {
	kind = INSTANCE_CUSTOM.x;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(cross(side, vec3(0.0, 1.0, 0.0)) * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float column = mod(floor(kind + 0.5), 4.0);
	float row = floor((kind + 0.5) / 4.0);
	vec4 tex = texture(atlas, (UV + vec2(column, row)) * vec2(0.25, 0.5));
	ALBEDO = COLOR.rgb * tex.r * 1.25 + bark_color * tex.g;
	vec2 texels = UV * vec2(256.0, 512.0);
	float mip = 0.5 * log2(max(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels))), 1.0));
	ALPHA = tex.a * (1.0 + mip * 0.35);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	// Mostly lit from above, like the rounded crown it stands for.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.7));
	BACKLIGHT = COLOR.rgb * 0.45;
	ROUGHNESS = 0.95;
	SPECULAR = 0.08;
}
