shader_type spatial;
// Grass, sand and gravel: patchy colour and a bumpy surface, all from world position.
// The vertex colour and `tint` set the base; the bumps need no mesh tangents.

uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float variation = 1.0;   // slow changes of shade and dried-out patches
uniform float pebbles = 0.0;     // loose stones, for gravel traps
uniform float bumps = 0.4;

varying vec3 world_pos;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = world_pos.xz;
	float near = 1.0 - smoothstep(20.0, 80.0, length(VERTEX));
	float broad = noise(w * 0.035);
	float middle = noise(w * 0.29 + 5.0);
	float fine = mix(0.5, noise(w * 3.3) * 0.6 + noise(w * 11.0) * 0.4, near);
	vec3 col = COLOR.rgb * tint;
	col *= mix(1.0, 0.45 + 1.1 * (broad * 0.45 + middle * 0.25 + fine * 0.3), variation);
	float dried = smoothstep(0.52, 0.82, noise(w * 0.065 + 19.0) * 0.75 + middle * 0.25);
	col = mix(col, col * vec3(1.55, 1.18, 0.72), dried * 0.6 * variation);
	col *= 1.0 + pebbles * (mix(0.5, noise(w * 14.0), near) - 0.5) * 1.3;
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;

	vec3 b = texture(detail_normal, w * 0.31).rgb * 2.0 - 1.0;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(b.x, 0.0, b.y, 0.0)).xyz * bumps);
}
