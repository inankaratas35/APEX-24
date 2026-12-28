shader_type spatial;

global uniform float apex_wetness;

uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float half_width = 7.0;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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
	col *= 1.0 - 0.28 * exp(-pow(UV.x / (half_width * 0.45), 2.0)) * (0.6 + 0.4 * noise(vec2(UV.x * 3.0, UV.y * 0.05)));
	float line = step(half_width - 0.35, abs(UV.x)) * step(abs(UV.x), half_width - 0.12);
	col = mix(col, vec3(0.75), line);

	float puddle = smoothstep(0.50, 0.72, noise(world_pos.xz * 0.14) * 0.7 + noise(world_pos.xz * 0.47) * 0.3) * apex_wetness;
	float wet = apex_wetness;
	ALBEDO = col * mix(1.0, 0.45, wet);
	ROUGHNESS = mix(mix(0.88, 0.22, wet), 0.02, puddle);
	SPECULAR = mix(0.4, 0.7, wet);
	METALLIC = 0.35 * puddle;

	vec3 grain_n = texture(grain_normal, world_pos.xz * 0.45).rgb;
	vec3 r1 = texture(ripple_normal, world_pos.xz * 0.55 + vec2(TIME * 0.09, TIME * 0.05)).rgb;
	vec3 r2 = texture(ripple_normal, world_pos.xz * 0.83 - vec2(TIME * 0.06, TIME * 0.11)).rgb;
	vec3 ripple = normalize((r1 + r2) - 1.0) * 0.5 + 0.5;
	NORMAL_MAP = mix(grain_n, mix(vec3(0.5, 0.5, 1.0), ripple, 0.35), puddle);
	NORMAL_MAP_DEPTH = mix(0.9, 0.35, wet * 0.7);
}
