shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
// The rain lamp's long reflection lying on the wet road, broken up by ripples.

uniform float strength = 1.0;

void fragment() {
	float wobble = sin(UV.y * 31.0) * 0.12 + sin(UV.y * 77.0 + 1.7) * 0.07;
	float x = (UV.x * 2.0 - 1.0 + wobble) * (1.0 + 0.6 * UV.y);
	float across = exp(-9.0 * x * x);
	float along = smoothstep(0.0, 0.3, UV.y) * (1.0 - smoothstep(0.3, 1.0, UV.y));
	float ripple = 0.55 + 0.45 * sin(UV.y * 83.0 + sin(UV.x * 11.0 + UV.y * 17.0) * 2.5);
	ALBEDO = vec3(1.0, 0.05, 0.025) * strength * across * along * ripple;
}
