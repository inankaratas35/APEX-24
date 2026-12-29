shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// A falling drop, drawn along the way it moves relative to the viewer, so rain slants and
// then streams at the lens as the car gets faster.

uniform vec3 fall = vec3(0.0, -27.0, 0.0);
uniform vec4 tint : source_color = vec4(0.75, 0.82, 0.93, 0.3);
uniform float stretch = 1.0;

varying float close_fade;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(fall);
	vec3 to_eye = INV_VIEW_MATRIX[3].xyz - centre;
	close_fade = smoothstep(2.0, 8.0, length(to_eye));
	vec3 side = normalize(cross(axis, to_eye) + vec3(0.0001, 0.0, 0.0));
	VERTEX = centre + side * VERTEX.x - axis * VERTEX.y * stretch;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	NORMAL = normalize(to_eye);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * close_fade * (1.0 - abs(UV.y * 2.0 - 1.0));
}
