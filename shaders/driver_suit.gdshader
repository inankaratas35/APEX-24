shader_type spatial;
// The driver's overalls.  maps: R,G tangent-space normal of the folds, B occlusion and
// seams, A which colour the cloth is (0 team, 0.5 second, 1 accent).

uniform sampler2D maps : hint_default_white, filter_linear_mipmap;
uniform vec3 primary : source_color = vec3(0.5);
uniform vec3 secondary : source_color = vec3(0.1);
uniform vec3 accent : source_color = vec3(1.0);

void fragment() {
	vec4 m = texture(maps, UV);
	vec3 cloth = mix(primary, secondary, smoothstep(0.2, 0.32, m.a));
	cloth = mix(cloth, accent, smoothstep(0.72, 0.82, m.a));
	// The weave of the fire-proof cloth, gone before it could shimmer.
	float near = clamp(1.0 - fwidth(UV.x) * 900.0, 0.0, 1.0);
	float weave = sin(UV.x * 2600.0) * sin(UV.y * 2600.0) + 0.5 * sin((UV.x + UV.y) * 900.0);
	ALBEDO = cloth * m.b * (0.86 + weave * 0.07 * near);
	NORMAL_MAP = vec3(m.rg, 1.0);
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
