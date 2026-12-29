shader_type spatial;
render_mode cull_back;

global uniform float apex_wetness;
global uniform vec3 apex_sky;

uniform vec3 primary : source_color = vec3(0.7, 0.05, 0.05);
uniform vec3 secondary : source_color = vec3(1.0, 0.8, 0.0);
uniform vec3 accent : source_color = vec3(1.0);
uniform float style = 0.0;
uniform float scratch = 0.0;
uniform int pattern = -1;    // -1: the team's own layout, 0..5: a player's design
uniform int finish = 0;      // gloss metallic, matte, raw carbon, chrome
// R,G: tangent-space normal (shut lines, hatches, screws), B: ambient occlusion.
uniform sampler2D car_maps : filter_linear_mipmap_anisotropic;

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

float band(float v, float lo, float hi) {
	return smoothstep(lo - 0.006, lo + 0.006, v) * (1.0 - smoothstep(hi - 0.006, hi + 0.006, v));
}

vec3 team_paint(float ax) {
	vec3 col = primary;
	// Sweeping side flash, centre stripe and lower band.  "style" varies the layout per team.
	float sweep = obj_pos.y - 0.34 - (obj_pos.z * (0.07 + 0.02 * style));
	col = mix(col, secondary, band(sweep, -0.5, -0.06));
	col = mix(col, accent, band(sweep, -0.06, -0.01));
	float centre = band(ax, 0.0, 0.045 + 0.015 * style) * step(0.4, obj_pos.y);
	col = mix(col, secondary, centre);
	col = mix(col, accent, band(ax, 0.075 + 0.015 * style, 0.095 + 0.015 * style) * step(0.4, obj_pos.y));
	col = mix(col, accent, band(obj_pos.z, -2.6, -2.35));
	return col;
}

