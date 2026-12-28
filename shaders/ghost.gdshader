shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
// Holographic rim and scan lines laid over a ghosted car.

uniform vec3 tint : source_color = vec3(0.25, 0.75, 1.0);

varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float scan = 0.5 + 0.5 * sin(height * 45.0 - TIME * 9.0);
	ALBEDO = tint * (0.1 + rim * 0.9 + scan * 0.12);
}
