shader_type spatial;

global uniform float apex_wetness;
global uniform float apex_fake_gloss;
global uniform vec3 apex_sky;

uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float half_width = 7.0;

varying vec3 world_pos;

// Integer hash: exact on every GPU, so neighbouring noise cells always agree at their edges.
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
	// UV.x is metres across the track (0 = centre), UV.y metres along it.
	float grain = noise(world_pos.xz * 9.0);
	float patches = noise(world_pos.xz * 0.11);
	vec3 col = vec3(0.055 + 0.03 * grain + 0.018 * patches);
	// Rubbered-in racing groove.
	float groove = exp(-pow(UV.x / (half_width * 0.45), 2.0)) * (0.6 + 0.4 * noise(vec2(UV.x * 3.0, UV.y * 0.05)));
	col *= 1.0 - 0.28 * groove;
	float line = step(half_width - 0.35, abs(UV.x)) * step(abs(UV.x), half_width - 0.12);
	col = mix(col, vec3(0.75), line);

	float puddle = smoothstep(0.50, 0.72, noise(world_pos.xz * 0.14) * 0.7 + noise(world_pos.xz * 0.47) * 0.3) * apex_wetness;
	float wet = apex_wetness;
	ALBEDO = col * mix(1.0, 0.7, wet);
	// Without screen-space reflections a mirror-smooth road only shows the bright sky,
	// so keep it rougher and darker there (apex_fake_gloss is high in that case).
	float no_ssr = step(0.2, apex_fake_gloss);
	// Dry tarmac keeps a broad sheen under a low sun, most where the rubber has polished it.
	ROUGHNESS = mix(mix(0.82 - 0.16 * groove, mix(0.16, 0.3, no_ssr), wet), mix(0.02, 0.1, no_ssr), puddle);
	SPECULAR = mix(0.28, mix(0.85, 0.5, no_ssr), wet);
	METALLIC = 0.35 * puddle * (1.0 - no_ssr);

	vec3 grain_n = texture(grain_normal, world_pos.xz * 0.45).rgb;
	vec3 r1 = texture(ripple_normal, world_pos.xz * 0.55 + vec2(TIME * 0.09, TIME * 0.05)).rgb;
	vec3 r2 = texture(ripple_normal, world_pos.xz * 0.83 - vec2(TIME * 0.06, TIME * 0.11)).rgb;
	vec3 ripple = normalize((r1 + r2) - 1.0) * 0.5 + 0.5;
	NORMAL_MAP = mix(grain_n, mix(vec3(0.5, 0.5, 1.0), ripple, 0.35), puddle);
	NORMAL_MAP_DEPTH = mix(0.9, 0.14, wet);

	// Cheap analytic wet-road glare: grazing-angle sky reflection broken into streaks.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float streak = 0.55 + 0.9 * noise(vec2(UV.x * 1.7, UV.y * 0.06)) * noise(vec2(UV.x * 0.4 + 11.0, UV.y * 0.13));
	EMISSION = apex_sky * fresnel * streak * wet * (0.5 + 0.9 * puddle) * apex_fake_gloss;
}
