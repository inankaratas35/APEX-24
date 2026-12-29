shader_type spatial;
render_mode unshaded;

// Twelve lamps in one mesh: each knows its place in the row (vertex colour red).
instance uniform float lit = 0.0;

varying float place;

void vertex() {
	place = floor(COLOR.r * 12.0);
}

void fragment() {
	vec3 colour = place < 4.0 ? vec3(0.1, 1.0, 0.3) : (place < 8.0 ? vec3(1.0, 0.1, 0.1) : vec3(0.3, 0.4, 1.0));
	ALBEDO = place < lit ? colour : vec3(0.05, 0.05, 0.06);
}
