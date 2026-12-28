shader_type spatial;

global uniform float apex_wetness;

uniform sampler2D tread_normal : hint_normal, filter_linear_mipmap, repeat_enable;
instance uniform vec3 compound_color : source_color = vec3(0.85, 0.05, 0.05);
instance uniform float treaded = 0.0;

varying float radius;
varying float side;

void vertex() {
	radius = length(VERTEX.yz);
	side = abs(VERTEX.x);
}

void fragment() {
	float stripe = step(0.245, radius) * step(radius, 0.265) * step(0.14, side);
	ALBEDO = mix(vec3(0.014), compound_color, stripe);
	EMISSION = compound_color * stripe * 0.12;
	float tread = step(0.32, radius) * treaded;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(tread_normal, UV).rgb, tread);
	ROUGHNESS = mix(0.86, 0.3, apex_wetness);
	SPECULAR = mix(0.25, 0.6, apex_wetness);
}
