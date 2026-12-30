shader_type spatial;

global uniform float apex_wetness;

uniform sampler2D tread_normal : hint_normal, filter_linear_mipmap, repeat_enable;
instance uniform vec3 compound_color : source_color = vec3(0.85, 0.05, 0.05);
instance uniform float treaded = 0.0;

varying float radius;
varying float side;
varying float angle;

void vertex() {
	radius = length(VERTEX.yz);
	side = abs(VERTEX.x);
	angle = atan(VERTEX.z, VERTEX.y);
}

void fragment() {
	float stripe = step(0.272, radius) * step(radius, 0.290) * step(0.14, side);
	// Raised lettering on the sidewall: three blocks of bars round the wheel, and a fine ring.
	float turn = fract(angle / 6.2831853 * 3.0);
	float letters = step(0.294, radius) * step(radius, 0.316) * step(0.14, side)
		* step(0.12, turn) * step(turn, 0.42) * step(0.35, fract(turn * 26.0));
	float ring = step(0.320, radius) * step(radius, 0.323) * step(0.14, side);
	float scuff = step(0.328, radius);
	ALBEDO = mix(mix(vec3(0.014), vec3(0.024, 0.022, 0.021), scuff), compound_color, stripe);
	ALBEDO = mix(ALBEDO, vec3(0.55), letters * 0.8);
	ALBEDO = mix(ALBEDO, vec3(0.07), ring);
	EMISSION = compound_color * stripe * 0.12;
	float tread = step(0.32, radius) * treaded;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(tread_normal, UV).rgb, tread);
	ROUGHNESS = mix(0.86, 0.3, apex_wetness);
	SPECULAR = mix(0.25, 0.6, apex_wetness);
}
