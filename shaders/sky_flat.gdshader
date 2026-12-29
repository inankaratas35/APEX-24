shader_type sky;
// Cheap painted sky for low-end GPUs: gradient, sun and one layer of noise, no animation,
// so the reflection map is only rebuilt when the weather changes.

uniform vec3 zenith : source_color = vec3(0.12, 0.30, 0.65);
uniform vec3 horizon : source_color = vec3(0.60, 0.72, 0.88);
uniform vec3 ground : source_color = vec3(0.12, 0.11, 0.10);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_dark : source_color = vec3(0.45, 0.50, 0.60);
uniform float coverage : hint_range(0.0, 1.0) = 0.4;
uniform float density = 1.0;
uniform float stars = 0.0;
uniform float sun_glow = 1.0;

// Integer hash: exact on every GPU, so neighbouring noise cells always agree at their edges.
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.55));
	vec3 sun_dir = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	float sun_amount = max(dot(dir, sun_dir), 0.0);
	vec3 sun_col = LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0);
	col += sun_col * sun_glow * (pow(sun_amount, 12.0) * 0.25 + smoothstep(0.99955, 0.9998, sun_amount) * 12.0);
	if (stars > 0.0 && dir.y > 0.0) {
		col += vec3(step(0.9975, hash(floor(dir.xz / (dir.y + 0.2) * 220.0))) * stars * up);
	}
	if (dir.y > 0.01) {
		vec2 p = dir.xz / (dir.y + 0.12) * 1.3;
		// Each octave is rotated so the lattice never lines up into visible blocks.
		mat2 turn = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
		vec2 q = turn * p * 2.2 + 17.3;
		vec2 r = turn * q * 2.1 + 41.7;
		vec2 w = p + vec2(noise(q * 0.6), noise(q * 0.6 + 9.1)) * 0.9;
		float n = noise(w) * 0.55 + noise(q) * 0.3 + noise(r) * 0.15;
		float cloud = clamp((n - (1.0 - coverage) * 0.75) * 2.8 * density, 0.0, 1.0) * smoothstep(0.01, 0.18, dir.y);
		col = mix(col, mix(cloud_light, cloud_dark, clamp(n * 1.4 - 0.4, 0.0, 1.0)), cloud);
	}
	col = mix(col, ground, smoothstep(0.0, -0.12, dir.y));
	COLOR = col;
}
