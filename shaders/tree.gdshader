shader_type spatial;
render_mode cull_disabled;
// Leaf cards cut out of the foliage atlas.  The vertex and instance colours give the leaf its
// colour; trunks are the faces mapped to the atlas's solid corner.

uniform sampler2D foliage : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 bark_color : source_color = vec3(0.27, 0.20, 0.14);

varying float bark;

void vertex() {
	bark = step(UV.x, 0.03) * step(UV.y, 0.05);
	if (bark < 0.5) {
		// Light the crown as one rounded mass, not as a pile of flat cards.
		NORMAL = normalize(vec3(VERTEX.x * 0.6, 1.3, VERTEX.z * 0.6));
	}
}

void fragment() {
	vec4 leaf = texture(foliage, UV);
	if (bark > 0.5) {
		ALBEDO = bark_color;
		ALPHA = 1.0;
	} else {
		ALBEDO = COLOR.rgb * leaf.r * 1.25;
		// Mipmaps thin the leaves with distance; give the lost cover back.
		vec2 texels = UV * vec2(textureSize(foliage, 0));
		float mip = 0.5 * log2(max(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels))), 1.0));
		ALPHA = leaf.a * (1.0 + mip * 0.45);
		BACKLIGHT = COLOR.rgb * 0.45;     // light through the leaves against the sun
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	}
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
}
