shader_type spatial;

global uniform float apex_wetness;

uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 color_a : source_color = vec3(0.75, 0.03, 0.03);
uniform vec3 color_b : source_color = vec3(0.92, 0.92, 0.92);

void fragment() {
	float stripe = step(0.5, fract(UV.y / 4.0));
	ALBEDO = mix(color_a, color_b, stripe) * mix(1.0, 0.7, apex_wetness);
	NORMAL_MAP = texture(paint_normal, UV * vec2(0.5, 0.25)).rgb;
	ROUGHNESS = mix(0.55, 0.08, apex_wetness);
}