// A 2x2 twill that fades to its average before it can shimmer or read as a chequerboard.
float weave_at() {
	vec2 at = vec2(obj_pos.z, obj_pos.x + obj_pos.y) * 260.0;
	vec2 cell = floor(at);
	float fine = step(2.0, mod(cell.x + cell.y, 4.0));
	return mix(fine, 0.5, clamp(fwidth(at.x) + fwidth(at.y) - 0.35, 0.0, 1.0));
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Smooth noise, so dirt has soft edges instead of square grains.
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Returns the colour; `glow` comes back above zero on neon lines.
vec3 design_paint(float ax, out float glow) {
	glow = 0.0;
	float y = obj_pos.y;
	float z = obj_pos.z;
	float top = step(0.36, y);
	vec3 col = primary;
	if (pattern == 0) {          // classic stripes
		col = mix(col, secondary, band(ax, 0.04, 0.17) * top);
		col = mix(col, accent, band(ax, 0.19, 0.22) * top);
		col = mix(col, secondary, band(y, 0.36, 0.47) * step(0.45, ax));
		col = mix(col, accent, band(y, 0.48, 0.505) * step(0.45, ax));
	} else if (pattern == 1) {   // aero diagonal
		float d = z * 0.8 + y * 2.2;
		col = mix(col, secondary, band(d, 0.1, 1.15));
		col = mix(col, accent, band(d, 1.22, 1.42));
		col = mix(col, secondary, band(d, 1.7, 1.95));
		col = mix(col, accent, band(d, -1.75, -1.55));
	} else if (pattern == 2) {   // two-tone split
		float s = z + (y - 0.4) * 1.8 + ax * 0.3;
		col = mix(col, secondary, smoothstep(0.144, 0.156, s));
		col = mix(col, accent, band(s, 0.02, 0.15));
	} else if (pattern == 3) {   // carbon stealth
		col = vec3(mix(0.012, 0.04, weave_at()));
		col = mix(col, primary, band(ax, 0.0, 0.035) * top);
		col = mix(col, primary, band(y, 0.27, 0.31));
		col = mix(col, secondary, band(z, -2.62, -2.5));
		col = mix(col, accent, band(y, 0.325, 0.34));
	} else if (pattern == 4) {   // racing chevrons
		float v = fract((z - ax * 1.5 - y * 0.5) * 1.35);
		float on = step(0.28, y);
		col = mix(col, secondary, band(v, 0.05, 0.38) * on);
		col = mix(col, accent, band(v, 0.43, 0.52) * on);
	} else {                     // neon outline
		col = primary * 0.1;
		float line = band(y, 0.40, 0.428) * step(0.3, ax);
		line = max(line, band(ax, 0.085, 0.11) * top);
		line = max(line, band(y, 0.235, 0.255));
		line = max(line, band(fract(z * 0.72), 0.0, 0.022));
		line = max(line, band(ax, 0.875, 0.9));
		col = mix(col, accent, line);
		glow = line;
	}
	return col;
}

void fragment() {
	float ax = abs(obj_pos.x);
	float glow = 0.0;
	vec3 col = pattern < 0 ? team_paint(ax) : design_paint(ax, glow);
	float flake = hash3(floor(obj_pos * 900.0));
	flake = mix(flake, 0.5, clamp(fwidth(obj_pos.x + obj_pos.y + obj_pos.z) * 450.0, 0.0, 1.0));
	ALBEDO = col * (0.97 + 0.06 * flake);
	METALLIC = 0.45;
	ROUGHNESS = mix(0.25, 0.11, apex_wetness);
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = mix(0.04, 0.02, apex_wetness);
	if (finish == 1) {           // matte
		ALBEDO = col;
		METALLIC = 0.05;
		ROUGHNESS = mix(0.74, 0.4, apex_wetness);
		CLEARCOAT = 0.0;
	} else if (finish == 2) {    // raw carbon: the weave shows through a thin tint
		float weave = weave_at();
		ALBEDO = col * mix(0.16, 0.5, weave) + vec3(mix(0.008, 0.03, weave));
		METALLIC = 0.35;
		ROUGHNESS = mix(0.34, 0.16, apex_wetness);
		CLEARCOAT = 0.6;
	} else if (finish == 3) {    // chrome
		ALBEDO = mix(col, vec3(0.92), 0.18);
		METALLIC = 1.0;
		ROUGHNESS = 0.07;
	}
	// Road film and brake dust: low down, and thickest behind the front wheels and on the nose tip.
	float low = 1.0 - smoothstep(0.17, 0.42, obj_pos.y);
	float thrown = (1.0 - smoothstep(0.0, 0.9, abs(obj_pos.z + 0.55))) * smoothstep(0.42, 0.62, ax) * (1.0 - smoothstep(0.3, 0.55, obj_pos.y));
	float tip = smoothstep(2.45, 2.85, -obj_pos.z);
	// Streaks drawn out along the car by the air.
	float grain = noise3(obj_pos * vec3(34.0, 34.0, 7.0));
	grain = mix(grain, 0.5, clamp(fwidth(obj_pos.x + obj_pos.y) * 20.0, 0.0, 1.0));
	float grime = clamp(low * 0.25 + thrown * 0.5 + tip * 0.2, 0.0, 0.7) * (0.3 + 1.4 * grain * grain);
	ALBEDO = mix(ALBEDO, vec3(0.045, 0.036, 0.03), grime * 0.55);
	ROUGHNESS = mix(ROUGHNESS, 0.55, grime * 0.6);
	CLEARCOAT *= 1.0 - grime * 0.5;
	vec3 maps = texture(car_maps, UV).rgb;
	NORMAL_MAP = vec3(maps.rg, 1.0);
	AO = mix(0.4, 1.0, maps.b);
	AO_LIGHT_AFFECT = 0.3;
	EMISSION = accent * glow * 1.6;
	// Lacquer picks up the sky at a glancing angle, on whatever faces up towards it.
	vec3 bounce = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float fresnel = 0.03 + 0.97 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION += apex_sky * fresnel * smoothstep(-0.02, 0.3, bounce.y) * CLEARCOAT * 0.2;
	if (scratch > 0.01) {
		// Long thin gouges down to the carbon, denser with damage.
		float lane = floor(obj_pos.y * 70.0 + obj_pos.x * 23.0);
		float run = floor(obj_pos.z * 6.0 + fract(sin(lane) * 91.7) * 8.0);
		float mark = step(1.0 - 0.28 * scratch, fract(sin(lane * 12.99 + run * 78.23) * 43758.5453)) * step(0.35, abs(obj_pos.x) + max(-obj_pos.z - 2.0, 0.0));
		ALBEDO = mix(ALBEDO, vec3(0.09, 0.09, 0.10), mark);
		ROUGHNESS = mix(ROUGHNESS, 0.6, mark);
		CLEARCOAT = 1.0 - mark;
	}
}
