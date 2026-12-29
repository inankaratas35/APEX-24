shader_type spatial;

global uniform float apex_wetness;
global uniform float apex_fake_gloss;
global uniform vec3 apex_sky;

uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float half_width = 7.0;
uniform vec3 dust_color : source_color = vec3(0.36, 0.32, 0.25);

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
	// COLOR.r is how much braking happens here, COLOR.g where the racing line runs.
	vec2 w = world_pos.xz;
	float braking = COLOR.r;
	float off_line = UV.x - (COLOR.g - 0.5) * 2.0 * half_width;
	// Fine detail fades before it can shimmer.
	float near = 1.0 - smoothstep(16.0, 65.0, length(VERTEX));

	// Aggregate, mottling and slow changes of tone: all from world position, so nothing repeats.
	float grain = mix(0.5, noise(w * 13.0) * 0.6 + noise(w * 37.0) * 0.4, near);
	float mottled = noise(w * 1.3);
	float broad = noise(w * 0.09 + 7.0) * 0.65 + noise(w * 0.023) * 0.35;
	vec3 col = vec3(0.060) * (0.62 + 0.76 * grain) * (0.78 + 0.44 * broad) * (0.92 + 0.16 * mottled);
	col *= mix(vec3(1.05, 1.0, 0.94), vec3(0.95, 0.99, 1.06), noise(w * 0.045 + 31.0));

	// Repairs: an odd rectangle of newer or older tarmac, with a tar seam around it.
	vec2 cell = floor(vec2(UV.x / 3.1, UV.y / 13.0));
	float pick = hash(cell);
	float repair = 0.0;
	if (pick > 0.93) {
		vec2 local = fract(vec2(UV.x / 3.1, UV.y / 13.0)) * vec2(3.1, 13.0);
		vec2 inset = vec2(0.15 + 0.9 * hash(cell + 3.0), 0.6 + 3.5 * hash(cell + 9.0));
		vec2 edge = min(local - inset * 0.5, vec2(3.1, 13.0) - inset * 0.5 - local);
		float inside = min(edge.x, edge.y);
		repair = smoothstep(0.0, 0.02, inside);
		col *= mix(1.0, hash(cell + 17.0) > 0.5 ? 0.72 : 1.22, repair);
		col *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.06, abs(inside)));
	}

	// The racing line is darker with laid rubber, and marked where cars brake and turn in.
	float groove = exp(-pow(off_line / 2.0, 2.0)) * (0.65 + 0.35 * noise(vec2(off_line * 2.0, UV.y * 0.04)));
	float wheels = exp(-pow((abs(off_line) - 0.8) / 0.2, 2.0));
	float broken = smoothstep(0.35, 0.75, noise(vec2(UV.x * 5.0, UV.y * 0.11)));
	float streaks = smoothstep(0.62, 0.85, noise(vec2(UV.x * 7.0 + noise(vec2(UV.y * 0.05, 3.0)) * 6.0, UV.y * 0.035)));
	float marks = clamp(wheels * broken * (0.25 + 0.75 * braking) + streaks * braking * exp(-pow(off_line / 3.0, 2.0)), 0.0, 1.0);
	col *= 1.0 - 0.24 * groove - 0.55 * marks;
	// Off the line, loose rubber marbles gather.
	col *= 1.0 - 0.55 * step(0.90, noise(w * 21.0)) * smoothstep(1.8, 3.6, abs(off_line)) * near;

	float line = step(half_width - 0.35, abs(UV.x)) * step(abs(UV.x), half_width - 0.12);
	col = mix(col, vec3(0.75) * (0.82 + 0.3 * grain), line);
	// Dust blown in from the verge, ragged along the edge.
	float dusty = smoothstep(half_width - 1.5, half_width, abs(UV.x)) * smoothstep(0.25, 0.85, noise(w * 2.4) * 0.6 + noise(w * 0.6) * 0.4);
	col = mix(col, dust_color * (0.6 + 0.8 * grain) * 0.35, dusty * 0.7);

	// Standing water: wide sheets that join up, deepest where the noise peaks.
	float puddle = smoothstep(0.40, 0.62, noise(w * 0.11) * 0.7 + noise(w * 0.39) * 0.3) * apex_wetness;
	float wet = apex_wetness;
	// Water darkens the stone and lays a mirror over it: most of one where it stands in sheets.
	// The white lines stay paint.
	float no_mirror = step(0.2, apex_fake_gloss);
	float mirror = wet * (0.3 + 0.5 * puddle) * (1.0 - 0.75 * line) * (1.0 - 0.6 * no_mirror);
	ALBEDO = mix(col * mix(1.0, 0.55, wet), vec3(0.34), mirror);
	// Without screen-space reflections a mirror-smooth road only shows the bright sky,
	// so keep it rougher and darker there (apex_fake_gloss is high in that case).
	float no_ssr = step(0.2, apex_fake_gloss);
	// Dry tarmac keeps a broad sheen under a low sun, most where the rubber has polished it.
	float dry_rough = 0.83 - 0.17 * groove + 0.1 * marks - 0.06 * repair + 0.08 * (grain - 0.5);
	ROUGHNESS = mix(mix(dry_rough, mix(0.09, 0.28, no_ssr), wet), mix(0.015, 0.09, no_ssr), puddle);
	SPECULAR = mix(0.28, mix(1.0, 0.5, no_ssr), wet);
	METALLIC = mirror;

	// Two turns of the grain map at different sizes, so its tile never shows.
	vec3 g1 = texture(grain_normal, w * 0.45).rgb;
	vec3 g2 = texture(grain_normal, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * w * 0.17 + 0.37).rgb;
	vec3 grain_n = mix(g1, g2, 0.4);
	vec3 r1 = texture(ripple_normal, w * 0.55 + vec2(TIME * 0.09, TIME * 0.05)).rgb;
	vec3 r2 = texture(ripple_normal, w * 0.83 - vec2(TIME * 0.06, TIME * 0.11)).rgb;
	vec3 ripple = normalize((r1 + r2) - 1.0) * 0.5 + 0.5;
	NORMAL_MAP = mix(grain_n, mix(vec3(0.5, 0.5, 1.0), ripple, 0.35), puddle);
	NORMAL_MAP_DEPTH = mix(0.65, 0.1, wet);

	// Tiny slopes towards and away from the eye draw reflections out up and down, the way
	// lights and trees streak across a wet road.
	vec3 toward = normalize(VIEW - NORMAL * dot(VIEW, NORMAL));
	float chop = noise(w * 6.0 + vec2(0.0, TIME * 1.7)) - 0.5;
	NORMAL = normalize(NORMAL + toward * chop * 0.022 * wet * (1.0 - 0.6 * puddle));

	// Cheap analytic wet-road glare: grazing-angle sky reflection broken into streaks.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float streak = 0.55 + 0.9 * noise(vec2(UV.x * 1.7, UV.y * 0.06)) * noise(vec2(UV.x * 0.4 + 11.0, UV.y * 0.13));
	EMISSION = apex_sky * fresnel * streak * wet * (0.4 + 0.8 * puddle) * apex_fake_gloss * 0.7;
}
