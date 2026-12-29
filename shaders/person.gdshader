shader_type spatial;
// A spectator: parts with zero vertex alpha wear the instance's shirt colour.

varying vec3 shirt;

void vertex() {
	shirt = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	ALBEDO = COLOR.a < 0.5 ? shirt : COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
