shader_type sky;

uniform vec3 zenith : source_color = vec3(0.12, 0.30, 0.65);
uniform vec3 horizon : source_color = vec3(0.60, 0.72, 0.88);
uniform vec3 ground : source_color = vec3(0.12, 0.11, 0.10);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_dark : source_color = vec3(0.45, 0.50, 0.60);
uniform float coverage : hint_range(0.0, 1.0) = 0.4;
uniform float density = 1.0;
uniform float stars = 0.0;
uniform float sun_glow = 1.0;
uniform int cloud_steps = 28;
uniform float wind_speed = 0.006;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

// Density inside the cloud slab; h is the normalised height within the slab.
float cloud_density(vec3 p, float h) {
	float base = fbm(p);
	float shape = smoothstep(0.0, 0.25, h) * (1.0 - smoothstep(0.55, 1.0, h));
	return clamp((base - (1.0 - coverage) * 0.72) * 3.2, 0.0, 1.0) * shape;
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.55));
	vec3 sun_dir = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	float sun_amount = max(dot(dir, sun_dir), 0.0);
	vec3 sun_col = LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0);
	// Mie-like forward scattering halo and the sun disc.
	col += sun_col * sun_glow * (pow(sun_amount, 8.0) * 0.18 + pow(sun_amount, 90.0) * 0.5 + smoothstep(0.99955, 0.9998, sun_amount) * 18.0);
	if (stars > 0.0 && dir.y > 0.0) {
		float s = step(0.9975, hash(floor(dir * 260.0)));
		col += vec3(s * stars * up * 1.5);
	}
	if (dir.y > 0.015) {
		int steps = AT_CUBEMAP_PASS ? max(cloud_steps / 4, 4) : cloud_steps;
		float t0 = 1.0 / (dir.y + 0.08);
		float t1 = 1.7 / (dir.y + 0.08);
		float dt = (t1 - t0) / float(steps);
		vec3 wind = vec3(TIME * wind_speed, 0.0, TIME * wind_speed * 0.6);
		float transmittance = 1.0;
		vec3 light = vec3(0.0);
		float jitter = hash(dir * 977.0);
		for (int i = 0; i < steps; i++) {
			float t = t0 + dt * (float(i) + jitter);
			vec3 p = dir * t * 2.4 + wind;
			float h = (t - t0) / (t1 - t0);
			float d = cloud_density(p, h) * density;
			if (d > 0.001) {
				// One light tap towards the sun gives self shadowing.
				float toward = cloud_density(p + sun_dir * 0.25, min(h + 0.2, 1.0));
				// Grey bellies, lit tops, and a bright rim where the cloud is thin.
				vec3 c = mix(cloud_dark, cloud_light * (0.55 + 0.55 * sun_col), clamp(0.75 - toward * 1.3 + h * 0.75, 0.0, 1.0));
				c += sun_col * pow(sun_amount, 12.0) * (1.0 - toward) * 0.5 * sun_glow;
				float rim = 1.0 - smoothstep(0.02, 0.45, d);
				c += sun_col * rim * (0.12 + 0.75 * pow(sun_amount, 5.0)) * sun_glow;
				float a = 1.0 - exp(-d * dt * 14.0);
				light += c * a * transmittance;
				transmittance *= 1.0 - a;
				if (transmittance < 0.02) {
					break;
				}
			}
		}
		float fade = smoothstep(0.015, 0.16, dir.y);
		col = mix(col, col * transmittance + light, fade);
	}
	col = mix(col, ground, smoothstep(0.0, -0.12, dir.y));
	COLOR = col;
}
